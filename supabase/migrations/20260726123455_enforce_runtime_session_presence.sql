set search_path = scaler, public, extensions;

create function scaler.current_request_auth_session_id() returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  session_id_text text;
  claims_text text;
begin
  session_id_text := nullif(
    current_setting('request.jwt.claim.session_id', true), ''
  );
  if session_id_text is null then
    claims_text := nullif(current_setting('request.jwt.claims', true), '');
    if claims_text is not null then
      session_id_text := claims_text::jsonb ->> 'session_id';
    end if;
  end if;
  if session_id_text is null then
    return null;
  end if;
  return session_id_text::uuid;
exception
  when invalid_text_representation or invalid_parameter_value then
    return null;
end;
$$;

create function scaler.current_request_session_is_active() returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  request_subject uuid := scaler.current_request_auth_subject();
  request_session_id uuid := scaler.current_request_auth_session_id();
  session_exists boolean;
begin
  if request_subject is null
     or request_session_id is null
     or to_regclass('auth.sessions') is null then
    return false;
  end if;

  execute 'select exists (
    select 1 from auth.sessions where id = $1 and user_id = $2
  )'
  into session_exists
  using request_session_id, request_subject;

  return coalesce(session_exists, false);
exception
  when invalid_text_representation or invalid_parameter_value or undefined_table then
    return false;
end;
$$;

create or replace function scaler.require_request_actor_binding(p_actor_id uuid) returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  request_subject uuid;
  request_time timestamptz := statement_timestamp();
begin
  if current_database() = 'scaler_acceptance'
     and pg_has_role(session_user, 'pg_database_owner', 'member')
     and coalesce(
       current_setting('scaler.acceptance_actor_binding_mode', true),
       'fixture'
     ) <> 'enforce' then
    return;
  end if;

  request_subject := scaler.current_request_auth_subject();
  if not scaler.current_request_session_is_active()
     or request_subject is null
     or not exists (
       select 1
       from scaler.actor_auth_bindings binding
       where binding.actor_id = p_actor_id
         and binding.auth_user_id = request_subject
         and binding.identity_source = 'supabase_auth'
         and request_time >= binding.valid_from
         and request_time < binding.valid_until
     ) then
    raise exception 'approval actor requires an active bound Supabase session'
      using errcode = '42501';
  end if;
end;
$$;

create or replace function scaler.current_bound_actor() returns table (
  actor_id uuid,
  auth_user_id uuid,
  display_name text,
  actor_role text
)
language sql
stable
security definer
set search_path = ''
as $$
  select actor.actor_id, binding.auth_user_id, actor.display_name, actor.actor_role
  from scaler.actor_auth_bindings binding
  join scaler.actors actor using (actor_id)
  where scaler.current_request_session_is_active()
    and binding.auth_user_id = scaler.current_request_auth_subject()
    and binding.identity_source = 'supabase_auth'
    and statement_timestamp() >= binding.valid_from
    and statement_timestamp() < binding.valid_until
    and actor.actor_kind = 'human'
  order by binding.valid_from desc
  limit 1
$$;

create or replace function scaler.validate_runtime_query_execution() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not scaler.current_request_session_is_active()
     or new.auth_user_id <> scaler.current_request_auth_subject()
     or not exists (
       select 1 from scaler.actor_auth_bindings binding
       where binding.actor_id = new.actor_id
         and binding.auth_user_id = new.auth_user_id
         and binding.identity_source = 'supabase_auth'
         and new.executed_at >= binding.valid_from
         and new.executed_at < binding.valid_until
     )
     or not exists (
       select 1
       from scaler.runtime_capability_grant(
         new.actor_id, 'query', new.resource_scope, new.executed_at
       ) grant_row
       where grant_row.capability_grant_id = new.capability_grant_id
     ) then
    raise exception 'runtime query requires an active authenticated session and governed query grant'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function scaler.current_request_auth_session_id() from public;
revoke all on function scaler.current_request_session_is_active() from public;

comment on function scaler.current_request_session_is_active() is
  'Fail-closed correlation of the JWT session_id and subject to one live auth.sessions row.';
