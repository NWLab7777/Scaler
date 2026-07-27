set search_path = scaler, public, extensions;

create type scaler.external_capture_connector as enum (
  'notion', 'discord', 'figma', 'github'
);
create type scaler.external_capture_importance_mode as enum (
  'unassessed', 'bounded_reference'
);
create type scaler.external_capture_triage_outcome as enum (
  'source_only', 'candidate_created', 'quarantined'
);

create table scaler.external_capture_authorizations (
  external_capture_authorization_id uuid primary key,
  connector scaler.external_capture_connector not null,
  scope_locator text not null check (btrim(scope_locator) <> ''),
  capture_marker jsonb not null check (
    jsonb_typeof(capture_marker) = 'object' and capture_marker <> '{}'::jsonb
  ),
  source_direction scaler.source_direction not null check (source_direction = 'read_only'),
  consent_basis text not null check (consent_basis = 'connector_scope'),
  max_automated_governance_status scaler.governance_status not null
    check (max_automated_governance_status = 'candidate'),
  importance_mode scaler.external_capture_importance_mode not null,
  provisional_importance_min smallint,
  provisional_importance_max smallint,
  sensitive_content_action text not null check (sensitive_content_action = 'quarantine'),
  authorized_by_actor_id uuid not null references scaler.actors (actor_id),
  required_approver_actor_ids uuid[] not null
    check (cardinality(required_approver_actor_ids) > 0),
  policy_version_id uuid not null check (
    policy_version_id = '8d7f0000-0000-4000-8000-000000000004'::uuid
  ),
  approved_transition_id uuid not null unique
    references scaler.governance_transitions (transition_id),
  valid_from timestamptz not null,
  valid_to timestamptz not null,
  created_at timestamptz not null,
  authorization_payload_hash text not null
    check (authorization_payload_hash ~ '^[0-9a-f]{64}$'),
  unique (connector, scope_locator, valid_from),
  check (valid_from < valid_to),
  check (valid_to <= valid_from + interval '366 days'),
  check (created_at <= valid_from),
  check (
    (importance_mode = 'unassessed'
      and provisional_importance_min is null
      and provisional_importance_max is null)
    or
    (importance_mode = 'bounded_reference'
      and provisional_importance_min = 30
      and provisional_importance_max = 49)
  )
);

create table scaler.runtime_external_capture_events (
  runtime_external_capture_event_id uuid primary key,
  external_capture_authorization_id uuid not null references
    scaler.external_capture_authorizations (external_capture_authorization_id),
  source_revision_id uuid not null unique
    references scaler.source_revisions (source_revision_id),
  capture_marker_snapshot jsonb not null check (
    jsonb_typeof(capture_marker_snapshot) = 'object'
  ),
  capture_marker_snapshot_hash text not null
    check (capture_marker_snapshot_hash ~ '^[0-9a-f]{64}$'),
  triage_outcome scaler.external_capture_triage_outcome not null,
  provisional_importance smallint,
  candidate_ref text,
  reason_codes text[] not null default '{}',
  captured_at timestamptz not null,
  event_hash text not null unique check (event_hash ~ '^[0-9a-f]{64}$'),
  check (
    (triage_outcome = 'candidate_created'
      and provisional_importance between 30 and 49
      and candidate_ref is not null
      and btrim(candidate_ref) <> ''
      and reason_codes = '{}')
    or
    (triage_outcome = 'source_only'
      and provisional_importance is null
      and candidate_ref is null
      and reason_codes = '{}')
    or
    (triage_outcome = 'quarantined'
      and provisional_importance is null
      and candidate_ref is null
      and cardinality(reason_codes) > 0)
  ),
  check (
    candidate_ref is null
    or candidate_ref ~ '^(RuntimeKnowledgeProposal|CandidateOutput):[0-9a-f-]{36}$'
  )
);

