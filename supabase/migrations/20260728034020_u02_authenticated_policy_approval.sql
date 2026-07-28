set search_path = scaler, public, extensions;

create type scaler.u02_policy_kind as enum ('retention', 'storage_backup');

create table scaler.u02_policy_candidates (
  u02_policy_candidate_id uuid primary key,
  project_ref text not null check (project_ref = 'hdqqfodlmiratsgohaft'),
  retention_policy_version_id uuid not null unique,
  retention_version_label text not null unique check (btrim(retention_version_label) <> ''),
  retention_document jsonb not null check (jsonb_typeof(retention_document) = 'object'),
  retention_document_hash text not null unique check (retention_document_hash ~ '^[0-9a-f]{64}$'),
  storage_backup_policy_version_id uuid not null unique,
  storage_backup_version_label text not null unique check (btrim(storage_backup_version_label) <> ''),
  storage_backup_document jsonb not null check (jsonb_typeof(storage_backup_document) = 'object'),
  storage_backup_document_hash text not null unique check (storage_backup_document_hash ~ '^[0-9a-f]{64}$'),
  candidate_payload_hash text not null unique check (candidate_payload_hash ~ '^[0-9a-f]{64}$'),
  source_ref text not null check (btrim(source_ref) <> ''),
  registered_at timestamptz not null
);

create table scaler.u02_policy_approval_requests (
  u02_policy_approval_request_id uuid primary key,
  u02_policy_candidate_id uuid not null
    references scaler.u02_policy_candidates (u02_policy_candidate_id),
  retention_transition_id uuid not null unique,
  storage_backup_transition_id uuid not null unique,
  requested_by_actor_id uuid not null references scaler.actors (actor_id)
    check (requested_by_actor_id = '00000000-0000-0000-0000-000000000001'::uuid),
  responsible_owner_actor_id uuid not null references scaler.actors (actor_id)
    check (responsible_owner_actor_id = '00000000-0000-0000-0000-000000000001'::uuid),
  requested_at timestamptz not null,
  approval_deadline timestamptz not null,
  candidate_payload_hash text not null check (candidate_payload_hash ~ '^[0-9a-f]{64}$'),
  request_payload_hash text not null unique check (request_payload_hash ~ '^[0-9a-f]{64}$'),
  rationale text not null check (btrim(rationale) <> ''),
  check (approval_deadline > requested_at),
  check (approval_deadline <= requested_at + interval '1 hour')
);

create table scaler.u02_policy_approval_confirmations (
  u02_policy_approval_confirmation_id uuid primary key,
  u02_policy_approval_request_id uuid not null
    references scaler.u02_policy_approval_requests (u02_policy_approval_request_id),
  actor_id uuid not null references scaler.actors (actor_id),
  auth_user_id uuid not null,
  auth_session_id uuid not null,
  decision scaler.runtime_query_grant_decision not null,
  request_payload_hash text not null check (request_payload_hash ~ '^[0-9a-f]{64}$'),
  candidate_payload_hash text not null check (candidate_payload_hash ~ '^[0-9a-f]{64}$'),
  confirmed_at timestamptz not null,
  rationale text not null check (btrim(rationale) <> ''),
  unique (u02_policy_approval_request_id, actor_id),
  unique (u02_policy_approval_request_id, auth_session_id)
);

create table scaler.u02_policy_approval_vote_links (
  u02_policy_approval_confirmation_id uuid not null
    references scaler.u02_policy_approval_confirmations (
      u02_policy_approval_confirmation_id
    ),
  policy_kind scaler.u02_policy_kind not null,
  approval_vote_id uuid not null unique,
  primary key (u02_policy_approval_confirmation_id, policy_kind),
  constraint u02_policy_approval_vote_links_vote_fk
    foreign key (approval_vote_id)
    references scaler.approval_votes (approval_vote_id)
    deferrable initially deferred
);

create table scaler.u02_policy_approval_finalizations (
  u02_policy_approval_finalization_id uuid primary key,
  u02_policy_approval_request_id uuid not null unique
    references scaler.u02_policy_approval_requests (u02_policy_approval_request_id),
  u02_policy_candidate_id uuid not null unique
    references scaler.u02_policy_candidates (u02_policy_candidate_id),
  retention_transition_id uuid not null unique
    references scaler.governance_transitions (transition_id),
  storage_backup_transition_id uuid not null unique
    references scaler.governance_transitions (transition_id),
  retention_policy_version_id uuid not null unique
    references scaler.retention_policy_versions (retention_policy_version_id),
  storage_backup_policy_version_id uuid not null unique
    references scaler.storage_backup_policy_versions (storage_backup_policy_version_id),
  confirmation_ids uuid[] not null check (cardinality(confirmation_ids) = 2),
  finalized_by_actor_id uuid not null references scaler.actors (actor_id),
  finalized_auth_user_id uuid not null,
  finalized_auth_session_id uuid not null,
  finalized_at timestamptz not null,
  finalization_hash text not null unique check (finalization_hash ~ '^[0-9a-f]{64}$')
);

create index u02_policy_approval_requests_candidate_idx
on scaler.u02_policy_approval_requests (u02_policy_candidate_id, requested_at desc);
create index u02_policy_approval_confirmations_actor_idx
on scaler.u02_policy_approval_confirmations (actor_id, confirmed_at desc);
create index u02_policy_approval_finalizations_actor_idx
on scaler.u02_policy_approval_finalizations (finalized_by_actor_id, finalized_at desc);

create function scaler.u02_policy_candidate_payload_hash(
  p_project_ref text,
  p_retention_policy_version_id uuid,
  p_retention_version_label text,
  p_retention_document jsonb,
  p_retention_document_hash text,
  p_storage_backup_policy_version_id uuid,
  p_storage_backup_version_label text,
  p_storage_backup_document jsonb,
  p_storage_backup_document_hash text,
  p_source_ref text
) returns text
language sql
immutable
strict
set search_path = ''
as $$
  select encode(extensions.digest(convert_to(jsonb_build_object(
    'project_ref', p_project_ref,
    'retention_policy_version_id', p_retention_policy_version_id,
    'retention_version_label', p_retention_version_label,
    'retention_document', p_retention_document,
    'retention_document_hash', p_retention_document_hash,
    'storage_backup_policy_version_id', p_storage_backup_policy_version_id,
    'storage_backup_version_label', p_storage_backup_version_label,
    'storage_backup_document', p_storage_backup_document,
    'storage_backup_document_hash', p_storage_backup_document_hash,
    'source_ref', p_source_ref
  )::text, 'UTF8'), 'sha256'), 'hex')
$$;

