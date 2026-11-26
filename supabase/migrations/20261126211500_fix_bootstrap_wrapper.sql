-- Return the composite organization row as named columns for PostgREST RPC clients.
create or replace function public.create_organization(
  organization_name text,
  organization_slug text
)
returns public.organizations
language sql
security invoker
set search_path = public, pg_catalog
as $$
  select * from app.create_organization(organization_name, organization_slug);
$$;

revoke all on function public.create_organization(text, text) from public, anon;
grant execute on function public.create_organization(text, text) to authenticated;
