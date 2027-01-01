-- Nothing in this database is reachable from the app unless a migration grants
-- it. Supabase's defaults give every new table and function to everyone.

alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges in schema public revoke all on sequences from anon, authenticated;
alter default privileges in schema public revoke execute on functions from anon, authenticated;
alter default privileges revoke execute on functions from public;

-- Helpers the app must not call directly. This schema is not exposed by the API.
create schema private;
revoke all on schema private from public;
grant usage on schema private to authenticated, service_role;
