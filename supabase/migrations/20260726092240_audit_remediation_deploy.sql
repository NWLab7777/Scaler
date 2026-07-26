set search_path = scaler, public, extensions;

alter table scaler.approval_votes
  add column approver_actor_kind_snapshot scaler.actor_kind not null default 'human';

alter table scaler.approval_votes
  add constraint approval_votes_human_snapshot_check check (
    approver_actor_kind_snapshot = 'human'
    and btrim(approver_role) <> ''
  ) not valid;

alter table scaler.approval_votes
  validate constraint approval_votes_human_snapshot_check;

create or replace function scaler.validate_human_approval_vote() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_kind_snapshot scaler.actor_kind;
  actor_role_snapshot text;
begin
  select actor.actor_kind, actor.actor_role
    into actor_kind_snapshot, actor_role_snapshot
  from scaler.actors actor
  where actor.actor_id = new.approver_actor_id;

  if actor_kind_snapshot is distinct from 'human'::scaler.actor_kind then
    raise exception 'only humans may cast ApprovalVote records'
      using errcode = '42501';
  end if;

  new.approver_actor_kind_snapshot := actor_kind_snapshot;
  new.approver_role := actor_role_snapshot;
  return new;
end;
$$;

create or replace function scaler.validate_effective_transition() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.operation_outcome = 'PASS' and not exists (
    select 1
    from scaler.approval_votes vote
    where vote.transition_id = new.transition_id
      and vote.outcome = 'approve'
      and vote.approver_actor_kind_snapshot = 'human'
  ) then
    raise exception 'effective governance transition requires a human approval vote';
  end if;
  return null;
end;
$$;

create or replace function scaler.governed_transition_approved(
  p_transition_id uuid,
  p_target_ref text,
  p_owner_actor_id uuid,
  p_required_actor_ids uuid[]
) returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from scaler.governance_transitions transition
    where transition.transition_id = p_transition_id
      and transition.target_ref = p_target_ref
      and transition.responsible_owner_actor_id = p_owner_actor_id
      and transition.operation_outcome = 'PASS'
      and transition.effective_at is not null
      and not exists (
        select 1
        from scaler.approval_votes rejected
        where rejected.transition_id = transition.transition_id
          and rejected.outcome = 'reject'
      )
      and not exists (
        select 1
        from unnest(p_required_actor_ids) required(actor_id)
        where not exists (
          select 1
          from scaler.approval_votes vote
          where vote.transition_id = transition.transition_id
            and vote.approver_actor_id = required.actor_id
            and vote.outcome = 'approve'
            and vote.approver_actor_kind_snapshot = 'human'
        )
      )
  )
$$;

create trigger actors_reject_mutation
before update or delete on scaler.actors
for each row execute function scaler.reject_mutation();

create trigger structure_promotion_error_scope_reject_mutation
before update or delete on scaler.structure_promotion_error_scope
for each row execute function scaler.reject_mutation();

create index approval_votes_approver_actor_idx
on scaler.approval_votes (approver_actor_id);
create index claim_revisions_created_by_actor_idx
on scaler.claim_revisions (created_by_actor_id);
create index claim_revisions_supersedes_idx
on scaler.claim_revisions (supersedes_claim_revision_id);
create index relationship_assertions_supersedes_idx
on scaler.relationship_assertions (supersedes_relationship_assertion_id);
create index plan_option_revisions_created_by_actor_idx
on scaler.plan_option_revisions (created_by_actor_id);
create index plan_option_revisions_supersedes_idx
on scaler.plan_option_revisions (supersedes_option_revision_id);
create index structure_promotion_error_scope_error_idx
on scaler.structure_promotion_error_scope (critical_error_id);

comment on column scaler.approval_votes.approver_actor_kind_snapshot is
  'Immutable actor-kind fact captured when the vote is inserted; authorization never depends only on the current Actors row.';

comment on trigger actors_reject_mutation on scaler.actors is
  'Application-level accident prevention. A PostgreSQL schema owner can disable triggers and remains inside the documented trust boundary.';

alter table scaler.claim_revisions
  add column approved_transition_id uuid unique
    references scaler.governance_transitions (transition_id);
