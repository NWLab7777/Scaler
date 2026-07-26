set search_path = scaler, public, extensions;

insert into scaler.actors (
  actor_id, actor_kind, display_name, actor_role, human_sponsor_actor_id
)
select
  '00000000-0000-0000-0000-000000000101',
  'agent',
  'Vernier Notion Collector',
  'notion_collector',
  '00000000-0000-0000-0000-000000000002'
where exists (
  select 1 from scaler.actors
  where actor_id = '00000000-0000-0000-0000-000000000002'
);

create table scaler.notion_ingestion_access_decisions (
  notion_ingestion_access_decision_id uuid primary key,
  requested_locator text not null,
  requested_operation scaler.notion_connector_operation not null
    check (requested_operation in ('read_database', 'read_page', 'query_database', 'read_block')),
  decision scaler.notion_authorization_outcome not null check (decision = 'ALLOW'),
  reason_codes text[] not null check (cardinality(reason_codes) > 0),
  evaluated_at timestamptz not null,
  evaluated_before_ingestion boolean not null
    check (evaluated_before_ingestion),
  ingestion_run_id uuid unique references scaler.ingestion_runs (ingestion_run_id),
  unique (requested_locator, evaluated_at)
);

create table scaler.runtime_query_executions (
  runtime_query_execution_id uuid primary key,
  request_id uuid not null unique,
  actor_id uuid not null references scaler.actors (actor_id),
  auth_user_id uuid not null,
  capability_grant_id uuid not null references scaler.capability_grants (capability_grant_id),
  resource_scope jsonb not null check (resource_scope = '{"scope":"approved_current"}'::jsonb),
  query_hash text not null check (query_hash ~ '^[0-9a-f]{64}$'),
  result_hash text not null check (result_hash ~ '^[0-9a-f]{64}$'),
  returned_row_count integer not null check (returned_row_count >= 0),
  executed_at timestamptz not null
);

create index notion_ingestion_decisions_run_idx
on scaler.notion_ingestion_access_decisions (ingestion_run_id);

create index runtime_query_executions_actor_time_idx
on scaler.runtime_query_executions (actor_id, executed_at desc);

insert into scaler.export_relation_registry (
  relation_name, relation_scope, primary_key_columns, rationale
) values
  ('notion_ingestion_access_decisions', 'authoritative',
   array['notion_ingestion_access_decision_id'],
   'Observed read-only Notion authorization decisions bound to actual ingestion runs.'),
  ('runtime_query_executions', 'authoritative',
   array['runtime_query_execution_id'],
   'Authenticated approved-current runtime queries with immutable request and result hashes.');

create function scaler.current_request_role() returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  role_text text;
  claims_text text;
begin
  role_text := nullif(current_setting('request.jwt.claim.role', true), '');
  if role_text is null then
    claims_text := nullif(current_setting('request.jwt.claims', true), '');
    if claims_text is not null then
      role_text := claims_text::jsonb ->> 'role';
    end if;
  end if;
  return role_text;
exception
  when invalid_text_representation or invalid_parameter_value then
    return null;
end;
$$;

create function scaler.current_bound_actor() returns table (
  actor_id uuid,
  auth_user_id uuid,
  display_name text,
  actor_role text
)
language sql
stable
security definer
set search_path = ''
as $$
  select actor.actor_id, binding.auth_user_id, actor.display_name, actor.actor_role
  from scaler.actor_auth_bindings binding
  join scaler.actors actor using (actor_id)
  where binding.auth_user_id = scaler.current_request_auth_subject()
    and binding.identity_source = 'supabase_auth'
    and statement_timestamp() >= binding.valid_from
    and statement_timestamp() < binding.valid_until
    and actor.actor_kind = 'human'
  order by binding.valid_from desc
  limit 1
$$;

