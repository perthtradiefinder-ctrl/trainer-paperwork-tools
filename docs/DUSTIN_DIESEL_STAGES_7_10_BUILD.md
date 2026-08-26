# Dustin & Diesel — Stages 7–10 Build Handoff

## Scope boundary

Completed in this stage only:

- Stage 7 — People Profiles
- Stage 8 — Shared Pathway Tracker
- Stage 9 — Explicit Human Outcomes and pathway-specific controls
- Stage 10 — Training Permits and supervised hours

Stopped before Stages 11–14. Close-Out, Matrix, Dashboard and Alerts are not part of this handoff.

## Locked demonstration configuration

- Brand: Dustin & Diesel
- Site: Perth Training
- Trainer Assessor demo identity: Mak
- Data: synthetic only
- Public demo: no live client credentials or write-back
- Human competency/professional outcomes remain explicit human entries
- Permit progression uses a configurable written rule; no universal target-hours threshold is assumed

## Implemented Stage 7–10 surfaces

### People Profiles

The People view and candidate profile use the same underlying requirement and work records as Work Queue. Profile sections are available for:

- Overview
- Requirements
- Competencies
- VOC
- Training
- Assessments
- Permits
- Evidence
- Actions
- History

Profile header data includes site, department, role, supervisor, availability and source/sync information.

### Shared Pathway Tracker

A common pathway-run and pathway-step model drives all first-release pathway types:

1. NRT
2. VOC
3. SME-supported VOC
4. Training Permit
5. Operator Proficiency
6. Field Interaction
7. External Training Request

Pathway steps store explicit state, actor, completion time, notes and evidence references. Completing an administrative step does not infer a competency outcome.

### Human Outcomes

Human outcomes are stored separately from administrative workflow state. `dd_record_human_outcome` requires an authorised Trainer Assessor and returns the unchanged administrative status after recording the judgement.

Removing previously complete required evidence flags the current outcome as inconsistent but does not rewrite the assessor's judgement. The final Stage 7–10 evidence service is `dd_remove_evidence_item` and records the removal in the audit trail.

### SME-supported VOC

SME identity, role, requirement verification, SME approval/evidence and configured management approval remain separate controls. A Trainer Assessor cannot grant a Training Manager approval.

### Operator Proficiency

Development actions are explicitly human-created. No automatic rating threshold decides that a development plan is required.

### Field Interaction

Field Interaction captures form state, evidence reference, participant signature and recurring-period counts.

### External Training Request

The pathway retains supervisor and manager approval states plus provider, dates/logistics, evidence and processing state.

### Training Permits

Each permit retains:

- permit code
- candidate
- equipment/task
- issue date
- approval state
- workplace trainer/authorised operator
- supervised hour entries
- cumulative hours
- configurable progression-rule text
- progression status
- management sign-off
- next action

Positive hour entries persist and are audited. Zero and negative hours are rejected. A permit is not closed merely because hours were logged.

## Live Supabase implementation

Project: `Dustin-Diesel-Demo` (`qalqydxztrmujbzixulr`)

Stage 7–10 migrations visible in the live migration history include:

- `stages_7_10_pathway_core`
- `stages_7_10_pathway_services`
- `stages_7_10_operational_services`
- `stages_7_10_deterministic_seed`
- `stages_7_10_transition_guard_extension`
- `stages_7_10_reset_compatibility`
- `stages_7_10_acceptance_run`
- `stages_7_10_profile_views`
- `stages_7_10_pathway_ui_reconciliation`
- `stages_7_10_final_reset`
- `stages_7_10_evidence_control_api`
- `stages_7_10_full_acceptance_and_reset`

The repository now also captures the final evidence-integrity control and the complete Stage 7–10 acceptance gate in `supabase/migrations/202608260008_stages_7_10_evidence_control_and_acceptance.sql`.

## Acceptance gate executed against the live Dustin-Diesel-Demo database

All ten required Stage 7–10 acceptance scenarios passed in one transactional acceptance run:

1. Five People profiles reconciled with Work Queue requirements.
2. NRT progressed from Ready through request-to-processing steps, explicit human outcome and Delivered.
3. VOC completed with an explicit Trainer Assessor outcome and then moved to Delivered; the outcome write itself did not change administrative status.
4. SME-supported VOC kept SME and management approval distinct; a Trainer Assessor was rejected when attempting Training Manager approval, then the authorised manager approval allowed the pathway to continue.
5. Operator Proficiency accepted a human-entered development action without threshold automation.
6. Field Interaction completion with participant signature increased the recurring-period count.
7. External Training Request progressed while supervisor/manager approval states remained explicit.
8. Removing complete required evidence flagged the current human outcome as inconsistent without changing the recorded judgement.
9. Multiple positive permit-hour entries accumulated exactly and created audit events; no universal target-hours rule was introduced.
10. Negative permit hours were rejected fail-closed.

The same acceptance migration calls `dd_reset_demo()` at the end and verifies the deterministic baseline counts before committing.

## Deterministic baseline after final reset

Expected Stage 7–10 baseline:

- People: 50
- Work items: 54
- Pathway runs: 54
- Training permits: 7
- Permit-hour entries: 14

## Browser/API regression gates

The branch retains:

- Stage 1–6 browser regression
- Stage 7–10 desktop pathway acceptance
- Stage 7–10 390 × 844 mobile acceptance
- live Dustin & Diesel API smoke across People and all seven pathway types
- public Netlify WebKit/Safari smoke

## Handoff rule

Do not start Stage 11–14 work from this branch until this Stage 7–10 handoff is accepted. The next scope is Close-Out + Matrix + Dashboard + alerts.