-- Dustin & Diesel — Stage 3
-- Role separation, fail-closed approval controls and RLS.

create or replace function public.dd_current_org_id()
returns uuid
language sql
stable
security definer
set search_path = public, auth
as $$
  select organisation_id
  from public.app_users
  where auth_user_id = auth.uid()
    and is_active
  limit 1
$$;

create or replace function public.dd_current_app_role()
returns public.dd_app_role
language sql
stable
security definer
set search_path = public, auth
as $$
  select app_role
  from public.app_users
  where auth_user_id = auth.uid()
    and is_active
  limit 1
$$;

create or replace function public.dd_is_training_staff()
returns boolean
language sql
stable
security definer
set search_path = public, auth
as $$
  select coalesce(public.dd_current_app_role() in ('trainer_assessor','training_admin','training_manager'), false)
$$;

create or replace function public.dd_is_admin_or_manager()
returns boolean
language sql
stable
security definer
set search_path = public, auth
as $$
  select coalesce(public.dd_current_app_role() in ('training_admin','training_manager'), false)
$$;

create or replace function public.dd_is_manager()
returns boolean
language sql
stable
security definer
set search_path = public, auth
as $$
  select coalesce(public.dd_current_app_role() = 'training_manager', false)
$$;

-- In authenticated application sessions, a management approval can only be
-- recorded by the current synthetic Training Manager identity. Service/database
-- administration with no end-user JWT remains able to seed/reset demo fixtures.
create or replace function public.dd_enforce_ready_check_manager_approval()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  actor_id uuid;
begin
  if auth.uid() is null then
    return new;
  end if;

  actor_id := public.dd_current_app_user_id();

  if (tg_op = 'INSERT' and (new.manager_approval_state <> 'Not Required' or new.approved_by_user_id is not null))
     or (tg_op = 'UPDATE' and (
       new.manager_approval_state is distinct from old.manager_approval_state
       or new.approved_by_user_id is distinct from old.approved_by_user_id
       or new.approved_at is distinct from old.approved_at
     )) then
    if not public.dd_is_manager() then
      raise exception 'management approval requires Training Manager role' using errcode = '42501';
    end if;
    if new.manager_approval_state in ('Approved','Rejected') and new.approved_by_user_id is distinct from actor_id then
      raise exception 'management approval actor must match authenticated Training Manager' using errcode = '42501';
    end if;
  end if;

  return new;
end;
$$;

create or replace function public.dd_enforce_permit_management_approval()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  actor_id uuid;
  approval_changed boolean;
begin
  if auth.uid() is null then
    return new;
  end if;

  actor_id := public.dd_current_app_user_id();
  approval_changed :=
    (tg_op = 'INSERT' and (
      new.approval_state in ('Approved','Rejected')
      or new.approved_by_user_id is not null
      or new.management_signoff_state in ('Approved','Rejected')
      or new.management_signed_by_user_id is not null
    ))
    or
    (tg_op = 'UPDATE' and (
      new.approval_state is distinct from old.approval_state
      or new.approved_by_user_id is distinct from old.approved_by_user_id
      or new.approved_at is distinct from old.approved_at
      or new.management_signoff_state is distinct from old.management_signoff_state
      or new.management_signed_by_user_id is distinct from old.management_signed_by_user_id
      or new.management_signed_at is distinct from old.management_signed_at
    ));

  if approval_changed then
    if not public.dd_is_manager() then
      raise exception 'permit approval/sign-off requires Training Manager role' using errcode = '42501';
    end if;
    if new.approval_state in ('Approved','Rejected') and new.approved_by_user_id is distinct from actor_id then
      raise exception 'permit approval actor must match authenticated Training Manager' using errcode = '42501';
    end if;
    if new.management_signoff_state in ('Approved','Rejected') and new.management_signed_by_user_id is distinct from actor_id then
      raise exception 'permit sign-off actor must match authenticated Training Manager' using errcode = '42501';
    end if;
  end if;

  return new;
end;
$$;

create or replace function public.dd_enforce_training_request_approval()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  actor_id uuid;
begin
  if auth.uid() is null then
    return new;
  end if;

  actor_id := public.dd_current_app_user_id();

  if (tg_op = 'INSERT' and (new.approval_state in ('Approved','Rejected') or new.approved_by_user_id is not null))
     or (tg_op = 'UPDATE' and (
       new.approval_state is distinct from old.approval_state
       or new.approved_by_user_id is distinct from old.approved_by_user_id
       or new.approved_at is distinct from old.approved_at
     )) then
    if not public.dd_is_manager() then
      raise exception 'training request approval requires Training Manager role' using errcode = '42501';
    end if;
    if new.approval_state in ('Approved','Rejected') and new.approved_by_user_id is distinct from actor_id then
      raise exception 'training request approval actor must match authenticated Training Manager' using errcode = '42501';
    end if;
  end if;

  return new;
end;
$$;

create trigger trg_ready_checks_manager_approval
before insert or update on public.ready_checks
for each row execute function public.dd_enforce_ready_check_manager_approval();

create trigger trg_training_permits_manager_approval
before insert or update on public.training_permits
for each row execute function public.dd_enforce_permit_management_approval();

