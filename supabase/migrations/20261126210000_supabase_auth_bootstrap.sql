-- Supabase Auth compatibility for the logistics SaaS.
-- No existing table, migration, or row is removed.

create or replace function app.active_organization_id()
returns uuid
language plpgsql
stable
security invoker
set search_path = public, pg_catalog
as $$
declare
  claims jsonb := coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb;
  claimed_org uuid;
  membership_count integer;
begin
  -- A trusted app_metadata/JWT claim wins. The browser cannot write app_metadata.
  claimed_org := nullif(
    coalesce(
      claims ->> 'active_organization_id',
      claims -> 'app_metadata' ->> 'active_organization_id'
    ),
    ''
  )::uuid;

  if claimed_org is not null then
    return claimed_org;
  end if;

  -- Safe first-organization convenience: only derive an org when the user has
  -- exactly one active membership. Never choose arbitrarily among many orgs.
  select count(*), min(m.organization_id)
    into membership_count, claimed_org
  from public.organization_members m
  where m.user_id = app.current_user_id()
    and m.status = 'active';

  if membership_count = 1 then
    return claimed_org;
  end if;

  return null;
end;
$$;

grant execute on function app.active_organization_id() to authenticated;

create or replace function app.create_organization(
  organization_name text,
  organization_slug text
)
returns public.organizations
language plpgsql
security definer
set search_path = public, pg_catalog
as $$
declare
  actor uuid := app.current_user_id();
  created_org public.organizations;
  owner_role uuid;
begin
  if actor is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;

  if length(trim(organization_name)) < 2 or length(trim(organization_name)) > 160 then
    raise exception 'invalid_organization_name' using errcode = '22023';
  end if;

  if organization_slug is null or organization_slug !~ '^[a-z0-9]+(?:-[a-z0-9]+)*$' then
    raise exception 'invalid_organization_slug' using errcode = '22023';
  end if;

  insert into public.organizations (name, slug)
  values (trim(organization_name), organization_slug)
  returning * into created_org;

  insert into public.organization_members (organization_id, user_id, status, joined_at)
  values (created_org.id, actor, 'active', now());

  insert into public.roles (organization_id, name, slug, is_system)
  values (created_org.id, 'Owner', 'owner', true)
  returning id into owner_role;

  insert into public.user_roles (user_id, organization_id, role_id)
  values (actor, created_org.id, owner_role);

  return created_org;
exception
  when unique_violation then
    raise exception 'organization_slug_already_exists' using errcode = '23505';
end;
$$;

revoke all on function app.create_organization(text, text) from public;
grant execute on function app.create_organization(text, text) to authenticated;
