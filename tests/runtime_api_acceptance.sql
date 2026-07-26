set search_path = scaler, public, extensions;

begin;

do $$
begin
  if has_function_privilege('anon', 'public.scaler_whoami()', 'EXECUTE')
     or has_function_privilege('anon', 'public.scaler_query_approved(text, integer)', 'EXECUTE')
     or has_function_privilege(
       'anon',
       'public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz)',
       'EXECUTE'
     ) then
    raise exception 'anon retained direct runtime RPC execution';
  end if;

  if not has_function_privilege('authenticated', 'public.scaler_whoami()', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.scaler_query_approved(text, integer)', 'EXECUTE')
     or has_function_privilege(
       'authenticated',
       'public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz)',
       'EXECUTE'
     ) then
    raise exception 'authenticated runtime RPC privileges are not least-privilege';
  end if;

  if has_function_privilege('service_role', 'public.scaler_whoami()', 'EXECUTE')
     or has_function_privilege('service_role', 'public.scaler_query_approved(text, integer)', 'EXECUTE')
     or not has_function_privilege(
       'service_role',
       'public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz)',
       'EXECUTE'
     ) then
    raise exception 'service-role runtime RPC privileges are not least-privilege';
  end if;
end;
$$;

create schema auth;
create table auth.users (id uuid primary key);
create table auth.sessions (
  id uuid primary key,
  user_id uuid not null references auth.users (id)
);
create schema storage;
create table storage.objects (bucket_id text not null, name text not null, primary key (bucket_id, name));

insert into auth.users values
  ('e6000000-0000-0000-0000-000000000001'),
  ('e6000000-0000-0000-0000-000000000002'),
  ('e6000000-0000-0000-0000-000000000003'),
  ('e6000000-0000-0000-0000-000000000099');

insert into auth.sessions values
  ('e6050000-0000-0000-0000-000000000001', 'e6000000-0000-0000-0000-000000000001'),
  ('e6050000-0000-0000-0000-000000000002', 'e6000000-0000-0000-0000-000000000002'),
  ('e6050000-0000-0000-0000-000000000003', 'e6000000-0000-0000-0000-000000000003'),
  ('e6050000-0000-0000-0000-000000000099', 'e6000000-0000-0000-0000-000000000099');

insert into scaler.actors values (
  '00000000-0000-0000-0000-000000000101', 'agent',
  'Vernier Notion Collector', 'notion_collector',
  '00000000-0000-0000-0000-000000000002'
);

insert into scaler.actor_auth_bindings values
  ('e6100000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001',
   'e6000000-0000-0000-0000-000000000001', 'supabase_auth',
   '2026-01-01T00:00:00Z', '2026-12-31T00:00:00Z', '00000000-0000-0000-0000-000000000003',
   repeat('1', 64), 'Acceptance CEO binding.'),
  ('e6100000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000002',
   'e6000000-0000-0000-0000-000000000002', 'supabase_auth',
   '2026-01-01T00:00:00Z', '2026-12-31T00:00:00Z', '00000000-0000-0000-0000-000000000003',
   repeat('2', 64), 'Acceptance CTO binding.'),
  ('e6100000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000003',
   'e6000000-0000-0000-0000-000000000003', 'supabase_auth',
   '2026-01-01T00:00:00Z', '2026-12-31T00:00:00Z', '00000000-0000-0000-0000-000000000003',
   repeat('3', 64), 'Acceptance security binding.');

select set_config('scaler.acceptance_actor_binding_mode', 'enforce', false);

insert into scaler.governance_transitions values (
  'e6200000-0000-0000-0000-000000000001',
  'CapabilityGrant:e6300000-0000-0000-0000-000000000001',
  'candidate', 'approved',
  '00000000-0000-0000-0000-000000000002',
  '00000000-0000-0000-0000-000000000002',
  'e6200000-0000-0000-0000-000000000002',
  '2026-07-26T00:00:00Z', '2026-07-26T00:05:00Z',
  'Allow CTO approved-current query after CEO cross-review.', 'PASS'
);

select set_config('request.jwt.claims',
  '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000001","session_id":"e6050000-0000-0000-0000-000000000001"}', false);
insert into scaler.approval_votes (
  approval_vote_id, transition_id, approver_actor_id, approver_role,
  outcome, satisfies_requirement_keys, decided_at, rationale
) values (
  'e6210000-0000-0000-0000-000000000001',
  'e6200000-0000-0000-0000-000000000001',
  '00000000-0000-0000-0000-000000000001', 'ceo', 'approve', array['representative'],
  '2026-07-26T00:03:00Z', 'CEO cross-reviews the CTO-owned query grant.'
);

select set_config('request.jwt.claims',
  '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000002","session_id":"e6050000-0000-0000-0000-000000000002"}', false);
insert into scaler.approval_votes (
  approval_vote_id, transition_id, approver_actor_id, approver_role,
  outcome, satisfies_requirement_keys, decided_at, rationale
) values (
  'e6210000-0000-0000-0000-000000000002',
  'e6200000-0000-0000-0000-000000000001',
  '00000000-0000-0000-0000-000000000002', 'cto', 'approve', array['owner'],
  '2026-07-26T00:04:00Z', 'CTO accepts the constrained query grant.'
);

insert into scaler.capability_grants values (
  'e6300000-0000-0000-0000-000000000001',
  '00000000-0000-0000-0000-000000000002', 'query',
  '{"scope":"approved_current"}', 'approved_current_only',
  '2026-01-01T00:00:00Z', '2026-12-31T00:00:00Z',
  'e6200000-0000-0000-0000-000000000002',
  'e6200000-0000-0000-0000-000000000001', 'active'
);

set constraints all immediate;

do $$
declare
  identity jsonb;
  result jsonb;
begin
  identity := public.scaler_whoami();
  if identity ->> 'actor_role' <> 'cto' then
    raise exception 'bound CTO identity was not resolved';
  end if;
  result := public.scaler_query_approved('', 20);
  if result ->> 'scope' <> 'approved_current'
     or (result ->> 'returned_row_count')::integer <> 0
     or (select count(*) from scaler.runtime_query_executions) <> 1 then
    raise exception 'approved-current empty query was not audited exactly once';
  end if;
end;
$$;

delete from auth.sessions
where id = 'e6050000-0000-0000-0000-000000000002';

do $$
begin
  begin
    perform public.scaler_whoami();
    raise exception 'logged-out session unexpectedly resolved a bound actor';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.scaler_query_approved('', 20);
    raise exception 'logged-out session unexpectedly queried approved knowledge';
  exception when insufficient_privilege then null;
  end;
  begin
    perform scaler.require_request_actor_binding(
      '00000000-0000-0000-0000-000000000002'
    );
    raise exception 'logged-out session unexpectedly passed approval identity validation';
  exception when insufficient_privilege then null;
  end;
  if (select count(*) from scaler.runtime_query_executions) <> 1 then
    raise exception 'rejected logged-out query unexpectedly created an audit row';
  end if;
end;
$$;

select set_config('request.jwt.claims',
  '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000002"}', false);
do $$
begin
  begin
    perform public.scaler_whoami();
    raise exception 'JWT without session_id unexpectedly resolved a bound actor';
  exception when insufficient_privilege then null;
  end;
end;
$$;

select set_config('request.jwt.claims',
  '{"role":"authenticated","sub":"e6000000-0000-0000-0000-000000000099","session_id":"e6050000-0000-0000-0000-000000000099"}', false);
do $$
begin
  begin
    perform public.scaler_query_approved('', 20);
    raise exception 'unbound user unexpectedly queried approved knowledge';
  exception when insufficient_privilege then null;
  end;
end;
$$;

insert into storage.objects values (
  'knowledge-artifacts-private',
  'notion/3768d020-f54e-8067-940a-c6a23ea933a1/e6400000-0000-0000-0000-000000000001/'
    || repeat('a', 64) || '.json'
);

select set_config('request.jwt.claims', '{"role":"service_role"}', false);

do $$
declare
  first_result jsonb;
  duplicate_result jsonb;
begin
  first_result := public.scaler_ingest_notion_page(
    '3768d020-f54e-80b2-bb6d-000bcf0ec06f',
    'e6400000-0000-0000-0000-000000000001',
    repeat('a', 64), 10,
    'notion/3768d020-f54e-8067-940a-c6a23ea933a1/e6400000-0000-0000-0000-000000000001/'
      || repeat('a', 64) || '.json',
    '2026-07-26T00:10:00Z', '2026-07-26T00:11:00Z'
  );
  duplicate_result := public.scaler_ingest_notion_page(
    '3768d020-f54e-80b2-bb6d-000bcf0ec06f',
    'e6400000-0000-0000-0000-000000000001',
    repeat('a', 64), 10,
    'notion/3768d020-f54e-8067-940a-c6a23ea933a1/e6400000-0000-0000-0000-000000000001/'
      || repeat('a', 64) || '.json',
    '2026-07-26T00:10:00Z', '2026-07-26T00:11:00Z'
  );
  if first_result ->> 'status' <> 'ingested'
     or duplicate_result ->> 'status' <> 'duplicate'
     or (select count(*) from scaler.sources
         where source_system = 'notion'
           and original_locator like '%/e6400000-0000-0000-0000-000000000001') <> 1
     or (select count(*) from scaler.source_revisions) <> 21
     or (select count(*) from scaler.notion_ingestion_access_decisions) <> 1 then
    raise exception 'Notion ingestion mismatch: first=% duplicate=% notion_sources=% revisions=% decisions=%',
      first_result ->> 'status', duplicate_result ->> 'status',
      (select count(*) from scaler.sources where source_system = 'notion'),
      (select count(*) from scaler.source_revisions),
      (select count(*) from scaler.notion_ingestion_access_decisions);
  end if;
end;
$$;

do $$
begin
  begin
    perform public.scaler_ingest_notion_page(
      'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
      'e6400000-0000-0000-0000-000000000002',
      repeat('b', 64), 10,
      'notion/3768d020-f54e-8067-940a-c6a23ea933a1/e6400000-0000-0000-0000-000000000002/'
        || repeat('b', 64) || '.json',
      '2026-07-26T00:10:00Z', '2026-07-26T00:11:00Z'
    );
    raise exception 'out-of-scope Notion data source unexpectedly ingested';
  exception when insufficient_privilege then null;
  end;
end;
$$;

do $$
begin
  begin
    update scaler.runtime_query_executions set returned_row_count = 1;
    raise exception 'runtime query audit unexpectedly mutated';
  exception when object_not_in_prerequisite_state then null;
  end;
end;
$$;

select
  'PASS' as runtime_api,
  (select count(*) from scaler.runtime_query_executions) as audited_queries,
  (select count(*) from scaler.notion_ingestion_access_decisions) as notion_reads,
  (select count(*) from scaler.sources where source_system = 'notion') as notion_sources;

rollback;
