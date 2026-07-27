set search_path = scaler, public, extensions;

create type scaler.runtime_proposal_grant_decision as enum ('approve', 'reject');

create table scaler.runtime_proposal_grant_requests (
  runtime_proposal_grant_request_id uuid primary key,
  capability_grant_id uuid not null unique,
  transition_id uuid not null unique,
  actor_id uuid not null references scaler.actors (actor_id),
  resource_scope jsonb not null check (
    resource_scope = '{"scope":"candidate_only","importance_min":30,"importance_max":69,"confidentiality_active":false,"legal_risk_active":false,"edit_restriction_active":false,"finance_scope":false,"security_scope":false}'::jsonb
  ),
  governance_scope text not null check (governance_scope = 'candidate_create_only'),
  valid_from timestamptz not null,
  valid_to timestamptz not null,
  approval_deadline timestamptz not null,
  policy_version_id uuid not null check (
    policy_version_id = '8d7f0000-0000-4000-8000-000000000002'::uuid
  ),
  requested_by_actor_id uuid not null references scaler.actors (actor_id),
  responsible_owner_actor_id uuid not null references scaler.actors (actor_id),
  requested_at timestamptz not null,
  request_payload_hash text not null check (request_payload_hash ~ '^[0-9a-f]{64}$'),
  rationale text not null check (btrim(rationale) <> ''),
  check (actor_id = requested_by_actor_id),
  check (actor_id = responsible_owner_actor_id),
  check (valid_from = requested_at),
  check (valid_to > valid_from),
  check (valid_to <= valid_from + interval '30 days'),
  check (approval_deadline > requested_at),
  check (approval_deadline <= requested_at + interval '24 hours'),
  check (approval_deadline < valid_to)
);

create table scaler.runtime_proposal_grant_confirmations (
  runtime_proposal_grant_confirmation_id uuid primary key,
  runtime_proposal_grant_request_id uuid not null references
    scaler.runtime_proposal_grant_requests (runtime_proposal_grant_request_id),
  actor_id uuid not null references scaler.actors (actor_id),
  auth_user_id uuid not null,
  auth_session_id uuid not null,
  decision scaler.runtime_proposal_grant_decision not null,
  request_payload_hash text not null check (request_payload_hash ~ '^[0-9a-f]{64}$'),
  approval_vote_id uuid unique,
  confirmed_at timestamptz not null,
  rationale text not null check (btrim(rationale) <> ''),
  unique (runtime_proposal_grant_request_id, actor_id),
  check ((decision = 'approve') = (approval_vote_id is not null)),
  constraint runtime_proposal_grant_confirmations_vote_fk
    foreign key (approval_vote_id) references scaler.approval_votes (approval_vote_id)
    deferrable initially deferred
);

create table scaler.runtime_proposal_grant_finalizations (
  runtime_proposal_grant_finalization_id uuid primary key,
  runtime_proposal_grant_request_id uuid not null unique references
    scaler.runtime_proposal_grant_requests (runtime_proposal_grant_request_id),
  transition_id uuid not null unique references scaler.governance_transitions (transition_id),
  capability_grant_id uuid not null unique references scaler.capability_grants (capability_grant_id),
  confirmation_id uuid not null unique references
    scaler.runtime_proposal_grant_confirmations (runtime_proposal_grant_confirmation_id),
  finalized_by_actor_id uuid not null references scaler.actors (actor_id),
  finalized_auth_user_id uuid not null,
  finalized_auth_session_id uuid not null,
  finalized_at timestamptz not null,
  finalization_hash text not null unique check (finalization_hash ~ '^[0-9a-f]{64}$')
);

create table scaler.runtime_knowledge_proposal_intents (
  runtime_knowledge_proposal_intent_id uuid primary key,
  proposal_id uuid not null unique,
  actor_id uuid not null references scaler.actors (actor_id),
  auth_user_id uuid not null,
  auth_session_id uuid not null,
  capability_grant_id uuid not null references scaler.capability_grants (capability_grant_id),
  resource_scope jsonb not null check (
    resource_scope = '{"scope":"candidate_only","importance_min":30,"importance_max":69,"confidentiality_active":false,"legal_risk_active":false,"edit_restriction_active":false,"finance_scope":false,"security_scope":false}'::jsonb
  ),
  proposal_kind text not null check (proposal_kind in (
    'claim', 'relationship', 'plan', 'meeting', 'activity', 'external_signal',
    'structure_proposal', 'other'
  )),
  section_slug text not null check (section_slug ~ '^[a-z][a-z0-9_]{1,63}$'),
  title text not null check (btrim(title) <> '' and length(title) <= 300),
  content text not null check (btrim(content) <> '' and length(content) <= 30000),
  epistemic_status scaler.epistemic_status not null,
  importance smallint not null check (importance between 30 and 69),
  confidentiality_active boolean not null check (not confidentiality_active),
  legal_risk_active boolean not null check (not legal_risk_active),
  edit_restriction_active boolean not null check (not edit_restriction_active),
  finance_scope boolean not null check (not finance_scope),
  security_scope boolean not null check (not security_scope),
  source_note text check (source_note is null or length(source_note) <= 2000),
  canonical_payload jsonb not null,
  canonical_payload_text text not null,
  content_hash text not null check (content_hash ~ '^[0-9a-f]{64}$'),
  byte_length bigint not null check (byte_length > 0),
  storage_object_path text not null unique,
  prepared_at timestamptz not null,
  check (canonical_payload_text::jsonb = canonical_payload),
  check (canonical_payload_text = canonical_payload::text),
  check (byte_length = octet_length(canonical_payload_text)),
  check (storage_object_path = 'mcp-proposals/' || actor_id::text || '/' || proposal_id::text || '/' || content_hash || '.json')
);

