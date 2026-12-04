-- =====================================================================
-- StreamX — Supabase schema draft 009: Terms & Privacy acceptance
-- Phase: Legal compliance (Terms of Service + Privacy Policy gate).
--
-- PURPOSE:
--   * Add `accepted_terms_at` column to track when users accepted ToS/PP.
--   * Nullable to allow legacy users (signed up before this gate existed).
--   * Client must set this timestamp during sign-up/sign-in flow.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Add accepted_terms_at column
-- ---------------------------------------------------------------------
alter table public.profiles
  add column if not exists accepted_terms_at timestamptz;

comment on column public.profiles.accepted_terms_at is
  'Timestamp when user accepted Terms of Service and Privacy Policy. '
  'Null for legacy accounts created before ToS gate was enforced.';

-- ---------------------------------------------------------------------
-- 2. Grant UPDATE privilege for accepted_terms_at
-- ---------------------------------------------------------------------
-- Allow authenticated users to update their own acceptance timestamp
-- during the sign-up/sign-in flow. This does NOT grant privilege to
-- modify coins or premium_until (those remain locked per 001_profiles.sql).
grant update (accepted_terms_at)
  on public.profiles to authenticated;

-- ---------------------------------------------------------------------
-- 3. Update the sign-up trigger to initialize accepted_terms_at
-- ---------------------------------------------------------------------
-- Modify handle_new_user() to set accepted_terms_at to NOW() when the
-- profile is created, since new users must accept terms before sign-up.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  insert into public.profiles (id, email, display_name, accepted_terms_at)
  values (
    new.id,
    new.email,
    coalesce(
      new.raw_user_meta_data ->> 'display_name',
      split_part(new.email, '@', 1)
    ),
    -- New accounts accept terms during sign-up, so stamp it immediately.
    now()
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

-- ---------------------------------------------------------------------
-- 4. Migration notes
-- ---------------------------------------------------------------------
-- * Existing users will have accepted_terms_at = NULL. The app can
--   optionally show a one-time acceptance prompt on their next login,
--   or grandfather them in without requiring re-acceptance.
-- * The column is nullable to avoid breaking existing accounts.
-- * The trigger automatically stamps new sign-ups with the current time.
-- ---------------------------------------------------------------------
