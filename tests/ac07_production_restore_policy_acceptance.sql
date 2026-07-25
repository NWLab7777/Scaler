set search_path = scaler, public, extensions;

begin;

do $$
declare
  fixture_count integer;
  mismatch_count integer;
  blocked boolean := false;
begin
  select count(*), count(*) filter (
    where scaler.production_restore_policy_outcome(u02_status, u03_status) <> expected_outcome
  ) into fixture_count, mismatch_count
  from scaler.ac07_production_restore_policy_fixture_cases;
  if fixture_count <> 4 or mismatch_count <> 0 then
    raise exception 'restore-policy fixture truth table is not exact';
  end if;
  if scaler.current_production_restore_policy_outcome() <> 'BLOCK' then
    raise exception 'canonical U02/U03 seed state did not remain fail-closed';
  end if;

  begin
    perform scaler.restore_production_canonical_export(
      scaler.canonical_export_package(), 'scaler_restore_policy_open_probe'
    );
  exception when sqlstate '55000' then
    blocked := true;
  end;
  if not blocked or to_regnamespace('scaler_restore_policy_open_probe') is not null then
    raise exception 'production restore was not rejected while U02 and U03 were open';
  end if;
end;
$$;

do $$
declare
  rejection_count integer := 0;
begin
  begin
    insert into scaler.production_restore_unknown_slot_decisions values (
      'a7500000-0000-0000-0000-000000000211', 'U02', 'closed',
      'a7500000-0000-0000-0000-000000000001',
      '00000000-0000-0000-0000-000000000001',
      '00000000-0000-0000-0000-000000000002',
      '016c283c7a224e7da148ade551a5e0a2ce1b0bda8081959ef45bd8f7ea77dc44',
      'Acceptance-only evidence closes U02 inside a rolled-back transaction.',
      '2026-07-25T10:00:00Z'
    );
  exception when sqlstate '42501' then rejection_count := rejection_count + 1;
  end;
  begin
    insert into scaler.production_restore_unknown_slot_decisions values (
      'a7500000-0000-0000-0000-000000000212', 'U03', 'closed',
      'a7500000-0000-0000-0000-000000000002',
      '00000000-0000-0000-0000-000000000002',
      '00000000-0000-0000-0000-000000000002',
      repeat('0', 64),
      'Acceptance-only evidence closes U03 inside a rolled-back transaction.',
      '2026-07-25T10:00:00Z'
    );
  exception when sqlstate '22000' then rejection_count := rejection_count + 1;
  end;
  if rejection_count <> 2 then
    raise exception 'non-owner or ungrounded UnknownSlot closure was accepted';
  end if;
end;
$$;

savepoint before_single_slot_paths;

insert into scaler.production_restore_unknown_slot_decisions values (
  'a7500000-0000-0000-0000-000000000202', 'U03', 'closed',
  'a7500000-0000-0000-0000-000000000002',
  '00000000-0000-0000-0000-000000000002',
  '00000000-0000-0000-0000-000000000002',
  'c30c7083fe75b785cea5170c305d166fa5b896ea16fddf222ba2f178418e1a1c',
  'Acceptance-only evidence closes U03 inside a rolled-back transaction.',
  '2026-07-25T10:00:00Z'
);

do $$
declare blocked boolean := false;
begin
  begin
    perform scaler.restore_production_canonical_export(
      scaler.canonical_export_package(), 'scaler_restore_policy_one_open_probe'
    );
  exception when sqlstate '55000' then
    blocked := true;
  end;
  if not blocked or to_regnamespace('scaler_restore_policy_one_open_probe') is not null then
    raise exception 'production restore was not rejected while U02 remained open';
  end if;
end;
$$;

rollback to savepoint before_single_slot_paths;

insert into scaler.production_restore_unknown_slot_decisions values (
  'a7500000-0000-0000-0000-000000000201', 'U02', 'closed',
  'a7500000-0000-0000-0000-000000000001',
  '00000000-0000-0000-0000-000000000001',
  '00000000-0000-0000-0000-000000000001',
  '016c283c7a224e7da148ade551a5e0a2ce1b0bda8081959ef45bd8f7ea77dc44',
  'Acceptance-only evidence closes U02 inside a rolled-back transaction.',
  '2026-07-25T10:00:00Z'
);

do $$
declare blocked boolean := false;
begin
  begin
    perform scaler.restore_production_canonical_export(
      scaler.canonical_export_package(), 'scaler_restore_policy_other_open_probe'
    );
  exception when sqlstate '55000' then
    blocked := true;
  end;
  if not blocked or to_regnamespace('scaler_restore_policy_other_open_probe') is not null then
    raise exception 'production restore was not rejected while U03 remained open';
  end if;
end;
$$;

insert into scaler.production_restore_unknown_slot_decisions values (
  'a7500000-0000-0000-0000-000000000202', 'U03', 'closed',
  'a7500000-0000-0000-0000-000000000002',
  '00000000-0000-0000-0000-000000000002',
  '00000000-0000-0000-0000-000000000002',
  'c30c7083fe75b785cea5170c305d166fa5b896ea16fddf222ba2f178418e1a1c',
  'Acceptance-only evidence closes U03 inside a rolled-back transaction.',
  '2026-07-25T10:00:00Z'
);

do $$
declare
  mutation_rejections integer := 0;
begin
  if scaler.current_production_restore_policy_outcome() <> 'ALLOW' then
    raise exception 'production restore gate did not permit both governed closures';
  end if;
  perform scaler.restore_production_canonical_export(
    scaler.canonical_export_package(), 'scaler_restore_policy_allowed'
  );
  if to_regnamespace('scaler_restore_policy_allowed') is null then
    raise exception 'permitted production restore did not create the verified target';
  end if;

  begin
    update scaler.production_restore_unknown_slot_decisions
    set rationale = 'forbidden mutation';
  exception when sqlstate '55000' then mutation_rejections := mutation_rejections + 1;
  end;
  begin
    delete from scaler.ac07_production_restore_policy_fixture_cases;
  exception when sqlstate '55000' then mutation_rejections := mutation_rejections + 1;
  end;
  if mutation_rejections <> 2 then
    raise exception 'restore-policy decisions or fixtures were mutable';
  end if;
end;
$$;

select 'PASS' as ac07_sub_ac_5,
  4 as fixture_cases,
  'BLOCK' as canonical_open_outcome,
  scaler.current_production_restore_policy_outcome() as both_closed_test_outcome,
  to_regnamespace('scaler_restore_policy_allowed') is not null as verified_restore_created;

rollback;
