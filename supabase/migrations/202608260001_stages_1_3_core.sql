-- Dustin & Diesel — Stages 1–3
-- Core vendor-neutral PostgreSQL model.
-- Public demo rule: synthetic data only. No real client credentials or worker records.

create extension if not exists pgcrypto;

create type public.dd_app_role as enum (
  'trainer_assessor',
  'training_admin',
  'training_manager',
  'supervisor'
);

create type public.dd_workflow_status as enum (
  'Planned',
  'Ready Check Required',
  'Ready',
  'Blocked',
  'In Progress',
  'Delivered',
  'Paperwork Check Required',
  'Ready to File',
  'Filed or Sent',
  'Closed',
  'Query'
);

create type public.dd_sync_state as enum (
  'Manual',
  'Current',
  'Pending',
  'Stale',
  'Failed',
  'Query'
);

create type public.dd_requirement_status as enum (
  'Current',
  'Expiring',
  'Expired',
  'Required Not Completed',
  'Not Required',
  'Query'
);

create type public.dd_pathway_type as enum (
  'NRT',
  'VOC',
  'SME-supported VOC',
  'Training Permit',
  'Operator Proficiency',
  'Field Interaction',
  'External Training Request'
);

create type public.dd_priority as enum ('Critical', 'High', 'Normal', 'Low');
create type public.dd_ready_result as enum ('Pending', 'Ready', 'Blocked');
create type public.dd_approval_state as enum ('Not Required', 'Pending', 'Approved', 'Rejected', 'Query');
create type public.dd_step_state as enum ('Pending', 'Complete', 'Not Applicable', 'Query');
create type public.dd_human_outcome as enum ('Pending', 'Competent', 'Not Yet Competent', 'Completed', 'Observation Only', 'Query');

create table public.organisations (
  id uuid primary key,
  fixture_key text unique,
  name text not null,
  is_demo boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.sites (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  fixture_key text unique,
  name text not null,
  timezone text not null default 'Australia/Perth',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.departments (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  fixture_key text unique,
  name text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organisation_id, name)
);

create table public.roles (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  fixture_key text unique,
  name text not null,
  department_id uuid references public.departments(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organisation_id, name)
);

create table public.app_users (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  fixture_key text unique,
  auth_user_id uuid unique,
  display_name text not null,
  app_role public.dd_app_role not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.source_systems (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  fixture_key text unique,
  system_name text not null,
  mode text not null check (mode in ('Manual', 'Mock', 'Import', 'Read-only API', 'Write API')),
  is_mock boolean not null default true,
  authoritative_for text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organisation_id, system_name)
);

create table public.people (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  site_id uuid not null references public.sites(id),
  department_id uuid references public.departments(id),
  role_id uuid references public.roles(id),
  fixture_key text unique,
  candidate_code text not null,
  display_name text not null,
  availability_state text not null default 'Unknown' check (availability_state in ('On Site', 'Available', 'Unavailable', 'Unknown')),
  supervisor_app_user_id uuid references public.app_users(id) on delete set null,
  source_system_id uuid references public.source_systems(id) on delete set null,
  source_record_id text,
  source_timestamp timestamptz,
  last_sync_at timestamptz,
  sync_state public.dd_sync_state not null default 'Manual',
  import_batch_id uuid,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organisation_id, candidate_code)
);

create table public.requirements (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  fixture_key text unique,
  code text not null,
  name text not null,
  category text not null,
  default_pathway public.dd_pathway_type,
  expiry_warning_days integer not null default 30 check (expiry_warning_days >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organisation_id, code)
);

