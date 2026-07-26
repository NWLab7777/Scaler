set search_path = scaler, public, extensions;

create type scaler.runtime_query_grant_decision as enum ('approve', 'reject');

create table scaler.runtime_query_grant_requests (
  runtime_query_grant_request_id uuid primary key,
  capability_grant_id uuid not null unique,
  transition_id uuid not null unique,
  actor_id uuid not null references scaler.actors (actor_id)
    check (actor_id = '00000000-0000-0000-0000-000000000002'::uuid),
  resource_scope jsonb not null
    check (resource_scope = '{"scope":"approved_current"}'::jsonb),
  governance_scope text not null
    check (governance_scope = 'approved_current_only'),
  valid_from timestamptz not null,
  valid_to timestamptz not null,
  approval_deadline timestamptz not null,
  policy_version_id uuid not null
    check (policy_version_id = '8d7f0000-0000-4000-8000-000000000001'::uuid),
  requested_by_actor_id uuid not null references scaler.actors (actor_id)
    check (requested_by_actor_id = '00000000-0000-0000-0000-000000000002'::uuid),
  responsible_owner_actor_id uuid not null references scaler.actors (actor_id)
    check (responsible_owner_actor_id = '00000000-0000-0000-0000-000000000002'::uuid),
  requested_at timestamptz not null,
  request_payload_hash text not null
    check (request_payload_hash ~ '^[0-9a-f]{64}$'),
  rationale text not null check (btrim(rationale) <> ''),
  check (valid_from = requested_at),
  check (valid_to > valid_from),
  check (valid_to <= valid_from + interval '24 hours'),
  check (approval_deadline > requested_at),
  check (approval_deadline <= requested_at + interval '1 hour'),
  check (approval_deadline < valid_to)
);

create table scaler.runtime_query_grant_confirmations (
  runtime_query_grant_confirmation_id uuid primary key,
  runtime_query_grant_request_id uuid not null
    references scaler.runtime_query_grant_requests (runtime_query_grant_request_id),
  actor_id uuid not null references scaler.actors (actor_id),
  auth_user_id uuid not null,
  auth_session_id uuid not null,
  decision scaler.runtime_query_grant_decision not null,
  request_payload_hash text not null
    check (request_payload_hash ~ '^[0-9a-f]{64}$'),
  confirmed_at timestamptz not null,
  rationale text not null check (btrim(rationale) <> ''),
  unique (runtime_query_grant_request_id, actor_id)
);

create table scaler.runtime_query_grant_vote_links (
  runtime_query_grant_confirmation_id uuid primary key
    references scaler.runtime_query_grant_confirmations (
      runtime_query_grant_confirmation_id
    ),
  approval_vote_id uuid not null unique,
  constraint runtime_query_grant_vote_links_vote_fk
    foreign key (approval_vote_id)
    references scaler.approval_votes (approval_vote_id)
    deferrable initially deferred
);

create table scaler.runtime_query_grant_finalizations (
  runtime_query_grant_finalization_id uuid primary key,
  runtime_query_grant_request_id uuid not null unique
    references scaler.runtime_query_grant_requests (runtime_query_grant_request_id),
  transition_id uuid not null unique
    references scaler.governance_transitions (transition_id),
  capability_grant_id uuid not null unique
    references scaler.capability_grants (capability_grant_id),
  confirmation_ids uuid[] not null check (cardinality(confirmation_ids) = 2),
  finalized_by_actor_id uuid not null references scaler.actors (actor_id),
  finalized_auth_user_id uuid not null,
  finalized_auth_session_id uuid not null,
  finalized_at timestamptz not null,
  finalization_hash text not null unique
    check (finalization_hash ~ '^[0-9a-f]{64}$')
);