create function scaler.u02_policy_approval_request_payload_hash(
  p_u02_policy_approval_request_id uuid,
  p_u02_policy_candidate_id uuid,
  p_retention_transition_id uuid,
  p_storage_backup_transition_id uuid,
  p_requested_by_actor_id uuid,
  p_responsible_owner_actor_id uuid,
  p_requested_at timestamptz,
  p_approval_deadline timestamptz,
  p_candidate_payload_hash text,
  p_rationale text
) returns text
language sql
immutable
strict
set search_path = ''
as $$
  select encode(extensions.digest(convert_to(jsonb_build_object(
    'u02_policy_approval_request_id', p_u02_policy_approval_request_id,
    'u02_policy_candidate_id', p_u02_policy_candidate_id,
    'retention_transition_id', p_retention_transition_id,
    'storage_backup_transition_id', p_storage_backup_transition_id,
    'requested_by_actor_id', p_requested_by_actor_id,
    'responsible_owner_actor_id', p_responsible_owner_actor_id,
    'requested_at_utc_binary', encode(pg_catalog.timestamptz_send(p_requested_at), 'hex'),
    'approval_deadline_utc_binary', encode(pg_catalog.timestamptz_send(p_approval_deadline), 'hex'),
    'candidate_payload_hash', p_candidate_payload_hash,
    'rationale', p_rationale
  )::text, 'UTF8'), 'sha256'), 'hex')
$$;

create function scaler.u02_policy_approval_finalization_hash(
  p_u02_policy_approval_finalization_id uuid,
  p_u02_policy_approval_request_id uuid,
  p_u02_policy_candidate_id uuid,
  p_retention_transition_id uuid,
  p_storage_backup_transition_id uuid,
  p_retention_policy_version_id uuid,
  p_storage_backup_policy_version_id uuid,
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
    'u02_policy_approval_finalization_id', p_u02_policy_approval_finalization_id,
    'u02_policy_approval_request_id', p_u02_policy_approval_request_id,
    'u02_policy_candidate_id', p_u02_policy_candidate_id,
    'retention_transition_id', p_retention_transition_id,
    'storage_backup_transition_id', p_storage_backup_transition_id,
    'retention_policy_version_id', p_retention_policy_version_id,
    'storage_backup_policy_version_id', p_storage_backup_policy_version_id,
    'confirmation_ids', to_jsonb(p_confirmation_ids),
    'finalized_by_actor_id', p_finalized_by_actor_id,
    'finalized_auth_user_id', p_finalized_auth_user_id,
    'finalized_auth_session_id', p_finalized_auth_session_id,
    'finalized_at_utc_binary', encode(pg_catalog.timestamptz_send(p_finalized_at), 'hex')
  )::text, 'UTF8'), 'sha256'), 'hex')
$$;

create function scaler.validate_u02_policy_candidate() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.candidate_payload_hash <> scaler.u02_policy_candidate_payload_hash(
    new.project_ref,
    new.retention_policy_version_id,
    new.retention_version_label,
    new.retention_document,
    new.retention_document_hash,
    new.storage_backup_policy_version_id,
    new.storage_backup_version_label,
    new.storage_backup_document,
    new.storage_backup_document_hash,
    new.source_ref
  ) then
    raise exception 'U02 policy candidate payload hash mismatch'
      using errcode = '22000';
  end if;
  if jsonb_array_length(new.retention_document -> 'data_class_rules') <> 6 then
    raise exception 'U02 retention candidate must contain all six data classes'
      using errcode = '22000';
  end if;
  return new;
end;
$$;

create function scaler.validate_u02_policy_approval_request() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  candidate_row scaler.u02_policy_candidates%rowtype;
begin
  select * into strict candidate_row
  from scaler.u02_policy_candidates
  where u02_policy_candidate_id = new.u02_policy_candidate_id;

  if new.candidate_payload_hash <> candidate_row.candidate_payload_hash
     or new.request_payload_hash <> scaler.u02_policy_approval_request_payload_hash(
       new.u02_policy_approval_request_id,
       new.u02_policy_candidate_id,
       new.retention_transition_id,
       new.storage_backup_transition_id,
       new.requested_by_actor_id,
       new.responsible_owner_actor_id,
       new.requested_at,
       new.approval_deadline,
       new.candidate_payload_hash,
       new.rationale
     ) then
    raise exception 'U02 policy approval request does not bind the exact candidate payload'
      using errcode = '22000';
  end if;
  if (select count(*)
      from scaler.actor_auth_bindings binding
      where binding.actor_id in (
        '00000000-0000-0000-0000-000000000001'::uuid,
        '00000000-0000-0000-0000-000000000002'::uuid
      )
        and binding.identity_source = 'supabase_auth'
        and new.requested_at >= binding.valid_from
        and new.requested_at < binding.valid_until) <> 2 then
    raise exception 'U02 policy approval requires current CEO and CTO Auth bindings'
      using errcode = '42501';
  end if;
  if exists (
    select 1 from scaler.u02_policy_approval_requests prior
    where prior.u02_policy_candidate_id = new.u02_policy_candidate_id
      and not exists (
        select 1 from scaler.u02_policy_approval_finalizations finalization
        where finalization.u02_policy_approval_request_id =
          prior.u02_policy_approval_request_id
      )
      and not exists (
        select 1 from scaler.u02_policy_approval_confirmations confirmation
        where confirmation.u02_policy_approval_request_id =
          prior.u02_policy_approval_request_id
          and confirmation.decision = 'reject'
      )
      and new.requested_at < prior.approval_deadline
  ) then
    raise exception 'U02 policy candidate already has a pending approval request'
      using errcode = '23P01';
  end if;
  return new;
end;
$$;

create function scaler.validate_u02_policy_approval_confirmation() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  request_row scaler.u02_policy_approval_requests%rowtype;
  actor_row record;
begin
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('scaler:u02-policy-approval', 0)
  );
  select * into strict request_row
  from scaler.u02_policy_approval_requests
  where u02_policy_approval_request_id = new.u02_policy_approval_request_id;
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
    raise exception 'U02 confirmation requires an active bound CEO or CTO session'
      using errcode = '42501';
  end if;
  if new.request_payload_hash <> request_row.request_payload_hash
     or new.candidate_payload_hash <> request_row.candidate_payload_hash then
    raise exception 'U02 confirmation payload hash mismatch'
      using errcode = '22000';
  end if;
  if new.confirmed_at < request_row.requested_at
     or new.confirmed_at >= request_row.approval_deadline then
    raise exception 'U02 confirmation is outside the approval window'
      using errcode = '55000';
  end if;
  if exists (
    select 1 from scaler.u02_policy_approval_confirmations confirmation
    where confirmation.u02_policy_approval_request_id =
      new.u02_policy_approval_request_id
      and confirmation.decision = 'reject'
  ) or exists (
    select 1 from scaler.u02_policy_approval_finalizations finalization
    where finalization.u02_policy_approval_request_id =
      new.u02_policy_approval_request_id
  ) then
    raise exception 'U02 policy approval request is already terminal'
      using errcode = '55000';
  end if;
  return new;
end;
$$;

