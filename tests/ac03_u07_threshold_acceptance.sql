set search_path = scaler, public, extensions;

begin;

do $$
declare
  first_result scaler.u07_threshold_calculation;
  second_result scaler.u07_threshold_calculation;
begin
  select * into strict first_result
  from scaler.calculate_u07_threshold('e3400000-0000-0000-0000-000000000001');
  select * into strict second_result
  from scaler.calculate_u07_threshold('e3400000-0000-0000-0000-000000000001');

  if first_result is distinct from second_result then
    raise exception 'identical registered inputs and seed produced different U07 results';
  end if;
  if first_result.resample_count <> 10000 then
    raise exception 'registered U07 calculation did not execute 10,000 resamples';
  end if;
  if first_result.observed_alignment_rate <> 0.958333
    or first_result.lower_confidence_bound <> 0.932292
    or first_result.selected_threshold <> 0.932 then
    raise exception 'U07 calculation does not match the independently derived seeded lower confidence bound';
  end if;
  if first_result.lower_confidence_bound > first_result.observed_alignment_rate
    or first_result.lower_confidence_bound < 0
    or first_result.selected_threshold < 0.900
    or first_result.selected_threshold > 1.000 then
    raise exception 'U07 lower confidence bound or selected threshold is outside the registered rule';
  end if;
end;
$$;

select
  'PASS' as ac03_sub_ac_3_3_1,
  result.resample_count,
  result.observed_alignment_rate,
  result.lower_confidence_bound,
  result.selected_threshold,
  result.result_hash
from scaler.calculate_u07_threshold('e3400000-0000-0000-0000-000000000001') result;

rollback;