create table scaler.runtime_knowledge_proposals (
  runtime_knowledge_proposal_id uuid primary key,
  runtime_knowledge_proposal_intent_id uuid not null unique references
    scaler.runtime_knowledge_proposal_intents (runtime_knowledge_proposal_intent_id),
  actor_id uuid not null references scaler.actors (actor_id),
  auth_user_id uuid not null,
  auth_session_id uuid not null,
  capability_grant_id uuid not null references scaler.capability_grants (capability_grant_id),
  source_revision_id uuid not null unique references scaler.source_revisions (source_revision_id),
  source_span_id uuid not null unique references scaler.source_spans (source_span_id),
  proposal_kind text not null,
  section_slug text not null,
  title text not null,
  content text not null,
  epistemic_status scaler.epistemic_status not null,
  governance_status scaler.governance_status not null check (governance_status = 'candidate'),
  importance smallint not null check (importance between 30 and 69),
  confidentiality_active boolean not null check (not confidentiality_active),
  legal_risk_active boolean not null check (not legal_risk_active),
  edit_restriction_active boolean not null check (not edit_restriction_active),
  finance_scope boolean not null check (not finance_scope),
  security_scope boolean not null check (not security_scope),
  created_at timestamptz not null
);

create index runtime_proposal_grant_requests_actor_idx
  on scaler.runtime_proposal_grant_requests (actor_id, requested_at desc);
create index runtime_proposal_grant_confirmations_request_idx
  on scaler.runtime_proposal_grant_confirmations (runtime_proposal_grant_request_id, confirmed_at);
create index runtime_knowledge_proposal_intents_actor_idx
  on scaler.runtime_knowledge_proposal_intents (actor_id, prepared_at desc);
create index runtime_knowledge_proposals_actor_idx
  on scaler.runtime_knowledge_proposals (actor_id, created_at desc);
create index runtime_knowledge_proposals_section_idx
  on scaler.runtime_knowledge_proposals (section_slug, created_at desc);

create function scaler.runtime_proposal_scope() returns jsonb
language sql
immutable
set search_path = ''
as $$
  select '{"scope":"candidate_only","importance_min":30,"importance_max":69,"confidentiality_active":false,"legal_risk_active":false,"edit_restriction_active":false,"finance_scope":false,"security_scope":false}'::jsonb
$$;

create function scaler.runtime_proposal_grant_request_payload_hash(
  p_request_id uuid,
  p_capability_grant_id uuid,
  p_transition_id uuid,
  p_actor_id uuid,
  p_resource_scope jsonb,
  p_governance_scope text,
  p_valid_from timestamptz,
  p_valid_to timestamptz,
  p_approval_deadline timestamptz,
  p_policy_version_id uuid,
  p_requested_at timestamptz,
  p_rationale text
) returns text
language sql
immutable
strict
set search_path = ''
as $$
  select encode(extensions.digest(convert_to(jsonb_build_object(
    'request_id', p_request_id,
    'capability_grant_id', p_capability_grant_id,
    'transition_id', p_transition_id,
    'actor_id', p_actor_id,
    'resource_scope', p_resource_scope,
    'governance_scope', p_governance_scope,
    'valid_from_utc_binary', encode(pg_catalog.timestamptz_send(p_valid_from), 'hex'),
    'valid_to_utc_binary', encode(pg_catalog.timestamptz_send(p_valid_to), 'hex'),
    'approval_deadline_utc_binary', encode(pg_catalog.timestamptz_send(p_approval_deadline), 'hex'),
    'policy_version_id', p_policy_version_id,
    'requested_at_utc_binary', encode(pg_catalog.timestamptz_send(p_requested_at), 'hex'),
    'rationale', p_rationale
  )::text, 'UTF8'), 'sha256'), 'hex')
$$;

create function scaler.runtime_proposal_grant_finalization_hash(
  p_finalization_id uuid,
  p_request_id uuid,
  p_transition_id uuid,
  p_capability_grant_id uuid,
  p_confirmation_id uuid,
  p_actor_id uuid,
  p_auth_user_id uuid,
  p_auth_session_id uuid,
  p_finalized_at timestamptz
) returns text
language sql
immutable
strict
set search_path = ''
as $$
  select encode(extensions.digest(convert_to(jsonb_build_object(
    'finalization_id', p_finalization_id,
    'request_id', p_request_id,
    'transition_id', p_transition_id,
    'capability_grant_id', p_capability_grant_id,
    'confirmation_id', p_confirmation_id,
    'actor_id', p_actor_id,
    'auth_user_id', p_auth_user_id,
    'auth_session_id', p_auth_session_id,
    'finalized_at_utc_binary', encode(pg_catalog.timestamptz_send(p_finalized_at), 'hex')
  )::text, 'UTF8'), 'sha256'), 'hex')
$$;