alter table scaler.relationship_assertions
  add column approved_transition_id uuid unique
    references scaler.governance_transitions (transition_id);
alter table scaler.plan_option_revisions
  add column approved_transition_id uuid unique
    references scaler.governance_transitions (transition_id);

alter table scaler.claim_revisions
  add constraint claim_revisions_approved_transition_shape check (
    (governance_status = 'approved' and approved_transition_id is not null)
    or (governance_status <> 'approved' and approved_transition_id is null)
  ) not valid;
alter table scaler.relationship_assertions
  add constraint relationship_assertions_approved_transition_shape check (
    (governance_status = 'approved' and approved_transition_id is not null)
    or (governance_status <> 'approved' and approved_transition_id is null)
  ) not valid;
alter table scaler.plan_option_revisions
  add constraint plan_option_revisions_approved_transition_shape check (
    (governance_status = 'approved' and approved_transition_id is not null)
    or (governance_status <> 'approved' and approved_transition_id is null)
  ) not valid;

alter table scaler.claim_revisions
  validate constraint claim_revisions_approved_transition_shape;
alter table scaler.relationship_assertions
  validate constraint relationship_assertions_approved_transition_shape;
alter table scaler.plan_option_revisions
  validate constraint plan_option_revisions_approved_transition_shape;

create function scaler.knowledge_transition_approved(
  p_transition_id uuid,
  p_target_ref text
) returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from scaler.governance_transitions transition
    join scaler.actors owner
      on owner.actor_id = transition.responsible_owner_actor_id
    where transition.transition_id = p_transition_id
      and transition.target_ref = p_target_ref
      and transition.from_status in ('candidate', 'proposed')
      and transition.to_status = 'approved'
      and owner.actor_kind = 'human'
      and owner.actor_role in ('ceo', 'cto')
      and scaler.governed_transition_approved(
        transition.transition_id,
        p_target_ref,
        transition.responsible_owner_actor_id,
        array[
          '00000000-0000-0000-0000-000000000001'::uuid,
          '00000000-0000-0000-0000-000000000002'::uuid
        ]
      )
  )
$$;

create function scaler.validate_approved_knowledge_binding() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  transition_id uuid;
  target_ref text;
begin
  transition_id := nullif(to_jsonb(new) ->> 'approved_transition_id', '')::uuid;
  target_ref := case tg_table_name
    when 'claim_revisions' then
      'ClaimRevision:' || (to_jsonb(new) ->> 'claim_revision_id')
    when 'relationship_assertions' then
      'RelationshipAssertion:' || (to_jsonb(new) ->> 'relationship_assertion_id')
    when 'plan_option_revisions' then
      'PlanOptionRevision:' || (to_jsonb(new) ->> 'option_revision_id')
  end;

  if (to_jsonb(new) ->> 'governance_status') = 'approved' then
    if transition_id is null
       or not scaler.knowledge_transition_approved(transition_id, target_ref) then
      raise exception 'approved knowledge requires an exact CEO and CTO approved GovernanceTransition for %', target_ref
        using errcode = '42501';
    end if;
  elsif transition_id is not null then
    raise exception 'approved_transition_id is reserved for approved knowledge'
      using errcode = '22000';
  end if;
  return new;
end;
$$;

create trigger claim_revisions_validate_approved_transition
before insert on scaler.claim_revisions
for each row execute function scaler.validate_approved_knowledge_binding();
create trigger relationship_assertions_validate_approved_transition
before insert on scaler.relationship_assertions
for each row execute function scaler.validate_approved_knowledge_binding();
create trigger plan_option_revisions_validate_approved_transition
before insert on scaler.plan_option_revisions
for each row execute function scaler.validate_approved_knowledge_binding();

create view scaler.approved_current_claim_revisions
with (security_invoker = true)
as
select current_revision.*
from (
  select distinct on (revision.claim_id) revision.*
  from scaler.claim_revisions revision
  order by revision.claim_id, revision.revision desc
) current_revision
where current_revision.governance_status = 'approved'
  and current_revision.approved_transition_id is not null;

