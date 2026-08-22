\set ON_ERROR_STOP on

create schema phase2b_test;

create function phase2b_test.assert_true(
  condition boolean,
  case_name text
)
returns void
language plpgsql
as $$
begin
  if condition is distinct from true then
    raise exception 'assertion failed: %', case_name;
  end if;
end
$$;

create function phase2b_test.expect_failure(
  case_name text,
  command text,
  expected_states text[]
)
returns void
language plpgsql
as $$
declare
  caught_state text;
begin
  begin
    execute command;
  exception when others then
    get stacked diagnostics caught_state = returned_sqlstate;
    if caught_state = any(expected_states) then
      return;
    end if;
    raise exception 'wrong failure for %: %', case_name, caught_state;
  end;
  raise exception 'negative case unexpectedly passed: %', case_name;
end
$$;

create function phase2b_test.insert_guarded_request_with_snapshot(
  requested_actor uuid,
  authorized_actor uuid,
  packet_id uuid,
  packet_hash text,
  commit_sha text,
  source_hash text,
  approval_hash text,
  mission_id uuid,
  mission_version bigint,
  mission_hash text,
  approved_humans uuid[],
  quorum integer,
  independent_review boolean,
  timing text,
  snapshot_hash text
)
returns void
language sql
as $$
  insert into neokai.approval_requests (
    requested_by_actor_id, authorized_actor_id, context_packet_id,
    context_packet_hash, git_commit_sha, source_revision_state_hash,
    approval_state_hash, target_kind, target_id, expected_target_version,
    target_content_hash, diff_hash, risk_tier, capability_key,
    capability_status, authority_mode, approved_human_actor_ids,
    required_quorum, independent_review_required_before_execution,
    review_timing, authority_snapshot_hash, expires_at
  ) values (
    requested_actor, authorized_actor, packet_id, packet_hash, commit_sha,
    source_hash, approval_hash, 'mission', mission_id, mission_version,
    mission_hash, repeat('8', 64), 'guarded', 'mission.mutate', 'enabled',
    'solo_bootstrap', approved_humans, quorum, independent_review, timing,
    snapshot_hash, clock_timestamp() + interval '30 minutes'
  )
$$;

insert into neokai.actors (
  actor_key,
  kind,
  display_name,
  governance_status
)
values (
  'founder',
  'human',
  'Generated Founder',
  'approved'
)
returning id as founder_id
\gset

insert into neokai.actors (
  actor_key,
  kind,
  display_name,
  governance_status
)
values (
  'agent_test',
  'ai_agent',
  'Generated Agent',
  'approved'
)
returning id as agent_id
\gset

insert into neokai.actors (
  actor_key,
  kind,
  display_name,
  governance_status
)
values (
  'service_test',
  'service',
  'Generated Service',
  'approved'
)
returning id as service_id
\gset

insert into neokai.actors (
  actor_key,
  kind,
  display_name,
  governance_status
)
values (
  'other_human_test',
  'human',
  'Generated Other Human',
  'approved'
)
returning id as other_human_id
\gset

insert into neokai.actor_bindings (
  actor_id,
  provider,
  external_subject_hash,
  valid_from,
  valid_until,
  verified_by_actor_id,
  verification_evidence_sha256,
  verification_method
)
values (
  :'founder_id'::uuid,
  'generated',
  repeat('a', 64),
  clock_timestamp(),
  clock_timestamp() + interval '2 hours',
  :'founder_id'::uuid,
  repeat('b', 64),
  'bootstrap_evidence'
)
returning id as founder_binding_id
\gset

insert into neokai.actor_bindings (
  actor_id,
  provider,
  external_subject_hash,
  valid_from,
  valid_until,
  verified_by_actor_id,
  verification_evidence_sha256,
  verification_method
)
values (
  :'other_human_id'::uuid,
  'generated_other',
  repeat('d', 64),
  clock_timestamp(),
  clock_timestamp() + interval '2 hours',
  :'founder_id'::uuid,
  repeat('e', 64),
  'founder_verified'
)
returning id as other_human_binding_id
\gset

select phase2b_test.expect_failure(
  'approved binding without verification provenance',
  format(
    'insert into neokai.actor_bindings (
       actor_id, provider, external_subject_hash
     ) values (%L::uuid, %L, %L)',
    :'founder_id',
    'unverified',
    repeat('f', 64)
  ),
  array['55000']
);

insert into neokai.actor_bindings (
  actor_id, provider, external_subject_hash, governance_status
)
values (
  :'founder_id'::uuid, 'candidate_binding', repeat('1', 64), 'candidate'
)
returning id as candidate_binding_id
\gset

insert into neokai.actor_bindings (
  actor_id, provider, external_subject_hash, governance_status
)
values (
  :'founder_id'::uuid, 'retracted_binding', repeat('2', 64), 'retracted'
)
returning id as retracted_binding_id
\gset

insert into neokai.actor_bindings (
  actor_id, provider, external_subject_hash, valid_from, valid_until,
  verified_by_actor_id, verification_evidence_sha256, verification_method
)
values (
  :'founder_id'::uuid,
  'expired_binding',
  repeat('3', 64),
  clock_timestamp() - interval '2 hours',
  clock_timestamp() - interval '1 hour',
  :'founder_id'::uuid,
  repeat('4', 64),
  'bootstrap_evidence'
)
returning id as expired_binding_id
\gset

select phase2b_test.expect_failure(
  'overlapping external identity binding',
  format(
    'insert into neokai.actor_bindings (
       actor_id, provider, external_subject_hash, valid_from, valid_until,
       verified_by_actor_id, verification_evidence_sha256,
       verification_method
     ) values (%L::uuid, %L, %L, clock_timestamp() + interval %L,
       clock_timestamp() + interval %L, %L::uuid, %L, %L)',
    :'agent_id',
    'generated',
    repeat('a', 64),
    '1 hour',
    '3 hours',
    :'founder_id',
    repeat('c', 64),
    'founder_verified'
  ),
  array['23P01']
);

select phase2b_test.expect_failure(
  'approved bootstrap requires non-null evidence',
  format(
    'insert into neokai.missions (
       created_by_actor_id, mission_key, title, content_hash, governance_status
     ) values (%L::uuid, %L, %L, %L, %L)',
    :'founder_id',
    'missing_bootstrap_evidence',
    'Generated invalid mission',
    repeat('0', 64),
    'approved'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'approved bootstrap requires designated founder',
  format(
    'insert into neokai.missions (
       created_by_actor_id, mission_key, title, content_hash,
       governance_status, bootstrap_evidence_hash
     ) values (%L::uuid, %L, %L, %L, %L, %L)',
    :'other_human_id',
    'non_founder_bootstrap',
    'Generated invalid non-founder mission',
    repeat('0', 64),
    'approved',
    repeat('1', 64)
  ),
  array['55000']
);

insert into neokai.missions (
  created_by_actor_id,
  mission_key,
  title,
  content_hash,
  epistemic_status,
  governance_status,
  bootstrap_evidence_hash
)
values (
  :'founder_id'::uuid,
  'mission_test',
  'Generated mission',
  repeat('b', 64),
  'proposed',
  'approved',
  repeat('a', 64)
)
returning id as mission_id, version as mission_version, content_hash as mission_hash
\gset

select neokai.current_target_hash('mission', :'mission_id'::uuid)
  as mission_hash
\gset

insert into neokai.sources (
  mission_id,
  created_by_actor_id,
  source_key,
  source_kind,
  content_hash,
  governance_status,
  bootstrap_evidence_hash
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  'source_test',
  'document',
  repeat('c', 64),
  'approved',
  repeat('c', 64)
)
returning id as source_id
\gset

insert into neokai.source_revisions (
  source_id,
  created_by_actor_id,
  revision_number,
  revision_key_hash,
  canonical_hash,
  content,
  governance_status,
  bootstrap_evidence_hash
)
values (
  :'source_id'::uuid,
  :'founder_id'::uuid,
  1,
  repeat('d', 64),
  repeat('e', 64),
  '{"summary":"generated safe content"}'::jsonb,
  'approved',
  repeat('d', 64)
)
returning id as revision_id
\gset

select phase2b_test.expect_failure(
  'source revision update',
  format(
    'update neokai.source_revisions
     set governance_status = %L where id = %L::uuid',
    'retracted',
    :'revision_id'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'source revision delete',
  format(
    'delete from neokai.source_revisions where id = %L::uuid',
    :'revision_id'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'token storage',
  format(
    'insert into neokai.source_revisions (
       source_id, created_by_actor_id, revision_number,
       revision_key_hash, canonical_hash, content, supersedes_revision_id
     ) values (%L::uuid, %L::uuid, 2, %L, %L, %L::jsonb, %L::uuid)',
    :'source_id',
    :'founder_id',
    repeat('1', 64),
    repeat('2', 64),
    '{"access_token":"generated"}',
    :'revision_id'
  ),
  array['23514']
);

select phase2b_test.expect_failure(
  'secret storage',
  format(
    'insert into neokai.source_revisions (
       source_id, created_by_actor_id, revision_number,
       revision_key_hash, canonical_hash, content, supersedes_revision_id
     ) values (%L::uuid, %L::uuid, 2, %L, %L, %L::jsonb, %L::uuid)',
    :'source_id',
    :'founder_id',
    repeat('1', 64),
    repeat('2', 64),
    '{"secret":"generated"}',
    :'revision_id'
  ),
  array['23514']
);

select phase2b_test.expect_failure(
  'student data storage',
  format(
    'insert into neokai.source_revisions (
       source_id, created_by_actor_id, revision_number,
       revision_key_hash, canonical_hash, content, supersedes_revision_id
     ) values (%L::uuid, %L::uuid, 2, %L, %L, %L::jsonb, %L::uuid)',
    :'source_id',
    :'founder_id',
    repeat('1', 64),
    repeat('2', 64),
    '{"student_record":"generated"}',
    :'revision_id'
  ),
  array['23514']
);

insert into neokai.sources (
  mission_id,
  created_by_actor_id,
  source_key,
  source_kind,
  content_hash,
  epistemic_status,
  governance_status
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  'candidate_source_test',
  'document',
  repeat('3', 64),
  'proposed',
  'candidate'
)
returning id as candidate_source_id
\gset

insert into neokai.source_revisions (
  source_id,
  created_by_actor_id,
  revision_number,
  revision_key_hash,
  canonical_hash,
  content,
  epistemic_status,
  governance_status
)
values (
  :'candidate_source_id'::uuid,
  :'founder_id'::uuid,
  1,
  repeat('4', 64),
  repeat('5', 64),
  '{"summary":"generated candidate content"}'::jsonb,
  'proposed',
  'candidate'
)
returning id as candidate_revision_id
\gset

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  approved_context
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'revision_id'::uuid],
  '{"facts":["generated"]}'::jsonb
)
returning
  id as packet_id,
  canonical_hash as packet_hash,
  git_commit_sha as packet_commit,
  source_revision_state_hash as packet_source_hash,
  approval_state_hash as packet_approval_hash,
  expires_at as packet_expires_at,
  created_at as packet_created_at
\gset

select phase2b_test.assert_true(
  :'packet_expires_at'::timestamptz - :'packet_created_at'::timestamptz
    = interval '6 hours',
  'context packet default TTL'
);