create table scaler.runtime_knowledge_proposal_consents (
  runtime_knowledge_proposal_consent_id uuid primary key,
  runtime_knowledge_proposal_id uuid not null unique references
    scaler.runtime_knowledge_proposals (runtime_knowledge_proposal_id),
  transition_id uuid not null unique references
    scaler.governance_transitions (transition_id),
  approval_vote_id uuid not null unique,
  actor_id uuid not null references scaler.actors (actor_id),
  auth_user_id uuid not null,
  auth_session_id uuid not null,
  proposal_payload_hash text not null check (proposal_payload_hash ~ '^[0-9a-f]{64}$'),
  review_snapshot jsonb not null check (jsonb_typeof(review_snapshot) = 'object'),
  review_snapshot_hash text not null check (review_snapshot_hash ~ '^[0-9a-f]{64}$'),
  from_status scaler.governance_status not null check (from_status = 'candidate'),
  to_status scaler.governance_status not null check (to_status = 'proposed'),
  rationale text not null check (btrim(rationale) <> '' and length(rationale) <= 1000),
  consented_at timestamptz not null,
  consent_hash text not null unique check (consent_hash ~ '^[0-9a-f]{64}$'),
  constraint runtime_knowledge_proposal_consents_vote_fk
    foreign key (approval_vote_id) references scaler.approval_votes (approval_vote_id)
    deferrable initially deferred
);

create index external_capture_authorizations_owner_idx
  on scaler.external_capture_authorizations (authorized_by_actor_id, valid_from, valid_to);
create index runtime_external_capture_events_authorization_idx
  on scaler.runtime_external_capture_events (external_capture_authorization_id, captured_at desc);
create index runtime_knowledge_proposal_consents_actor_idx
  on scaler.runtime_knowledge_proposal_consents (actor_id, consented_at desc);

create function scaler.external_capture_authorization_payload_hash(
  p_authorization_id uuid,
  p_connector scaler.external_capture_connector,
  p_scope_locator text,
  p_capture_marker jsonb,
  p_source_direction scaler.source_direction,
  p_consent_basis text,
  p_max_status scaler.governance_status,
  p_importance_mode scaler.external_capture_importance_mode,
  p_importance_min smallint,
  p_importance_max smallint,
  p_sensitive_content_action text,
  p_authorized_by_actor_id uuid,
  p_required_approver_actor_ids uuid[],
  p_policy_version_id uuid,
  p_approved_transition_id uuid,
  p_valid_from timestamptz,
  p_valid_to timestamptz,
  p_created_at timestamptz
) returns text
language sql
immutable
set search_path = ''
as $$
  select encode(extensions.digest(convert_to(jsonb_build_object(
    'authorization_id', p_authorization_id,
    'connector', p_connector,
    'scope_locator', p_scope_locator,
    'capture_marker', p_capture_marker,
    'source_direction', p_source_direction,
    'consent_basis', p_consent_basis,
    'max_automated_governance_status', p_max_status,
    'importance_mode', p_importance_mode,
    'provisional_importance_min', p_importance_min,
    'provisional_importance_max', p_importance_max,
    'sensitive_content_action', p_sensitive_content_action,
    'authorized_by_actor_id', p_authorized_by_actor_id,
    'required_approver_actor_ids', to_jsonb(p_required_approver_actor_ids),
    'policy_version_id', p_policy_version_id,
    'approved_transition_id', p_approved_transition_id,
    'valid_from_utc_binary', encode(pg_catalog.timestamptz_send(p_valid_from), 'hex'),
    'valid_to_utc_binary', encode(pg_catalog.timestamptz_send(p_valid_to), 'hex'),
    'created_at_utc_binary', encode(pg_catalog.timestamptz_send(p_created_at), 'hex')
  )::text, 'UTF8'), 'sha256'), 'hex')
$$;

create function scaler.runtime_external_capture_event_hash(
  p_event_id uuid,
  p_authorization_id uuid,
  p_source_revision_id uuid,
  p_marker_snapshot jsonb,
  p_marker_snapshot_hash text,
  p_triage_outcome scaler.external_capture_triage_outcome,
  p_provisional_importance smallint,
  p_candidate_ref text,
  p_reason_codes text[],
  p_captured_at timestamptz
) returns text
language sql
immutable
set search_path = ''
as $$
  select encode(extensions.digest(convert_to(jsonb_build_object(
    'event_id', p_event_id,
    'authorization_id', p_authorization_id,
    'source_revision_id', p_source_revision_id,
    'capture_marker_snapshot', p_marker_snapshot,
    'capture_marker_snapshot_hash', p_marker_snapshot_hash,
    'triage_outcome', p_triage_outcome,
    'provisional_importance', p_provisional_importance,
    'candidate_ref', p_candidate_ref,
    'reason_codes', to_jsonb(p_reason_codes),
    'captured_at_utc_binary', encode(pg_catalog.timestamptz_send(p_captured_at), 'hex')
  )::text, 'UTF8'), 'sha256'), 'hex')