create function scaler.runtime_query_grant_request_payload_hash(
  p_runtime_query_grant_request_id uuid,
  p_capability_grant_id uuid,
  p_transition_id uuid,
  p_actor_id uuid,
  p_resource_scope jsonb,
  p_governance_scope text,
  p_valid_from timestamptz,
  p_valid_to timestamptz,
  p_approval_deadline timestamptz,
  p_policy_version_id uuid,
  p_requested_by_actor_id uuid,
  p_responsible_owner_actor_id uuid,
  p_requested_at timestamptz,
  p_rationale text
) returns text
language sql
immutable
strict
set search_path = ''
as $$
  select encode(extensions.digest(convert_to(jsonb_build_object(
    'runtime_query_grant_request_id', p_runtime_query_grant_request_id,
    'capability_grant_id', p_capability_grant_id,
    'transition_id', p_transition_id,
    'actor_id', p_actor_id,
    'resource_scope', p_resource_scope,
    'governance_scope', p_governance_scope,
    'valid_from_utc_binary', encode(pg_catalog.timestamptz_send(p_valid_from), 'hex'),
    'valid_to_utc_binary', encode(pg_catalog.timestamptz_send(p_valid_to), 'hex'),
    'approval_deadline_utc_binary', encode(pg_catalog.timestamptz_send(p_approval_deadline), 'hex'),
    'policy_version_id', p_policy_version_id,
    'requested_by_actor_id', p_requested_by_actor_id,
    'responsible_owner_actor_id', p_responsible_owner_actor_id,
    'requested_at_utc_binary', encode(pg_catalog.timestamptz_send(p_requested_at), 'hex'),
    'rationale', p_rationale
  )::text, 'UTF8'), 'sha256'), 'hex')
$$;

create function scaler.runtime_query_grant_finalization_hash(
  p_runtime_query_grant_finalization_id uuid,
  p_runtime_query_grant_request_id uuid,
  p_transition_id uuid,
  p_capability_grant_id uuid,
  p_confirmation_ids uuid[],
  p_finalized_by_actor_id uuid,
  p_finalized_auth_user_id uuid,
  p_finalized_auth_session_id uuid,
  p_finalized_at timestamptz
) returns text
language sql
immutable
strict
set search_path = ''
as $$
  select encode(extensions.digest(convert_to(jsonb_build_object(
    'runtime_query_grant_finalization_id', p_runtime_query_grant_finalization_id,
    'runtime_query_grant_request_id', p_runtime_query_grant_request_id,
    'transition_id', p_transition_id,
    'capability_grant_id', p_capability_grant_id,
    'confirmation_ids', to_jsonb(p_confirmation_ids),
    'finalized_by_actor_id', p_finalized_by_actor_id,
    'finalized_auth_user_id', p_finalized_auth_user_id,
    'finalized_auth_session_id', p_finalized_auth_session_id,
    'finalized_at_utc_binary', encode(pg_catalog.timestamptz_send(p_finalized_at), 'hex')
  )::text, 'UTF8'), 'sha256'), 'hex')
$$;

create function scaler.validate_runtime_query_grant_request() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.request_payload_hash <> scaler.runtime_query_grant_request_payload_hash(
    new.runtime_query_grant_request_id,
    new.capability_grant_id,
    new.transition_id,
    new.actor_id,
    new.resource_scope,
    new.governance_scope,
    new.valid_from,
    new.valid_to,
    new.approval_deadline,
    new.policy_version_id,
    new.requested_by_actor_id,
    new.responsible_owner_actor_id,
    new.requested_at,
    new.rationale
  ) then
    raise exception 'runtime query grant request payload hash mismatch'
      using errcode = '22000';
  end if;

  if not exists (
    select 1 from scaler.actors actor
    where actor.actor_id = new.actor_id
      and actor.actor_kind = 'human'
      and actor.actor_role = 'cto'
  ) then
    raise exception 'runtime trial query grant subject must be the human CTO'
      using errcode = '42501';
  end if;

  if (
    select count(*)
    from scaler.actor_auth_bindings binding
    where binding.actor_id in (
      '00000000-0000-0000-0000-000000000001'::uuid,
      '00000000-0000-0000-0000-000000000002'::uuid
    )
      and binding.identity_source = 'supabase_auth'
      and new.requested_at >= binding.valid_from
      and new.requested_at < binding.valid_until
  ) <> 2 then
    raise exception 'runtime query grant request requires current CEO and CTO Auth bindings'
      using errcode = '42501';
  end if;

  if exists (
    select 1
    from scaler.capability_grants capability_grant
    where capability_grant.actor_id = new.actor_id
      and capability_grant.mcp_capability = 'query'
      and capability_grant.status = 'active'
      and tstzrange(capability_grant.valid_from, capability_grant.valid_to, '[)')
        && tstzrange(new.valid_from, new.valid_to, '[)')
  ) then
    raise exception 'runtime query grant request overlaps an active query grant'
      using errcode = '23P01';
  end if;

  if exists (
    select 1
    from scaler.runtime_query_grant_requests prior
    where prior.actor_id = new.actor_id
      and tstzrange(prior.valid_from, prior.valid_to, '[)')
        && tstzrange(new.valid_from, new.valid_to, '[)')
      and not exists (
        select 1 from scaler.runtime_query_grant_finalizations finalization
        where finalization.runtime_query_grant_request_id =
          prior.runtime_query_grant_request_id
      )
      and not exists (
        select 1 from scaler.runtime_query_grant_confirmations confirmation
        where confirmation.runtime_query_grant_request_id =
          prior.runtime_query_grant_request_id
          and confirmation.decision = 'reject'
      )
      and new.requested_at < prior.approval_deadline
  ) then
    raise exception 'runtime query grant request overlaps a pending request'
      using errcode = '23P01';
  end if;

  return new;