select phase2b_test.expect_failure(
  'caller supplied approved state without approval record',
  format(
    'insert into neokai.context_packets (
       mission_id, actor_id, created_by_actor_id, git_commit_sha,
       approved_source_revision_ids, approval_state, approved_context
     ) values (
       %L::uuid, %L::uuid, %L::uuid, %L, array[%L::uuid],
       %L::jsonb, %L::jsonb
     )',
    :'mission_id',
    :'founder_id',
    :'founder_id',
    repeat('a', 40),
    :'revision_id',
    '{"mission":{"governance_status":"approved"}}',
    '{"facts":["generated"]}'
  ),
  array['55000']
);

insert into neokai.missions (
  created_by_actor_id,
  mission_key,
  title,
  content_hash,
  governance_status,
  bootstrap_evidence_hash
)
values (
  :'founder_id'::uuid,
  'cross_mission_test',
  'Generated cross mission',
  repeat('2', 64),
  'approved',
  repeat('2', 64)
)
returning id as cross_mission_id, version as cross_mission_version
\gset

select neokai.current_target_hash('mission', :'cross_mission_id'::uuid)
  as cross_mission_hash
\gset

select phase2b_test.expect_failure(
  'approval request rejects cross-mission packet',
  format(
    'insert into neokai.approval_requests (
       requested_by_actor_id, authorized_actor_id, context_packet_id,
       context_packet_hash, git_commit_sha, source_revision_state_hash,
       approval_state_hash, target_kind, target_id, expected_target_version,
       target_content_hash, diff_hash, risk_tier, capability_key,
       capability_status, authority_mode, expires_at
     ) values (
       %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L, %L, %L::uuid, %s,
       %L, %L, %L, %L, %L, %L, clock_timestamp() + interval %L
     )',
    :'founder_id',
    :'founder_id',
    :'packet_id',
    :'packet_hash',
    :'packet_commit',
    :'packet_source_hash',
    :'packet_approval_hash',
    'mission',
    :'cross_mission_id',
    :'cross_mission_version',
    :'cross_mission_hash',
    repeat('2', 64),
    'guarded',
    'mission.mutate',
    'enabled',
    'solo_bootstrap',
    '30 minutes'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'candidate revision in approved context',
  format(
    'insert into neokai.context_packets (
       mission_id, actor_id, created_by_actor_id, git_commit_sha,
       approved_source_revision_ids, approved_context
     ) values (
       %L::uuid, %L::uuid, %L::uuid, %L, array[%L::uuid],
       %L::jsonb
     )',
    :'mission_id',
    :'founder_id',
    :'founder_id',
    repeat('a', 40),
    :'candidate_revision_id',
    '{"facts":["generated"]}'
  ),
  array['23514']
);

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning id as candidate_packet_id
\gset

select phase2b_test.assert_true(
  (
    select candidate_context_requested
      and candidate_context <> '{}'::jsonb
    from neokai.context_packets
    where id = :'candidate_packet_id'::uuid
  ),
  'candidate context is separately opted in'
);

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  approved_context,
  created_at,
  expires_at
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'revision_id'::uuid],
  '{"facts":["generated"]}'::jsonb,
  clock_timestamp() - interval '7 hours',
  clock_timestamp() - interval '1 hour'
)
returning
  id as expired_packet_id,
  canonical_hash as expired_packet_hash,
  git_commit_sha as expired_packet_commit,
  source_revision_state_hash as expired_source_hash,
  approval_state_hash as expired_approval_hash
\gset

alter table neokai.context_packets disable trigger user;
update neokai.context_packets as packet
set
  created_at = fixed_time.value - interval '7 hours',
  expires_at = fixed_time.value - interval '1 hour'
from (select clock_timestamp() as value) as fixed_time
where packet.id = :'expired_packet_id'::uuid;
alter table neokai.context_packets enable trigger user;

select gen_random_uuid() as mismatch_run_id
\gset

select phase2b_test.expect_failure(
  'context packet actor mismatch',
  format(
    'insert into neokai.run_receipts (
       run_id, event_sequence, event, idempotency_key, actor_id, mission_id,
       context_packet_id, context_packet_hash, git_commit_sha,
       source_revision_state_hash, approval_state_hash,
       actions, artifacts, verification, external_changes, failures,
       next_state, authority_context
     ) values (
       %L::uuid, 1, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L,
       ''[{"action":"generated"}]''::jsonb,
       ''[{"artifact":"generated"}]''::jsonb,
       ''{"status":"passed"}''::jsonb, ''[]''::jsonb, ''[]''::jsonb,
       ''{"state":"recorded"}''::jsonb, ''{}''::jsonb
     )',
    :'mismatch_run_id',
    'started',
    'mismatch.start',
    :'agent_id',
    :'mission_id',
    :'packet_id',
    :'packet_hash',
    :'packet_commit',
    :'packet_source_hash',
    :'packet_approval_hash'
  ),
  array['55000']
);

select gen_random_uuid() as expired_run_id
\gset

select phase2b_test.expect_failure(
  'expired context packet',
  format(
    'insert into neokai.run_receipts (
       run_id, event_sequence, event, idempotency_key, actor_id, mission_id,
       context_packet_id, context_packet_hash, git_commit_sha,
       source_revision_state_hash, approval_state_hash,
       actions, artifacts, verification, external_changes, failures,
       next_state, authority_context
     ) values (
       %L::uuid, 1, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L,
       ''[{"action":"generated"}]''::jsonb,
       ''[{"artifact":"generated"}]''::jsonb,
       ''{"status":"passed"}''::jsonb, ''[]''::jsonb, ''[]''::jsonb,
       ''{"state":"recorded"}''::jsonb, ''{}''::jsonb
     )',
    :'expired_run_id',
    'started',
    'expired.start',
    :'founder_id',
    :'mission_id',
    :'expired_packet_id',
    :'expired_packet_hash',
    :'expired_packet_commit',
    :'expired_source_hash',
    :'expired_approval_hash'
  ),
  array['55000']
);

select gen_random_uuid() as commit_run_id
\gset

select phase2b_test.expect_failure(
  'context packet commit drift',
  format(
    'insert into neokai.run_receipts (
       run_id, event_sequence, event, idempotency_key, actor_id, mission_id,
       context_packet_id, context_packet_hash, git_commit_sha,
       source_revision_state_hash, approval_state_hash,
       actions, artifacts, verification, external_changes, failures,
       next_state, authority_context
     ) values (
       %L::uuid, 1, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L,
       ''[{"action":"generated"}]''::jsonb,
       ''[{"artifact":"generated"}]''::jsonb,
       ''{"status":"passed"}''::jsonb, ''[]''::jsonb, ''[]''::jsonb,
       ''{"state":"recorded"}''::jsonb, ''{}''::jsonb
     )',
    :'commit_run_id',
    'started',
    'commit.start',
    :'founder_id',
    :'mission_id',
    :'packet_id',
    :'packet_hash',
    repeat('b', 40),
    :'packet_source_hash',
    :'packet_approval_hash'
  ),
  array['55000']
);

select gen_random_uuid() as source_run_id
\gset

select phase2b_test.expect_failure(
  'context packet source revision drift',
  format(
    'insert into neokai.run_receipts (
       run_id, event_sequence, event, idempotency_key, actor_id, mission_id,
       context_packet_id, context_packet_hash, git_commit_sha,
       source_revision_state_hash, approval_state_hash,
       actions, artifacts, verification, external_changes, failures,
       next_state, authority_context
     ) values (
       %L::uuid, 1, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L,
       ''[{"action":"generated"}]''::jsonb,
       ''[{"artifact":"generated"}]''::jsonb,
       ''{"status":"passed"}''::jsonb, ''[]''::jsonb, ''[]''::jsonb,
       ''{"state":"recorded"}''::jsonb, ''{}''::jsonb
     )',
    :'source_run_id',
    'started',
    'source.start',
    :'founder_id',
    :'mission_id',
    :'packet_id',
    :'packet_hash',
    :'packet_commit',
    repeat('f', 64),
    :'packet_approval_hash'
  ),
  array['55000']
);

select gen_random_uuid() as approval_run_id
\gset

select phase2b_test.expect_failure(
  'context packet approval drift',
  format(
    'insert into neokai.run_receipts (
       run_id, event_sequence, event, idempotency_key, actor_id, mission_id,
       context_packet_id, context_packet_hash, git_commit_sha,
       source_revision_state_hash, approval_state_hash,
       actions, artifacts, verification, external_changes, failures,
       next_state, authority_context
     ) values (
       %L::uuid, 1, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L,
       ''[{"action":"generated"}]''::jsonb,
       ''[{"artifact":"generated"}]''::jsonb,
       ''{"status":"passed"}''::jsonb, ''[]''::jsonb, ''[]''::jsonb,
       ''{"state":"recorded"}''::jsonb, ''{}''::jsonb
     )',
    :'approval_run_id',
    'started',
    'approval.start',
    :'founder_id',
    :'mission_id',
    :'packet_id',
    :'packet_hash',
    :'packet_commit',
    :'packet_source_hash',
    repeat('0', 64)
  ),
  array['55000']
);

select gen_random_uuid() as missing_evidence_run_id
\gset

select phase2b_test.expect_failure(
  'run receipt required evidence missing',
  format(
    'insert into neokai.run_receipts (
       run_id, event_sequence, event, idempotency_key, actor_id, mission_id,
       context_packet_id, context_packet_hash, git_commit_sha,
       source_revision_state_hash, approval_state_hash
     ) values (
       %L::uuid, 1, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L
     )',
    :'missing_evidence_run_id',
    'started',
    'missing.evidence',
    :'founder_id',
    :'mission_id',
    :'packet_id',
    :'packet_hash',
    :'packet_commit',
    :'packet_source_hash',
    :'packet_approval_hash'
  ),
  array['23502']
);

select phase2b_test.expect_failure(
  'run receipt evidence rejects unstructured array elements',
  format(
    'insert into neokai.run_receipts (
       run_id, event_sequence, event, idempotency_key, actor_id, mission_id,
       context_packet_id, context_packet_hash, git_commit_sha,
       source_revision_state_hash, approval_state_hash,
       actions, artifacts, verification, external_changes, failures,
       next_state, authority_context
     ) values (
       gen_random_uuid(), 1, %L, %L, %L::uuid, %L::uuid, %L::uuid,
       %L, %L, %L, %L, %L::jsonb,
       ''[]''::jsonb, ''{"status":"passed"}''::jsonb,
       ''[]''::jsonb, ''[]''::jsonb,
       ''{"state":"recorded"}''::jsonb, ''{}''::jsonb
     )',
    'started',
    'invalid.evidence',
    :'founder_id',
    :'mission_id',
    :'packet_id',
    :'packet_hash',
    :'packet_commit',
    :'packet_source_hash',
    :'packet_approval_hash',
    '[null]'
  ),
  array['23514']
);

select gen_random_uuid() as run_id
\gset

