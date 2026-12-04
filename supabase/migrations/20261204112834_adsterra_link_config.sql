-- Adsterra link-ad configuration on the existing ad_config singleton.
-- Remote-editable: primary URL, two fallbacks, enable flag. Cooldown and
-- min_ad_seconds already exist and are reused by the client flow.

alter table public.ad_config
  add column if not exists primary_ad_url text,
  add column if not exists fallback_ad_url_1 text,
  add column if not exists fallback_ad_url_2 text,
  add column if not exists ads_enabled boolean not null default true;

update public.ad_config
set primary_ad_url = coalesce(nullif(trim(primary_ad_url), ''), 'https://asiafilm.org/4/a86f7407e7125172849af73e15f93509'),
    ads_enabled = coalesce(ads_enabled, true)
where id = 1;

-- Signed-out users must be able to read ad links too.
drop policy if exists ad_config_public_select on public.ad_config;
create policy ad_config_public_select on public.ad_config for select to anon using (true);
