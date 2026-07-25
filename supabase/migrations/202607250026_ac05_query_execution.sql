set search_path = scaler, public, extensions;

create table scaler.ac05_query_fixture_results (
  fixture_result_id uuid primary key,
  fixture_case_id uuid not null unique
    references scaler.ac05_retrieval_fixture_cases (fixture_case_id),
  access_decision_id uuid not null unique
    references scaler.access_decisions (access_decision_id),
  query_execution_id uuid not null unique
    references scaler.query_executions (query_execution_id),
  graph_version_id uuid not null references scaler.graph_versions (graph_version_id),
  graph_version_ledger_state_hash text not null check (
    graph_version_ledger_state_hash ~ '^[0-9a-f]{64}$'
  ),
  result_hash text not null unique check (result_hash ~ '^[0-9a-f]{64}$'),
  completed_at timestamptz not null
);

create function scaler.validate_ac05_query_fixture_result() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1
    from scaler.ac05_retrieval_fixture_cases fixture
    join scaler.access_decisions decision
      on decision.access_decision_id = new.access_decision_id
    join scaler.query_executions execution
      on execution.query_execution_id = new.query_execution_id
     and execution.access_decision_id = decision.access_decision_id
     and execution.request_id = decision.request_id
    join scaler.graph_versions graph
      on graph.graph_version_id = new.graph_version_id
    where fixture.fixture_case_id = new.fixture_case_id
      and fixture.category = 'query'
      and fixture.expected_access_decision = 'ALLOW'
      and decision.decision = 'ALLOW'
      and decision.mcp_capability = 'query'
      and decision.evaluated_before_retrieval
      and decision.evaluated_at < execution.started_at
      and decision.resource_scope = jsonb_build_object(
        'fixture_manifest_id', fixture.fixture_manifest_id,
        'graph_version_id', new.graph_version_id
      )
      and execution.graph_version_id = new.graph_version_id
      and graph.ledger_state_hash = new.graph_version_ledger_state_hash
  ) then
    raise exception 'AC05 query result requires its manifest case, prior ALLOW, execution, and immutable GraphVersion';
  end if;
  return new;
end;
$$;

create function scaler.execute_ac05_query_fixture_case(requested_case_id uuid) returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  fixture scaler.ac05_retrieval_fixture_cases%rowtype;
  request_id uuid;
  decision_id uuid;
  execution_id uuid;
  result_id uuid;
  request_at timestamptz;
  resource_scope jsonb;
  graph_hash text;
  returned_rows integer;
begin
  select * into strict fixture
  from scaler.ac05_retrieval_fixture_cases
  where fixture_case_id = requested_case_id
    and category = 'query'
    and expected_access_decision = 'ALLOW';

  request_id := ('a5200000-0000-0000-0000-000000000' || lpad((100 + fixture.ordinal)::text, 3, '0'))::uuid;
  decision_id := ('a5200000-0000-0000-0000-000000000' || lpad((200 + fixture.ordinal)::text, 3, '0'))::uuid;
  execution_id := ('a5200000-0000-0000-0000-000000000' || lpad((300 + fixture.ordinal)::text, 3, '0'))::uuid;
  result_id := ('a5200000-0000-0000-0000-000000000' || lpad((400 + fixture.ordinal)::text, 3, '0'))::uuid;
  request_at := '2026-07-25T12:00:00Z'::timestamptz + fixture.ordinal * interval '1 second';
  resource_scope := jsonb_build_object(
    'fixture_manifest_id', fixture.fixture_manifest_id,
    'graph_version_id', 'a0000000-0000-0000-0000-000000000002'
  );

  insert into scaler.access_decisions values (
    decision_id,
    request_id,
    encode(extensions.digest(convert_to(jsonb_build_object(
      'fixture_case_id', fixture.fixture_case_id,
      'request_id', request_id,
      'resource_scope', resource_scope,
      'request_at', request_at
    )::text, 'UTF8'), 'sha256'), 'hex'),
    '00000000-0000-0000-0000-000000000003',
    'query',
    resource_scope,
    'ALLOW',
    array['active_capability_grant'],
    array['a5100000-0000-0000-0000-000000000005'::uuid],
    array['a5100000-0000-0000-0000-000000000001'::uuid],
    request_at,
    true
  );

  select count(*), min(ledger_state_hash)
  into returned_rows, graph_hash
  from scaler.graph_versions
  where graph_version_id = 'a0000000-0000-0000-0000-000000000002';

  insert into scaler.query_executions values (
    execution_id,
    request_id,
    decision_id,
    fixture.stable_key,
    'a0000000-0000-0000-0000-000000000002',
    request_at + interval '1 millisecond',
    request_at + interval '2 milliseconds',
    returned_rows
  );

  insert into scaler.ac05_query_fixture_results values (
    result_id,
    fixture.fixture_case_id,
    decision_id,
    execution_id,
    'a0000000-0000-0000-0000-000000000002',
    graph_hash,
    encode(extensions.digest(convert_to(jsonb_build_object(
      'fixture_case_id', fixture.fixture_case_id,
      'access_decision_id', decision_id,
      'query_execution_id', execution_id,
      'graph_version_id', 'a0000000-0000-0000-0000-000000000002',
      'graph_version_ledger_state_hash', graph_hash
    )::text, 'UTF8'), 'sha256'), 'hex'),
    request_at + interval '3 milliseconds'
  );
end;
$$;

create trigger ac05_query_fixture_results_validate
before insert on scaler.ac05_query_fixture_results
for each row execute function scaler.validate_ac05_query_fixture_result();

create trigger ac05_query_fixture_results_reject_mutation
before update or delete on scaler.ac05_query_fixture_results
for each row execute function scaler.reject_mutation();

alter table scaler.ac05_query_fixture_results enable row level security;
revoke all on scaler.ac05_query_fixture_results from public;
revoke all on function scaler.execute_ac05_query_fixture_case(uuid) from public;

comment on table scaler.ac05_query_fixture_results is
  'Append-only binding from each AC05 query case to its prior ALLOW, QueryExecution, and immutable GraphVersion.';