create function scaler.runtime_capability_grant(
  p_actor_id uuid,
  p_capability scaler.mcp_capability,
  p_resource_scope jsonb,
  p_evaluated_at timestamptz
) returns table (
  capability_grant_id uuid,
  policy_version_id uuid
)
language sql
stable
security definer
set search_path = ''
as $$
  select grant_row.capability_grant_id, grant_row.policy_version_id
  from scaler.capability_grants grant_row
  join scaler.governance_transitions transition
    on transition.transition_id = grant_row.granted_by_transition_id
  join scaler.actors owner on owner.actor_id = transition.responsible_owner_actor_id
  where grant_row.actor_id = p_actor_id
    and grant_row.mcp_capability = p_capability
    and grant_row.resource_scope = p_resource_scope
    and grant_row.status = 'active'
    and p_evaluated_at >= grant_row.valid_from
    and p_evaluated_at < grant_row.valid_to
    and transition.target_ref = 'CapabilityGrant:' || grant_row.capability_grant_id::text
    and transition.to_status = 'approved'
    and transition.operation_outcome = 'PASS'
    and transition.effective_at is not null
    and not exists (
      select 1 from scaler.approval_votes rejected
      where rejected.transition_id = transition.transition_id
        and rejected.outcome = 'reject'
    )
    and exists (
      select 1 from scaler.approval_votes representative
      where representative.transition_id = transition.transition_id
        and representative.approver_actor_id in (
          '00000000-0000-0000-0000-000000000001'::uuid,
          '00000000-0000-0000-0000-000000000002'::uuid
        )
        and representative.outcome = 'approve'
        and representative.approver_actor_kind_snapshot = 'human'
    )
    and (
      owner.actor_role not in ('ceo', 'cto')
      or exists (
        select 1 from scaler.approval_votes cross_representative
        join scaler.actors cross_actor
          on cross_actor.actor_id = cross_representative.approver_actor_id
        where cross_representative.transition_id = transition.transition_id
          and cross_representative.outcome = 'approve'
          and cross_representative.approver_actor_kind_snapshot = 'human'
          and cross_actor.actor_role in ('ceo', 'cto')
          and cross_actor.actor_id <> transition.responsible_owner_actor_id
      )
    )
  order by grant_row.valid_from desc, grant_row.capability_grant_id desc
  limit 1
$$;

create function scaler.validate_runtime_query_execution() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.auth_user_id <> scaler.current_request_auth_subject()
     or not exists (
       select 1 from scaler.actor_auth_bindings binding
       where binding.actor_id = new.actor_id
         and binding.auth_user_id = new.auth_user_id
         and binding.identity_source = 'supabase_auth'
         and new.executed_at >= binding.valid_from
         and new.executed_at < binding.valid_until
     )
     or not exists (
       select 1
       from scaler.runtime_capability_grant(
         new.actor_id, 'query', new.resource_scope, new.executed_at
       ) grant_row
       where grant_row.capability_grant_id = new.capability_grant_id
     ) then
    raise exception 'runtime query requires the authenticated actor and an active governed query grant'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create function public.scaler_whoami() returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  actor_row record;
begin
  select * into actor_row from scaler.current_bound_actor();
  if actor_row.actor_id is null then
    raise exception 'authenticated Supabase user is not bound to a Scaler human actor'
      using errcode = '42501';
  end if;
  return jsonb_build_object(
    'actor_id', actor_row.actor_id,
    'display_name', actor_row.display_name,
    'actor_role', actor_row.actor_role
  );
end;
$$;

create function public.scaler_query_approved(
  p_query text default '',
  p_limit integer default 20
) returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  actor_row record;
  grant_row record;
  requested_at timestamptz := statement_timestamp();
  normalized_query text := btrim(coalesce(p_query, ''));
  bounded_limit integer := least(greatest(coalesce(p_limit, 20), 1), 50);
  scope jsonb := '{"scope":"approved_current"}'::jsonb;
  result jsonb;
  result_count integer;
  request_id uuid := extensions.gen_random_uuid();
