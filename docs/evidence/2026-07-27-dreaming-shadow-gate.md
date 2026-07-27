# Dreaming Shadow gate observation: policy pending

Observed at `2026-07-27T00:58:38.803464Z` against Supabase project
`hdqqfodlmiratsgohaft`.

## Deployment identity

- reviewed branch: `ai-development`
- local and origin commit: `49b7ae1c7f9ebaa3e3249f435697e776abd97162`
- deployed `scaler-mcp`: version `5`, status `ACTIVE`
- deployed Edge Function source matched the exact `scaler-mcp/index.ts` bytes at
  commit `49b7ae1c7f9ebaa3e3249f435697e776abd97162`
- deployed bundle SHA-256:
  `f30f9dcfc0976505816cf2e831f46b9ed08c6d413577dbd68a9c35cfaf1bdd5c`

## Fail-closed result

No Dreaming runtime evidence was inserted. The deployed ledger contains no
approved `dreaming_policy_versions` row, so a production Shadow run has no
governed policy identity or thresholds to bind. Starting a run in that state
would create evidence without the prerequisite human approvals.

Observed production counts:

- current stage: `shadow`
- governed Dreaming policies: `0`
- production Shadow runs: `0`
- proposals: `0`
- human reviews: `0`
- rollback attempts: `0`
- metric windows: `0`
- D1 stage transitions: `0`
- governance-eligible observed U04 evidence: `0`
- ineligible synthetic U04 lineage roots: `1`
- official-knowledge mutations attributed to Dreaming: `0`

## Remaining D1 thresholds

The first blocker is a CTO-owned Dreaming policy approved by the CEO, CTO, and
security lead. After that policy exists, the observed production window must
reach all of the following before D1 can be considered:

- observed weeks: `0 / 4`
- Shadow runs: `0 / 8`
- human-reviewed proposals: `0 / 50`
- false-correction rate: not measurable yet; required `<= 2%`
- dangerous false corrections: `0`, but no reviewed sample exists; required `0`
- rollback tests: `0 / 4`
- rollback success rate: not measurable yet; required `100%`
- D1 representative approvals: unavailable until an eligible metric window and
  observed U04 evidence exist; ultimately CEO, CTO, and security lead are all
  required

No Notion read or write was performed during this observation. No elapsed week,
run, proposal, review, rollback, approval, backup, recovery, or CriticalError
evidence was inferred or fabricated.
