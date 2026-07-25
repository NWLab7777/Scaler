set search_path = scaler, public, extensions;

do $$
declare
  actual integer;
  lifecycle_states scaler.structure_lifecycle_state[];
  hold_transition_id uuid;
  early_transition_id uuid;
  official_transition_before uuid;
  direct_update_blocked boolean := false;
  rejected_timestamp_preserved boolean := false;
begin
  select array_agg(enumlabel::scaler.structure_lifecycle_state order by enumsortorder)
    into lifecycle_states
  from pg_enum
  where enumtypid = 'scaler.structure_lifecycle_state'::regtype;
  if lifecycle_states is distinct from array[
    'draft', 'experimental', 'candidate', 'official', 'rejected', 'deprecated'
  ]::scaler.structure_lifecycle_state[] then
    raise exception 'StructureDefinition lifecycle states are not the exact closed six-state domain';
  end if;

  select count(*) into actual
  from scaler.structure_lifecycle_fixture_cases fixture
  join scaler.structure_definitions structure using (structure_id)
  where fixture.expected_state = structure.lifecycle_state;
  if actual <> 6 then
    raise exception 'only % of 6 structure lifecycle fixtures reached their expected state', actual;
  end if;

  if exists (
    select 1
    from (values
      ('c4000000-0000-0000-0000-000000000001'::uuid, null::timestamptz),
      ('c4000000-0000-0000-0000-000000000002'::uuid, '2026-06-01T00:00:00Z'::timestamptz),
      ('c4000000-0000-0000-0000-000000000003'::uuid, '2026-06-01T00:00:00Z'::timestamptz),
      ('c4000000-0000-0000-0000-000000000004'::uuid, '2026-06-01T00:00:00Z'::timestamptz),
      ('c4000000-0000-0000-0000-000000000005'::uuid, null::timestamptz),
      ('c4000000-0000-0000-0000-000000000006'::uuid, '2026-06-01T00:00:00Z'::timestamptz)
    ) expected(structure_id, experimental_started_at)
    join scaler.structure_definitions structure using (structure_id)
    where structure.experimental_started_at is distinct from expected.experimental_started_at
  ) then
    raise exception 'one or more six-state fixtures violates its exact experimental_started_at expectation';
  end if;

  if (select experimental_started_at from scaler.structure_definitions where structure_id = 'c4000000-0000-0000-0000-000000000005') is not null then
    raise exception 'rejected pre-experiment structure invented experimental_started_at';
  end if;
  if (select experimental_started_at from scaler.structure_definitions where structure_id = 'c4000000-0000-0000-0000-000000000006')
     is distinct from '2026-06-01T00:00:00Z'::timestamptz then
    raise exception 'deprecated structure did not preserve its prior experimental_started_at';
  end if;

  begin
    perform scaler.apply_structure_lifecycle_transition(
      'c4000000-0000-0000-0000-000000000002', 'rejected',
      '00000000-0000-0000-0000-000000000003', '2026-06-02T00:00:00Z',
      'c4300000-0000-0000-0000-000000000001',
      'Verify rejection preserves the established experimental timestamp.', null
    );
    if (select lifecycle_state = 'rejected'
               and experimental_started_at = '2026-06-01T00:00:00Z'::timestamptz
        from scaler.structure_definitions
        where structure_id = 'c4000000-0000-0000-0000-000000000002') then
      rejected_timestamp_preserved := true;
    end if;
    raise exception using errcode = 'P0002', message = 'rollback rejected timestamp probe';
  exception when sqlstate 'P0002' then
    null;
  end;
  if not rejected_timestamp_preserved
     or (select lifecycle_state from scaler.structure_definitions where structure_id = 'c4000000-0000-0000-0000-000000000002') <> 'experimental'
     or (select experimental_started_at from scaler.structure_definitions where structure_id = 'c4000000-0000-0000-0000-000000000002')
        is distinct from '2026-06-01T00:00:00Z'::timestamptz then
    raise exception 'rejected structure did not preserve its prior experimental_started_at';
  end if;

  if (select qualified_use_count from scaler.structure_definitions where structure_id = 'c4000000-0000-0000-0000-000000000003') <> 5
     or not exists (
       select 1 from scaler.governance_transitions
       where transition_id = (select last_transition_id from scaler.structure_definitions where structure_id = 'c4000000-0000-0000-0000-000000000003')
         and from_status = 'experimental' and to_status = 'candidate'
         and effective_at = '2026-06-15T00:00:00Z'
     ) then
    raise exception 'candidate gate did not anchor 14 elapsed days and 5 qualified uses to experimental_started_at';
  end if;

  if not exists (
    select 1
    from scaler.governance_transitions
    where target_ref = 'StructureDefinition:c4000000-0000-0000-0000-000000000003'
      and from_status = 'experimental'
      and to_status = 'candidate'
      and requested_at = '2026-06-15T00:00:00Z'
      and effective_at is null
      and operation_outcome = 'HOLD'
      and rationale like '%only 4 qualified uses%[HOLD: candidate requires 5 qualified uses]%'
  ) then
    raise exception 'candidate promotion at 14 elapsed days did not HOLD with only 4 qualified uses';
  end if;

  if not exists (
    select 1 from scaler.structure_definitions
    where structure_id = 'c4000000-0000-0000-0000-000000000004'
      and lifecycle_state = 'official'
      and experimental_started_at = '2026-06-01T00:00:00Z'
      and qualified_use_count = 10
      and distinct_human_count = 2
      and workflow_count = 2
      and verified_rollback_proof_ref = 'c4200000-0000-0000-0000-000000000001'
  ) then
    raise exception 'official gate did not enforce 30 days, 10 uses, 2 humans, 2 workflows, and rollback proof';
  end if;

  hold_transition_id := scaler.apply_structure_lifecycle_transition(
    'c4000000-0000-0000-0000-000000000003', 'official',
    '00000000-0000-0000-0000-000000000003', '2026-07-01T00:00:00Z',
    'c4300000-0000-0000-0000-000000000001',
    'Attempt promotion with an active danger error.',
    'c4200000-0000-0000-0000-000000000001'
  );
  if (select lifecycle_state from scaler.structure_definitions where structure_id = 'c4000000-0000-0000-0000-000000000003') <> 'candidate'
     or not exists (
       select 1 from scaler.governance_transitions
       where transition_id = hold_transition_id and operation_outcome = 'HOLD'
         and effective_at is null and rationale like '%structure_promotion_error_scope%'
     ) then
    raise exception 'active promotion-blocking error did not leave authoritative state unchanged with an audited HOLD';
  end if;

  early_transition_id := scaler.apply_structure_lifecycle_transition(
    'c4000000-0000-0000-0000-000000000002', 'candidate',
    '00000000-0000-0000-0000-000000000003', '2026-06-14T23:59:59Z',
    'c4300000-0000-0000-0000-000000000001', 'Attempt candidate one second early.', null
  );
  if (select lifecycle_state from scaler.structure_definitions where structure_id = 'c4000000-0000-0000-0000-000000000002') <> 'experimental'
     or not exists (
       select 1 from scaler.governance_transitions
       where transition_id = early_transition_id and operation_outcome = 'HOLD'
         and rationale like '%14 elapsed days%'
     ) then
    raise exception 'failed candidate transition did not preserve experimental state';
  end if;

  select last_transition_id into official_transition_before
  from scaler.structure_definitions
  where structure_id = 'c4000000-0000-0000-0000-000000000004';
  begin
    update scaler.structure_definitions
    set lifecycle_state = 'deprecated'
    where structure_id = 'c4000000-0000-0000-0000-000000000004';
  exception when sqlstate '55000' then
    direct_update_blocked := true;
  end;
  if not direct_update_blocked
     or (select lifecycle_state from scaler.structure_definitions where structure_id = 'c4000000-0000-0000-0000-000000000004') <> 'official'
     or (select last_transition_id from scaler.structure_definitions where structure_id = 'c4000000-0000-0000-0000-000000000004') is distinct from official_transition_before then
    raise exception 'failed direct transition did not leave official state unchanged';
  end if;

  select count(*) into actual
  from scaler.governance_transitions
  where target_ref like 'StructureDefinition:%' and operation_outcome = 'PASS';
  if actual <> 11 then
    raise exception 'expected 11 effective structure GovernanceTransitions, found %', actual;
  end if;
end;
$$;

select
  count(*) as lifecycle_fixtures,
  count(distinct expected_state) as covered_states,
  count(*) filter (where structure.lifecycle_state = fixture.expected_state) as matching_states,
  (select count(*) from scaler.governance_transitions where target_ref like 'StructureDefinition:%' and operation_outcome = 'HOLD') as audited_holds
from scaler.structure_lifecycle_fixture_cases fixture
join scaler.structure_definitions structure using (structure_id);
