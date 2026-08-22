set search_path = scaler, public, extensions;

begin;

do $$
begin
  if has_function_privilege('anon', 'public.scaler_whoami()', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_query_approved(text, integer)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_request_query_grant(text)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_review_query_grant(uuid)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_confirm_query_grant(uuid, text, text)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_review_u02_policy_candidate(uuid)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_request_u02_policy_approval(uuid, text, text)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_review_u02_policy_approval(uuid)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_confirm_u02_policy_approval(uuid, text, text, text)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_request_proposal_grant(integer, text)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_review_proposal_grant(uuid)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_confirm_proposal_grant(uuid, text, text)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_prepare_knowledge_proposal(text, text, text, text, text, integer, text)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_finalize_knowledge_proposal(uuid)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_list_my_knowledge_proposals(integer)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_review_knowledge_proposal(uuid)', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_consent_knowledge_proposal(uuid, text, text)', 'EXECUTE')
     or has_function_privilege(
       'anon',
       'public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz)',
       'EXECUTE'
     ) then
    raise exception 'anon retained direct runtime RPC execution';
  end if;

  if not has_function_privilege('authenticated', 'public.scaler_whoami()', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_query_approved(text, integer)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_request_query_grant(text)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_review_query_grant(uuid)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_confirm_query_grant(uuid, text, text)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_review_u02_policy_candidate(uuid)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_request_u02_policy_approval(uuid, text, text)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_review_u02_policy_approval(uuid)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_confirm_u02_policy_approval(uuid, text, text, text)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_request_proposal_grant(integer, text)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_review_proposal_grant(uuid)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_confirm_proposal_grant(uuid, text, text)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_prepare_knowledge_proposal(text, text, text, text, text, integer, text)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_finalize_knowledge_proposal(uuid)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_list_my_knowledge_proposals(integer)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_review_knowledge_proposal(uuid)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_consent_knowledge_proposal(uuid, text, text)', 'EXECUTE')
     or has_function_privilege(
       'authenticated',
       'public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz)',
       'EXECUTE'
     ) then
    raise exception 'authenticated runtime RPC privileges are not least-privilege';
  end if;

  if has_function_privilege('service_role', 'public.scaler_whoami()', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_query_approved(text, integer)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_request_query_grant(text)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_review_query_grant(uuid)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_confirm_query_grant(uuid, text, text)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_review_u02_policy_candidate(uuid)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_request_u02_policy_approval(uuid, text, text)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_review_u02_policy_approval(uuid)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_confirm_u02_policy_approval(uuid, text, text, text)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_request_proposal_grant(integer, text)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_review_proposal_grant(uuid)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_confirm_proposal_grant(uuid, text, text)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_prepare_knowledge_proposal(text, text, text, text, text, integer, text)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_finalize_knowledge_proposal(uuid)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_list_my_knowledge_proposals(integer)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_review_knowledge_proposal(uuid)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_consent_knowledge_proposal(uuid, text, text)', 'EXECUTE')
     or not has_function_privilege(
       'service_role',
       'public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz)',
       'EXECUTE'
     ) then
    raise exception 'service-role runtime RPC privileges are not least-privilege';
  end if;
end;
$$;

create schema auth;
create table auth.users (id uuid primary key);
create table auth.sessions (
  id uuid primary key,
  user_id uuid not null references auth.users (id)
);
create schema storage;
create table storage.objects (bucket_id text not null, name text not null, primary key (bucket_id, name));

insert into auth.users values
  ('e6000000-0000-0000-0000-000000000001'),
  ('e6000000-0000-0000-0000-000000000002'),
  ('e6000000-0000-0000-0000-000000000003'),
  ('e6000000-0000-0000-0000-000000000099');

insert into auth.sessions values
  ('e6050000-0000-0000-0000-000000000001', 'e6000000-0000-0000-0000-000000000001'),
  ('e6050000-0000-0000-0000-000000000002', 'e6000000-0000-0000-0000-000000000002'),
  ('e6050000-0000-0000-0000-000000000003', 'e6000000-0000-0000-0000-000000000003'),
  ('e6050000-0000-0000-0000-000000000099', 'e6000000-0000-0000-0000-000000000099');

insert into scaler.actors values (
  '00000000-0000-0000-0000-000000000101', 'agent',
  'Vernier Notion Collector', 'notion_collector',
  '00000000-0000-0000-0000-000000000002'
);

insert into scaler.actor_auth_bindings values
  ('e6100000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001',
   'e6000000-0000-0000-0000-000000000001', 'supabase_auth',
   statement_timestamp() - interval '1 day',
   statement_timestamp() + interval '365 days',
   '00000000-0000-0000-0000-000000000003',
   repeat('1', 64), 'Acceptance CEO binding.'),
  ('e6100000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000002',
   'e6000000-0000-0000-0000-000000000002', 'supabase_auth',
   statement_timestamp() - interval '1 day',
   statement_timestamp() + interval '365 days',
   '00000000-0000-0000-0000-000000000003',
   repeat('2', 64), 'Acceptance CTO binding.'),
  ('e6100000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000003',
   'e6000000-0000-0000-0000-000000000003', 'supabase_auth',
   statement_timestamp() - interval '1 day',
   statement_timestamp() + interval '365 days',
   '00000000-0000-0000-0000-000000000003',
   repeat('3', 64), 'Acceptance security binding.');

select set_config('scaler.acceptance_actor_binding_mode', 'enforce', false);

do $$
declare
  candidate_state jsonb;
  request_state jsonb;
  ceo_state jsonb;
  cto_review_state jsonb;
  cto_state jsonb;
  candidate_id uuid := 'e16ae96c-a53b-4fdf-9846-af726aa3528c'::uuid;
  request_id uuid;
  candidate_hash text;
  retention_transition_id uuid;
  storage_transition_id uuid;
begin
  perform set_config('request.jwt.claims',
    '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000002","session_id":"e6050000-0000-0000-0000-000000000002"}', false);
  begin
    perform public.scaler_request_u02_policy_approval(
      candidate_id, repeat('0', 64), 'CTO must not initiate CEO-owned U02 policy approval.'
    );
    raise exception 'CTO unexpectedly initiated U02 policy approval';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claims',
    '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000001","session_id":"e6050000-0000-0000-0000-000000000001"}', false);
  candidate_state := public.scaler_review_u02_policy_candidate(candidate_id);
  candidate_hash := candidate_state ->> 'candidate_payload_hash';
  if candidate_state ->> 'governance_status' <> 'candidate'
     or (candidate_state ->> 'official_policy')::boolean
     or candidate_state #>> '{retention_policy,document_sha256}' <>
       '34f4fb07ea74d73bcb0148f2f86a36e378ffb35814888935733dd99ce39956fb'
     or candidate_state #>> '{storage_backup_policy,document_sha256}' <>
       '0cb48e1997e6624774fa78799c6559e4374673b382c0744fba17532781de5573' then
    raise exception 'CEO candidate review did not return the complete exact-hash bundle';
  end if;
  begin
    perform public.scaler_request_u02_policy_approval(
      candidate_id, repeat('0', 64), 'A mismatched candidate hash must fail.'
    );
    raise exception 'mismatched U02 candidate hash unexpectedly created a request';
  exception when data_exception then null;
  end;

  request_state := public.scaler_request_u02_policy_approval(
    candidate_id,
    candidate_hash,
    'CEO requests distinct Auth approval for the exact U02 retention and Storage backup candidate.'
  );
  request_id := (request_state ->> 'request_id')::uuid;
  retention_transition_id := (request_state ->> 'retention_transition_id')::uuid;
  storage_transition_id := (request_state ->> 'storage_backup_transition_id')::uuid;
  if (request_state ->> 'approvals_received')::integer <> 0
     or (request_state ->> 'finalized')::boolean
     or (request_state ->> 'official_policy_created')::boolean
     or (request_state ->> 'u02_closure_evidence_created_by_this_workflow')::boolean
     or (request_state ->> 'u02_closure_evidence_exists')::boolean then
    raise exception 'U02 request did not remain candidate-only and pending';
  end if;
  ceo_state := public.scaler_confirm_u02_policy_approval(
    request_id,
    'approve',
    candidate_hash,
    'CEO approves the exact reviewed U02 candidate from the active CEO session.'
  );
  if ceo_state ->> 'caller_decision' <> 'approve'
     or (ceo_state ->> 'approvals_received')::integer <> 1
     or (ceo_state ->> 'finalized')::boolean then
    raise exception 'first U02 approval unexpectedly materialized policy';
  end if;

  perform set_config('request.jwt.claims',
    '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000002","session_id":"e6050000-0000-0000-0000-000000000002"}', false);
  cto_review_state := public.scaler_review_u02_policy_approval(request_id);
  if cto_review_state ->> 'caller_role' <> 'cto'
     or cto_review_state ->> 'candidate_payload_hash' <> candidate_hash
     or cto_review_state #>> '{policy_bundle,retention_policy,document_sha256}' <>
       '34f4fb07ea74d73bcb0148f2f86a36e378ffb35814888935733dd99ce39956fb' then
    raise exception 'CTO did not review the exact CEO-requested U02 payload';
  end if;
  begin
    perform public.scaler_confirm_u02_policy_approval(
      request_id, 'approve', repeat('f', 64), 'Wrong hash must fail.'
    );
    raise exception 'CTO mismatched U02 hash unexpectedly received approval';
  exception when data_exception then null;
  end;
  cto_state := public.scaler_confirm_u02_policy_approval(
    request_id,
    'approve',
    candidate_hash,
    'CTO independently approves the same exact U02 candidate from the active CTO session.'
  );
  if (cto_state ->> 'approvals_received')::integer <> 2
     or not (cto_state ->> 'finalized')::boolean
     or not (cto_state ->> 'official_policy_created')::boolean
     or (cto_state ->> 'u02_closure_evidence_created_by_this_workflow')::boolean
     or (cto_state ->> 'u02_closure_evidence_exists')::boolean
     or (select count(*) from scaler.u02_policy_approval_confirmations
         where u02_policy_approval_request_id = request_id) <> 2
     or (select count(*) from scaler.u02_policy_approval_vote_links link
         join scaler.approval_votes vote using (approval_vote_id)
         where vote.transition_id in (retention_transition_id, storage_transition_id)) <> 4
     or (select count(*) from scaler.retention_policy_versions
         where retention_policy_version_id =
           '789522cd-ea1e-42e7-b510-88760111cb66'::uuid) <> 1
     or (select count(*) from scaler.retention_rules
         where retention_policy_version_id =
           '789522cd-ea1e-42e7-b510-88760111cb66'::uuid) <> 6
     or (select count(*) from scaler.storage_backup_policy_versions
         where storage_backup_policy_version_id =
           'd2eb83e2-be5f-42e7-87e2-7625f349247d'::uuid) <> 1
     or (select count(*) from scaler.storage_backup_runs) <> 0
     or (select count(*) from scaler.u02_closure_evidence) <> 0 then
    raise exception 'second U02 approval did not atomically create only the exact policies';
  end if;
end;
$$;

do $$
declare
  request_state jsonb;
  review_state jsonb;
  ceo_state jsonb;
  cto_state jsonb;
  request_id uuid;
begin
  perform set_config('request.jwt.claims',
    '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000002","session_id":"e6050000-0000-0000-0000-000000000002"}', false);
  request_state := public.scaler_request_query_grant(
    'Allow one 24-hour CTO approved-current query trial after CEO cross-review.'
  );
  request_id := (request_state ->> 'request_id')::uuid;
  if (request_state ->> 'caller_role') <> 'cto'
     or (request_state ->> 'approvals_received')::integer <> 0
     or (request_state ->> 'finalized')::boolean then
    raise exception 'CTO query-grant request did not remain pending';
  end if;

  perform set_config('request.jwt.claims',
    '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000001","session_id":"e6050000-0000-0000-0000-000000000001"}', false);
  review_state := public.scaler_review_query_grant(request_id);
  if (review_state ->> 'caller_role') <> 'ceo'
     or review_state -> 'resource_scope' <> '{"scope":"approved_current"}'::jsonb then
    raise exception 'CEO did not review the exact constrained query grant';
  end if;
  ceo_state := public.scaler_confirm_query_grant(
    request_id, 'approve', 'CEO cross-reviews the exact CTO-owned trial grant.'
  );
  if (ceo_state ->> 'caller_decision') <> 'approve'
     or (ceo_state ->> 'approvals_received')::integer <> 1
     or (ceo_state ->> 'finalized')::boolean then
    raise exception 'first representative approval unexpectedly finalized the grant';
  end if;

  perform set_config('request.jwt.claims',
    '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000002","session_id":"e6050000-0000-0000-0000-000000000002"}', false);
  cto_state := public.scaler_confirm_query_grant(
    request_id, 'approve', 'CTO accepts the exact constrained trial grant.'
  );
  if (cto_state ->> 'caller_decision') <> 'approve'
     or (cto_state ->> 'approvals_received')::integer <> 2
     or not (cto_state ->> 'finalized')::boolean
     or not (cto_state ->> 'grant_active')::boolean
     or (select count(*) from scaler.runtime_query_grant_confirmations) <> 2
     or (select count(*) from scaler.runtime_query_grant_finalizations) <> 1
     or (select count(*) from scaler.runtime_query_grant_vote_links) <> 2
     or (select count(*) from scaler.capability_grants) <> 1 then
    raise exception 'second representative approval did not atomically finalize one grant';
  end if;
end;
$$;

set constraints all immediate;

do $$
declare
  identity jsonb;
  result jsonb;
begin
  identity := public.scaler_whoami();
  if identity ->> 'actor_role' <> 'cto' then
    raise exception 'bound CTO identity was not resolved';
  end if;
  result := public.scaler_query_approved('', 20);
  if result ->> 'scope' <> 'approved_current'
     or (result ->> 'returned_row_count')::integer <> 0
     or (select count(*) from scaler.runtime_query_executions) <> 1 then
    raise exception 'approved-current empty query was not audited exactly once';
  end if;
end;
$$;

set constraints all deferred;

do $$
declare
  request_state jsonb;
  review_state jsonb;
  approval_state jsonb;
  prepared_state jsonb;
  finalized_state jsonb;
  proposal_review_state jsonb;
  consent_state jsonb;
  list_state jsonb;
  request_id uuid;
  intent_id uuid;
  proposal_id uuid;
  proposal_hash text;
  official_count_before bigint;
  official_count_after bigint;
begin
  select
    (select count(*) from scaler.claim_revisions where governance_status = 'approved')
    + (select count(*) from scaler.relationship_assertions where governance_status = 'approved')
    + (select count(*) from scaler.plan_option_revisions where governance_status = 'approved')
  into official_count_before;

  perform set_config('request.jwt.claims',
    '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000002","session_id":"e6050000-0000-0000-0000-000000000002"}', false);
  request_state := public.scaler_request_proposal_grant(
    7,
    'Allow CTO to submit low-risk candidate knowledge with immutable provenance.'
  );
  request_id := (request_state ->> 'request_id')::uuid;
  if request_state ->> 'subject_role' <> 'cto'
     or (request_state ->> 'finalized')::boolean
     or (request_state ->> 'grant_active')::boolean then
    raise exception 'CTO proposal grant request did not remain pending';
  end if;

  begin
    perform public.scaler_confirm_proposal_grant(
      request_id, 'approve', 'CTO must not self-approve.'
    );
    raise exception 'CTO unexpectedly self-approved the proposal grant';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claims',
    '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000001","session_id":"e6050000-0000-0000-0000-000000000001"}', false);
  review_state := public.scaler_review_proposal_grant(request_id);
  if review_state -> 'resource_scope' <>
    '{"scope":"candidate_only","importance_min":30,"importance_max":69,"confidentiality_active":false,"legal_risk_active":false,"edit_restriction_active":false,"finance_scope":false,"security_scope":false}'::jsonb then
    raise exception 'CEO did not review the exact candidate-only proposal scope';
  end if;
  approval_state := public.scaler_confirm_proposal_grant(
    request_id, 'approve', 'CEO cross-approves this bounded CTO candidate grant.'
  );
  if not (approval_state ->> 'finalized')::boolean
     or not (approval_state ->> 'grant_active')::boolean
     or (select count(*) from scaler.runtime_proposal_grant_finalizations) <> 1
     or (select count(*) from scaler.capability_grants where mcp_capability = 'propose') <> 1 then
    raise exception 'CEO approval did not atomically activate one proposal grant';
  end if;

  perform set_config('request.jwt.claims',
    '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000002","session_id":"e6050000-0000-0000-0000-000000000002"}', false);
  begin
    perform public.scaler_prepare_knowledge_proposal(
      'claim', 'blueprint', 'Importance boundary violation',
      'This candidate must be rejected before any payload is prepared.',
      'observed', 70, null
    );
    raise exception 'importance 70 unexpectedly entered the general candidate path';
  exception when data_exception then null;
  end;

  prepared_state := public.scaler_prepare_knowledge_proposal(
    'plan', 'blueprint', 'Candidate-only MCP write acceptance',
    'Codex and Claude may submit sourced candidates; official promotion remains human-approved.',
    'observed', 60, 'Acceptance payload generated inside the isolated database.'
  );
  intent_id := (prepared_state ->> 'intent_id')::uuid;
  insert into storage.objects (bucket_id, name) values (
    prepared_state ->> 'storage_bucket',
    prepared_state ->> 'storage_object_path'
  );
  finalized_state := public.scaler_finalize_knowledge_proposal(intent_id);
  proposal_id := (finalized_state ->> 'proposal_id')::uuid;
  proposal_hash := finalized_state ->> 'content_hash';
  if finalized_state ->> 'status' <> 'created'
     or finalized_state ->> 'governance_status' <> 'candidate'
     or (finalized_state ->> 'official_knowledge_changed')::boolean
     or (select count(*) from scaler.runtime_knowledge_proposal_intents) <> 1
     or (select count(*) from scaler.runtime_knowledge_proposals) <> 1
     or (select count(*) from scaler.sources where source_system = 'mcp_submission') <> 1
     or (select count(*) from scaler.source_revisions revision
         join scaler.runtime_knowledge_proposals proposal using (source_revision_id)) <> 1 then
    raise exception 'candidate proposal did not preserve its immutable source lineage';
  end if;

  proposal_review_state := public.scaler_review_knowledge_proposal(proposal_id);
  if proposal_review_state ->> 'current_governance_status' <> 'candidate'
     or not (proposal_review_state ->> 'consent_required')::boolean
     or proposal_review_state ->> 'proposal_payload_hash' <> proposal_hash
     or (proposal_review_state ->> 'official_knowledge_changed')::boolean then
    raise exception 'candidate proposal review did not bind the exact payload';
  end if;

  begin
    perform public.scaler_consent_knowledge_proposal(
      proposal_id, repeat('0', 64), 'A mismatched payload must not be accepted.'
    );
    raise exception 'mismatched proposal payload unexpectedly received consent';
  exception when insufficient_privilege then null;
  end;

  consent_state := public.scaler_consent_knowledge_proposal(
    proposal_id, proposal_hash,
    'CTO explicitly consents to advance this exact reviewed candidate to proposed.'
  );
  if consent_state ->> 'governance_status' <> 'proposed'
     or (consent_state ->> 'official_knowledge_changed')::boolean
     or (select count(*) from scaler.runtime_knowledge_proposal_consents
         where runtime_knowledge_proposal_id = proposal_id) <> 1
     or (select count(*) from scaler.governance_transitions
         where target_ref = 'RuntimeKnowledgeProposal:' || proposal_id::text
           || ':sha256:' || proposal_hash
           and from_status = 'candidate'
           and to_status = 'proposed') <> 1 then
    raise exception 'exact candidate consent did not create one proposed transition';
  end if;

  perform public.scaler_consent_knowledge_proposal(
    proposal_id, proposal_hash,
    'Repeated exact consent must be idempotent.'
  );
  if (select count(*) from scaler.runtime_knowledge_proposal_consents
      where runtime_knowledge_proposal_id = proposal_id) <> 1 then
    raise exception 'repeated exact consent created duplicate evidence';
  end if;

  list_state := public.scaler_list_my_knowledge_proposals(20);
  if (list_state ->> 'returned_row_count')::integer <> 1
     or list_state #>> '{items,0,title}' <> 'Candidate-only MCP write acceptance'
     or list_state #>> '{items,0,governance_status}' <> 'proposed' then
    raise exception 'bound CTO could not list exactly the consented proposal';
  end if;

  select
    (select count(*) from scaler.claim_revisions where governance_status = 'approved')
    + (select count(*) from scaler.relationship_assertions where governance_status = 'approved')
    + (select count(*) from scaler.plan_option_revisions where governance_status = 'approved')
  into official_count_after;
  if official_count_before <> official_count_after then
    raise exception 'candidate submission changed official knowledge';
  end if;