insert into neokai.run_receipts (
  run_id,
  event_sequence,
  event,
  idempotency_key,
  actor_id,
  mission_id,
  context_packet_id,
  context_packet_hash,
  git_commit_sha,
  source_revision_state_hash,
  approval_state_hash,
  actions,
  artifacts,
  verification,
  external_changes,
  failures,
  next_state,
  authority_context
)
values (
  :'run_id'::uuid,
  1,
  'started',
  'valid.start',
  :'founder_id'::uuid,
  :'mission_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  :'packet_commit',
  :'packet_source_hash',
  :'packet_approval_hash',
  '[{"action":"generated_start"}]'::jsonb,
  '[{"artifact":"generated_start"}]'::jsonb,
  '{"status":"passed"}'::jsonb,
  '[]'::jsonb,
  '[]'::jsonb,
  '{"state":"running"}'::jsonb,
  '{}'::jsonb
)
returning id as start_receipt_id
\gset

select phase2b_test.expect_failure(
  'run receipt idempotency',
  format(
    'insert into neokai.run_receipts (
       run_id, event_sequence, event, idempotency_key, actor_id, mission_id,
       context_packet_id, context_packet_hash, git_commit_sha,
       source_revision_state_hash, approval_state_hash,
       actions, artifacts, verification, external_changes, failures,
       next_state, authority_context
     ) values (
       %L::uuid, 2, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L,
       ''[{"action":"generated"}]''::jsonb,
       ''[{"artifact":"generated"}]''::jsonb,
       ''{"status":"passed"}''::jsonb, ''[]''::jsonb, ''[]''::jsonb,
       ''{"state":"running"}''::jsonb, ''{}''::jsonb
     )',
    :'run_id',
    'checkpoint',
    'valid.start',
    :'founder_id',
    :'mission_id',
    :'packet_id',
    :'packet_hash',
    :'packet_commit',
    :'packet_source_hash',
    :'packet_approval_hash'
  ),
  array['23505']
);

select phase2b_test.expect_failure(
  'run receipt start binding drift',
  format(
    'insert into neokai.run_receipts (
       run_id, event_sequence, event, idempotency_key, actor_id, mission_id,
       context_packet_id, context_packet_hash, git_commit_sha,
       source_revision_state_hash, approval_state_hash,
       actions, artifacts, verification, external_changes, failures,
       next_state, authority_context
     ) values (
       %L::uuid, 2, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L,
       ''[{"action":"generated"}]''::jsonb,
       ''[{"artifact":"generated"}]''::jsonb,
       ''{"status":"passed"}''::jsonb, ''[]''::jsonb, ''[]''::jsonb,
       ''{"state":"running"}''::jsonb, ''{}''::jsonb
     )',
    :'run_id',
    'checkpoint',
    'valid.bad_actor',
    :'agent_id',
    :'mission_id',
    :'packet_id',
    :'packet_hash',
    :'packet_commit',
    :'packet_source_hash',
    :'packet_approval_hash'
  ),
  array['55000']
);

insert into neokai.run_receipts (
  run_id,
  event_sequence,
  event,
  idempotency_key,
  actor_id,
  mission_id,
  context_packet_id,
  context_packet_hash,
  git_commit_sha,
  source_revision_state_hash,
  approval_state_hash,
  actions,
  artifacts,
  verification,
  external_changes,
  failures,
  next_state,
  authority_context
)
values (
  :'run_id'::uuid,
  2,
  'checkpoint',
  'valid.checkpoint',
  :'founder_id'::uuid,
  :'mission_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  :'packet_commit',
  :'packet_source_hash',
  :'packet_approval_hash',
  '[{"action":"generated_checkpoint"}]'::jsonb,
  '[{"artifact":"generated_checkpoint"}]'::jsonb,
  '{"status":"passed"}'::jsonb,
  '[]'::jsonb,
  '[]'::jsonb,
  '{"state":"running"}'::jsonb,
  '{}'::jsonb
);

insert into neokai.run_receipts (
  run_id,
  event_sequence,
  event,
  idempotency_key,
  actor_id,
  mission_id,
  context_packet_id,
  context_packet_hash,
  git_commit_sha,
  source_revision_state_hash,
  approval_state_hash,
  output_governance_status,
  artifact_hash,
  actions,
  artifacts,
  verification,
  external_changes,
  failures,
  next_state,
  authority_context
)
values (
  :'run_id'::uuid,
  3,
  'completed',
  'valid.completed',
  :'founder_id'::uuid,
  :'mission_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  :'packet_commit',
  :'packet_source_hash',
  :'packet_approval_hash',
  'candidate',
  repeat('9', 64),
  '[{"action":"generated_complete"}]'::jsonb,
  '[{"artifact":"generated_complete"}]'::jsonb,
  '{"status":"passed"}'::jsonb,
  '[]'::jsonb,
  '[]'::jsonb,
  '{"state":"completed"}'::jsonb,
  '{}'::jsonb
)
returning id as completed_receipt_id
\gset

select phase2b_test.assert_true(
  (
    select has_start and has_terminal and last_sequence = 3
    from neokai.run_lifecycle_state
    where run_id = :'run_id'::uuid
  ),
  'run has start and terminal receipts'
);

select phase2b_test.assert_true(
  (
    select event = 'completed'
      and output_governance_status = 'candidate'
    from neokai.run_receipts
    where id = :'completed_receipt_id'::uuid
  ),
  'completed run may produce candidate output'
);

select phase2b_test.assert_true(
  (
    select bool_and(
      jsonb_typeof(actions) = 'array'
      and jsonb_typeof(artifacts) = 'array'
      and jsonb_typeof(verification) = 'object'
      and jsonb_typeof(external_changes) = 'array'
      and jsonb_typeof(failures) = 'array'
      and jsonb_typeof(next_state) = 'object'
      and jsonb_typeof(authority_context) = 'object'
    )
    from neokai.run_receipts
    where run_id = :'run_id'::uuid
  ),
  'start and terminal receipts contain structured evidence'
);

