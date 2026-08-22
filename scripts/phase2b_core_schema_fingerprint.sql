with
enum_contract as (
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'type', type_name.typname,
        'label', enum_value.enumlabel,
        'order', enum_value.enumsortorder
      )
      order by type_name.typname collate "C", enum_value.enumsortorder
    ),
    '[]'::jsonb
  ) as value
  from pg_catalog.pg_type as type_name
  join pg_catalog.pg_namespace as namespace
    on namespace.oid = type_name.typnamespace
  join pg_catalog.pg_enum as enum_value
    on enum_value.enumtypid = type_name.oid
  where namespace.nspname = 'neokai'
),
relation_contract as (
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'name', relation.relname,
        'kind', relation.relkind,
        'rls', relation.relrowsecurity,
        'force_rls', relation.relforcerowsecurity
      )
      order by relation.relname collate "C"
    ),
    '[]'::jsonb
  ) as value
  from pg_catalog.pg_class as relation
  join pg_catalog.pg_namespace as namespace
    on namespace.oid = relation.relnamespace
  where namespace.nspname = 'neokai'
    and relation.relkind in ('r', 'v')
),
column_contract as (
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'table', columns.table_name,
        'position', columns.ordinal_position,
        'name', columns.column_name,
        'data_type', columns.data_type,
        'udt_schema', columns.udt_schema,
        'udt_name', columns.udt_name,
        'nullable', columns.is_nullable
      )
      order by columns.table_name collate "C", columns.ordinal_position
    ),
    '[]'::jsonb
  ) as value
  from information_schema.columns
  where columns.table_schema = 'neokai'
),
constraint_contract as (
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'table', relation.relname,
        'name', constraint_name.conname,
        'type', constraint_name.contype,
        'columns', to_jsonb(constraint_name.conkey),
        'referenced_columns', to_jsonb(constraint_name.confkey),
        'referenced_table', referenced_relation.relname,
        'deferrable', constraint_name.condeferrable,
        'initially_deferred', constraint_name.condeferred,
        'validated', constraint_name.convalidated
      )
      order by
        relation.relname collate "C",
        constraint_name.conname collate "C"
    ),
    '[]'::jsonb
  ) as value
  from pg_catalog.pg_constraint as constraint_name
  join pg_catalog.pg_class as relation
    on relation.oid = constraint_name.conrelid
  join pg_catalog.pg_namespace as namespace
    on namespace.oid = relation.relnamespace
  left join pg_catalog.pg_class as referenced_relation
    on referenced_relation.oid = constraint_name.confrelid
  where namespace.nspname = 'neokai'
),
index_contract as (
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'table', table_relation.relname,
        'name', index_relation.relname,
        'columns', index_metadata.indkey::text,
        'unique', index_metadata.indisunique,
        'primary', index_metadata.indisprimary,
        'exclusion', index_metadata.indisexclusion,
        'has_predicate', index_metadata.indpred is not null
      )
      order by
        table_relation.relname collate "C",
        index_relation.relname collate "C"
    ),
    '[]'::jsonb
  ) as value
  from pg_catalog.pg_index as index_metadata
  join pg_catalog.pg_class as index_relation
    on index_relation.oid = index_metadata.indexrelid
  join pg_catalog.pg_class as table_relation
    on table_relation.oid = index_metadata.indrelid
  join pg_catalog.pg_namespace as namespace
    on namespace.oid = table_relation.relnamespace
  where namespace.nspname = 'neokai'
),
function_contract as (
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'name', procedure.proname,
        'arguments', pg_get_function_identity_arguments(procedure.oid),
        'result', pg_get_function_result(procedure.oid),
        'language', language.lanname,
        'kind', procedure.prokind,
        'volatility', procedure.provolatile,
        'security_definer', procedure.prosecdef,
        'strict', procedure.proisstrict,
        'config', to_jsonb(procedure.proconfig),
        'source', procedure.prosrc
      )
      order by
        procedure.proname collate "C",
        pg_get_function_identity_arguments(procedure.oid) collate "C"
    ),
    '[]'::jsonb
  ) as value
  from pg_catalog.pg_proc as procedure
  join pg_catalog.pg_namespace as namespace
    on namespace.oid = procedure.pronamespace
  join pg_catalog.pg_language as language
    on language.oid = procedure.prolang
  where namespace.nspname = 'neokai'
),
trigger_contract as (
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'table', relation.relname,
        'name', trigger_name.tgname,
        'type', trigger_name.tgtype,
        'function', procedure.proname
      )
      order by
        relation.relname collate "C",
        trigger_name.tgname collate "C"
    ),
    '[]'::jsonb
  ) as value
  from pg_catalog.pg_trigger as trigger_name
  join pg_catalog.pg_class as relation
    on relation.oid = trigger_name.tgrelid
  join pg_catalog.pg_namespace as namespace
    on namespace.oid = relation.relnamespace
  join pg_catalog.pg_proc as procedure
    on procedure.oid = trigger_name.tgfoid
  where namespace.nspname = 'neokai'
    and not trigger_name.tgisinternal
),
view_contract as (
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'name', relation.relname
      )
      order by relation.relname collate "C"
    ),
    '[]'::jsonb
  ) as value
  from pg_catalog.pg_class as relation
  join pg_catalog.pg_namespace as namespace
    on namespace.oid = relation.relnamespace
  where namespace.nspname = 'neokai'
    and relation.relkind = 'v'
)
select encode(
  extensions.digest(
    convert_to(
      jsonb_build_object(
        'enums', enum_contract.value,
        'relations', relation_contract.value,
        'columns', column_contract.value,
        'constraints', constraint_contract.value,
        'indexes', index_contract.value,
        'functions', function_contract.value,
        'triggers', trigger_contract.value,
        'views', view_contract.value
      )::text,
      'UTF8'
    ),
    'sha256'
  ),
  'hex'
)
from
  enum_contract,
  relation_contract,
  column_contract,
  constraint_contract,
  index_contract,
  function_contract,
  trigger_contract,
  view_contract;