create function scaler.u02_policy_approval_summary(
  p_u02_policy_approval_request_id uuid,
  p_caller_actor_id uuid
) returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'request_id', request.u02_policy_approval_request_id,
    'candidate_id', candidate.u02_policy_candidate_id,
    'project_ref', candidate.project_ref,
    'source_ref', candidate.source_ref,
    'candidate_payload_hash', candidate.candidate_payload_hash,
    'request_payload_hash', request.request_payload_hash,
    'retention_transition_id', request.retention_transition_id,
    'storage_backup_transition_id', request.storage_backup_transition_id,
    'requested_at', request.requested_at,
    'approval_deadline', request.approval_deadline,
    'rationale', request.rationale,
    'caller_role', actor.actor_role,
    'caller_decision', (
      select confirmation.decision::text
      from scaler.u02_policy_approval_confirmations confirmation
      where confirmation.u02_policy_approval_request_id =
        request.u02_policy_approval_request_id
        and confirmation.actor_id = p_caller_actor_id
    ),
    'approvals_received', (
      select count(*)
      from scaler.u02_policy_approval_confirmations confirmation
      where confirmation.u02_policy_approval_request_id =
        request.u02_policy_approval_request_id
        and confirmation.decision = 'approve'
    ),
    'rejections_received', (
      select count(*)
      from scaler.u02_policy_approval_confirmations confirmation
      where confirmation.u02_policy_approval_request_id =
        request.u02_policy_approval_request_id
        and confirmation.decision = 'reject'
    ),
    'required_approvals', 2,
    'finalized', exists (
      select 1 from scaler.u02_policy_approval_finalizations finalization
      where finalization.u02_policy_approval_request_id =
        request.u02_policy_approval_request_id
    ),
    'official_policy_created', exists (
      select 1 from scaler.u02_policy_approval_finalizations finalization
      where finalization.u02_policy_approval_request_id =
        request.u02_policy_approval_request_id
    ),
    'u02_closure_evidence_created_by_this_workflow', false,
    'u02_closure_evidence_exists', exists (
      select 1 from scaler.u02_closure_evidence evidence
      where evidence.retention_policy_version_id =
        candidate.retention_policy_version_id
        and evidence.storage_backup_policy_version_id =
          candidate.storage_backup_policy_version_id
    ),
    'policy_bundle', jsonb_build_object(
      'retention_policy', jsonb_build_object(
        'retention_policy_version_id', candidate.retention_policy_version_id,
        'version_label', candidate.retention_version_label,
        'document', candidate.retention_document,
        'document_sha256', candidate.retention_document_hash,
        'approval_target_ref', scaler.retention_policy_approval_target_ref(
          candidate.retention_policy_version_id,
          candidate.retention_document_hash
        )
      ),
      'storage_backup_policy', jsonb_build_object(
        'storage_backup_policy_version_id', candidate.storage_backup_policy_version_id,
        'version_label', candidate.storage_backup_version_label,
        'document', candidate.storage_backup_document,
        'document_sha256', candidate.storage_backup_document_hash,
        'approval_target_ref', scaler.storage_backup_policy_approval_target_ref(
          candidate.storage_backup_policy_version_id,
          candidate.storage_backup_document_hash
        )
      )
    )
  )
  from scaler.u02_policy_approval_requests request
  join scaler.u02_policy_candidates candidate using (u02_policy_candidate_id)
  join scaler.actors actor on actor.actor_id = p_caller_actor_id
  where request.u02_policy_approval_request_id = p_u02_policy_approval_request_id
    and p_caller_actor_id in (
      '00000000-0000-0000-0000-000000000001'::uuid,
      '00000000-0000-0000-0000-000000000002'::uuid
    )
$$;

create or replace function scaler.validate_authenticated_approval_vote() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  query_confirmation scaler.runtime_query_grant_confirmations%rowtype;
  query_request scaler.runtime_query_grant_requests%rowtype;
  u02_confirmation scaler.u02_policy_approval_confirmations%rowtype;
  u02_request scaler.u02_policy_approval_requests%rowtype;
  u02_policy_kind_value scaler.u02_policy_kind;
  expected_transition_id uuid;
  expected_requirement_keys text[];
