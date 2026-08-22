set search_path = public, scaler, extensions;

revoke all on function public.scaler_whoami() from public;
revoke all on function public.scaler_query_approved(text, integer) from public;
revoke all on function public.scaler_ingest_notion_page(
  uuid, uuid, text, bigint, text, timestamptz, timestamptz
) from public;

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on function public.scaler_whoami() from anon';
    execute 'revoke all on function public.scaler_query_approved(text, integer) from anon';
    execute 'revoke all on function public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz) from anon';
  end if;

  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'revoke all on function public.scaler_whoami() from authenticated';
    execute 'revoke all on function public.scaler_query_approved(text, integer) from authenticated';
    execute 'revoke all on function public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz) from authenticated';
    execute 'grant execute on function public.scaler_whoami() to authenticated';
    execute 'grant execute on function public.scaler_query_approved(text, integer) to authenticated';
  end if;

  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'revoke all on function public.scaler_whoami() from service_role';
    execute 'revoke all on function public.scaler_query_approved(text, integer) from service_role';
    execute 'revoke all on function public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz) from service_role';
    execute 'grant execute on function public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz) to service_role';
  end if;
end;
$$;

comment on function public.scaler_whoami() is
  'Authenticated-only identity resolution; direct anon and service-role execution is revoked.';
comment on function public.scaler_query_approved(text, integer) is
  'Authenticated-only governed approved-current query; direct anon and service-role execution is revoked.';
comment on function public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz) is
  'Service-role-only ingestion; direct anon and authenticated execution is revoked.';
