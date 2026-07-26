set search_path = scaler, public, extensions;

alter table scaler.production_restore_requests
  validate constraint production_restore_requests_target_project_ref_check;