create view scaler.approved_current_relationship_assertions
with (security_invoker = true)
as
select current_assertion.*
from (
  select distinct on (assertion.relationship_lineage_id) assertion.*
  from scaler.relationship_assertions assertion
  order by assertion.relationship_lineage_id, assertion.revision desc
) current_assertion
where current_assertion.governance_status = 'approved'
  and current_assertion.approved_transition_id is not null;

create view scaler.approved_current_plan_option_revisions
with (security_invoker = true)
as
select current_revision.*
from (
  select distinct on (revision.option_id) revision.*
  from scaler.plan_option_revisions revision
  order by revision.option_id, revision.revision desc
) current_revision
where current_revision.governance_status = 'approved'
  and current_revision.approved_transition_id is not null;

create table scaler.dreaming_target_boundaries (
  dreaming_target_boundary_id uuid primary key,
  target_ref text not null check (btrim(target_ref) <> ''),
  target_kind text not null check (target_kind = 'derived_candidate'),
  importance integer not null check (importance between 30 and 100),
  finance_scope boolean not null default false,
  security_scope boolean not null default false,
  source_revision_refs uuid[] not null check (cardinality(source_revision_refs) > 0),
  effective_at timestamptz not null,
  recorded_at timestamptz not null check (recorded_at >= effective_at),
  recorded_by_actor_id uuid not null references scaler.actors (actor_id),
  supersedes_boundary_id uuid unique
    references scaler.dreaming_target_boundaries (dreaming_target_boundary_id),
  rationale text not null check (btrim(rationale) <> ''),
  unique (target_ref, effective_at)
);

create index dreaming_target_boundaries_recorder_idx
on scaler.dreaming_target_boundaries (recorded_by_actor_id);

create function scaler.validate_dreaming_target_boundary() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  prior scaler.dreaming_target_boundaries%rowtype;
begin
  if new.recorded_by_actor_id <> '00000000-0000-0000-0000-000000000003'::uuid
     or not exists (
       select 1
       from scaler.actors actor
       where actor.actor_id = new.recorded_by_actor_id
         and actor.actor_kind = 'human'
         and actor.actor_role = 'security_lead'
     ) then
    raise exception 'Dreaming target boundaries require the human security lead'
      using errcode = '42501';
  end if;

  if (select count(distinct revision_id)
      from unnest(new.source_revision_refs) revision_id
      join scaler.source_revisions revision
        on revision.source_revision_id = revision_id)
     <> cardinality(new.source_revision_refs) then
    raise exception 'Dreaming target boundary SourceRevision references must be unique and resolve'
      using errcode = '23503';
  end if;

  select * into prior
  from scaler.dreaming_target_boundaries boundary
  where boundary.target_ref = new.target_ref
  order by boundary.effective_at desc, boundary.dreaming_target_boundary_id desc
  limit 1;

  if prior.dreaming_target_boundary_id is null then
    if new.supersedes_boundary_id is not null then
      raise exception 'first Dreaming target boundary cannot supersede another boundary'
        using errcode = '22000';
    end if;
  elsif new.supersedes_boundary_id is distinct from prior.dreaming_target_boundary_id
        or new.effective_at <= prior.effective_at then
    raise exception 'Dreaming target boundary must supersede the latest boundary with increasing effective_at'
      using errcode = '55000';
  end if;
  return new;
end;
$$;

create or replace function scaler.validate_dreaming_proposed_action() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  run scaler.dreaming_runtime_runs%rowtype;
  boundary scaler.dreaming_target_boundaries%rowtype;
  derived_confidentiality boolean;
  derived_legal boolean;
  derived_edit_restriction boolean;
  derived_eligible boolean;
