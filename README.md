# Scaler
### For Onboarding
Vernier 내부 직원들을 위한 공통 지식 그래프 서비스입니다.
모든 이가 하나의 청사진을 볼 수 있게끔 도와주는 역할이 돋보입니다.
추후 기능에 대한 자세한 정리가 진행될 예정이니, 그때 만나요 😘😘

Scaler is Vernier's private knowledge control ledger. Supabase-managed PostgreSQL is authoritative for identities, provenance, state, policy, and artifact metadata. Immutable source bytes use the private `knowledge-artifacts-private` Supabase Storage bucket; UI, search, vector, MCP, summary, and OKF Markdown outputs are rebuildable projections.

## Implemented scope

This branch implements AC01 source-grounded capture, AC02.1 approval lifecycle enforcement, AC02.2 MCP capability gating, AC02.3.1 Notion connector authorization, AC02.3.2 combined fixture registry validation, AC03 governed-evaluation lifecycle increments, AC04 temporal graph evolution, the AC04 fixture-manifest contract, and AC04 StructureDefinition lifecycle gates:

- an exact, registered 20-case corpus (`blueprint=5`, `decision=4`, `disagreement=3`, `operational=6`, `tacit=2`);
- one successful ingestion, immutable `SourceRevision`, typed bounded `SourceSpan`, schema-valid candidate extraction, and provenance lineage per case;
- content-addressed private Storage metadata and append-only PostgreSQL guards;
- separate human-attributed tacit records and AI interpretation candidates, with no promotion;
- an independently declared two-fixture tacit policy contract that retains both Actor attributions and sharing scopes, matches manifest counts/hashes/statuses, and observes candidate-only enforcement;
- an immutable resulting `GraphVersion` and exact manifest-versus-execution checks;
- an immutable approval policy table that unions importance-band, confidentiality, edit-restriction, legal, security, and finance requirements;
- exactly 3,840 registered matrix configurations and 7,680 deterministic decisions, split between complete-vote `ALLOW` and first-required-actor-omitted `DENY` runs;
- actor-deduplicated immutable votes, exact requirement-key mappings, CEO/CTO cross-review distinctness, immutable requirement snapshots, reproducible hashes, and zero target-state change on denial.
- exactly 40 MCP access fixtures spanning five capabilities, four grant states, and human/agent actors;
- immutable pre-retrieval `AccessDecision` records, zero `QueryExecution` and result rows on denial, and graph-state hash equality before/after every case;
- database-enforced prohibition on agent `approve` grants, including the nominal active cell as an audited blocked attempt with zero grant rows.
- exactly 12 Notion connector authorization fixtures: four successful reads inside the configured AI-security Database subtree, four denied out-of-scope reads returning zero rows, and four denied mutations producing zero Notion writes;
- immutable connector access decisions persisted before connector action, plus before/after authoritative-ledger fingerprints proving that every fixture leaves graph state unchanged.
- independently reproducible expected-value and result hashes for all 12 Notion fixtures, projected with the 7,680 approval decisions and 40 MCP cases into an exact 7,732-case AC02 registry.
- immutable, content-hashed `BlueprintVersion`, `DecisionTaxonomyVersion`, and `EvaluationPolicyVersion` records whose exact candidate-to-approved transition must carry distinct human CEO and CTO votes;
- source-resolving blueprint provenance, a closed decision taxonomy with an immutable rubric artifact, and an initial frozen evaluation policy with `0.90` overall and `1.00` critical blueprint-alignment thresholds;
- a jointly approved, immutable `threshold_selection_rule_v1` whose closed policy range fixes raw agreement at `0.80`–`0.95`, Fleiss kappa at `0.60`–`0.85`, blueprint alignment at `0.90`–`1.00`, and critical alignment at `1.00`, while preregistering two calibration sessions and a disjoint sealed holdout;
- database rejection of out-of-range thresholds, skipped/non-chronological policy successors, one-executive lifecycle approvals, false content hashes, and all update/delete attempts on the four governed version tables; threshold changes are accepted only as directly linked, jointly approved successor records.
- one immutable, preregistered `ScenarioSetVersion` declaring exactly 24 source-traceable scenarios bound to the effective blueprint, closed decision taxonomy, and immutable alignment rubric;
- a dedicated candidate-to-approved transition with distinct human CEO and CTO votes for every expected decision/escalation pair before preregistration, with deferred completeness enforcement and append-only history.
- a second distinct, valid 24-scenario calibration set plus exactly two completed blinded `EvaluationSession` records bound to the frozen policy and sealed scenario sets;
- four isolated `CleanSession` records and exactly 96 complete, source-citing `JudgmentRecord` rows per evaluation session, covering every scenario/evaluator pair once with immutable append-only enforcement.
- a jointly approved U07 rule fixed at 10,000 judgment-level SHA-256 counter resamples, a registered immutable calibration-input hash and seed, and a reproducible 5th-percentile lower-confidence threshold calculation.
- one disjoint, preregistered 24-scenario holdout plus immutable raw-agreement and Fleiss-kappa threshold gates frozen by distinct human CEO/CTO approval before unsealing;
- an append-only `sealed -> unsealed -> completed` holdout state machine whose post-seal events pin the same threshold-freeze identity and reject early unsealing, skipped states, and threshold mutation.
- an immutable sealed-time holdout integrity attestation proving exactly 24 scenarios have no stable-key or normalized-content overlap with every prior development/calibration set, followed by the third blinded `EvaluationSession` and exactly 96 independent validation judgments only after threshold freezing and authorized unsealing.
- one append-only AC04 `FixtureManifest` whose ordered six-case identity set and content hash are independently reproducible from the canonical `ac04_fixture_manifest` declaration.
- append-only claim, relationship, and plan-option lineages whose half-open `valid_to` boundaries are derived from immutable successors;
- exact A, B, and A+B decision revision history with minority rationales, plus reversible alias merge/split identity maps for every affected historical `GraphVersion`;
- ten registered as-of fixtures that reproduce claim supersession, alternative selection, composition, aliases, and merge/split identity history from one deterministic temporal snapshot function.
- six immutable StructureDefinition fixtures covering `draft`, `experimental`, `candidate`, `official`, `rejected`, and `deprecated`, with transition-only state changes and append-only PASS/HOLD governance history;
- candidate promotion anchored to `experimental_started_at` at 14 elapsed days and 5 qualified production uses, and official promotion at 30 days with 10 uses, 2 humans, 2 workflows, a verified rollback proof, and no active scoped danger/critical error;
- fail-closed promotion attempts that audit HOLD without changing authoritative state, including direct-update rejection and timestamp preservation through rejection and deprecation.