begin
  select * into actor_row from scaler.current_bound_actor();
  if actor_row.actor_id is null then
    raise exception 'authenticated Supabase user is not bound to a Scaler human actor'
      using errcode = '42501';
  end if;

  select * into grant_row
  from scaler.runtime_capability_grant(
    actor_row.actor_id, 'query', scope, requested_at
  );
  if grant_row.capability_grant_id is null then
    raise exception 'no active governed query grant for approved-current knowledge'
      using errcode = '42501';
  end if;

  with claim_rows as (
    select jsonb_build_object(
      'kind', 'claim_revision',
      'claim_revision_id', revision.claim_revision_id,
      'claim_id', revision.claim_id,
      'content', revision.content,
      'epistemic_status', revision.epistemic_status,
      'source_revision_refs', revision.source_revision_refs,
      'source_span_refs', revision.source_span_refs,
      'valid_from', revision.valid_from
    ) as item
    from scaler.approved_current_claim_revisions revision
    join scaler.claims claim using (claim_id)
    where normalized_query = ''
       or claim.subject_ref ilike '%' || normalized_query || '%'
       or claim.predicate ilike '%' || normalized_query || '%'
       or revision.content::text ilike '%' || normalized_query || '%'
    order by revision.valid_from desc, revision.claim_revision_id
    limit bounded_limit
  ), relationship_rows as (
    select jsonb_build_object(
      'kind', 'relationship_assertion',
      'relationship_assertion_id', assertion.relationship_assertion_id,
      'from_ref', assertion.from_ref,
      'predicate', assertion.predicate,
      'to_ref', assertion.to_ref,
      'epistemic_status', assertion.epistemic_status,
      'source_revision_refs', assertion.source_revision_refs,
      'source_span_refs', assertion.source_span_refs,
      'valid_from', assertion.valid_from
    ) as item
    from scaler.approved_current_relationship_assertions assertion
    where normalized_query = ''
       or assertion.from_ref ilike '%' || normalized_query || '%'
       or assertion.predicate ilike '%' || normalized_query || '%'
       or assertion.to_ref ilike '%' || normalized_query || '%'
    order by assertion.valid_from desc, assertion.relationship_assertion_id
    limit bounded_limit
  ), plan_rows as (
    select jsonb_build_object(
      'kind', 'plan_option_revision',
      'option_revision_id', revision.option_revision_id,
      'option_id', revision.option_id,
      'thesis', revision.thesis,
      'process', revision.process,
      'expected_outcomes', revision.expected_outcomes,
      'evidence_refs', revision.evidence_refs,
      'epistemic_status', revision.epistemic_status,
      'valid_from', revision.valid_from
    ) as item
    from scaler.approved_current_plan_option_revisions revision
    where normalized_query = ''
       or revision.thesis ilike '%' || normalized_query || '%'
       or revision.process::text ilike '%' || normalized_query || '%'
       or revision.expected_outcomes::text ilike '%' || normalized_query || '%'
    order by revision.valid_from desc, revision.option_revision_id
    limit bounded_limit
  )
  select jsonb_build_object(
    'scope', 'approved_current',
    'claims', (select coalesce(jsonb_agg(item), '[]'::jsonb) from claim_rows),
    'relationships', (select coalesce(jsonb_agg(item), '[]'::jsonb) from relationship_rows),
    'plans', (select coalesce(jsonb_agg(item), '[]'::jsonb) from plan_rows)
  ) into result;

  result_count := jsonb_array_length(result -> 'claims')
    + jsonb_array_length(result -> 'relationships')
    + jsonb_array_length(result -> 'plans');

  insert into scaler.runtime_query_executions (
    runtime_query_execution_id, request_id, actor_id, auth_user_id,
    capability_grant_id, resource_scope, query_hash, result_hash,
    returned_row_count, executed_at
  ) values (
    extensions.gen_random_uuid(), request_id, actor_row.actor_id, actor_row.auth_user_id,
    grant_row.capability_grant_id, scope,
    encode(extensions.digest(convert_to(normalized_query, 'UTF8'), 'sha256'), 'hex'),
    encode(extensions.digest(convert_to(result::text, 'UTF8'), 'sha256'), 'hex'),
    result_count, requested_at
  );

  return result || jsonb_build_object('request_id', request_id, 'returned_row_count', result_count);
