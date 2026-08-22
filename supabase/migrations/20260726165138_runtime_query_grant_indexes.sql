set search_path = scaler, public, extensions;

create index runtime_query_grant_requests_actor_idx
on scaler.runtime_query_grant_requests (actor_id);

create index runtime_query_grant_requests_requester_idx
on scaler.runtime_query_grant_requests (requested_by_actor_id);

create index runtime_query_grant_requests_owner_idx
on scaler.runtime_query_grant_requests (responsible_owner_actor_id);

create index runtime_query_grant_confirmations_actor_idx
on scaler.runtime_query_grant_confirmations (actor_id);

create index runtime_query_grant_finalizations_actor_idx
on scaler.runtime_query_grant_finalizations (finalized_by_actor_id);

comment on index scaler.runtime_query_grant_requests_actor_idx is
  'Supports subject-scoped active and pending query-grant checks.';
comment on index scaler.runtime_query_grant_requests_requester_idx is
  'Supports governance audit traversal by authenticated requester.';
comment on index scaler.runtime_query_grant_requests_owner_idx is
  'Supports governance audit traversal by responsible owner.';
comment on index scaler.runtime_query_grant_confirmations_actor_idx is
  'Supports representative confirmation audits across requests.';
comment on index scaler.runtime_query_grant_finalizations_actor_idx is
  'Supports finalization audits by the session-bound representative.';