$$;

create function scaler.validate_external_capture_authorization() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_ref text;
begin
  if cardinality(new.required_approver_actor_ids) <> (
    select count(distinct required.actor_id)
    from unnest(new.required_approver_actor_ids) required(actor_id)
  ) then
    raise exception 'external capture authorization approvers must be unique'
      using errcode = '22000';
  end if;
  if new.authorization_payload_hash <> scaler.external_capture_authorization_payload_hash(
    new.external_capture_authorization_id,
    new.connector,
    new.scope_locator,
    new.capture_marker,
    new.source_direction,
    new.consent_basis,
    new.max_automated_governance_status,
    new.importance_mode,
    new.provisional_importance_min,
    new.provisional_importance_max,
    new.sensitive_content_action,
    new.authorized_by_actor_id,
    new.required_approver_actor_ids,
    new.policy_version_id,
    new.approved_transition_id,
    new.valid_from,
    new.valid_to,
    new.created_at
  ) then
    raise exception 'external capture authorization payload hash mismatch'
      using errcode = '22000';
  end if;
  if not exists (
    select 1 from scaler.actors actor
    where actor.actor_id = new.authorized_by_actor_id
      and actor.actor_kind = 'human'
  ) then
    raise exception 'external capture authorization owner must be human'
      using errcode = '42501';
  end if;
  if exists (
    select 1 from unnest(new.required_approver_actor_ids) required(actor_id)
    where not exists (
      select 1 from scaler.actors actor
      where actor.actor_id = required.actor_id and actor.actor_kind = 'human'
    )
  ) then
    raise exception 'external capture authorization approvers must be human actors'
      using errcode = '42501';
  end if;

  target_ref := 'ExternalCaptureAuthorization:'
    || new.external_capture_authorization_id::text
    || ':sha256:' || new.authorization_payload_hash;
  if not scaler.governed_transition_approved(
    new.approved_transition_id,
    target_ref,
    new.authorized_by_actor_id,
    new.required_approver_actor_ids
  ) then
    raise exception 'external capture authorization requires exact-payload human governance'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create function scaler.validate_runtime_external_capture_event() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  authorization_row scaler.external_capture_authorizations%rowtype;
  source_system text;
  original_locator text;
begin
  select * into strict authorization_row
  from scaler.external_capture_authorizations
  where external_capture_authorization_id = new.external_capture_authorization_id;

  select source.source_system, source.original_locator
    into strict source_system, original_locator
  from scaler.source_revisions revision
  join scaler.sources source using (source_id)
  where revision.source_revision_id = new.source_revision_id;

  if new.captured_at < authorization_row.valid_from
     or new.captured_at >= authorization_row.valid_to
     or source_system <> authorization_row.connector::text
     or left(original_locator, length(authorization_row.scope_locator))
       <> authorization_row.scope_locator
     or not (new.capture_marker_snapshot @> authorization_row.capture_marker) then
    raise exception 'external capture event is outside its governed connector scope or lacks the explicit marker'
      using errcode = '42501';
  end if;
  if new.capture_marker_snapshot_hash <> encode(extensions.digest(
       convert_to(new.capture_marker_snapshot::text, 'UTF8'), 'sha256'
     ), 'hex') then
    raise exception 'external capture marker snapshot hash mismatch'
      using errcode = '22000';
  end if;
  if authorization_row.importance_mode = 'unassessed'
     and new.triage_outcome = 'candidate_created' then
    raise exception 'unassessed external captures cannot create candidates automatically'
      using errcode = '42501';
  end if;
  if new.triage_outcome = 'candidate_created' and (
    authorization_row.importance_mode <> 'bounded_reference'
    or new.provisional_importance < authorization_row.provisional_importance_min
    or new.provisional_importance > authorization_row.provisional_importance_max
  ) then
    raise exception 'external candidate importance exceeds its governed reference band'
      using errcode = '42501';
  end if;
  if new.event_hash <> scaler.runtime_external_capture_event_hash(
    new.runtime_external_capture_event_id,
    new.external_capture_authorization_id,
    new.source_revision_id,
    new.capture_marker_snapshot,
    new.capture_marker_snapshot_hash,
    new.triage_outcome,
    new.provisional_importance,
    new.candidate_ref,
    new.reason_codes,
    new.captured_at
  ) then
    raise exception 'runtime external capture event hash mismatch'
      using errcode = '22000';
  end if;
  return new;