end;
$$;

create function scaler.validate_runtime_query_grant_confirmation() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  request_row scaler.runtime_query_grant_requests%rowtype;
  actor_row record;
begin
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('scaler:runtime-query-grant:cto', 0)
  );

  select * into strict request_row
  from scaler.runtime_query_grant_requests
  where runtime_query_grant_request_id = new.runtime_query_grant_request_id;

  select * into actor_row from scaler.current_bound_actor();
  if actor_row.actor_id is null
     or actor_row.actor_id not in (
       '00000000-0000-0000-0000-000000000001'::uuid,
       '00000000-0000-0000-0000-000000000002'::uuid
     )
     or new.actor_id <> actor_row.actor_id
     or new.auth_user_id <> scaler.current_request_auth_subject()
     or new.auth_session_id <> scaler.current_request_auth_session_id()
     or not scaler.current_request_session_is_active() then
    raise exception 'query grant confirmation requires an active bound CEO or CTO session'
      using errcode = '42501';
  end if;

  if new.request_payload_hash <> request_row.request_payload_hash then
    raise exception 'query grant confirmation payload hash mismatch'
      using errcode = '22000';
  end if;

  if new.confirmed_at < request_row.requested_at
     or new.confirmed_at >= request_row.approval_deadline then
    raise exception 'query grant confirmation is outside the approval window'
      using errcode = '55000';
  end if;

  if exists (
    select 1 from scaler.runtime_query_grant_finalizations finalization
    where finalization.runtime_query_grant_request_id =
      new.runtime_query_grant_request_id
  ) then
    raise exception 'query grant request is already finalized'
      using errcode = '55000';
  end if;

  return new;
end;
$$;

drop trigger approval_votes_authenticated_actor_validate
on scaler.approval_votes;

create function scaler.validate_authenticated_approval_vote() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  confirmation_row scaler.runtime_query_grant_confirmations%rowtype;
  request_row scaler.runtime_query_grant_requests%rowtype;
  expected_requirement_keys text[];
begin
  select confirmation.* into confirmation_row
  from scaler.runtime_query_grant_vote_links link
  join scaler.runtime_query_grant_confirmations confirmation using (
    runtime_query_grant_confirmation_id
  )
  where link.approval_vote_id = new.approval_vote_id;

  if confirmation_row.runtime_query_grant_confirmation_id is null then
    perform scaler.require_request_actor_binding(new.approver_actor_id);
    return new;
  end if;

  select * into strict request_row
  from scaler.runtime_query_grant_requests
  where runtime_query_grant_request_id =
    confirmation_row.runtime_query_grant_request_id;

  expected_requirement_keys := case confirmation_row.actor_id
    when '00000000-0000-0000-0000-000000000001'::uuid
      then array['base:cross_representative']
    when '00000000-0000-0000-0000-000000000002'::uuid
      then array['base:owner']
    else null
  end;

  if confirmation_row.decision <> 'approve'
     or new.transition_id <> request_row.transition_id
     or new.approver_actor_id <> confirmation_row.actor_id
     or new.outcome <> confirmation_row.decision::text
     or new.satisfies_requirement_keys is distinct from expected_requirement_keys
     or new.decided_at <> confirmation_row.confirmed_at
     or new.rationale <> confirmation_row.rationale then
    raise exception 'ApprovalVote differs from its authenticated query grant confirmation'
      using errcode = '42501';
  end if;

  return new;
end;
$$;

create trigger approval_votes_authenticated_actor_validate
before insert on scaler.approval_votes
for each row execute function scaler.validate_authenticated_approval_vote();