begin
  select confirmation.* into query_confirmation
  from scaler.runtime_query_grant_vote_links link
  join scaler.runtime_query_grant_confirmations confirmation using (
    runtime_query_grant_confirmation_id
  )
  where link.approval_vote_id = new.approval_vote_id;

  if query_confirmation.runtime_query_grant_confirmation_id is not null then
    select * into strict query_request
    from scaler.runtime_query_grant_requests
    where runtime_query_grant_request_id =
      query_confirmation.runtime_query_grant_request_id;
    expected_requirement_keys := case query_confirmation.actor_id
      when '00000000-0000-0000-0000-000000000001'::uuid
        then array['base:cross_representative']
      when '00000000-0000-0000-0000-000000000002'::uuid
        then array['base:owner']
      else null
    end;
    if query_confirmation.decision <> 'approve'
       or new.transition_id <> query_request.transition_id
       or new.approver_actor_id <> query_confirmation.actor_id
       or new.outcome <> query_confirmation.decision::text
       or new.satisfies_requirement_keys is distinct from expected_requirement_keys
       or new.decided_at <> query_confirmation.confirmed_at
       or new.rationale <> query_confirmation.rationale then
      raise exception 'ApprovalVote differs from its authenticated query grant confirmation'
        using errcode = '42501';
    end if;
    return new;
  end if;

  select confirmation.* into u02_confirmation
  from scaler.u02_policy_approval_vote_links link
  join scaler.u02_policy_approval_confirmations confirmation using (
    u02_policy_approval_confirmation_id
  )
  where link.approval_vote_id = new.approval_vote_id;

  if u02_confirmation.u02_policy_approval_confirmation_id is null then
    perform scaler.require_request_actor_binding(new.approver_actor_id);
    return new;
  end if;

  select link.policy_kind into strict u02_policy_kind_value
  from scaler.u02_policy_approval_vote_links link
  where link.approval_vote_id = new.approval_vote_id;

  select * into strict u02_request
  from scaler.u02_policy_approval_requests
  where u02_policy_approval_request_id =
    u02_confirmation.u02_policy_approval_request_id;
  expected_transition_id := case u02_policy_kind_value
    when 'retention'::scaler.u02_policy_kind then u02_request.retention_transition_id
    else u02_request.storage_backup_transition_id
  end;
  expected_requirement_keys := case u02_confirmation.actor_id
    when '00000000-0000-0000-0000-000000000001'::uuid
      then array['base:owner']
    when '00000000-0000-0000-0000-000000000002'::uuid
      then array['base:cross_representative']
    else null
  end;
  if u02_confirmation.decision <> 'approve'
     or new.transition_id <> expected_transition_id
     or new.approver_actor_id <> u02_confirmation.actor_id
     or new.outcome <> u02_confirmation.decision::text
     or new.satisfies_requirement_keys is distinct from expected_requirement_keys
     or new.decided_at <> u02_confirmation.confirmed_at
     or new.rationale <> u02_confirmation.rationale then
    raise exception 'ApprovalVote differs from its authenticated U02 confirmation'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create or replace function scaler.validate_retention_policy_version() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.created_by_actor_id <> '00000000-0000-0000-0000-000000000001'::uuid
     or (
       not (
         current_database() = 'scaler_acceptance'
         and pg_catalog.pg_has_role(session_user, 'pg_database_owner', 'member')
       )
       and not exists (
         select 1 from scaler.u02_policy_candidates candidate
         where candidate.retention_policy_version_id = new.retention_policy_version_id
           and candidate.retention_version_label = new.version_label
           and candidate.retention_document_hash = new.policy_document_hash
       )
     )
     or not scaler.governed_transition_approved(
       new.governance_transition_id,
       scaler.retention_policy_approval_target_ref(
         new.retention_policy_version_id,
         new.policy_document_hash
       ),
       '00000000-0000-0000-0000-000000000001'::uuid,
       array[
         '00000000-0000-0000-0000-000000000001'::uuid,
         '00000000-0000-0000-0000-000000000002'::uuid
       ]
     ) then
    raise exception 'retention policy requires a registered exact-hash candidate and distinct CEO/CTO approval'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create or replace function scaler.validate_storage_backup_policy_version() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.created_by_actor_id <> '00000000-0000-0000-0000-000000000001'::uuid
     or (
       not (
         current_database() = 'scaler_acceptance'
         and pg_catalog.pg_has_role(session_user, 'pg_database_owner', 'member')
       )
       and not exists (
         select 1 from scaler.u02_policy_candidates candidate
         where candidate.storage_backup_policy_version_id =
           new.storage_backup_policy_version_id
           and candidate.storage_backup_version_label = new.version_label
           and candidate.storage_backup_document_hash = new.policy_document_hash
           and (candidate.storage_backup_document ->> 'database_backup_interval_hours')::integer =
             new.database_backup_interval_hours
           and (candidate.storage_backup_document ->> 'storage_backup_interval_hours')::integer =
             new.storage_backup_interval_hours
           and (candidate.storage_backup_document ->> 'offsite_copy_required')::boolean =
             new.offsite_copy_required
           and (candidate.storage_backup_document ->> 'encryption_required')::boolean =
             new.encryption_required
           and (candidate.storage_backup_document ->> 'restore_test_interval_days')::integer =
             new.restore_test_interval_days
       )
     )
     or not scaler.governed_transition_approved(
       new.governance_transition_id,
       scaler.storage_backup_policy_approval_target_ref(
         new.storage_backup_policy_version_id,
         new.policy_document_hash
       ),
       '00000000-0000-0000-0000-000000000001'::uuid,
       array[
         '00000000-0000-0000-0000-000000000001'::uuid,
         '00000000-0000-0000-0000-000000000002'::uuid
       ]
     ) then
    raise exception 'storage backup policy requires a registered exact-hash candidate and distinct CEO/CTO approval'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create function scaler.validate_u02_retention_rule() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if current_database() = 'scaler_acceptance'
     and pg_catalog.pg_has_role(session_user, 'pg_database_owner', 'member') then
    return new;
  end if;
  if not exists (
    select 1
    from scaler.u02_policy_candidates candidate,
      jsonb_array_elements(candidate.retention_document -> 'data_class_rules') rule
    where candidate.retention_policy_version_id = new.retention_policy_version_id
      and rule ->> 'data_class' = new.data_class
      and (rule ->> 'retention_days')::integer is not distinct from new.retention_days
      and (rule ->> 'retain_indefinitely')::boolean = new.retain_indefinitely
      and rule ->> 'deletion_mode' = new.deletion_mode
      and (rule ->> 'legal_hold_overrides_deletion')::boolean =
        new.legal_hold_overrides_deletion
      and rule ->> 'rationale' = new.rationale
  ) then
    raise exception 'retention rule differs from its registered U02 candidate'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create function scaler.finalize_u02_policy_approval(
  p_u02_policy_approval_request_id uuid,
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
  request_row scaler.u02_policy_approval_requests%rowtype;
  candidate_row scaler.u02_policy_candidates%rowtype;
  confirmation_row scaler.u02_policy_approval_confirmations%rowtype;
  confirmation_ids uuid[];
  policy_kind scaler.u02_policy_kind;
  transition_id uuid;
  vote_id uuid;
  finalization_id uuid := extensions.gen_random_uuid();
  rule jsonb;
begin
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('scaler:u02-policy-approval', 0)
  );
  select * into strict request_row
  from scaler.u02_policy_approval_requests
  where u02_policy_approval_request_id = p_u02_policy_approval_request_id
  for update;
  if exists (
    select 1 from scaler.u02_policy_approval_finalizations finalization
    where finalization.u02_policy_approval_request_id =
      p_u02_policy_approval_request_id
  ) then
    return;
  end if;
  if p_finalized_at >= request_row.approval_deadline
     or exists (
       select 1 from scaler.u02_policy_approval_confirmations confirmation
       where confirmation.u02_policy_approval_request_id =
         p_u02_policy_approval_request_id
         and confirmation.decision = 'reject'
     )
     or (select count(*)
         from scaler.u02_policy_approval_confirmations confirmation
         where confirmation.u02_policy_approval_request_id =
           p_u02_policy_approval_request_id
           and confirmation.decision = 'approve'
           and confirmation.actor_id in (
             '00000000-0000-0000-0000-000000000001'::uuid,
             '00000000-0000-0000-0000-000000000002'::uuid
           )) <> 2 then
    raise exception 'U02 policy approval requires two timely representative approvals'
      using errcode = '42501';
  end if;
  select * into strict candidate_row
  from scaler.u02_policy_candidates
  where u02_policy_candidate_id = request_row.u02_policy_candidate_id;

  insert into scaler.governance_transitions (
    transition_id, target_ref, from_status, to_status,
    requested_by_actor_id, responsible_owner_actor_id, policy_version_id,
    requested_at, effective_at, rationale, operation_outcome
  ) values
    (
      request_row.retention_transition_id,
      scaler.retention_policy_approval_target_ref(
        candidate_row.retention_policy_version_id,
        candidate_row.retention_document_hash
      ),
      'candidate', 'approved', request_row.requested_by_actor_id,
      request_row.responsible_owner_actor_id,
      candidate_row.u02_policy_candidate_id, request_row.requested_at,
      p_finalized_at, request_row.rationale, 'PASS'
    ),
    (
      request_row.storage_backup_transition_id,
      scaler.storage_backup_policy_approval_target_ref(
        candidate_row.storage_backup_policy_version_id,
        candidate_row.storage_backup_document_hash
      ),
      'candidate', 'approved', request_row.requested_by_actor_id,
      request_row.responsible_owner_actor_id,
      candidate_row.u02_policy_candidate_id, request_row.requested_at,
      p_finalized_at, request_row.rationale, 'PASS'
    );

  for confirmation_row in
    select * from scaler.u02_policy_approval_confirmations confirmation
    where confirmation.u02_policy_approval_request_id =
      p_u02_policy_approval_request_id
      and confirmation.decision = 'approve'
    order by confirmation.actor_id
  loop
    foreach policy_kind in array array[
      'retention'::scaler.u02_policy_kind,
      'storage_backup'::scaler.u02_policy_kind
    ] loop
      vote_id := extensions.gen_random_uuid();
      transition_id := case policy_kind
        when 'retention'::scaler.u02_policy_kind
          then request_row.retention_transition_id
        else request_row.storage_backup_transition_id
      end;
      insert into scaler.u02_policy_approval_vote_links (
        u02_policy_approval_confirmation_id, policy_kind, approval_vote_id
      ) values (
        confirmation_row.u02_policy_approval_confirmation_id,
        policy_kind,
        vote_id
      );
      insert into scaler.approval_votes (
        approval_vote_id, transition_id, approver_actor_id, approver_role,
        outcome, satisfies_requirement_keys, decided_at, rationale
      ) values (
        vote_id,
        transition_id,
        confirmation_row.actor_id,
        (select actor_role from scaler.actors
         where actor_id = confirmation_row.actor_id),
        'approve',
        case confirmation_row.actor_id
          when '00000000-0000-0000-0000-000000000001'::uuid
            then array['base:owner']
          else array['base:cross_representative']
        end,
        confirmation_row.confirmed_at,
        confirmation_row.rationale
      );
    end loop;
  end loop;

  insert into scaler.retention_policy_versions (
    retention_policy_version_id, version_label, governance_transition_id,
    policy_document_hash, effective_at, created_by_actor_id,
    supersedes_policy_version_id
  ) values (
    candidate_row.retention_policy_version_id,
    candidate_row.retention_version_label,
    request_row.retention_transition_id,
    candidate_row.retention_document_hash,
    p_finalized_at,
    request_row.responsible_owner_actor_id,
    null
  );
  for rule in select value from jsonb_array_elements(
    candidate_row.retention_document -> 'data_class_rules'
  ) loop
    insert into scaler.retention_rules (
      retention_rule_id, retention_policy_version_id, data_class,
      retention_days, retain_indefinitely, deletion_mode,
      legal_hold_overrides_deletion, rationale
    ) values (
      extensions.gen_random_uuid(),
      candidate_row.retention_policy_version_id,
      rule ->> 'data_class',
      (rule ->> 'retention_days')::integer,
      (rule ->> 'retain_indefinitely')::boolean,
      rule ->> 'deletion_mode',
      (rule ->> 'legal_hold_overrides_deletion')::boolean,
      rule ->> 'rationale'
    );
  end loop;
  insert into scaler.storage_backup_policy_versions (
    storage_backup_policy_version_id, version_label, governance_transition_id,
    policy_document_hash, database_backup_interval_hours,
    storage_backup_interval_hours, offsite_copy_required,
    encryption_required, restore_test_interval_days, effective_at,
    created_by_actor_id, supersedes_policy_version_id
  ) values (
    candidate_row.storage_backup_policy_version_id,
    candidate_row.storage_backup_version_label,
    request_row.storage_backup_transition_id,
    candidate_row.storage_backup_document_hash,
    (candidate_row.storage_backup_document ->> 'database_backup_interval_hours')::integer,
    (candidate_row.storage_backup_document ->> 'storage_backup_interval_hours')::integer,
    (candidate_row.storage_backup_document ->> 'offsite_copy_required')::boolean,
    (candidate_row.storage_backup_document ->> 'encryption_required')::boolean,
    (candidate_row.storage_backup_document ->> 'restore_test_interval_days')::integer,
    p_finalized_at,
    request_row.responsible_owner_actor_id,
    null
  );

  select array_agg(
    confirmation.u02_policy_approval_confirmation_id order by confirmation.actor_id
  ) into confirmation_ids
  from scaler.u02_policy_approval_confirmations confirmation
  where confirmation.u02_policy_approval_request_id =
    p_u02_policy_approval_request_id
    and confirmation.decision = 'approve';

  insert into scaler.u02_policy_approval_finalizations (
    u02_policy_approval_finalization_id, u02_policy_approval_request_id,
    u02_policy_candidate_id, retention_transition_id,
    storage_backup_transition_id, retention_policy_version_id,
    storage_backup_policy_version_id, confirmation_ids,
    finalized_by_actor_id, finalized_auth_user_id,
    finalized_auth_session_id, finalized_at, finalization_hash
  ) values (
    finalization_id,
    p_u02_policy_approval_request_id,
    candidate_row.u02_policy_candidate_id,
    request_row.retention_transition_id,
    request_row.storage_backup_transition_id,
    candidate_row.retention_policy_version_id,
    candidate_row.storage_backup_policy_version_id,
    confirmation_ids,
    p_finalized_by_actor_id,
    p_finalized_auth_user_id,
    p_finalized_auth_session_id,
    p_finalized_at,
    scaler.u02_policy_approval_finalization_hash(
      finalization_id,
      p_u02_policy_approval_request_id,
      candidate_row.u02_policy_candidate_id,
      request_row.retention_transition_id,
      request_row.storage_backup_transition_id,
      candidate_row.retention_policy_version_id,
      candidate_row.storage_backup_policy_version_id,
      confirmation_ids,
      p_finalized_by_actor_id,
      p_finalized_auth_user_id,
      p_finalized_auth_session_id,
      p_finalized_at
    )
  );