create function scaler.validate_runtime_proposal_grant_request() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.request_payload_hash <> scaler.runtime_proposal_grant_request_payload_hash(
    new.runtime_proposal_grant_request_id,
    new.capability_grant_id,
    new.transition_id,
    new.actor_id,
    new.resource_scope,
    new.governance_scope,
    new.valid_from,
    new.valid_to,
    new.approval_deadline,
    new.policy_version_id,
    new.requested_at,
    new.rationale
  ) then
    raise exception 'runtime proposal grant request payload hash mismatch'
      using errcode = '22000';
  end if;

  if not exists (
    select 1 from scaler.actors actor
    where actor.actor_id = new.actor_id and actor.actor_kind = 'human'
  ) then
    raise exception 'runtime proposal grant subject must be a human actor'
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
    raise exception 'runtime proposal grant requires current CEO and CTO Auth bindings'
      using errcode = '42501';
  end if;

  if exists (
    select 1 from scaler.capability_grants capability_grant
    where capability_grant.actor_id = new.actor_id
      and capability_grant.mcp_capability = 'propose'
      and capability_grant.status = 'active'
      and tstzrange(capability_grant.valid_from, capability_grant.valid_to, '[)')
        && tstzrange(new.valid_from, new.valid_to, '[)')
  ) then
    raise exception 'runtime proposal grant request overlaps an active proposal grant'
      using errcode = '23P01';
  end if;

  if exists (
    select 1 from scaler.runtime_proposal_grant_requests prior
    where prior.actor_id = new.actor_id
      and new.requested_at < prior.approval_deadline
      and not exists (
        select 1 from scaler.runtime_proposal_grant_finalizations finalization
        where finalization.runtime_proposal_grant_request_id = prior.runtime_proposal_grant_request_id
      )
      and not exists (
        select 1 from scaler.runtime_proposal_grant_confirmations confirmation
        where confirmation.runtime_proposal_grant_request_id = prior.runtime_proposal_grant_request_id
          and confirmation.decision = 'reject'
      )
  ) then
    raise exception 'runtime proposal grant request overlaps a pending request'
      using errcode = '23P01';
  end if;

  return new;
end;
$$;

create function scaler.validate_runtime_proposal_grant_confirmation() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  request_row scaler.runtime_proposal_grant_requests%rowtype;
  actor_row record;
  subject_role text;
begin
  select * into strict request_row
  from scaler.runtime_proposal_grant_requests
  where runtime_proposal_grant_request_id = new.runtime_proposal_grant_request_id;

  select * into actor_row from scaler.current_bound_actor();
  select actor_role into strict subject_role
  from scaler.actors where actor_id = request_row.actor_id;

  if actor_row.actor_id is null
     or actor_row.actor_role not in ('ceo', 'cto')
     or new.actor_id <> actor_row.actor_id
     or new.auth_user_id <> scaler.current_request_auth_subject()
     or new.auth_session_id <> scaler.current_request_auth_session_id()
     or not scaler.current_request_session_is_active() then
    raise exception 'proposal grant confirmation requires an active bound CEO or CTO session'
      using errcode = '42501';
  end if;

  if (subject_role = 'ceo' and actor_row.actor_role <> 'cto')
     or (subject_role = 'cto' and actor_row.actor_role <> 'ceo') then
    raise exception 'representative proposal grants require cross-representative review'
      using errcode = '42501';
  end if;

  if new.actor_id = request_row.actor_id then
    raise exception 'proposal grant requester cannot approve their own grant'
      using errcode = '42501';
  end if;

  if new.request_payload_hash <> request_row.request_payload_hash
     or new.confirmed_at < request_row.requested_at
     or new.confirmed_at >= request_row.approval_deadline
     or exists (
       select 1 from scaler.runtime_proposal_grant_finalizations finalization
       where finalization.runtime_proposal_grant_request_id = new.runtime_proposal_grant_request_id
     ) then
    raise exception 'proposal grant confirmation is stale or does not match the request'
      using errcode = '55000';
  end if;

  return new;
end;
$$;

create function scaler.runtime_proposal_grant_summary(
  p_request_id uuid,
  p_caller_actor_id uuid
) returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'request_id', request.runtime_proposal_grant_request_id,
    'capability', 'propose',
    'subject_actor_id', request.actor_id,
    'subject_role', subject.actor_role,
    'resource_scope', request.resource_scope,
    'governance_scope', request.governance_scope,
    'valid_from', request.valid_from,
    'valid_to', request.valid_to,
    'approval_deadline', request.approval_deadline,
    'request_payload_hash', request.request_payload_hash,
    'rationale', request.rationale,
    'caller_role', caller.actor_role,
    'caller_decision', confirmation.decision::text,
    'required_approvals', 1,
    'finalized', finalization.runtime_proposal_grant_finalization_id is not null,
    'grant_active', coalesce(capability_grant.status = 'active'
      and statement_timestamp() >= capability_grant.valid_from
      and statement_timestamp() < capability_grant.valid_to, false)
  )
  from scaler.runtime_proposal_grant_requests request
  join scaler.actors subject on subject.actor_id = request.actor_id
  join scaler.actors caller on caller.actor_id = p_caller_actor_id
  left join scaler.runtime_proposal_grant_confirmations confirmation
    on confirmation.runtime_proposal_grant_request_id = request.runtime_proposal_grant_request_id
    and confirmation.actor_id = p_caller_actor_id
  left join scaler.runtime_proposal_grant_finalizations finalization
    on finalization.runtime_proposal_grant_request_id = request.runtime_proposal_grant_request_id
  left join scaler.capability_grants capability_grant
    on capability_grant.capability_grant_id = request.capability_grant_id
  where request.runtime_proposal_grant_request_id = p_request_id
    and (p_caller_actor_id = request.actor_id or caller.actor_role in ('ceo', 'cto'))
$$;