create function scaler.validate_runtime_query_grant_finalization() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  request_row scaler.runtime_query_grant_requests%rowtype;
  expected_confirmation_ids uuid[];
begin
  select * into strict request_row
  from scaler.runtime_query_grant_requests
  where runtime_query_grant_request_id = new.runtime_query_grant_request_id;

  select array_agg(
    confirmation.runtime_query_grant_confirmation_id
    order by confirmation.actor_id
  ) into expected_confirmation_ids
  from scaler.runtime_query_grant_confirmations confirmation
  where confirmation.runtime_query_grant_request_id =
    new.runtime_query_grant_request_id
    and confirmation.decision = 'approve';

  if new.transition_id <> request_row.transition_id
     or new.capability_grant_id <> request_row.capability_grant_id
     or new.confirmation_ids is distinct from expected_confirmation_ids
     or new.finalized_by_actor_id not in (
       '00000000-0000-0000-0000-000000000001'::uuid,
       '00000000-0000-0000-0000-000000000002'::uuid
     )
     or new.finalized_auth_user_id <> scaler.current_request_auth_subject()
     or new.finalized_auth_session_id <> scaler.current_request_auth_session_id()
     or not scaler.current_request_session_is_active()
     or new.finalization_hash <> scaler.runtime_query_grant_finalization_hash(
       new.runtime_query_grant_finalization_id,
       new.runtime_query_grant_request_id,
       new.transition_id,
       new.capability_grant_id,
       new.confirmation_ids,
       new.finalized_by_actor_id,
       new.finalized_auth_user_id,
       new.finalized_auth_session_id,
       new.finalized_at
     ) then
    raise exception 'runtime query grant finalization payload is invalid'
      using errcode = '42501';
  end if;

  perform scaler.require_request_actor_binding(new.finalized_by_actor_id);
  return new;
end;
$$;

create function scaler.runtime_query_grant_summary(
  p_runtime_query_grant_request_id uuid,
  p_caller_actor_id uuid
) returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'request_id', request.runtime_query_grant_request_id,
    'capability', 'query',
    'subject_role', 'cto',
    'resource_scope', request.resource_scope,
    'governance_scope', request.governance_scope,
    'valid_from', request.valid_from,
    'valid_to', request.valid_to,
    'approval_deadline', request.approval_deadline,
    'request_payload_hash', request.request_payload_hash,
    'rationale', request.rationale,
    'caller_role', actor.actor_role,
    'caller_decision', (
      select confirmation.decision::text
      from scaler.runtime_query_grant_confirmations confirmation
      where confirmation.runtime_query_grant_request_id =
        request.runtime_query_grant_request_id
        and confirmation.actor_id = p_caller_actor_id
    ),
    'approvals_received', (
      select count(*)
      from scaler.runtime_query_grant_confirmations confirmation
      where confirmation.runtime_query_grant_request_id =
        request.runtime_query_grant_request_id
        and confirmation.decision = 'approve'
    ),
    'rejections_received', (
      select count(*)
      from scaler.runtime_query_grant_confirmations confirmation
      where confirmation.runtime_query_grant_request_id =
        request.runtime_query_grant_request_id
        and confirmation.decision = 'reject'
    ),
    'required_approvals', 2,
    'finalized', exists (
      select 1 from scaler.runtime_query_grant_finalizations finalization
      where finalization.runtime_query_grant_request_id =
        request.runtime_query_grant_request_id
    ),
    'grant_active', exists (
      select 1 from scaler.capability_grants capability_grant
      where capability_grant.capability_grant_id = request.capability_grant_id
        and capability_grant.status = 'active'
        and statement_timestamp() >= capability_grant.valid_from
        and statement_timestamp() < capability_grant.valid_to
    )
  )
  from scaler.runtime_query_grant_requests request
  join scaler.actors actor on actor.actor_id = p_caller_actor_id
  where request.runtime_query_grant_request_id = p_runtime_query_grant_request_id
    and p_caller_actor_id in (
      '00000000-0000-0000-0000-000000000001'::uuid,
      '00000000-0000-0000-0000-000000000002'::uuid
    )
$$;