end;
$$;

create function public.scaler_review_u02_policy_candidate(
  p_candidate_id uuid
) returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  actor_row record;
  candidate_row scaler.u02_policy_candidates%rowtype;
begin
  select * into actor_row from scaler.current_bound_actor();
  if actor_row.actor_id is null or actor_row.actor_id not in (
    '00000000-0000-0000-0000-000000000001'::uuid,
    '00000000-0000-0000-0000-000000000002'::uuid
  ) then
    raise exception 'only an authenticated CEO or CTO may review U02 candidates'
      using errcode = '42501';
  end if;
  select * into strict candidate_row
  from scaler.u02_policy_candidates
  where u02_policy_candidate_id = p_candidate_id;
  return jsonb_build_object(
    'candidate_id', candidate_row.u02_policy_candidate_id,
    'project_ref', candidate_row.project_ref,
    'source_ref', candidate_row.source_ref,
    'candidate_payload_hash', candidate_row.candidate_payload_hash,
    'governance_status', 'candidate',
    'official_policy', false,
    'required_approver_roles', jsonb_build_array('ceo', 'cto'),
    'retention_policy', jsonb_build_object(
      'retention_policy_version_id', candidate_row.retention_policy_version_id,
      'version_label', candidate_row.retention_version_label,
      'document', candidate_row.retention_document,
      'document_sha256', candidate_row.retention_document_hash,
      'approval_target_ref', scaler.retention_policy_approval_target_ref(
        candidate_row.retention_policy_version_id,
        candidate_row.retention_document_hash
      )
    ),
    'storage_backup_policy', jsonb_build_object(
      'storage_backup_policy_version_id', candidate_row.storage_backup_policy_version_id,
      'version_label', candidate_row.storage_backup_version_label,
      'document', candidate_row.storage_backup_document,
      'document_sha256', candidate_row.storage_backup_document_hash,
      'approval_target_ref', scaler.storage_backup_policy_approval_target_ref(
        candidate_row.storage_backup_policy_version_id,
        candidate_row.storage_backup_document_hash
      )
    )
  );