No Notion mutation or migration is performed. Fixture Notion locators are restricted to teamspace `33a8d020-f54e-81af-8915-0042aabd4a29` under Database page `3768d020-f54e-8067-940a-c6a23ea933a1`, and every fixture ingestion has `write_count = 0`.

## Run AC01 acceptance

With a running Docker daemon:

```sh
./scripts/test_ac01.sh
```

Or against a disposable PostgreSQL 16 database with `psql` installed:

```sh
DATABASE_URL='postgresql://...' ./scripts/test_ac01.sh
```

The command applies the migration, registers and executes the corpus, checks every expected count/hash/status, proves append-only and span-boundary rejection, and prints one `AC01` result row with 20 revisions, extractions, candidates, and spans.

For a dependency-free contract preflight when PostgreSQL is unavailable:

```sh
python3 scripts/check_ac01_contract.py
```

This preflight validates the checked-in corpus and required database guards, but it does not replace the PostgreSQL acceptance run.

## Run AC01 Sub-AC 1 FixtureManifest contract

```sh
./scripts/test_ac01_fixture_manifest_contract.sh
```

This independently redeclares the canonical 20-item `ac01_corpus_manifest`, derives its category totals and every expected candidate, span, hash, and status value, reproduces the registered manifest hash, compares the exact case identity set, and proves that both the manifest and its cases reject mutation. A dependency-free contract preflight is also available with `python3 scripts/check_ac01_fixture_manifest_contract.py`.

## Run AC01 Sub-AC 2 non-tacit pipeline acceptance

```sh
./scripts/test_ac01_non_tacit_pipeline.sh
```

