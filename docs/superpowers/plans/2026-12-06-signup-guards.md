# StreamX Signup Guards + Anon Grant Revocation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (native execution chosen by the human partner). Steps use checkbox (`- [ ]`) syntax.

**Goal:** Block disposable-email signups, add a dormant verified-email guard for coin/VIP writes that only hits post-migration users, and remove anon write grants on `profiles` — without touching any of the 6 existing users.

**Architecture:** A `BEFORE INSERT` trigger on `auth.users` rejects disposable domains. A helper `public.email_verification_required(uuid)` reads a dormant config flag plus a grandfather exemption table; the flag is flipped only when Confirm email is switched on in the dashboard. The helper is added to the existing `profiles_update_own` RLS policy, so every coin-crediting SECURITY DEFINER RPC is gated at the wallet row without rewriting those functions. Profile creation stays server-side via the existing `handle_new_user()` trigger, so revoking anon grants cannot break signup.

**Tech Stack:** Supabase Postgres, RLS, PL/pgSQL triggers, Supabase MCP `apply_migration` / `execute_sql`.

**Spec:** `docs/superpowers/specs/2026-12-06-signup-guards-design.md`

## Global Constraints
- Do not touch, modify, or delete any of the 6 existing `auth.users` rows or their `profiles`.
- Guard must be dormant until `verification_guard_config.enabled = true` (set after Confirm email is enabled in the dashboard).
- All 6 pre-migration users are grandfathered, including the 3 unverified ones.
- Test every change inside one `BEGIN … ROLLBACK` transaction.
- Migration file must include manual rollback SQL in comments.
- No secrets, service-role keys, or emails in committed files.

## Review Focus
- Signup while anon has no write grants — profile must still be created by the definer trigger (T2).
- Disposable domain rejection must leave no `auth.users` row (T3).
- Guard dormant now / armed only after dashboard change (T4, T6).
- Grandfathered unverified users must keep login, coins, daily reward, spin and redeem exactly as before (T5).
- Rollback must restore the original `profiles_update_own` policy and anon grants.

---

### Task 1: Rolled-back regression test

**Files:** Create `supabase/migrations/20261206_signup_guards_test.sql`

- [ ] **Step 1:** Write the test with T1–T6 assertions exactly as in the file (anon privileges, Gmail signup, mailinator rejection, dormant guard, 6 grandfathered users, armed guard).
- [ ] **Step 2:** Run it before the migration via `execute_sql`. Expected: FAIL at T1 with `anon can still INSERT/UPDATE public.profiles` (RED observed).
- [ ] **Step 3:** Confirm no side effects: still 6 users, 6 profiles, test user absent.

### Task 2: Migration

**Files:** Create `supabase/migrations/20261206_signup_guards.sql`

**Interfaces:**
- Produces: `public.verification_guard_config(id boolean, enabled boolean)`, `public.verification_guard_exempt(user_id uuid)`, `public.blocked_email_domains(domain text)`, `public.email_verification_required(uuid) returns boolean`, trigger `reject_disposable_signup` on `auth.users`, updated policy `profiles_update_own`, revoked `anon` grants on `public.profiles`.

- [ ] **Step 1:** Apply the migration with `apply_migration`.
- [ ] **Step 2:** Run the Task 1 test again. Expected: all T1–T6 notices, no exception; final count 6/6 (GREEN).
- [ ] **Step 3:** Verify existing data unchanged: 6 users, 3 unverified, total coins = 35.
- [ ] **Step 4:** Confirm rollback SQL is present and complete in the migration file.
- [ ] **Step 5:** Commit `docs/`, both migration files. Give the human partner the exact dashboard steps and their 2-minute live test checklist.
