set search_path = scaler, public, extensions;

insert into scaler.export_relation_registry (
  relation_name, relation_scope, primary_key_columns, rationale
) values
  ('runtime_proposal_grant_requests', 'authoritative',
   array['runtime_proposal_grant_request_id'],
   'Human-owned requests for bounded candidate-proposal capability grants.'),
  ('runtime_proposal_grant_confirmations', 'authoritative',
   array['runtime_proposal_grant_confirmation_id'],
   'Payload-bound human decisions on candidate-proposal grant requests.'),
  ('runtime_proposal_grant_finalizations', 'authoritative',
   array['runtime_proposal_grant_finalization_id'],
   'Atomic finalization evidence for approved candidate-proposal grants.'),
  ('runtime_knowledge_proposal_intents', 'authoritative',
   array['runtime_knowledge_proposal_intent_id'],
   'Immutable prepared payloads for source-grounded candidate proposals.'),
  ('runtime_knowledge_proposals', 'authoritative',
   array['runtime_knowledge_proposal_id'],
   'Finalized candidate proposals with immutable provenance and artifact bindings.'),
  ('external_capture_authorizations', 'authoritative',
   array['external_capture_authorization_id'],
   'Human-governed connector scopes that separate visibility from capture consent.'),
  ('runtime_external_capture_events', 'authoritative',
   array['runtime_external_capture_event_id'],
   'Observed connector captures bound to an exact approved authorization and marker.'),
  ('runtime_knowledge_proposal_consents', 'authoritative',
   array['runtime_knowledge_proposal_consent_id'],
   'Payload-bound item-owner consent that advances one candidate to proposed.');

select scaler.validate_export_relation_registry();