create function scaler.finalize_runtime_proposal_grant(
  p_request_id uuid,
  p_confirmation_id uuid,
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
  request_row scaler.runtime_proposal_grant_requests%rowtype;
  confirmation_row scaler.runtime_proposal_grant_confirmations%rowtype;
  finalization_id uuid := extensions.gen_random_uuid();
  requirement_keys text[];
begin
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('scaler:runtime-proposal-grant:' || p_request_id::text, 0)
  );

  select * into strict request_row
  from scaler.runtime_proposal_grant_requests
  where runtime_proposal_grant_request_id = p_request_id
  for update;
  select * into strict confirmation_row
  from scaler.runtime_proposal_grant_confirmations
  where runtime_proposal_grant_confirmation_id = p_confirmation_id
    and runtime_proposal_grant_request_id = p_request_id;

  if confirmation_row.decision <> 'approve'
     or p_finalized_at >= request_row.approval_deadline
     or exists (
       select 1 from scaler.runtime_proposal_grant_confirmations rejected
       where rejected.runtime_proposal_grant_request_id = p_request_id
         and rejected.decision = 'reject'
     )
     or exists (
       select 1 from scaler.runtime_proposal_grant_finalizations finalization
       where finalization.runtime_proposal_grant_request_id = p_request_id
     ) then
    raise exception 'runtime proposal grant lacks a timely representative approval'
      using errcode = '42501';
  end if;

  requirement_keys := case
    when request_row.actor_id in (
      '00000000-0000-0000-0000-000000000001'::uuid,
      '00000000-0000-0000-0000-000000000002'::uuid
    ) then array['base:cross_representative']
    else array['base:representative']
  end;

  insert into scaler.governance_transitions (
    transition_id, target_ref, from_status, to_status, requested_by_actor_id,
    responsible_owner_actor_id, policy_version_id, requested_at, effective_at,
    rationale, operation_outcome
  ) values (
    request_row.transition_id,
    'CapabilityGrant:' || request_row.capability_grant_id::text,
    'candidate', 'approved', request_row.requested_by_actor_id,
    request_row.responsible_owner_actor_id, request_row.policy_version_id,
    request_row.requested_at, p_finalized_at, request_row.rationale, 'PASS'
  );

  insert into scaler.approval_votes (
    approval_vote_id, transition_id, approver_actor_id, approver_role, outcome,
    satisfies_requirement_keys, decided_at, rationale
  ) values (
    confirmation_row.approval_vote_id, request_row.transition_id,
    confirmation_row.actor_id,
    (select actor_role from scaler.actors where actor_id = confirmation_row.actor_id),
    'approve', requirement_keys, confirmation_row.confirmed_at,
    confirmation_row.rationale
  );

  insert into scaler.capability_grants (
    capability_grant_id, actor_id, mcp_capability, resource_scope,
    governance_scope, valid_from, valid_to, policy_version_id,
    granted_by_transition_id, status
  ) values (
    request_row.capability_grant_id, request_row.actor_id, 'propose',
    request_row.resource_scope, request_row.governance_scope,
    request_row.valid_from, request_row.valid_to, request_row.policy_version_id,
    request_row.transition_id, 'active'
  );

  insert into scaler.runtime_proposal_grant_finalizations (
    runtime_proposal_grant_finalization_id,
    runtime_proposal_grant_request_id,
    transition_id,
    capability_grant_id,
    confirmation_id,
    finalized_by_actor_id,
    finalized_auth_user_id,
    finalized_auth_session_id,
    finalized_at,
    finalization_hash
  ) values (
    finalization_id, p_request_id, request_row.transition_id,
    request_row.capability_grant_id, p_confirmation_id,
    p_finalized_by_actor_id, p_finalized_auth_user_id,
    p_finalized_auth_session_id, p_finalized_at,
    scaler.runtime_proposal_grant_finalization_hash(
      finalization_id, p_request_id, request_row.transition_id,
      request_row.capability_grant_id, p_confirmation_id,
      p_finalized_by_actor_id, p_finalized_auth_user_id,
      p_finalized_auth_session_id, p_finalized_at
    )
  );
end;
$$;

create function scaler.validate_runtime_proposal_grant_finalization() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  request_row scaler.runtime_proposal_grant_requests%rowtype;
  confirmation_row scaler.runtime_proposal_grant_confirmations%rowtype;
begin
  select * into strict request_row
  from scaler.runtime_proposal_grant_requests
  where runtime_proposal_grant_request_id = new.runtime_proposal_grant_request_id;
  select * into strict confirmation_row
  from scaler.runtime_proposal_grant_confirmations
  where runtime_proposal_grant_confirmation_id = new.confirmation_id;

  if confirmation_row.runtime_proposal_grant_request_id <> new.runtime_proposal_grant_request_id
     or confirmation_row.decision <> 'approve'
     or confirmation_row.actor_id <> new.finalized_by_actor_id
     or new.transition_id <> request_row.transition_id
     or new.capability_grant_id <> request_row.capability_grant_id
     or new.finalized_auth_user_id <> scaler.current_request_auth_subject()
     or new.finalized_auth_session_id <> scaler.current_request_auth_session_id()
     or not scaler.current_request_session_is_active()
     or new.finalization_hash <> scaler.runtime_proposal_grant_finalization_hash(
       new.runtime_proposal_grant_finalization_id,
       new.runtime_proposal_grant_request_id,
       new.transition_id,
       new.capability_grant_id,
       new.confirmation_id,
       new.finalized_by_actor_id,
       new.finalized_auth_user_id,
       new.finalized_auth_session_id,
       new.finalized_at
     ) then
    raise exception 'runtime proposal grant finalization payload is invalid'
      using errcode = '42501';
  end if;

  perform scaler.require_request_actor_binding(new.finalized_by_actor_id);
  return new;
end;
$$;