create trigger trg_training_requests_manager_approval
before insert or update on public.training_requests
for each row execute function public.dd_enforce_training_request_approval();

-- Views must use the caller's RLS context rather than the view owner's privileges.
alter view public.v_people_operational set (security_invoker = true);
alter view public.v_people_requirements set (security_invoker = true);
alter view public.v_work_queue set (security_invoker = true);
alter view public.v_matrix set (security_invoker = true);
alter view public.v_dashboard_requirement_feed set (security_invoker = true);
alter view public.v_dashboard_counts set (security_invoker = true);
alter view public.v_report_training_gap set (security_invoker = true);
alter view public.v_handover_open set (security_invoker = true);
alter view public.v_handover_requirement_feed set (security_invoker = true);

-- Enable RLS across all demo tables.
do $$
declare
  t text;
begin
  foreach t in array array[
    'organisations','sites','departments','roles','app_users','source_systems','people',
    'requirements','person_requirements','work_items','ready_checks','ready_check_items',
    'assessments','assessment_steps','assessment_signatures','training_permits','permit_hours',
    'evidence_items','closeout_items','training_requests','recurring_tasks','imports','sync_events',
    'audit_events','app_configuration'
  ]
  loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

create policy organisations_read_own
on public.organisations for select to authenticated
using (id = public.dd_current_org_id());

-- Same-organisation read policies for operational tables.
do $$
declare
  t text;
begin
  foreach t in array array[
    'sites','departments','roles','app_users','source_systems','people','requirements',
    'person_requirements','work_items','ready_checks','ready_check_items','assessments',
    'assessment_steps','assessment_signatures','training_permits','permit_hours','evidence_items',
    'closeout_items','training_requests','recurring_tasks','imports','sync_events','app_configuration'
  ]
  loop
    execute format(
      'create policy %I on public.%I for select to authenticated using (organisation_id = public.dd_current_org_id())',
      t || '_read_own_org', t
    );
  end loop;
end $$;

create policy audit_events_read_admin_manager
on public.audit_events for select to authenticated
using (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager());

-- Trainer / Admin / Manager operational writes. No application delete policies are
-- granted in Stages 1–3; demo reset is service-side only.
do $$
declare
  t text;
begin
  foreach t in array array[
    'person_requirements','work_items','ready_checks','ready_check_items','assessments',
    'assessment_steps','assessment_signatures','training_permits','permit_hours','evidence_items',
    'closeout_items','recurring_tasks'
  ]
  loop
    execute format(
      'create policy %I on public.%I for insert to authenticated with check (organisation_id = public.dd_current_org_id() and public.dd_is_training_staff())',
      t || '_insert_training_staff', t
    );
    execute format(
      'create policy %I on public.%I for update to authenticated using (organisation_id = public.dd_current_org_id() and public.dd_is_training_staff()) with check (organisation_id = public.dd_current_org_id() and public.dd_is_training_staff())',
      t || '_update_training_staff', t
    );
  end loop;
end $$;

create policy training_requests_insert_requesters
on public.training_requests for insert to authenticated
with check (
  organisation_id = public.dd_current_org_id()
  and public.dd_current_app_role() in ('trainer_assessor','training_admin','training_manager','supervisor')
);

create policy training_requests_update_requesters
on public.training_requests for update to authenticated
using (
  organisation_id = public.dd_current_org_id()
  and public.dd_current_app_role() in ('trainer_assessor','training_admin','training_manager','supervisor')
)
with check (
  organisation_id = public.dd_current_org_id()
  and public.dd_current_app_role() in ('trainer_assessor','training_admin','training_manager','supervisor')
);

create policy people_write_admin_manager
on public.people for insert to authenticated
with check (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager());
create policy people_update_admin_manager
on public.people for update to authenticated
using (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager())
with check (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager());

create policy requirements_write_admin_manager
on public.requirements for insert to authenticated
with check (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager());
create policy requirements_update_admin_manager
on public.requirements for update to authenticated
using (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager())
with check (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager());

create policy source_systems_write_admin_manager
on public.source_systems for insert to authenticated
with check (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager());
create policy source_systems_update_admin_manager
on public.source_systems for update to authenticated
using (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager())
with check (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager());

create policy imports_write_admin_manager
on public.imports for insert to authenticated
with check (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager());
create policy imports_update_admin_manager
on public.imports for update to authenticated
using (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager())
with check (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager());

create policy sync_events_write_admin_manager
on public.sync_events for insert to authenticated
with check (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager());
create policy sync_events_update_admin_manager
on public.sync_events for update to authenticated
using (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager())
with check (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager());

create policy app_configuration_write_admin_manager
on public.app_configuration for insert to authenticated
with check (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager());
create policy app_configuration_update_admin_manager
on public.app_configuration for update to authenticated
using (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager())
with check (organisation_id = public.dd_current_org_id() and public.dd_is_admin_or_manager());

-- Users/roles/organisation structure are intentionally not self-service writable
-- in this stage. They are provisioned by controlled migrations/reset tooling.
