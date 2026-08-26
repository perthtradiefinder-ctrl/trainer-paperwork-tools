# Dustin & Diesel — Stages 1–3 Build Control

Status: **Implementation prepared; live Supabase execution pending dedicated project/environment creation.**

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

## Repository strategy

Historical repository retained: `perthtradiefinder-ctrl/trainer-paperwork-tools`

Historical `main` branch remains untouched.

Stages 1–3 implementation branch:

`dustin-diesel-stages-1-3`

Do not merge this branch until migrations, seed/reset, RLS and every acceptance test pass on the dedicated Dustin & Diesel Supabase environment.

## Database environment strategy

Do **not** use the existing `trade-quote-bot` Supabase project.

Required dedicated environment:

1. Dustin & Diesel Supabase project for the controlled public-demo baseline.
2. Separate Dustin & Diesel development configuration/branch for destructive testing and migration work.
3. No live client data or credentials in either environment.
4. Public-demo baseline is reset to deterministic synthetic fixtures before handoff.

## Version-controlled database files

### `supabase/migrations/202608260001_stages_1_3_core.sql`

Creates:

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

Also creates the controlled status types, source/freshness fields, audit triggers and single-source operational views for People, Work Queue, Matrix, Dashboard feed, GAP report and Handover.

### `supabase/migrations/202608260002_stages_1_3_security.sql`

Creates:

- application-role helpers
- same-organisation RLS
- trainer/admin/manager operational write controls
- supervisor training-request controls
- management-approval enforcement triggers
- security-invoker operational views

Authenticated Trainer sessions are not permitted to record Training Manager approval/sign-off actions.

### `supabase/migrations/202608260003_stages_1_3_demo_reset.sql`

Creates a service-side deterministic reset function:

`public.dd_reset_demo()`

The reset deletes/reloads only the synthetic fixture organisation identified by:

`fixture_key = 'org:perth-training'`

It uses deterministic UUIDs derived from fixture keys so test identities remain stable across resets.

The function is revoked from `public`, `anon` and `authenticated`; it is intended for controlled service/database administration only.

### `supabase/seed.sql`

Calls the deterministic demo reset.

### `supabase/tests/stages_1_3_acceptance.sql`

Runs the controlling acceptance tests transactionally and rolls back at completion.

## Synthetic population design

The approved baseline generates:

- exactly 50 synthetic people
- four synthetic application identities/roles
- varied departments and plant/operator roles
- current, expiring, expired, required-not-completed and Query requirement examples
- all seven required pathway types
- all eleven controlled workflow states
- Ready and Blocked examples
- missing-signature examples
- Delivered but paperwork-unchecked examples
- Ready-to-File but unfiled examples
- open Training Permits with positive hour entries
- External Training Request examples
- recurring training-period tasks
- mocked source/freshness states
- multiple simultaneous work items for a subset of candidates where source fixtures permit

Synthetic person identifiers use the explicit form `DD-DEMO-###`.

No DOB, address, USI, licence number, passport, Medicare number or government identifier field is included in the `people` model.

## Human-control design

The database separates:

- system administrative workflow state
- evidence completeness
- Ready Check result
- human-entered assessment outcome
- management approval/sign-off
- source-system/final-record state

A seeded `Competent` outcome is explicitly labelled in the synthetic assessment note as a **synthetic human-entered demo outcome**, not an autonomous system decision.

Blocked work retains an explicit reason and next action and does not silently progress.

## Acceptance tests

The acceptance suite verifies:

1. One changed `person_requirements` record is reflected through People, Work Queue, Matrix, Dashboard feed, GAP report and Handover feed.
2. Two consecutive resets preserve counts and stable fixture IDs.
3. Negative permit hours are rejected by the database.
4. Invalid workflow status values are rejected.
5. People contain no government-identifier fields, candidate codes are demo-scoped, and signature references are synthetic.
6. An authenticated Trainer is rejected when attempting to record Training Manager approval, while a Training Manager positive control succeeds.

Additional definition-of-done checks verify all pathways/states are represented, duplicate active person-requirement pairs do not exist, and required Blocked/Query/Closed/missing-signature/delivered-unchecked/checked-unfiled fixtures exist.

## Stage gate

Do not begin Stages 4–6 until:

- the dedicated Supabase environment exists
- all three migrations apply successfully
- the seed/reset succeeds twice
- the acceptance suite returns `PASS`
- Supabase security advisors have been reviewed and critical findings fixed
- the final synthetic baseline is restored
- the branch commit/release identifier and test evidence are recorded

No branded frontend feature work is part of this branch yet.
