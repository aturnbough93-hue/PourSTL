-- Run with `supabase test db`. Everything is rolled back at the end.
begin;
create extension if not exists pgtap with schema extensions;
select plan(27);

insert into auth.users (id, email) values
    ('00000000-0000-4000-8000-000000000001', 'first@example.com'),
    ('00000000-0000-4000-8000-000000000002', 'second@example.com');

create function pg_temp.save(id text, payload jsonb, expected bigint) returns table (revision bigint, change bigint)
language sql as $$
    select (saved ->> 'revision')::bigint, (saved ->> 'change')::bigint
    from public.pourstl_write_sync_record('inventory', id, payload, expected) as saved;
$$;

set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated"}';

-- Changes are numbered in order, one sequence per account.
select results_eq($$select * from pg_temp.save('gin', '{"name": "Gin"}', 0)$$, 'values (1::bigint, 1::bigint)', 'a new record starts at revision 1');
select results_eq($$select * from pg_temp.save('rum', '{"name": "Rum"}', 0)$$, 'values (1::bigint, 2::bigint)', 'the next record is the next change');
select results_eq($$select * from pg_temp.save('gin', '{"name": "Dry gin"}', 1)$$, 'values (2::bigint, 3::bigint)', 'an edit is a new change');
select throws_ok($$select * from pg_temp.save('gin', '{"name": "Old edit"}', 1)$$, 'PT409', null, 'an edit of an older revision is refused');
select throws_ok($$select * from pg_temp.save('gin', '{"name": "Second gin"}', 0)$$, 'PT409', null, 'a record cannot be created twice');
select results_eq($$select * from pg_temp.save('rum', null, 1)$$, 'values (2::bigint, 4::bigint)', 'a deletion is a new change, and refused edits used no number');
select results_eq(
    'select record_id, payload, change from public.pourstl_sync_records where change >= 3 order by change',
    $$values ('gin' collate "C", '{"name": "Dry gin"}'::jsonb, 3::bigint), ('rum' collate "C", null::jsonb, 4::bigint)$$,
    'an iPhone can read only what changed, including deletions'
);

-- Only the function can write, and only for a signed-in person.
select throws_ok(
    $$insert into public.pourstl_sync_records (user_id, collection, record_id, revision, change) values ('00000000-0000-4000-8000-000000000001', 'inventory', 'direct', 1, 9)$$,
    '42501', null, 'records cannot be inserted directly'
);
select throws_ok('update public.pourstl_sync_records set revision = 9', '42501', null, 'records cannot be changed directly');
select throws_ok('delete from public.pourstl_sync_records', '42501', null, 'records cannot be removed directly');
select throws_ok('select * from public.pourstl_sync_accounts', '42501', null, 'the account totals cannot be read');
select throws_ok('update public.pourstl_sync_accounts set record_count = 0', '42501', null, 'the account totals cannot be reset');
select throws_ok($$select * from pg_temp.save('list', '[]', 0)$$, 'PT400', null, 'a payload has to be an object');
select throws_ok($$select * from pg_temp.save('bad id', '{}', 0)$$, 'PT400', null, 'a record ID has to be plain');
select throws_ok($$select * from pg_temp.save('big', jsonb_build_object('notes', repeat('a', 524288)), 0)$$, 'PT400', null, 'one record has a size limit');

-- Accounts are separate.
set local request.jwt.claims = '{"sub": "00000000-0000-4000-8000-000000000002", "role": "authenticated"}';
select is_empty('select * from public.pourstl_sync_records', 'another account sees none of these records');
select results_eq($$select * from pg_temp.save('gin', '{"name": "Gin"}', 0)$$, 'values (1::bigint, 1::bigint)', 'another account has its own numbers');
set local request.jwt.claims = '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated", "is_anonymous": true}';
select throws_ok($$select * from pg_temp.save('gin', '{}', 0)$$, 'PT401', null, 'an anonymous session cannot save');
set local role anon;
select throws_ok($$select * from pg_temp.save('gin', '{}', 0)$$, '42501', null, 'a signed-out caller cannot save');

-- The totals follow every write.
reset role;
select results_eq(
    $$select last_change, record_count, payload_bytes from public.pourstl_sync_accounts where user_id = '00000000-0000-4000-8000-000000000001'$$,
    $$select max(change), count(*), sum(octet_length(payload::text)) from public.pourstl_sync_records where user_id = '00000000-0000-4000-8000-000000000001'$$,
    'the totals match the records'
);

-- A full account keeps working for what it already has.
update public.pourstl_sync_accounts set record_count = 50000 where user_id = '00000000-0000-4000-8000-000000000001';
set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated"}';
select throws_ok($$select * from pg_temp.save('new', '{}', 0)$$, 'PT413', null, 'a full account cannot add a record');
select lives_ok($$select * from pg_temp.save('gin', '{"name": "London dry gin"}', 2)$$, 'a full account can edit a record');
reset role;
update public.pourstl_sync_accounts set record_count = 2, payload_bytes = 20 * 1024 * 1024 where user_id = '00000000-0000-4000-8000-000000000001';
set local role authenticated;
select throws_ok($$select * from pg_temp.save('gin', '{"name": "London dry gin, 47%"}', 3)$$, 'PT413', null, 'a record cannot grow past the size limit');
select lives_ok($$select * from pg_temp.save('gin', '{"name": "Gin"}', 3)$$, 'a record can shrink at the size limit');
select lives_ok($$select * from pg_temp.save('gin', null, 4)$$, 'a record can be deleted at the size limit');

-- Deleting the account removes everything.
reset role;
delete from auth.users where id = '00000000-0000-4000-8000-000000000001';
select is_empty($$select 1 from public.pourstl_sync_records where user_id = '00000000-0000-4000-8000-000000000001'$$, 'a deleted account keeps no records');
select is_empty($$select 1 from public.pourstl_sync_accounts where user_id = '00000000-0000-4000-8000-000000000001'$$, 'a deleted account keeps no totals');

select * from finish();
rollback;