select phase2b_test.expect_failure(
  'run receipt update',
  format(
    'update neokai.run_receipts set payload = %L::jsonb where id = %L::uuid',
    '{"changed":true}',
    :'completed_receipt_id'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'run receipt delete',
  format(
    'delete from neokai.run_receipts where id = %L::uuid',
    :'completed_receipt_id'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'mission key overwrite',
  format(
    'update neokai.missions set mission_key = %L where id = %L::uuid',
    'changed_mission_key',
    :'mission_id'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'mission governance overwrite',
  format(
    'update neokai.missions set governance_status = %L where id = %L::uuid',
    'rejected',
    :'mission_id'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'source mission association overwrite',
  format(
    'update neokai.sources set mission_id = %L::uuid where id = %L::uuid',
    gen_random_uuid(),
    :'source_id'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'source key overwrite',
  format(
    'update neokai.sources set source_key = %L where id = %L::uuid',
    'changed_source_key',
    :'source_id'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'source kind overwrite',
  format(
    'update neokai.sources set source_kind = %L where id = %L::uuid',
    'changed_kind',
    :'source_id'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'source governance overwrite',
  format(
    'update neokai.sources set governance_status = %L where id = %L::uuid',
    'rejected',
    :'source_id'
  ),
  array['55000']
);

select canonical_hash as revision_hash
from neokai.source_revisions
where id = :'revision_id'::uuid
\gset

select neokai.source_revision_proposal_hash(
  :'source_id'::uuid,
  :'founder_id'::uuid,
  2,
  repeat('6', 64),
  '{"summary":"generated successor content"}'::jsonb,
  'validated',
  'approved',
  :'revision_id'::uuid
) as successor_proposal_hash
\gset

insert into neokai.approval_requests (
  requested_by_actor_id,
  authorized_actor_id,
  context_packet_id,
  context_packet_hash,
  git_commit_sha,
  source_revision_state_hash,
  approval_state_hash,
  target_kind,
  target_id,
  expected_target_version,
  target_content_hash,
  diff_hash,
  risk_tier,
  capability_key,
  capability_status,
  authority_mode,
  expires_at
)
values (
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  :'packet_commit',
  :'packet_source_hash',
  :'packet_approval_hash',
  'source_revision',
  :'revision_id'::uuid,
  1,
  :'revision_hash',
  :'successor_proposal_hash',
  'routine',
  'source_revision.use',
  'enabled',
  'solo_bootstrap',
  clock_timestamp() + interval '30 minutes'
)
returning id as revision_request_id
\gset

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated revision approval"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning
  id as packet_id,
  canonical_hash as packet_hash,
  git_commit_sha as packet_commit,
  source_revision_state_hash as packet_source_hash,
  approval_state_hash as packet_approval_hash
\gset

insert into neokai.approval_decisions (
  approval_request_id,
  decided_by_actor_id,
  actor_binding_id,
  context_packet_id,
  context_packet_hash,
  outcome,
  expected_target_version,
  target_content_hash,
  evidence,
  evidence_hash
)
values (
  :'revision_request_id'::uuid,
  :'founder_id'::uuid,
  :'founder_binding_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  'approve',
  1,
  :'revision_hash',
  '{}'::jsonb,
  neokai.canonical_sha256('{}'::jsonb)
)
returning id as revision_decision_id
\gset

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated post revision approval"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning
  id as packet_id,
  canonical_hash as packet_hash,
  git_commit_sha as packet_commit,
  source_revision_state_hash as packet_source_hash,
  approval_state_hash as packet_approval_hash
\gset

select phase2b_test.expect_failure(
  'source revision decision rejects altered successor content',
  format(
    'insert into neokai.source_revisions (
       source_id, created_by_actor_id, revision_number, revision_key_hash,
       canonical_hash, content, epistemic_status, governance_status,
       approval_decision_id, supersedes_revision_id
     ) values (
       %L::uuid, %L::uuid, 2, %L, %L, %L::jsonb, %L, %L,
       %L::uuid, %L::uuid
     )',
    :'source_id',
    :'founder_id',
    repeat('6', 64),
    repeat('7', 64),
    '{"summary":"generated altered successor"}',
    'validated',
    'approved',
    :'revision_decision_id',
    :'revision_id'
  ),
  array['55000']
);

insert into neokai.source_revisions (
  source_id,
  created_by_actor_id,
  revision_number,
  revision_key_hash,
  canonical_hash,
  content,
  epistemic_status,
  governance_status,
  approval_decision_id,
  supersedes_revision_id
)
values (
  :'source_id'::uuid,
  :'founder_id'::uuid,
  2,
  repeat('6', 64),
  repeat('7', 64),
  '{"summary":"generated successor content"}'::jsonb,
  'validated',
  'approved',
  :'revision_decision_id'::uuid,
  :'revision_id'::uuid
)
returning id as successor_revision_id
\gset

select phase2b_test.expect_failure(
  'source revision cross-source successor',
  format(
    'insert into neokai.source_revisions (
       source_id, created_by_actor_id, revision_number,
       revision_key_hash, canonical_hash, content, supersedes_revision_id
     ) values (
       %L::uuid, %L::uuid, 3, %L, %L, %L::jsonb, %L::uuid
     )',
    :'source_id',
    :'founder_id',
    repeat('8', 64),
    repeat('9', 64),
    '{"summary":"generated invalid successor"}',
    :'candidate_revision_id'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'source revision number gap',
  format(
    'insert into neokai.source_revisions (
       source_id, created_by_actor_id, revision_number,
       revision_key_hash, canonical_hash, content, supersedes_revision_id
     ) values (
       %L::uuid, %L::uuid, 4, %L, %L, %L::jsonb, %L::uuid
     )',
    :'source_id',
    :'founder_id',
    repeat('8', 64),
    repeat('9', 64),
    '{"summary":"generated invalid gap"}',
    :'successor_revision_id'
  ),
  array['55000']
);

select gen_random_uuid() as stale_source_run_id
\gset

select phase2b_test.expect_failure(
  'packet stale after successor revision with old hash replayed',
  format(
    'insert into neokai.run_receipts (
       run_id, event_sequence, event, idempotency_key, actor_id, mission_id,
       context_packet_id, context_packet_hash, git_commit_sha,
       source_revision_state_hash, approval_state_hash,
       actions, artifacts, verification, external_changes, failures,
       next_state, authority_context
     ) values (
       %L::uuid, 1, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L,
       ''[{"action":"generated"}]''::jsonb,
       ''[{"artifact":"generated"}]''::jsonb,
       ''{"status":"passed"}''::jsonb, ''[]''::jsonb, ''[]''::jsonb,
       ''{"state":"recorded"}''::jsonb, ''{}''::jsonb
     )',
    :'stale_source_run_id',
    'started',
    'stale.source',
    :'founder_id',
    :'mission_id',
    :'packet_id',
    :'packet_hash',
    :'packet_commit',
    :'packet_source_hash',
    :'packet_approval_hash'
  ),
  array['55000']
);

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'successor_revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated successor"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning
  id as packet_id,
  canonical_hash as packet_hash,
  git_commit_sha as packet_commit,
  source_revision_state_hash as packet_source_hash,
  approval_state_hash as packet_approval_hash
\gset

select phase2b_test.expect_failure(
  'disabled capability approval request',
  format(
    'insert into neokai.approval_requests (
       requested_by_actor_id, authorized_actor_id, context_packet_id,
       context_packet_hash,
       git_commit_sha, source_revision_state_hash, approval_state_hash,
       target_kind, target_id, expected_target_version, target_content_hash,
       diff_hash, risk_tier, capability_key, capability_status,
       authority_mode, expires_at
     ) values (
       %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L, %L, %L::uuid, %s, %L,
       %L, %L, %L, %L, %L, clock_timestamp() + interval %L
     )',
    :'founder_id',
    :'founder_id',
    :'packet_id',
    :'packet_hash',
    :'packet_commit',
    :'packet_source_hash',
    :'packet_approval_hash',
    'mission',
    :'mission_id',
    :'mission_version',
    :'mission_hash',
    repeat('8', 64),
    'routine',
    'mission.mutate',
    'disabled',
    'solo_bootstrap',
    '30 minutes'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'deferred capability approval request',
  format(
    'insert into neokai.approval_requests (
       requested_by_actor_id, authorized_actor_id, context_packet_id,
       context_packet_hash,
       git_commit_sha, source_revision_state_hash, approval_state_hash,
       target_kind, target_id, expected_target_version, target_content_hash,
       diff_hash, risk_tier, capability_key, capability_status,
       authority_mode, expires_at
     ) values (
       %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L, %L, %L::uuid, %s, %L,
       %L, %L, %L, %L, %L, clock_timestamp() + interval %L
     )',
    :'founder_id',
    :'founder_id',
    :'packet_id',
    :'packet_hash',
    :'packet_commit',
    :'packet_source_hash',
    :'packet_approval_hash',
    'mission',
    :'mission_id',
    :'mission_version',
    :'mission_hash',
    repeat('8', 64),
    'routine',
    'mission.mutate',
    'deferred',
    'solo_bootstrap',
    '30 minutes'
  ),
  array['55000']
);

select
  neokai.authority_snapshot_hash(
    1, array[:'other_human_id'::uuid], 1, false, 'none', false,
    'solo_bootstrap', 'phase2b-core-v1'
  ) as altered_approver_snapshot_hash,
  neokai.authority_snapshot_hash(
    1, array[:'founder_id'::uuid], 2, false, 'none', false,
    'solo_bootstrap', 'phase2b-core-v1'
  ) as altered_quorum_snapshot_hash,
  neokai.authority_snapshot_hash(
    1, array[:'founder_id'::uuid], 1, true, 'none', false,
    'solo_bootstrap', 'phase2b-core-v1'
  ) as altered_independent_snapshot_hash,
  neokai.authority_snapshot_hash(
    1, array[:'founder_id'::uuid], 1, false, 'post_execution', false,
    'solo_bootstrap', 'phase2b-core-v1'
  ) as altered_timing_snapshot_hash
\gset

select phase2b_test.expect_failure(
  'altered approved human actor set',
  format('select phase2b_test.insert_guarded_request_with_snapshot(
    %L::uuid,%L::uuid,%L::uuid,%L,%L,%L,%L,%L::uuid,%s,%L,
    array[%L::uuid],1,false,%L,%L)', :'founder_id', :'founder_id',
    :'packet_id', :'packet_hash', :'packet_commit', :'packet_source_hash',
    :'packet_approval_hash', :'mission_id', :'mission_version', :'mission_hash',
    :'other_human_id', 'none', :'altered_approver_snapshot_hash'),
  array['55000']
);

select phase2b_test.expect_failure(
  'altered required quorum',
  format('select phase2b_test.insert_guarded_request_with_snapshot(
    %L::uuid,%L::uuid,%L::uuid,%L,%L,%L,%L,%L::uuid,%s,%L,
    array[%L::uuid],2,false,%L,%L)', :'founder_id', :'founder_id',
    :'packet_id', :'packet_hash', :'packet_commit', :'packet_source_hash',
    :'packet_approval_hash', :'mission_id', :'mission_version', :'mission_hash',
    :'founder_id', 'none', :'altered_quorum_snapshot_hash'),
  array['55000']
);

select phase2b_test.expect_failure(
  'altered independent review requirement',
  format('select phase2b_test.insert_guarded_request_with_snapshot(
    %L::uuid,%L::uuid,%L::uuid,%L,%L,%L,%L,%L::uuid,%s,%L,
    array[%L::uuid],1,true,%L,%L)', :'founder_id', :'founder_id',
    :'packet_id', :'packet_hash', :'packet_commit', :'packet_source_hash',
    :'packet_approval_hash', :'mission_id', :'mission_version', :'mission_hash',
    :'founder_id', 'none', :'altered_independent_snapshot_hash'),
  array['55000']
);

select phase2b_test.expect_failure(
  'altered review timing',
  format('select phase2b_test.insert_guarded_request_with_snapshot(
    %L::uuid,%L::uuid,%L::uuid,%L,%L,%L,%L,%L::uuid,%s,%L,
    array[%L::uuid],1,false,%L,%L)', :'founder_id', :'founder_id',
    :'packet_id', :'packet_hash', :'packet_commit', :'packet_source_hash',
    :'packet_approval_hash', :'mission_id', :'mission_version', :'mission_hash',
    :'founder_id', 'post_execution', :'altered_timing_snapshot_hash'),
  array['55000']
);

select phase2b_test.expect_failure(
  'altered authority snapshot hash',
  format('select phase2b_test.insert_guarded_request_with_snapshot(
    %L::uuid,%L::uuid,%L::uuid,%L,%L,%L,%L,%L::uuid,%s,%L,
    array[%L::uuid],1,false,%L,%L)', :'founder_id', :'founder_id',
    :'packet_id', :'packet_hash', :'packet_commit', :'packet_source_hash',
    :'packet_approval_hash', :'mission_id', :'mission_version', :'mission_hash',
    :'founder_id', 'none', repeat('0', 64)),
  array['55000']
);

insert into neokai.approval_requests (
  requested_by_actor_id,
  authorized_actor_id,
  context_packet_id,
  context_packet_hash,
  git_commit_sha,
  source_revision_state_hash,
  approval_state_hash,
  target_kind,
  target_id,
  expected_target_version,
  target_content_hash,
  diff_hash,
  risk_tier,
  capability_key,
  capability_status,
  authority_mode,
  expires_at
)
values (
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  :'packet_commit',
  :'packet_source_hash',
  :'packet_approval_hash',
  'mission',
  :'mission_id'::uuid,
  :'mission_version'::bigint,
  :'mission_hash',
  repeat('8', 64),
  'guarded',
  'mission.mutate',
  'enabled',
  'solo_bootstrap',
  clock_timestamp() + interval '30 minutes'
)
returning
  id as request_id,
  diff_hash as request_diff_hash,
  authority_snapshot_hash as request_authority_snapshot_hash
\gset

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'successor_revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated pre decision"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning
  id as packet_id,
  canonical_hash as packet_hash,
  git_commit_sha as packet_commit,
  source_revision_state_hash as packet_source_hash,
  approval_state_hash as packet_approval_hash
\gset

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'agent_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'successor_revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated AI decision packet"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning id as ai_decision_packet_id, canonical_hash as ai_decision_packet_hash
\gset

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'service_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'successor_revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated service decision packet"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning
  id as service_decision_packet_id,
  canonical_hash as service_decision_packet_hash
\gset