begin
  select * into strict run
  from scaler.dreaming_runtime_runs
  where dreaming_runtime_run_id = new.dreaming_runtime_run_id;

  select * into boundary
  from scaler.dreaming_target_boundaries candidate
  where candidate.target_ref = new.target_ref
    and candidate.effective_at <= new.proposed_at
  order by candidate.effective_at desc, candidate.dreaming_target_boundary_id desc
  limit 1;

  if boundary.dreaming_target_boundary_id is null then
    raise exception 'Dreaming proposal target has no authoritative target boundary'
      using errcode = '55000';
  end if;

  derived_confidentiality :=
    exists (
      select 1 from scaler.risk_flags flag
      where flag.target_ref = new.target_ref
        and flag.risk_flag_type = 'confidentiality'
        and flag.activated_at <= new.proposed_at
        and (flag.deactivated_at is null or new.proposed_at < flag.deactivated_at)
    ) or exists (
      select 1 from scaler.evaluate_risk_inheritance(new.proposed_at) inherited
      where inherited.target_ref = new.target_ref
        and inherited.risk_flag_type = 'confidentiality'
    );

  derived_edit_restriction :=
    exists (
      select 1 from scaler.risk_flags flag
      where flag.target_ref = new.target_ref
        and flag.risk_flag_type = 'edit_restriction'
        and flag.activated_at <= new.proposed_at
        and (flag.deactivated_at is null or new.proposed_at < flag.deactivated_at)
    ) or exists (
      select 1 from scaler.evaluate_risk_inheritance(new.proposed_at) inherited
      where inherited.target_ref = new.target_ref
        and inherited.risk_flag_type = 'edit_restriction'
    );

  derived_legal :=
    exists (
      select 1 from scaler.risk_flags flag
      where flag.target_ref = new.target_ref
        and flag.risk_flag_type = 'legal'
        and flag.activated_at <= new.proposed_at
        and (flag.deactivated_at is null or new.proposed_at < flag.deactivated_at)
    ) or exists (
      select 1 from scaler.review_requirements requirement
      where requirement.target_ref = new.target_ref
        and requirement.activated_at <= new.proposed_at
        and (requirement.deactivated_at is null or new.proposed_at < requirement.deactivated_at)
    ) or exists (
      select 1 from scaler.evaluate_legal_review_requirements(new.proposed_at) inherited
      where inherited.target_ref = new.target_ref
    );

  if new.target_kind is distinct from boundary.target_kind
     or new.importance is distinct from boundary.importance
     or new.finance_scope is distinct from boundary.finance_scope
     or new.security_scope is distinct from boundary.security_scope
     or new.confidentiality_active is distinct from derived_confidentiality
     or new.legal_risk_active is distinct from derived_legal
     or new.edit_restriction_active is distinct from derived_edit_restriction then
    raise exception 'Dreaming proposal metadata differs from the authoritative target boundary or risk ledger'
      using errcode = '22000';
  end if;

  derived_eligible :=
    boundary.target_kind = 'derived_candidate'
    and boundary.importance between 30 and 69
    and not derived_confidentiality
    and not derived_legal
    and not derived_edit_restriction
    and not boundary.finance_scope
    and not boundary.security_scope;

  if new.independently_eligible <> derived_eligible then
    raise exception 'Dreaming eligibility must be independently derivable from authoritative target controls'
      using errcode = '22000';
  end if;

  if run.stage = 'shadow' then
    if new.applied_to_candidate
       or new.operation_outcome <> (case
         when derived_eligible then 'HOLD'::scaler.operation_outcome
         else 'BLOCK'::scaler.operation_outcome
       end) then
      raise exception 'shadow Dreaming may record HOLD/BLOCK proposals but cannot write candidates'
        using errcode = '55000';
    end if;
  elsif run.stage = 'candidate_write' then
    if (new.applied_to_candidate and (not derived_eligible or new.operation_outcome <> 'REPAIR'))
       or (not new.applied_to_candidate and new.operation_outcome <> 'BLOCK') then
      raise exception 'D1 candidate-write permits only independently eligible candidate repairs'
        using errcode = '55000';
    end if;
  end if;
  return new;
end;
$$;

create trigger dreaming_target_boundaries_validate
before insert on scaler.dreaming_target_boundaries
for each row execute function scaler.validate_dreaming_target_boundary();
create trigger dreaming_target_boundaries_authenticated_actor_validate
before insert on scaler.dreaming_target_boundaries
for each row execute function scaler.validate_authenticated_actor_write('recorded_by_actor_id');
create trigger dreaming_target_boundaries_reject_mutation
before update or delete on scaler.dreaming_target_boundaries
for each row execute function scaler.reject_mutation();