end;
$$;

create function public.scaler_ingest_notion_page(
  p_data_source_id uuid,
  p_page_id uuid,
  p_content_hash text,
  p_byte_length bigint,
  p_storage_object_path text,
  p_observed_at timestamptz,
  p_captured_at timestamptz
) returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  teamspace_id constant uuid := '33a8d020-f54e-81af-8915-0042aabd4a29';
  root_database_id constant uuid := '3768d020-f54e-8067-940a-c6a23ea933a1';
  collector_actor_id constant uuid := '00000000-0000-0000-0000-000000000101';
  allowed_data_source_ids constant uuid[] := array[
    '3768d020-f54e-80b2-bb6d-000bcf0ec06f'::uuid,
    '3778d020-f54e-8011-a224-000be7c7d4db'::uuid,
    '3a28d020-f54e-8038-8a44-000b7d4758e8'::uuid
  ];
  locator text;
  expected_path text;
  auth_result record;
  artifact_id uuid;
  source_id uuid;
  revision_id uuid;
  run_id uuid;
  decision_id uuid := extensions.gen_random_uuid();
  storage_object_exists boolean;
begin
  if scaler.current_request_role() <> 'service_role' then
    raise exception 'Notion ingestion requires the controlled service role'
      using errcode = '42501';
  end if;
  if p_data_source_id <> all(allowed_data_source_ids) then
    raise exception 'Notion data source is outside the AI Security Database allowlist'
      using errcode = '42501';
  end if;
  if p_content_hash !~ '^[0-9a-f]{64}$'
     or p_byte_length <= 0
     or p_observed_at > p_captured_at then
    raise exception 'invalid immutable Notion payload metadata'
      using errcode = '22000';
  end if;

  locator := 'notion://' || teamspace_id::text || '/' || root_database_id::text
    || '/' || p_data_source_id::text || '/' || p_page_id::text;
  expected_path := 'notion/' || root_database_id::text || '/'
    || p_page_id::text || '/' || p_content_hash || '.json';
  if p_storage_object_path <> expected_path then
    raise exception 'Notion Storage path must be content-addressed inside the AI Security root'
      using errcode = '22000';
  end if;

  select * into strict auth_result
  from scaler.notion_authorize('read_page', locator);
  if auth_result.decision <> 'ALLOW' then
    raise exception 'Notion locator is outside the AI Security Database root'
      using errcode = '42501';
  end if;

  if to_regclass('storage.objects') is null then
    raise exception 'Supabase Storage metadata is unavailable'
      using errcode = '55000';
  end if;
  execute
    'select exists (select 1 from storage.objects where bucket_id = $1 and name = $2)'
    into storage_object_exists
    using 'knowledge-artifacts-private', p_storage_object_path;
  if not storage_object_exists then
    raise exception 'immutable Notion payload must exist in private Storage before ledger ingestion'
      using errcode = '23503';
  end if;

  select revision.source_revision_id, revision.ingestion_run_id
    into revision_id, run_id
  from scaler.sources source
  join scaler.source_revisions revision using (source_id)
  where source.source_system = 'notion'
    and source.original_locator = locator
    and revision.content_hash = p_content_hash;
  if revision_id is not null then
    return jsonb_build_object(
      'status', 'duplicate', 'source_revision_id', revision_id,
      'ingestion_run_id', run_id, 'locator', locator
    );
  end if;

  select artifact.artifact_object_id into artifact_id
  from scaler.artifact_objects artifact
  where artifact.sha256 = p_content_hash;
  if artifact_id is null then
    artifact_id := extensions.gen_random_uuid();
    insert into scaler.artifact_objects (
      artifact_object_id, artifact_kind, sha256, content_address, byte_length,
      media_type, artifact_schema_version, storage_bucket_ref, created_at
    ) values (
      artifact_id, 'notion_page_snapshot', p_content_hash,
      'sha256/' || p_content_hash, p_byte_length, 'application/json',
      'notion-page-snapshot-v1', 'knowledge-artifacts-private', p_captured_at
    );
  end if;

  insert into scaler.sources (
    source_id, source_system, original_locator, authority_class, read_write_direction
  ) values (
    extensions.gen_random_uuid(), 'notion', locator,
    'external_operational_source', 'read_only'
  )
  on conflict (source_system, original_locator) do nothing;

  select source.source_id into strict source_id
  from scaler.sources source
  where source.source_system = 'notion' and source.original_locator = locator;

  run_id := extensions.gen_random_uuid();
  insert into scaler.ingestion_runs (
    ingestion_run_id, connector, started_at, completed_at, initiated_by_actor_id,
    read_count, write_count, status
  ) values (
    run_id, 'notion', p_captured_at, p_captured_at, collector_actor_id,
    1, 0, 'succeeded'
  );

  revision_id := extensions.gen_random_uuid();
  insert into scaler.source_revisions (
    source_revision_id, source_id, ingestion_run_id, original_locator_snapshot,
    captured_at, observed_at, content_hash, immutable_payload_artifact_id
  ) values (
    revision_id, source_id, run_id, locator, p_captured_at, p_observed_at,
    p_content_hash, artifact_id
  );

  insert into scaler.source_spans (
    source_span_id, source_revision_id, locator_type,
    start_locator, end_locator, excerpt_hash
  ) values (
    extensions.gen_random_uuid(), revision_id, 'utf8_byte_offset',
    0, p_byte_length::integer, p_content_hash
  );

  insert into scaler.notion_ingestion_access_decisions (
    notion_ingestion_access_decision_id, requested_locator, requested_operation,
    decision, reason_codes, evaluated_at, evaluated_before_ingestion,
    ingestion_run_id
  ) values (
    decision_id, locator, 'read_page', auth_result.decision,
    auth_result.reason_codes, p_captured_at, true, run_id
  );

  return jsonb_build_object(
    'status', 'ingested', 'source_revision_id', revision_id,
    'ingestion_run_id', run_id, 'locator', locator
  );