insert into neokai.context_packets (
  mission_id, actor_id, created_by_actor_id, git_commit_sha,
  approved_source_revision_ids, candidate_source_revision_ids,
  approved_context, candidate_context_requested, candidate_context
)
values (
  :'mission_id'::uuid,
  :'other_human_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'successor_revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated non-founder decision packet"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning
  id as other_human_packet_id,
  canonical_hash as other_human_packet_hash
\gset

select phase2b_test.expect_failure(
  'non-founder human approval',
  format(
    'insert into neokai.approval_decisions (
       approval_request_id, decided_by_actor_id, actor_binding_id,
       context_packet_id, context_packet_hash, outcome,
       expected_target_version, target_content_hash, evidence, evidence_hash
     ) values (
       %L::uuid, %L::uuid, %L::uuid, %L::uuid, %L, %L, %s, %L,
       %L::jsonb, neokai.canonical_sha256(%L::jsonb)
     )',
    :'request_id', :'other_human_id', :'other_human_binding_id',
    :'other_human_packet_id', :'other_human_packet_hash', 'approve',
    :'mission_version', :'mission_hash', '{}', '{}'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'AI actor approval',
  format(
    'insert into neokai.approval_decisions (
       approval_request_id, decided_by_actor_id, actor_binding_id,
       context_packet_id, context_packet_hash, outcome,
       expected_target_version, target_content_hash, evidence, evidence_hash
     ) values (
       %L::uuid, %L::uuid, %L::uuid, %L::uuid, %L, %L, %s, %L, %L::jsonb,
       neokai.canonical_sha256(%L::jsonb)
     )',
    :'request_id',
    :'agent_id',
    :'founder_binding_id',
    :'ai_decision_packet_id',
    :'ai_decision_packet_hash',
    'approve',
    :'mission_version',
    :'mission_hash',
    '{}',
    '{}'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'service actor approval',
  format(
    'insert into neokai.approval_decisions (
       approval_request_id, decided_by_actor_id, actor_binding_id,
       context_packet_id, context_packet_hash, outcome,
       expected_target_version, target_content_hash, evidence, evidence_hash
     ) values (
       %L::uuid, %L::uuid, %L::uuid, %L::uuid, %L, %L, %s, %L, %L::jsonb,
       neokai.canonical_sha256(%L::jsonb)
     )',
    :'request_id',
    :'service_id',
    :'founder_binding_id',
    :'service_decision_packet_id',
    :'service_decision_packet_hash',
    'approve',
    :'mission_version',
    :'mission_hash',
    '{}',
    '{}'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'candidate actor binding approval',
  format(
    'insert into neokai.approval_decisions (
       approval_request_id, decided_by_actor_id, actor_binding_id,
       context_packet_id, context_packet_hash, outcome,
       expected_target_version, target_content_hash, evidence, evidence_hash
     ) values (%L::uuid, %L::uuid, %L::uuid, %L::uuid, %L, %L, %s, %L,
       %L::jsonb, neokai.canonical_sha256(%L::jsonb))',
    :'request_id', :'founder_id', :'candidate_binding_id', :'packet_id',
    :'packet_hash', 'approve', :'mission_version', :'mission_hash', '{}', '{}'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'retracted actor binding approval',
  format(
    'insert into neokai.approval_decisions (
       approval_request_id, decided_by_actor_id, actor_binding_id,
       context_packet_id, context_packet_hash, outcome,
       expected_target_version, target_content_hash, evidence, evidence_hash
     ) values (%L::uuid, %L::uuid, %L::uuid, %L::uuid, %L, %L, %s, %L,
       %L::jsonb, neokai.canonical_sha256(%L::jsonb))',
    :'request_id', :'founder_id', :'retracted_binding_id', :'packet_id',
    :'packet_hash', 'approve', :'mission_version', :'mission_hash', '{}', '{}'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'expired actor binding approval',
  format(
    'insert into neokai.approval_decisions (
       approval_request_id, decided_by_actor_id, actor_binding_id,
       context_packet_id, context_packet_hash, outcome,
       expected_target_version, target_content_hash, evidence, evidence_hash
     ) values (%L::uuid, %L::uuid, %L::uuid, %L::uuid, %L, %L, %s, %L,
       %L::jsonb, neokai.canonical_sha256(%L::jsonb))',
    :'request_id', :'founder_id', :'expired_binding_id', :'packet_id',
    :'packet_hash', 'approve', :'mission_version', :'mission_hash', '{}', '{}'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'mismatched actor binding approval',
  format(
    'insert into neokai.approval_decisions (
       approval_request_id, decided_by_actor_id, actor_binding_id,
       context_packet_id, context_packet_hash, outcome,
       expected_target_version, target_content_hash, evidence, evidence_hash
     ) values (%L::uuid, %L::uuid, %L::uuid, %L::uuid, %L, %L, %s, %L,
       %L::jsonb, neokai.canonical_sha256(%L::jsonb))',
    :'request_id', :'founder_id', :'other_human_binding_id', :'packet_id',
    :'packet_hash', 'approve', :'mission_version', :'mission_hash', '{}', '{}'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'binding verification evidence mismatch',
  format(
    'insert into neokai.approval_decisions (
       approval_request_id, decided_by_actor_id, actor_binding_id,
       actor_binding_verification_evidence_sha256,
       context_packet_id, context_packet_hash, outcome,
       expected_target_version, target_content_hash, evidence, evidence_hash
     ) values (%L::uuid, %L::uuid, %L::uuid, %L, %L::uuid, %L, %L, %s, %L,
       %L::jsonb, neokai.canonical_sha256(%L::jsonb))',
    :'request_id', :'founder_id', :'founder_binding_id', repeat('0', 64),
    :'packet_id', :'packet_hash', 'approve', :'mission_version',
    :'mission_hash', '{}', '{}'
  ),
  array['55000']
);

update neokai.actors set governance_status = 'candidate'
where id = :'founder_id'::uuid;
select phase2b_test.expect_failure(
  'candidate founder governance approval',
  format('insert into neokai.approval_decisions (
    approval_request_id, decided_by_actor_id, actor_binding_id,
    context_packet_id, context_packet_hash, outcome, expected_target_version,
    target_content_hash, evidence, evidence_hash
  ) values (%L::uuid,%L::uuid,%L::uuid,%L::uuid,%L,%L,%s,%L,%L::jsonb,
    neokai.canonical_sha256(%L::jsonb))', :'request_id', :'founder_id',
    :'founder_binding_id', :'packet_id', :'packet_hash', 'approve',
    :'mission_version', :'mission_hash', '{}', '{}'), array['55000']);

update neokai.actors set governance_status = 'rejected'
where id = :'founder_id'::uuid;
select phase2b_test.expect_failure(
  'rejected founder governance approval',
  format('insert into neokai.approval_decisions (
    approval_request_id, decided_by_actor_id, actor_binding_id,
    context_packet_id, context_packet_hash, outcome, expected_target_version,
    target_content_hash, evidence, evidence_hash
  ) values (%L::uuid,%L::uuid,%L::uuid,%L::uuid,%L,%L,%s,%L,%L::jsonb,
    neokai.canonical_sha256(%L::jsonb))', :'request_id', :'founder_id',
    :'founder_binding_id', :'packet_id', :'packet_hash', 'approve',
    :'mission_version', :'mission_hash', '{}', '{}'), array['55000']);

update neokai.actors set governance_status = 'deferred'
where id = :'founder_id'::uuid;
select phase2b_test.expect_failure(
  'deferred founder governance approval',
  format('insert into neokai.approval_decisions (
    approval_request_id, decided_by_actor_id, actor_binding_id,
    context_packet_id, context_packet_hash, outcome, expected_target_version,
    target_content_hash, evidence, evidence_hash
  ) values (%L::uuid,%L::uuid,%L::uuid,%L::uuid,%L,%L,%s,%L,%L::jsonb,
    neokai.canonical_sha256(%L::jsonb))', :'request_id', :'founder_id',
    :'founder_binding_id', :'packet_id', :'packet_hash', 'approve',
    :'mission_version', :'mission_hash', '{}', '{}'), array['55000']);

update neokai.actors set governance_status = 'retracted'
where id = :'founder_id'::uuid;
select phase2b_test.expect_failure(
  'retracted founder governance approval',
  format('insert into neokai.approval_decisions (
    approval_request_id, decided_by_actor_id, actor_binding_id,
    context_packet_id, context_packet_hash, outcome, expected_target_version,
    target_content_hash, evidence, evidence_hash
  ) values (%L::uuid,%L::uuid,%L::uuid,%L::uuid,%L,%L,%s,%L,%L::jsonb,
    neokai.canonical_sha256(%L::jsonb))', :'request_id', :'founder_id',
    :'founder_binding_id', :'packet_id', :'packet_hash', 'approve',
    :'mission_version', :'mission_hash', '{}', '{}'), array['55000']);

update neokai.actors set governance_status = 'superseded'
where id = :'founder_id'::uuid;
select phase2b_test.expect_failure(
  'superseded founder governance approval',
  format('insert into neokai.approval_decisions (
    approval_request_id, decided_by_actor_id, actor_binding_id,
    context_packet_id, context_packet_hash, outcome, expected_target_version,
    target_content_hash, evidence, evidence_hash
  ) values (%L::uuid,%L::uuid,%L::uuid,%L::uuid,%L,%L,%s,%L,%L::jsonb,
    neokai.canonical_sha256(%L::jsonb))', :'request_id', :'founder_id',
    :'founder_binding_id', :'packet_id', :'packet_hash', 'approve',
    :'mission_version', :'mission_hash', '{}', '{}'), array['55000']);

update neokai.actors set governance_status = 'approved'
where id = :'founder_id'::uuid;

select phase2b_test.expect_failure(
  'approval decision authority snapshot mismatch',
  format('insert into neokai.approval_decisions (
    approval_request_id, decided_by_actor_id, actor_binding_id,
    context_packet_id, context_packet_hash, authority_snapshot_hash,
    outcome, expected_target_version, target_content_hash, evidence, evidence_hash
  ) values (%L::uuid,%L::uuid,%L::uuid,%L::uuid,%L,%L,%L,%s,%L,%L::jsonb,
    neokai.canonical_sha256(%L::jsonb))', :'request_id', :'founder_id',
    :'founder_binding_id', :'packet_id', :'packet_hash', repeat('0', 64),
    'approve', :'mission_version', :'mission_hash', '{}', '{}'),
  array['55000']
);

insert into neokai.approval_decisions (
  approval_request_id,
  decided_by_actor_id,
  actor_binding_id,
  context_packet_id,
  context_packet_hash,
  outcome,
  expected_target_version,
  target_content_hash,
  evidence,
  evidence_hash
)
values (
  :'request_id'::uuid,
  :'founder_id'::uuid,
  :'founder_binding_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  'approve',
  :'mission_version'::bigint,
  :'mission_hash',
  '{}'::jsonb,
  neokai.canonical_sha256('{}'::jsonb)
)
returning id as decision_id
\gset

select phase2b_test.expect_failure(
  'approval decision update',
  format(
    'update neokai.approval_decisions set outcome = %L where id = %L::uuid',
    'reject',
    :'decision_id'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'approval decision delete',
  format(
    'delete from neokai.approval_decisions where id = %L::uuid',
    :'decision_id'
  ),
  array['55000']
);

select gen_random_uuid() as stale_approval_run_id
\gset

select phase2b_test.expect_failure(
  'packet stale after approval decision with old hash replayed',
  format(
    'insert into neokai.run_receipts (
       run_id, event_sequence, event, idempotency_key, actor_id, mission_id,
       context_packet_id, context_packet_hash, git_commit_sha,
       source_revision_state_hash, approval_state_hash,
       actions, artifacts, verification, external_changes, failures,
       next_state, authority_context
     ) values (
       %L::uuid, 1, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L,
       ''[{"action":"generated"}]''::jsonb,
       ''[{"artifact":"generated"}]''::jsonb,
       ''{"status":"passed"}''::jsonb, ''[]''::jsonb, ''[]''::jsonb,
       ''{"state":"recorded"}''::jsonb, ''{}''::jsonb
     )',
    :'stale_approval_run_id',
    'started',
    'stale.approval',
    :'founder_id',
    :'mission_id',
    :'packet_id',
    :'packet_hash',
    :'packet_commit',
    :'packet_source_hash',
    :'packet_approval_hash'
  ),
  array['55000']
);

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'successor_revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated post approval"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning
  id as packet_id,
  canonical_hash as packet_hash,
  git_commit_sha as packet_commit,
  source_revision_state_hash as packet_source_hash,
  approval_state_hash as packet_approval_hash
\gset

