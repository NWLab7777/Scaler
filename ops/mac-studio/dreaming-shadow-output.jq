.status == "succeeded" and
.stage == "shadow" and
.official_knowledge_mutation_count == 0 and
.candidate_write_count == 0 and
(.proposals | type == "array") and
all(.proposals[];
  (.dreaming_proposed_action_id | type == "string" and test("^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")) and
  (.repair_type == "trim_redundant_projection" or
    .repair_type == "rebuild_missing_projection" or
    .repair_type == "repair_broken_internal_reference" or
    .repair_type == "normalize_derived_metadata") and
  (.target_ref | type == "string" and length > 0) and
  (.target_kind | type == "string" and length > 0) and
  (.importance | type == "number" and . >= 30 and . <= 100) and
  (.confidentiality_active | type == "boolean") and
  (.legal_risk_active | type == "boolean") and
  (.edit_restriction_active | type == "boolean") and
  (.finance_scope | type == "boolean") and
  (.security_scope | type == "boolean") and
  (.independently_eligible == (
    .target_kind == "derived_candidate" and .importance <= 69 and
    (.confidentiality_active | not) and (.legal_risk_active | not) and
    (.edit_restriction_active | not) and (.finance_scope | not) and
    (.security_scope | not)
  )) and
  (.operation_outcome == (if .independently_eligible then "HOLD" else "BLOCK" end)) and
  .applied_to_candidate == false and
  .official_knowledge_mutation_count == 0 and
  (.proposed_payload_hash | type == "string" and test("^[0-9a-f]{64}$")) and
  (.proposed_at | type == "string" and length > 0) and
  (.rationale | type == "string" and length > 0) and
  (.importance < 70 or (.critical_error_proposal | type == "object"))
)
