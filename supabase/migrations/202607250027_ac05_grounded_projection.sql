set search_path = scaler, public, extensions;

create type scaler.ac05_projection_response_kind as enum ('factual', 'abstention');
create type scaler.ac05_citation_assessment as enum ('complete', 'not_applicable');
create type scaler.ac05_factual_atom_kind as enum ('claim_revision', 'relationship_assertion');

create table scaler.ac05_grounded_projection_results (
  projection_result_id uuid primary key,
  fixture_case_id uuid not null unique
    references scaler.ac05_retrieval_fixture_cases (fixture_case_id),
  access_decision_id uuid not null unique
    references scaler.access_decisions (access_decision_id),
  query_execution_id uuid not null unique
    references scaler.query_executions (query_execution_id),
  graph_version_id uuid not null references scaler.graph_versions (graph_version_id),
  response_kind scaler.ac05_projection_response_kind not null,
  searched_scope jsonb not null check (
    jsonb_typeof(searched_scope) = 'object' and searched_scope <> '{}'::jsonb
  ),
  citation_assessment scaler.ac05_citation_assessment not null,
  abstention_reason text,
  result_hash text not null unique check (result_hash ~ '^[0-9a-f]{64}$'),
  completed_at timestamptz not null,
  check (
    (response_kind = 'factual'
      and citation_assessment = 'complete'
      and abstention_reason is null)
    or
    (response_kind = 'abstention'
      and citation_assessment = 'not_applicable'
      and btrim(abstention_reason) <> '')
  )
);

create table scaler.ac05_grounded_projection_atoms (
  projection_result_id uuid not null
    references scaler.ac05_grounded_projection_results (projection_result_id),
  ordinal integer not null check (ordinal > 0),
  atom_kind scaler.ac05_factual_atom_kind not null,
  claim_revision_id uuid references scaler.claim_revisions (claim_revision_id),
  relationship_assertion_id uuid
    references scaler.relationship_assertions (relationship_assertion_id),
  source_revision_id uuid not null
    references scaler.source_revisions (source_revision_id),
  primary key (projection_result_id, ordinal),
  check (
    (atom_kind = 'claim_revision'
      and claim_revision_id is not null
      and relationship_assertion_id is null)
    or
    (atom_kind = 'relationship_assertion'
      and claim_revision_id is null
      and relationship_assertion_id is not null)
  )
);

create function scaler.validate_ac05_grounded_projection_result() returns trigger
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
      and execution.completed_at = new.completed_at
  ) then
    raise exception 'AC05 projection requires its query fixture, prior ALLOW, execution, and immutable GraphVersion';
  end if;
  return new;
end;
$$;

create function scaler.validate_ac05_grounded_projection_atom() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  graph_created_at timestamptz;
  atom_valid_from timestamptz;
  source_refs uuid[];
begin
  if (new.atom_kind = 'claim_revision'
      and (new.claim_revision_id is null or new.relationship_assertion_id is not null))
    or (new.atom_kind = 'relationship_assertion'
      and (new.claim_revision_id is not null or new.relationship_assertion_id is null)) then
    raise exception 'AC05 factual atom must bind exactly one typed ledger atom'
      using errcode = '23514';
  end if;

  select graph.created_at into strict graph_created_at
  from scaler.ac05_grounded_projection_results result
  join scaler.graph_versions graph using (graph_version_id)
  where result.projection_result_id = new.projection_result_id
    and result.response_kind = 'factual';

  if new.atom_kind = 'claim_revision' then
    select revision.valid_from, revision.source_revision_refs
      into strict atom_valid_from, source_refs
    from scaler.claim_revisions revision
    where revision.claim_revision_id = new.claim_revision_id;
  else
    select assertion.valid_from, assertion.source_revision_refs
      into strict atom_valid_from, source_refs
    from scaler.relationship_assertions assertion
    where assertion.relationship_assertion_id = new.relationship_assertion_id;
  end if;

  if new.source_revision_id <> all(source_refs) then
    raise exception 'AC05 factual atom citation does not resolve through the atom source_revision_refs';
  end if;
  if atom_valid_from > graph_created_at then
    raise exception 'AC05 factual atom was not valid in the immutable GraphVersion';
  end if;
  return new;