select phase2b_test.expect_failure(
  'execution authorization authority snapshot mismatch',
  format(
    'insert into neokai.execution_authorizations (
       approval_request_id, approval_decision_id, authorized_actor_id,
       authority_snapshot_hash, target_kind, target_id,
       expected_target_version, target_content_hash, diff_hash,
       capability_key, capability_status, context_packet_id,
       context_packet_hash, expires_at
     ) values (%L::uuid,%L::uuid,%L::uuid,%L,%L,%L::uuid,%s,%L,%L,%L,%L,
       %L::uuid,%L,clock_timestamp() + interval %L)',
    :'request_id', :'decision_id', :'founder_id', repeat('0', 64), 'mission',
    :'mission_id', :'mission_version', :'mission_hash', :'request_diff_hash',
    'mission.mutate', 'enabled', :'packet_id', :'packet_hash', '20 minutes'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'execution authorization approval binding mismatch',
  format(
    'insert into neokai.execution_authorizations (
       approval_request_id, approval_decision_id, authorized_actor_id,
       approval_actor_binding_id, target_kind, target_id,
       expected_target_version, target_content_hash, diff_hash,
       capability_key, capability_status, context_packet_id,
       context_packet_hash, expires_at
     ) values (%L::uuid,%L::uuid,%L::uuid,%L::uuid,%L,%L::uuid,%s,%L,%L,
       %L,%L,%L::uuid,%L,clock_timestamp() + interval %L)',
    :'request_id', :'decision_id', :'founder_id', :'other_human_binding_id',
    'mission', :'mission_id', :'mission_version', :'mission_hash',
    :'request_diff_hash', 'mission.mutate', 'enabled', :'packet_id',
    :'packet_hash', '20 minutes'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'execution authorization binding evidence mismatch',
  format(
    'insert into neokai.execution_authorizations (
       approval_request_id, approval_decision_id, authorized_actor_id,
       binding_verification_evidence_sha256, target_kind, target_id,
       expected_target_version, target_content_hash, diff_hash,
       capability_key, capability_status, context_packet_id,
       context_packet_hash, expires_at
     ) values (%L::uuid,%L::uuid,%L::uuid,%L,%L,%L::uuid,%s,%L,%L,
       %L,%L,%L::uuid,%L,clock_timestamp() + interval %L)',
    :'request_id', :'decision_id', :'founder_id', repeat('0', 64), 'mission',
    :'mission_id', :'mission_version', :'mission_hash', :'request_diff_hash',
    'mission.mutate', 'enabled', :'packet_id', :'packet_hash', '20 minutes'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'execution authorization exception lineage mismatch',
  format(
    'insert into neokai.execution_authorizations (
       approval_request_id, approval_decision_id, authorized_actor_id,
       single_human_exception_event_id, target_kind, target_id,
       expected_target_version, target_content_hash, diff_hash,
       capability_key, capability_status, context_packet_id,
       context_packet_hash, expires_at
     ) values (%L::uuid,%L::uuid,%L::uuid,gen_random_uuid(),%L,%L::uuid,%s,%L,
       %L,%L,%L,%L::uuid,%L,clock_timestamp() + interval %L)',
    :'request_id', :'decision_id', :'founder_id', 'mission', :'mission_id',
    :'mission_version', :'mission_hash', :'request_diff_hash',
    'mission.mutate', 'enabled', :'packet_id', :'packet_hash', '20 minutes'
  ),
  array['55000']
);

insert into neokai.execution_authorizations (
  approval_request_id,
  approval_decision_id,
  authorized_actor_id,
  target_kind,
  target_id,
  expected_target_version,
  target_content_hash,
  diff_hash,
  capability_key,
  capability_status,
  context_packet_id,
  context_packet_hash,
  expires_at
)
values (
  :'request_id'::uuid,
  :'decision_id'::uuid,
  :'founder_id'::uuid,
  'mission',
  :'mission_id'::uuid,
  :'mission_version'::bigint,
  :'mission_hash',
  :'request_diff_hash',
  'mission.mutate',
  'enabled',
  :'packet_id'::uuid,
  :'packet_hash',
  clock_timestamp() + interval '20 minutes'
)
returning id as authorization_id
\gset

select neokai.assert_execution_authorization_usable(
  :'authorization_id'::uuid,
  :'founder_id'::uuid,
  :'packet_hash',
  :'packet_commit',
  :'packet_source_hash',
  :'packet_approval_hash'
);

select gen_random_uuid() as authorized_run_id
\gset

select phase2b_test.expect_failure(
  'run receipt authority snapshot mismatch',
  format(
    'insert into neokai.run_receipts (
       run_id,event_sequence,event,idempotency_key,actor_id,mission_id,
       context_packet_id,context_packet_hash,git_commit_sha,
       source_revision_state_hash,approval_state_hash,
       execution_authorization_id,actions,artifacts,verification,
       external_changes,failures,next_state,authority_context
     ) values (gen_random_uuid(),1,%L,%L,%L::uuid,%L::uuid,%L::uuid,%L,%L,
       %L,%L,%L::uuid,%L::jsonb,%L::jsonb,%L::jsonb,%L::jsonb,%L::jsonb,
       %L::jsonb,%L::jsonb)',
    'started', 'authorized.snapshot_mismatch', :'founder_id', :'mission_id',
    :'packet_id', :'packet_hash', :'packet_commit', :'packet_source_hash',
    :'packet_approval_hash', :'authorization_id', '[{"action":"generated"}]',
    '[{"artifact":"generated"}]', '{"status":"passed"}', '[]', '[]',
    '{"state":"running"}',
    jsonb_build_object('authority_snapshot_hash', repeat('0', 64))::text
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'run receipt approval binding mismatch',
  format(
    'insert into neokai.run_receipts (
       run_id,event_sequence,event,idempotency_key,actor_id,mission_id,
       context_packet_id,context_packet_hash,git_commit_sha,
       source_revision_state_hash,approval_state_hash,
       execution_authorization_id,actions,artifacts,verification,
       external_changes,failures,next_state,authority_context
     ) values (gen_random_uuid(),1,%L,%L,%L::uuid,%L::uuid,%L::uuid,%L,%L,
       %L,%L,%L::uuid,%L::jsonb,%L::jsonb,%L::jsonb,%L::jsonb,%L::jsonb,
       %L::jsonb,%L::jsonb)',
    'started', 'authorized.binding_mismatch', :'founder_id', :'mission_id',
    :'packet_id', :'packet_hash', :'packet_commit', :'packet_source_hash',
    :'packet_approval_hash', :'authorization_id', '[{"action":"generated"}]',
    '[{"artifact":"generated"}]', '{"status":"passed"}', '[]', '[]',
    '{"state":"running"}',
    jsonb_build_object('approval_actor_binding_id', gen_random_uuid())::text
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'run receipt binding evidence mismatch',
  format(
    'insert into neokai.run_receipts (
       run_id,event_sequence,event,idempotency_key,actor_id,mission_id,
       context_packet_id,context_packet_hash,git_commit_sha,
       source_revision_state_hash,approval_state_hash,
       execution_authorization_id,actions,artifacts,verification,
       external_changes,failures,next_state,authority_context
     ) values (gen_random_uuid(),1,%L,%L,%L::uuid,%L::uuid,%L::uuid,%L,%L,
       %L,%L,%L::uuid,%L::jsonb,%L::jsonb,%L::jsonb,%L::jsonb,%L::jsonb,
       %L::jsonb,%L::jsonb)',
    'started', 'authorized.evidence_mismatch', :'founder_id', :'mission_id',
    :'packet_id', :'packet_hash', :'packet_commit', :'packet_source_hash',
    :'packet_approval_hash', :'authorization_id', '[{"action":"generated"}]',
    '[{"artifact":"generated"}]', '{"status":"passed"}', '[]', '[]',
    '{"state":"running"}',
    jsonb_build_object(
      'binding_verification_evidence_sha256', repeat('0', 64)
    )::text
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'run receipt exception lineage mismatch',
  format(
    'insert into neokai.run_receipts (
       run_id,event_sequence,event,idempotency_key,actor_id,mission_id,
       context_packet_id,context_packet_hash,git_commit_sha,
       source_revision_state_hash,approval_state_hash,
       execution_authorization_id,single_human_exception_event_id,
       actions,artifacts,verification,external_changes,failures,next_state,
       authority_context
     ) values (gen_random_uuid(),1,%L,%L,%L::uuid,%L::uuid,%L::uuid,%L,%L,
       %L,%L,%L::uuid,gen_random_uuid(),%L::jsonb,%L::jsonb,%L::jsonb,
       %L::jsonb,%L::jsonb,%L::jsonb,%L::jsonb)',
    'started', 'authorized.exception_mismatch', :'founder_id', :'mission_id',
    :'packet_id', :'packet_hash', :'packet_commit', :'packet_source_hash',
    :'packet_approval_hash', :'authorization_id', '[{"action":"generated"}]',
    '[{"artifact":"generated"}]', '{"status":"passed"}', '[]', '[]',
    '{"state":"running"}', '{}'
  ),
  array['55000']
);

insert into neokai.run_receipts (
  run_id,
  event_sequence,
  event,
  idempotency_key,
  actor_id,
  mission_id,
  context_packet_id,
  context_packet_hash,
  git_commit_sha,
  source_revision_state_hash,
  approval_state_hash,
  execution_authorization_id,
  actions,
  artifacts,
  verification,
  external_changes,
  failures,
  next_state,
  authority_context
)
values (
  :'authorized_run_id'::uuid,
  1,
  'started',
  'authorized.start',
  :'founder_id'::uuid,
  :'mission_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  :'packet_commit',
  :'packet_source_hash',
  :'packet_approval_hash',
  :'authorization_id'::uuid,
  '[{"action":"authorized_start"}]'::jsonb,
  '[{"artifact":"generated_authorized_start"}]'::jsonb,
  '{"status":"passed"}'::jsonb,
  '[]'::jsonb,
  '[]'::jsonb,
  '{"state":"running"}'::jsonb,
  '{}'::jsonb
);

select phase2b_test.assert_true(
  (
    select authority_context ->> 'risk_tier' = 'guarded'
      and authority_context ->> 'capability_key' = 'mission.mutate'
      and authority_context ->> 'execution_grant_id'
        = :'authorization_id'
      and authority_context ->> 'authority_snapshot_hash'
        = :'request_authority_snapshot_hash'
      and authority_context ->> 'approval_actor_binding_id'
        = :'founder_binding_id'
      and authority_context ->> 'binding_verification_evidence_sha256'
        = repeat('b', 64)
      and authority_context ->> 'approval_policy_version' = 'phase2b-core-v1'
      and (authority_context ->> 'required_quorum')::integer = 1
      and not (
        authority_context
          ->> 'independent_review_required_before_execution'
      )::boolean
      and authority_context ->> 'review_timing' = 'none'
    from neokai.run_receipts
    where run_id = :'authorized_run_id'::uuid
      and event = 'started'
  ),
  'authorized start records authority context'
);

select phase2b_test.expect_failure(
  'execution authorization one shot',
  format(
    'insert into neokai.run_receipts (
       run_id, event_sequence, event, idempotency_key, actor_id, mission_id,
       context_packet_id, context_packet_hash, git_commit_sha,
       source_revision_state_hash, approval_state_hash,
       execution_authorization_id, actions, artifacts, verification,
       external_changes, failures, next_state, authority_context
     ) values (
       gen_random_uuid(), 1, %L, %L, %L::uuid, %L::uuid, %L::uuid,
       %L, %L, %L, %L, %L::uuid,
       ''[{"action":"generated"}]''::jsonb,
       ''[{"artifact":"generated"}]''::jsonb,
       ''{"status":"passed"}''::jsonb, ''[]''::jsonb, ''[]''::jsonb,
       ''{"state":"running"}''::jsonb, ''{}''::jsonb
     )',
    'started',
    'authorized.reuse',
    :'founder_id',
    :'mission_id',
    :'packet_id',
    :'packet_hash',
    :'packet_commit',
    :'packet_source_hash',
    :'packet_approval_hash',
    :'authorization_id'
  ),
  array['23505']
);