end;
$$;

create function scaler.runtime_knowledge_proposal_review_snapshot(
  p_proposal_id uuid
) returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'proposal_id', proposal.runtime_knowledge_proposal_id,
    'actor_id', proposal.actor_id,
    'source_revision_id', proposal.source_revision_id,
    'source_span_id', proposal.source_span_id,
    'proposal_kind', proposal.proposal_kind,
    'section_slug', proposal.section_slug,
    'title', proposal.title,
    'content', proposal.content,
    'epistemic_status', proposal.epistemic_status,
    'governance_status', 'candidate',
    'importance', proposal.importance,
    'confidentiality_active', proposal.confidentiality_active,
    'legal_risk_active', proposal.legal_risk_active,
    'edit_restriction_active', proposal.edit_restriction_active,
    'finance_scope', proposal.finance_scope,
    'security_scope', proposal.security_scope,
    'proposal_payload_hash', intent.content_hash,
    'source_locator', source.original_locator,
    'created_at', proposal.created_at
  )
  from scaler.runtime_knowledge_proposals proposal
  join scaler.runtime_knowledge_proposal_intents intent
    on intent.runtime_knowledge_proposal_intent_id =
      proposal.runtime_knowledge_proposal_intent_id
  join scaler.source_revisions revision
    on revision.source_revision_id = proposal.source_revision_id
  join scaler.sources source using (source_id)
  where proposal.runtime_knowledge_proposal_id = p_proposal_id
$$;

create function scaler.runtime_knowledge_proposal_consent_hash(
  p_consent_id uuid,
  p_proposal_id uuid,
  p_transition_id uuid,
  p_approval_vote_id uuid,
  p_actor_id uuid,
  p_auth_user_id uuid,
  p_auth_session_id uuid,
  p_proposal_payload_hash text,
  p_review_snapshot_hash text,
  p_rationale text,
  p_consented_at timestamptz
) returns text
language sql
immutable
strict
set search_path = ''
as $$
  select encode(extensions.digest(convert_to(jsonb_build_object(
    'consent_id', p_consent_id,
    'proposal_id', p_proposal_id,
    'transition_id', p_transition_id,
    'approval_vote_id', p_approval_vote_id,
    'actor_id', p_actor_id,
    'auth_user_id', p_auth_user_id,
    'auth_session_id', p_auth_session_id,
    'proposal_payload_hash', p_proposal_payload_hash,
    'review_snapshot_hash', p_review_snapshot_hash,
    'from_status', 'candidate',
    'to_status', 'proposed',
    'rationale', p_rationale,
    'consented_at_utc_binary', encode(pg_catalog.timestamptz_send(p_consented_at), 'hex')
  )::text, 'UTF8'), 'sha256'), 'hex')
$$;

create function scaler.validate_runtime_knowledge_proposal_consent() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  proposal_row scaler.runtime_knowledge_proposals%rowtype;
  intent_row scaler.runtime_knowledge_proposal_intents%rowtype;
  expected_snapshot jsonb;
begin
  select * into strict proposal_row
  from scaler.runtime_knowledge_proposals
  where runtime_knowledge_proposal_id = new.runtime_knowledge_proposal_id;
  select * into strict intent_row
  from scaler.runtime_knowledge_proposal_intents
  where runtime_knowledge_proposal_intent_id =
    proposal_row.runtime_knowledge_proposal_intent_id;
  expected_snapshot := scaler.runtime_knowledge_proposal_review_snapshot(
    new.runtime_knowledge_proposal_id
  );

  if new.actor_id <> proposal_row.actor_id
     or new.auth_user_id <> scaler.current_request_auth_subject()
     or new.auth_session_id <> scaler.current_request_auth_session_id()
     or not scaler.current_request_session_is_active()
     or new.proposal_payload_hash <> intent_row.content_hash
     or new.review_snapshot <> expected_snapshot
     or new.review_snapshot_hash <> encode(extensions.digest(
       convert_to(expected_snapshot::text, 'UTF8'), 'sha256'
     ), 'hex')
     or new.consent_hash <> scaler.runtime_knowledge_proposal_consent_hash(
       new.runtime_knowledge_proposal_consent_id,
       new.runtime_knowledge_proposal_id,
       new.transition_id,
       new.approval_vote_id,
       new.actor_id,
       new.auth_user_id,
       new.auth_session_id,
       new.proposal_payload_hash,
       new.review_snapshot_hash,
       new.rationale,
       new.consented_at
     )
     or not exists (
       select 1 from scaler.governance_transitions transition
       where transition.transition_id = new.transition_id
         and transition.target_ref = 'RuntimeKnowledgeProposal:'
           || new.runtime_knowledge_proposal_id::text
           || ':sha256:' || new.proposal_payload_hash
         and transition.from_status = 'candidate'
         and transition.to_status = 'proposed'
         and transition.requested_by_actor_id = new.actor_id
         and transition.responsible_owner_actor_id = new.actor_id
         and transition.operation_outcome = 'PASS'
         and transition.effective_at = new.consented_at
     ) then
    raise exception 'proposal consent must bind the owner session, exact candidate payload, review snapshot, and candidate-to-proposed transition'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create function public.scaler_review_knowledge_proposal(
  p_proposal_id uuid
) returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  actor_row record;
  proposal_actor_id uuid;
  snapshot jsonb;
  snapshot_hash text;
  consent_row scaler.runtime_knowledge_proposal_consents%rowtype;
