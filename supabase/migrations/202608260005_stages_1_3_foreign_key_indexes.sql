-- Dustin & Diesel — Stages 1–3 database performance hardening.
-- Cover foreign keys used by joins, cascade checks and later operational screens.

create index if not exists idx_app_users_organisation_id on public.app_users(organisation_id);

create index if not exists idx_roles_department_id on public.roles(department_id);

create index if not exists idx_people_site_id on public.people(site_id);
create index if not exists idx_people_department_id on public.people(department_id);
create index if not exists idx_people_role_id on public.people(role_id);
create index if not exists idx_people_supervisor_app_user_id on public.people(supervisor_app_user_id);
create index if not exists idx_people_source_system_id on public.people(source_system_id);

create index if not exists idx_person_requirements_organisation_id on public.person_requirements(organisation_id);
create index if not exists idx_person_requirements_requirement_id on public.person_requirements(requirement_id);
create index if not exists idx_person_requirements_source_system_id on public.person_requirements(source_system_id);

create index if not exists idx_work_items_requirement_id on public.work_items(requirement_id);
create index if not exists idx_work_items_person_requirement_id on public.work_items(person_requirement_id);
create index if not exists idx_work_items_owner_app_user_id on public.work_items(owner_app_user_id);
create index if not exists idx_work_items_source_system_id on public.work_items(source_system_id);

create index if not exists idx_ready_checks_organisation_id on public.ready_checks(organisation_id);
create index if not exists idx_ready_checks_checked_by_user_id on public.ready_checks(checked_by_user_id);
create index if not exists idx_ready_checks_approved_by_user_id on public.ready_checks(approved_by_user_id);

create index if not exists idx_ready_check_items_organisation_id on public.ready_check_items(organisation_id);
create index if not exists idx_ready_check_items_ready_check_id on public.ready_check_items(ready_check_id);

create index if not exists idx_assessments_organisation_id on public.assessments(organisation_id);
create index if not exists idx_assessments_outcome_entered_by_user_id on public.assessments(outcome_entered_by_user_id);
create index if not exists idx_assessments_source_system_id on public.assessments(source_system_id);

create index if not exists idx_assessment_steps_organisation_id on public.assessment_steps(organisation_id);
create index if not exists idx_assessment_steps_assessment_id on public.assessment_steps(assessment_id);
create index if not exists idx_assessment_steps_completed_by_user_id on public.assessment_steps(completed_by_user_id);

create index if not exists idx_assessment_signatures_organisation_id on public.assessment_signatures(organisation_id);
create index if not exists idx_assessment_signatures_assessment_id on public.assessment_signatures(assessment_id);

create index if not exists idx_training_permits_work_item_id on public.training_permits(work_item_id);
create index if not exists idx_training_permits_person_id on public.training_permits(person_id);
create index if not exists idx_training_permits_approved_by_user_id on public.training_permits(approved_by_user_id);
create index if not exists idx_training_permits_management_signed_by_user_id on public.training_permits(management_signed_by_user_id);
create index if not exists idx_training_permits_source_system_id on public.training_permits(source_system_id);

create index if not exists idx_permit_hours_organisation_id on public.permit_hours(organisation_id);
create index if not exists idx_permit_hours_training_permit_id on public.permit_hours(training_permit_id);
create index if not exists idx_permit_hours_recorded_by_user_id on public.permit_hours(recorded_by_user_id);

create index if not exists idx_evidence_items_organisation_id on public.evidence_items(organisation_id);
create index if not exists idx_evidence_items_work_item_id on public.evidence_items(work_item_id);
create index if not exists idx_evidence_items_source_system_id on public.evidence_items(source_system_id);

create index if not exists idx_closeout_items_organisation_id on public.closeout_items(organisation_id);
create index if not exists idx_closeout_items_checked_by_user_id on public.closeout_items(checked_by_user_id);

create index if not exists idx_training_requests_organisation_id on public.training_requests(organisation_id);
create index if not exists idx_training_requests_person_id on public.training_requests(person_id);
create index if not exists idx_training_requests_work_item_id on public.training_requests(work_item_id);
create index if not exists idx_training_requests_requested_by_user_id on public.training_requests(requested_by_user_id);
create index if not exists idx_training_requests_approved_by_user_id on public.training_requests(approved_by_user_id);
create index if not exists idx_training_requests_source_system_id on public.training_requests(source_system_id);

create index if not exists idx_recurring_tasks_organisation_id on public.recurring_tasks(organisation_id);
create index if not exists idx_recurring_tasks_site_id on public.recurring_tasks(site_id);
create index if not exists idx_recurring_tasks_owner_app_user_id on public.recurring_tasks(owner_app_user_id);

create index if not exists idx_imports_organisation_id on public.imports(organisation_id);
create index if not exists idx_imports_source_system_id on public.imports(source_system_id);
create index if not exists idx_imports_imported_by_user_id on public.imports(imported_by_user_id);

create index if not exists idx_sync_events_organisation_id on public.sync_events(organisation_id);
create index if not exists idx_sync_events_source_system_id on public.sync_events(source_system_id);

create index if not exists idx_audit_events_actor_app_user_id on public.audit_events(actor_app_user_id);
create index if not exists idx_audit_events_source_system_id on public.audit_events(source_system_id);