create function scaler.finalize_runtime_query_grant(
  p_runtime_query_grant_request_id uuid,
  p_finalized_by_actor_id uuid,
  p_finalized_auth_user_id uuid,
  p_finalized_auth_session_id uuid,
  p_finalized_at timestamptz
) returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  request_row scaler.runtime_query_grant_requests%rowtype;
  confirmation_row scaler.runtime_query_grant_confirmations%rowtype;
  confirmation_ids uuid[];
  finalization_id uuid := extensions.gen_random_uuid();
  approval_vote_id uuid;
begin
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('scaler:runtime-query-grant:cto', 0)
  );

  select * into strict request_row
  from scaler.runtime_query_grant_requests
  where runtime_query_grant_request_id = p_runtime_query_grant_request_id
  for update;

  if exists (
    select 1 from scaler.runtime_query_grant_finalizations finalization
    where finalization.runtime_query_grant_request_id =
      p_runtime_query_grant_request_id
  ) then
    return;
  end if;

  if p_finalized_at >= request_row.approval_deadline
     or p_finalized_at >= request_row.valid_to
     or exists (
       select 1 from scaler.runtime_query_grant_confirmations confirmation
       where confirmation.runtime_query_grant_request_id =
         p_runtime_query_grant_request_id
         and confirmation.decision = 'reject'
     )
     or (
       select count(*)
       from scaler.runtime_query_grant_confirmations confirmation
       where confirmation.runtime_query_grant_request_id =
         p_runtime_query_grant_request_id
         and confirmation.decision = 'approve'
         and confirmation.actor_id in (
           '00000000-0000-0000-0000-000000000001'::uuid,
           '00000000-0000-0000-0000-000000000002'::uuid
         )
     ) <> 2 then
    raise exception 'runtime query grant does not have two timely representative approvals'
      using errcode = '42501';
  end if;

  if exists (
    select 1 from scaler.capability_grants capability_grant
    where capability_grant.actor_id = request_row.actor_id
      and capability_grant.mcp_capability = 'query'
      and capability_grant.status = 'active'
      and tstzrange(capability_grant.valid_from, capability_grant.valid_to, '[)')
        && tstzrange(request_row.valid_from, request_row.valid_to, '[)')
  ) then
    raise exception 'runtime query grant overlaps an active query grant'
      using errcode = '23P01';
  end if;

  insert into scaler.governance_transitions (
    transition_id,
    target_ref,
    from_status,
    to_status,
    requested_by_actor_id,
    responsible_owner_actor_id,
    policy_version_id,
    requested_at,
    effective_at,
    rationale,
    operation_outcome
  ) values (
    request_row.transition_id,
    'CapabilityGrant:' || request_row.capability_grant_id::text,
    'candidate',
    'approved',
    request_row.requested_by_actor_id,
    request_row.responsible_owner_actor_id,
    request_row.policy_version_id,
    request_row.requested_at,
    p_finalized_at,
    request_row.rationale,
    'PASS'
  );

  for confirmation_row in
    select *
    from scaler.runtime_query_grant_confirmations confirmation
    where confirmation.runtime_query_grant_request_id =
      p_runtime_query_grant_request_id
      and confirmation.decision = 'approve'
    order by confirmation.actor_id
  loop
    approval_vote_id := extensions.gen_random_uuid();

    insert into scaler.runtime_query_grant_vote_links (
      runtime_query_grant_confirmation_id,
      approval_vote_id
    ) values (
      confirmation_row.runtime_query_grant_confirmation_id,
      approval_vote_id
    );

    insert into scaler.approval_votes (
      approval_vote_id,
      transition_id,
      approver_actor_id,
      approver_role,
      outcome,
      satisfies_requirement_keys,
      decided_at,
      rationale
    ) values (
      approval_vote_id,
      request_row.transition_id,
      confirmation_row.actor_id,
      (select actor_role from scaler.actors
       where actor_id = confirmation_row.actor_id),
      'approve',
      case confirmation_row.actor_id
        when '00000000-0000-0000-0000-000000000001'::uuid
          then array['base:cross_representative']
        else array['base:owner']
      end,
      confirmation_row.confirmed_at,
      confirmation_row.rationale
    );
  end loop;

  insert into scaler.capability_grants (
    capability_grant_id,
    actor_id,
    mcp_capability,
    resource_scope,
    governance_scope,
    valid_from,
    valid_to,
    policy_version_id,
    granted_by_transition_id,
    status
  ) values (
    request_row.capability_grant_id,
    request_row.actor_id,
    'query',
    request_row.resource_scope,
    request_row.governance_scope,
    request_row.valid_from,
    request_row.valid_to,
    request_row.policy_version_id,
    request_row.transition_id,
    'active'
  );

  select array_agg(
    confirmation.runtime_query_grant_confirmation_id
    order by confirmation.actor_id
  ) into confirmation_ids
  from scaler.runtime_query_grant_confirmations confirmation
  where confirmation.runtime_query_grant_request_id =
    p_runtime_query_grant_request_id
    and confirmation.decision = 'approve';

  insert into scaler.runtime_query_grant_finalizations (
    runtime_query_grant_finalization_id,
    runtime_query_grant_request_id,
    transition_id,
    capability_grant_id,
    confirmation_ids,
    finalized_by_actor_id,
    finalized_auth_user_id,
    finalized_auth_session_id,
    finalized_at,
    finalization_hash
  ) values (
    finalization_id,
    p_runtime_query_grant_request_id,
    request_row.transition_id,
    request_row.capability_grant_id,
    confirmation_ids,
    p_finalized_by_actor_id,
    p_finalized_auth_user_id,
    p_finalized_auth_session_id,
    p_finalized_at,
    scaler.runtime_query_grant_finalization_hash(
      finalization_id,
      p_runtime_query_grant_request_id,
      request_row.transition_id,
      request_row.capability_grant_id,
      confirmation_ids,
      p_finalized_by_actor_id,
      p_finalized_auth_user_id,
      p_finalized_auth_session_id,
      p_finalized_at
    )
  );