begin
  select * into actor_row from scaler.current_bound_actor();
  if actor_row.actor_id is null or not scaler.current_request_session_is_active() then
    raise exception 'an active bound human session is required to review a knowledge proposal'
      using errcode = '42501';
  end if;
  select actor_id into proposal_actor_id
  from scaler.runtime_knowledge_proposals
  where runtime_knowledge_proposal_id = p_proposal_id;
  if proposal_actor_id is distinct from actor_row.actor_id then
    raise exception 'only the candidate owner may review this knowledge proposal'
      using errcode = '42501';
  end if;

  snapshot := scaler.runtime_knowledge_proposal_review_snapshot(p_proposal_id);
  snapshot_hash := encode(extensions.digest(
    convert_to(snapshot::text, 'UTF8'), 'sha256'
  ), 'hex');
  select * into consent_row
  from scaler.runtime_knowledge_proposal_consents
  where runtime_knowledge_proposal_id = p_proposal_id;

  return jsonb_build_object(
    'proposal_id', p_proposal_id,
    'review_snapshot', snapshot,
    'review_snapshot_hash', snapshot_hash,
    'proposal_payload_hash', snapshot ->> 'proposal_payload_hash',
    'current_governance_status', case
      when consent_row.runtime_knowledge_proposal_consent_id is null
        then 'candidate'
      else 'proposed'
    end,
    'consent_required', consent_row.runtime_knowledge_proposal_consent_id is null,
    'consent_id', consent_row.runtime_knowledge_proposal_consent_id,
    'consented_at', consent_row.consented_at,
    'official_knowledge_changed', false
  );
end;
$$;

create function public.scaler_consent_knowledge_proposal(
  p_proposal_id uuid,
  p_expected_payload_hash text,
  p_rationale text
) returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  actor_row record;
  proposal_row scaler.runtime_knowledge_proposals%rowtype;
  intent_row scaler.runtime_knowledge_proposal_intents%rowtype;
  prior_consent scaler.runtime_knowledge_proposal_consents%rowtype;
  consent_id uuid := extensions.gen_random_uuid();
  transition_id uuid := extensions.gen_random_uuid();
  approval_vote_id uuid := extensions.gen_random_uuid();
  auth_user_id uuid := scaler.current_request_auth_subject();
  auth_session_id uuid := scaler.current_request_auth_session_id();
  consented_at timestamptz := statement_timestamp();
  review_snapshot jsonb;
  review_snapshot_hash text;
  normalized_rationale text := btrim(coalesce(p_rationale, ''));
  policy_version_id uuid := '8d7f0000-0000-4000-8000-000000000003'::uuid;