create function public.scaler_request_proposal_grant(
  p_duration_days integer default 7,
  p_rationale text default null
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
  valid_to timestamptz;
  approval_deadline timestamptz := requested_at + interval '24 hours';
  scope jsonb := scaler.runtime_proposal_scope();
  policy_version_id uuid := '8d7f0000-0000-4000-8000-000000000002'::uuid;
  normalized_rationale text := btrim(coalesce(p_rationale, ''));
begin
  select * into actor_row from scaler.current_bound_actor();
  if actor_row.actor_id is null or not scaler.current_request_session_is_active() then
    raise exception 'an active bound human session is required to request a proposal grant'
      using errcode = '42501';
  end if;
  if p_duration_days is null or p_duration_days < 1 or p_duration_days > 30 then
    raise exception 'proposal grant duration must be 1 to 30 days'
      using errcode = '22000';
  end if;
  if normalized_rationale = '' or length(normalized_rationale) > 1000 then
    raise exception 'proposal grant rationale must contain 1 to 1000 characters'
      using errcode = '22000';
  end if;

  valid_to := requested_at + make_interval(days => p_duration_days);
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('scaler:runtime-proposal-grant:' || actor_row.actor_id::text, 0)
  );

  insert into scaler.runtime_proposal_grant_requests (
    runtime_proposal_grant_request_id, capability_grant_id, transition_id,
    actor_id, resource_scope, governance_scope, valid_from, valid_to,
    approval_deadline, policy_version_id, requested_by_actor_id,
    responsible_owner_actor_id, requested_at, request_payload_hash, rationale
  ) values (
    request_id, capability_grant_id, transition_id, actor_row.actor_id,
    scope, 'candidate_create_only', requested_at, valid_to, approval_deadline,
    policy_version_id, actor_row.actor_id, actor_row.actor_id, requested_at,
    scaler.runtime_proposal_grant_request_payload_hash(
      request_id, capability_grant_id, transition_id, actor_row.actor_id,
      scope, 'candidate_create_only', requested_at, valid_to, approval_deadline,
      policy_version_id, requested_at, normalized_rationale
    ),
    normalized_rationale
  );

  return scaler.runtime_proposal_grant_summary(request_id, actor_row.actor_id);
end;
$$;

create function public.scaler_review_proposal_grant(p_request_id uuid) returns jsonb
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
  if actor_row.actor_id is null or not scaler.current_request_session_is_active() then
    raise exception 'an active bound human session is required to review a proposal grant'
      using errcode = '42501';
  end if;
  result := scaler.runtime_proposal_grant_summary(p_request_id, actor_row.actor_id);
  if result is null then
    raise exception 'proposal grant request is unavailable to this actor'
      using errcode = '42501';
  end if;
  return result;
end;
$$;

