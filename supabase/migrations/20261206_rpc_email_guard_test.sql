-- =====================================================================
-- StreamX — rolled-back proof that every coin/VIP RPC is guarded.
-- Run in Supabase SQL editor / MCP execute_sql.
-- Nothing persists: one BEGIN ... ROLLBACK, no existing user touched.
--
-- RED (before 20261206_rpc_email_guard.sql): 5/6 SUCCEEDED even with the
-- guard armed, because these SECURITY DEFINER functions are owned by
-- `postgres` (rolbypassrls = true), so FORCE RLS does not stop them.
-- GREEN (after): all six report BLOCKED.
-- =====================================================================

begin;

update public.verification_guard_config
   set enabled = true, updated_at = now()
 where id = true;

-- Non-exempt, unverified test user (simulates a fresh signup).
insert into auth.users (id, email, created_at, aud, role, raw_user_meta_data)
values (
  '00000000-0000-0000-0000-0000000000b1',
  'guard-rpc-test@gmail.com', now(), 'authenticated', 'authenticated', '{}'::jsonb
);
update public.profiles set coins = 1000
 where id = '00000000-0000-0000-0000-0000000000b1';

-- Fixtures so every RPC reaches the guard rather than an earlier error.
insert into public.ad_sessions (id, user_id, started_at, ttl_seconds)
values ('00000000-0000-0000-0000-0000000000c1',
        '00000000-0000-0000-0000-0000000000b1',
        now() - interval '15 seconds', 600);
insert into public.redeem_codes (code_hash, active, max_uses, uses)
values (encode(extensions.digest('TESTRPC', 'sha256'), 'hex'), true, 10, 0);
update public.ad_config set min_ad_seconds = 0 where id = 1;

create temp table rpc_results (rpc text primary key, outcome text, note text);
grant all on pg_temp.rpc_results to authenticated;

-- Act as the test user: auth.uid() reads request.jwt.claim.sub.
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b1';

do $$
declare v jsonb;
begin
  begin
    v := public.claim_daily_reward();
    insert into pg_temp.rpc_results values ('claim_daily_reward','SUCCEEDED',v::text);
  exception when others then
    insert into pg_temp.rpc_results values ('claim_daily_reward','BLOCKED',sqlerrm);
  end;

  begin
    v := public.claim_ad_reward('00000000-0000-0000-0000-0000000000c1'::uuid);
    insert into pg_temp.rpc_results values ('claim_ad_reward','SUCCEEDED',v::text);
  exception when others then
    insert into pg_temp.rpc_results values ('claim_ad_reward','BLOCKED',sqlerrm);
  end;

  begin
    v := public.spin_wheel('coins'::text, false); -- 2-arg overload
    insert into pg_temp.rpc_results values ('spin_wheel','SUCCEEDED',v::text);
  exception when others then
    insert into pg_temp.rpc_results values ('spin_wheel','BLOCKED',sqlerrm);
  end;

  begin
    v := public.daily_checkin();
    insert into pg_temp.rpc_results values ('daily_checkin','SUCCEEDED',v::text);
  exception when others then
    insert into pg_temp.rpc_results values ('daily_checkin','BLOCKED',sqlerrm);
  end;

  begin
    v := public.redeem_vip('vip_7');
    insert into pg_temp.rpc_results values ('redeem_vip','SUCCEEDED',v::text);
  exception when others then
    insert into pg_temp.rpc_results values ('redeem_vip','BLOCKED',sqlerrm);
  end;

  begin
    v := public.redeem_code('TESTRPC');
    insert into pg_temp.rpc_results values ('redeem_code','SUCCEEDED',v::text);
  exception when others then
    insert into pg_temp.rpc_results values ('redeem_code','BLOCKED',sqlerrm);
  end;
end $$;

reset role;

select * from pg_temp.rpc_results order by rpc;
-- Expected after the fix: 6 rows, all outcome = BLOCKED.

rollback;

-- Post-rollback sanity: the real 6 users and their coins are untouched.
select count(*) as users_still_present,
       (select sum(coins) from public.profiles) as total_coins,
       (select enabled from public.verification_guard_config where id = true) as guard_still_dormant
from auth.users;