exception when no_data_found then
  raise exception 'U02 policy candidate is unavailable' using errcode = '42501';
end;
$$;

create function public.scaler_request_u02_policy_approval(
  p_candidate_id uuid,
  p_expected_candidate_payload_hash text,
  p_rationale text
) returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  actor_row record;
  candidate_row scaler.u02_policy_candidates%rowtype;
  request_id uuid := extensions.gen_random_uuid();
  retention_transition_id uuid := extensions.gen_random_uuid();
  storage_backup_transition_id uuid := extensions.gen_random_uuid();
  requested_at timestamptz := statement_timestamp();
  approval_deadline timestamptz := requested_at + interval '1 hour';
  normalized_rationale text := btrim(coalesce(p_rationale, ''));
begin
  select * into actor_row from scaler.current_bound_actor();
  if actor_row.actor_id is distinct from
     '00000000-0000-0000-0000-000000000001'::uuid then
    raise exception 'only the authenticated CEO may request U02 policy approval'
      using errcode = '42501';
  end if;
  if normalized_rationale = '' or length(normalized_rationale) > 1000 then
    raise exception 'U02 approval request rationale must contain 1 to 1000 characters'
      using errcode = '22000';
  end if;
  select * into strict candidate_row
  from scaler.u02_policy_candidates
  where u02_policy_candidate_id = p_candidate_id;
  if p_expected_candidate_payload_hash is distinct from
     candidate_row.candidate_payload_hash then
    raise exception 'U02 candidate payload hash mismatch' using errcode = '22000';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('scaler:u02-policy-approval', 0)
  );
  insert into scaler.u02_policy_approval_requests (
    u02_policy_approval_request_id, u02_policy_candidate_id,
    retention_transition_id, storage_backup_transition_id,
    requested_by_actor_id, responsible_owner_actor_id,
    requested_at, approval_deadline, candidate_payload_hash,
    request_payload_hash, rationale
  ) values (
    request_id,
    candidate_row.u02_policy_candidate_id,
    retention_transition_id,
    storage_backup_transition_id,
    actor_row.actor_id,
    actor_row.actor_id,
    requested_at,
    approval_deadline,
    candidate_row.candidate_payload_hash,
    scaler.u02_policy_approval_request_payload_hash(
      request_id,
      candidate_row.u02_policy_candidate_id,
      retention_transition_id,
      storage_backup_transition_id,
      actor_row.actor_id,
      actor_row.actor_id,
      requested_at,
      approval_deadline,
      candidate_row.candidate_payload_hash,
      normalized_rationale
    ),
    normalized_rationale
  );
  return scaler.u02_policy_approval_summary(request_id, actor_row.actor_id);
end;
$$;

create function public.scaler_review_u02_policy_approval(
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
    raise exception 'only an authenticated CEO or CTO may review U02 approval requests'
      using errcode = '42501';
  end if;
  result := scaler.u02_policy_approval_summary(p_request_id, actor_row.actor_id);
  if result is null then
    raise exception 'U02 policy approval request is unavailable'
      using errcode = '42501';
  end if;
  return result;
end;
$$;

create function public.scaler_confirm_u02_policy_approval(
  p_request_id uuid,
  p_decision text,
  p_expected_candidate_payload_hash text,
  p_rationale text
) returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  actor_row record;
  request_row scaler.u02_policy_approval_requests%rowtype;
  decision scaler.runtime_query_grant_decision;
  confirmed_at timestamptz := statement_timestamp();
  normalized_rationale text := btrim(coalesce(p_rationale, ''));
begin
  select * into actor_row from scaler.current_bound_actor();
  if actor_row.actor_id is null or actor_row.actor_id not in (
    '00000000-0000-0000-0000-000000000001'::uuid,
    '00000000-0000-0000-0000-000000000002'::uuid
  ) then
    raise exception 'only an authenticated CEO or CTO may confirm U02 approval'
      using errcode = '42501';
  end if;
  if p_decision is null or p_decision not in ('approve', 'reject') then
    raise exception 'U02 policy decision must be approve or reject'
      using errcode = '22000';
  end if;
  if normalized_rationale = '' or length(normalized_rationale) > 1000 then
    raise exception 'U02 confirmation rationale must contain 1 to 1000 characters'
      using errcode = '22000';
  end if;
  decision := p_decision::scaler.runtime_query_grant_decision;
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('scaler:u02-policy-approval', 0)
  );
  select * into strict request_row
  from scaler.u02_policy_approval_requests
  where u02_policy_approval_request_id = p_request_id
  for update;
  if p_expected_candidate_payload_hash is distinct from
     request_row.candidate_payload_hash then
    raise exception 'U02 candidate payload hash mismatch' using errcode = '22000';
  end if;

  insert into scaler.u02_policy_approval_confirmations (
    u02_policy_approval_confirmation_id, u02_policy_approval_request_id,
    actor_id, auth_user_id, auth_session_id, decision,
    request_payload_hash, candidate_payload_hash, confirmed_at, rationale
  ) values (
    extensions.gen_random_uuid(),
    p_request_id,
    actor_row.actor_id,
    scaler.current_request_auth_subject(),
    scaler.current_request_auth_session_id(),
    decision,
    request_row.request_payload_hash,
    request_row.candidate_payload_hash,
    confirmed_at,
    normalized_rationale
  );

  if decision = 'approve'
     and not exists (
       select 1 from scaler.u02_policy_approval_confirmations confirmation
       where confirmation.u02_policy_approval_request_id = p_request_id
         and confirmation.decision = 'reject'
     )
     and (select count(*)
          from scaler.u02_policy_approval_confirmations confirmation
          where confirmation.u02_policy_approval_request_id = p_request_id
            and confirmation.decision = 'approve'
            and confirmation.actor_id in (
              '00000000-0000-0000-0000-000000000001'::uuid,
              '00000000-0000-0000-0000-000000000002'::uuid
            )) = 2 then
    perform scaler.finalize_u02_policy_approval(
      p_request_id,
      actor_row.actor_id,
      scaler.current_request_auth_subject(),
      scaler.current_request_auth_session_id(),
      confirmed_at
    );
  end if;
  return scaler.u02_policy_approval_summary(p_request_id, actor_row.actor_id);
end;
$$;

