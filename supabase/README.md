# ColivPulse backend

Supabase project: `colivpulse-mumbai` (`itmbhkxhpjvtiwbkbtaa`, Mumbai).

- `migrations/`: tables, access rules, actions, notifications, timed jobs, file storage.
- `functions/send-push/`: sends each new notification to the user's phones through Firebase.
- `tests/`: checks for both. They use a throwaway local database, never the live project.

## Run the tests

Needs Node 22 or later. Install the test database outside this repo or remove `node_modules` after.

```sh
cd supabase/tests
npm install --no-save @electric-sql/pglite
node backend.test.mjs ../migrations
node --experimental-strip-types push.test.mjs ../functions/send-push
```

## Change the database

Add a new file in `migrations/`; do not edit one that is already applied. Run the tests, then:

```sh
npx supabase db push --remote=itmbhkxhpjvtiwbkbtaa --dry-run
npx supabase db push --remote=itmbhkxhpjvtiwbkbtaa
```

## Make someone an admin

After they have signed up in the app, run this in the Supabase SQL Editor:

```sql
update public.profiles set role = 'admin' where email = 'their-email@example.com';
```

## Secrets

Never commit these. They live only in Supabase: `PUSH_SECRET` and `FIREBASE_SERVICE_ACCOUNT`
(function secrets), and `send_push_secret` and `send_push_url` (Vault).
