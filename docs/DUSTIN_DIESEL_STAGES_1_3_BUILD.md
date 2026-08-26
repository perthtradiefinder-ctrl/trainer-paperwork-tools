# Dustin & Diesel — Stages 1–3 Build Control and Handoff

Status: **COMPLETE — acceptance gates passed. Stop before Stages 4–6.**

Controlling specification: `01_Stages_1-3_Database_Synthetic_Data_User_Roles.docx` supplied in the Dustin & Diesel project.

## Locked demo configuration

- Brand: Dustin & Diesel
- Site: Perth Training
- Trainer: Mak
- Data: synthetic demonstration data only
- No real candidate/worker records
- No real USI, licence number or government identifier
- No live client API credentials
- Vendor names appear only as mocked/source-system examples
- No autonomous competency, VOC, work-authorisation or site-access decision

## Repository and environment

Repository: `perthtradiefinder-ctrl/trainer-paperwork-tools`

Historical `main` remains untouched.

Stages 1–3 branch: `dustin-diesel-stages-1-3`

Dedicated Supabase project:

- Name: `Dustin-Diesel-Demo`
- Project ref: `qalqydxztrmujbzixulr`
- Region: `ap-southeast-2`
- State at handoff: healthy, synthetic baseline restored

The separate `trade-quote-bot` Supabase project was not modified.

## Version-controlled database migrations

1. `202608260001_stages_1_3_core.sql`
   - vendor-neutral normalized operational schema
   - controlled enum/status models
   - source provenance and freshness fields
   - audit events and status-change audit triggers
   - common operational views for People, Work Queue, Matrix, Dashboard, GAP and Handover

2. `202608260002_stages_1_3_security.sql`
   - RLS across the demo operational model
   - four synthetic roles
   - same-organisation read boundaries
   - trainer/admin/manager/supervisor write boundaries
   - explicit management-approval enforcement
   - security-invoker views

3. `202608260003_stages_1_3_demo_reset.sql`
   - deterministic fixture UUIDs
   - controlled `public.dd_reset_demo()` function
   - reset scoped only to `fixture_key = 'org:perth-training'`
   - stable fixture identities across resets
   - reset not executable by `public`, `anon` or `authenticated`

4. `202608260004_stages_1_3_security_hardening.sql`
   - fixes Supabase security-advisor findings
   - private privileged role lookup helpers
   - fixed function search paths
   - removes unnecessary RPC exposure of internal trigger/security-definer functions

5. `202608260005_stages_1_3_foreign_key_indexes.sql`
   - covering indexes for operational foreign keys and later queue/profile joins

6. `202608260006_stages_1_3_sites_org_index.sql`
   - completes foreign-key index coverage for the site/organisation relation

Also version controlled:

- `supabase/seed.sql`
- `supabase/tests/stages_1_3_acceptance.sql`

## Core tables created

- organisations
- sites
- departments
- roles
- app_users
- people
- requirements
- person_requirements
- work_items
- ready_checks
- ready_check_items
- assessments
- assessment_steps
- assessment_signatures
- training_permits
- permit_hours
- evidence_items
- closeout_items
- training_requests
- recurring_tasks
- source_systems
- imports
- sync_events
- audit_events
- app_configuration

## Final synthetic baseline

Verified baseline after final reset:

- People: **50**
- Person requirements: **334**
- Work items: **54**
- Ready Checks: **50**
- Training Permits: **7**
- Synthetic app users: **4**
- Required pathway types represented: **7 / 7**
- Controlled workflow states represented: **11 / 11**
- Blocked work items: **6**
- Query work items: **4**
- Closed work items: **4**
- Required missing signatures: **20**
- Delivered but paperwork-unchecked examples: **5**
- Ready-to-File but unfiled examples: **5**

Synthetic candidate codes use `DD-DEMO-###`.

The `people` model contains no DOB, address, USI, licence number, passport number, Medicare number or other government-identifier field.

## Roles

Synthetic identities:

- Mak — Trainer Assessor
- Taylor Demo Admin — Training Admin
- Morgan Demo Manager — Training Manager
- Sam Demo Supervisor — Supervisor

The database distinguishes operational work from management approvals. An authenticated Trainer cannot write a Training Manager approval or sign-off. The acceptance suite also includes a positive manager control.

## Acceptance test results

All six controlling acceptance tests passed on the dedicated Supabase project, and the suite was rerun after security hardening.

1. **PASS — single source of truth**
   - one `person_requirements` record was changed
   - People, Work Queue, Matrix, Dashboard feed, Training GAP report and Handover feed all reflected the same changed record

2. **PASS — deterministic reset**
   - reset executed twice
   - seeded record counts were identical
   - stable fixture IDs for representative Person and Work Item records remained identical

3. **PASS — negative permit hours rejected**
   - database check constraint rejected a negative `permit_hours.hours` write

4. **PASS — invalid status rejected**
   - invalid workflow enum value was rejected by PostgreSQL

5. **PASS — synthetic-only identity controls**
   - prohibited government-identifier fields are absent from `people`
   - every candidate code is demo-scoped
   - stored signature references are synthetic-only

6. **PASS — management role boundary**
   - Trainer attempt to record management approval was rejected
   - Training Manager positive control succeeded

Additional definition-of-done checks also passed:

- all seven pathways represented
- all eleven workflow states represented
- no duplicate active person/requirement pair
- Blocked, Query and Closed examples exist
- missing-signature example exists
- Delivered-but-unchecked example exists
- checked-but-unfiled example exists

## Security and performance review

Supabase security advisor after hardening: **0 findings**.

Supabase performance advisor after indexing: **no unindexed-foreign-key findings**.

The performance advisor reports fresh indexes as `unused_index` INFO items. This is expected before a new demo workload has generated index-usage statistics and is not treated as a defect at this stage.

## Demo reset and source provenance

The demo reset is deliberately service/database-administration only. The inspection SQL connection is read-only and correctly cannot invoke it. Initial seeding and test resets were therefore executed through controlled database migrations without relaxing reset permissions.

Mock source systems include examples such as STEMS One, LMS One, Egnyte and Microsoft 365. They are explicitly marked as mock/demo sources; no live client write-back or credentials are present.

## Defects at Stage 3 handoff

### Open functional defects

**None identified.**

### Known handoff notes

- The four `app_users` identities are deterministic synthetic role fixtures, not real Supabase Auth accounts. Stages 4–6 can bind demo sign-in identities to these roles when the branded application shell is implemented.
- No branded frontend work has been started in this branch.
- No production/client API connection has been created.
- Newly created database indexes may remain marked unused until the frontend/workload begins exercising them.

## Exact handoff state for Stages 4–6

Stages 4–6 may now build against this database foundation.

Use the same records and views; do not create a second hard-coded frontend dataset.

The next build must preserve these gates:

- Blocked prerequisites cannot silently progress
- Delivered, Paperwork Check Required, Ready to File and Filed or Sent remain distinct
- human competency/outcome and management approval remain explicit human actions
- source/freshness state remains visible
- no real worker data or live client credentials are introduced

**STOP POINT REACHED: Stages 1–3 complete. No Stage 4–6 frontend implementation performed.**