insert into neokai.run_receipts (
  run_id,
  event_sequence,
  event,
  idempotency_key,
  actor_id,
  mission_id,
  context_packet_id,
  context_packet_hash,
  git_commit_sha,
  source_revision_state_hash,
  approval_state_hash,
  execution_authorization_id,
  output_governance_status,
  actions,
  artifacts,
  verification,
  external_changes,
  failures,
  next_state,
  authority_context
)
values (
  :'authorized_run_id'::uuid,
  2,
  'completed',
  'authorized.completed',
  :'founder_id'::uuid,
  :'mission_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  :'packet_commit',
  :'packet_source_hash',
  :'packet_approval_hash',
  :'authorization_id'::uuid,
  'candidate',
  '[{"action":"authorized_complete"}]'::jsonb,
  '[{"artifact":"generated_authorized_complete"}]'::jsonb,
  '{"status":"passed"}'::jsonb,
  '[]'::jsonb,
  '[]'::jsonb,
  '{"state":"completed"}'::jsonb,
  '{}'::jsonb
);

update neokai.missions
set content_hash = repeat('f', 64)
where id = :'mission_id'::uuid
returning version as drifted_mission_version, content_hash as drifted_mission_hash
\gset

select phase2b_test.expect_failure(
  'authorization creation after target drift',
  format(
    'insert into neokai.execution_authorizations (
       approval_request_id, approval_decision_id, authorized_actor_id,
       target_kind, target_id, expected_target_version, target_content_hash,
       diff_hash, capability_key, capability_status, context_packet_id,
       context_packet_hash, expires_at
     ) values (
       %L::uuid, %L::uuid, %L::uuid, %L, %L::uuid, %s, %L, %L, %L, %L,
       %L::uuid, %L, clock_timestamp() + interval %L
     )',
    :'request_id',
    :'decision_id',
    :'founder_id',
    'mission',
    :'mission_id',
    :'mission_version',
    :'mission_hash',
    :'request_diff_hash',
    'mission.mutate',
    'enabled',
    :'packet_id',
    :'packet_hash',
    '20 minutes'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'authorization use after target drift',
  format(
    'select neokai.assert_execution_authorization_usable(
       %L::uuid, %L::uuid, %L, %L, %L, %L
     )',
    :'authorization_id',
    :'founder_id',
    :'packet_hash',
    :'packet_commit',
    :'packet_source_hash',
    :'packet_approval_hash'
  ),
  array['55000']
);

select neokai.current_target_hash('mission', :'mission_id'::uuid)
  as drifted_mission_hash
\gset

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'successor_revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated post drift"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning
  id as packet_id,
  canonical_hash as packet_hash,
  git_commit_sha as packet_commit,
  source_revision_state_hash as packet_source_hash,
  approval_state_hash as packet_approval_hash
\gset

insert into neokai.approval_requests (
  requested_by_actor_id,
  authorized_actor_id,
  context_packet_id,
  context_packet_hash,
  git_commit_sha,
  source_revision_state_hash,
  approval_state_hash,
  target_kind,
  target_id,
  expected_target_version,
  target_content_hash,
  diff_hash,
  risk_tier,
  capability_key,
  capability_status,
  authority_mode,
  expires_at
)
values (
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  :'packet_commit',
  :'packet_source_hash',
  :'packet_approval_hash',
  'mission',
  :'mission_id'::uuid,
  :'drifted_mission_version'::bigint,
  :'drifted_mission_hash',
  repeat('7', 64),
  'critical',
  'mission.critical_mutate',
  'enabled',
  'solo_bootstrap',
  clock_timestamp() + interval '30 minutes'
)
returning
  id as critical_request_id,
  review_timing as critical_review_timing,
  single_human_exception_required as critical_exception_required
\gset

select phase2b_test.assert_true(
  :'critical_review_timing' = 'post_execution'
    and :'critical_exception_required'::boolean,
  'critical authority snapshot requires post-execution review and exception'
);

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'successor_revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated critical pre decision"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning
  id as packet_id,
  canonical_hash as packet_hash,
  git_commit_sha as packet_commit,
  source_revision_state_hash as packet_source_hash,
  approval_state_hash as packet_approval_hash
\gset

select phase2b_test.expect_failure(
  'critical approval without evidence',
  format(
    'insert into neokai.approval_decisions (
       approval_request_id, decided_by_actor_id, actor_binding_id,
       context_packet_id, context_packet_hash, outcome,
       expected_target_version, target_content_hash, evidence, evidence_hash
     ) values (
       %L::uuid, %L::uuid, %L::uuid, %L::uuid, %L, %L, %s, %L, %L::jsonb,
       neokai.canonical_sha256(%L::jsonb)
     )',
    :'critical_request_id',
    :'founder_id',
    :'founder_binding_id',
    :'packet_id',
    :'packet_hash',
    'approve',
    :'drifted_mission_version',
    :'drifted_mission_hash',
    '{}',
    '{}'
  ),
  array['55000']
);

insert into neokai.approval_decisions (
  approval_request_id,
  decided_by_actor_id,
  actor_binding_id,
  context_packet_id,
  context_packet_hash,
  outcome,
  expected_target_version,
  target_content_hash,
  evidence,
  evidence_hash
)
values (
  :'critical_request_id'::uuid,
  :'founder_id'::uuid,
  :'founder_binding_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  'approve',
  :'drifted_mission_version'::bigint,
  :'drifted_mission_hash',
  '{
    "type":"single_human_exception",
    "pre_action_summary":"generated summary",
    "recovery_plan":"generated recovery",
    "reason":"generated reason",
    "policy_version":"generated policy",
    "backup_reference":"generated backup",
    "restore_validation":"generated validation",
    "dry_run_result":"generated dry run",
    "stop_conditions":"generated stop conditions"
  }'::jsonb,
  neokai.canonical_sha256(
    '{
      "type":"single_human_exception",
      "pre_action_summary":"generated summary",
      "recovery_plan":"generated recovery",
      "reason":"generated reason",
      "policy_version":"generated policy",
      "backup_reference":"generated backup",
      "restore_validation":"generated validation",
      "dry_run_result":"generated dry run",
      "stop_conditions":"generated stop conditions"
    }'::jsonb
  )
)
returning id as critical_decision_id
\gset

select phase2b_test.expect_failure(
  'source state approval requires exact decision',
  format(
    'insert into neokai.source_state_events (
       source_id, event_sequence, epistemic_status, governance_status,
       reason_hash, created_by_actor_id
     ) values (%L::uuid, 1, %L, %L, %L, %L::uuid)',
    :'candidate_source_id',
    'validated',
    'approved',
    repeat('5', 64),
    :'founder_id'
  ),
  array['55000']
);

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'successor_revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated source state approval"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning
  id as packet_id,
  canonical_hash as packet_hash,
  git_commit_sha as packet_commit,
  source_revision_state_hash as packet_source_hash,
  approval_state_hash as packet_approval_hash
\gset

insert into neokai.execution_authorizations (
  approval_request_id,
  approval_decision_id,
  authorized_actor_id,
  target_kind,
  target_id,
  expected_target_version,
  target_content_hash,
  diff_hash,
  capability_key,
  capability_status,
  context_packet_id,
  context_packet_hash,
  expires_at
)
values (
  :'critical_request_id'::uuid,
  :'critical_decision_id'::uuid,
  :'founder_id'::uuid,
  'mission',
  :'mission_id'::uuid,
  :'drifted_mission_version'::bigint,
  :'drifted_mission_hash',
  repeat('7', 64),
  'mission.critical_mutate',
  'enabled',
  :'packet_id'::uuid,
  :'packet_hash',
  clock_timestamp() + interval '20 minutes'
)
returning
  id as critical_authorization_id,
  single_human_exception_event_id as critical_exception_event_id
\gset

select phase2b_test.assert_true(
  :'critical_exception_event_id' is not null,
  'critical authorization requires exception lineage'
);

select gen_random_uuid() as critical_run_id
\gset

insert into neokai.run_receipts (
  run_id,
  event_sequence,
  event,
  idempotency_key,
  actor_id,
  mission_id,
  context_packet_id,
  context_packet_hash,
  git_commit_sha,
  source_revision_state_hash,
  approval_state_hash,
  execution_authorization_id,
  actions,
  artifacts,
  verification,
  external_changes,
  failures,
  next_state,
  authority_context
)
values (
  :'critical_run_id'::uuid,
  1,
  'started',
  'critical.authorized.start',
  :'founder_id'::uuid,
  :'mission_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  :'packet_commit',
  :'packet_source_hash',
  :'packet_approval_hash',
  :'critical_authorization_id'::uuid,
  '[{"action":"critical_started","status":"recorded"}]'::jsonb,
  '[]'::jsonb,
  '{"status":"passed"}'::jsonb,
  '[]'::jsonb,
  '[]'::jsonb,
  '{"state":"running"}'::jsonb,
  '{}'::jsonb
);

insert into neokai.run_receipts (
  run_id,
  event_sequence,
  event,
  idempotency_key,
  actor_id,
  mission_id,
  context_packet_id,
  context_packet_hash,
  git_commit_sha,
  source_revision_state_hash,
  approval_state_hash,
  execution_authorization_id,
  actions,
  artifacts,
  verification,
  external_changes,
  failures,
  next_state,
  authority_context
)
values (
  :'critical_run_id'::uuid,
  2,
  'completed',
  'critical.authorized.complete',
  :'founder_id'::uuid,
  :'mission_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  :'packet_commit',
  :'packet_source_hash',
  :'packet_approval_hash',
  :'critical_authorization_id'::uuid,
  '[{"action":"critical_completed","status":"recorded"}]'::jsonb,
  '[]'::jsonb,
  '{"status":"passed"}'::jsonb,
  '[]'::jsonb,
  '[]'::jsonb,
  '{"state":"completed"}'::jsonb,
  '{}'::jsonb
);

select phase2b_test.assert_true(
  (
    select count(distinct single_human_exception_event_id) = 1
      and min(single_human_exception_event_id::text)
        = :'critical_exception_event_id'
    from neokai.run_receipts
    where run_id = :'critical_run_id'::uuid
  ),
  'critical authorization receipt exception propagation'
);

select
  neokai.current_target_hash('source', :'candidate_source_id'::uuid)
    as candidate_source_hash,
  neokai.state_event_proposal_hash(
    'source',
    :'candidate_source_id'::uuid,
    1,
    'validated',
    'approved',
    repeat('5', 64),
    :'founder_id'::uuid
  ) as candidate_source_state_diff
\gset

