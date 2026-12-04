# StreamX — Supabase project structure (server side)

This folder documents how the Supabase side of StreamX is organized and the
security contract the Flutter client depends on. No credentials ever live
here or anywhere else in the repo (the `.env` asset holds public values
only — see `.env.example`).

## Suggested Supabase-side layout

- `schema/` — SQL migrations for tables (applied via the Supabase dashboard
  or the Supabase CLI). Feature phases add their own migration files here.
- RLS policies live with each table's migration.

## Row Level Security contract (master rules 23–28)

Before any feature table is created (later phases), these rules apply:

1. **RLS must be enabled on every table.** No exceptions — tables without
   RLS cannot exist in the public schema with the anon key available.
2. Policies are written around `auth.uid()` (and a role check for admin).
3. **Admin-only operations must never be possible for normal users.**
   Admin rights are granted via a server-side role (e.g. `is_admin` claim
   in the user metadata table) checked inside RLS policies — never by the
   client hiding UI alone.
4. **Anti-abuse:** reward/coin writes (`coins`, `daily_checkins`,
   `premium_until`) are gated by RLS policies that only allow inserts via
   server-side flows (edge functions / SQL RPC with security definer) so a
   user can never grant themselves coins or premium time from the client.
5. The service-role key is used only on the server; it is never shipped
   inside the Flutter app (master rule 13).

## Status

- Phase 2: foundation only — client wiring (anon key, auth + database
  repositories) is complete; no application tables exist yet.