end;
$$;

create trigger notion_ingestion_access_decisions_reject_mutation
before update or delete on scaler.notion_ingestion_access_decisions
for each row execute function scaler.reject_mutation();

create trigger runtime_query_executions_validate
before insert on scaler.runtime_query_executions
for each row execute function scaler.validate_runtime_query_execution();

create trigger runtime_query_executions_reject_mutation
before update or delete on scaler.runtime_query_executions
for each row execute function scaler.reject_mutation();

alter table scaler.notion_ingestion_access_decisions enable row level security;
alter table scaler.runtime_query_executions enable row level security;

revoke all on scaler.notion_ingestion_access_decisions from public;
revoke all on scaler.runtime_query_executions from public;
revoke all on function scaler.current_request_role() from public;
revoke all on function scaler.current_bound_actor() from public;
revoke all on function scaler.runtime_capability_grant(uuid, scaler.mcp_capability, jsonb, timestamptz) from public;
revoke all on function scaler.validate_runtime_query_execution() from public;
revoke all on function public.scaler_whoami() from public;
revoke all on function public.scaler_query_approved(text, integer) from public;
revoke all on function public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz) from public;

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    grant execute on function public.scaler_whoami() to authenticated;
    grant execute on function public.scaler_query_approved(text, integer) to authenticated;
  end if;
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function public.scaler_ingest_notion_page(
      uuid, uuid, text, bigint, text, timestamptz, timestamptz
    ) to service_role;
  end if;
end;
$$;

comment on function public.scaler_query_approved(text, integer) is
  'Authenticated, governed, append-only-audited read of approved-current knowledge only.';
comment on function public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz) is
  'Service-only ingestion of immutable Notion page snapshots from the three data sources under the AI Security Database root.';
