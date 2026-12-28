# Supabase verification. No item has run on a real project: no project or credentials were available.
| Check | Status |
|---|---|
| Fresh install 00-less (01-04) applies under the Supabase migration owner | Blocked: no project |
| Upgrade script applies to a V1.2.5 project as that same owner | Verified locally only |
| Table, sequence, function grants; anon and service_role limits | Verified locally; not yet tested on Supabase |
| Future objects in public and app are closed | Verified locally; not yet tested on Supabase |
| RLS and workspace isolation with real user tokens | Verified locally with stubbed auth; not yet tested |
| Storage privacy, type and size limits, signed URL expiry | Not yet tested |
| Edge Function authentication, authorization, token validation | Verified locally against a fake API; not yet tested |
| CORS preflight from a real browser | Not yet tested |
| Client IP header cannot be spoofed | Not yet tested |
| Realtime exposure (strangers receive nothing) | Not yet tested |
| service_role used only by the portal function | Source reviewed; not yet tested |
| Parallel payment, refund, deposit, correction, replacement | Verified locally; not yet tested |

## Procedure
1. Use a new test project with fake data. Run scripts as `postgres` (SQL editor or direct connection), and always use that role for later migrations.
2. Fresh: 01, 02, 03, 04. Never run 00, 05, 06, 07.
3. Upgrade a V1.2.5 project: back up first (`pg_dump`), stop writes, then `psql --single-transaction -v ON_ERROR_STOP=1 -f upgrade_v1.2.5_to_v1.2.6.sql` once.
4. Turn off public sign-ups; create owner, co-owner, stranger.
5. As postgres: create `app.future_fn()`; confirm anon, authenticated, service_role cannot execute it; drop it.
6. Stranger selects every table and view: no rows. Anon: permission errors.
7. Storage: JPG and PDF accepted; 6 MB and .exe rejected; stranger cannot list or download; signed URL expires.
8. Deploy the portal function with --no-verify-jwt and set its secrets. Test from the app origin and another origin.
9. Send 31 requests with different fake cf-connecting-ip values: the 31st must return 429.
10. Two browsers: a payment appears on the other; a stranger's subscription gets nothing.
11. Double-click a payment, refund and correction: one record each.

## Added for V1.2.6 (all: NOT TESTED on Supabase)
12. The upgrade renames functions and creates wrappers: confirm the SQL runs as `postgres` and the API still finds each function (reload the schema cache).
13. Call each write function once through the API with a real user token.
14. Send a bill generation and a meter replacement at the same moment through the API; both succeed, one after the other.
15. Confirm no API statement timeout is hit while requests wait on the workspace lock.

## Added by V1.2.6 patch 1 (all: NOT TESTED on Supabase)
16. Apply patch_v1.2.6_p1.sql once, as postgres, after V1.2.6 (fresh installs already include it in 04).
17. Through the deployed portal function, issue a link while another session deactivates the workspace; after restore, the link must not open.
18. As anon, authenticated and service_role, confirm meter_units.closing_reading_id cannot be written.
19. List what service_role can write directly: `select c.relname from pg_class c where relnamespace='public'::regnamespace and relkind='r' and has_table_privilege('service_role',c.oid,'insert');`
20. Between 00:00 and 05:30 IST, add a meter assignment without a date: it must start on the Indian date.

## Added by patch 2 (NOT TESTED on Supabase)
21. Existing database: apply p1, then p2, as postgres. A fresh install (01-04) already has both.
22. With the service_role key, try a direct insert into `payments`: it must be refused. The portal link must still work.
23. In the app, save a property and record a payment at the same moment: both succeed.