end;
$$;

delete from auth.sessions
where id = 'e6050000-0000-0000-0000-000000000002';

do $$
begin
  begin
    perform public.scaler_whoami();
    raise exception 'logged-out session unexpectedly resolved a bound actor';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.scaler_query_approved('', 20);
    raise exception 'logged-out session unexpectedly queried approved knowledge';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.scaler_request_query_grant('A logged-out session must not create a grant request.');
    raise exception 'logged-out session unexpectedly requested a query grant';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.scaler_review_u02_policy_candidate(
      'e16ae96c-a53b-4fdf-9846-af726aa3528c'::uuid
    );
    raise exception 'logged-out session unexpectedly reviewed a U02 candidate';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.scaler_request_proposal_grant(
      7, 'A logged-out session must not create a proposal grant request.'
    );
    raise exception 'logged-out session unexpectedly requested a proposal grant';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.scaler_list_my_knowledge_proposals(20);
    raise exception 'logged-out session unexpectedly listed candidate proposals';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.scaler_review_knowledge_proposal(
      (select runtime_knowledge_proposal_id
       from scaler.runtime_knowledge_proposals limit 1)
    );
    raise exception 'logged-out session unexpectedly reviewed a knowledge proposal';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.scaler_consent_knowledge_proposal(
      (select runtime_knowledge_proposal_id
       from scaler.runtime_knowledge_proposals limit 1),
      repeat('0', 64), 'A logged-out session must not consent.'
    );
    raise exception 'logged-out session unexpectedly consented to a knowledge proposal';
  exception when insufficient_privilege then null;
  end;
  begin
    perform scaler.require_request_actor_binding(
      '00000000-0000-0000-0000-000000000002'
    );
    raise exception 'logged-out session unexpectedly passed approval identity validation';
  exception when insufficient_privilege then null;
  end;
  if (select count(*) from scaler.runtime_query_executions) <> 1 then
    raise exception 'rejected logged-out query unexpectedly created an audit row';
  end if;