create table scaler.ledger_witness_anchors (
  ledger_witness_anchor_id uuid primary key,
  ledger_hash text not null check (ledger_hash ~ '^[0-9a-f]{64}$'),
  manifest_hash text not null check (manifest_hash ~ '^[0-9a-f]{64}$'),
  external_provider text not null check (
    btrim(external_provider) <> ''
    and lower(external_provider) not in ('scaler', 'acceptance', 'fixture')
  ),
  external_witness_ref text not null unique check (btrim(external_witness_ref) <> ''),
  external_receipt_hash text not null unique check (external_receipt_hash ~ '^[0-9a-f]{64}$'),
  witnessed_at timestamptz not null,
  governance_transition_id uuid not null unique
    references scaler.governance_transitions (transition_id),
  recorded_by_actor_id uuid not null references scaler.actors (actor_id),
  recorded_at timestamptz not null check (recorded_at >= witnessed_at),
  rationale text not null check (btrim(rationale) <> '')
);

create index ledger_witness_anchors_recorder_idx
on scaler.ledger_witness_anchors (recorded_by_actor_id);

create function scaler.ledger_witness_anchor_payload_hash(
  p_ledger_witness_anchor_id uuid,
  p_ledger_hash text,
  p_manifest_hash text,
  p_external_provider text,
  p_external_witness_ref text,
  p_external_receipt_hash text,
  p_witnessed_at timestamptz,
  p_governance_transition_id uuid,
  p_recorded_by_actor_id uuid,
  p_recorded_at timestamptz,
  p_rationale text
) returns text
language sql
immutable
strict
set search_path = ''
as $$
  select encode(extensions.digest(convert_to(jsonb_build_object(
    'ledger_witness_anchor_id', p_ledger_witness_anchor_id,
    'ledger_hash', p_ledger_hash,
    'manifest_hash', p_manifest_hash,
    'external_provider', p_external_provider,
    'external_witness_ref', p_external_witness_ref,
    'external_receipt_hash', p_external_receipt_hash,
    'witnessed_at_utc_binary', encode(pg_catalog.timestamptz_send(p_witnessed_at), 'hex'),
    'governance_transition_id', p_governance_transition_id,
    'recorded_by_actor_id', p_recorded_by_actor_id,
    'recorded_at_utc_binary', encode(pg_catalog.timestamptz_send(p_recorded_at), 'hex'),
    'rationale', p_rationale
  )::text, 'UTF8'), 'sha256'), 'hex')
$$;

create function scaler.ledger_witness_anchor_target_ref(
  p_ledger_witness_anchor_id uuid,
  p_ledger_hash text,
  p_manifest_hash text,
  p_external_provider text,
  p_external_witness_ref text,
  p_external_receipt_hash text,
  p_witnessed_at timestamptz,
  p_governance_transition_id uuid,
  p_recorded_by_actor_id uuid,
  p_recorded_at timestamptz,
  p_rationale text
) returns text
language sql
immutable
strict
set search_path = ''
as $$
  select 'LedgerWitnessAnchor:' || p_ledger_witness_anchor_id::text || ':sha256:' ||
    scaler.ledger_witness_anchor_payload_hash(
      p_ledger_witness_anchor_id, p_ledger_hash, p_manifest_hash,
      p_external_provider, p_external_witness_ref, p_external_receipt_hash,
      p_witnessed_at, p_governance_transition_id, p_recorded_by_actor_id,
      p_recorded_at, p_rationale
    )
$$;

create function scaler.validate_ledger_witness_anchor() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  approval_target_ref text;
begin
  if new.recorded_by_actor_id <> '00000000-0000-0000-0000-000000000003'::uuid then
    raise exception 'ledger witness anchors require security-lead ownership'
      using errcode = '42501';
  end if;

  if new.ledger_hash <> scaler.canonical_ledger_hash()
     or new.manifest_hash <> scaler.canonical_manifest_hash() then
    raise exception 'ledger witness anchor hashes differ from the current canonical ledger state'
      using errcode = '22000';
  end if;

  approval_target_ref := scaler.ledger_witness_anchor_target_ref(
    new.ledger_witness_anchor_id, new.ledger_hash, new.manifest_hash,
    new.external_provider, new.external_witness_ref, new.external_receipt_hash,
    new.witnessed_at, new.governance_transition_id, new.recorded_by_actor_id,
    new.recorded_at, new.rationale
  );

  if not scaler.governed_transition_approved(
    new.governance_transition_id,
    approval_target_ref,
    '00000000-0000-0000-0000-000000000003'::uuid,
    array[
      '00000000-0000-0000-0000-000000000001'::uuid,
      '00000000-0000-0000-0000-000000000002'::uuid,
      '00000000-0000-0000-0000-000000000003'::uuid
    ]
  ) then
    raise exception 'ledger witness anchor requires CEO, CTO, and security approval of its complete payload'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create trigger ledger_witness_anchors_validate
