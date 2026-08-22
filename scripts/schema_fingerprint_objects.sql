with constraint_rows as (
  select
    format('%s.%s.%s', namespace.nspname, relation.relname, constraint_definition.conname) as sort_key,
    md5(jsonb_build_object(
      'relation', format('%s.%s', namespace.nspname, relation.relname),
      'name', constraint_definition.conname,
      'type', constraint_definition.contype,
      'definition', pg_get_constraintdef(constraint_definition.oid, true),
      'validated', constraint_definition.convalidated,
      'deferrable', constraint_definition.condeferrable,
      'deferred', constraint_definition.condeferred
    )::text) as object_hash
  from pg_constraint constraint_definition
  join pg_class relation on relation.oid = constraint_definition.conrelid
  join pg_namespace namespace on namespace.oid = relation.relnamespace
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
    md5(jsonb_build_object(
      'identity', format(
        '%s.%s(%s)',
        namespace.nspname,
        procedure_definition.proname,
        pg_get_function_identity_arguments(procedure_definition.oid)
      ),
      'definition', pg_get_functiondef(procedure_definition.oid),
      'acl', coalesce(procedure_definition.proacl::text, '')
    )::text) as object_hash
  from pg_proc procedure_definition
  join pg_namespace namespace on namespace.oid = procedure_definition.pronamespace
  where namespace.nspname = 'scaler'
)
select jsonb_build_object(
  'constraints', coalesce((
    select jsonb_object_agg(sort_key, object_hash order by sort_key)
    from constraint_rows
  ), '{}'::jsonb),
  'functions', coalesce((
    select jsonb_object_agg(sort_key, object_hash order by sort_key)
    from function_rows
  ), '{}'::jsonb)
) as schema_object_hashes;