This independently declares the exact 18 non-tacit fixture items and compares each item with its persisted ingestion, immutable source revision, private content-addressed artifact metadata, closed-schema extraction, candidate output, and typed UTF-8 byte span. It fails unless all 18 lineages have exactly one successful run, matching SHA-256 hashes and statuses, and spans bounded by the immutable payload byte length. A dependency-free preflight is available with `python3 scripts/check_ac01_non_tacit_pipeline_contract.py`.

## Run AC01 Sub-AC 3 graph provenance acceptance

```sh
./scripts/test_ac01_graph_provenance.sh
```

This independently verifies that the AC01 GraphVersion was materialized only from completed ingestion and extraction runs, contains exactly the registered 20-item source set, and preserves every capture-time locator snapshot, capture timestamp, observation timestamp, content hash, and ingestion identity. It recomputes the provenance-bound ledger state hash and proves the snapshot is append-only and rejects inaccurate provenance. A dependency-free preflight is available with `python3 scripts/check_ac01_graph_provenance_contract.py`.

## Run AC01 Sub-AC 4 tacit-knowledge policy acceptance

```sh
./scripts/test_ac01_tacit_knowledge_policy.sh
```

This independently declares the two human-authored tacit fixtures and verifies their exact manifest identities, expected counts, content hashes, successful statuses, immutable revisions, bounded spans, human Actor attribution, and `private`/`restricted_team` sharing scopes. It requires one distinct inferred AI interpretation candidate per human record and proves both append-only promotion attempts and a direct approved AI insert are rejected. A dependency-free preflight is available with `python3 scripts/check_ac01_tacit_knowledge_policy_contract.py`.

## Run AC02.1 approval matrix acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac02.sh
```

This runs AC01 first, registers all 3,840 approval configurations, executes both vote modes for exactly 7,680 decisions, and independently derives the expected policy requirements and hashes in the acceptance SQL. A dependency-free dimension and contract check is also available with `python3 scripts/check_ac02_contract.py`.

## Run AC02.2 MCP access acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac02_mcp.sh
```

This registers and independently validates exactly 40 capability fixtures (`5 capabilities × 4 grant states × 2 actor kinds`). A separately generated acceptance oracle compares every stable identity, actor mapping, input state, expected value, reason code, case hash, ordered manifest reference, and manifest hash with the PostgreSQL registry. It also proves every allow or deny is persisted before retrieval, all 31 denied cases return zero rows and create no `QueryExecution`, all 9 allowed cases are grant-backed, and the graph remains unchanged. A dependency-free contract check is available with `python3 scripts/check_ac02_mcp_contract.py`.

## Run AC02.2.3 approval and MCP registry acceptance

```sh
./scripts/test_ac02_approval_mcp_registry.sh
```

This composes the 7,680 approval decision fixtures and 40 MCP access fixtures into a dedicated rebuildable registry projection. An independently composed SQL oracle compares every family, manifest, case identity, registry key, and registered expected hash, and the acceptance fails unless the projection contains exactly 7,720 unique cases split as `7,680 + 40`. A dependency-free contract preflight is available with `python3 scripts/check_ac02_approval_mcp_registry_contract.py`.

## Run AC02.3.1 Notion authorization acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac02_notion.sh
```

This independently validates the exact 12-case matrix without contacting Notion. It proves that only reads under teamspace `33a8d020-f54e-81af-8915-0042aabd4a29` and Database root `3768d020-f54e-8067-940a-c6a23ea933a1` return fixture rows, every out-of-scope read returns zero rows, all mutation verbs are denied with zero writes, and the authoritative graph fingerprint is unchanged. A dependency-free contract check is available with `python3 scripts/check_ac02_notion_contract.py`.

## Run AC02.3.2 combined registry acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac02_registry.sh
```

This rebuilds the AC02 registry projection and independently verifies its exact `7,680 + 40 + 12 = 7,732` family counts. It also recomputes every Notion case hash, the Notion expected-values manifest hash, and every executed Notion result hash. A dependency-free contract check is available with `python3 scripts/check_ac02_registry_contract.py`.

