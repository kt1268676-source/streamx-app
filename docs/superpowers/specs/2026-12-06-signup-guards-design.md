# Signup Guards Design — 2026-12-06

**Intent:** Stop disposable-mail account farming from multiplying free coins. Coins are already only writable by SECURITY DEFINER RPCs; the remaining hole is unlimited unverified accounts, plus unused anon write grants on `profiles`.

**Goals:**
- Reject disposable domains at signup with a visible error.
- Add an email-verification guard on coin/VIP wallet writes, dormant until Confirm email is enabled in the dashboard.
- Grandfather all 6 existing users (including 3 unverified) permanently for now.
- Remove anon write grants on `profiles` without breaking signup or any live flow.

**Non-goals:** No dashboard setting changes (human partner owns those). No deletion or edit of any existing user. No rewrite of the coin RPC bodies. No client changes in this migration.

**Approaches considered:**
- **A (chosen):** DB-only — `BEFORE INSERT` trigger on `auth.users`, helper + exemption table, guard added to `profiles_update_own` RLS policy, anon grants revoked. No secrets, no edge function, no dashboard dependency. The policy is the last trusted decision point for every coin write.
- **B (rejected):** Edge Function auth hook. Needs hook URL and a secret in the dashboard and adds a failure path on every signup; more moving parts than the threat warrants.

**Design details:**
- `public.verification_guard_config` singleton, `enabled = false` initially. Only postgres/service_role can flip it.
- `public.verification_guard_exempt`: seeded with all pre-migration `auth.users` ids.
- `public.email_verification_required(uuid)`: false while config disabled, false for exempt users, false for confirmed emails, true otherwise.
- `profiles_update_own`: USING and WITH CHECK both require `auth.uid() = id AND NOT email_verification_required(auth.uid())`.
- `public.blocked_email_domains`: seeded conservative disposable list; trigger uses exact or subdomain match.
- `revoke all on public.profiles from anon` after proving the definer trigger still creates profiles (T2).

**Constraints:** All verification in one rolled-back transaction; rollback SQL shipped in the migration file; no emails or keys in committed files.
