-- =====================================================================
-- StreamX — Supabase schema draft 005: coins → VIP redemption
-- Phase 10. Run in the Supabase SQL editor AFTER 001–004.
--
-- SECURITY MODEL (master rules 23–28):
--   * RLS ON everywhere; the anon key can never bypass it.
--   * Packages live in `vip_packages` — ADMIN-ONLY writes via
--     public.is_admin() (server-configurable coin cost + VIP days).
--   * Clients can NEVER write a redemption row, a coin balance or the
--     premium window: vip_redemptions carries ONLY a select policy and
--     profiles.coins / premium_until stay column-locked from 001 —
--     the SECURITY DEFINER RPC is the sole write path.
--   * `premium_until` is THE VIP expiry column (client model maps it to
--     `premiumUntil`); already-VIP users EXTEND from the later of their
--     current expiry and now().
--   * The whole redemption (balance check → debit → expiry extension →
--     ledger write) is atomic inside one function: any failure rolls
--     back everything; the coins >= 0 column check is the final gate —
--     a negative balance is impossible.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. vip_packages — admin-configurable redemption catalog
-- ---------------------------------------------------------------------
create table if not exists public.vip_packages (
  id         text primary key,          -- 'vip_3', 'vip_7', 'vip_30'
  title      text not null,
  coin_cost  integer not null check (coin_cost > 0),
  vip_days   integer not null check (vip_days > 0),
  sort_order integer not null default 0,
  is_active  boolean not null default true,
  updated_at timestamptz not null default now()
);

comment on table public.vip_packages is
  'Redeemable VIP packages: coin_cost coins buy vip_days of premium '
  'access. Admin-editable only.';

create index if not exists vip_packages_sort_idx
  on public.vip_packages (sort_order);

-- Seed a starter catalog; re-running the migration preserves tweaks.
insert into public.vip_packages (id, title, coin_cost, vip_days, sort_order)
values
  ('vip_3',  'VIP Trial',  150, 3,  0),
  ('vip_7',  'VIP Week',   300, 7,  1),
  ('vip_30', 'VIP Month', 1000, 30, 2)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------
-- 2. vip_redemptions — immutable ledger (audit trail of every exchange)
-- ---------------------------------------------------------------------
create table if not exists public.vip_redemptions (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid not null references auth.users (id) on delete cascade,
  package_id       text not null references public.vip_packages (id),
  coins_spent      integer not null check (coins_spent > 0),
  vip_days         integer not null check (vip_days > 0),
  vip_starts_from  timestamptz not null,
  vip_until        timestamptz not null,
  redeemed_at      timestamptz not null default now()
);

comment on table public.vip_redemptions is
  'Immutable ledger of coin→VIP exchanges, written ONLY by the '
  'redeem_vip RPC. Users can read their own history; nobody writes.';

create index if not exists vip_redemptions_user_recent
  on public.vip_redemptions (user_id, redeemed_at desc);

-- ---------------------------------------------------------------------
-- 3. RLS
-- ---------------------------------------------------------------------
-- vip_packages: any signed-in user reads the ACTIVE catalog (admins see
-- everything); admin-only writes.
alter table public.vip_packages enable row level security;
alter table public.vip_packages force row level security;

create policy "vip_packages_select_authenticated"
  on public.vip_packages
  for select
  to authenticated
  using (is_active or public.is_admin());

create policy "vip_packages_admin_insert"
  on public.vip_packages
  for insert
  to authenticated
  with check (public.is_admin());

create policy "vip_packages_admin_update"
  on public.vip_packages
  for update
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

create policy "vip_packages_admin_delete"
  on public.vip_packages
  for delete
  to authenticated
  using (public.is_admin());

revoke all on public.vip_packages from anon;
revoke insert, update, delete on public.vip_packages from authenticated;
grant select on public.vip_packages to authenticated;

-- vip_redemptions: select-own only. NO insert/update/delete policies on
-- purpose — the RPC (security definer) is the sole write path.
alter table public.vip_redemptions enable row level security;
alter table public.vip_redemptions force row level security;

create policy "vip_redemptions_select_own"
  on public.vip_redemptions
  for select
  to authenticated
  using (auth.uid() = user_id);