## Run AC03 Sub-AC 3.1 prerequisite registry

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac03_governed_versions.sh
```

This creates one immutable blueprint, decision taxonomy, threshold-selection rule, and evaluation policy; independently recomputes their hashes; verifies all blueprint source revisions and the exact raw-agreement and Fleiss-kappa ranges; and proves that every scenario expected pair uses the policy's blueprint and taxonomy versions. It rejects thresholds outside the registered range and skipped successors, accepts a changed threshold only in a jointly approved direct successor, and proves that CEO-only approval, false hashes, updates, and deletes fail without changing committed authoritative version state. A dependency-free contract check is available with `python3 scripts/check_ac03_governed_versions_contract.py`.

## Run AC03 Sub-AC 3.2.1 preregistered scenario-set acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac03_scenario_set.sh
```

This registers exactly 24 immutable scenarios, independently verifies every content hash and source reference, and proves that each expected decision/escalation pair matches the closed taxonomy and has distinct CEO/CTO approval before set preregistration. It rejects a 23-scenario manifest and all update/delete attempts. A dependency-free contract check is available with `python3 scripts/check_ac03_scenario_set_contract.py`.

## Run AC03 Sub-AC 3.2.2 blinded evaluation-session acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac03_evaluation_sessions.sh
```

This registers two distinct preregistered 24-scenario sets, two completed blinded calibration sessions, isolated clean sessions for the CEO, CTO, security lead, and one authorized agent, and exactly 96 structured independent judgments per session. It validates the complete scenario/evaluator cross-product, source citations, closed decision/escalation taxonomy, version bindings, and append-only guards, while rejecting unblinded, incomplete, and cross-evaluator records. A dependency-free contract check is available with `python3 scripts/check_ac03_evaluation_sessions_contract.py`.

## Run AC03 Sub-AC 3.3.1 U07 threshold acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac03_u07_threshold.sh
```

This binds the two completed calibration sessions and their 192 ordered judgments to an immutable input hash and seed, executes the registered 10,000-resample lower-confidence rule twice, and requires byte-identical result hashes. The acceptance fixture independently pins the pooled expected `0.958333` observed alignment, `0.932292` lower bound, and `0.932` selected threshold. It also applies the registered judgment-level rule independently to both calibration sessions and reproduces raw agreement (`0.916667` observed, `0.878472` lower bound, `0.878` selected) and Fleiss kappa (`0.899582` observed, `0.853556` lower bound, `0.850` selected) exactly. A dependency-free contract check is available with `python3 scripts/check_ac03_u07_threshold_contract.py`.

## Run AC03 Sub-AC 3.3.2 governed U07 resolution acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac03_u07_resolution.sh
```

This requires distinct human CEO and CTO approval before the registered U07 result can be adopted. The governed workflow derives the threshold rather than accepting caller-supplied values, appends a direct `EvaluationPolicyVersion` successor, and binds the calculation hash, calibration input hash, seed, confidence result, resolution rationale, and resolution time into closed hash-covered metadata. The acceptance fixture proves the predecessor remains unchanged, CEO-only resolution leaves no policy row, and the approved threshold and resolution metadata reject updates and deletes. A dependency-free contract check is available with `python3 scripts/check_ac03_u07_resolution_contract.py`.

## Run AC03 Sub-AC 3.4.1 holdout lifecycle acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac03_holdout_lifecycle.sh
```

This registers a disjoint sealed holdout, freezes explicit raw-agreement and Fleiss-kappa thresholds with CEO/CTO approval, and exercises the append-only `sealed -> unsealed -> completed` state machine. The acceptance fixture proves unsealing fails before the freeze or seal boundary, state skipping fails, the same freeze remains pinned through completion, and neither threshold nor lifecycle history can be changed. A dependency-free contract check is available with `python3 scripts/check_ac03_holdout_lifecycle_contract.py`.

## Run AC03 Sub-AC 3.4.2 holdout integrity acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac03_holdout_integrity.sh
```

This records an immutable attestation while the holdout remains sealed, compares all 24 holdout stable keys and normalized case-content fingerprints against every earlier non-holdout scenario set, and rejects any overlap. It permits validation only as the third blinded session in the governed lineage, after two completed calibration sessions, threshold freezing, and authorized unsealing; the four isolated evaluators then produce the complete 24-by-4 cross-product of exactly 96 independent judgments. A dependency-free contract check is available with `python3 scripts/check_ac03_holdout_integrity_contract.py`.

## Run AC03 Sub-AC 3.4.3 evaluation metric acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac03_evaluation_metric_results.sh
```

