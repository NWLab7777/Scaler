set search_path = scaler, public, extensions;

do $$
declare
  actual integer;
  expected_hash text;
begin
  select count(*) into actual from scaler.ac02_fixture_registry;
  if actual <> 7732 then
    raise exception 'combined AC02 registry contains % cases, expected exactly 7,732', actual;
  end if;

  select count(*) into actual
  from (
    select fixture_family, registry_case_key
    from scaler.ac02_fixture_registry
    group by fixture_family, registry_case_key
    having count(*) <> 1
  ) duplicates;
  if actual <> 0 then raise exception 'combined AC02 registry contains duplicate family case keys'; end if;

  if (select jsonb_object_agg(fixture_family, case_count order by fixture_family)
      from (
        select fixture_family, count(*) as case_count
        from scaler.ac02_fixture_registry
        group by fixture_family
      ) counts)
      <> '{"approval_matrix":7680,"mcp_access":40,"notion_connector":12}'::jsonb then
    raise exception 'combined AC02 registry family counts differ from 7,680 + 40 + 12';
  end if;

  select count(*) into actual
  from scaler.notion_authorization_fixture_cases fixture
  where fixture.expected_case_hash = encode(extensions.digest(convert_to(jsonb_build_object(
    'stable_key', fixture.stable_key,
    'category', fixture.category,
    'operation', fixture.operation,
    'requested_locator', fixture.requested_locator,
    'expected_decision', fixture.expected_decision,
    'expected_returned_row_count', fixture.expected_returned_row_count
  )::text, 'UTF8'), 'sha256'), 'hex');
  if actual <> 12 then raise exception 'one or more Notion registered expected-value hashes is not reproducible'; end if;

  select encode(extensions.digest(convert_to(
    string_agg(stable_key || ':' || expected_case_hash, E'\n' order by stable_key),
    'UTF8'), 'sha256'), 'hex')
  into expected_hash
  from scaler.notion_authorization_fixture_cases;
  if expected_hash is distinct from (
    select expected_values_hash
    from scaler.notion_authorization_fixture_manifests
    where fixture_manifest_id = 'c2300000-0000-0000-0000-000000000010'
  ) then raise exception 'Notion manifest expected-values hash differs from its 12 registered cases'; end if;

  select count(*) into actual
  from scaler.notion_authorization_fixture_cases fixture
  join scaler.notion_connector_access_decisions decision using (fixture_case_id)
  join scaler.notion_authorization_fixture_results result using (fixture_case_id)
  where decision.decision = fixture.expected_decision
    and result.returned_row_count = fixture.expected_returned_row_count
    and result.result_hash = encode(extensions.digest(convert_to(jsonb_build_object(
      'fixture_case_id', fixture.fixture_case_id,
      'decision', decision.decision,
      'reason_codes', decision.reason_codes,
      'returned_row_count', result.returned_row_count,
      'notion_write_count', result.notion_write_count,
      'authoritative_graph_hash_before', result.authoritative_graph_hash_before,
      'authoritative_graph_hash_after', result.authoritative_graph_hash_after
    )::text, 'UTF8'), 'sha256'), 'hex');
  if actual <> 12 then raise exception 'one or more Notion results differ from registered values or have an invalid result hash'; end if;

  select count(*) into actual
  from scaler.ac02_fixture_registry registry
  join scaler.notion_authorization_fixture_cases fixture
    on registry.fixture_family = 'notion_connector'
   and registry.fixture_case_id = fixture.fixture_case_id
   and registry.registered_expected_hash = fixture.expected_case_hash;
  if actual <> 12 then raise exception 'combined registry does not preserve all 12 Notion expected hashes'; end if;
end;
$$;

select
  count(*) as combined_registry_cases,
  count(*) filter (where fixture_family = 'approval_matrix') as approval_decisions,
  count(*) filter (where fixture_family = 'mcp_access') as mcp_cases,
  count(*) filter (where fixture_family = 'notion_connector') as notion_cases,
  count(*) filter (where registered_expected_hash ~ '^[0-9a-f]{64}$') as reproducible_registered_hashes
from scaler.ac02_fixture_registry;
