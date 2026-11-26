-- Read-only RLS invariants for the logistics foundation.
-- Run with a privileged CI connection against a disposable/staging database.
-- These checks intentionally inspect metadata only; organization-isolation scenarios
-- with two authenticated JWTs must be exercised through the API test harness.

begin;

do $$
declare
  expected_tables text[] := array[
    'organizations','roles','permissions','role_permissions','organization_members',
    'user_roles','companies','addresses','contacts','places','fleets','drivers',
    'vehicles','trailers','orders','order_items','deliveries','delivery_stops',
    'routes','route_stops','tracking_events','service_areas','service_rates','issues',
    'comments','notifications','files','reports','audit_logs','api_keys','webhooks',
    'integration_settings','ai_requests','ai_usage_logs'
  ];
  table_name text;
  rls_enabled boolean;
  policy_count integer;
begin
  foreach table_name in array expected_tables loop
    select c.relrowsecurity into rls_enabled
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname = table_name;
    if coalesce(rls_enabled, false) is not true then
      raise exception 'RLS is not enabled on public.%', table_name;
    end if;

    select count(*) into policy_count
      from pg_policies
     where schemaname = 'public' and tablename = table_name;
    if policy_count < 4 then
      raise exception 'Expected SELECT/INSERT/UPDATE/DELETE policies on public.%, found %', table_name, policy_count;
    end if;
  end loop;
end $$;

-- No authenticated or anonymous policy may grant unrestricted access.
do $$
begin
  if exists (
    select 1
      from pg_policies
     where schemaname = 'public'
       and (coalesce(qual, '') ilike '%true%' or coalesce(with_check, '') ilike '%true%')
  ) then
    raise exception 'Found an unrestricted public RLS policy';
  end if;
end $$;

-- Sensitive append-only tables must explicitly deny authenticated DELETE.
do $$
begin
  if not exists (
    select 1 from pg_policies
     where schemaname = 'public' and tablename = 'audit_logs'
       and cmd = 'DELETE' and qual = 'false'
  ) then
    raise exception 'audit_logs is not append-only for authenticated users';
  end if;
  if not exists (
    select 1 from pg_policies
     where schemaname = 'public' and tablename = 'ai_usage_logs'
       and cmd = 'DELETE' and qual = 'false'
  ) then
    raise exception 'ai_usage_logs delete protection is missing';
  end if;
end $$;

rollback;