create trigger u02_policy_candidates_validate
before insert on scaler.u02_policy_candidates
for each row execute function scaler.validate_u02_policy_candidate();
create trigger u02_policy_candidates_reject_mutation
before update or delete on scaler.u02_policy_candidates
for each row execute function scaler.reject_mutation();
create trigger u02_policy_approval_requests_validate
before insert on scaler.u02_policy_approval_requests
for each row execute function scaler.validate_u02_policy_approval_request();
create trigger u02_policy_approval_requests_reject_mutation
before update or delete on scaler.u02_policy_approval_requests
for each row execute function scaler.reject_mutation();
create trigger u02_policy_approval_confirmations_validate
before insert on scaler.u02_policy_approval_confirmations
for each row execute function scaler.validate_u02_policy_approval_confirmation();
create trigger u02_policy_approval_confirmations_reject_mutation
before update or delete on scaler.u02_policy_approval_confirmations
for each row execute function scaler.reject_mutation();
create trigger u02_policy_approval_vote_links_reject_mutation
before update or delete on scaler.u02_policy_approval_vote_links
for each row execute function scaler.reject_mutation();
create trigger u02_policy_approval_finalizations_reject_mutation
before update or delete on scaler.u02_policy_approval_finalizations
for each row execute function scaler.reject_mutation();
create trigger retention_rules_u02_candidate_validate
before insert on scaler.retention_rules
for each row execute function scaler.validate_u02_retention_rule();

alter table scaler.u02_policy_candidates enable row level security;
alter table scaler.u02_policy_approval_requests enable row level security;
alter table scaler.u02_policy_approval_confirmations enable row level security;
alter table scaler.u02_policy_approval_vote_links enable row level security;
alter table scaler.u02_policy_approval_finalizations enable row level security;

insert into scaler.export_relation_registry (
  relation_name, relation_scope, primary_key_columns, rationale
) values
  ('u02_policy_candidates', 'authoritative', array['u02_policy_candidate_id'],
   'Immutable exact policy candidates; candidate registration is not approval or U02 closure evidence.'),
  ('u02_policy_approval_requests', 'authoritative', array['u02_policy_approval_request_id'],
   'CEO-authenticated approval request binding one U02 candidate payload and two policy transitions.'),
  ('u02_policy_approval_confirmations', 'authoritative', array['u02_policy_approval_confirmation_id'],
   'Append-only CEO and CTO decisions bound to distinct active Supabase Auth sessions.'),
  ('u02_policy_approval_vote_links', 'authoritative',
   array['u02_policy_approval_confirmation_id', 'policy_kind'],
   'Lineage from each authenticated representative confirmation to each exact policy approval vote.'),
  ('u02_policy_approval_finalizations', 'authoritative', array['u02_policy_approval_finalization_id'],
   'Atomic materialization record for approved U02 policies; never U02 closure or backup evidence.');

