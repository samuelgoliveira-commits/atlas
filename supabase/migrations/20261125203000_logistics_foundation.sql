create schema if not exists app;

create extension if not exists pgcrypto;

create or replace function app.current_user_id()
returns uuid
language sql
stable
security invoker
set search_path = public, pg_catalog
as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;

create or replace function app.active_organization_id()
returns uuid
language sql
stable
security invoker
set search_path = public, pg_catalog
as $$
  select nullif(current_setting('request.jwt.claims', true)::jsonb ->> 'active_organization_id', '')::uuid;
$$;

create table if not exists public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 2 and 160),
  slug text not null unique check (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  status text not null default 'active' check (status in ('active','suspended','archived')),
  settings jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.roles (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  name text not null check (length(trim(name)) between 2 and 100),
  slug text not null check (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  is_system boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, slug)
);

create table if not exists public.permissions (
  id uuid primary key default gen_random_uuid(),
  key text not null unique check (key ~ '^[a-z0-9._:-]+$'),
  description text,
  created_at timestamptz not null default now()
);

create table if not exists public.role_permissions (
  role_id uuid not null references public.roles(id) on delete cascade,
  permission_id uuid not null references public.permissions(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (role_id, permission_id)
);

create table if not exists public.organization_members (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'active' check (status in ('invited','active','suspended','removed')),
  invited_at timestamptz,
  joined_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, user_id)
);

create table if not exists public.user_roles (
  user_id uuid not null references auth.users(id) on delete cascade,
  organization_id uuid not null references public.organizations(id) on delete cascade,
  role_id uuid not null references public.roles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, organization_id, role_id)
);