This recomputes raw agreement and Fleiss kappa from the immutable 24-by-4 holdout judgment matrix, binds both results to the exact jointly approved threshold freeze that predates unsealing, and derives PASS or HOLD without accepting caller-selected gates. The fixture directly proves that missing either the raw-agreement or Fleiss-kappa threshold returns HOLD (including the degenerate Fleiss-kappa denominator), rejects missing or mismatched freeze identities, modified threshold values, and inconsistent outcomes, and preserves hash-covered append-only results. A dependency-free contract check is available with `python3 scripts/check_ac03_evaluation_metric_results_contract.py`.

## Run AC03 Sub-AC 3.5 shared-judgment verdict acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac03_shared_judgment_verdict.sh
```

This creates an immutable `BlueprintAlignmentResult` from exact structured decision-class and escalation-path pairs, records an initial HOLD while authorization evidence is absent, then appends the fully authorized final PASS verdict. The fixture proves that incomplete authorization or citations, fabricated or absent human tacit grounding, sub-threshold overall or critical alignment, and failed agreement metrics each derive HOLD; a HOLD or stale verdict cannot support a production claim. A dependency-free contract check is available with `python3 scripts/check_ac03_shared_judgment_verdict_contract.py`.

## Run AC04 Sub-AC 4.1 fixture-manifest contract

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac04_fixture_manifest_contract.sh
```

## Run AC04 temporal evolution acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```bash
./scripts/test_ac04_temporal_evolution.sh
```

This one command registers and verifies exactly ten historical snapshots, proves the single-genesis graph chain, checks one derived null-`valid_to` current revision per lineage and non-overlapping half-open intervals, rejects overwrites of source, claim, option, decision, and vote records, and reconstructs A, B, A+B, merge, and split history. A dependency-free contract preflight is available with `python3 scripts/check_ac04_temporal_evolution_contract.py`.

## Run AC04 Sub-AC 3 reversible entity identity acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac04_identity_evolution.sh
```

This independently registers the exact identity map, alias history, and cumulative merge/split decision history for every GraphVersion from genesis through the split. It compares exact JSON states and state hashes rather than subset fragments, proves the split restores the pre-merge identities without deleting either decision or alias, rejects historical-map and fixture mutation, and fails closed on agent-authored resolution decisions. A dependency-free contract preflight is available with `python3 scripts/check_ac04_identity_evolution_contract.py`.

## Run AC04 Sub-AC 2 alternative-selection and dissent acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac04_alternative_dissent.sh
```

This independently declares the exact A, B, and A+B decisions and compares their option-revision identities, governance transitions, immutable human votes, and minority rationales with the ledger. It reconstructs every cumulative decision and dissent record at each historical `GraphVersion`, confirms both alternatives survive, and proves decision, vote, and governance rows reject overwrite or deletion. A dependency-free contract preflight is available with `python3 scripts/check_ac04_alternative_dissent_contract.py`.

This registers the exact six case IDs declared by `ac04_fixture_manifest`, independently checks both set differences and declared ordering, reproduces the manifest content hash, and proves update and delete are rejected. A dependency-free contract check is available with `python3 scripts/check_ac04_fixture_manifest_contract.py`.

## Run AC04 structure lifecycle acceptance

With Docker or a disposable PostgreSQL 16 URL configured as above:

```sh
./scripts/test_ac04_structure_lifecycle.sh
```

This one command covers all six lifecycle states, proves timestamp preservation, exercises the candidate boundary with an exact day-14/four-use HOLD followed by an exact day-14/five-use PASS, exercises the official elapsed-time/use/reviewer/workflow/rollback gates, blocks promotion under an active scoped danger error, and confirms every failed transition leaves authoritative state unchanged with an immutable HOLD decision. A dependency-free contract preflight is available with `python3 scripts/check_ac04_structure_lifecycle_contract.py`.