end;
$$;

create function public.scaler_request_query_grant(
  p_rationale text
) returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  actor_row record;
  request_id uuid := extensions.gen_random_uuid();
  capability_grant_id uuid := extensions.gen_random_uuid();
  transition_id uuid := extensions.gen_random_uuid();
  requested_at timestamptz := statement_timestamp();
  valid_to timestamptz := requested_at + interval '24 hours';
  approval_deadline timestamptz := requested_at + interval '1 hour';
  scope jsonb := '{"scope":"approved_current"}'::jsonb;
  governance_scope text := 'approved_current_only';
  policy_version_id uuid := '8d7f0000-0000-4000-8000-000000000001'::uuid;
  normalized_rationale text := btrim(coalesce(p_rationale, ''));
begin
  select * into actor_row from scaler.current_bound_actor();
  if actor_row.actor_id is distinct from
     '00000000-0000-0000-0000-000000000002'::uuid then
    raise exception 'only the authenticated CTO may request the trial query grant'
      using errcode = '42501';
  end if;
  if normalized_rationale = '' or length(normalized_rationale) > 1000 then
    raise exception 'query grant request rationale must contain 1 to 1000 characters'
      using errcode = '22000';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('scaler:runtime-query-grant:cto', 0)
  );

  insert into scaler.runtime_query_grant_requests (
    runtime_query_grant_request_id,
    capability_grant_id,
    transition_id,
    actor_id,
    resource_scope,
    governance_scope,
    valid_from,
    valid_to,
    approval_deadline,
    policy_version_id,
    requested_by_actor_id,
    responsible_owner_actor_id,
    requested_at,
    request_payload_hash,
    rationale
  ) values (
    request_id,
    capability_grant_id,
    transition_id,
    actor_row.actor_id,
    scope,
    governance_scope,
    requested_at,
    valid_to,
    approval_deadline,
    policy_version_id,
    actor_row.actor_id,
    actor_row.actor_id,
    requested_at,
    scaler.runtime_query_grant_request_payload_hash(
      request_id,
      capability_grant_id,
      transition_id,
      actor_row.actor_id,
      scope,
      governance_scope,
      requested_at,
      valid_to,
      approval_deadline,
      policy_version_id,
      actor_row.actor_id,
      actor_row.actor_id,
      requested_at,
      normalized_rationale
    ),
    normalized_rationale
  );

  return scaler.runtime_query_grant_summary(request_id, actor_row.actor_id);
end;
$$;

create function public.scaler_review_query_grant(
  p_request_id uuid
) returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  actor_row record;
  result jsonb;
begin
  select * into actor_row from scaler.current_bound_actor();
  if actor_row.actor_id is null or actor_row.actor_id not in (
    '00000000-0000-0000-0000-000000000001'::uuid,
    '00000000-0000-0000-0000-000000000002'::uuid
  ) then
    raise exception 'only an authenticated CEO or CTO may review query grants'
      using errcode = '42501';
  end if;

  result := scaler.runtime_query_grant_summary(p_request_id, actor_row.actor_id);
  if result is null then
    raise exception 'query grant request is unavailable'
      using errcode = '42501';
  end if;
  return result;
