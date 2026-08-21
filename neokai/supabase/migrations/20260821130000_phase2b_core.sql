create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create extension if not exists btree_gist with schema extensions;

create schema neokai;
revoke all on schema neokai from public;

create type neokai.actor_kind as enum (
  'human',
  'ai_agent',
  'service'
);

create type neokai.epistemic_status as enum (
  'unknown',
  'observed',
  'inferred',
  'proposed',
  'validated',
  'disputed'
);

create type neokai.governance_status as enum (
  'candidate',
  'proposed',
  'approved',
  'rejected',
  'deferred',
  'superseded',
  'retracted'
);

create type neokai.run_event as enum (
  'started',
  'checkpoint',
  'completed',
  'partial',
  'failed',
  'cancelled'
);

create type neokai.risk_tier as enum (
  'routine',
  'guarded',
  'critical'
);

create type neokai.capability_status as enum (
  'disabled',
  'deferred',
  'enabled'
);

create type neokai.authority_mode as enum (
  'solo_bootstrap',
  'multi_human'
);

create type neokai.approval_outcome as enum (
  'approve',
  'reject',
  'defer'
);

create type neokai.approval_target_kind as enum (
  'mission',
  'source',
  'source_revision',
  'context_packet'
);

create function neokai.canonical_sha256(value jsonb)
returns text
language sql
immutable
strict
set search_path = pg_catalog, extensions
as $$
  select encode(extensions.digest(convert_to(value::text, 'UTF8'), 'sha256'), 'hex')
$$;

create function neokai.payload_is_safe(value jsonb)
returns boolean
language sql
immutable
strict
set search_path = pg_catalog
as $$
  select value::text !~* (
    'password|pwd|secret|credential|private[_ -]?key|authorization|'
    'bearer|api[_ -]?key|access[_ -]?token|'
    'refresh[_ -]?token|student|learner|pupil|'
    'social[_ -]?security|ssn|email|phone[_ -]?number'
  )
$$;

create function neokai.jsonb_has_only_keys(
  value jsonb,
  allowed_keys text[]
)
returns boolean
language sql
immutable
strict
set search_path = pg_catalog
as $$
  select jsonb_typeof(value) = 'object'
    and not exists (
      select 1
      from jsonb_object_keys(value) as key_name
      where not key_name = any(allowed_keys)
    )
$$;

create function neokai.required_risk_tier(
  target_kind neokai.approval_target_kind,
  capability_key text
)
returns neokai.risk_tier
language sql
immutable
strict
set search_path = pg_catalog, neokai
as $$
  select case
    when target_kind = 'mission' and capability_key = 'mission.mutate'
      then 'guarded'::neokai.risk_tier
    when target_kind = 'mission' and capability_key = 'mission.critical_mutate'
      then 'critical'::neokai.risk_tier
    when target_kind = 'source' and capability_key = 'source.mutate'
      then 'guarded'::neokai.risk_tier
    when target_kind = 'source_revision'
      and capability_key = 'source_revision.use'
      then 'routine'::neokai.risk_tier
    when target_kind = 'context_packet'
      and capability_key = 'context_packet.use'
      then 'guarded'::neokai.risk_tier
    else null
  end
$$;

create function neokai.reject_append_only_mutation()
returns trigger
language plpgsql
set search_path = pg_catalog
as $$
begin
  raise exception '% is append-only', tg_table_name
    using errcode = '55000';
end
$$;

create function neokai.reject_physical_delete()
returns trigger
language plpgsql
set search_path = pg_catalog
as $$
begin
  raise exception '% cannot be physically deleted', tg_table_name
    using errcode = '55000';
end
$$;

create function neokai.advance_version()
returns trigger
language plpgsql
set search_path = pg_catalog
as $$
begin
  if new.id <> old.id or new.created_at <> old.created_at then
    raise exception 'identity and creation time are immutable'
      using errcode = '55000';
  end if;
  new.version := old.version + 1;
  new.updated_at := clock_timestamp();
  return new;
end
$$;

create function neokai.advance_actor_version()
returns trigger
language plpgsql
set search_path = pg_catalog
as $$
begin
  if new.id <> old.id
    or new.actor_key <> old.actor_key
    or new.kind <> old.kind
    or new.created_at <> old.created_at then
    raise exception 'actor identity and kind are immutable'
      using errcode = '55000';
  end if;
  new.version := old.version + 1;
  new.updated_at := clock_timestamp();
  return new;
end
$$;

create function neokai.close_actor_binding()
returns trigger
language plpgsql
set search_path = pg_catalog
as $$
begin
  if new.id <> old.id
    or new.actor_id <> old.actor_id
    or new.provider <> old.provider
    or new.external_subject_hash <> old.external_subject_hash
    or new.valid_from <> old.valid_from
    or new.created_at <> old.created_at
    or new.supersedes_binding_id is distinct from old.supersedes_binding_id
    or new.epistemic_status <> old.epistemic_status then
    raise exception 'actor binding identity is immutable'
      using errcode = '55000';
  end if;
  if old.valid_until is not null
    or new.governance_status not in ('superseded', 'retracted') then
    raise exception 'actor binding may only be closed'
      using errcode = '55000';
  end if;
  new.valid_until := clock_timestamp();
  return new;
end
$$;