create function public.scaler_confirm_proposal_grant(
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
  request_row scaler.runtime_proposal_grant_requests%rowtype;
  confirmation_id uuid := extensions.gen_random_uuid();
  approval_vote_id uuid;
  confirmed_at timestamptz := statement_timestamp();
  auth_user_id uuid := scaler.current_request_auth_subject();
  auth_session_id uuid := scaler.current_request_auth_session_id();
  normalized_rationale text := btrim(coalesce(p_rationale, ''));
begin
  if p_decision not in ('approve', 'reject') then
    raise exception 'proposal grant decision must be approve or reject'
      using errcode = '22000';
  end if;
  if normalized_rationale = '' or length(normalized_rationale) > 1000 then
    raise exception 'proposal grant decision rationale must contain 1 to 1000 characters'
      using errcode = '22000';
  end if;
  select * into actor_row from scaler.current_bound_actor();
  select * into strict request_row
  from scaler.runtime_proposal_grant_requests
  where runtime_proposal_grant_request_id = p_request_id
  for update;

  if p_decision = 'approve' then
    approval_vote_id := extensions.gen_random_uuid();
  end if;

  insert into scaler.runtime_proposal_grant_confirmations (
    runtime_proposal_grant_confirmation_id, runtime_proposal_grant_request_id,
    actor_id, auth_user_id, auth_session_id, decision, request_payload_hash,
    approval_vote_id, confirmed_at, rationale
  ) values (
    confirmation_id, p_request_id, actor_row.actor_id, auth_user_id,
    auth_session_id, p_decision::scaler.runtime_proposal_grant_decision,
    request_row.request_payload_hash, approval_vote_id, confirmed_at,
    normalized_rationale
  );

  if p_decision = 'approve' then
    perform scaler.finalize_runtime_proposal_grant(
      p_request_id, confirmation_id, actor_row.actor_id, auth_user_id,
      auth_session_id, confirmed_at
    );
  end if;

  return scaler.runtime_proposal_grant_summary(p_request_id, actor_row.actor_id);
end;
$$;

create function scaler.validate_runtime_knowledge_proposal_intent() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.auth_user_id <> scaler.current_request_auth_subject()
     or new.auth_session_id <> scaler.current_request_auth_session_id()
     or not scaler.current_request_session_is_active()
     or new.canonical_payload_text <> new.canonical_payload::text
     or new.content_hash <> encode(extensions.digest(convert_to(new.canonical_payload_text, 'UTF8'), 'sha256'), 'hex')
     or not exists (
       select 1 from scaler.runtime_capability_grant(
         new.actor_id, 'propose', new.resource_scope, new.prepared_at
       ) grant_row
       where grant_row.capability_grant_id = new.capability_grant_id
     ) then
    raise exception 'knowledge proposal intent requires the bound actor, active session, governed proposal grant, and exact payload hash'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create function public.scaler_prepare_knowledge_proposal(
  p_proposal_kind text,
  p_section_slug text,
  p_title text,
  p_content text,
  p_epistemic_status text default 'observed',
  p_importance integer default 50,
  p_source_note text default null
) returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  actor_row record;
  intent_id uuid := extensions.gen_random_uuid();
  proposal_id uuid := extensions.gen_random_uuid();
  prepared_at timestamptz := statement_timestamp();
  auth_user_id uuid := scaler.current_request_auth_subject();
  auth_session_id uuid := scaler.current_request_auth_session_id();
  scope jsonb := scaler.runtime_proposal_scope();
  grant_row record;
  normalized_kind text := btrim(coalesce(p_proposal_kind, ''));
  normalized_section text := lower(btrim(coalesce(p_section_slug, '')));
  normalized_title text := btrim(coalesce(p_title, ''));
  normalized_content text := btrim(coalesce(p_content, ''));
  normalized_source_note text := nullif(btrim(coalesce(p_source_note, '')), '');
  epistemic scaler.epistemic_status;
  payload jsonb;
  payload_text text;
  payload_hash text;
  payload_bytes bigint;
  storage_path text;
begin
  select * into actor_row from scaler.current_bound_actor();
  if actor_row.actor_id is null or not scaler.current_request_session_is_active() then
    raise exception 'an active bound human session is required to prepare a knowledge proposal'
      using errcode = '42501';
  end if;
  if normalized_kind not in (
    'claim', 'relationship', 'plan', 'meeting', 'activity', 'external_signal',
    'structure_proposal', 'other'
  ) then
    raise exception 'unsupported knowledge proposal kind' using errcode = '22000';
  end if;
  if normalized_section !~ '^[a-z][a-z0-9_]{1,63}$' then
    raise exception 'section_slug must contain 2 to 64 lowercase letters, digits, or underscores'
      using errcode = '22000';
  end if;
  if normalized_title = '' or length(normalized_title) > 300
     or normalized_content = '' or length(normalized_content) > 30000
     or (normalized_source_note is not null and length(normalized_source_note) > 2000)
     or p_importance is null or p_importance < 30 or p_importance > 69 then
    raise exception 'proposal title, content, source note, or importance is outside the candidate-only bounds'
      using errcode = '22000';
  end if;
  begin
    epistemic := p_epistemic_status::scaler.epistemic_status;
  exception when invalid_text_representation then
    raise exception 'epistemic_status must be unknown, observed, inferred, or disputed'
      using errcode = '22000';
  end;

  select * into grant_row
  from scaler.runtime_capability_grant(actor_row.actor_id, 'propose', scope, prepared_at);
  if grant_row.capability_grant_id is null then
    raise exception 'no active governed candidate proposal grant'
      using errcode = '42501';
  end if;

  payload := jsonb_build_object(
    'schema_version', 'scaler-mcp-proposal-v1',
    'proposal_id', proposal_id,
    'proposal_kind', normalized_kind,
    'section_slug', normalized_section,
    'title', normalized_title,
    'content', normalized_content,
    'epistemic_status', epistemic::text,
    'governance_status', 'candidate',
    'importance', p_importance,
    'confidentiality_active', false,
    'legal_risk_active', false,
    'edit_restriction_active', false,
    'finance_scope', false,
    'security_scope', false,
    'source_note', normalized_source_note,
    'submitted_by_actor_id', actor_row.actor_id,
    'prepared_at', prepared_at
  );
  payload_text := payload::text;
  payload_hash := encode(extensions.digest(convert_to(payload_text, 'UTF8'), 'sha256'), 'hex');
  payload_bytes := octet_length(payload_text);
  storage_path := 'mcp-proposals/' || actor_row.actor_id::text || '/'
    || proposal_id::text || '/' || payload_hash || '.json';

  insert into scaler.runtime_knowledge_proposal_intents (
    runtime_knowledge_proposal_intent_id, proposal_id, actor_id, auth_user_id,
    auth_session_id, capability_grant_id, resource_scope, proposal_kind,
    section_slug, title, content, epistemic_status, importance,
    confidentiality_active, legal_risk_active, edit_restriction_active,
    finance_scope, security_scope, source_note, canonical_payload,
    canonical_payload_text, content_hash, byte_length, storage_object_path,
    prepared_at
  ) values (
    intent_id, proposal_id, actor_row.actor_id, auth_user_id, auth_session_id,
    grant_row.capability_grant_id, scope, normalized_kind, normalized_section,
    normalized_title, normalized_content, epistemic, p_importance,
    false, false, false, false, false, normalized_source_note, payload,
    payload_text, payload_hash, payload_bytes, storage_path, prepared_at
  );

  return jsonb_build_object(
    'intent_id', intent_id,
    'proposal_id', proposal_id,
    'governance_status', 'candidate',
    'canonical_payload_text', payload_text,
    'content_hash', payload_hash,
    'byte_length', payload_bytes,
    'storage_bucket', 'knowledge-artifacts-private',
    'storage_object_path', storage_path
  );
end;
$$;

create function public.scaler_finalize_knowledge_proposal(
  p_intent_id uuid
) returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  actor_row record;
  intent_row scaler.runtime_knowledge_proposal_intents%rowtype;
  existing_proposal_id uuid;
  storage_object_exists boolean;
  artifact_id uuid;
  source_id uuid;
  revision_id uuid := extensions.gen_random_uuid();
  span_id uuid := extensions.gen_random_uuid();
  run_id uuid := extensions.gen_random_uuid();
  finalized_at timestamptz := statement_timestamp();
begin
  select * into actor_row from scaler.current_bound_actor();
  select * into strict intent_row
  from scaler.runtime_knowledge_proposal_intents
  where runtime_knowledge_proposal_intent_id = p_intent_id
  for update;

  if actor_row.actor_id is distinct from intent_row.actor_id
     or scaler.current_request_auth_subject() <> intent_row.auth_user_id
     or scaler.current_request_auth_session_id() <> intent_row.auth_session_id
     or not scaler.current_request_session_is_active()
     or not exists (
       select 1 from scaler.runtime_capability_grant(
         intent_row.actor_id, 'propose', intent_row.resource_scope, finalized_at
       ) grant_row
       where grant_row.capability_grant_id = intent_row.capability_grant_id
     ) then
    raise exception 'knowledge proposal finalization requires the original bound session and active proposal grant'
      using errcode = '42501';
  end if;

  select proposal.runtime_knowledge_proposal_id into existing_proposal_id
  from scaler.runtime_knowledge_proposals proposal
  where proposal.runtime_knowledge_proposal_intent_id = p_intent_id;
  if existing_proposal_id is not null then
    return jsonb_build_object(
      'status', 'duplicate',
      'proposal_id', existing_proposal_id,
      'governance_status', 'candidate'
    );
  end if;

  if to_regclass('storage.objects') is null then
    raise exception 'Supabase Storage metadata is unavailable' using errcode = '55000';
  end if;
  execute 'select exists (select 1 from storage.objects where bucket_id = $1 and name = $2)'
    into storage_object_exists
    using 'knowledge-artifacts-private', intent_row.storage_object_path;
  if not storage_object_exists then
    raise exception 'immutable MCP proposal payload must exist in private Storage before finalization'
      using errcode = '23503';
  end if;

  select artifact.artifact_object_id into artifact_id
  from scaler.artifact_objects artifact
  where artifact.sha256 = intent_row.content_hash;
  if artifact_id is null then
    artifact_id := extensions.gen_random_uuid();
    insert into scaler.artifact_objects (
      artifact_object_id, artifact_kind, sha256, content_address, byte_length,
      media_type, artifact_schema_version, storage_bucket_ref, created_at
    ) values (
      artifact_id, 'mcp_knowledge_proposal', intent_row.content_hash,
      'sha256/' || intent_row.content_hash, intent_row.byte_length,
      'application/json', 'scaler-mcp-proposal-v1',
      'knowledge-artifacts-private', finalized_at
    );
  end if;

  insert into scaler.sources (
    source_id, source_system, original_locator, authority_class, read_write_direction
  ) values (
    extensions.gen_random_uuid(), 'mcp_submission',
    'mcp://proposal/' || intent_row.proposal_id::text,
    'team_candidate_submission', 'read_only'
  )
  on conflict (source_system, original_locator) do nothing;

  select source.source_id into strict source_id
  from scaler.sources source
  where source.source_system = 'mcp_submission'
    and source.original_locator = 'mcp://proposal/' || intent_row.proposal_id::text;

  insert into scaler.ingestion_runs (
    ingestion_run_id, connector, started_at, completed_at,
    initiated_by_actor_id, read_count, write_count, status
  ) values (
    run_id, 'scaler_mcp', finalized_at, finalized_at,
    intent_row.actor_id, 1, 1, 'succeeded'
  );

  insert into scaler.source_revisions (
    source_revision_id, source_id, ingestion_run_id,
    original_locator_snapshot, captured_at, observed_at, content_hash,
    immutable_payload_artifact_id
  ) values (
    revision_id, source_id, run_id,
    'mcp://proposal/' || intent_row.proposal_id::text,
    finalized_at, intent_row.prepared_at, intent_row.content_hash, artifact_id
  );

  insert into scaler.source_spans (
    source_span_id, source_revision_id, locator_type, start_locator,
    end_locator, excerpt_hash
  ) values (
    span_id, revision_id, 'utf8_byte_offset', 0,
    intent_row.byte_length::integer, intent_row.content_hash
  );

  insert into scaler.runtime_knowledge_proposals (
    runtime_knowledge_proposal_id, runtime_knowledge_proposal_intent_id,
    actor_id, auth_user_id, auth_session_id, capability_grant_id,
    source_revision_id, source_span_id, proposal_kind, section_slug,
    title, content, epistemic_status, governance_status, importance,
    confidentiality_active, legal_risk_active, edit_restriction_active,
    finance_scope, security_scope, created_at
  ) values (
    intent_row.proposal_id, intent_row.runtime_knowledge_proposal_intent_id,
    intent_row.actor_id, intent_row.auth_user_id, intent_row.auth_session_id,
    intent_row.capability_grant_id, revision_id, span_id,
    intent_row.proposal_kind, intent_row.section_slug, intent_row.title,
    intent_row.content, intent_row.epistemic_status, 'candidate',
    intent_row.importance, false, false, false, false, false, finalized_at
  );

  return jsonb_build_object(
    'status', 'created',
    'proposal_id', intent_row.proposal_id,
    'governance_status', 'candidate',
    'source_revision_id', revision_id,
    'source_span_id', span_id,
    'content_hash', intent_row.content_hash,
    'official_knowledge_changed', false
  );
end;
$$;

create function scaler.validate_runtime_knowledge_proposal() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  intent_row scaler.runtime_knowledge_proposal_intents%rowtype;
begin
  select * into strict intent_row
  from scaler.runtime_knowledge_proposal_intents
  where runtime_knowledge_proposal_intent_id = new.runtime_knowledge_proposal_intent_id;

  if new.runtime_knowledge_proposal_id <> intent_row.proposal_id
     or new.actor_id <> intent_row.actor_id
     or new.auth_user_id <> intent_row.auth_user_id
     or new.auth_session_id <> intent_row.auth_session_id
     or new.capability_grant_id <> intent_row.capability_grant_id
     or new.proposal_kind <> intent_row.proposal_kind
     or new.section_slug <> intent_row.section_slug
     or new.title <> intent_row.title
     or new.content <> intent_row.content
     or new.epistemic_status <> intent_row.epistemic_status
     or new.governance_status <> 'candidate'
     or new.importance <> intent_row.importance
     or new.confidentiality_active or new.legal_risk_active
     or new.edit_restriction_active or new.finance_scope or new.security_scope
     or not exists (
       select 1
       from scaler.source_revisions revision
       join scaler.source_spans span on span.source_revision_id = revision.source_revision_id
       where revision.source_revision_id = new.source_revision_id
         and span.source_span_id = new.source_span_id
         and revision.content_hash = intent_row.content_hash
         and span.excerpt_hash = intent_row.content_hash
     ) then
    raise exception 'runtime knowledge proposal differs from its immutable candidate intent and source lineage'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create function public.scaler_list_my_knowledge_proposals(
  p_limit integer default 20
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
  if actor_row.actor_id is null or not scaler.current_request_session_is_active() then
    raise exception 'an active bound human session is required to list proposals'
      using errcode = '42501';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 50 then
    raise exception 'proposal list limit must be 1 to 50' using errcode = '22000';
  end if;

  select jsonb_build_object(
    'scope', 'my_candidate_proposals',
    'returned_row_count', count(*),
    'items', coalesce(jsonb_agg(jsonb_build_object(
      'proposal_id', proposal.runtime_knowledge_proposal_id,
      'proposal_kind', proposal.proposal_kind,
      'section_slug', proposal.section_slug,
      'title', proposal.title,
      'epistemic_status', proposal.epistemic_status,
      'governance_status', proposal.governance_status,
      'importance', proposal.importance,
      'source_revision_id', proposal.source_revision_id,
      'created_at', proposal.created_at
    ) order by proposal.created_at desc), '[]'::jsonb)
  ) into result
  from (
    select * from scaler.runtime_knowledge_proposals
    where actor_id = actor_row.actor_id
    order by created_at desc
    limit p_limit
  ) proposal;
  return result;
end;
$$;

create trigger runtime_proposal_grant_requests_validate
before insert on scaler.runtime_proposal_grant_requests
for each row execute function scaler.validate_runtime_proposal_grant_request();
create trigger runtime_proposal_grant_confirmations_validate
before insert on scaler.runtime_proposal_grant_confirmations
for each row execute function scaler.validate_runtime_proposal_grant_confirmation();
create trigger runtime_proposal_grant_finalizations_validate
before insert on scaler.runtime_proposal_grant_finalizations
for each row execute function scaler.validate_runtime_proposal_grant_finalization();
create trigger runtime_knowledge_proposal_intents_validate
before insert on scaler.runtime_knowledge_proposal_intents
for each row execute function scaler.validate_runtime_knowledge_proposal_intent();
create trigger runtime_knowledge_proposals_validate
before insert on scaler.runtime_knowledge_proposals
for each row execute function scaler.validate_runtime_knowledge_proposal();

create trigger runtime_proposal_grant_requests_reject_mutation
before update or delete on scaler.runtime_proposal_grant_requests
for each row execute function scaler.reject_mutation();
create trigger runtime_proposal_grant_confirmations_reject_mutation
before update or delete on scaler.runtime_proposal_grant_confirmations
for each row execute function scaler.reject_mutation();
create trigger runtime_proposal_grant_finalizations_reject_mutation
before update or delete on scaler.runtime_proposal_grant_finalizations
for each row execute function scaler.reject_mutation();
create trigger runtime_knowledge_proposal_intents_reject_mutation
before update or delete on scaler.runtime_knowledge_proposal_intents
for each row execute function scaler.reject_mutation();
create trigger runtime_knowledge_proposals_reject_mutation
before update or delete on scaler.runtime_knowledge_proposals
for each row execute function scaler.reject_mutation();

alter table scaler.runtime_proposal_grant_requests enable row level security;
alter table scaler.runtime_proposal_grant_confirmations enable row level security;
alter table scaler.runtime_proposal_grant_finalizations enable row level security;
alter table scaler.runtime_knowledge_proposal_intents enable row level security;
alter table scaler.runtime_knowledge_proposals enable row level security;

revoke all on table scaler.runtime_proposal_grant_requests from anon, authenticated, service_role;
revoke all on table scaler.runtime_proposal_grant_confirmations from anon, authenticated, service_role;
revoke all on table scaler.runtime_proposal_grant_finalizations from anon, authenticated, service_role;
revoke all on table scaler.runtime_knowledge_proposal_intents from anon, authenticated, service_role;
revoke all on table scaler.runtime_knowledge_proposals from anon, authenticated, service_role;

revoke all on function public.scaler_request_proposal_grant(integer, text) from public, anon, service_role;
revoke all on function public.scaler_review_proposal_grant(uuid) from public, anon, service_role;
revoke all on function public.scaler_confirm_proposal_grant(uuid, text, text) from public, anon, service_role;
revoke all on function public.scaler_prepare_knowledge_proposal(text, text, text, text, text, integer, text) from public, anon, service_role;
revoke all on function public.scaler_finalize_knowledge_proposal(uuid) from public, anon, service_role;
revoke all on function public.scaler_list_my_knowledge_proposals(integer) from public, anon, service_role;

grant execute on function public.scaler_request_proposal_grant(integer, text) to authenticated;
grant execute on function public.scaler_review_proposal_grant(uuid) to authenticated;
grant execute on function public.scaler_confirm_proposal_grant(uuid, text, text) to authenticated;
grant execute on function public.scaler_prepare_knowledge_proposal(text, text, text, text, text, integer, text) to authenticated;
grant execute on function public.scaler_finalize_knowledge_proposal(uuid) to authenticated;
grant execute on function public.scaler_list_my_knowledge_proposals(integer) to authenticated;

comment on function public.scaler_prepare_knowledge_proposal(text, text, text, text, text, integer, text) is
  'Prepares an immutable, low-risk candidate payload. It never creates official knowledge.';
comment on function public.scaler_finalize_knowledge_proposal(uuid) is
  'Finalizes a candidate only after the exact payload exists in private Storage.';