begin
  select * into actor_row from scaler.current_bound_actor();
  if actor_row.actor_id is null or not scaler.current_request_session_is_active() then
    raise exception 'an active bound human session is required to consent to a knowledge proposal'
      using errcode = '42501';
  end if;
  if p_expected_payload_hash is null
     or p_expected_payload_hash !~ '^[0-9a-f]{64}$'
     or normalized_rationale = ''
     or length(normalized_rationale) > 1000 then
    raise exception 'proposal consent requires the exact payload hash and a 1 to 1000 character rationale'
      using errcode = '22000';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('scaler:knowledge-proposal-consent:' || p_proposal_id::text, 0)
  );
  select * into strict proposal_row
  from scaler.runtime_knowledge_proposals
  where runtime_knowledge_proposal_id = p_proposal_id
  for update;
  select * into strict intent_row
  from scaler.runtime_knowledge_proposal_intents
  where runtime_knowledge_proposal_intent_id =
    proposal_row.runtime_knowledge_proposal_intent_id;

  if proposal_row.actor_id <> actor_row.actor_id
     or p_expected_payload_hash <> intent_row.content_hash
     or not exists (
       select 1 from scaler.runtime_capability_grant(
         actor_row.actor_id, 'propose', intent_row.resource_scope, consented_at
       ) grant_row
       where grant_row.capability_grant_id = proposal_row.capability_grant_id
     ) then
    raise exception 'proposal consent requires the owner, exact payload hash, and active governed proposal grant'
      using errcode = '42501';
  end if;

  select * into prior_consent
  from scaler.runtime_knowledge_proposal_consents
  where runtime_knowledge_proposal_id = p_proposal_id;
  if prior_consent.runtime_knowledge_proposal_consent_id is not null then
    return public.scaler_review_knowledge_proposal(p_proposal_id);
  end if;

  review_snapshot := scaler.runtime_knowledge_proposal_review_snapshot(p_proposal_id);
  review_snapshot_hash := encode(extensions.digest(
    convert_to(review_snapshot::text, 'UTF8'), 'sha256'
  ), 'hex');

  insert into scaler.governance_transitions (
    transition_id, target_ref, from_status, to_status,
    requested_by_actor_id, responsible_owner_actor_id, policy_version_id,
    requested_at, effective_at, rationale, operation_outcome
  ) values (
    transition_id,
    'RuntimeKnowledgeProposal:' || p_proposal_id::text
      || ':sha256:' || intent_row.content_hash,
    'candidate', 'proposed', actor_row.actor_id, actor_row.actor_id,
    policy_version_id, consented_at, consented_at,
    normalized_rationale, 'PASS'
  );

  insert into scaler.runtime_knowledge_proposal_consents (
    runtime_knowledge_proposal_consent_id, runtime_knowledge_proposal_id,
    transition_id, approval_vote_id, actor_id, auth_user_id, auth_session_id,
    proposal_payload_hash, review_snapshot, review_snapshot_hash,
    from_status, to_status, rationale, consented_at, consent_hash
  ) values (
    consent_id, p_proposal_id, transition_id, approval_vote_id,
    actor_row.actor_id, auth_user_id, auth_session_id,
    intent_row.content_hash, review_snapshot, review_snapshot_hash,
    'candidate', 'proposed', normalized_rationale, consented_at,
    scaler.runtime_knowledge_proposal_consent_hash(
      consent_id, p_proposal_id, transition_id, approval_vote_id,
      actor_row.actor_id, auth_user_id, auth_session_id,
      intent_row.content_hash, review_snapshot_hash,
      normalized_rationale, consented_at
    )
  );

  insert into scaler.approval_votes (
    approval_vote_id, transition_id, approver_actor_id, approver_role,
    outcome, satisfies_requirement_keys, decided_at, rationale
  ) values (
    approval_vote_id, transition_id, actor_row.actor_id, actor_row.actor_role,
    'approve', array['proposal:item_owner_consent'],
    consented_at, normalized_rationale
  );

  return jsonb_build_object(
    'status', 'proposed',
    'proposal_id', p_proposal_id,
    'consent_id', consent_id,
    'transition_id', transition_id,
    'proposal_payload_hash', intent_row.content_hash,
    'review_snapshot_hash', review_snapshot_hash,
    'official_knowledge_changed', false
  );
end;
$$;

