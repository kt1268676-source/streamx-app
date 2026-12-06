-- =====================================================================
-- StreamX — expose the guard verdict to the Flutter verify flow.
-- Wraps public.email_verification_required(auth.uid()) so the client
-- never passes a user id of its choosing. The RPC returns false for
-- grandfathered users, verified users and while the guard is dormant.
-- No data is changed; safe to run repeatedly.
-- =====================================================================

create or replace function public.email_verification_required_for_me()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.email_verification_required(auth.uid());
$$;

comment on function public.email_verification_required_for_me() is
  'Lifecycle-safe guard flag for the Flutter verify screen.';

revoke all on function public.email_verification_required_for_me() from public;
grant execute on function public.email_verification_required_for_me()
  to authenticated, service_role;