end;
$$;

create function public.scaler_confirm_query_grant(
  p_request_id uuid,
  p_decision text,
  p_rationale text
) returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  actor_row record;
  request_row scaler.runtime_query_grant_requests%rowtype;
  decision scaler.runtime_query_grant_decision;
  normalized_rationale text := btrim(coalesce(p_rationale, ''));
  confirmed_at timestamptz := statement_timestamp();
begin
  select * into actor_row from scaler.current_bound_actor();
  if actor_row.actor_id is null or actor_row.actor_id not in (
    '00000000-0000-0000-0000-000000000001'::uuid,
    '00000000-0000-0000-0000-000000000002'::uuid
  ) then
    raise exception 'only an authenticated CEO or CTO may confirm query grants'
      using errcode = '42501';
  end if;
  if p_decision is null or p_decision not in ('approve', 'reject') then
    raise exception 'query grant decision must be approve or reject'
      using errcode = '22000';
  end if;
  if normalized_rationale = '' or length(normalized_rationale) > 1000 then
    raise exception 'query grant confirmation rationale must contain 1 to 1000 characters'
      using errcode = '22000';
  end if;

  decision := p_decision::scaler.runtime_query_grant_decision;
  select * into strict request_row
  from scaler.runtime_query_grant_requests
  where runtime_query_grant_request_id = p_request_id
  for update;

  insert into scaler.runtime_query_grant_confirmations (
    runtime_query_grant_confirmation_id,
    runtime_query_grant_request_id,
    actor_id,
    auth_user_id,
    auth_session_id,
    decision,
    request_payload_hash,
    confirmed_at,
    rationale
  ) values (
    extensions.gen_random_uuid(),
    p_request_id,
    actor_row.actor_id,
    scaler.current_request_auth_subject(),
    scaler.current_request_auth_session_id(),
    decision,
    request_row.request_payload_hash,
    confirmed_at,
    normalized_rationale
  );

  if decision = 'approve'
     and not exists (
       select 1 from scaler.runtime_query_grant_confirmations confirmation
       where confirmation.runtime_query_grant_request_id = p_request_id
         and confirmation.decision = 'reject'
     )
     and (
       select count(*) from scaler.runtime_query_grant_confirmations confirmation
       where confirmation.runtime_query_grant_request_id = p_request_id
         and confirmation.decision = 'approve'
         and confirmation.actor_id in (
           '00000000-0000-0000-0000-000000000001'::uuid,
           '00000000-0000-0000-0000-000000000002'::uuid
         )
     ) = 2 then
    perform scaler.finalize_runtime_query_grant(
      p_request_id,
      actor_row.actor_id,
      scaler.current_request_auth_subject(),
      scaler.current_request_auth_session_id(),
      confirmed_at
    );
  end if;

  return scaler.runtime_query_grant_summary(p_request_id, actor_row.actor_id);
end;
$$;

create trigger runtime_query_grant_requests_validate
before insert on scaler.runtime_query_grant_requests
for each row execute function scaler.validate_runtime_query_grant_request();

create trigger runtime_query_grant_requests_reject_mutation
before update or delete on scaler.runtime_query_grant_requests
for each row execute function scaler.reject_mutation();

create trigger runtime_query_grant_confirmations_validate
before insert on scaler.runtime_query_grant_confirmations
for each row execute function scaler.validate_runtime_query_grant_confirmation();

create trigger runtime_query_grant_confirmations_reject_mutation
before update or delete on scaler.runtime_query_grant_confirmations
for each row execute function scaler.reject_mutation();

create trigger runtime_query_grant_vote_links_reject_mutation
before update or delete on scaler.runtime_query_grant_vote_links
for each row execute function scaler.reject_mutation();

create trigger runtime_query_grant_finalizations_validate
before insert on scaler.runtime_query_grant_finalizations
for each row execute function scaler.validate_runtime_query_grant_finalization();

create trigger runtime_query_grant_finalizations_reject_mutation
before update or delete on scaler.runtime_query_grant_finalizations
for each row execute function scaler.reject_mutation();

