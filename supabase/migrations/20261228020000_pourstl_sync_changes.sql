-- Numbers each account's changes, so an iPhone can ask only for what changed since its last sync,
-- and limits how much one account can store.
create table public.pourstl_sync_accounts (
    user_id uuid primary key references auth.users (id) on delete cascade,
    last_change bigint not null,
    record_count bigint not null,
    payload_bytes bigint not null
);

-- Only the write function uses these totals.
alter table public.pourstl_sync_accounts enable row level security;
revoke all on public.pourstl_sync_accounts from public, anon, authenticated;

alter table public.pourstl_sync_records add column change bigint;

update public.pourstl_sync_records as record
set change = numbered.change
from (
    select user_id, collection, record_id,
        row_number() over (partition by user_id order by updated_at, collection, record_id) as change
    from public.pourstl_sync_records
) as numbered
where record.user_id = numbered.user_id
  and record.collection = numbered.collection
  and record.record_id = numbered.record_id;

insert into public.pourstl_sync_accounts (user_id, last_change, record_count, payload_bytes)
select user_id, count(*), count(*), coalesce(sum(octet_length(payload::text)), 0)
from public.pourstl_sync_records
group by user_id;

alter table public.pourstl_sync_records alter column change set not null;
create unique index pourstl_sync_records_changes on public.pourstl_sync_records (user_id, change);

create or replace function public.pourstl_write_sync_record(
    p_collection text,
    p_record_id text,
    p_payload jsonb,
    p_expected_revision bigint
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    -- Far more than a bar needs. Deleted records count too, because their revisions are kept.
    max_records constant bigint := 50000;
    max_payload_bytes constant bigint := 20 * 1024 * 1024;
    caller_id uuid := auth.uid();
    content jsonb := nullif(p_payload, 'null'::jsonb);
    account public.pourstl_sync_accounts%rowtype;
    saved public.pourstl_sync_records%rowtype;
    added_records bigint;
    added_bytes bigint;
begin
    if caller_id is null or (auth.jwt() ->> 'is_anonymous') = 'true' then
        raise sqlstate 'PT401' using message = 'Sign-in required';
    end if;

    if p_collection is null or p_collection not in ('recipes', 'favorites', 'inventory', 'shopping')
        or p_record_id is null or octet_length(p_record_id) > 512 or p_record_id collate "C" !~ '^[A-Za-z0-9_-]+$'
        or p_expected_revision is null or p_expected_revision < 0
        or (content is not null and (jsonb_typeof(content) != 'object' or octet_length(content::text) > 524288)) then
        raise sqlstate 'PT400' using message = 'Invalid sync record';
    end if;

    -- This locks the account until the write commits, so its changes commit in the order of their
    -- numbers. An iPhone that has read change 8 can't have missed change 7.
    insert into public.pourstl_sync_accounts as existing (user_id, last_change, record_count, payload_bytes)
    values (caller_id, 1, 0, 0)
    on conflict (user_id) do update set last_change = existing.last_change + 1
    returning * into account;

    select * into saved
    from public.pourstl_sync_records
    where user_id = caller_id and collection = p_collection and record_id = p_record_id;

    if coalesce(saved.revision, 0) != p_expected_revision then
        raise sqlstate 'PT409' using message = 'Sync record revision changed';
    end if;

    -- A full account can still shorten and delete its records.
    added_records := case when saved.revision is null then 1 else 0 end;
    added_bytes := coalesce(octet_length(content::text), 0) - coalesce(octet_length(saved.payload::text), 0);
    if (added_records > 0 and account.record_count >= max_records)
        or (added_bytes > 0 and account.payload_bytes + added_bytes > max_payload_bytes) then
        raise sqlstate 'PT413' using message = 'Account sync storage is full';
    end if;

    insert into public.pourstl_sync_records as record (user_id, collection, record_id, payload, revision, change)
    values (caller_id, p_collection, p_record_id, content, 1, account.last_change)
    on conflict (user_id, collection, record_id) do update
    set payload = excluded.payload, revision = record.revision + 1, change = excluded.change, updated_at = now()
    returning * into saved;

    update public.pourstl_sync_accounts
    set record_count = record_count + added_records, payload_bytes = payload_bytes + added_bytes
    where user_id = caller_id;

    return to_jsonb(saved);
end;
$$;
