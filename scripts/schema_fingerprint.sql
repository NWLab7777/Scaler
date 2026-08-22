with type_rows as (
  select
    format('%s.%s', namespace.nspname, type_definition.typname) as sort_key,
    jsonb_build_object(
      'name', format('%s.%s', namespace.nspname, type_definition.typname),
      'kind', type_definition.typtype,
      'enum_labels', coalesce((
        select jsonb_agg(enum_value.enumlabel order by enum_value.enumsortorder)
        from pg_enum enum_value
        where enum_value.enumtypid = type_definition.oid
      ), '[]'::jsonb)
    ) as payload
  from pg_type type_definition
  join pg_namespace namespace on namespace.oid = type_definition.typnamespace
  where namespace.nspname = 'scaler'
    and type_definition.typtype in ('d', 'e')
),
relation_rows as (
  select
    format('%s.%s', namespace.nspname, relation.relname) as sort_key,
    jsonb_build_object(
      'name', format('%s.%s', namespace.nspname, relation.relname),
      'kind', relation.relkind,
      'rls', relation.relrowsecurity,
      'forced_rls', relation.relforcerowsecurity,
      'acl', coalesce(relation.relacl::text, ''),
      'options', coalesce(relation.reloptions::text, '')
    ) as payload
  from pg_class relation
  join pg_namespace namespace on namespace.oid = relation.relnamespace
  where namespace.nspname = 'scaler'
    and relation.relkind in ('r', 'p', 'v', 'm', 'S')
),
column_rows as (
  select
    format('%s.%s.%05s', namespace.nspname, relation.relname, attribute.attnum) as sort_key,
    jsonb_build_object(
      'relation', format('%s.%s', namespace.nspname, relation.relname),
      'position', attribute.attnum,
      'name', attribute.attname,
      'type', format_type(attribute.atttypid, attribute.atttypmod),
      'not_null', attribute.attnotnull,
      'identity', attribute.attidentity,
      'generated', attribute.attgenerated,
      'default', coalesce(pg_get_expr(attribute_default.adbin, attribute_default.adrelid, true), '')
    ) as payload
  from pg_attribute attribute
  join pg_class relation on relation.oid = attribute.attrelid
  join pg_namespace namespace on namespace.oid = relation.relnamespace
  left join pg_attrdef attribute_default
    on attribute_default.adrelid = attribute.attrelid
   and attribute_default.adnum = attribute.attnum
  where namespace.nspname = 'scaler'
    and relation.relkind in ('r', 'p', 'v', 'm')
    and attribute.attnum > 0
    and not attribute.attisdropped
),
constraint_rows as (
  select
    format('%s.%s.%s', namespace.nspname, relation.relname, constraint_definition.conname) as sort_key,
    jsonb_build_object(
      'relation', format('%s.%s', namespace.nspname, relation.relname),
      'name', constraint_definition.conname,
      'type', constraint_definition.contype,
      'definition', pg_get_constraintdef(constraint_definition.oid, true),
      'validated', constraint_definition.convalidated,
      'deferrable', constraint_definition.condeferrable,
      'deferred', constraint_definition.condeferred
    ) as payload
  from pg_constraint constraint_definition
  join pg_class relation on relation.oid = constraint_definition.conrelid
  join pg_namespace namespace on namespace.oid = relation.relnamespace
  where namespace.nspname = 'scaler'
),
index_rows as (
  select
    format('%s.%s', namespace.nspname, index_relation.relname) as sort_key,
    jsonb_build_object(
      'name', format('%s.%s', namespace.nspname, index_relation.relname),
      'definition', pg_get_indexdef(index_relation.oid)
    ) as payload
  from pg_class index_relation
  join pg_namespace namespace on namespace.oid = index_relation.relnamespace
  join pg_index index_definition on index_definition.indexrelid = index_relation.oid
  where namespace.nspname = 'scaler'
),
function_rows as (
  select
    format(
      '%s.%s(%s)',
      namespace.nspname,
      procedure_definition.proname,
      pg_get_function_identity_arguments(procedure_definition.oid)
    ) as sort_key,
    jsonb_build_object(
      'identity', format(
        '%s.%s(%s)',
        namespace.nspname,
        procedure_definition.proname,
        pg_get_function_identity_arguments(procedure_definition.oid)
      ),
      'definition', pg_get_functiondef(procedure_definition.oid),
      'acl', coalesce(procedure_definition.proacl::text, '')
    ) as payload
  from pg_proc procedure_definition
  join pg_namespace namespace on namespace.oid = procedure_definition.pronamespace
  where namespace.nspname = 'scaler'
),
trigger_rows as (
  select
    format('%s.%s.%s', namespace.nspname, relation.relname, trigger_definition.tgname) as sort_key,
    jsonb_build_object(
      'relation', format('%s.%s', namespace.nspname, relation.relname),
      'name', trigger_definition.tgname,
      'definition', pg_get_triggerdef(trigger_definition.oid, true),
      'enabled', trigger_definition.tgenabled
    ) as payload
  from pg_trigger trigger_definition
  join pg_class relation on relation.oid = trigger_definition.tgrelid
  join pg_namespace namespace on namespace.oid = relation.relnamespace
  where namespace.nspname = 'scaler'
    and not trigger_definition.tgisinternal
),
policy_rows as (
  select
    format('%s.%s.%s', schemaname, tablename, policyname) as sort_key,
    jsonb_build_object(
      'relation', format('%s.%s', schemaname, tablename),
      'name', policyname,
      'permissive', permissive,
      'roles', roles,
      'command', cmd,
      'using', coalesce(qual, ''),
      'check', coalesce(with_check, '')
    ) as payload
  from pg_policies
  where schemaname = 'scaler'
),
fingerprint_rows as (
  select 'types'::text as category, sort_key, payload from type_rows
  union all
  select 'relations', sort_key, payload from relation_rows
  union all
  select 'columns', sort_key, payload from column_rows
  union all
  select 'constraints', sort_key, payload from constraint_rows
  union all
  select 'indexes', sort_key, payload from index_rows
  union all
  select 'functions', sort_key, payload from function_rows
  union all
  select 'triggers', sort_key, payload from trigger_rows
  union all
  select 'policies', sort_key, payload from policy_rows
)
select
  category,
  count(*) as object_count,
  md5(string_agg(payload::text, E'\n' order by sort_key)) as category_hash
from fingerprint_rows
group by category
order by category;
