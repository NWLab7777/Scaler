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

insert into neokai.actors (
  actor_key,
  kind,
  display_name,
  governance_status
)
values (
  'founder_test',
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

insert into neokai.actor_bindings (
  actor_id,
  provider,
  external_subject_hash,
  valid_from,
  valid_until
)
values (
  :'founder_id'::uuid,
  'generated',
  repeat('a', 64),
  clock_timestamp(),
  clock_timestamp() + interval '2 hours'
);

select phase2b_test.expect_failure(
  'overlapping external identity binding',
  format(
    'insert into neokai.actor_bindings (
       actor_id, provider, external_subject_hash, valid_from, valid_until
     ) values (%L::uuid, %L, %L, clock_timestamp() + interval %L,
       clock_timestamp() + interval %L)',
    :'agent_id',
    'generated',
    repeat('a', 64),
    '1 hour',
    '3 hours'
  ),
  array['23P01']
);

insert into neokai.missions (
  mission_key,
  title,
  content_hash,
  epistemic_status,
  governance_status
)
values (
  'mission_test',
  'Generated mission',
  repeat('b', 64),
  'proposed',
  'approved'
)
returning id as mission_id, version as mission_version, content_hash as mission_hash
\gset

insert into neokai.sources (
  mission_id,
  source_key,
  source_kind,
  content_hash,
  governance_status
)
values (
  :'mission_id'::uuid,
  'source_test',
  'document',
  repeat('c', 64),
  'approved'
)
returning id as source_id
\gset

insert into neokai.source_revisions (
  source_id,
  revision_number,
  revision_key_hash,
  canonical_hash,
  content,
  governance_status
)
values (
  :'source_id'::uuid,
  1,
  repeat('d', 64),
  repeat('e', 64),
  '{"summary":"generated safe content"}'::jsonb,
  'approved'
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
       source_id, revision_number, revision_key_hash, canonical_hash, content
     ) values (%L::uuid, 2, %L, %L, %L::jsonb)',
    :'source_id',
    repeat('1', 64),
    repeat('2', 64),
    '{"access_token":"generated"}'
  ),
  array['23514']
);

select phase2b_test.expect_failure(
  'secret storage',
  format(
    'insert into neokai.source_revisions (
       source_id, revision_number, revision_key_hash, canonical_hash, content
     ) values (%L::uuid, 2, %L, %L, %L::jsonb)',
    :'source_id',
    repeat('1', 64),
    repeat('2', 64),
    '{"secret":"generated"}'
  ),
  array['23514']
);

select phase2b_test.expect_failure(
  'student data storage',
  format(
    'insert into neokai.source_revisions (
       source_id, revision_number, revision_key_hash, canonical_hash, content
     ) values (%L::uuid, 2, %L, %L, %L::jsonb)',
    :'source_id',
    repeat('1', 64),
    repeat('2', 64),
    '{"student_record":"generated"}'
  ),
  array['23514']
);

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  source_revision_ids,
  approval_state,
  approved_context
)
values (
  :'mission_id'::uuid,
  :'founder_id'::uuid,
  :'founder_id'::uuid,
  repeat('a', 40),
  array[:'revision_id'::uuid],
  '{"state":"approved"}'::jsonb,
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
  'candidate context without opt in',
  format(
    'insert into neokai.context_packets (
       mission_id, actor_id, created_by_actor_id, git_commit_sha,
       source_revision_ids, approval_state, approved_context,
       candidate_context_requested, candidate_context
     ) values (
       %L::uuid, %L::uuid, %L::uuid, %L, array[%L::uuid],
       %L::jsonb, %L::jsonb, false, %L::jsonb
     )',
    :'mission_id',
    :'founder_id',
    :'founder_id',
    repeat('a', 40),
    :'revision_id',
    '{"state":"approved"}',
    '{"facts":["generated"]}',
    '{"candidates":["generated"]}'
  ),
  array['23514']
);