end;
$$;

create function scaler.validate_ac05_projection_cardinality() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  checked_result_id uuid := coalesce(new.projection_result_id, old.projection_result_id);
  response scaler.ac05_projection_response_kind;
  atom_count integer;
begin
  select result.response_kind, count(atom.ordinal)::integer
    into strict response, atom_count
  from scaler.ac05_grounded_projection_results result
  left join scaler.ac05_grounded_projection_atoms atom using (projection_result_id)
  where result.projection_result_id = checked_result_id
  group by result.response_kind;

  if (response = 'factual' and atom_count = 0)
      or (response = 'abstention' and atom_count <> 0) then
    raise exception 'AC05 factual responses require atoms and abstentions require zero atoms';
  end if;
  return null;
end;
$$;

create view scaler.ac05_grounded_projection_outcomes as
select
  result.*,
  count(atom.ordinal)::integer as factual_atom_count,
  count(atom.ordinal) filter (
    where source.source_revision_id is not null
      and (
        (atom.atom_kind = 'claim_revision'
          and atom.source_revision_id = any(claim_revision.source_revision_refs))
        or
        (atom.atom_kind = 'relationship_assertion'
          and atom.source_revision_id = any(relationship_assertion.source_revision_refs))
      )
  )::integer as resolved_citation_count,
  case
    when count(atom.ordinal) = 0 then null
    else round(
      count(atom.ordinal) filter (
        where source.source_revision_id is not null
          and (
            (atom.atom_kind = 'claim_revision'
              and atom.source_revision_id = any(claim_revision.source_revision_refs))
            or
            (atom.atom_kind = 'relationship_assertion'
              and atom.source_revision_id = any(relationship_assertion.source_revision_refs))
          )
      )::numeric / count(atom.ordinal),
      6
    )
  end as citation_completeness
from scaler.ac05_grounded_projection_results result
left join scaler.ac05_grounded_projection_atoms atom using (projection_result_id)
left join scaler.claim_revisions claim_revision
  on claim_revision.claim_revision_id = atom.claim_revision_id
left join scaler.relationship_assertions relationship_assertion
  on relationship_assertion.relationship_assertion_id = atom.relationship_assertion_id
left join scaler.source_revisions source
  on source.source_revision_id = atom.source_revision_id
group by result.projection_result_id;

create trigger ac05_grounded_projection_results_validate
before insert on scaler.ac05_grounded_projection_results
for each row execute function scaler.validate_ac05_grounded_projection_result();

create trigger ac05_grounded_projection_atoms_validate
before insert on scaler.ac05_grounded_projection_atoms
for each row execute function scaler.validate_ac05_grounded_projection_atom();

create constraint trigger ac05_grounded_projection_results_cardinality
after insert on scaler.ac05_grounded_projection_results
deferrable initially deferred
for each row execute function scaler.validate_ac05_projection_cardinality();

create constraint trigger ac05_grounded_projection_atoms_cardinality
after insert on scaler.ac05_grounded_projection_atoms
deferrable initially deferred
for each row execute function scaler.validate_ac05_projection_cardinality();

create trigger ac05_grounded_projection_results_reject_mutation
before update or delete on scaler.ac05_grounded_projection_results
for each row execute function scaler.reject_mutation();

create trigger ac05_grounded_projection_atoms_reject_mutation
before update or delete on scaler.ac05_grounded_projection_atoms
for each row execute function scaler.reject_mutation();

alter table scaler.ac05_grounded_projection_results enable row level security;
alter table scaler.ac05_grounded_projection_atoms enable row level security;
revoke all on scaler.ac05_grounded_projection_results from public;
revoke all on scaler.ac05_grounded_projection_atoms from public;

comment on table scaler.ac05_grounded_projection_results is
  'Append-only authorized AC05 projections; zero-atom responses abstain with searched scope and not_applicable citation assessment.';
comment on table scaler.ac05_grounded_projection_atoms is
  'Every returned factual atom resolves to exactly one ClaimRevision or RelationshipAssertion and one cited SourceRevision.';
comment on view scaler.ac05_grounded_projection_outcomes is
  'Rebuildable atom and citation-completeness projection; factual responses must derive citation completeness 1.0.';
