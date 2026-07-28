set search_path = scaler, public, extensions;

create function scaler.retention_policy_approval_target_ref(
  p_retention_policy_version_id uuid,
  p_policy_document_hash text
) returns text
language sql
immutable
strict
set search_path = ''
as $$
  select 'RetentionPolicy:'
    || p_retention_policy_version_id::text
    || ':sha256:'
    || p_policy_document_hash
$$;

create function scaler.storage_backup_policy_approval_target_ref(
  p_storage_backup_policy_version_id uuid,
  p_policy_document_hash text
) returns text
language sql
immutable
strict
set search_path = ''
as $$
  select 'StorageBackupPolicy:'
    || p_storage_backup_policy_version_id::text
    || ':sha256:'
    || p_policy_document_hash
$$;

create or replace function scaler.validate_retention_policy_version() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.created_by_actor_id <> '00000000-0000-0000-0000-000000000001'::uuid
     or not scaler.governed_transition_approved(
       new.governance_transition_id,
       scaler.retention_policy_approval_target_ref(
         new.retention_policy_version_id,
         new.policy_document_hash
       ),
       '00000000-0000-0000-0000-000000000001'::uuid,
       array[
         '00000000-0000-0000-0000-000000000001'::uuid,
         '00000000-0000-0000-0000-000000000002'::uuid
       ]
     ) then
    raise exception 'retention policy requires CEO ownership and distinct CEO/CTO approval of its exact document hash'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create or replace function scaler.validate_storage_backup_policy_version() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.created_by_actor_id <> '00000000-0000-0000-0000-000000000001'::uuid
     or not scaler.governed_transition_approved(
       new.governance_transition_id,
       scaler.storage_backup_policy_approval_target_ref(
         new.storage_backup_policy_version_id,
         new.policy_document_hash
       ),
       '00000000-0000-0000-0000-000000000001'::uuid,
       array[
         '00000000-0000-0000-0000-000000000001'::uuid,
         '00000000-0000-0000-0000-000000000002'::uuid
       ]
     ) then
    raise exception 'storage backup policy requires CEO ownership and distinct CEO/CTO approval of its exact document hash'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function scaler.retention_policy_approval_target_ref(uuid, text)
  from public, anon, authenticated, service_role;
revoke all on function scaler.storage_backup_policy_approval_target_ref(uuid, text)
  from public, anon, authenticated, service_role;
revoke all on function scaler.validate_retention_policy_version()
  from public, anon, authenticated, service_role;
revoke all on function scaler.validate_storage_backup_policy_version()
  from public, anon, authenticated, service_role;

comment on function scaler.retention_policy_approval_target_ref(uuid, text) is
  'Approval target binding a retention policy UUID to the SHA-256 of the exact reviewed policy document.';
comment on function scaler.storage_backup_policy_approval_target_ref(uuid, text) is
  'Approval target binding a Storage backup policy UUID to the SHA-256 of the exact reviewed policy document.';