before insert on scaler.ledger_witness_anchors
for each row execute function scaler.validate_ledger_witness_anchor();
create trigger ledger_witness_anchors_authenticated_actor_validate
before insert on scaler.ledger_witness_anchors
for each row execute function scaler.validate_authenticated_actor_write('recorded_by_actor_id');
create trigger ledger_witness_anchors_reject_mutation
before update or delete on scaler.ledger_witness_anchors
for each row execute function scaler.reject_mutation();

insert into scaler.export_relation_registry (
  relation_name, relation_scope, primary_key_columns, rationale
) values
  ('approved_current_claim_revisions', 'projection', '{}'::text[],
   'Default current approved ClaimRevision projection for future MCP and UI consumers.'),
  ('approved_current_relationship_assertions', 'projection', '{}'::text[],
   'Default current approved RelationshipAssertion projection for future MCP and UI consumers.'),
  ('approved_current_plan_option_revisions', 'projection', '{}'::text[],
   'Default current approved PlanOptionRevision projection for future MCP and UI consumers.'),
  ('dreaming_target_boundaries', 'authoritative', array['dreaming_target_boundary_id'],
   'Security-recorded, source-grounded target controls used to derive Dreaming eligibility.'),
  ('ledger_witness_anchors', 'authoritative', array['ledger_witness_anchor_id'],
   'Externally witnessed canonical ledger hashes approved by CEO, CTO, and security.');

do $$
declare
  relation_name text;
begin
  for relation_name in
    select relation.relname
    from pg_class relation
    join pg_namespace namespace on namespace.oid = relation.relnamespace
    where namespace.nspname = 'scaler'
      and relation.relkind in ('r', 'p')
  loop
    execute format('alter table scaler.%I enable row level security', relation_name);
  end loop;
end;
$$;

alter view scaler.ac02_approval_mcp_fixture_registry set (security_invoker = true);
alter view scaler.ac02_fixture_registry set (security_invoker = true);
alter view scaler.claim_revision_history set (security_invoker = true);
alter view scaler.relationship_assertion_history set (security_invoker = true);
alter view scaler.plan_option_revision_history set (security_invoker = true);
alter view scaler.evaluation_session_unblinding set (security_invoker = true);
alter view scaler.ac05_grounded_projection_outcomes set (security_invoker = true);
alter view scaler.current_evidence_records set (security_invoker = true);

revoke all on all tables in schema scaler from public;
revoke all on all sequences in schema scaler from public;
revoke all on all functions in schema scaler from public;

do $$
declare
  role_name text;
begin
  foreach role_name in array array['anon', 'authenticated', 'service_role'] loop
    if exists (select 1 from pg_roles where rolname = role_name) then
      execute format('revoke all on all tables in schema scaler from %I', role_name);
      execute format('revoke all on all sequences in schema scaler from %I', role_name);
      execute format('revoke all on all functions in schema scaler from %I', role_name);
    end if;
  end loop;
end;
$$;

select scaler.validate_export_relation_registry();

comment on table scaler.dreaming_target_boundaries is
  'Append-only target metadata recorded by security. Dreaming actions must match this boundary and the current risk inheritance ledger.';
comment on table scaler.ledger_witness_anchors is
  'Off-database witness receipts for canonical ledger state. The external receipt, not the database trigger, detects schema-owner tampering.';
comment on view scaler.approved_current_claim_revisions is
  'Rebuildable approved-current default projection; candidate, rejected, deferred, and superseded rows are excluded.';