create table public.person_requirements (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  person_id uuid not null references public.people(id) on delete cascade,
  requirement_id uuid not null references public.requirements(id) on delete cascade,
  fixture_key text unique,
  status public.dd_requirement_status not null,
  completed_at date,
  expiry_date date,
  active boolean not null default true,
  source_system_id uuid references public.source_systems(id) on delete set null,
  source_record_id text,
  source_timestamp timestamptz,
  last_sync_at timestamptz,
  sync_state public.dd_sync_state not null default 'Manual',
  import_batch_id uuid,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index person_requirements_one_active_pair
  on public.person_requirements(person_id, requirement_id)
  where active;

create table public.work_items (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  person_id uuid not null references public.people(id) on delete cascade,
  requirement_id uuid references public.requirements(id) on delete set null,
  person_requirement_id uuid references public.person_requirements(id) on delete set null,
  fixture_key text unique,
  pathway_type public.dd_pathway_type not null,
  status public.dd_workflow_status not null,
  status_changed_at timestamptz not null default now(),
  due_date date,
  available boolean not null default false,
  blocking_prerequisite boolean not null default false,
  priority public.dd_priority not null default 'Normal',
  planned_date date,
  ready_check_at timestamptz,
  delivered_at timestamptz,
  paperwork_checked_at timestamptz,
  filed_or_sent_at timestamptz,
  closed_at timestamptz,
  destination text,
  outstanding_action text not null,
  owner_app_user_id uuid references public.app_users(id) on delete set null,
  source_system_id uuid references public.source_systems(id) on delete set null,
  source_record_id text,
  source_timestamp timestamptz,
  last_sync_at timestamptz,
  sync_state public.dd_sync_state not null default 'Manual',
  import_batch_id uuid,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index work_items_operational_queue_idx
  on public.work_items(organisation_id, status, priority, due_date);
create index work_items_person_idx on public.work_items(person_id);

create table public.ready_checks (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  work_item_id uuid not null references public.work_items(id) on delete cascade,
  fixture_key text unique,
  result public.dd_ready_result not null default 'Pending',
  checked_by_user_id uuid references public.app_users(id) on delete set null,
  checked_at timestamptz,
  blocked_reason text,
  next_action text,
  manager_approval_state public.dd_approval_state not null default 'Not Required',
  approved_by_user_id uuid references public.app_users(id) on delete set null,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (work_item_id)
);

create table public.ready_check_items (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  ready_check_id uuid not null references public.ready_checks(id) on delete cascade,
  fixture_key text unique,
  control_name text not null,
  is_required boolean not null default true,
  is_met boolean,
  reason text,
  next_action text,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.assessments (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  work_item_id uuid not null references public.work_items(id) on delete cascade,
  fixture_key text unique,
  human_outcome public.dd_human_outcome not null default 'Pending',
  outcome_entered_by_user_id uuid references public.app_users(id) on delete set null,
  outcome_entered_at timestamptz,
  outcome_note text,
  source_system_id uuid references public.source_systems(id) on delete set null,
  source_record_id text,
  source_timestamp timestamptz,
  last_sync_at timestamptz,
  sync_state public.dd_sync_state not null default 'Manual',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (work_item_id)
);

create table public.assessment_steps (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  assessment_id uuid not null references public.assessments(id) on delete cascade,
  fixture_key text unique,
  step_name text not null,
  step_state public.dd_step_state not null default 'Pending',
  completed_by_user_id uuid references public.app_users(id) on delete set null,
  completed_at timestamptz,
  notes text,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.assessment_signatures (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  assessment_id uuid not null references public.assessments(id) on delete cascade,
  fixture_key text unique,
  signer_role text not null,
  is_required boolean not null default true,
  signed_at timestamptz,
  signed_by_display_name text,
  signature_reference text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.training_permits (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  work_item_id uuid not null references public.work_items(id) on delete cascade,
  person_id uuid not null references public.people(id) on delete cascade,
  fixture_key text unique,
  permit_code text not null,
  equipment_or_task text not null,
  issue_date date not null,
  approval_state public.dd_approval_state not null default 'Pending',
  approved_by_user_id uuid references public.app_users(id) on delete set null,
  approved_at timestamptz,
  workplace_trainer_display text,
  progression_rule text,
  progression_status text not null default 'Developing',
  management_signoff_state public.dd_approval_state not null default 'Pending',
  management_signed_by_user_id uuid references public.app_users(id) on delete set null,
  management_signed_at timestamptz,
  next_action text not null,
  source_system_id uuid references public.source_systems(id) on delete set null,
  source_record_id text,
  source_timestamp timestamptz,
  last_sync_at timestamptz,
  sync_state public.dd_sync_state not null default 'Manual',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organisation_id, permit_code)
);

create table public.permit_hours (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  training_permit_id uuid not null references public.training_permits(id) on delete cascade,
  fixture_key text unique,
  activity_date date not null,
  hours numeric(7,2) not null check (hours >= 0),
  recorded_by_user_id uuid references public.app_users(id) on delete set null,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.evidence_items (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  work_item_id uuid not null references public.work_items(id) on delete cascade,
  fixture_key text unique,
  evidence_type text not null,
  is_required boolean not null default true,
  is_complete boolean not null default false,
  evidence_reference text,
  destination text,
  captured_at timestamptz,
  source_system_id uuid references public.source_systems(id) on delete set null,
  source_record_id text,
  source_timestamp timestamptz,
  last_sync_at timestamptz,
  sync_state public.dd_sync_state not null default 'Manual',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.closeout_items (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  work_item_id uuid not null references public.work_items(id) on delete cascade,
  fixture_key text unique,
  signatures_complete boolean not null default false,
  fields_checked boolean not null default false,
  attachments_complete boolean not null default false,
  agreed_file_name text,
  destination text,
  filed_or_sent_at timestamptz,
  query_reason text,
  checked_by_user_id uuid references public.app_users(id) on delete set null,
  checked_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (work_item_id)
);

create table public.training_requests (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  person_id uuid not null references public.people(id) on delete cascade,
  work_item_id uuid references public.work_items(id) on delete set null,
  fixture_key text unique,
  request_type text not null,
  approval_state public.dd_approval_state not null default 'Pending',
  requested_by_user_id uuid references public.app_users(id) on delete set null,
  approved_by_user_id uuid references public.app_users(id) on delete set null,
  approved_at timestamptz,
  provider_status text not null default 'Not Booked',
  due_date date,
  next_action text not null,
  source_system_id uuid references public.source_systems(id) on delete set null,
  source_record_id text,
  source_timestamp timestamptz,
  last_sync_at timestamptz,
  sync_state public.dd_sync_state not null default 'Manual',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.recurring_tasks (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  site_id uuid references public.sites(id) on delete cascade,
  fixture_key text unique,
  task_name text not null,
  period_start date not null,
  period_end date not null,
  target_count integer not null default 1 check (target_count >= 0),
  current_count integer not null default 0 check (current_count >= 0),
  owner_app_user_id uuid references public.app_users(id) on delete set null,
  due_date date,
  status text not null check (status in ('Not Started', 'In Progress', 'Complete', 'Query')),
  next_action text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (period_end >= period_start)
);

create table public.imports (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  source_system_id uuid not null references public.source_systems(id) on delete cascade,
  fixture_key text unique,
  import_type text not null,
  source_file_name text,
  source_timestamp timestamptz,
  imported_at timestamptz not null default now(),
  imported_by_user_id uuid references public.app_users(id) on delete set null,
  record_count integer not null default 0 check (record_count >= 0),
  sync_state public.dd_sync_state not null default 'Current',
  notes text
);

create table public.sync_events (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  source_system_id uuid references public.source_systems(id) on delete set null,
  fixture_key text unique,
  event_type text not null,
  started_at timestamptz not null,
  completed_at timestamptz,
  sync_state public.dd_sync_state not null,
  records_read integer not null default 0 check (records_read >= 0),
  records_written integer not null default 0 check (records_written >= 0),
  error_message text,
  created_at timestamptz not null default now()
);

create table public.audit_events (
  id bigint generated always as identity primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  actor_app_user_id uuid references public.app_users(id) on delete set null,
  entity_type text not null,
  entity_id uuid not null,
  action text not null,
  previous_state text,
  new_state text,
  source_system_id uuid references public.source_systems(id) on delete set null,
  source_record_id text,
  evidence_reference text,
  approval_state text,
  reason text,
  occurred_at timestamptz not null default now()
);

create index audit_events_entity_idx on public.audit_events(organisation_id, entity_type, entity_id, occurred_at desc);

create table public.app_configuration (
  id uuid primary key,
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  fixture_key text unique,
  config_key text not null,
  config_value jsonb not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organisation_id, config_key)
);

-- Common updated_at trigger.
create or replace function public.dd_touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create or replace function public.dd_current_app_user_id()
returns uuid
language sql
stable
security definer
set search_path = public, auth
as $$
  select u.id
  from public.app_users u
  where u.auth_user_id = auth.uid()
    and u.is_active
  limit 1
$$;

create or replace function public.dd_audit_state_change()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if new.status::text is distinct from old.status::text then
    new.status_changed_at = now();
    insert into public.audit_events (
      organisation_id,
      actor_app_user_id,
      entity_type,
      entity_id,
      action,
      previous_state,
      new_state,
      source_system_id,
      source_record_id,
      reason
    ) values (
      new.organisation_id,
      public.dd_current_app_user_id(),
      tg_table_name,
      new.id,
      'status_change',
      old.status::text,
      new.status::text,
      new.source_system_id,
      new.source_record_id,
      new.notes
    );
  end if;
  return new;
end;
$$;

create or replace function public.dd_audit_requirement_change()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if new.status::text is distinct from old.status::text then
    insert into public.audit_events (
      organisation_id, actor_app_user_id, entity_type, entity_id, action,
      previous_state, new_state, source_system_id, source_record_id, reason
    ) values (
      new.organisation_id, public.dd_current_app_user_id(), 'person_requirements', new.id,
      'requirement_status_change', old.status::text, new.status::text,
      new.source_system_id, new.source_record_id, new.notes
    );
  end if;
  return new;
end;
$$;

create trigger trg_work_items_audit_status
before update on public.work_items
for each row execute function public.dd_audit_state_change();

create trigger trg_person_requirements_audit_status
after update on public.person_requirements
for each row execute function public.dd_audit_requirement_change();

-- Apply updated_at triggers to mutable tables.
do $$
declare
  t text;
begin
  foreach t in array array[
    'organisations','sites','departments','roles','app_users','source_systems','people',
    'requirements','person_requirements','work_items','ready_checks','ready_check_items',
    'assessments','assessment_steps','assessment_signatures','training_permits','permit_hours',
    'evidence_items','closeout_items','training_requests','recurring_tasks','app_configuration'
  ]
  loop
    execute format('create trigger %I before update on public.%I for each row execute function public.dd_touch_updated_at()', 'trg_' || t || '_touch', t);
  end loop;
end $$;

-- Single-source operational views. These intentionally derive from the same tables.
create view public.v_people_operational as
select
  p.id as person_id,
  p.fixture_key as person_fixture_key,
  p.candidate_code,
  p.display_name,
  s.name as site_name,
  d.name as department_name,
  r.name as role_name,
  p.availability_state,
  p.sync_state,
  ss.system_name as source_system,
  p.last_sync_at
from public.people p
join public.sites s on s.id = p.site_id
left join public.departments d on d.id = p.department_id
left join public.roles r on r.id = p.role_id
left join public.source_systems ss on ss.id = p.source_system_id;

create view public.v_people_requirements as
select
  p.id as person_id,
  p.candidate_code,
  p.display_name,
  pr.id as person_requirement_id,
  req.code as requirement_code,
  req.name as requirement_name,
  pr.status as requirement_status,
  pr.expiry_date,
  pr.sync_state
from public.person_requirements pr
join public.people p on p.id = pr.person_id
join public.requirements req on req.id = pr.requirement_id
where pr.active;

create view public.v_work_queue as
select
  wi.id as work_item_id,
  wi.fixture_key,
  wi.person_requirement_id,
  p.id as person_id,
  p.candidate_code,
  p.display_name,
  d.name as department_name,
  r.name as role_name,
  req.name as requirement_name,
  pr.status as requirement_status,
  pr.expiry_date as requirement_expiry_date,
  wi.pathway_type,
  wi.status,
  wi.priority,
  wi.due_date,
  wi.available,
  wi.blocking_prerequisite,
  wi.outstanding_action,
  au.display_name as owner_name,
  ss.system_name as source_system,
  wi.sync_state,
  wi.last_sync_at
from public.work_items wi
join public.people p on p.id = wi.person_id
left join public.departments d on d.id = p.department_id
left join public.roles r on r.id = p.role_id
left join public.requirements req on req.id = wi.requirement_id
left join public.person_requirements pr on pr.id = wi.person_requirement_id
left join public.app_users au on au.id = wi.owner_app_user_id
left join public.source_systems ss on ss.id = wi.source_system_id;

create view public.v_matrix as
select
  p.id as person_id,
  p.candidate_code,
  p.display_name,
  s.name as site_name,
  d.name as department_name,
  r.name as role_name,
  pr.id as person_requirement_id,
  req.code as requirement_code,
  req.name as requirement_name,
  pr.status,
  pr.expiry_date,
  pr.sync_state
from public.person_requirements pr
join public.people p on p.id = pr.person_id
join public.sites s on s.id = p.site_id
left join public.departments d on d.id = p.department_id
left join public.roles r on r.id = p.role_id
join public.requirements req on req.id = pr.requirement_id
where pr.active;

create view public.v_dashboard_requirement_feed as
select
  pr.id as person_requirement_id,
  pr.organisation_id,
  p.id as person_id,
  pr.status,
  pr.expiry_date,
  p.availability_state
from public.person_requirements pr
join public.people p on p.id = pr.person_id
where pr.active;

create view public.v_dashboard_counts as
select organisation_id, 'Candidates'::text as metric, count(distinct person_id)::bigint as metric_count
from public.v_dashboard_requirement_feed group by organisation_id
union all
select organisation_id, 'Expired Requirements', count(*)::bigint
from public.v_dashboard_requirement_feed where status = 'Expired' group by organisation_id
union all
select organisation_id, 'Expiring Requirements', count(*)::bigint
from public.v_dashboard_requirement_feed where status = 'Expiring' group by organisation_id
union all
select organisation_id, 'Required Not Completed', count(*)::bigint
from public.v_dashboard_requirement_feed where status = 'Required Not Completed' group by organisation_id;

create view public.v_report_training_gap as
select *
from public.v_people_requirements
where requirement_status in ('Expired', 'Expiring', 'Required Not Completed', 'Query');

create view public.v_handover_open as
select *
from public.v_work_queue
where status <> 'Closed';

create view public.v_handover_requirement_feed as
select
  wi.id as work_item_id,
  wi.person_requirement_id,
  pr.status as requirement_status,
  wi.status as work_status,
  wi.outstanding_action
from public.work_items wi
left join public.person_requirements pr on pr.id = wi.person_requirement_id
where wi.status <> 'Closed';