revoke all on public.vip_redemptions from anon;
revoke insert, update, delete on public.vip_redemptions from authenticated;
grant select on public.vip_redemptions to authenticated;

-- ---------------------------------------------------------------------
-- 4. RPC: redeem_vip(p_package_id)
--    Atomic, server-decided coin→VIP exchange:
--      * user from auth.uid(), package amounts from vip_packages only;
--      * balance checked INSIDE the row lock — sufficient coins only;
--      * extension: premium_until = GREATEST(current expiry, now())
--        + vip_days (already-VIP users extend cleanly);
--      * debit + expiry extension + ledger insert in one transaction
--        (a failure rolls the whole redemption back);
--      * a redundant 'insufficient_coins' jsonb answer (never thrown)
--        doubles as UI feedback; the coins >= 0 column check from 001
--        makes a negative balance impossible regardless.
-- ---------------------------------------------------------------------
create or replace function public.redeem_vip(p_package_id text)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user       uuid        := auth.uid();
  v_pkg        record;
  v_balance    integer;
  v_until      timestamptz;
  v_starts_from timestamptz;
  v_new_until  timestamptz;
begin
  if v_user is null then
    raise exception 'redeem_vip requires an authenticated user';
  end if;

  -- Server-configurable package; unknown/inactice ids are hard errors.
  select id, title, coin_cost, vip_days
    into v_pkg
  from public.vip_packages
  where id = p_package_id
    and is_active;

  if v_pkg.id is null then
    raise exception 'Unknown or inactive VIP package: %', p_package_id;
  end if;

  -- Lock the wallet row: serializes per-user redemptions and makes the
  -- balance check + debit gapless.
  select coins, premium_until
    into v_balance, v_until
  from public.profiles
  where id = v_user
  for update;

  if v_balance is null then
    raise exception 'Profile row missing for this account';
  end if;

  if v_balance < v_pkg.coin_cost then
    return jsonb_build_object(
      'status',        'insufficient_coins'::text,
      'package_id',    v_pkg.id::text,
      'coin_cost',     v_pkg.coin_cost,
      'missing_coins', v_pkg.coin_cost - v_balance,
      'new_balance',   v_balance
    );
  end if;

  -- Extend from the LATER of the current expiry and now().
  v_starts_from := greatest(coalesce(v_until, now()), now());
  v_new_until   := v_starts_from + make_interval(days => v_pkg.vip_days);

  -- Client can NEVER reach here without a real balance (RLS + column
  -- grants block direct writes; this definer context is the only path).
  update public.profiles
     set coins         = coins - v_pkg.coin_cost,
         premium_until = v_new_until
     where id = v_user
     returning coins into v_balance;

  insert into public.vip_redemptions (
    user_id, package_id, coins_spent, vip_days,
    vip_starts_from, vip_until
  ) values (
    v_user, v_pkg.id, v_pkg.coin_cost, v_pkg.vip_days,
    v_starts_from, v_new_until
  );

  return jsonb_build_object(
    'status',        'redeemed'::text,
    'package_id',    v_pkg.id::text,
    'title',         v_pkg.title,
    'coins_spent',   v_pkg.coin_cost,
    'vip_days',      v_pkg.vip_days,
    'new_balance',   v_balance,
    'premium_until', v_new_until::text
  );
end;
$$;

revoke execute on function public.redeem_vip(text) from anon, public;
grant execute on function public.redeem_vip(text) to authenticated;

-- ---------------------------------------------------------------------
-- 5. updated_at bookkeeping for vip_packages
-- ---------------------------------------------------------------------
drop trigger if exists vip_packages_touch_updated_at
  on public.vip_packages;
create trigger vip_packages_touch_updated_at
  before update on public.vip_packages
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- 6. RLS smoke checks (run after applying, as an authenticated user):
--    select * from vip_packages;                        -- active catalog
--    select redeem_vip('vip_7');                        -- ok / insufficient_coins
--    select redeem_vip('nope');                         -- exception (unknown)
--    update profiles set premium_until = now() + '400 years';  -- DENIED
--    insert into vip_redemptions ...                    -- DENIED (no insert policy)
--    update vip_packages set coin_cost = 0;             -- DENIED (non-admin)
-- ---------------------------------------------------------------------