end;
$$;

select set_config('request.jwt.claims',
  '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000002"}', false);
do $$
begin
  begin
    perform public.scaler_whoami();
    raise exception 'JWT without session_id unexpectedly resolved a bound actor';
  exception when insufficient_privilege then null;
  end;
end;
$$;

select set_config('request.jwt.claims',
  '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000099","session_id":"e6050000-0000-0000-0000-000000000099"}', false);
do $$
begin
  begin
    perform public.scaler_query_approved('', 20);
    raise exception 'unbound user unexpectedly queried approved knowledge';
  exception when insufficient_privilege then null;
  end;
end;
$$;

insert into storage.objects values (
  'knowledge-artifacts-private',
  'notion/3768d020-f54e-8067-940a-c6a23ea933a1/e6400000-0000-0000-0000-000000000001/'
    || repeat('a', 64) || '.json'
);

select set_config('request.jwt.claims', '{"role":"service_role"}', false);

do $$
declare
  first_result jsonb;
  duplicate_result jsonb;
begin
  first_result := public.scaler_ingest_notion_page(
    '3768d020-f54e-80b2-bb6d-000bcf0ec06f',
    'e6400000-0000-0000-0000-000000000001',
    repeat('a', 64), 10,
    'notion/3768d020-f54e-8067-940a-c6a23ea933a1/e6400000-0000-0000-0000-000000000001/'
      || repeat('a', 64) || '.json',
    '2026-07-26T00:10:00Z', '2026-07-26T00:11:00Z'
  );
  duplicate_result := public.scaler_ingest_notion_page(
    '3768d020-f54e-80b2-bb6d-000bcf0ec06f',
    'e6400000-0000-0000-0000-000000000001',
    repeat('a', 64), 10,
    'notion/3768d020-f54e-8067-940a-c6a23ea933a1/e6400000-0000-0000-0000-000000000001/'
      || repeat('a', 64) || '.json',
    '2026-07-26T00:10:00Z', '2026-07-26T00:11:00Z'
  );
  if first_result ->> 'status' <> 'ingested'
     or duplicate_result ->> 'status' <> 'duplicate'
     or (select count(*) from scaler.sources
         where source_system = 'notion'
           and original_locator like '%/e6400000-0000-0000-0000-000000000001') <> 1
     or (select count(*) from scaler.source_revisions) <> 22
     or (select count(*) from scaler.notion_ingestion_access_decisions) <> 1 then
    raise exception 'Notion ingestion mismatch: first=% duplicate=% target_sources=% revisions=% decisions=%',
      first_result ->> 'status', duplicate_result ->> 'status',
      (select count(*) from scaler.sources
       where source_system = 'notion'
         and original_locator like '%/e6400000-0000-0000-0000-000000000001'),
      (select count(*) from scaler.source_revisions),
      (select count(*) from scaler.notion_ingestion_access_decisions);
  end if;
end;
$$;

do $$
begin
  begin
    perform public.scaler_ingest_notion_page(
      'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
      'e6400000-0000-0000-0000-000000000002',
      repeat('b', 64), 10,
      'notion/3768d020-f54e-8067-940a-c6a23ea933a1/e6400000-0000-0000-0000-000000000002/'
        || repeat('b', 64) || '.json',
      '2026-07-26T00:10:00Z', '2026-07-26T00:11:00Z'
    );
    raise exception 'out-of-scope Notion data source unexpectedly ingested';
  exception when insufficient_privilege then null;
  end;
end;
$$;

do $$
begin
  begin
    update scaler.runtime_query_executions set returned_row_count = 1;
    raise exception 'runtime query audit unexpectedly mutated';
  exception when object_not_in_prerequisite_state then null;
  end;
end;
$$;

select
  'PASS' as runtime_api,
  (select count(*) from scaler.runtime_query_executions) as audited_queries,
  (select count(*) from scaler.notion_ingestion_access_decisions) as notion_reads,
  (select count(*) from scaler.sources where source_system = 'notion') as notion_sources;

rollback;
