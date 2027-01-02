# PourSTL accounts and cloud sync

Use a PourSTL-owned Supabase project for Auth, Postgres and the account deletion function. Keep the existing Cloudflare site deployment. The iPhone app uses the project URL and publishable key. The backend holds the service key and Apple signing key.

## Configure accounts

1. In **Authentication → Sign In / Providers**, enable email and require email confirmation. Enable new user signup. In the confirmation and reset password templates, include `{{ .Token }}` so users receive the code the iPhone app asks for. Configure and test a transactional SMTP sender before the beta.
2. In Apple Developer, enable Sign in with Apple for the `bar.pourstl.app` App ID. Create a Sign in with Apple key associated with that App ID. Use the Apple Team ID, key ID and downloaded private key for the deletion function. In Supabase Auth, enable the Apple provider and add `bar.pourstl.app` to the allowed client IDs. Follow [Supabase's native Apple sign-in setup](https://supabase.com/docs/guides/auth/social-login/auth-apple#using-native-sign-in).
3. Set `POURSTL_SUPABASE_URL` to the Supabase project URL and `POURSTL_SUPABASE_PUBLISHABLE_KEY` to its `sb_publishable_` key in the Xcode build settings or GitHub Actions repository variables. A direct Xcode build also needs `POURSTL_ACCOUNT_ENTITLEMENTS=PourSTL/PourSTLAccount.entitlements` and provisioning for the enabled capability. The TestFlight upload script sets the entitlement when both public values are configured.

## Deploy

Run the Supabase CLI from the repository root. Verify the displayed project before applying migrations or deploying the function.

```sh
supabase link --project-ref YOUR_PROJECT_REF
supabase db push
supabase secrets set --env-file /secure/path/pourstl-apple.env
supabase functions deploy delete-account
```

`supabase/tests` checks the database rules, including account separation and the storage limit. Before you push a migration, apply all of them to a local database with `supabase start` and `supabase db reset`, then run `supabase test db`.

The env file should be outside the checkout. Set `APPLE_TEAM_ID`, `APPLE_CLIENT_ID` (`bar.pourstl.app`), `APPLE_KEY_ID`, and `APPLE_PRIVATE_KEY` (the PKCS#8 `.p8`, either with its original line breaks or with `\n` escapes). The Supabase Edge runtime supplies `SUPABASE_URL` and the project keys. Keep those private values out of the iPhone build, GitHub repository variables and operational notes.

The deletion function verifies each caller's access token with Supabase Auth, then reads the linked identities from that verified user. With a fresh native Apple authorization code it checks Apple's signed account identity, revokes its Apple token and hard-deletes the Supabase user. The record foreign key deletes the user's data. If the user cannot get a code, the documented [Apple fallback](https://developer.apple.com/documentation/technotes/tn3194-handling-account-deletions-and-revoking-tokens-for-sign-in-with-apple) completes deletion and directs them to revoke Apple access manually. The function does not log request bodies, account IDs or tokens.

If the function's reply never arrives, the iPhone asks `GET /auth/v1/user` whether the account still exists. `user_not_found` finishes the deletion on that iPhone. If the account still exists two minutes after the request, the deletion did not happen and the account stays. If the sign-in ends before the server gives an answer, the app removes the account's data from that iPhone and says that the deletion was not confirmed.

## Sync contract

`GET /rest/v1/pourstl_sync_records` uses the signed-in user access token and project publishable key. Row Level Security limits reads to that account. The server numbers an account's changes in order, and each record has the number of its latest `change`. Page in ascending `change` order. To read only what changed, start with `change=gte.` and the newest number already read. That record always comes back, or a later version of it. If it doesn't, the server was reset or restored from a backup, so read everything again. Collections are `recipes`, `favorites`, `inventory`, and `shopping`. Record IDs are ASCII letters, digits, hyphens or underscores.

`POST /rest/v1/rpc/pourstl_write_sync_record` writes one record using `p_collection`, `p_record_id`, `p_payload`, and `p_expected_revision`. The first write expects revision `0`. Each accepted mutation returns its record with a new revision. Send `null` for a deletion and keep the returned tombstone to prevent a stale edit from recreating it. An HTTP `409` means the stored revision differs and the client needs to reconcile before retrying. An HTTP `413` means the account is full: it has 50,000 records, counting deleted ones, or 20 MB of payloads. A full account can still shorten and delete records. Both limits are constants in the function.

The iPhone uses its last acknowledged revision for a write and saves an in-flight write before sending it. This lets a later sync recognize a matching server response and pick up subsequent local changes, including a deletion made while the write was in flight. If another device has already saved a newer version of a record, the app combines the two. It keeps this iPhone's unsynced edits, except where the other device changed the same detail. There the server's version wins and Settings shows “Updated from another device”. Details that only make sense together, such as the stock fields, always come from one version. If one device deletes a record that another one edits, the change that reached the server first wins. A rejected record stays on the iPhone while other records continue syncing. Legacy costing preferences are imported into the account's on-device settings and stay on that iPhone.

Before beta distribution, use two test accounts and two devices to verify first sign-in, confirmation/recovery email delivery, isolation, sync, conflict handling, and account deletion. Test Apple token revocation on a provisioned iPhone and verify a deleted account has no remaining sync records. Review Supabase log and backup settings for the project when finalizing the privacy disclosures.