insert into neokai.context_packets (
  mission_id,
  actor_id,
  created_by_actor_id,
  git_commit_sha,
  source_revision_ids,
  approval_state,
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
  '{"state":"approved"}'::jsonb,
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
  source_revision_ids,
  approval_state,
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
  '{"state":"approved"}'::jsonb,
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
       source_revision_state_hash, approval_state_hash
     ) values (
       %L::uuid, 1, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L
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
       source_revision_state_hash, approval_state_hash
     ) values (
       %L::uuid, 1, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L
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
       source_revision_state_hash, approval_state_hash
     ) values (
       %L::uuid, 1, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L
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
       source_revision_state_hash, approval_state_hash
     ) values (
       %L::uuid, 1, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L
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
       source_revision_state_hash, approval_state_hash
     ) values (
       %L::uuid, 1, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L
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
  approval_state_hash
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
  :'packet_approval_hash'
)
returning id as start_receipt_id
\gset

select phase2b_test.expect_failure(
  'run receipt idempotency',
  format(
    'insert into neokai.run_receipts (
       run_id, event_sequence, event, idempotency_key, actor_id, mission_id,
       context_packet_id, context_packet_hash, git_commit_sha,
       source_revision_state_hash, approval_state_hash
     ) values (
       %L::uuid, 2, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L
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
       source_revision_state_hash, approval_state_hash
     ) values (
       %L::uuid, 2, %L, %L, %L::uuid, %L::uuid, %L::uuid, %L, %L, %L, %L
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
  output_governance_status,
  artifact_hash
)
values (
  :'run_id'::uuid,
  2,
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
  repeat('9', 64)
)
returning id as completed_receipt_id
\gset

select phase2b_test.assert_true(
  (
    select has_start and has_terminal and last_sequence = 2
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
returning id as request_id, diff_hash as request_diff_hash
\gset

select phase2b_test.expect_failure(
  'AI actor approval',
  format(
    'insert into neokai.approval_decisions (
       approval_request_id, decided_by_actor_id, outcome,
       expected_target_version, target_content_hash, evidence, evidence_hash
     ) values (
       %L::uuid, %L::uuid, %L, %s, %L, %L::jsonb,
       neokai.canonical_sha256(%L::jsonb)
     )',
    :'request_id',
    :'agent_id',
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
       approval_request_id, decided_by_actor_id, outcome,
       expected_target_version, target_content_hash, evidence, evidence_hash
     ) values (
       %L::uuid, %L::uuid, %L, %s, %L, %L::jsonb,
       neokai.canonical_sha256(%L::jsonb)
     )',
    :'request_id',
    :'service_id',
    'approve',
    :'mission_version',
    :'mission_hash',
    '{}',
    '{}'
  ),
  array['55000']
);

insert into neokai.approval_decisions (
  approval_request_id,
  decided_by_actor_id,
  outcome,
  expected_target_version,
  target_content_hash,
  evidence,
  evidence_hash
)
values (
  :'request_id'::uuid,
  :'founder_id'::uuid,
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
  execution_authorization_id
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
  :'authorization_id'::uuid
);

select phase2b_test.expect_failure(
  'execution authorization one shot',
  format(
    'insert into neokai.run_receipts (
       run_id, event_sequence, event, idempotency_key, actor_id, mission_id,
       context_packet_id, context_packet_hash, git_commit_sha,
       source_revision_state_hash, approval_state_hash,
       execution_authorization_id
     ) values (
       gen_random_uuid(), 1, %L, %L, %L::uuid, %L::uuid, %L::uuid,
       %L, %L, %L, %L, %L::uuid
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
  output_governance_status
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
  'candidate'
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
returning id as critical_request_id
\gset

select phase2b_test.expect_failure(
  'critical approval without evidence',
  format(
    'insert into neokai.approval_decisions (
       approval_request_id, decided_by_actor_id, outcome,
       expected_target_version, target_content_hash, evidence, evidence_hash
     ) values (
       %L::uuid, %L::uuid, %L, %s, %L, %L::jsonb,
       neokai.canonical_sha256(%L::jsonb)
     )',
    :'critical_request_id',
    :'founder_id',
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
  outcome,
  expected_target_version,
  target_content_hash,
  evidence,
  evidence_hash
)
values (
  :'critical_request_id'::uuid,
  :'founder_id'::uuid,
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
    select count(*) = 10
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