insert into scaler.u02_policy_candidates (
  u02_policy_candidate_id, project_ref,
  retention_policy_version_id, retention_version_label,
  retention_document, retention_document_hash,
  storage_backup_policy_version_id, storage_backup_version_label,
  storage_backup_document, storage_backup_document_hash,
  candidate_payload_hash, source_ref, registered_at
) values (
  'e16ae96c-a53b-4fdf-9846-af726aa3528c'::uuid,
  'hdqqfodlmiratsgohaft',
  '789522cd-ea1e-42e7-b510-88760111cb66'::uuid,
  'u02-retention-v1',
  $json${
    "purpose": "Vernier Scaler의 공식 지식, 감사 증거, 보안·회계 기록, 원본 자료 및 런타임 텔레메트리를 법적 보존과 최소 보유 원칙에 따라 관리한다.",
    "scope": "Supabase PostgreSQL 원장, Supabase Storage 원본 객체, Mac Studio에서 생성된 검증 백업 및 승인된 오프사이트 사본",
    "review_cycle_days": 365,
    "legal_hold_rule": "활성 legal hold는 모든 자동 삭제와 수명주기 만료보다 우선한다.",
    "personal_data_boundary": "공식 지식 원장에는 불필요한 개인정보 원문을 내장하지 않고 최소화·가명화된 주장과 원본 참조만 보존한다. 정보주체 요청이나 법령상 삭제 의무가 더 엄격하면 해당 의무가 우선한다.",
    "data_class_rules": [
      {"data_class":"knowledge_ledger","retention_days":null,"retain_indefinitely":true,"deletion_mode":"archive_then_delete","legal_hold_overrides_deletion":true,"rationale":"공식 지식의 계보와 승인 이력을 보존하되 개인정보 원문은 포함하지 않는다."},
      {"data_class":"audit_evidence","retention_days":2555,"retain_indefinitely":false,"deletion_mode":"archive_then_delete","legal_hold_overrides_deletion":true,"rationale":"대표 승인, 운영 증거 및 분쟁 대응을 위해 7년을 보존한다."},
      {"data_class":"security_records","retention_days":1095,"retain_indefinitely":false,"deletion_mode":"verified_delete","legal_hold_overrides_deletion":true,"rationale":"보안 사고 조사와 추세 분석을 위해 3년을 보존한다."},
      {"data_class":"financial_records","retention_days":3650,"retain_indefinitely":false,"deletion_mode":"archive_then_delete","legal_hold_overrides_deletion":true,"rationale":"상업장부와 영업상 중요서류의 10년 보존 요구를 보수적으로 충족한다."},
      {"data_class":"source_artifacts","retention_days":1095,"retain_indefinitely":false,"deletion_mode":"verified_delete","legal_hold_overrides_deletion":true,"rationale":"원본 검증과 재해석을 위해 3년을 기본 보존하며 계약·법적 의무가 더 길면 별도 정책 버전으로 연장한다."},
      {"data_class":"runtime_telemetry","retention_days":180,"retain_indefinitely":false,"deletion_mode":"verified_delete","legal_hold_overrides_deletion":true,"rationale":"운영 진단에 필요한 기간만 보존하여 민감정보와 비용 노출을 제한한다."}
    ]
  }$json$::jsonb,
  '34f4fb07ea74d73bcb0148f2f86a36e378ffb35814888935733dd99ce39956fb',
  'd2eb83e2-be5f-42e7-87e2-7625f349247d'::uuid,
  'u02-storage-backup-v1',
  $json${
    "database_backup_interval_hours": 12,
    "storage_backup_interval_hours": 12,
    "offsite_copy_required": true,
    "encryption_required": true,
    "restore_test_interval_days": 30,
    "minimum_immutability_days": 30,
    "source_storage_versioning_assumption": "Supabase Storage 객체 버전 관리를 사용할 수 없으므로 삭제 복구를 원본 서비스에 의존하지 않는다.",
    "encryption": {"format":"age","private_identity_offline_or_keychain_only":true,"repository_secret_storage_forbidden":true},
    "credential_separation": {"source_credential_read_only":true,"source_static_full_access_key_forbidden":true,"offsite_credential_list_read_create_only":true,"offsite_delete_capability":false,"independent_failure_domain_required":true},
    "backup_set_retention": [
      {"class":"every_12_hours","retention_days":14},
      {"class":"weekly_anchor","retention_days":84},
      {"class":"monthly_anchor","retention_days":365}
    ],
    "verification": {"database_dump_sha256_required":true,"storage_manifest_sha256_required":true,"per_object_sha256_required":true,"object_count_and_bytes_required":true,"offsite_readback_hash_required":true},
    "failure_rule": "DB, Storage, 암호화, 오프사이트 복사 또는 readback 검증 중 하나라도 실패하면 성공 증거를 생성하지 않는다."
  }$json$::jsonb,
  '0cb48e1997e6624774fa78799c6559e4374673b382c0744fba17532781de5573',
  scaler.u02_policy_candidate_payload_hash(
    'hdqqfodlmiratsgohaft',
    '789522cd-ea1e-42e7-b510-88760111cb66'::uuid,
    'u02-retention-v1',
    $json${
      "purpose": "Vernier Scaler의 공식 지식, 감사 증거, 보안·회계 기록, 원본 자료 및 런타임 텔레메트리를 법적 보존과 최소 보유 원칙에 따라 관리한다.",
      "scope": "Supabase PostgreSQL 원장, Supabase Storage 원본 객체, Mac Studio에서 생성된 검증 백업 및 승인된 오프사이트 사본",
      "review_cycle_days": 365,
      "legal_hold_rule": "활성 legal hold는 모든 자동 삭제와 수명주기 만료보다 우선한다.",
      "personal_data_boundary": "공식 지식 원장에는 불필요한 개인정보 원문을 내장하지 않고 최소화·가명화된 주장과 원본 참조만 보존한다. 정보주체 요청이나 법령상 삭제 의무가 더 엄격하면 해당 의무가 우선한다.",
      "data_class_rules": [
        {"data_class":"knowledge_ledger","retention_days":null,"retain_indefinitely":true,"deletion_mode":"archive_then_delete","legal_hold_overrides_deletion":true,"rationale":"공식 지식의 계보와 승인 이력을 보존하되 개인정보 원문은 포함하지 않는다."},
        {"data_class":"audit_evidence","retention_days":2555,"retain_indefinitely":false,"deletion_mode":"archive_then_delete","legal_hold_overrides_deletion":true,"rationale":"대표 승인, 운영 증거 및 분쟁 대응을 위해 7년을 보존한다."},
        {"data_class":"security_records","retention_days":1095,"retain_indefinitely":false,"deletion_mode":"verified_delete","legal_hold_overrides_deletion":true,"rationale":"보안 사고 조사와 추세 분석을 위해 3년을 보존한다."},
        {"data_class":"financial_records","retention_days":3650,"retain_indefinitely":false,"deletion_mode":"archive_then_delete","legal_hold_overrides_deletion":true,"rationale":"상업장부와 영업상 중요서류의 10년 보존 요구를 보수적으로 충족한다."},
        {"data_class":"source_artifacts","retention_days":1095,"retain_indefinitely":false,"deletion_mode":"verified_delete","legal_hold_overrides_deletion":true,"rationale":"원본 검증과 재해석을 위해 3년을 기본 보존하며 계약·법적 의무가 더 길면 별도 정책 버전으로 연장한다."},
        {"data_class":"runtime_telemetry","retention_days":180,"retain_indefinitely":false,"deletion_mode":"verified_delete","legal_hold_overrides_deletion":true,"rationale":"운영 진단에 필요한 기간만 보존하여 민감정보와 비용 노출을 제한한다."}
      ]
    }$json$::jsonb,
    '34f4fb07ea74d73bcb0148f2f86a36e378ffb35814888935733dd99ce39956fb',
    'd2eb83e2-be5f-42e7-87e2-7625f349247d'::uuid,
    'u02-storage-backup-v1',
    $json${
      "database_backup_interval_hours": 12,
      "storage_backup_interval_hours": 12,
      "offsite_copy_required": true,
      "encryption_required": true,
      "restore_test_interval_days": 30,
      "minimum_immutability_days": 30,
      "source_storage_versioning_assumption": "Supabase Storage 객체 버전 관리를 사용할 수 없으므로 삭제 복구를 원본 서비스에 의존하지 않는다.",
      "encryption": {"format":"age","private_identity_offline_or_keychain_only":true,"repository_secret_storage_forbidden":true},
      "credential_separation": {"source_credential_read_only":true,"source_static_full_access_key_forbidden":true,"offsite_credential_list_read_create_only":true,"offsite_delete_capability":false,"independent_failure_domain_required":true},
      "backup_set_retention": [
        {"class":"every_12_hours","retention_days":14},
        {"class":"weekly_anchor","retention_days":84},
        {"class":"monthly_anchor","retention_days":365}
      ],
      "verification": {"database_dump_sha256_required":true,"storage_manifest_sha256_required":true,"per_object_sha256_required":true,"object_count_and_bytes_required":true,"offsite_readback_hash_required":true},
      "failure_rule": "DB, Storage, 암호화, 오프사이트 복사 또는 readback 검증 중 하나라도 실패하면 성공 증거를 생성하지 않는다."
    }$json$::jsonb,
    '0cb48e1997e6624774fa78799c6559e4374673b382c0744fba17532781de5573',
    'docs/policies/u02-retention-storage-backup-v1.json'
  ),
  'docs/policies/u02-retention-storage-backup-v1.json',
  statement_timestamp()
);

revoke all on scaler.u02_policy_candidates from public, anon, authenticated, service_role;
revoke all on scaler.u02_policy_approval_requests from public, anon, authenticated, service_role;
revoke all on scaler.u02_policy_approval_confirmations from public, anon, authenticated, service_role;
revoke all on scaler.u02_policy_approval_vote_links from public, anon, authenticated, service_role;
revoke all on scaler.u02_policy_approval_finalizations from public, anon, authenticated, service_role;
revoke all on all functions in schema scaler from public, anon, authenticated, service_role;

revoke all on function public.scaler_review_u02_policy_candidate(uuid)
  from public, anon, service_role;
revoke all on function public.scaler_request_u02_policy_approval(uuid, text, text)
  from public, anon, service_role;
revoke all on function public.scaler_review_u02_policy_approval(uuid)
  from public, anon, service_role;
revoke all on function public.scaler_confirm_u02_policy_approval(uuid, text, text, text)
  from public, anon, service_role;
grant execute on function public.scaler_review_u02_policy_candidate(uuid)
  to authenticated;
grant execute on function public.scaler_request_u02_policy_approval(uuid, text, text)
  to authenticated;
grant execute on function public.scaler_review_u02_policy_approval(uuid)
  to authenticated;
grant execute on function public.scaler_confirm_u02_policy_approval(uuid, text, text, text)
  to authenticated;

comment on table scaler.u02_policy_candidates is
  'Immutable candidate payloads only. Registration is not human approval, official policy, backup evidence, or U02 closure evidence.';
comment on function public.scaler_request_u02_policy_approval(uuid, text, text) is
  'CEO-only Auth request binding both exact U02 policy payloads to a one-hour approval window.';
comment on function public.scaler_confirm_u02_policy_approval(uuid, text, text, text) is
  'Append-only CEO/CTO Auth decision; the second matching approval atomically materializes both policies without creating closure evidence.';

select scaler.validate_export_relation_registry();