create table if not exists public.companies (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  name text not null, legal_name text, tax_id text, status text not null default 'active' check (status in ('active','inactive')),
  metadata jsonb not null default '{}'::jsonb, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.addresses (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  line1 text not null, line2 text, city text not null, state text, postal_code text, country_code char(2) not null default 'BR', latitude numeric(9,6), longitude numeric(9,6), created_at timestamptz not null default now(), updated_at timestamptz not null default now(), check (latitude between -90 and 90), check (longitude between -180 and 180)
);

create table if not exists public.contacts (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid references public.companies(id) on delete set null, name text not null, email text, phone text, address_id uuid references public.addresses(id) on delete set null, metadata jsonb not null default '{}'::jsonb, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.places (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  name text not null, code text, address_id uuid references public.addresses(id) on delete set null, place_type text not null default 'facility' check (place_type in ('warehouse','hub','facility','customer','other')), active boolean not null default true, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique (organization_id, code)
);

create table if not exists public.fleets (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, name text not null, code text, status text not null default 'active' check (status in ('active','inactive')), created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique (organization_id, code)
);

create table if not exists public.drivers (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, user_id uuid references auth.users(id) on delete set null, name text not null, license_number text, phone text, status text not null default 'available' check (status in ('available','assigned','offline','suspended')), created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.vehicles (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, fleet_id uuid references public.fleets(id) on delete set null, driver_id uuid references public.drivers(id) on delete set null, plate text not null, vehicle_type text, status text not null default 'active' check (status in ('active','maintenance','inactive')), created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique (organization_id, plate)
);

create table if not exists public.trailers (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, fleet_id uuid references public.fleets(id) on delete set null, identifier text not null, status text not null default 'active' check (status in ('active','maintenance','inactive')), created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique (organization_id, identifier)
);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, customer_id uuid references public.contacts(id) on delete set null, reference text not null, status text not null default 'pending' check (status in ('pending','confirmed','in_transit','delivered','cancelled','on_hold')), priority smallint not null default 3 check (priority between 1 and 5), requested_at timestamptz, metadata jsonb not null default '{}'::jsonb, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique (organization_id, reference)
);

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, order_id uuid not null references public.orders(id) on delete cascade, description text not null, quantity numeric(14,3) not null default 1 check (quantity > 0), weight_kg numeric(14,3) check (weight_kg is null or weight_kg >= 0), volume_m3 numeric(14,6) check (volume_m3 is null or volume_m3 >= 0), metadata jsonb not null default '{}'::jsonb, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.deliveries (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, order_id uuid references public.orders(id) on delete set null, driver_id uuid references public.drivers(id) on delete set null, vehicle_id uuid references public.vehicles(id) on delete set null, status text not null default 'planned' check (status in ('planned','assigned','in_transit','delivered','failed','cancelled')), scheduled_at timestamptz, delivered_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.delivery_stops (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, delivery_id uuid not null references public.deliveries(id) on delete cascade, place_id uuid references public.places(id) on delete set null, address_id uuid references public.addresses(id) on delete set null, sequence integer not null check (sequence > 0), stop_type text not null check (stop_type in ('pickup','dropoff','service')), status text not null default 'pending' check (status in ('pending','arrived','completed','failed','skipped')), eta timestamptz, completed_at timestamptz, unique (delivery_id, sequence)
);

create table if not exists public.routes (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, name text not null, driver_id uuid references public.drivers(id) on delete set null, vehicle_id uuid references public.vehicles(id) on delete set null, status text not null default 'draft' check (status in ('draft','planned','active','completed','cancelled')), starts_at timestamptz, ends_at timestamptz, geometry jsonb, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.route_stops (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, route_id uuid not null references public.routes(id) on delete cascade, delivery_stop_id uuid references public.delivery_stops(id) on delete set null, sequence integer not null check (sequence > 0), status text not null default 'pending', unique (route_id, sequence)
);

create table if not exists public.tracking_events (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, delivery_id uuid references public.deliveries(id) on delete cascade, driver_id uuid references public.drivers(id) on delete set null, event_type text not null, occurred_at timestamptz not null default now(), latitude numeric(9,6), longitude numeric(9,6), payload jsonb not null default '{}'::jsonb, created_at timestamptz not null default now(), check (latitude between -90 and 90), check (longitude between -180 and 180)
);

create table if not exists public.service_areas (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, name text not null, geometry jsonb not null, active boolean not null default true, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.service_rates (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, name text not null, currency char(3) not null default 'BRL', base_amount numeric(14,2) not null default 0 check (base_amount >= 0), per_km_amount numeric(14,4) not null default 0 check (per_km_amount >= 0), active boolean not null default true, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.issues (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, delivery_id uuid references public.deliveries(id) on delete set null, order_id uuid references public.orders(id) on delete set null, severity text not null default 'medium' check (severity in ('low','medium','high','critical')), status text not null default 'open' check (status in ('open','investigating','resolved','dismissed')), title text not null, description text, created_by uuid references auth.users(id) on delete set null, resolved_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.comments (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, author_id uuid references auth.users(id) on delete set null, entity_type text not null, entity_id uuid not null, body text not null check (length(trim(body)) > 0), created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, user_id uuid references auth.users(id) on delete cascade, type text not null, title text not null, body text, read_at timestamptz, data jsonb not null default '{}'::jsonb, created_at timestamptz not null default now()
);

create table if not exists public.files (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, uploaded_by uuid references auth.users(id) on delete set null, bucket text not null, path text not null, mime_type text, size_bytes bigint check (size_bytes is null or size_bytes >= 0), created_at timestamptz not null default now(), unique (organization_id, bucket, path)
);

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, created_by uuid references auth.users(id) on delete set null, name text not null, report_type text not null, parameters jsonb not null default '{}'::jsonb, status text not null default 'queued' check (status in ('queued','running','completed','failed')), result_path text, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, actor_id uuid references auth.users(id) on delete set null, action text not null, entity_type text not null, entity_id uuid, before_data jsonb, after_data jsonb, request_id uuid, created_at timestamptz not null default now()
);

create table if not exists public.api_keys (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, name text not null, key_hash text not null unique, scopes text[] not null default '{}', last_used_at timestamptz, expires_at timestamptz, revoked_at timestamptz, created_by uuid references auth.users(id) on delete set null, created_at timestamptz not null default now()
);

create table if not exists public.webhooks (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, name text not null, endpoint text not null, secret_hash text not null, events text[] not null default '{}', status text not null default 'active' check (status in ('active','paused','revoked')), last_delivered_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.integration_settings (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, provider text not null, settings jsonb not null default '{}'::jsonb, enabled boolean not null default false, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique (organization_id, provider)
);

create table if not exists public.ai_requests (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, requested_by uuid references auth.users(id) on delete set null, use_case text not null, input jsonb not null default '{}'::jsonb, status text not null default 'queued' check (status in ('queued','running','completed','failed')), created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.ai_usage_logs (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade, ai_request_id uuid references public.ai_requests(id) on delete set null, provider_model text, input_tokens integer check (input_tokens is null or input_tokens >= 0), output_tokens integer check (output_tokens is null or output_tokens >= 0), cost numeric(14,6) check (cost is null or cost >= 0), created_at timestamptz not null default now()
);

create or replace function app.touch_updated_at()
returns trigger language plpgsql security invoker set search_path = public, pg_catalog as $$
begin new.updated_at = now(); return new; end; $$;

do $$ declare t text; begin
  foreach t in array array['organizations','roles','organization_members','companies','addresses','contacts','places','fleets','drivers','vehicles','trailers','orders','order_items','deliveries','routes','service_areas','service_rates','issues','comments','reports','webhooks','integration_settings','ai_requests'] loop
    execute format('drop trigger if exists %I_updated_at on public.%I', t, t);
    execute format('create trigger %I_updated_at before update on public.%I for each row execute function app.touch_updated_at()', t, t);
  end loop;
end $$;

create or replace function app.is_active_member(org uuid, uid uuid default app.current_user_id())
returns boolean language sql stable security definer set search_path = public, pg_catalog as $$
  select uid is not null and exists (select 1 from public.organization_members m where m.organization_id = org and m.user_id = uid and m.status = 'active');
$$;

create or replace function app.is_org_admin(org uuid, uid uuid default app.current_user_id())
returns boolean language sql stable security definer set search_path = public, pg_catalog as $$
  select exists (select 1 from public.user_roles ur join public.roles r on r.id = ur.role_id where ur.organization_id = org and ur.user_id = uid and r.slug in ('owner','admin'));
$$;

create or replace function app.in_active_org(org uuid)
returns boolean language sql stable security invoker set search_path = public, pg_catalog as $$
  select org is not null and org = app.active_organization_id() and app.is_active_member(org);
$$;

revoke all on function public.rls_auto_enable() from public, anon, authenticated;
revoke all on all functions in schema app from public, anon, authenticated;
grant usage on schema app to authenticated;
grant execute on function app.current_user_id() to authenticated;
grant execute on function app.active_organization_id() to authenticated;
grant execute on function app.is_active_member(uuid, uuid) to authenticated;
grant execute on function app.is_org_admin(uuid, uuid) to authenticated;
grant execute on function app.in_active_org(uuid) to authenticated;

do $$ declare t text; begin
  foreach t in array array['organizations','roles','permissions','role_permissions','organization_members','user_roles','companies','addresses','contacts','places','fleets','drivers','vehicles','trailers','orders','order_items','deliveries','delivery_stops','routes','route_stops','tracking_events','service_areas','service_rates','issues','comments','notifications','files','reports','audit_logs','api_keys','webhooks','integration_settings','ai_requests','ai_usage_logs'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists %I_select on public.%I', t, t);
    execute format('drop policy if exists %I_insert on public.%I', t, t);
    execute format('drop policy if exists %I_update on public.%I', t, t);
    execute format('drop policy if exists %I_delete on public.%I', t, t);
    if t = 'permissions' then
      execute 'create policy permissions_select on public.permissions for select to authenticated using (exists (select 1 from public.roles r join public.role_permissions rp on rp.permission_id = permissions.id where app.in_active_org(r.organization_id)))';
      execute 'create policy permissions_insert on public.permissions for insert to authenticated with check (false)';
      execute 'create policy permissions_update on public.permissions for update to authenticated using (false) with check (false)';
      execute 'create policy permissions_delete on public.permissions for delete to authenticated using (false)';
    elsif t = 'role_permissions' then
      execute 'create policy role_permissions_select on public.role_permissions for select to authenticated using (exists (select 1 from public.roles r where r.id = role_permissions.role_id and app.in_active_org(r.organization_id)))';
      execute 'create policy role_permissions_insert on public.role_permissions for insert to authenticated with check (exists (select 1 from public.roles r where r.id = role_permissions.role_id and app.is_org_admin(r.organization_id)))';
      execute 'create policy role_permissions_update on public.role_permissions for update to authenticated using (exists (select 1 from public.roles r where r.id = role_permissions.role_id and app.is_org_admin(r.organization_id))) with check (exists (select 1 from public.roles r where r.id = role_permissions.role_id and app.is_org_admin(r.organization_id)))';
      execute 'create policy role_permissions_delete on public.role_permissions for delete to authenticated using (exists (select 1 from public.roles r where r.id = role_permissions.role_id and app.is_org_admin(r.organization_id)))';
    elsif t = 'organizations' then
      execute 'create policy organizations_select on public.organizations for select to authenticated using (app.is_active_member(id))';
      execute 'create policy organizations_insert on public.organizations for insert to authenticated with check (id = app.active_organization_id() and false)';
      execute 'create policy organizations_update on public.organizations for update to authenticated using (app.is_org_admin(id)) with check (app.is_org_admin(id))';
      execute 'create policy organizations_delete on public.organizations for delete to authenticated using (false)';
    elsif t = 'organization_members' then
      execute 'create policy organization_members_select on public.organization_members for select to authenticated using (app.is_active_member(organization_id))';
      execute 'create policy organization_members_insert on public.organization_members for insert to authenticated with check (app.is_org_admin(organization_id))';
      execute 'create policy organization_members_update on public.organization_members for update to authenticated using (app.is_org_admin(organization_id) or user_id = app.current_user_id()) with check (app.is_org_admin(organization_id) or user_id = app.current_user_id())';
      execute 'create policy organization_members_delete on public.organization_members for delete to authenticated using (app.is_org_admin(organization_id))';
    else
      execute format('create policy %I_select on public.%I for select to authenticated using (app.in_active_org(organization_id))', t, t);
      execute format('create policy %I_insert on public.%I for insert to authenticated with check (app.in_active_org(organization_id))', t, t);
      execute format('create policy %I_update on public.%I for update to authenticated using (app.in_active_org(organization_id)) with check (app.in_active_org(organization_id))', t, t);
      if t in ('audit_logs','ai_usage_logs') then
        execute format('create policy %I_delete on public.%I for delete to authenticated using (false)', t, t);
      else
        execute format('create policy %I_delete on public.%I for delete to authenticated using (app.is_org_admin(organization_id))', t, t);
      end if;
    end if;
  end loop;
end $$;

create index if not exists organization_members_user_idx on public.organization_members(user_id, status);
create index if not exists orders_org_status_idx on public.orders(organization_id, status, created_at desc);
create index if not exists deliveries_org_status_idx on public.deliveries(organization_id, status, scheduled_at);
create index if not exists tracking_events_delivery_time_idx on public.tracking_events(delivery_id, occurred_at desc);
create index if not exists issues_org_status_idx on public.issues(organization_id, status, severity);
create index if not exists notifications_user_unread_idx on public.notifications(organization_id, user_id, read_at);
create index if not exists audit_logs_org_time_idx on public.audit_logs(organization_id, created_at desc);
create index if not exists ai_usage_org_time_idx on public.ai_usage_logs(organization_id, created_at desc);

comment on schema app is 'Private security helpers for Fleetbase Logistics Platform; do not expose directly.';
comment on table public.order_items is 'Logistics line items only; never use for commercial product catalog data.';
