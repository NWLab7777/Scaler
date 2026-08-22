set search_path = scaler, public, extensions;

revoke all on all functions in schema scaler from public;
alter default privileges in schema scaler revoke execute on functions from public;

do $$
declare
  role_name text;
begin
  foreach role_name in array array['anon', 'authenticated', 'service_role'] loop
    if exists (select 1 from pg_catalog.pg_roles where rolname = role_name) then
      execute format(
        'revoke all on all functions in schema scaler from %I',
        role_name
      );
    end if;
  end loop;
end;
$$;

select scaler.validate_export_relation_registry();