create or replace function public.scaler_list_my_knowledge_proposals(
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
    'scope', 'my_candidate_and_proposed_knowledge',
    'returned_row_count', count(*),
    'items', coalesce(jsonb_agg(jsonb_build_object(
      'proposal_id', proposal.runtime_knowledge_proposal_id,
      'proposal_kind', proposal.proposal_kind,
      'section_slug', proposal.section_slug,
      'title', proposal.title,
      'epistemic_status', proposal.epistemic_status,
      'governance_status', case
        when consent.runtime_knowledge_proposal_consent_id is null
          then 'candidate'
        else 'proposed'
      end,
      'importance', proposal.importance,
      'source_revision_id', proposal.source_revision_id,
      'consent_id', consent.runtime_knowledge_proposal_consent_id,
      'consented_at', consent.consented_at,
      'created_at', proposal.created_at
    ) order by proposal.created_at desc), '[]'::jsonb)
  ) into result
  from (
    select * from scaler.runtime_knowledge_proposals
    where actor_id = actor_row.actor_id
    order by created_at desc
    limit p_limit
  ) proposal
  left join scaler.runtime_knowledge_proposal_consents consent
    on consent.runtime_knowledge_proposal_id =
      proposal.runtime_knowledge_proposal_id;
  return result;
end;
$$;

create trigger external_capture_authorizations_validate
before insert on scaler.external_capture_authorizations
for each row execute function scaler.validate_external_capture_authorization();
create trigger runtime_external_capture_events_validate
before insert on scaler.runtime_external_capture_events
for each row execute function scaler.validate_runtime_external_capture_event();
create trigger runtime_knowledge_proposal_consents_validate
before insert on scaler.runtime_knowledge_proposal_consents
for each row execute function scaler.validate_runtime_knowledge_proposal_consent();

create trigger external_capture_authorizations_reject_mutation
before update or delete on scaler.external_capture_authorizations
for each row execute function scaler.reject_mutation();
create trigger runtime_external_capture_events_reject_mutation
before update or delete on scaler.runtime_external_capture_events
for each row execute function scaler.reject_mutation();
create trigger runtime_knowledge_proposal_consents_reject_mutation
before update or delete on scaler.runtime_knowledge_proposal_consents
for each row execute function scaler.reject_mutation();

alter table scaler.external_capture_authorizations enable row level security;
alter table scaler.runtime_external_capture_events enable row level security;
alter table scaler.runtime_knowledge_proposal_consents enable row level security;

revoke all on table scaler.external_capture_authorizations from anon, authenticated, service_role;
revoke all on table scaler.runtime_external_capture_events from anon, authenticated, service_role;
revoke all on table scaler.runtime_knowledge_proposal_consents from anon, authenticated, service_role;

revoke all on function scaler.external_capture_authorization_payload_hash(
  uuid, scaler.external_capture_connector, text, jsonb, scaler.source_direction,
  text, scaler.governance_status, scaler.external_capture_importance_mode,
  smallint, smallint, text, uuid, uuid[], uuid, uuid, timestamptz, timestamptz,
  timestamptz
) from public, anon, authenticated, service_role;
revoke all on function scaler.runtime_external_capture_event_hash(
  uuid, uuid, uuid, jsonb, text, scaler.external_capture_triage_outcome,
  smallint, text, text[], timestamptz
) from public, anon, authenticated, service_role;
revoke all on function scaler.validate_external_capture_authorization()
  from public, anon, authenticated, service_role;
revoke all on function scaler.validate_runtime_external_capture_event()
  from public, anon, authenticated, service_role;
revoke all on function scaler.runtime_knowledge_proposal_review_snapshot(uuid)
  from public, anon, authenticated, service_role;
revoke all on function scaler.runtime_knowledge_proposal_consent_hash(
  uuid, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text, timestamptz
) from public, anon, authenticated, service_role;
revoke all on function scaler.validate_runtime_knowledge_proposal_consent()
  from public, anon, authenticated, service_role;

revoke all on function public.scaler_review_knowledge_proposal(uuid)
  from public, anon, service_role;
revoke all on function public.scaler_consent_knowledge_proposal(uuid, text, text)
  from public, anon, service_role;
revoke all on function public.scaler_list_my_knowledge_proposals(integer)
  from public, anon, service_role;

grant execute on function public.scaler_review_knowledge_proposal(uuid)
  to authenticated;
grant execute on function public.scaler_consent_knowledge_proposal(uuid, text, text)
  to authenticated;
grant execute on function public.scaler_list_my_knowledge_proposals(integer)
  to authenticated;

comment on table scaler.external_capture_authorizations is
  'Exact-scope human governance for read-only connector capture. Visibility alone never authorizes ingestion.';
comment on table scaler.runtime_external_capture_events is
  'Append-only proof that an external source matched its explicit capture marker; automation stops at candidate.';
comment on table scaler.runtime_knowledge_proposal_consents is
  'Payload-bound human consent that advances one owned candidate to proposed without changing official knowledge.';