insert into neokai.approval_requests (
  requested_by_actor_id,
  authorized_actor_id,
  context_packet_id,
  context_packet_hash,
  git_commit_sha,
  source_revision_state_hash,
  approval_state_hash,
  target_kind,
  target_id,
  expected_target_version,
  target_content_hash,
  diff_hash,
  risk_tier,
  capability_key,
  capability_status,
  authority_mode,
  expires_at
)
values (
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  :'packet_commit',
  :'packet_source_hash',
  :'packet_approval_hash',
  'source',
  :'candidate_source_id'::uuid,
  1,
  :'candidate_source_hash',
  :'candidate_source_state_diff',
  'guarded',
  'source.mutate',
  'enabled',
  'solo_bootstrap',
  clock_timestamp() + interval '30 minutes'
)
returning id as source_state_request_id
\gset

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'successor_revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated source state decision"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning
  id as packet_id,
  canonical_hash as packet_hash,
  git_commit_sha as packet_commit,
  source_revision_state_hash as packet_source_hash,
  approval_state_hash as packet_approval_hash
\gset

insert into neokai.approval_decisions (
  approval_request_id,
  decided_by_actor_id,
  actor_binding_id,
  context_packet_id,
  context_packet_hash,
  outcome,
  expected_target_version,
  target_content_hash,
  evidence,
  evidence_hash
)
values (
  :'source_state_request_id'::uuid,
  :'founder_id'::uuid,
  :'founder_binding_id'::uuid,
  :'packet_id'::uuid,
  :'packet_hash',
  'approve',
  1,
  :'candidate_source_hash',
  '{}'::jsonb,
  neokai.canonical_sha256('{}'::jsonb)
)
returning id as source_state_decision_id
\gset

insert into neokai.source_state_events (
  source_id,
  event_sequence,
  epistemic_status,
  governance_status,
  reason_hash,
  approval_decision_id,
  created_by_actor_id
)
values (
  :'candidate_source_id'::uuid,
  1,
  'validated',
  'approved',
  repeat('5', 64),
  :'source_state_decision_id'::uuid,
  :'founder_id'::uuid
);

insert into neokai.mission_state_events (
  mission_id,
  event_sequence,
  epistemic_status,
  governance_status,
  reason_hash,
  created_by_actor_id
)
values (
  :'mission_id'::uuid,
  1,
  'validated',
  'approved',
  repeat('4', 64),
  :'founder_id'::uuid
)
returning id as mission_state_event_id
\gset

insert into neokai.source_state_events (
  source_id,
  event_sequence,
  epistemic_status,
  governance_status,
  reason_hash,
  created_by_actor_id
)
values (
  :'source_id'::uuid,
  1,
  'validated',
  'approved',
  repeat('5', 64),
  :'founder_id'::uuid
)
returning id as source_state_event_id
\gset

select phase2b_test.expect_failure(
  'mission state event update',
  format(
    'update neokai.mission_state_events
     set governance_status = %L where id = %L::uuid',
    'rejected',
    :'mission_state_event_id'
  ),
  array['55000']
);

select phase2b_test.expect_failure(
  'source state event delete',
  format(
    'delete from neokai.source_state_events where id = %L::uuid',
    :'source_state_event_id'
  ),
  array['55000']
);

select
  version as split_mission_version,
  neokai.current_target_hash('mission', id) as split_mission_hash
from neokai.missions
where id = :'mission_id'::uuid
\gset

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'agent_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'successor_revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated split actor request"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning
  id as split_request_packet_id,
  canonical_hash as split_request_packet_hash,
  git_commit_sha as split_request_commit,
  source_revision_state_hash as split_request_source_hash,
  approval_state_hash as split_request_approval_hash
\gset

insert into neokai.approval_requests (
  requested_by_actor_id,
  authorized_actor_id,
  context_packet_id,
  context_packet_hash,
  git_commit_sha,
  source_revision_state_hash,
  approval_state_hash,
  target_kind,
  target_id,
  expected_target_version,
  target_content_hash,
  diff_hash,
  risk_tier,
  capability_key,
  capability_status,
  authority_mode,
  expires_at
)
values (
  :'founder_id'::uuid,
  :'agent_id'::uuid,
  :'split_request_packet_id'::uuid,
  :'split_request_packet_hash',
  :'split_request_commit',
  :'split_request_source_hash',
  :'split_request_approval_hash',
  'mission',
  :'mission_id'::uuid,
  :'split_mission_version'::bigint,
  :'split_mission_hash',
  repeat('1', 64),
  'guarded',
  'mission.mutate',
  'enabled',
  'solo_bootstrap',
  clock_timestamp() + interval '30 minutes'
)
returning id as split_request_id, diff_hash as split_diff_hash
\gset

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'successor_revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated split actor decision"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning
  id as split_decision_packet_id,
  canonical_hash as split_decision_packet_hash
\gset

insert into neokai.approval_decisions (
  approval_request_id,
  decided_by_actor_id,
  actor_binding_id,
  context_packet_id,
  context_packet_hash,
  outcome,
  expected_target_version,
  target_content_hash,
  evidence,
  evidence_hash
)
values (
  :'split_request_id'::uuid,
  :'founder_id'::uuid,
  :'founder_binding_id'::uuid,
  :'split_decision_packet_id'::uuid,
  :'split_decision_packet_hash',
  'approve',
  :'split_mission_version'::bigint,
  :'split_mission_hash',
  '{}'::jsonb,
  neokai.canonical_sha256('{}'::jsonb)
)
returning id as split_decision_id
\gset

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  approved_source_revision_ids,
  candidate_source_revision_ids,
  approved_context,
  candidate_context_requested,
  candidate_context
)
values (
  :'mission_id'::uuid,
  :'agent_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'successor_revision_id'::uuid],
  array[:'candidate_revision_id'::uuid],
  '{"facts":["generated split actor execution"]}'::jsonb,
  true,
  '{"candidates":["generated"]}'::jsonb
)
returning
  id as split_execution_packet_id,
  canonical_hash as split_execution_packet_hash,
  git_commit_sha as split_execution_commit,
  source_revision_state_hash as split_execution_source_hash,
  approval_state_hash as split_execution_approval_hash
\gset

insert into neokai.execution_authorizations (
  approval_request_id,
  approval_decision_id,
  authorized_actor_id,
  target_kind,
  target_id,
  expected_target_version,
  target_content_hash,
  diff_hash,
  capability_key,
  capability_status,
  context_packet_id,
  context_packet_hash,
  expires_at
)
values (
  :'split_request_id'::uuid,
  :'split_decision_id'::uuid,
  :'agent_id'::uuid,
  'mission',
  :'mission_id'::uuid,
  :'split_mission_version'::bigint,
  :'split_mission_hash',
  :'split_diff_hash',
  'mission.mutate',
  'enabled',
  :'split_execution_packet_id'::uuid,
  :'split_execution_packet_hash',
  clock_timestamp() + interval '20 minutes'
)
returning id as split_authorization_id
\gset

select gen_random_uuid() as split_run_id
\gset

insert into neokai.run_receipts (
  run_id,
  event_sequence,
  event,
  idempotency_key,
  actor_id,
  mission_id,
  context_packet_id,
  context_packet_hash,
  git_commit_sha,
  source_revision_state_hash,
  approval_state_hash,
  execution_authorization_id,
  actions,
  artifacts,
  verification,
  external_changes,
  failures,
  next_state,
  authority_context
)
values (
  :'split_run_id'::uuid,
  1,
  'started',
  'split.start',
  :'agent_id'::uuid,
  :'mission_id'::uuid,
  :'split_execution_packet_id'::uuid,
  :'split_execution_packet_hash',
  :'split_execution_commit',
  :'split_execution_source_hash',
  :'split_execution_approval_hash',
  :'split_authorization_id'::uuid,
  '[{"action":"split_start"}]'::jsonb,
  '[{"artifact":"generated_split_start"}]'::jsonb,
  '{"status":"passed"}'::jsonb,
  '[]'::jsonb,
  '[]'::jsonb,
  '{"state":"running"}'::jsonb,
  '{}'::jsonb
);

insert into neokai.run_receipts (
  run_id,
  event_sequence,
  event,
  idempotency_key,
  actor_id,
  mission_id,
  context_packet_id,
  context_packet_hash,
  git_commit_sha,
  source_revision_state_hash,
  approval_state_hash,
  execution_authorization_id,
  output_governance_status,
  actions,
  artifacts,
  verification,
  external_changes,
  failures,
  next_state,
  authority_context
)
values (
  :'split_run_id'::uuid,
  2,
  'completed',
  'split.completed',
  :'agent_id'::uuid,
  :'mission_id'::uuid,
  :'split_execution_packet_id'::uuid,
  :'split_execution_packet_hash',
  :'split_execution_commit',
  :'split_execution_source_hash',
  :'split_execution_approval_hash',
  :'split_authorization_id'::uuid,
  'candidate',
  '[{"action":"split_complete"}]'::jsonb,
  '[{"artifact":"generated_split_complete"}]'::jsonb,
  '{"status":"passed"}'::jsonb,
  '[]'::jsonb,
  '[]'::jsonb,
  '{"state":"completed"}'::jsonb,
  '{}'::jsonb
);

select phase2b_test.assert_true(
  (
    select count(*) = 2
      and bool_and(actor_id = :'agent_id'::uuid)
    from neokai.run_receipts
    where run_id = :'split_run_id'::uuid
  ),
  'human decision authorizes an AI actor packet and run'
);

create function phase2b_test.try_direct_actor_write()
returns text
language plpgsql
security invoker
as $$
begin
  begin
    insert into neokai.actors (
      actor_key,
      kind,
      display_name
    )
    values (
      'unauthorized_actor',
      'human',
      'Unauthorized'
    );
    return 'UNEXPECTED';
  exception when others then
    return sqlstate;
  end;
end
$$;

grant usage on schema phase2b_test to anon, authenticated, service_role;
grant execute on function phase2b_test.try_direct_actor_write()
  to anon, authenticated, service_role;

set role anon;
select phase2b_test.try_direct_actor_write() as anon_write_state
\gset
reset role;

set role authenticated;
select phase2b_test.try_direct_actor_write() as authenticated_write_state
\gset
reset role;

set role service_role;
select phase2b_test.try_direct_actor_write() as service_write_state
\gset
reset role;

select phase2b_test.assert_true(
  :'anon_write_state' = '42501',
  'anon direct write denied'
);
select phase2b_test.assert_true(
  :'authenticated_write_state' = '42501',
  'authenticated direct write denied'
);
select phase2b_test.assert_true(
  :'service_write_state' = '42501',
  'service role has no broad direct write'
);

select phase2b_test.assert_true(
  (
    select count(*) = 12
    from pg_catalog.pg_class as relation
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = relation.relnamespace
    where namespace.nspname = 'neokai'
      and relation.relkind = 'r'
      and relation.relrowsecurity
  ),
  'all core tables enable RLS'
);

select phase2b_test.assert_true(
  (
    select count(*) = 0
    from pg_catalog.pg_policy as policy
    join pg_catalog.pg_class as relation
      on relation.oid = policy.polrelid
    join pg_catalog.pg_namespace as namespace
      on namespace.oid = relation.relnamespace
    where namespace.nspname = 'neokai'
  ),
  'no broad RLS policies exist'
);

select 'Phase 2B-Core acceptance PASS' as result;