create table neokai.actors (
  id uuid primary key default gen_random_uuid(),
  actor_key text not null unique,
  kind neokai.actor_kind not null,
  display_name text not null,
  epistemic_status neokai.epistemic_status not null default 'observed',
  governance_status neokai.governance_status not null default 'candidate',
  metadata jsonb not null default '{}'::jsonb,
  supersedes_actor_id uuid references neokai.actors(id),
  version bigint not null default 1 check (version > 0),
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp(),
  constraint actors_key_format check (
    actor_key ~ '^[a-z][a-z0-9_]{2,63}$'
  ),
  constraint actors_metadata_object check (
    neokai.jsonb_has_only_keys(
      metadata,
      array['description', 'labels']
    )
  ),
  constraint actors_metadata_safe check (
    neokai.payload_is_safe(metadata)
  ),
  constraint actors_no_self_successor check (
    supersedes_actor_id is null or supersedes_actor_id <> id
  )
);

create table neokai.actor_bindings (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references neokai.actors(id),
  provider text not null,
  external_subject_hash text not null,
  valid_from timestamptz not null default clock_timestamp(),
  valid_until timestamptz,
  epistemic_status neokai.epistemic_status not null default 'observed',
  governance_status neokai.governance_status not null default 'approved',
  supersedes_binding_id uuid references neokai.actor_bindings(id),
  created_at timestamptz not null default clock_timestamp(),
  constraint actor_bindings_provider_format check (
    provider ~ '^[a-z][a-z0-9_]{1,31}$'
  ),
  constraint actor_bindings_subject_hash check (
    external_subject_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint actor_bindings_valid_window check (
    valid_until is null or valid_until > valid_from
  ),
  constraint actor_bindings_no_self_successor check (
    supersedes_binding_id is null or supersedes_binding_id <> id
  ),
  exclude using gist (
    provider with =,
    external_subject_hash with =,
    tstzrange(
      valid_from,
      coalesce(valid_until, 'infinity'::timestamptz),
      '[)'
    ) with &&
  )
);

create table neokai.missions (
  id uuid primary key default gen_random_uuid(),
  mission_key text not null unique,
  title text not null,
  content_hash text not null,
  epistemic_status neokai.epistemic_status not null default 'proposed',
  governance_status neokai.governance_status not null default 'candidate',
  metadata jsonb not null default '{}'::jsonb,
  supersedes_mission_id uuid references neokai.missions(id),
  version bigint not null default 1 check (version > 0),
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp(),
  constraint missions_key_format check (
    mission_key ~ '^[a-z][a-z0-9_]{2,63}$'
  ),
  constraint missions_content_hash check (
    content_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint missions_metadata_object check (
    neokai.jsonb_has_only_keys(
      metadata,
      array['description', 'labels']
    )
  ),
  constraint missions_metadata_safe check (
    neokai.payload_is_safe(metadata)
  ),
  constraint missions_no_self_successor check (
    supersedes_mission_id is null or supersedes_mission_id <> id
  )
);

create table neokai.sources (
  id uuid primary key default gen_random_uuid(),
  mission_id uuid not null references neokai.missions(id),
  source_key text not null,
  source_kind text not null,
  content_hash text not null,
  epistemic_status neokai.epistemic_status not null default 'observed',
  governance_status neokai.governance_status not null default 'candidate',
  metadata jsonb not null default '{}'::jsonb,
  supersedes_source_id uuid references neokai.sources(id),
  version bigint not null default 1 check (version > 0),
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp(),
  unique (mission_id, source_key),
  constraint sources_key_format check (
    source_key ~ '^[a-z][a-z0-9_]{2,63}$'
  ),
  constraint sources_kind_format check (
    source_kind ~ '^[a-z][a-z0-9_]{2,31}$'
  ),
  constraint sources_content_hash check (
    content_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint sources_metadata_object check (
    neokai.jsonb_has_only_keys(
      metadata,
      array['description', 'labels']
    )
  ),
  constraint sources_metadata_safe check (
    neokai.payload_is_safe(metadata)
  ),
  constraint sources_no_self_successor check (
    supersedes_source_id is null or supersedes_source_id <> id
  )
);

create table neokai.source_revisions (
  id uuid primary key default gen_random_uuid(),
  source_id uuid not null references neokai.sources(id),
  revision_number bigint not null check (revision_number > 0),
  revision_key_hash text not null,
  canonical_hash text not null,
  content jsonb not null default '{}'::jsonb,
  epistemic_status neokai.epistemic_status not null default 'observed',
  governance_status neokai.governance_status not null default 'candidate',
  supersedes_revision_id uuid references neokai.source_revisions(id),
  created_at timestamptz not null default clock_timestamp(),
  unique (source_id, revision_number),
  unique (source_id, revision_key_hash),
  constraint source_revisions_key_hash check (
    revision_key_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint source_revisions_canonical_hash check (
    canonical_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint source_revisions_content_object check (
    neokai.jsonb_has_only_keys(
      content,
      array['summary', 'facts', 'references']
    )
  ),
  constraint source_revisions_content_safe check (
    neokai.payload_is_safe(content)
  ),
  constraint source_revisions_no_self_successor check (
    supersedes_revision_id is null or supersedes_revision_id <> id
  )
);

create function neokai.prepare_source_revision()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
begin
  new.created_at := clock_timestamp();
  new.canonical_hash := neokai.canonical_sha256(
    jsonb_build_object(
      'source_id', new.source_id,
      'revision_number', new.revision_number,
      'revision_key_hash', new.revision_key_hash,
      'content', new.content,
      'epistemic_status', new.epistemic_status,
      'governance_status', new.governance_status,
      'supersedes_revision_id', new.supersedes_revision_id
    )
  );
  return new;
end
$$;

create trigger source_revisions_prepare
before insert on neokai.source_revisions
for each row
execute function neokai.prepare_source_revision();

create function neokai.source_revision_state_hash(revision_ids uuid[])
returns text
language sql
stable
strict
set search_path = pg_catalog, neokai
as $$
  select neokai.canonical_sha256(
    coalesce(
      jsonb_agg(
        jsonb_build_object(
          'id', revision.id,
          'canonical_hash', revision.canonical_hash
        )
        order by revision.id
      ),
      '[]'::jsonb
    )
  )
  from unnest(revision_ids) as requested(id)
  join neokai.source_revisions as revision
    on revision.id = requested.id
$$;

create table neokai.context_packets (
  id uuid primary key default gen_random_uuid(),
  mission_id uuid not null references neokai.missions(id),
  actor_id uuid not null references neokai.actors(id),
  created_by_actor_id uuid not null references neokai.actors(id),
  git_commit_sha text not null,
  source_revision_ids uuid[] not null,
  source_revision_state_hash text not null,
  approval_state jsonb not null default '{}'::jsonb,
  approval_state_hash text not null,
  approved_context jsonb not null default '{}'::jsonb,
  candidate_context_requested boolean not null default false,
  candidate_context jsonb not null default '{}'::jsonb,
  canonical_hash text not null,
  epistemic_status neokai.epistemic_status not null default 'observed',
  governance_status neokai.governance_status not null default 'approved',
  created_at timestamptz not null default clock_timestamp(),
  expires_at timestamptz,
  constraint context_packets_commit_sha check (
    git_commit_sha ~ '^[0-9a-f]{40}$'
  ),
  constraint context_packets_source_hash check (
    source_revision_state_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint context_packets_approval_hash check (
    approval_state_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint context_packets_canonical_hash check (
    canonical_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint context_packets_source_count check (
    cardinality(source_revision_ids) > 0
  ),
  constraint context_packets_context_objects check (
    neokai.jsonb_has_only_keys(
      approval_state,
      array['state', 'request_ids', 'decision_ids']
    )
    and neokai.jsonb_has_only_keys(
      approved_context,
      array['facts', 'decisions', 'constraints']
    )
    and neokai.jsonb_has_only_keys(
      candidate_context,
      array['candidates']
    )
  ),
  constraint context_packets_candidate_opt_in check (
    candidate_context_requested
    or candidate_context = '{}'::jsonb
  ),
  constraint context_packets_payload_safe check (
    neokai.payload_is_safe(approval_state)
    and neokai.payload_is_safe(approved_context)
    and neokai.payload_is_safe(candidate_context)
  ),
  constraint context_packets_ttl check (
    expires_at > created_at
    and expires_at <= created_at + interval '6 hours'
  )
);

create function neokai.prepare_context_packet()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
declare
  distinct_revision_count integer;
  existing_revision_count integer;
  mission_revision_count integer;
begin
  new.created_at := clock_timestamp();
  new.expires_at := new.created_at + interval '6 hours';

  select
    count(distinct requested.id),
    count(revision.id),
    count(revision.id) filter (where source.mission_id = new.mission_id)
  into
    distinct_revision_count,
    existing_revision_count,
    mission_revision_count
  from unnest(new.source_revision_ids) as requested(id)
  left join neokai.source_revisions as revision
    on revision.id = requested.id
  left join neokai.sources as source
    on source.id = revision.source_id;

  if distinct_revision_count <> cardinality(new.source_revision_ids)
    or existing_revision_count <> cardinality(new.source_revision_ids)
    or mission_revision_count <> cardinality(new.source_revision_ids) then
    raise exception 'context packet revisions must be unique and mission-bound'
      using errcode = '23514';
  end if;

  new.source_revision_state_hash :=
    neokai.source_revision_state_hash(new.source_revision_ids);
  new.approval_state_hash :=
    neokai.canonical_sha256(new.approval_state);
  new.canonical_hash := neokai.canonical_sha256(
    jsonb_build_object(
      'mission_id', new.mission_id,
      'actor_id', new.actor_id,
      'created_by_actor_id', new.created_by_actor_id,
      'git_commit_sha', new.git_commit_sha,
      'source_revision_ids', (
        select jsonb_agg(requested.id order by requested.id)
        from unnest(new.source_revision_ids) as requested(id)
      ),
      'source_revision_state_hash', new.source_revision_state_hash,
      'approval_state', new.approval_state,
      'approval_state_hash', new.approval_state_hash,
      'approved_context', new.approved_context,
      'candidate_context_requested', new.candidate_context_requested,
      'candidate_context', new.candidate_context,
      'epistemic_status', new.epistemic_status,
      'governance_status', new.governance_status,
      'created_at', new.created_at,
      'expires_at', new.expires_at
    )
  );
  return new;
end
$$;

create trigger context_packets_prepare
before insert on neokai.context_packets
for each row
execute function neokai.prepare_context_packet();

create function neokai.assert_context_packet_usable(
  packet_id uuid,
  expected_actor_id uuid,
  expected_packet_hash text,
  expected_git_commit_sha text,
  expected_source_revision_state_hash text,
  expected_approval_state_hash text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
declare
  packet neokai.context_packets%rowtype;
begin
  select *
  into packet
  from neokai.context_packets
  where id = packet_id;

  if not found then
    raise exception 'context packet not found'
      using errcode = '23503';
  end if;
  if clock_timestamp() >= packet.expires_at then
    raise exception 'context packet expired'
      using errcode = '55000';
  end if;
  if packet.actor_id <> expected_actor_id then
    raise exception 'context packet actor mismatch'
      using errcode = '55000';
  end if;
  if packet.canonical_hash <> expected_packet_hash then
    raise exception 'context packet canonical hash drift'
      using errcode = '55000';
  end if;
  if packet.git_commit_sha <> expected_git_commit_sha then
    raise exception 'context packet commit drift'
      using errcode = '55000';
  end if;
  if packet.source_revision_state_hash
    <> expected_source_revision_state_hash then
    raise exception 'context packet source revision drift'
      using errcode = '55000';
  end if;
  if packet.approval_state_hash <> expected_approval_state_hash then
    raise exception 'context packet approval state drift'
      using errcode = '55000';
  end if;
end
$$;

create table neokai.run_receipts (
  id uuid primary key default gen_random_uuid(),
  run_id uuid not null,
  event_sequence integer not null check (event_sequence > 0),
  event neokai.run_event not null,
  idempotency_key text not null,
  actor_id uuid not null references neokai.actors(id),
  mission_id uuid not null references neokai.missions(id),
  context_packet_id uuid not null references neokai.context_packets(id),
  context_packet_hash text not null,
  git_commit_sha text not null,
  source_revision_state_hash text not null,
  approval_state_hash text not null,
  execution_authorization_id uuid,
  single_human_exception_event_id uuid,
  epistemic_status neokai.epistemic_status not null default 'observed',
  governance_status neokai.governance_status not null default 'candidate',
  output_governance_status neokai.governance_status,
  artifact_hash text,
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default clock_timestamp(),
  unique (run_id, event_sequence),
  unique (run_id, idempotency_key),
  constraint run_receipts_idempotency_key check (
    idempotency_key ~ '^[a-zA-Z0-9][a-zA-Z0-9_.:-]{2,127}$'
  ),
  constraint run_receipts_packet_hash check (
    context_packet_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint run_receipts_commit_sha check (
    git_commit_sha ~ '^[0-9a-f]{40}$'
  ),
  constraint run_receipts_source_hash check (
    source_revision_state_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint run_receipts_approval_hash check (
    approval_state_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint run_receipts_artifact_hash check (
    artifact_hash is null or artifact_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint run_receipts_payload_object check (
    neokai.jsonb_has_only_keys(
      payload,
      array['summary', 'result', 'error_code', 'metrics']
    )
  ),
  constraint run_receipts_payload_safe check (
    neokai.payload_is_safe(payload)
  )
);

create unique index run_receipts_one_start
on neokai.run_receipts (run_id)
where event = 'started';

create unique index run_receipts_one_terminal
on neokai.run_receipts (run_id)
where event in ('completed', 'partial', 'failed', 'cancelled');

create function neokai.validate_run_receipt()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
declare
  prior_count integer;
  prior_max_sequence integer;
  terminal_count integer;
  packet_mission_id uuid;
  start_receipt neokai.run_receipts%rowtype;
begin
  perform pg_advisory_xact_lock(hashtextextended(new.run_id::text, 0));

  select mission_id
  into packet_mission_id
  from neokai.context_packets
  where id = new.context_packet_id;
  if packet_mission_id <> new.mission_id then
    raise exception 'run receipt mission does not match context packet'
      using errcode = '55000';
  end if;

  select
    count(*),
    coalesce(max(event_sequence), 0),
    count(*) filter (
      where event in ('completed', 'partial', 'failed', 'cancelled')
    )
  into prior_count, prior_max_sequence, terminal_count
  from neokai.run_receipts
  where run_id = new.run_id;

  if new.event = 'started' then
    if prior_count <> 0 or new.event_sequence <> 1 then
      raise exception 'run start receipt must be first'
        using errcode = '55000';
    end if;
    perform neokai.assert_context_packet_usable(
      new.context_packet_id,
      new.actor_id,
      new.context_packet_hash,
      new.git_commit_sha,
      new.source_revision_state_hash,
      new.approval_state_hash
    );
  elsif prior_count = 0 or new.event_sequence <> prior_max_sequence + 1 then
    raise exception 'run receipt requires a contiguous start'
      using errcode = '55000';
  elsif terminal_count <> 0 then
    raise exception 'run is already terminated'
      using errcode = '55000';
  else
    select * into start_receipt
    from neokai.run_receipts
    where run_id = new.run_id
      and event = 'started';
    if new.actor_id <> start_receipt.actor_id
      or new.mission_id <> start_receipt.mission_id
      or new.context_packet_id <> start_receipt.context_packet_id
      or new.context_packet_hash <> start_receipt.context_packet_hash
      or new.git_commit_sha <> start_receipt.git_commit_sha
      or new.source_revision_state_hash
        <> start_receipt.source_revision_state_hash
      or new.approval_state_hash <> start_receipt.approval_state_hash
      or new.execution_authorization_id
        is distinct from start_receipt.execution_authorization_id
      or new.single_human_exception_event_id
        is distinct from start_receipt.single_human_exception_event_id then
      raise exception 'run receipt binding differs from start receipt'
        using errcode = '55000';
    end if;
  end if;

  return new;
end
$$;

create trigger run_receipts_validate
before insert on neokai.run_receipts
for each row
execute function neokai.validate_run_receipt();

create view neokai.run_lifecycle_state
with (security_invoker = true)
as
select
  run_id,
  count(*) filter (where event = 'started') = 1 as has_start,
  count(*) filter (
    where event in ('completed', 'partial', 'failed', 'cancelled')
  ) = 1 as has_terminal,
  max(event_sequence) as last_sequence
from neokai.run_receipts
group by run_id;

create function neokai.current_target_version(
  target_kind neokai.approval_target_kind,
  target_id uuid
)
returns bigint
language plpgsql
stable
security definer
set search_path = pg_catalog, neokai
as $$
declare
  current_version bigint;
begin
  case target_kind
    when 'mission' then
      select version into current_version
      from neokai.missions where id = target_id;
    when 'source' then
      select version into current_version
      from neokai.sources where id = target_id;
    when 'source_revision' then
      select revision_number into current_version
      from neokai.source_revisions where id = target_id;
    when 'context_packet' then
      select 1 into current_version
      from neokai.context_packets where id = target_id;
  end case;
  return current_version;
end
$$;

create function neokai.current_target_hash(
  target_kind neokai.approval_target_kind,
  target_id uuid
)
returns text
language plpgsql
stable
security definer
set search_path = pg_catalog, neokai
as $$
declare
  current_hash text;
begin
  case target_kind
    when 'mission' then
      select content_hash into current_hash
      from neokai.missions where id = target_id;
    when 'source' then
      select content_hash into current_hash
      from neokai.sources where id = target_id;
    when 'source_revision' then
      select canonical_hash into current_hash
      from neokai.source_revisions where id = target_id;
    when 'context_packet' then
      select canonical_hash into current_hash
      from neokai.context_packets where id = target_id;
  end case;
  return current_hash;
end
$$;

create function neokai.lock_approval_target(
  target_kind neokai.approval_target_kind,
  target_id uuid
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
begin
  case target_kind
    when 'mission' then
      perform 1 from neokai.missions where id = target_id for update;
    when 'source' then
      perform 1 from neokai.sources where id = target_id for update;
    when 'source_revision' then
      perform 1 from neokai.source_revisions where id = target_id for update;
    when 'context_packet' then
      perform 1 from neokai.context_packets where id = target_id for update;
  end case;
  if not found then
    raise exception 'approval target not found'
      using errcode = '23503';
  end if;
end
$$;

create table neokai.approval_requests (
  id uuid primary key default gen_random_uuid(),
  requested_by_actor_id uuid not null references neokai.actors(id),
  authorized_actor_id uuid not null references neokai.actors(id),
  context_packet_id uuid not null references neokai.context_packets(id),
  context_packet_hash text not null,
  git_commit_sha text not null,
  source_revision_state_hash text not null,
  approval_state_hash text not null,
  target_kind neokai.approval_target_kind not null,
  target_id uuid not null,
  expected_target_version bigint not null check (expected_target_version > 0),
  target_content_hash text not null,
  diff_hash text not null,
  risk_tier neokai.risk_tier not null,
  capability_key text not null,
  capability_status neokai.capability_status not null,
  authority_mode neokai.authority_mode not null default 'solo_bootstrap',
  approval_policy_version text not null default 'phase2b-core-v1',
  single_human_exception_required boolean generated always as (
    risk_tier = 'critical' and authority_mode = 'solo_bootstrap'
  ) stored,
  epistemic_status neokai.epistemic_status not null default 'observed',
  governance_status neokai.governance_status not null default 'proposed',
  created_at timestamptz not null default clock_timestamp(),
  expires_at timestamptz not null,
  constraint approval_requests_packet_hash check (
    context_packet_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint approval_requests_commit_sha check (
    git_commit_sha ~ '^[0-9a-f]{40}$'
  ),
  constraint approval_requests_source_hash check (
    source_revision_state_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint approval_requests_approval_hash check (
    approval_state_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint approval_requests_target_hash check (
    target_content_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint approval_requests_diff_hash check (
    diff_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint approval_requests_capability_key check (
    capability_key ~ '^[a-z][a-z0-9_.:-]{2,127}$'
  ),
  constraint approval_requests_expiry check (
    expires_at > created_at
  )
);

create function neokai.validate_approval_request()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
declare
  packet_expiry timestamptz;
begin
  if new.capability_status <> 'enabled' then
    raise exception 'disabled or deferred capability cannot be approved'
      using errcode = '55000';
  end if;
  if new.authority_mode <> 'solo_bootstrap' then
    raise exception 'multi-human authority is not implemented'
      using errcode = '55000';
  end if;
  if new.approval_policy_version <> 'phase2b-core-v1' then
    raise exception 'approval policy version is not authorized'
      using errcode = '55000';
  end if;
  if neokai.required_risk_tier(new.target_kind, new.capability_key)
    is distinct from new.risk_tier then
    raise exception 'capability and risk tier are not authorized'
      using errcode = '55000';
  end if;
  perform neokai.lock_approval_target(new.target_kind, new.target_id);
  perform neokai.assert_context_packet_usable(
    new.context_packet_id,
    new.authorized_actor_id,
    new.context_packet_hash,
    new.git_commit_sha,
    new.source_revision_state_hash,
    new.approval_state_hash
  );
  if neokai.current_target_version(new.target_kind, new.target_id)
    is distinct from new.expected_target_version then
    raise exception 'approval request target version mismatch'
      using errcode = '55000';
  end if;
  if neokai.current_target_hash(new.target_kind, new.target_id)
    is distinct from new.target_content_hash then
    raise exception 'approval request target content mismatch'
      using errcode = '55000';
  end if;
  select expires_at into packet_expiry
  from neokai.context_packets
  where id = new.context_packet_id;
  if new.expires_at > packet_expiry then
    raise exception 'approval request cannot outlive context packet'
      using errcode = '55000';
  end if;
  return new;
end
$$;

create trigger approval_requests_validate
before insert on neokai.approval_requests
for each row
execute function neokai.validate_approval_request();

create table neokai.approval_decisions (
  id uuid primary key default gen_random_uuid(),
  approval_request_id uuid not null unique
    references neokai.approval_requests(id),
  decided_by_actor_id uuid not null references neokai.actors(id),
  actor_binding_id uuid not null references neokai.actor_bindings(id),
  outcome neokai.approval_outcome not null,
  expected_target_version bigint not null check (expected_target_version > 0),
  target_content_hash text not null,
  evidence jsonb not null default '{}'::jsonb,
  evidence_hash text not null,
  single_human_exception_event_id uuid,
  epistemic_status neokai.epistemic_status not null default 'observed',
  governance_status neokai.governance_status not null default 'approved',
  created_at timestamptz not null default clock_timestamp(),
  constraint approval_decisions_target_hash check (
    target_content_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint approval_decisions_evidence_hash check (
    evidence_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint approval_decisions_evidence_object check (
    jsonb_typeof(evidence) = 'object'
  ),
  constraint approval_decisions_evidence_safe check (
    neokai.payload_is_safe(evidence)
  )
);

create function neokai.validate_approval_decision()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
declare
  request neokai.approval_requests%rowtype;
  actor_type neokai.actor_kind;
  active_binding_id uuid;
begin
  select * into request
  from neokai.approval_requests
  where id = new.approval_request_id
  for share;
  if not found then
    raise exception 'approval request not found'
      using errcode = '23503';
  end if;

  select kind into actor_type
  from neokai.actors
  where id = new.decided_by_actor_id;
  if actor_type is distinct from 'human'::neokai.actor_kind then
    raise exception 'only a human actor may create an approval decision'
      using errcode = '55000';
  end if;
  select binding.id
  into active_binding_id
  from neokai.actor_bindings as binding
  where binding.actor_id = new.decided_by_actor_id
    and binding.governance_status = 'approved'
    and binding.valid_from <= clock_timestamp()
    and (
      binding.valid_until is null
      or binding.valid_until > clock_timestamp()
    )
  order by binding.valid_from desc
  limit 1
  for share;
  if active_binding_id is null then
    raise exception 'human approval requires an active identity binding'
      using errcode = '55000';
  end if;
  new.actor_binding_id := active_binding_id;
  if clock_timestamp() >= request.expires_at then
    raise exception 'approval request expired'
      using errcode = '55000';
  end if;
  if new.expected_target_version <> request.expected_target_version
    or new.target_content_hash <> request.target_content_hash then
    raise exception 'approval decision target binding mismatch'
      using errcode = '55000';
  end if;
  if new.evidence_hash <> neokai.canonical_sha256(new.evidence) then
    raise exception 'approval decision evidence hash mismatch'
      using errcode = '55000';
  end if;
  new.single_human_exception_event_id := null;
  if new.outcome = 'approve' then
    perform neokai.lock_approval_target(request.target_kind, request.target_id);
    if request.capability_status <> 'enabled' then
      raise exception 'disabled or deferred capability cannot be approved'
        using errcode = '55000';
    end if;
    if neokai.current_target_version(request.target_kind, request.target_id)
      is distinct from request.expected_target_version
      or neokai.current_target_hash(request.target_kind, request.target_id)
      is distinct from request.target_content_hash then
      raise exception 'approval target drifted before decision'
        using errcode = '55000';
    end if;
    if request.single_human_exception_required
      and (
        not neokai.jsonb_has_only_keys(
          new.evidence,
          array[
            'type',
            'pre_action_summary',
            'recovery_plan',
            'reason',
            'policy_version',
            'backup_reference',
            'restore_validation',
            'dry_run_result',
            'stop_conditions'
          ]
        )
        or
        new.evidence ->> 'type'
          is distinct from 'single_human_exception'
        or jsonb_typeof(new.evidence -> 'type') <> 'string'
        or jsonb_typeof(new.evidence -> 'pre_action_summary') <> 'string'
        or jsonb_typeof(new.evidence -> 'recovery_plan') <> 'string'
        or jsonb_typeof(new.evidence -> 'reason') <> 'string'
        or jsonb_typeof(new.evidence -> 'policy_version') <> 'string'
        or jsonb_typeof(new.evidence -> 'backup_reference') <> 'string'
        or jsonb_typeof(new.evidence -> 'restore_validation') <> 'string'
        or jsonb_typeof(new.evidence -> 'dry_run_result') <> 'string'
        or jsonb_typeof(new.evidence -> 'stop_conditions') <> 'string'
        or coalesce(new.evidence ->> 'pre_action_summary', '') = ''
        or coalesce(new.evidence ->> 'recovery_plan', '') = ''
        or coalesce(new.evidence ->> 'reason', '') = ''
        or coalesce(new.evidence ->> 'policy_version', '') = ''
        or coalesce(new.evidence ->> 'backup_reference', '') = ''
        or coalesce(new.evidence ->> 'restore_validation', '') = ''
        or coalesce(new.evidence ->> 'dry_run_result', '') = ''
        or coalesce(new.evidence ->> 'stop_conditions', '') = ''
      ) then
      raise exception 'critical solo approval requires exception evidence'
        using errcode = '55000';
    end if;
    if request.single_human_exception_required then
      new.single_human_exception_event_id := gen_random_uuid();
    else
      new.single_human_exception_event_id := null;
    end if;
  end if;
  return new;
end
$$;

create trigger approval_decisions_validate
before insert on neokai.approval_decisions
for each row
execute function neokai.validate_approval_decision();

create table neokai.execution_authorizations (
  id uuid primary key default gen_random_uuid(),
  approval_request_id uuid not null references neokai.approval_requests(id),
  approval_decision_id uuid not null unique
    references neokai.approval_decisions(id),
  authorized_actor_id uuid not null references neokai.actors(id),
  target_kind neokai.approval_target_kind not null,
  target_id uuid not null,
  expected_target_version bigint not null check (expected_target_version > 0),
  target_content_hash text not null,
  diff_hash text not null,
  capability_key text not null,
  capability_status neokai.capability_status not null,
  context_packet_id uuid not null references neokai.context_packets(id),
  context_packet_hash text not null,
  single_human_exception_event_id uuid,
  epistemic_status neokai.epistemic_status not null default 'observed',
  governance_status neokai.governance_status not null default 'approved',
  created_at timestamptz not null default clock_timestamp(),
  expires_at timestamptz not null,
  constraint execution_authorizations_target_hash check (
    target_content_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint execution_authorizations_diff_hash check (
    diff_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint execution_authorizations_packet_hash check (
    context_packet_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint execution_authorizations_capability_key check (
    capability_key ~ '^[a-z][a-z0-9_.:-]{2,127}$'
  ),
  constraint execution_authorizations_expiry check (
    expires_at > created_at
  )
);

create function neokai.validate_execution_authorization()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
declare
  request neokai.approval_requests%rowtype;
  decision neokai.approval_decisions%rowtype;
begin
  select * into request
  from neokai.approval_requests
  where id = new.approval_request_id
  for share;
  select * into decision
  from neokai.approval_decisions
  where id = new.approval_decision_id
  for share;

  if request.id is null or decision.id is null
    or decision.approval_request_id <> request.id
    or decision.outcome <> 'approve' then
    raise exception 'execution authorization requires an approval'
      using errcode = '55000';
  end if;
  if new.authorized_actor_id <> request.authorized_actor_id then
    raise exception 'execution authorization actor binding mismatch'
      using errcode = '55000';
  end if;
  new.single_human_exception_event_id :=
    decision.single_human_exception_event_id;
  if clock_timestamp() >= request.expires_at
    or new.expires_at > request.expires_at then
    raise exception 'execution authorization expiry is invalid'
      using errcode = '55000';
  end if;
  if request.capability_status <> 'enabled'
    or new.capability_status <> 'enabled'
    or new.capability_key <> request.capability_key then
    raise exception 'capability is not enabled for execution'
      using errcode = '55000';
  end if;
  if new.target_kind <> request.target_kind
    or new.target_id <> request.target_id
    or new.expected_target_version <> request.expected_target_version
    or new.target_content_hash <> request.target_content_hash
    or new.diff_hash <> request.diff_hash then
    raise exception 'execution authorization target binding mismatch'
      using errcode = '55000';
  end if;
  if new.context_packet_id <> request.context_packet_id
    or new.context_packet_hash <> request.context_packet_hash then
    raise exception 'execution authorization context binding mismatch'
      using errcode = '55000';
  end if;
  perform neokai.lock_approval_target(request.target_kind, request.target_id);
  if neokai.current_target_version(request.target_kind, request.target_id)
    is distinct from request.expected_target_version
    or neokai.current_target_hash(request.target_kind, request.target_id)
    is distinct from request.target_content_hash then
    raise exception 'target drift invalidates execution authorization'
      using errcode = '55000';
  end if;
  if request.risk_tier = 'critical'
    and request.authority_mode = 'solo_bootstrap'
    and (
      decision.evidence ->> 'type'
        is distinct from 'single_human_exception'
      or coalesce(decision.evidence ->> 'pre_action_summary', '') = ''
      or coalesce(decision.evidence ->> 'recovery_plan', '') = ''
      or coalesce(decision.evidence ->> 'reason', '') = ''
    ) then
    raise exception 'critical execution requires exception evidence'
      using errcode = '55000';
  end if;
  return new;
end
$$;

create trigger execution_authorizations_validate
before insert on neokai.execution_authorizations
for each row
execute function neokai.validate_execution_authorization();

alter table neokai.run_receipts
add constraint run_receipts_execution_authorization_fk
foreign key (execution_authorization_id)
references neokai.execution_authorizations(id);

create unique index run_receipts_one_authorized_start
on neokai.run_receipts (execution_authorization_id)
where event = 'started' and execution_authorization_id is not null;

create function neokai.assert_execution_authorization_usable(
  authorization_id uuid,
  expected_actor_id uuid,
  expected_context_packet_hash text,
  expected_git_commit_sha text,
  expected_source_revision_state_hash text,
  expected_approval_state_hash text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
declare
  authorization_record neokai.execution_authorizations%rowtype;
  request neokai.approval_requests%rowtype;
begin
  select * into authorization_record
  from neokai.execution_authorizations
  where id = authorization_id;
  if not found then
    raise exception 'execution authorization not found'
      using errcode = '23503';
  end if;
  select * into request
  from neokai.approval_requests
  where id = authorization_record.approval_request_id;

  if clock_timestamp() >= authorization_record.expires_at
    or authorization_record.capability_status <> 'enabled' then
    raise exception 'execution authorization is inactive'
      using errcode = '55000';
  end if;
  if authorization_record.authorized_actor_id <> expected_actor_id
    or authorization_record.context_packet_hash
      <> expected_context_packet_hash then
    raise exception 'execution authorization invocation drift'
      using errcode = '55000';
  end if;
  perform neokai.lock_approval_target(
    authorization_record.target_kind,
    authorization_record.target_id
  );
  perform neokai.assert_context_packet_usable(
    authorization_record.context_packet_id,
    request.authorized_actor_id,
    expected_context_packet_hash,
    expected_git_commit_sha,
    expected_source_revision_state_hash,
    expected_approval_state_hash
  );
  if neokai.current_target_version(
    authorization_record.target_kind,
    authorization_record.target_id
  ) is distinct from authorization_record.expected_target_version
    or neokai.current_target_hash(
      authorization_record.target_kind,
      authorization_record.target_id
    ) is distinct from authorization_record.target_content_hash then
    raise exception 'target drift invalidates execution authorization'
      using errcode = '55000';
  end if;
end
$$;

create function neokai.validate_authorized_run_start()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
begin
  if new.execution_authorization_id is not null then
    select single_human_exception_event_id
    into new.single_human_exception_event_id
    from neokai.execution_authorizations
    where id = new.execution_authorization_id;
    if new.event = 'started' then
      perform neokai.assert_execution_authorization_usable(
        new.execution_authorization_id,
        new.actor_id,
        new.context_packet_hash,
        new.git_commit_sha,
        new.source_revision_state_hash,
        new.approval_state_hash
      );
    end if;
  else
    new.single_human_exception_event_id := null;
  end if;
  return new;
end
$$;

create trigger run_receipts_authorization
before insert on neokai.run_receipts
for each row
execute function neokai.validate_authorized_run_start();

create trigger actors_version
before update on neokai.actors
for each row
execute function neokai.advance_actor_version();

create trigger actors_no_delete
before delete on neokai.actors
for each row
execute function neokai.reject_physical_delete();

create trigger actor_bindings_close
before update on neokai.actor_bindings
for each row
execute function neokai.close_actor_binding();

create trigger actor_bindings_no_delete
before delete on neokai.actor_bindings
for each row
execute function neokai.reject_physical_delete();

create trigger missions_version
before update on neokai.missions
for each row
execute function neokai.advance_version();

create trigger missions_no_delete
before delete on neokai.missions
for each row
execute function neokai.reject_physical_delete();

create trigger sources_version
before update on neokai.sources
for each row
execute function neokai.advance_version();

create trigger sources_no_delete
before delete on neokai.sources
for each row
execute function neokai.reject_physical_delete();

create trigger source_revisions_append_only
before update or delete on neokai.source_revisions
for each row
execute function neokai.reject_append_only_mutation();

create trigger context_packets_append_only
before update or delete on neokai.context_packets
for each row
execute function neokai.reject_append_only_mutation();

create trigger run_receipts_append_only
before update or delete on neokai.run_receipts
for each row
execute function neokai.reject_append_only_mutation();

create trigger approval_requests_append_only
before update or delete on neokai.approval_requests
for each row
execute function neokai.reject_append_only_mutation();

create trigger approval_decisions_append_only
before update or delete on neokai.approval_decisions
for each row
execute function neokai.reject_append_only_mutation();

create trigger execution_authorizations_append_only
before update or delete on neokai.execution_authorizations
for each row
execute function neokai.reject_append_only_mutation();

alter table neokai.actors enable row level security;
alter table neokai.actor_bindings enable row level security;
alter table neokai.missions enable row level security;
alter table neokai.sources enable row level security;
alter table neokai.source_revisions enable row level security;
alter table neokai.context_packets enable row level security;
alter table neokai.run_receipts enable row level security;
alter table neokai.approval_requests enable row level security;
alter table neokai.approval_decisions enable row level security;
alter table neokai.execution_authorizations enable row level security;

revoke all on all tables in schema neokai from public;
revoke all on all functions in schema neokai from public;
alter default privileges in schema neokai
revoke all on tables from public;
alter default privileges in schema neokai
revoke all on functions from public;