alter table scaler.runtime_query_grant_requests enable row level security;
alter table scaler.runtime_query_grant_confirmations enable row level security;
alter table scaler.runtime_query_grant_vote_links enable row level security;
alter table scaler.runtime_query_grant_finalizations enable row level security;

insert into scaler.export_relation_registry (
  relation_name, relation_scope, primary_key_columns, rationale
) values
  ('runtime_query_grant_requests', 'authoritative',
   array['runtime_query_grant_request_id'],
   'Append-only 24-hour approved-current query grant requests owned by the CTO.'),
  ('runtime_query_grant_confirmations', 'authoritative',
   array['runtime_query_grant_confirmation_id'],
   'Append-only CEO and CTO decisions captured from separate active bound Auth sessions.'),
  ('runtime_query_grant_vote_links', 'authoritative',
   array['runtime_query_grant_confirmation_id'],
   'Immutable lineage from authenticated confirmations to materialized ApprovalVote records.'),
  ('runtime_query_grant_finalizations', 'authoritative',
   array['runtime_query_grant_finalization_id'],
   'Atomic materialization record joining two authenticated confirmations to one transition and grant.');

revoke all on scaler.runtime_query_grant_requests from public;
revoke all on scaler.runtime_query_grant_confirmations from public;
revoke all on scaler.runtime_query_grant_vote_links from public;
revoke all on scaler.runtime_query_grant_finalizations from public;
revoke all on function scaler.runtime_query_grant_request_payload_hash(
  uuid, uuid, uuid, uuid, jsonb, text, timestamptz, timestamptz,
  timestamptz, uuid, uuid, uuid, timestamptz, text
) from public;
revoke all on function scaler.runtime_query_grant_finalization_hash(
  uuid, uuid, uuid, uuid, uuid[], uuid, uuid, uuid, timestamptz
) from public;
revoke all on function scaler.validate_runtime_query_grant_request() from public;
revoke all on function scaler.validate_runtime_query_grant_confirmation() from public;
revoke all on function scaler.validate_authenticated_approval_vote() from public;
revoke all on function scaler.validate_runtime_query_grant_finalization() from public;
revoke all on function scaler.runtime_query_grant_summary(uuid, uuid) from public;
revoke all on function scaler.finalize_runtime_query_grant(
  uuid, uuid, uuid, uuid, timestamptz
) from public;
revoke all on function public.scaler_request_query_grant(text) from public;
revoke all on function public.scaler_review_query_grant(uuid) from public;
revoke all on function public.scaler_confirm_query_grant(uuid, text, text) from public;

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    revoke all on function public.scaler_request_query_grant(text) from anon;
    revoke all on function public.scaler_review_query_grant(uuid) from anon;
    revoke all on function public.scaler_confirm_query_grant(uuid, text, text) from anon;
  end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    grant execute on function public.scaler_request_query_grant(text) to authenticated;
    grant execute on function public.scaler_review_query_grant(uuid) to authenticated;
    grant execute on function public.scaler_confirm_query_grant(uuid, text, text) to authenticated;
  end if;
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    revoke all on function public.scaler_request_query_grant(text) from service_role;
    revoke all on function public.scaler_review_query_grant(uuid) from service_role;
    revoke all on function public.scaler_confirm_query_grant(uuid, text, text) from service_role;
  end if;
end;
$$;

comment on table scaler.runtime_query_grant_requests is
  'Immutable requests for one CTO-owned, approved-current-only, maximum-24-hour query grant.';
comment on table scaler.runtime_query_grant_confirmations is
  'Immutable approve or reject decisions captured independently from active bound CEO and CTO sessions.';
comment on table scaler.runtime_query_grant_vote_links is
  'Immutable lineage from authenticated query-grant confirmations to the ApprovalVote rows materialized during finalization.';
comment on table scaler.runtime_query_grant_finalizations is
  'Atomic proof that two authenticated approvals produced exactly one GovernanceTransition and CapabilityGrant.';
comment on function public.scaler_request_query_grant(text) is
  'Authenticated CTO-only creation of a 24-hour approved-current trial query-grant request.';
comment on function public.scaler_review_query_grant(uuid) is
  'Authenticated CEO/CTO read of one exact query-grant request and its decision state.';
comment on function public.scaler_confirm_query_grant(uuid, text, text) is
  'Authenticated append-only CEO/CTO decision; the second approval atomically materializes the governed query grant.';
