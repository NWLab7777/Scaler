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

create function neokai.source_revision_proposal_hash(
  source_id uuid,
  created_by_actor_id uuid,
  revision_number bigint,
  revision_key_hash text,
  content jsonb,
  epistemic_status neokai.epistemic_status,
  governance_status neokai.governance_status,
  supersedes_revision_id uuid
)
returns text
language sql
immutable
set search_path = pg_catalog, neokai
as $$
  select neokai.canonical_sha256(
    jsonb_build_object(
      'source_id', source_id,
      'created_by_actor_id', created_by_actor_id,
      'revision_number', revision_number,
      'revision_key_hash', revision_key_hash,
      'content', content,
      'epistemic_status', epistemic_status,
      'governance_status', governance_status,
      'supersedes_revision_id', supersedes_revision_id
    )
  )
$$;

create function neokai.state_event_proposal_hash(
  target_kind text,
  target_id uuid,
  event_sequence bigint,
  epistemic_status neokai.epistemic_status,
  governance_status neokai.governance_status,
  reason_hash text,
  created_by_actor_id uuid
)
returns text
language sql
immutable
set search_path = pg_catalog, neokai
as $$
  select neokai.canonical_sha256(
    jsonb_build_object(
      'target_kind', target_kind,
      'target_id', target_id,
      'event_sequence', event_sequence,
      'epistemic_status', epistemic_status,
      'governance_status', governance_status,
      'reason_hash', reason_hash,
      'created_by_actor_id', created_by_actor_id
    )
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

create function neokai.jsonb_array_objects_have_only_keys(
  value jsonb,
  allowed_keys text[]
)
returns boolean
language sql
immutable
strict
set search_path = pg_catalog, neokai
as $$
  select jsonb_typeof(value) = 'array'
    and not exists (
      select 1
      from jsonb_array_elements(value) as element(item)
      where not neokai.jsonb_has_only_keys(element.item, allowed_keys)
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

create function neokai.advance_mission_version()
returns trigger
language plpgsql
set search_path = pg_catalog
as $$
begin
  perform pg_advisory_xact_lock(hashtextextended(old.id::text, 11));
  if new.id <> old.id
    or new.created_by_actor_id <> old.created_by_actor_id
    or new.mission_key <> old.mission_key
    or new.epistemic_status <> old.epistemic_status
    or new.governance_status <> old.governance_status
    or new.bootstrap_evidence_hash
      is distinct from old.bootstrap_evidence_hash
    or new.supersedes_mission_id is distinct from old.supersedes_mission_id
    or new.created_at <> old.created_at then
    raise exception 'mission identity and state require append-only history'
      using errcode = '55000';
  end if;
  new.version := old.version + 1;
  new.updated_at := clock_timestamp();
  return new;
end
$$;

create function neokai.advance_source_version()
returns trigger
language plpgsql
set search_path = pg_catalog
as $$
begin
  perform 1
  from neokai.missions
  where id = old.mission_id
  for share;
  if not found then
    raise exception 'source requires an existing mission'
      using errcode = '23503';
  end if;
  perform pg_advisory_xact_lock(
    hashtextextended(old.mission_id::text, 11)
  );
  if new.id <> old.id
    or new.created_by_actor_id <> old.created_by_actor_id
    or new.mission_id <> old.mission_id
    or new.source_key <> old.source_key
    or new.source_kind <> old.source_kind
    or new.epistemic_status <> old.epistemic_status
    or new.governance_status <> old.governance_status
    or new.bootstrap_evidence_hash
      is distinct from old.bootstrap_evidence_hash
    or new.supersedes_source_id is distinct from old.supersedes_source_id
    or new.created_at <> old.created_at then
    raise exception 'source identity and state require append-only history'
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
    or new.verified_by_actor_id is distinct from old.verified_by_actor_id
    or new.verification_evidence_sha256
      is distinct from old.verification_evidence_sha256
    or new.verification_method is distinct from old.verification_method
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
  verified_by_actor_id uuid references neokai.actors(id),
  verification_evidence_sha256 text,
  verification_method text,
  supersedes_binding_id uuid references neokai.actor_bindings(id),
  created_at timestamptz not null default clock_timestamp(),
  constraint actor_bindings_provider_format check (
    provider ~ '^[a-z][a-z0-9_]{1,31}$'
  ),
  constraint actor_bindings_subject_hash check (
    external_subject_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint actor_bindings_verification_evidence check (
    verification_evidence_sha256 is null
    or verification_evidence_sha256 ~ '^[0-9a-f]{64}$'
  ),
  constraint actor_bindings_verification_method check (
    verification_method is null
    or verification_method ~ '^[a-z][a-z0-9_.:-]{2,63}$'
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

create function neokai.validate_actor_binding()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
declare
  bound_actor_key text;
  bound_actor_kind neokai.actor_kind;
  bound_actor_governance neokai.governance_status;
  verifier_actor_key text;
  verifier_kind neokai.actor_kind;
  verifier_governance neokai.governance_status;
begin
  if new.governance_status <> 'approved' then
    return new;
  end if;
  if new.verified_by_actor_id is null
    or new.verification_evidence_sha256 is null
    or new.verification_method is null then
    raise exception 'approved actor binding requires verification provenance'
      using errcode = '55000';
  end if;
  select actor_key, kind, governance_status
  into bound_actor_key, bound_actor_kind, bound_actor_governance
  from neokai.actors
  where id = new.actor_id;
  select actor_key, kind, governance_status
  into verifier_actor_key, verifier_kind, verifier_governance
  from neokai.actors
  where id = new.verified_by_actor_id;
  if bound_actor_key = 'founder' then
    if new.verified_by_actor_id <> new.actor_id
      or bound_actor_kind is distinct from 'human'::neokai.actor_kind
      or bound_actor_governance
        is distinct from 'approved'::neokai.governance_status then
      raise exception 'founder binding requires approved human self-verification'
        using errcode = '55000';
    end if;
  elsif verifier_actor_key is distinct from 'founder'
    or verifier_kind is distinct from 'human'::neokai.actor_kind
    or verifier_governance is distinct from 'approved'::neokai.governance_status then
    raise exception 'non-founder binding requires approved founder verifier'
      using errcode = '55000';
  end if;
  return new;
end
$$;

create trigger actor_bindings_validate
before insert on neokai.actor_bindings
for each row
execute function neokai.validate_actor_binding();

create function neokai.assert_human_bootstrap(
  bootstrap_actor_id uuid,
  bootstrap_evidence_hash text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
declare
  actor_type neokai.actor_kind;
  actor_key_value text;
  actor_governance neokai.governance_status;
  has_active_binding boolean;
begin
  select actor.kind, actor.actor_key, actor.governance_status
  into actor_type, actor_key_value, actor_governance
  from neokai.actors as actor
  where actor.id = bootstrap_actor_id;
  select exists (
    select 1
    from neokai.actor_bindings as binding
    where binding.actor_id = bootstrap_actor_id
      and binding.governance_status = 'approved'
      and binding.verification_evidence_sha256 is not null
      and binding.verification_method is not null
      and binding.valid_from <= clock_timestamp()
      and (
        binding.valid_until is null
        or binding.valid_until > clock_timestamp()
      )
  )
  into has_active_binding;
  if actor_type is distinct from 'human'::neokai.actor_kind
    or actor_key_value is distinct from 'founder'
    or actor_governance is distinct from 'approved'::neokai.governance_status
    or not has_active_binding
    or bootstrap_evidence_hash is null
    or bootstrap_evidence_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'approved bootstrap state requires approved founder evidence'
      using errcode = '55000';
  end if;
end
$$;

create table neokai.missions (
  id uuid primary key default gen_random_uuid(),
  created_by_actor_id uuid not null references neokai.actors(id),
  mission_key text not null unique,
  title text not null,
  content_hash text not null,
  epistemic_status neokai.epistemic_status not null default 'proposed',
  governance_status neokai.governance_status not null default 'candidate',
  metadata jsonb not null default '{}'::jsonb,
  bootstrap_evidence_hash text,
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
  constraint missions_bootstrap_evidence check (
    (
      governance_status = 'approved'
      and bootstrap_evidence_hash is not null
      and bootstrap_evidence_hash ~ '^[0-9a-f]{64}$'
    )
    or (
      governance_status <> 'approved'
      and bootstrap_evidence_hash is null
    )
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

create function neokai.validate_mission_insert()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
begin
  if new.governance_status = 'approved' then
    perform neokai.assert_human_bootstrap(
      new.created_by_actor_id,
      new.bootstrap_evidence_hash
    );
  end if;
  return new;
end
$$;

create trigger missions_validate_insert
before insert on neokai.missions
for each row
execute function neokai.validate_mission_insert();

create table neokai.sources (
  id uuid primary key default gen_random_uuid(),
  mission_id uuid not null references neokai.missions(id),
  created_by_actor_id uuid not null references neokai.actors(id),
  source_key text not null,
  source_kind text not null,
  content_hash text not null,
  epistemic_status neokai.epistemic_status not null default 'observed',
  governance_status neokai.governance_status not null default 'candidate',
  metadata jsonb not null default '{}'::jsonb,
  bootstrap_evidence_hash text,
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
  constraint sources_bootstrap_evidence check (
    (
      governance_status = 'approved'
      and bootstrap_evidence_hash is not null
      and bootstrap_evidence_hash ~ '^[0-9a-f]{64}$'
    )
    or (
      governance_status <> 'approved'
      and bootstrap_evidence_hash is null
    )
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

create function neokai.serialize_source_insert()
returns trigger
language plpgsql
set search_path = pg_catalog
as $$
begin
  perform 1
  from neokai.missions
  where id = new.mission_id
  for share;
  if not found then
    raise exception 'source requires an existing mission'
      using errcode = '23503';
  end if;
  perform pg_advisory_xact_lock(
    hashtextextended(new.mission_id::text, 11)
  );
  if new.governance_status = 'approved' then
    perform neokai.assert_human_bootstrap(
      new.created_by_actor_id,
      new.bootstrap_evidence_hash
    );
  end if;
  return new;
end
$$;

create trigger sources_serialize_insert
before insert on neokai.sources
for each row
execute function neokai.serialize_source_insert();

create table neokai.source_revisions (
  id uuid primary key default gen_random_uuid(),
  source_id uuid not null references neokai.sources(id),
  created_by_actor_id uuid not null references neokai.actors(id),
  revision_number bigint not null check (revision_number > 0),
  revision_key_hash text not null,
  proposal_hash text not null,
  canonical_hash text not null,
  content jsonb not null default '{}'::jsonb,
  epistemic_status neokai.epistemic_status not null default 'observed',
  governance_status neokai.governance_status not null default 'candidate',
  approval_decision_id uuid,
  bootstrap_evidence_hash text,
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
  constraint source_revisions_proposal_hash check (
    proposal_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint source_revisions_approval_evidence check (
    (
      governance_status = 'approved'
      and (
        approval_decision_id is not null
        or (
          bootstrap_evidence_hash is not null
          and bootstrap_evidence_hash ~ '^[0-9a-f]{64}$'
        )
      )
      and not (
        approval_decision_id is not null
        and bootstrap_evidence_hash is not null
      )
    )
    or (
      governance_status <> 'approved'
      and approval_decision_id is null
      and bootstrap_evidence_hash is null
    )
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

create table neokai.mission_state_events (
  id uuid primary key default gen_random_uuid(),
  mission_id uuid not null references neokai.missions(id),
  event_sequence bigint not null check (event_sequence > 0),
  epistemic_status neokai.epistemic_status not null,
  governance_status neokai.governance_status not null,
  reason_hash text not null,
  approval_decision_id uuid,
  created_by_actor_id uuid not null references neokai.actors(id),
  created_at timestamptz not null default clock_timestamp(),
  unique (mission_id, event_sequence),
  constraint mission_state_events_reason_hash check (
    reason_hash ~ '^[0-9a-f]{64}$'
  )
);

create table neokai.source_state_events (
  id uuid primary key default gen_random_uuid(),
  source_id uuid not null references neokai.sources(id),
  event_sequence bigint not null check (event_sequence > 0),
  epistemic_status neokai.epistemic_status not null,
  governance_status neokai.governance_status not null,
  reason_hash text not null,
  approval_decision_id uuid,
  created_by_actor_id uuid not null references neokai.actors(id),
  created_at timestamptz not null default clock_timestamp(),
  unique (source_id, event_sequence),
  constraint source_state_events_reason_hash check (
    reason_hash ~ '^[0-9a-f]{64}$'
  )
);

create function neokai.validate_mission_state_event()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
declare
  next_sequence bigint;
  current_governance neokai.governance_status;
  has_human_approval boolean;
begin
  perform 1
  from neokai.missions
  where id = new.mission_id
  for share;
  if not found then
    raise exception 'mission state event requires an existing mission'
      using errcode = '23503';
  end if;
  perform pg_advisory_xact_lock(
    hashtextextended(new.mission_id::text, 11)
  );
  perform pg_advisory_xact_lock(hashtextextended(new.mission_id::text, 1));
  select coalesce(max(event_sequence), 0) + 1
  into next_sequence
  from neokai.mission_state_events
  where mission_id = new.mission_id;
  if new.event_sequence <> next_sequence then
    raise exception 'mission state event sequence is not contiguous'
      using errcode = '55000';
  end if;
  select coalesce(
    (
      select event.governance_status
      from neokai.mission_state_events as event
      where event.mission_id = new.mission_id
      order by event.event_sequence desc
      limit 1
    ),
    mission.governance_status
  )
  into current_governance
  from neokai.missions as mission
  where mission.id = new.mission_id;
  if new.governance_status = 'approved'
    and current_governance <> 'approved' then
    select exists (
      select 1
      from neokai.approval_requests as request
      join neokai.approval_decisions as decision
        on decision.approval_request_id = request.id
      where decision.id = new.approval_decision_id
        and request.target_kind = 'mission'
        and request.target_id = new.mission_id
        and decision.outcome = 'approve'
        and decision.decided_by_actor_id = new.created_by_actor_id
        and request.diff_hash = neokai.state_event_proposal_hash(
          'mission',
          new.mission_id,
          new.event_sequence,
          new.epistemic_status,
          new.governance_status,
          new.reason_hash,
          new.created_by_actor_id
        )
        and request.target_content_hash = neokai.current_target_hash(
          'mission',
          new.mission_id
        )
    )
    into has_human_approval;
    if not has_human_approval then
      raise exception 'approved mission state requires a human decision'
        using errcode = '55000';
    end if;
  elsif new.approval_decision_id is not null then
    raise exception 'mission state approval evidence is not applicable'
      using errcode = '55000';
  end if;
  new.created_at := clock_timestamp();
  return new;
end
$$;

create trigger mission_state_events_validate
before insert on neokai.mission_state_events
for each row
execute function neokai.validate_mission_state_event();

create function neokai.validate_source_state_event()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
declare
  next_sequence bigint;
  source_mission_id uuid;
  current_governance neokai.governance_status;
  has_human_approval boolean;
begin
  select source.mission_id
  into source_mission_id
  from neokai.sources as source
  where source.id = new.source_id
  for share;
  if source_mission_id is null then
    raise exception 'source state event requires an existing source'
      using errcode = '23503';
  end if;
  perform pg_advisory_xact_lock(
    hashtextextended(source_mission_id::text, 11)
  );
  perform pg_advisory_xact_lock(hashtextextended(new.source_id::text, 2));
  select coalesce(max(event_sequence), 0) + 1
  into next_sequence
  from neokai.source_state_events
  where source_id = new.source_id;
  if new.event_sequence <> next_sequence then
    raise exception 'source state event sequence is not contiguous'
      using errcode = '55000';
  end if;
  select coalesce(
    (
      select event.governance_status
      from neokai.source_state_events as event
      where event.source_id = new.source_id
      order by event.event_sequence desc
      limit 1
    ),
    source.governance_status
  )
  into current_governance
  from neokai.sources as source
  where source.id = new.source_id;
  if new.governance_status = 'approved'
    and current_governance <> 'approved' then
    select exists (
      select 1
      from neokai.approval_requests as request
      join neokai.approval_decisions as decision
        on decision.approval_request_id = request.id
      where decision.id = new.approval_decision_id
        and request.target_kind = 'source'
        and request.target_id = new.source_id
        and decision.outcome = 'approve'
        and decision.decided_by_actor_id = new.created_by_actor_id
        and request.diff_hash = neokai.state_event_proposal_hash(
          'source',
          new.source_id,
          new.event_sequence,
          new.epistemic_status,
          new.governance_status,
          new.reason_hash,
          new.created_by_actor_id
        )
        and request.target_content_hash = neokai.current_target_hash(
          'source',
          new.source_id
        )
    )
    into has_human_approval;
    if not has_human_approval then
      raise exception 'approved source state requires a human decision'
        using errcode = '55000';
    end if;
  elsif new.approval_decision_id is not null then
    raise exception 'source state approval evidence is not applicable'
      using errcode = '55000';
  end if;
  new.created_at := clock_timestamp();
  return new;
end
$$;

create trigger source_state_events_validate
before insert on neokai.source_state_events
for each row
execute function neokai.validate_source_state_event();

create function neokai.prepare_source_revision()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, neokai
as $$
declare
  source_mission_id uuid;
  current_revision_id uuid;
  current_revision_number bigint;
  approval_is_valid boolean;
begin
  select source.mission_id
  into source_mission_id
  from neokai.sources as source
  where source.id = new.source_id
  for share;
  if source_mission_id is null then
    raise exception 'source revision requires an existing source'
      using errcode = '23503';
  end if;
  perform pg_advisory_xact_lock(
    hashtextextended(source_mission_id::text, 11)
  );
  select revision.id, revision.revision_number
  into current_revision_id, current_revision_number
  from neokai.source_revisions as revision
  where revision.source_id = new.source_id
  order by revision.revision_number desc, revision.created_at desc, revision.id
  limit 1;
  if current_revision_id is null then
    if new.revision_number <> 1 or new.supersedes_revision_id is not null then
      raise exception 'first source revision must start at revision one'
        using errcode = '55000';
    end if;
  elsif new.revision_number <> current_revision_number + 1
    or new.supersedes_revision_id is distinct from current_revision_id then
    raise exception 'source revision must succeed the current source head'
      using errcode = '55000';
  end if;
  new.proposal_hash := neokai.source_revision_proposal_hash(
    new.source_id,
    new.created_by_actor_id,
    new.revision_number,
    new.revision_key_hash,
    new.content,
    new.epistemic_status,
    new.governance_status,
    new.supersedes_revision_id
  );
  if new.governance_status = 'approved' then
    if current_revision_id is null then
      if new.approval_decision_id is not null then
        raise exception 'first approved revision requires bootstrap evidence'
          using errcode = '55000';
      end if;
      perform neokai.assert_human_bootstrap(
        new.created_by_actor_id,
        new.bootstrap_evidence_hash
      );
    else
      if new.bootstrap_evidence_hash is not null
        or new.approval_decision_id is null then
        raise exception 'approved successor requires an approval decision'
          using errcode = '55000';
      end if;
      select exists (
        select 1
        from neokai.approval_decisions as decision
        join neokai.approval_requests as request
          on request.id = decision.approval_request_id
        where decision.id = new.approval_decision_id
          and decision.outcome = 'approve'
          and request.target_kind = 'source_revision'
          and request.target_id = current_revision_id
          and request.authorized_actor_id = new.created_by_actor_id
          and request.diff_hash = new.proposal_hash
          and request.target_content_hash = (
            select revision.canonical_hash
            from neokai.source_revisions as revision
            where revision.id = current_revision_id
          )
      )
      into approval_is_valid;
      if not approval_is_valid then
        raise exception 'source revision approval provenance is invalid'
          using errcode = '55000';
      end if;
    end if;
  elsif new.approval_decision_id is not null
    or new.bootstrap_evidence_hash is not null then
    raise exception 'non-approved revision cannot carry approval evidence'
      using errcode = '55000';
  end if;
  new.created_at := clock_timestamp();
  new.canonical_hash := neokai.canonical_sha256(
    jsonb_build_object(
      'source_id', new.source_id,
      'created_by_actor_id', new.created_by_actor_id,
      'revision_number', new.revision_number,
      'revision_key_hash', new.revision_key_hash,
      'proposal_hash', new.proposal_hash,
      'content', new.content,
      'epistemic_status', new.epistemic_status,
      'governance_status', new.governance_status,
      'approval_decision_id', new.approval_decision_id,
      'bootstrap_evidence_hash', new.bootstrap_evidence_hash,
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

create function neokai.mission_state_snapshot(target_mission_id uuid)
returns jsonb
language sql
stable
strict
set search_path = pg_catalog, neokai
as $$
  select jsonb_build_object(
    'mission_id', mission.id,
    'created_by_actor_id', mission.created_by_actor_id,
    'version', mission.version,
    'content_hash', mission.content_hash,
    'bootstrap_evidence_hash', mission.bootstrap_evidence_hash,
    'state_event_id', latest.id,
    'state_event_sequence', latest.event_sequence,
    'state_reason_hash', latest.reason_hash,
    'state_approval_decision_id', latest.approval_decision_id,
    'epistemic_status', coalesce(
      latest.epistemic_status,
      mission.epistemic_status
    ),
    'governance_status', coalesce(
      latest.governance_status,
      mission.governance_status
    )
  )
  from neokai.missions as mission
  left join lateral (
    select
      event.id,
      event.event_sequence,
      event.reason_hash,
      event.approval_decision_id,
      event.epistemic_status,
      event.governance_status
    from neokai.mission_state_events as event
    where event.mission_id = mission.id
    order by event.event_sequence desc
    limit 1
  ) as latest on true
  where mission.id = target_mission_id
$$;

create function neokai.source_state_snapshot(target_source_id uuid)
returns jsonb
language sql
stable
strict
set search_path = pg_catalog, neokai
as $$
  select jsonb_build_object(
    'source_id', source.id,
    'mission_id', source.mission_id,
    'created_by_actor_id', source.created_by_actor_id,
    'version', source.version,
    'content_hash', source.content_hash,
    'bootstrap_evidence_hash', source.bootstrap_evidence_hash,
    'state_event_id', latest.id,
    'state_event_sequence', latest.event_sequence,
    'state_reason_hash', latest.reason_hash,
    'state_approval_decision_id', latest.approval_decision_id,
    'epistemic_status', coalesce(
      latest.epistemic_status,
      source.epistemic_status
    ),
    'governance_status', coalesce(
      latest.governance_status,
      source.governance_status
    )
  )
  from neokai.sources as source
  left join lateral (
    select
      event.id,
      event.event_sequence,
      event.reason_hash,
      event.approval_decision_id,
      event.epistemic_status,
      event.governance_status
    from neokai.source_state_events as event
    where event.source_id = source.id
    order by event.event_sequence desc
    limit 1
  ) as latest on true
  where source.id = target_source_id
$$;

create function neokai.current_source_revision_id(target_source_id uuid)
returns uuid
language sql
stable
strict
set search_path = pg_catalog, neokai
as $$
  select revision.id
  from neokai.source_revisions as revision
  where revision.source_id = target_source_id
  order by revision.revision_number desc, revision.created_at desc, revision.id
  limit 1
$$;

create function neokai.source_revision_vector(revision_ids uuid[])
returns jsonb
language sql
stable
strict
set search_path = pg_catalog, neokai
as $$
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'revision_id', revision.id,
        'source_id', source.id,
        'source_state', neokai.source_state_snapshot(source.id),
        'revision_number', revision.revision_number,
        'canonical_hash', revision.canonical_hash,
        'epistemic_status', revision.epistemic_status,
        'governance_status', revision.governance_status
      )
      order by source.id, revision.id
    ),
    '[]'::jsonb
  )
  from unnest(revision_ids) as requested(id)
  join neokai.source_revisions as revision
    on revision.id = requested.id
  join neokai.sources as source
    on source.id = revision.source_id
$$;

create function neokai.authoritative_source_state(target_mission_id uuid)
returns jsonb
language sql
stable
strict
set search_path = pg_catalog, neokai
as $$
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'source_state', neokai.source_state_snapshot(source.id),
        'head_revision', case
          when revision.id is null then null
          else jsonb_build_object(
            'revision_id', revision.id,
            'revision_number', revision.revision_number,
            'canonical_hash', revision.canonical_hash,
            'epistemic_status', revision.epistemic_status,
            'governance_status', revision.governance_status
          )
        end
      )
      order by source.id
    ),
    '[]'::jsonb
  )
  from neokai.sources as source
  left join lateral (
    select head.*
    from neokai.source_revisions as head
    where head.source_id = source.id
    order by head.revision_number desc, head.created_at desc, head.id
    limit 1
  ) as revision on true
  where source.mission_id = target_mission_id
$$;

create function neokai.authoritative_source_state_hash(
  target_mission_id uuid
)
returns text
language sql
stable
strict
set search_path = pg_catalog, neokai
as $$
  select neokai.canonical_sha256(
    neokai.authoritative_source_state(target_mission_id)
  )
$$;

create function neokai.authoritative_approval_state(
  target_mission_id uuid
)
returns jsonb
language sql
stable
strict
set search_path = pg_catalog, neokai
as $$
  select jsonb_build_object(
    'mission', neokai.mission_state_snapshot(target_mission_id),
    'sources', neokai.authoritative_source_state(target_mission_id),
    'approval_requests', '[]'::jsonb
  )
$$;

create function neokai.authoritative_approval_state_hash(
  target_mission_id uuid
)
returns text
language sql
stable
strict
set search_path = pg_catalog, neokai
as $$
  select neokai.canonical_sha256(
    neokai.authoritative_approval_state(target_mission_id)
  )
$$;

create table neokai.context_packets (
  id uuid primary key default gen_random_uuid(),
  mission_id uuid not null references neokai.missions(id),
  actor_id uuid not null references neokai.actors(id),
  created_by_actor_id uuid not null references neokai.actors(id),
  git_commit_sha text not null,
  approved_source_revision_ids uuid[] not null,
  candidate_source_revision_ids uuid[] not null default '{}'::uuid[],
  approved_source_state_hash text not null,
  candidate_source_state_hash text not null,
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
  constraint context_packets_approved_source_hash check (
    approved_source_state_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint context_packets_candidate_source_hash check (
    candidate_source_state_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint context_packets_approval_hash check (
    approval_state_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint context_packets_canonical_hash check (
    canonical_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint context_packets_source_count check (
    cardinality(approved_source_revision_ids) > 0
  ),
  constraint context_packets_context_objects check (
    neokai.jsonb_has_only_keys(
      approval_state,
      array['mission', 'sources', 'approval_requests']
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
    or (
      candidate_context = '{}'::jsonb
      and cardinality(candidate_source_revision_ids) = 0
    )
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
  approved_invalid_count integer;
  candidate_invalid_count integer;
  combined_count integer;
  combined_distinct_count integer;
begin
  if new.approved_source_state_hash is not null
    or new.candidate_source_state_hash is not null
    or new.source_revision_state_hash is not null
    or new.approval_state <> '{}'::jsonb
    or new.approval_state_hash is not null
    or new.canonical_hash is not null then
    raise exception 'context packet derived state is server controlled'
      using errcode = '55000';
  end if;
  perform pg_advisory_xact_lock(
    hashtextextended(new.mission_id::text, 11)
  );
  new.created_at := clock_timestamp();
  new.expires_at := new.created_at + interval '6 hours';

  select
    count(*) filter (
      where revision.id is null
        or source.mission_id <> new.mission_id
        or neokai.current_source_revision_id(source.id) <> revision.id
        or revision.governance_status <> 'approved'
        or revision.epistemic_status not in ('observed', 'validated')
        or neokai.source_state_snapshot(source.id) ->> 'governance_status'
          <> 'approved'
        or neokai.source_state_snapshot(source.id) ->> 'epistemic_status'
          not in ('observed', 'validated')
    )
  into approved_invalid_count
  from unnest(new.approved_source_revision_ids) as requested(id)
  left join neokai.source_revisions as revision
    on revision.id = requested.id
  left join neokai.sources as source
    on source.id = revision.source_id;

  select
    count(*) filter (
      where revision.id is null
        or source.mission_id <> new.mission_id
        or neokai.current_source_revision_id(source.id) <> revision.id
        or (
          revision.governance_status = 'approved'
          and revision.epistemic_status in ('observed', 'validated')
          and neokai.source_state_snapshot(source.id)
            ->> 'governance_status' = 'approved'
          and neokai.source_state_snapshot(source.id)
            ->> 'epistemic_status' in ('observed', 'validated')
        )
    )
  into candidate_invalid_count
  from unnest(new.candidate_source_revision_ids) as requested(id)
  left join neokai.source_revisions as revision
    on revision.id = requested.id
  left join neokai.sources as source
    on source.id = revision.source_id;

  select count(*), count(distinct requested.id)
  into combined_count, combined_distinct_count
  from unnest(
    new.approved_source_revision_ids
    || new.candidate_source_revision_ids
  ) as requested(id);

  if approved_invalid_count <> 0
    or candidate_invalid_count <> 0
    or combined_count <> combined_distinct_count then
    raise exception 'context packet revision partitions are invalid'
      using errcode = '23514';
  end if;

  new.approved_source_state_hash := neokai.canonical_sha256(
    neokai.source_revision_vector(new.approved_source_revision_ids)
  );
  new.candidate_source_state_hash := neokai.canonical_sha256(
    neokai.source_revision_vector(new.candidate_source_revision_ids)
  );
  new.source_revision_state_hash :=
    neokai.authoritative_source_state_hash(new.mission_id);
  new.approval_state :=
    neokai.authoritative_approval_state(new.mission_id);
  new.approval_state_hash :=
    neokai.authoritative_approval_state_hash(new.mission_id);
  new.canonical_hash := neokai.canonical_sha256(
    jsonb_build_object(
      'mission_id', new.mission_id,
      'actor_id', new.actor_id,
      'created_by_actor_id', new.created_by_actor_id,
      'git_commit_sha', new.git_commit_sha,
      'approved_source_revision_ids',
        new.approved_source_revision_ids,
      'candidate_source_revision_ids',
        new.candidate_source_revision_ids,
      'approved_source_state_hash', new.approved_source_state_hash,
      'candidate_source_state_hash', new.candidate_source_state_hash,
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
  current_source_state_hash text;
  current_approval_state_hash text;
begin
  select *
  into packet
  from neokai.context_packets
  where id = packet_id;

  if not found then
    raise exception 'context packet not found'
      using errcode = '23503';
  end if;
  perform pg_advisory_xact_lock(
    hashtextextended(packet.mission_id::text, 11)
  );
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
  current_source_state_hash :=
    neokai.authoritative_source_state_hash(packet.mission_id);
  if packet.source_revision_state_hash <> current_source_state_hash then
    raise exception 'context packet authoritative source state is stale'
      using errcode = '55000';
  end if;
  current_approval_state_hash :=
    neokai.authoritative_approval_state_hash(packet.mission_id);
  if packet.approval_state_hash <> current_approval_state_hash then
    raise exception 'context packet authoritative approval state is stale'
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
  actions jsonb not null,
  artifacts jsonb not null,
  verification jsonb not null,
  external_changes jsonb not null,
  failures jsonb not null,
  next_state jsonb not null,
  authority_context jsonb not null,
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
  ),
  constraint run_receipts_evidence_shapes check (
    neokai.jsonb_array_objects_have_only_keys(
      actions,
      array['action', 'status', 'result_hash']
    )
    and neokai.jsonb_array_objects_have_only_keys(
      artifacts,
      array['artifact', 'artifact_hash', 'kind']
    )
    and neokai.jsonb_has_only_keys(
      verification,
      array['status', 'checks', 'summary_hash']
    )
    and neokai.jsonb_array_objects_have_only_keys(
      external_changes,
      array['system', 'change_hash', 'status']
    )
    and neokai.jsonb_array_objects_have_only_keys(
      failures,
      array['code', 'message_hash', 'retryable']
    )
    and neokai.jsonb_has_only_keys(
      next_state,
      array['state', 'state_hash', 'notes']
    )
    and neokai.jsonb_has_only_keys(
      authority_context,
      array[
        'actor_id',
        'context_packet_hash',
        'execution_grant_id',
        'risk_tier',
        'capability_key',
        'authority_snapshot_hash',
        'approval_actor_binding_id',
        'binding_verification_evidence_sha256',
        'binding_verification_method',
        'request_version',
        'approved_human_actor_ids',
        'authority_mode',
        'approval_policy_version',
        'required_quorum',
        'independent_review_required_before_execution',
        'review_timing',
        'single_human_exception_required',
        'single_human_exception_event_id'
      ]
    )
    and verification <> '{}'::jsonb
    and next_state <> '{}'::jsonb
    and authority_context <> '{}'::jsonb
  ),
  constraint run_receipts_evidence_safe check (
    neokai.payload_is_safe(actions)
    and neokai.payload_is_safe(artifacts)
    and neokai.payload_is_safe(verification)
    and neokai.payload_is_safe(external_changes)
    and neokai.payload_is_safe(failures)
    and neokai.payload_is_safe(next_state)
    and neokai.payload_is_safe(authority_context)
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
  authorization_risk neokai.risk_tier;
  authorization_capability text;
  authorization_snapshot_hash text;
  authorization_binding_id uuid;
  authorization_binding_evidence text;
  authorization_binding_method text;
  authorization_request_version bigint;
  authorization_approved_humans uuid[];
  authorization_mode neokai.authority_mode;
  authorization_policy_version text;
  authorization_required_quorum integer;
  authorization_independent_review boolean;
  authorization_review_timing text;
  authorization_exception_required boolean;
  authorization_exception_id uuid;
  expected_authority_context jsonb;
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
    if new.execution_authorization_id is not null then
      select
        grant_record.authority_snapshot_hash,
        grant_record.approval_actor_binding_id,
        grant_record.binding_verification_evidence_sha256,
        grant_record.binding_verification_method,
        grant_record.request_version,
        grant_record.approved_human_actor_ids,
        grant_record.authority_mode,
        grant_record.approval_policy_version,
        grant_record.required_quorum,
        grant_record.independent_review_required_before_execution,
        grant_record.review_timing,
        grant_record.single_human_exception_required,
        grant_record.single_human_exception_event_id,
        request.risk_tier,
        request.capability_key
      into
        authorization_snapshot_hash,
        authorization_binding_id,
        authorization_binding_evidence,
        authorization_binding_method,
        authorization_request_version,
        authorization_approved_humans,
        authorization_mode,
        authorization_policy_version,
        authorization_required_quorum,
        authorization_independent_review,
        authorization_review_timing,
        authorization_exception_required,
        authorization_exception_id,
        authorization_risk,
        authorization_capability
      from neokai.execution_authorizations as grant_record
      join neokai.approval_requests as request
        on request.id = grant_record.approval_request_id
      where grant_record.id = new.execution_authorization_id;
    end if;
    expected_authority_context := jsonb_build_object(
      'actor_id', new.actor_id,
      'context_packet_hash', new.context_packet_hash,
      'execution_grant_id', new.execution_authorization_id,
      'risk_tier', authorization_risk,
      'capability_key', authorization_capability,
      'authority_snapshot_hash', authorization_snapshot_hash,
      'approval_actor_binding_id', authorization_binding_id,
      'binding_verification_evidence_sha256',
        authorization_binding_evidence,
      'binding_verification_method', authorization_binding_method,
      'request_version', authorization_request_version,
      'approved_human_actor_ids', authorization_approved_humans,
      'authority_mode', authorization_mode,
      'approval_policy_version', authorization_policy_version,
      'required_quorum', authorization_required_quorum,
      'independent_review_required_before_execution',
        authorization_independent_review,
      'review_timing', authorization_review_timing,
      'single_human_exception_required', authorization_exception_required,
      'single_human_exception_event_id',
        authorization_exception_id
    );
    if new.authority_context <> '{}'::jsonb
      and new.authority_context <> expected_authority_context then
      raise exception 'run receipt submitted authority context mismatch'
        using errcode = '55000';
    end if;
    new.authority_context := expected_authority_context;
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
    new.authority_context := start_receipt.authority_context;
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
        is distinct from start_receipt.single_human_exception_event_id
      or new.authority_context <> start_receipt.authority_context then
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
      current_hash := neokai.canonical_sha256(
        neokai.mission_state_snapshot(target_id)
      );
    when 'source' then
      current_hash := neokai.canonical_sha256(
        neokai.source_state_snapshot(target_id)
      );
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

create function neokai.approval_target_mission_id(
  target_kind neokai.approval_target_kind,
  target_id uuid
)
returns uuid
language plpgsql
stable
security definer
set search_path = pg_catalog, neokai
as $$
declare
  target_mission_id uuid;
begin
  case target_kind
    when 'mission' then
      select mission.id into target_mission_id
      from neokai.missions as mission
      where mission.id = target_id;
    when 'source' then
      select source.mission_id into target_mission_id
      from neokai.sources as source
      where source.id = target_id;
    when 'source_revision' then
      select source.mission_id into target_mission_id
      from neokai.source_revisions as revision
      join neokai.sources as source
        on source.id = revision.source_id
      where revision.id = target_id;
    when 'context_packet' then
      select packet.mission_id into target_mission_id
      from neokai.context_packets as packet
      where packet.id = target_id;
  end case;
  return target_mission_id;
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
declare
  target_mission_id uuid;
begin
  target_mission_id :=
    neokai.approval_target_mission_id(target_kind, target_id);
  if target_mission_id is null then
    raise exception 'approval target not found'
      using errcode = '23503';
  end if;
  perform pg_advisory_xact_lock(
    hashtextextended(target_mission_id::text, 11)
  );
end
$$;

create function neokai.authority_snapshot_hash(
  request_version bigint,
  approved_human_actor_ids uuid[],
  required_quorum integer,
  independent_review_required_before_execution boolean,
  review_timing text,
  single_human_exception_required boolean,
  authority_mode neokai.authority_mode,
  approval_policy_version text
)
returns text
language sql
immutable
strict
set search_path = pg_catalog, neokai
as $$
  select neokai.canonical_sha256(
    jsonb_build_object(
      'request_version', request_version,
      'approved_human_actor_ids', approved_human_actor_ids,
      'required_quorum', required_quorum,
      'independent_review_required_before_execution',
        independent_review_required_before_execution,
      'review_timing', review_timing,
      'single_human_exception_required', single_human_exception_required,
      'authority_mode', authority_mode,
      'approval_policy_version', approval_policy_version
    )
  )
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
  request_version bigint not null default 1 check (request_version > 0),
  approved_human_actor_ids uuid[] not null,
  required_quorum integer not null,
  independent_review_required_before_execution boolean not null,
  review_timing text not null,
  authority_snapshot_hash text not null,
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
  constraint approval_requests_snapshot_hash check (
    authority_snapshot_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint approval_requests_review_timing check (
    review_timing in ('none', 'post_execution')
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
  packet_mission_id uuid;
  target_mission_id uuid;
  founder_id uuid;
  expected_review_timing text;
  expected_exception boolean;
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
  select id into founder_id
  from neokai.actors
  where actor_key = 'founder'
    and kind = 'human'
    and governance_status = 'approved';
  expected_exception := new.risk_tier = 'critical';
  expected_review_timing := case
    when expected_exception then 'post_execution'
    else 'none'
  end;
  if new.approved_human_actor_ids is null then
    new.approved_human_actor_ids := array[founder_id];
  end if;
  if new.required_quorum is null then
    new.required_quorum := 1;
  end if;
  if new.independent_review_required_before_execution is null then
    new.independent_review_required_before_execution := false;
  end if;
  if new.review_timing is null then
    new.review_timing := expected_review_timing;
  end if;
  if new.authority_snapshot_hash is null then
    new.authority_snapshot_hash := neokai.authority_snapshot_hash(
      new.request_version,
      new.approved_human_actor_ids,
      new.required_quorum,
      new.independent_review_required_before_execution,
      new.review_timing,
      expected_exception,
      new.authority_mode,
      new.approval_policy_version
    );
  end if;
  if founder_id is null
    or new.request_version <> 1
    or new.approved_human_actor_ids <> array[founder_id]
    or new.required_quorum <> 1
    or new.independent_review_required_before_execution
    or cardinality(new.approved_human_actor_ids) <> 1 then
    raise exception 'solo bootstrap authority snapshot requires sole approved founder'
      using errcode = '55000';
  end if;
  if new.review_timing <> expected_review_timing
    or new.authority_snapshot_hash <> neokai.authority_snapshot_hash(
      new.request_version,
      new.approved_human_actor_ids,
      new.required_quorum,
      new.independent_review_required_before_execution,
      new.review_timing,
      expected_exception,
      new.authority_mode,
      new.approval_policy_version
    ) then
    raise exception 'approval request authority snapshot mismatch'
      using errcode = '55000';
  end if;
  if neokai.required_risk_tier(new.target_kind, new.capability_key)
    is distinct from new.risk_tier then
    raise exception 'capability and risk tier are not authorized'
      using errcode = '55000';
  end if;
  select packet.mission_id
  into packet_mission_id
  from neokai.context_packets as packet
  where packet.id = new.context_packet_id;
  target_mission_id :=
    neokai.approval_target_mission_id(new.target_kind, new.target_id);
  if packet_mission_id is null
    or target_mission_id is null
    or packet_mission_id <> target_mission_id then
    raise exception 'approval request packet and target missions differ'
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
  actor_binding_verification_evidence_sha256 text not null,
  actor_binding_verification_method text not null,
  context_packet_id uuid not null references neokai.context_packets(id),
  context_packet_hash text not null,
  request_version bigint not null,
  approved_human_actor_ids uuid[] not null,
  authority_mode neokai.authority_mode not null,
  approval_policy_version text not null,
  required_quorum integer not null,
  independent_review_required_before_execution boolean not null,
  review_timing text not null,
  single_human_exception_required boolean not null,
  authority_snapshot_hash text not null,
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
  constraint approval_decisions_packet_hash check (
    context_packet_hash ~ '^[0-9a-f]{64}$'
  ),
  constraint approval_decisions_binding_evidence_hash check (
    actor_binding_verification_evidence_sha256 ~ '^[0-9a-f]{64}$'
  ),
  constraint approval_decisions_snapshot_hash check (
    authority_snapshot_hash ~ '^[0-9a-f]{64}$'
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
  packet neokai.context_packets%rowtype;
  request_mission_id uuid;
  actor_type neokai.actor_kind;
  actor_key_value text;
  actor_governance neokai.governance_status;
  binding neokai.actor_bindings%rowtype;
begin
  select * into request
  from neokai.approval_requests
  where id = new.approval_request_id
  for share;
  if not found then
    raise exception 'approval request not found'
      using errcode = '23503';
  end if;
  select * into packet
  from neokai.context_packets
  where id = new.context_packet_id;
  select mission_id into request_mission_id
  from neokai.context_packets
  where id = request.context_packet_id;
  if packet.id is null
    or packet.mission_id <> request_mission_id
    or new.context_packet_hash <> packet.canonical_hash then
    raise exception 'approval decision context binding mismatch'
      using errcode = '55000';
  end if;
  perform neokai.assert_context_packet_usable(
    packet.id,
    new.decided_by_actor_id,
    packet.canonical_hash,
    packet.git_commit_sha,
    packet.source_revision_state_hash,
    packet.approval_state_hash
  );

  select kind, actor_key, governance_status
  into actor_type, actor_key_value, actor_governance
  from neokai.actors
  where id = new.decided_by_actor_id;
  if actor_type is distinct from 'human'::neokai.actor_kind
    or actor_key_value is distinct from 'founder'
    or actor_governance is distinct from 'approved'::neokai.governance_status
    or new.decided_by_actor_id <> request.approved_human_actor_ids[1] then
    raise exception 'only the approved founder may create an approval decision'
      using errcode = '55000';
  end if;
  select binding_record.*
  into binding
  from neokai.actor_bindings as binding_record
  where binding_record.id = new.actor_binding_id
  for share;
  if binding.id is null
    or binding.actor_id <> new.decided_by_actor_id
    or binding.governance_status <> 'approved'
    or binding.verification_evidence_sha256 is null
    or binding.verification_method is null
    or binding.valid_from > clock_timestamp()
    or (
      binding.valid_until is not null
      and binding.valid_until <= clock_timestamp()
    ) then
    raise exception 'submitted human binding is not active and verified'
      using errcode = '55000';
  end if;
  if new.actor_binding_verification_evidence_sha256 is not null
    and new.actor_binding_verification_evidence_sha256
      <> binding.verification_evidence_sha256 then
    raise exception 'approval decision binding evidence mismatch'
      using errcode = '55000';
  end if;
  if new.actor_binding_verification_method is not null
    and new.actor_binding_verification_method <> binding.verification_method then
    raise exception 'approval decision binding method mismatch'
      using errcode = '55000';
  end if;
  new.actor_binding_verification_evidence_sha256 :=
    binding.verification_evidence_sha256;
  new.actor_binding_verification_method := binding.verification_method;
  if new.request_version is not null
    and new.request_version <> request.request_version
    or new.approved_human_actor_ids is not null
      and new.approved_human_actor_ids <> request.approved_human_actor_ids
    or new.authority_mode is not null
      and new.authority_mode <> request.authority_mode
    or new.approval_policy_version is not null
      and new.approval_policy_version <> request.approval_policy_version
    or new.required_quorum is not null
      and new.required_quorum <> request.required_quorum
    or new.independent_review_required_before_execution is not null
      and new.independent_review_required_before_execution
        <> request.independent_review_required_before_execution
    or new.review_timing is not null
      and new.review_timing <> request.review_timing
    or new.single_human_exception_required is not null
      and new.single_human_exception_required
        <> request.single_human_exception_required
    or new.authority_snapshot_hash is not null
      and new.authority_snapshot_hash <> request.authority_snapshot_hash then
    raise exception 'approval decision authority lineage mismatch'
      using errcode = '55000';
  end if;
  new.request_version := request.request_version;
  new.approved_human_actor_ids := request.approved_human_actor_ids;
  new.authority_mode := request.authority_mode;
  new.approval_policy_version := request.approval_policy_version;
  new.required_quorum := request.required_quorum;
  new.independent_review_required_before_execution :=
    request.independent_review_required_before_execution;
  new.review_timing := request.review_timing;
  new.single_human_exception_required := request.single_human_exception_required;
  new.authority_snapshot_hash := request.authority_snapshot_hash;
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

alter table neokai.source_revisions
add constraint source_revisions_approval_decision_fk
foreign key (approval_decision_id)
references neokai.approval_decisions(id);

alter table neokai.mission_state_events
add constraint mission_state_events_approval_decision_fk
foreign key (approval_decision_id)
references neokai.approval_decisions(id);

alter table neokai.source_state_events
add constraint source_state_events_approval_decision_fk
foreign key (approval_decision_id)
references neokai.approval_decisions(id);

create or replace function neokai.authoritative_approval_state(
  target_mission_id uuid
)
returns jsonb
language sql
stable
strict
set search_path = pg_catalog, neokai
as $$
  select jsonb_build_object(
    'mission', neokai.mission_state_snapshot(target_mission_id),
    'sources', neokai.authoritative_source_state(target_mission_id),
    'approval_requests', coalesce(
      (
        select jsonb_agg(
          jsonb_build_object(
            'request_id', request.id,
            'target_kind', request.target_kind,
            'target_id', request.target_id,
            'expected_target_version', request.expected_target_version,
            'target_content_hash', request.target_content_hash,
            'diff_hash', request.diff_hash,
            'risk_tier', request.risk_tier,
            'capability_key', request.capability_key,
            'request_version', request.request_version,
            'approved_human_actor_ids', request.approved_human_actor_ids,
            'authority_mode', request.authority_mode,
            'approval_policy_version', request.approval_policy_version,
            'required_quorum', request.required_quorum,
            'independent_review_required_before_execution',
              request.independent_review_required_before_execution,
            'review_timing', request.review_timing,
            'single_human_exception_required',
              request.single_human_exception_required,
            'authority_snapshot_hash', request.authority_snapshot_hash,
            'created_at', request.created_at,
            'expires_at', request.expires_at,
            'decision', case
              when decision.id is null then null
              else jsonb_build_object(
                'decision_id', decision.id,
                'outcome', decision.outcome,
                'context_packet_id', decision.context_packet_id,
                'context_packet_hash', decision.context_packet_hash,
                'actor_binding_id', decision.actor_binding_id,
                'binding_verification_evidence_sha256',
                  decision.actor_binding_verification_evidence_sha256,
                'binding_verification_method',
                  decision.actor_binding_verification_method,
                'authority_mode', decision.authority_mode,
                'approval_policy_version', decision.approval_policy_version,
                'required_quorum', decision.required_quorum,
                'independent_review_required_before_execution',
                  decision.independent_review_required_before_execution,
                'review_timing', decision.review_timing,
                'single_human_exception_required',
                  decision.single_human_exception_required,
                'authority_snapshot_hash', decision.authority_snapshot_hash,
                'single_human_exception_event_id',
                  decision.single_human_exception_event_id,
                'target_content_hash', decision.target_content_hash,
                'evidence_hash', decision.evidence_hash,
                'created_at', decision.created_at
              )
            end
          )
          order by request.id
        )
        from neokai.approval_requests as request
        join neokai.context_packets as packet
          on packet.id = request.context_packet_id
        left join neokai.approval_decisions as decision
          on decision.approval_request_id = request.id
        where packet.mission_id = target_mission_id
      ),
      '[]'::jsonb
    )
  )
$$;

create table neokai.execution_authorizations (
  id uuid primary key default gen_random_uuid(),
  approval_request_id uuid not null references neokai.approval_requests(id),
  approval_decision_id uuid not null unique
    references neokai.approval_decisions(id),
  authorized_actor_id uuid not null references neokai.actors(id),
  approval_actor_binding_id uuid not null references neokai.actor_bindings(id),
  binding_verification_evidence_sha256 text not null,
  binding_verification_method text not null,
  request_version bigint not null,
  approved_human_actor_ids uuid[] not null,
  authority_mode neokai.authority_mode not null,
  approval_policy_version text not null,
  required_quorum integer not null,
  independent_review_required_before_execution boolean not null,
  review_timing text not null,
  single_human_exception_required boolean not null,
  authority_snapshot_hash text not null,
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
  constraint execution_authorizations_binding_evidence_hash check (
    binding_verification_evidence_sha256 ~ '^[0-9a-f]{64}$'
  ),
  constraint execution_authorizations_snapshot_hash check (
    authority_snapshot_hash ~ '^[0-9a-f]{64}$'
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
  packet neokai.context_packets%rowtype;
  request_mission_id uuid;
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
  if new.approval_actor_binding_id is not null
      and new.approval_actor_binding_id <> decision.actor_binding_id
    or new.binding_verification_evidence_sha256 is not null
      and new.binding_verification_evidence_sha256
        <> decision.actor_binding_verification_evidence_sha256
    or new.binding_verification_method is not null
      and new.binding_verification_method
        <> decision.actor_binding_verification_method
    or new.request_version is not null
      and new.request_version <> decision.request_version
    or new.approved_human_actor_ids is not null
      and new.approved_human_actor_ids <> decision.approved_human_actor_ids
    or new.authority_mode is not null
      and new.authority_mode <> decision.authority_mode
    or new.approval_policy_version is not null
      and new.approval_policy_version <> decision.approval_policy_version
    or new.required_quorum is not null
      and new.required_quorum <> decision.required_quorum
    or new.independent_review_required_before_execution is not null
      and new.independent_review_required_before_execution
        <> decision.independent_review_required_before_execution
    or new.review_timing is not null
      and new.review_timing <> decision.review_timing
    or new.single_human_exception_required is not null
      and new.single_human_exception_required
        <> decision.single_human_exception_required
    or new.authority_snapshot_hash is not null
      and new.authority_snapshot_hash <> decision.authority_snapshot_hash
    or new.single_human_exception_event_id is not null
      and new.single_human_exception_event_id
        is distinct from decision.single_human_exception_event_id then
    raise exception 'execution authorization authority lineage mismatch'
      using errcode = '55000';
  end if;
  new.approval_actor_binding_id := decision.actor_binding_id;
  new.binding_verification_evidence_sha256 :=
    decision.actor_binding_verification_evidence_sha256;
  new.binding_verification_method := decision.actor_binding_verification_method;
  new.request_version := decision.request_version;
  new.approved_human_actor_ids := decision.approved_human_actor_ids;
  new.authority_mode := decision.authority_mode;
  new.approval_policy_version := decision.approval_policy_version;
  new.required_quorum := decision.required_quorum;
  new.independent_review_required_before_execution :=
    decision.independent_review_required_before_execution;
  new.review_timing := decision.review_timing;
  new.single_human_exception_required := decision.single_human_exception_required;
  new.authority_snapshot_hash := decision.authority_snapshot_hash;
  new.single_human_exception_event_id := decision.single_human_exception_event_id;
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
  perform neokai.lock_approval_target(request.target_kind, request.target_id);
  if neokai.current_target_version(request.target_kind, request.target_id)
    is distinct from request.expected_target_version
    or neokai.current_target_hash(request.target_kind, request.target_id)
    is distinct from request.target_content_hash then
    raise exception 'target drift invalidates execution authorization'
      using errcode = '55000';
  end if;
  select * into packet
  from neokai.context_packets
  where id = new.context_packet_id;
  select mission_id into request_mission_id
  from neokai.context_packets
  where id = request.context_packet_id;
  if packet.id is null
    or packet.mission_id <> request_mission_id
    or new.context_packet_hash <> packet.canonical_hash then
    raise exception 'execution authorization context binding mismatch'
      using errcode = '55000';
  end if;
  perform neokai.assert_context_packet_usable(
    packet.id,
    request.authorized_actor_id,
    packet.canonical_hash,
    packet.git_commit_sha,
    packet.source_revision_state_hash,
    packet.approval_state_hash
  );
  if new.expires_at > packet.expires_at then
    raise exception 'execution authorization cannot outlive context packet'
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
  perform neokai.assert_context_packet_usable(
    authorization_record.context_packet_id,
    request.authorized_actor_id,
    expected_context_packet_hash,
    expected_git_commit_sha,
    expected_source_revision_state_hash,
    expected_approval_state_hash
  );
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
    if new.single_human_exception_event_id is not null
      and new.single_human_exception_event_id is distinct from (
        select single_human_exception_event_id
        from neokai.execution_authorizations
        where id = new.execution_authorization_id
      ) then
      raise exception 'run receipt exception lineage mismatch'
        using errcode = '55000';
    end if;
    select authorization_record.single_human_exception_event_id
    into new.single_human_exception_event_id
    from neokai.execution_authorizations as authorization_record
    where authorization_record.id = new.execution_authorization_id;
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

create trigger run_receipts_a_authorization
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
execute function neokai.advance_mission_version();

create trigger missions_no_delete
before delete on neokai.missions
for each row
execute function neokai.reject_physical_delete();

create trigger sources_version
before update on neokai.sources
for each row
execute function neokai.advance_source_version();

create trigger sources_no_delete
before delete on neokai.sources
for each row
execute function neokai.reject_physical_delete();

create trigger source_revisions_append_only
before update or delete on neokai.source_revisions
for each row
execute function neokai.reject_append_only_mutation();

create trigger mission_state_events_append_only
before update or delete on neokai.mission_state_events
for each row
execute function neokai.reject_append_only_mutation();

create trigger source_state_events_append_only
before update or delete on neokai.source_state_events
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
alter table neokai.mission_state_events enable row level security;
alter table neokai.source_state_events enable row level security;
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
