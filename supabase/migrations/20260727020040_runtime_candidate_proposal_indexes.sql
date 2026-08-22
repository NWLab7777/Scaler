create index runtime_proposal_grant_requests_requester_idx
  on scaler.runtime_proposal_grant_requests (requested_by_actor_id, requested_at desc);

create index runtime_proposal_grant_requests_owner_idx
  on scaler.runtime_proposal_grant_requests (responsible_owner_actor_id, requested_at desc);

create index runtime_proposal_grant_confirmations_actor_idx
  on scaler.runtime_proposal_grant_confirmations (actor_id, confirmed_at desc);

create index runtime_proposal_grant_finalizations_actor_idx
  on scaler.runtime_proposal_grant_finalizations (finalized_by_actor_id, finalized_at desc);

create index runtime_knowledge_proposal_intents_grant_idx
  on scaler.runtime_knowledge_proposal_intents (capability_grant_id, prepared_at desc);

create index runtime_knowledge_proposals_grant_idx
  on scaler.runtime_knowledge_proposals (capability_grant_id, created_at desc);
