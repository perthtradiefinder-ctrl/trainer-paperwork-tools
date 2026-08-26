# Dustin & Diesel — Stages 4–6 Build Control and Handoff

Status: **COMPLETE — acceptance gates passed. Ready for Stages 7–10.**

Controlling specification: `02_Stages_4-6_Branded_Shell_Work_Queue_Ready_Check.docx`.

## Repository and environment

- Repository: `perthtradiefinder-ctrl/trainer-paperwork-tools`
- Stage branch: `dustin-diesel-stages-4-6`
- Base branch: `dustin-diesel-stages-1-3`
- Dedicated Supabase project: `Dustin-Diesel-Demo` (`qalqydxztrmujbzixulr`)
- Stage 4–6 implementation head before this handoff record: `b56f9db14a1feec670b47e8683fbc30f6a303a7c`
- Stage 4–6 PR: #1 (draft during stage testing)

## Implemented routes / shell

The Stage 4–6 browser shell contains the controlled navigation for Dashboard, People, Work Queue, Matrix, Close-Out & Handover, Reports, Integrations, Audit and Settings. Only the Work Queue and Stage 4–6 workflow surfaces are implemented as operational features; later-stage routes remain clearly marked as future controlled work.

The shell uses the approved Dustin & Diesel palette: Safety Yellow #FFC20E, Jet Black #0B0B0B, Graphite #1E1E1E, Steel Grey #7A7D81 and Bright White #FFFFFF. It is responsive for desktop and phone layouts.

## Work Queue

The Work Queue reads from the Stage 1–3 database model and exposes candidate, requirement, pathway, department/role, availability, priority, due/expiry, status, blocking state, source/freshness, owner and next action.

Filters cover status, priority, pathway, department, role, availability, due date, source and owner. Search covers candidate and requirement.

## Candidate Ready Check

Each seeded Ready Check contains exactly nine controls:

1. Online learning complete
2. Company induction complete
3. Site/client induction complete
4. SOP/procedure requirements complete
5. Prerequisite training held
6. Prerequisite VOC held where required
7. Required licence/ticket held
8. Required approval present
9. Support/LLN note recorded where required

Each control stores individual completion state, source system, source timestamp, last sync, sync state, reason and next action.

Blocked candidates expose each failed prerequisite. Stale, failed, pending or unavailable required evidence produces Query / Verification Required and cannot be treated as Ready.

## Transition guard

A single database transition service controls progression. Key enforced rules include:

- Blocked cannot move to In Progress.
- Only Ready work can start In Progress.
- In Progress requires a fully Ready Candidate Ready Check with no stale/failed/pending/unverifiable required evidence.
- Delivered cannot jump directly to Closed.
- Ready to File cannot become Closed before Filed or Sent.
- Query cannot progress normally without a recorded resolution/verification reason.
- Successful status transitions create audit events.

## Acceptance results

### Database acceptance

All Stage 4–6 database acceptance tests passed:

1. Ready candidate can complete Ready Check and progress to Ready — PASS.
2. Blocked candidate cannot start — PASS.
3. Multiple missing prerequisites are all listed/recorded — PASS.
4. Stale/failed prerequisite evidence becomes Query / Verification Required rather than Ready — PASS.
5. Delivered to Closed is rejected — PASS.
6. Ready to File to Closed before filing is rejected — PASS.

Additional integrity checks confirmed exactly nine Ready Check controls per seeded check and one clear next action on queue records.

### Automated application tests

GitHub Actions final run `32931615080` passed all jobs:

- Python regression suite — PASS.
- Work Queue / responsive contract tests — PASS.
- Live Dustin Diesel API smoke test — PASS.
- Chromium desktop and iPhone-sized browser acceptance — PASS.

Browser acceptance used:

- Desktop viewport: 1440 × 900.
- Mobile viewport: 390 × 844 with mobile/touch behavior.

The browser test verifies sign-in, desktop table layout, mobile card layout, queue search/filtering, blocked start behavior, nine Ready Check controls, multiple failed prerequisites, Verification Required behavior, successful Ready-to-In-Progress start, mobile drawer sizing and no horizontal viewport overflow.

## Defects found and fixed

Two browser-test selector defects were found during final CI. Neither represented a product workflow failure:

1. The test searched globally for visible text `In Progress` and matched hidden filter `<option>` elements. Fixed by scoping the assertion to the visible work-item drawer summary.
2. The mobile test selected the first blocked-work button globally, which was the hidden desktop table button at the phone breakpoint. Fixed by scoping the mobile selector to `.queue-cards`.

After those fixes, the full browser acceptance job passed.

## Security review

Supabase security advisor: **0 findings** after the Stage 4–6 migration.

The browser does not receive a Supabase service-role key. Demo workflow writes use the controlled server-side API and database transition functions.

## Final synthetic baseline reset

After all acceptance tests passed, `public.dd_reset_demo()` was run through a controlled Supabase migration (`stages_4_6_final_baseline_reset`).

Post-reset verification:

- People: 50
- Work items: 54
- Ready Checks: 50
- Ready Check items: 450
- Minimum controls per Ready Check: 9
- Maximum controls per Ready Check: 9

The reset preserves the intended Stage 1–3 + Stage 4–6 deterministic fixture baseline.

## Open functional defects

**None identified at Stage 4–6 handoff.**

## Stage gate

**PASSED.**

Stages 7–10 may now build on this branch/database foundation. Preserve the Work Queue transition rules, Candidate Ready Check fail-closed behavior, synthetic-data controls and explicit human decision boundaries.

**STOP POINT REACHED: Stages 4–6 complete. No Stages 7–10 pathway/profile implementation has been started.**
