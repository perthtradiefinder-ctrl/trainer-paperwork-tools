-- Dustin & Diesel — Stages 1–3
-- Deterministic synthetic Perth Training dataset and controlled reset.
-- All identities and identifiers below are synthetic demonstration fixtures.

create or replace function public.dd_fixture_uuid(p_key text)
returns uuid
language sql
immutable
as $$
  select (
    substr(md5('dustin-diesel:' || p_key),1,8) || '-' ||
    substr(md5('dustin-diesel:' || p_key),9,4) || '-' ||
    substr(md5('dustin-diesel:' || p_key),13,4) || '-' ||
    substr(md5('dustin-diesel:' || p_key),17,4) || '-' ||
    substr(md5('dustin-diesel:' || p_key),21,12)
  )::uuid
$$;

create or replace function public.dd_reset_demo()
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  org_id uuid := public.dd_fixture_uuid('org:perth-training');
  site_id uuid := public.dd_fixture_uuid('site:perth-training');
  dept_ops uuid := public.dd_fixture_uuid('dept:operations');
  dept_maint uuid := public.dd_fixture_uuid('dept:maintenance');
  dept_training uuid := public.dd_fixture_uuid('dept:training');
  dept_projects uuid := public.dd_fixture_uuid('dept:projects');
  trainer_id uuid := public.dd_fixture_uuid('app-user:mak');
  admin_id uuid := public.dd_fixture_uuid('app-user:training-admin');
  manager_id uuid := public.dd_fixture_uuid('app-user:training-manager');
  supervisor_id uuid := public.dd_fixture_uuid('app-user:supervisor');
  source_manual uuid := public.dd_fixture_uuid('source:manual-demo');
  source_stems uuid := public.dd_fixture_uuid('source:stems-mock');
  source_lms uuid := public.dd_fixture_uuid('source:lms-one-mock');
  source_egnyte uuid := public.dd_fixture_uuid('source:egnyte-mock');
  source_m365 uuid := public.dd_fixture_uuid('source:m365-mock');
  baseline_import uuid := public.dd_fixture_uuid('import:baseline');
  baseline_ts timestamptz := '2026-08-26 08:00:00+08';
  baseline_date date := '2026-08-26';
begin
  -- Scope deletion to the Dustin & Diesel synthetic organisation only.
  delete from public.organisations where fixture_key = 'org:perth-training';

  insert into public.organisations(id, fixture_key, name, is_demo, created_at, updated_at)
  values (org_id, 'org:perth-training', 'Dustin & Diesel', true, baseline_ts, baseline_ts);

  insert into public.sites(id, organisation_id, fixture_key, name, timezone, created_at, updated_at)
  values (site_id, org_id, 'site:perth-training', 'Perth Training', 'Australia/Perth', baseline_ts, baseline_ts);

  insert into public.departments(id, organisation_id, fixture_key, name, created_at, updated_at) values
    (dept_ops, org_id, 'dept:operations', 'Operations', baseline_ts, baseline_ts),
    (dept_maint, org_id, 'dept:maintenance', 'Maintenance', baseline_ts, baseline_ts),
    (dept_training, org_id, 'dept:training', 'Training', baseline_ts, baseline_ts),
    (dept_projects, org_id, 'dept:projects', 'Projects', baseline_ts, baseline_ts);

  insert into public.roles(id, organisation_id, fixture_key, name, department_id, created_at, updated_at) values
    (public.dd_fixture_uuid('role:haul-truck'), org_id, 'role:haul-truck', 'Haul Truck Operator', dept_ops, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('role:loader'), org_id, 'role:loader', 'Loader Operator', dept_ops, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('role:excavator'), org_id, 'role:excavator', 'Excavator Operator', dept_ops, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('role:dozer'), org_id, 'role:dozer', 'Dozer Operator', dept_ops, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('role:telehandler'), org_id, 'role:telehandler', 'Telehandler Operator', dept_projects, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('role:maintainer'), org_id, 'role:maintainer', 'Mobile Plant Maintainer', dept_maint, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('role:leading-hand'), org_id, 'role:leading-hand', 'Leading Hand', dept_ops, baseline_ts, baseline_ts);

  -- Synthetic application identities. auth_user_id values are deterministic demo UUIDs,
  -- not real Supabase Auth users and not real people.
  insert into public.app_users(id, organisation_id, fixture_key, auth_user_id, display_name, app_role, is_active, created_at, updated_at) values
    (trainer_id, org_id, 'app-user:mak', public.dd_fixture_uuid('auth:mak'), 'Mak', 'trainer_assessor', true, baseline_ts, baseline_ts),
    (admin_id, org_id, 'app-user:training-admin', public.dd_fixture_uuid('auth:training-admin'), 'Taylor Demo Admin', 'training_admin', true, baseline_ts, baseline_ts),
    (manager_id, org_id, 'app-user:training-manager', public.dd_fixture_uuid('auth:training-manager'), 'Morgan Demo Manager', 'training_manager', true, baseline_ts, baseline_ts),
    (supervisor_id, org_id, 'app-user:supervisor', public.dd_fixture_uuid('auth:supervisor'), 'Sam Demo Supervisor', 'supervisor', true, baseline_ts, baseline_ts);

  insert into public.source_systems(id, organisation_id, fixture_key, system_name, mode, is_mock, authoritative_for, created_at, updated_at) values
    (source_manual, org_id, 'source:manual-demo', 'Manual Demo', 'Manual', true, 'Synthetic baseline fixtures', baseline_ts, baseline_ts),
    (source_stems, org_id, 'source:stems-mock', 'STEMS One (Mock)', 'Mock', true, 'Training/personnel example source', baseline_ts, baseline_ts),
    (source_lms, org_id, 'source:lms-one-mock', 'LMS One (Mock)', 'Mock', true, 'Online learning example source', baseline_ts, baseline_ts),
    (source_egnyte, org_id, 'source:egnyte-mock', 'Egnyte (Mock)', 'Mock', true, 'Evidence destination example', baseline_ts, baseline_ts),
    (source_m365, org_id, 'source:m365-mock', 'Microsoft 365 (Mock)', 'Mock', true, 'Import/routing example', baseline_ts, baseline_ts);

  insert into public.imports(id, organisation_id, source_system_id, fixture_key, import_type, source_file_name, source_timestamp, imported_at, imported_by_user_id, record_count, sync_state, notes)
  values (
    baseline_import, org_id, source_manual, 'import:baseline', 'Synthetic JSON fixture',
    'dustin_diesel_perth_training_baseline.json', baseline_ts, baseline_ts, admin_id, 50, 'Current',
    'Deterministic synthetic seed only.'
  );

  insert into public.requirements(id, organisation_id, fixture_key, code, name, category, default_pathway, expiry_warning_days, is_active, created_at, updated_at) values
    (public.dd_fixture_uuid('req:company-induction'), org_id, 'req:company-induction', 'GEN-IND', 'Company Induction (Demo)', 'Induction', null, 30, true, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('req:site-induction'), org_id, 'req:site-induction', 'SITE-IND', 'Perth Training Site Induction (Demo)', 'Induction', null, 30, true, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('req:lms-loader'), org_id, 'req:lms-loader', 'LMS-LOAD', 'Loader Online Learning (Demo)', 'Online Learning', null, 30, true, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('req:voc-loader'), org_id, 'req:voc-loader', 'VOC-LOAD', 'Loader VOC (Demo)', 'VOC', 'VOC', 45, true, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('req:voc-excavator'), org_id, 'req:voc-excavator', 'VOC-EXC', 'Excavator VOC (Demo)', 'VOC', 'VOC', 45, true, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('req:voc-dozer'), org_id, 'req:voc-dozer', 'VOC-DOZ', 'Dozer VOC (Demo)', 'VOC', 'VOC', 45, true, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('req:nrt-plant'), org_id, 'req:nrt-plant', 'NRT-PLANT', 'Mobile Plant NRT Pathway (Demo)', 'NRT', 'NRT', 60, true, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('req:sme-excavator'), org_id, 'req:sme-excavator', 'SME-EXC', 'Excavator SME-supported VOC (Demo)', 'VOC', 'SME-supported VOC', 45, true, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('req:training-permit'), org_id, 'req:training-permit', 'PERMIT-PLANT', 'Mobile Plant Training Permit (Demo)', 'Permit', 'Training Permit', 14, true, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('req:operator-proficiency'), org_id, 'req:operator-proficiency', 'OPA-LOAD', 'Loader Operator Proficiency (Demo)', 'Proficiency', 'Operator Proficiency', 30, true, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('req:field-interaction'), org_id, 'req:field-interaction', 'FIELD-INT', 'Field Interaction (Demo)', 'Field', 'Field Interaction', 14, true, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('req:external-training'), org_id, 'req:external-training', 'EXT-TRAIN', 'External Training Request (Demo)', 'External', 'External Training Request', 30, true, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('req:licence-demo'), org_id, 'req:licence-demo', 'LIC-DEMO', 'Required Licence/Ticket Evidence (Demo — no number stored)', 'Licence Evidence', null, 60, true, baseline_ts, baseline_ts);

  -- 50 synthetic people with no DOB, address, USI, licence number or government ID.
  insert into public.people(
    id, organisation_id, site_id, department_id, role_id, fixture_key, candidate_code,
    display_name, availability_state, supervisor_app_user_id, source_system_id,
    source_record_id, source_timestamp, last_sync_at, sync_state, import_batch_id, notes,
    created_at, updated_at
  )
  select
    public.dd_fixture_uuid('person:' || lpad(n::text,3,'0')),
    org_id,
    site_id,
    case (n - 1) % 4 when 0 then dept_ops when 1 then dept_ops when 2 then dept_maint else dept_projects end,
    case (n - 1) % 7
      when 0 then public.dd_fixture_uuid('role:haul-truck')
      when 1 then public.dd_fixture_uuid('role:loader')
      when 2 then public.dd_fixture_uuid('role:excavator')
      when 3 then public.dd_fixture_uuid('role:dozer')
      when 4 then public.dd_fixture_uuid('role:telehandler')
      when 5 then public.dd_fixture_uuid('role:maintainer')
      else public.dd_fixture_uuid('role:leading-hand')
    end,
    'person:' || lpad(n::text,3,'0'),
    'DD-DEMO-' || lpad(n::text,3,'0'),
    (array['Avery','Blake','Casey','Devon','Emery','Finley','Harper','Jordan','Kai','Riley'])[((n - 1) % 10) + 1]
      || ' ' ||
    (array['Demo-Ridge','Demo-Stone','Demo-Creek','Demo-Forge','Demo-Field'])[((n - 1) / 10) + 1],
    case n % 5 when 0 then 'Unavailable' when 1 then 'On Site' when 2 then 'Available' else 'On Site' end,
    supervisor_id,
    case n % 3 when 0 then source_stems when 1 then source_manual else source_m365 end,
    'DEMO-PER-' || lpad(n::text,3,'0'),
    baseline_ts - ((n % 4) || ' hours')::interval,
    baseline_ts - ((n % 4) || ' hours')::interval,
    case n % 8 when 0 then 'Stale'::public.dd_sync_state when 1 then 'Pending'::public.dd_sync_state else 'Current'::public.dd_sync_state end,
    baseline_import,
    'Synthetic demonstration record. No real worker identity.',
    baseline_ts,
    baseline_ts
  from generate_series(1,50) n;

  -- Core induction requirements for every synthetic person (100 records).
  insert into public.person_requirements(
    id, organisation_id, person_id, requirement_id, fixture_key, status, completed_at, expiry_date,
    active, source_system_id, source_record_id, source_timestamp, last_sync_at, sync_state,
    import_batch_id, notes, created_at, updated_at
  )
  select
    public.dd_fixture_uuid('pr:' || p.candidate_code || ':' || req.code),
    org_id,
    p.id,
    req.id,
    'pr:' || p.candidate_code || ':' || req.code,
    case ((substring(p.candidate_code from '[0-9]+'))::int + case req.code when 'GEN-IND' then 0 else 2 end) % 11
      when 0 then 'Expired'::public.dd_requirement_status
      when 1 then 'Expiring'::public.dd_requirement_status
      when 2 then 'Required Not Completed'::public.dd_requirement_status
      else 'Current'::public.dd_requirement_status
    end,
    case when (((substring(p.candidate_code from '[0-9]+'))::int + case req.code when 'GEN-IND' then 0 else 2 end) % 11) = 2
      then null else baseline_date - 120 end,
    case ((substring(p.candidate_code from '[0-9]+'))::int + case req.code when 'GEN-IND' then 0 else 2 end) % 11
      when 0 then baseline_date - 10
      when 1 then baseline_date + 15
      when 2 then null
      else baseline_date + 300
    end,
    true,
    source_stems,
    'DEMO-PR-' || p.candidate_code || '-' || req.code,
    baseline_ts,
    baseline_ts,
    'Current',
    baseline_import,
    'Synthetic requirement state.',
    baseline_ts,
    baseline_ts
  from public.people p
  join public.requirements req on req.fixture_key in ('req:company-induction','req:site-induction')
  where p.organisation_id = org_id;

  -- Four rotating operational requirements per person (200 records).
  insert into public.person_requirements(
    id, organisation_id, person_id, requirement_id, fixture_key, status, completed_at, expiry_date,
    active, source_system_id, source_record_id, source_timestamp, last_sync_at, sync_state,
    import_batch_id, notes, created_at, updated_at
  )
  select
    public.dd_fixture_uuid('pr:' || p.candidate_code || ':' || req.code),
    org_id,
    p.id,
    req.id,
    'pr:' || p.candidate_code || ':' || req.code,
    case (n + offs) % 9
      when 0 then 'Expired'::public.dd_requirement_status
      when 1 then 'Expiring'::public.dd_requirement_status
      when 2 then 'Required Not Completed'::public.dd_requirement_status
      when 3 then 'Query'::public.dd_requirement_status
      else 'Current'::public.dd_requirement_status
    end,
    case when (n + offs) % 9 in (2,3) then null else baseline_date - (60 + offs * 10) end,
    case (n + offs) % 9
      when 0 then baseline_date - 20
      when 1 then baseline_date + 20
      when 2 then null
      when 3 then null
      else baseline_date + 240 + offs * 15
    end,
    true,
    case when req.code = 'LMS-LOAD' then source_lms else source_stems end,
    'DEMO-PR-' || p.candidate_code || '-' || req.code,
    baseline_ts - (offs || ' hours')::interval,
    baseline_ts - (offs || ' hours')::interval,
    case when (n + offs) % 13 = 0 then 'Stale'::public.dd_sync_state else 'Current'::public.dd_sync_state end,
    baseline_import,
    'Synthetic operational requirement.',
    baseline_ts,
    baseline_ts
  from (
    select p.*, (substring(p.candidate_code from '[0-9]+'))::int as n
    from public.people p where p.organisation_id = org_id
  ) p
  cross join generate_series(0,3) offs
  join public.requirements req
    on req.fixture_key = (array[
      'req:lms-loader','req:voc-loader','req:voc-excavator','req:voc-dozer',
      'req:nrt-plant','req:sme-excavator','req:training-permit','req:operator-proficiency',
      'req:field-interaction','req:external-training','req:licence-demo'
    ])[((p.n + offs - 1) % 11) + 1];

  -- Ensure every person's primary demo pathway has a matching person_requirement.
  insert into public.person_requirements(
    id, organisation_id, person_id, requirement_id, fixture_key, status, completed_at, expiry_date,
    active, source_system_id, source_record_id, source_timestamp, last_sync_at, sync_state,
    import_batch_id, notes, created_at, updated_at
  )
  select
    public.dd_fixture_uuid('pr:' || p.candidate_code || ':' || req.code),
    org_id,
    p.id,
    req.id,
    'pr:' || p.candidate_code || ':' || req.code,
    case n % 11 when 3 then 'Expired'::public.dd_requirement_status when 10 then 'Query'::public.dd_requirement_status else 'Current'::public.dd_requirement_status end,
    case when n % 11 in (3,10) then null else baseline_date - 90 end,
    case n % 11 when 3 then baseline_date - 12 when 10 then null else baseline_date + 220 end,
    true,
    source_stems,
    'DEMO-PR-' || p.candidate_code || '-' || req.code,
    baseline_ts,
    baseline_ts,
    'Current',
    baseline_import,
    'Synthetic primary pathway requirement.',
    baseline_ts,
    baseline_ts
  from (
    select p.*, (substring(p.candidate_code from '[0-9]+'))::int as n
    from public.people p where p.organisation_id = org_id
  ) p
  join public.requirements req
    on req.fixture_key = case p.n % 7
      when 0 then 'req:nrt-plant'
      when 1 then 'req:voc-loader'
      when 2 then 'req:sme-excavator'
      when 3 then 'req:training-permit'
      when 4 then 'req:operator-proficiency'
      when 5 then 'req:field-interaction'
      else 'req:external-training'
    end
  on conflict (person_id, requirement_id) where active do nothing;

  -- 50 primary work items spanning every controlled workflow state.
  insert into public.work_items(
    id, organisation_id, person_id, requirement_id, person_requirement_id, fixture_key,
    pathway_type, status, status_changed_at, due_date, available, blocking_prerequisite,
    priority, planned_date, ready_check_at, delivered_at, paperwork_checked_at,
    filed_or_sent_at, closed_at, destination, outstanding_action, owner_app_user_id,
    source_system_id, source_record_id, source_timestamp, last_sync_at, sync_state,
    import_batch_id, notes, created_at, updated_at
  )
  select
    public.dd_fixture_uuid('work:primary:' || lpad(n::text,3,'0')),
    org_id,
    p.id,
    req.id,
    pr.id,
    'work:primary:' || lpad(n::text,3,'0'),
    req.default_pathway,
    case n % 11
      when 0 then 'Planned'::public.dd_workflow_status
      when 1 then 'Ready Check Required'::public.dd_workflow_status
      when 2 then 'Ready'::public.dd_workflow_status
      when 3 then 'Blocked'::public.dd_workflow_status
      when 4 then 'In Progress'::public.dd_workflow_status
      when 5 then 'Delivered'::public.dd_workflow_status
      when 6 then 'Paperwork Check Required'::public.dd_workflow_status
      when 7 then 'Ready to File'::public.dd_workflow_status
      when 8 then 'Filed or Sent'::public.dd_workflow_status
      when 9 then 'Closed'::public.dd_workflow_status
      else 'Query'::public.dd_workflow_status
    end,
    baseline_ts,
    baseline_date + ((n % 17) - 5),
    p.availability_state in ('On Site','Available'),
    n % 11 = 3,
    case n % 11 when 3 then 'Critical'::public.dd_priority when 10 then 'High'::public.dd_priority when 1 then 'High'::public.dd_priority else 'Normal'::public.dd_priority end,
    baseline_date + ((n % 9) - 3),
    case when n % 11 >= 2 and n % 11 <= 9 then baseline_ts - interval '2 hours' else null end,
    case when n % 11 between 5 and 9 then baseline_ts - interval '1 hour' else null end,
    case when n % 11 between 7 and 9 then baseline_ts - interval '40 minutes' else null end,
    case when n % 11 between 8 and 9 then baseline_ts - interval '20 minutes' else null end,
    case when n % 11 = 9 then baseline_ts - interval '10 minutes' else null end,
    case req.default_pathway when 'External Training Request' then 'Training Processing (Demo)' else 'Evidence Folder (Mock)' end,
    case n % 11
      when 0 then 'Confirm availability and planned date'
      when 1 then 'Run Candidate Ready Check'
      when 2 then 'Start planned pathway when trainer is ready'
      when 3 then 'Resolve blocking prerequisite before assessment'
      when 4 then 'Complete remaining assessment steps'
      when 5 then 'Check paperwork completeness'
      when 6 then 'Resolve missing fields or signatures'
      when 7 then 'File or send evidence to the approved destination'
      when 8 then 'Verify downstream receipt if required'
      when 9 then 'No action — closed'
      else 'Resolve query before progression'
    end,
    trainer_id,
    source_stems,
    'DEMO-WORK-' || lpad(n::text,3,'0'),
    baseline_ts,
    baseline_ts,
    case when n % 13 = 0 then 'Stale'::public.dd_sync_state else 'Current'::public.dd_sync_state end,
    baseline_import,
    'Synthetic work item. Human outcome and approval controls remain separate.',
    baseline_ts,
    baseline_ts
  from (
    select p.*, (substring(p.candidate_code from '[0-9]+'))::int as n
    from public.people p where p.organisation_id = org_id
  ) p
  join public.requirements req
    on req.fixture_key = case p.n % 7
      when 0 then 'req:nrt-plant'
      when 1 then 'req:voc-loader'
      when 2 then 'req:sme-excavator'
      when 3 then 'req:training-permit'
      when 4 then 'req:operator-proficiency'
      when 5 then 'req:field-interaction'
      else 'req:external-training'
    end
  join public.person_requirements pr on pr.person_id = p.id and pr.requirement_id = req.id and pr.active;

  -- Extra simultaneous work for 10 people so the queue is operationally realistic.
  insert into public.work_items(
    id, organisation_id, person_id, requirement_id, person_requirement_id, fixture_key,
    pathway_type, status, status_changed_at, due_date, available, blocking_prerequisite,
    priority, planned_date, outstanding_action, owner_app_user_id, source_system_id,
    source_record_id, source_timestamp, last_sync_at, sync_state, import_batch_id, notes,
    created_at, updated_at
  )
  select
    public.dd_fixture_uuid('work:secondary:' || lpad(n::text,3,'0')),
    org_id,
    p.id,
    req.id,
    pr.id,
    'work:secondary:' || lpad(n::text,3,'0'),
    req.default_pathway,
    case n % 4 when 0 then 'Planned'::public.dd_workflow_status when 1 then 'Ready Check Required'::public.dd_workflow_status when 2 then 'Blocked'::public.dd_workflow_status else 'Ready to File'::public.dd_workflow_status end,
    baseline_ts,
    baseline_date + n,
    p.availability_state in ('On Site','Available'),
    n % 4 = 2,
    case when n % 4 = 2 then 'High'::public.dd_priority else 'Normal'::public.dd_priority end,
    baseline_date + n,
    case n % 4 when 0 then 'Confirm plan' when 1 then 'Run Candidate Ready Check' when 2 then 'Resolve prerequisite' else 'File evidence' end,
    trainer_id,
    source_manual,
    'DEMO-WORK-SECONDARY-' || lpad(n::text,3,'0'),
    baseline_ts,
    baseline_ts,
    'Manual',
    baseline_import,
    'Secondary simultaneous synthetic work item.',
    baseline_ts,
    baseline_ts
  from (
    select p.*, (substring(p.candidate_code from '[0-9]+'))::int as n
    from public.people p
    where p.organisation_id = org_id and (substring(p.candidate_code from '[0-9]+'))::int <= 10
  ) p
  join public.requirements req on req.fixture_key = case when p.n % 2 = 0 then 'req:voc-excavator' else 'req:field-interaction' end
  join public.person_requirements pr on pr.person_id = p.id and pr.requirement_id = req.id and pr.active;

  -- Ready checks for all non-Planned primary/secondary work.
  insert into public.ready_checks(
    id, organisation_id, work_item_id, fixture_key, result, checked_by_user_id, checked_at,
    blocked_reason, next_action, manager_approval_state, created_at, updated_at
  )
  select
    public.dd_fixture_uuid('ready:' || wi.fixture_key),
    org_id,
    wi.id,
    'ready:' || wi.fixture_key,
    case wi.status when 'Blocked' then 'Blocked'::public.dd_ready_result when 'Ready Check Required' then 'Pending'::public.dd_ready_result when 'Query' then 'Pending'::public.dd_ready_result else 'Ready'::public.dd_ready_result end,
    case when wi.status in ('Ready Check Required','Query') then null else trainer_id end,
    case when wi.status in ('Ready Check Required','Query') then null else baseline_ts - interval '2 hours' end,
    case when wi.status = 'Blocked' then 'Prerequisite evidence is missing or expired (synthetic demo).' else null end,
    case when wi.status = 'Blocked' then 'Resolve prerequisite and rerun Ready Check' when wi.status = 'Ready Check Required' then 'Complete the Ready Check' when wi.status = 'Query' then 'Resolve source-data query' else 'Proceed under the controlled pathway' end,
    'Not Required',
    baseline_ts,
    baseline_ts
  from public.work_items wi
  where wi.organisation_id = org_id and wi.status <> 'Planned';

  insert into public.ready_check_items(
    id, organisation_id, ready_check_id, fixture_key, control_name, is_required, is_met,
    reason, next_action, sort_order, created_at, updated_at
  )
  select
    public.dd_fixture_uuid('ready-item:' || rc.fixture_key || ':' || c.ord),
    org_id,
    rc.id,
    'ready-item:' || rc.fixture_key || ':' || c.ord,
    c.control_name,
    true,
    case when rc.result = 'Blocked' and c.ord = 3 then false when rc.result = 'Pending' then null else true end,
    case when rc.result = 'Blocked' and c.ord = 3 then 'Required prerequisite is missing/expired in the synthetic fixture.' else null end,
    case when rc.result = 'Blocked' and c.ord = 3 then 'Resolve prerequisite before assessment starts' else null end,
    c.ord,
    baseline_ts,
    baseline_ts
  from public.ready_checks rc
  cross join (values (1,'Online learning / induction complete'),(2,'Required licence or ticket evidence present'),(3,'Prerequisite training or VOC held')) c(ord, control_name)
  where rc.organisation_id = org_id;

  -- Assessment trackers for work that has started or progressed beyond delivery.
  insert into public.assessments(
    id, organisation_id, work_item_id, fixture_key, human_outcome, outcome_entered_by_user_id,
    outcome_entered_at, outcome_note, source_system_id, source_record_id, source_timestamp,
    last_sync_at, sync_state, created_at, updated_at
  )
  select
    public.dd_fixture_uuid('assessment:' || wi.fixture_key),
    org_id,
    wi.id,
    'assessment:' || wi.fixture_key,
    case when wi.status in ('In Progress','Query') then 'Pending'::public.dd_human_outcome else 'Competent'::public.dd_human_outcome end,
    case when wi.status in ('In Progress','Query') then null else trainer_id end,
    case when wi.status in ('In Progress','Query') then null else baseline_ts - interval '1 hour' end,
    case when wi.status in ('In Progress','Query') then 'No human outcome recorded yet.' else 'Synthetic human-entered demo outcome; not an autonomous system decision.' end,
    source_manual,
    'DEMO-ASSESS-' || wi.fixture_key,
    baseline_ts,
    baseline_ts,
    'Manual',
    baseline_ts,
    baseline_ts
  from public.work_items wi
  where wi.organisation_id = org_id
    and wi.status in ('In Progress','Delivered','Paperwork Check Required','Ready to File','Filed or Sent','Closed','Query');

  insert into public.assessment_steps(
    id, organisation_id, assessment_id, fixture_key, step_name, step_state,
    completed_by_user_id, completed_at, notes, sort_order, created_at, updated_at
  )
  select
    public.dd_fixture_uuid('assessment-step:' || a.fixture_key || ':' || s.ord),
    org_id,
    a.id,
    'assessment-step:' || a.fixture_key || ':' || s.ord,
    s.step_name,
    case when wi.status = 'In Progress' and s.ord >= 3 then 'Pending'::public.dd_step_state when wi.status = 'Query' and s.ord = 4 then 'Query'::public.dd_step_state else 'Complete'::public.dd_step_state end,
    case when wi.status = 'In Progress' and s.ord >= 3 then null when wi.status = 'Query' and s.ord = 4 then null else trainer_id end,
    case when wi.status = 'In Progress' and s.ord >= 3 then null when wi.status = 'Query' and s.ord = 4 then null else baseline_ts - interval '1 hour' end,
    'Synthetic pathway step.',
    s.ord,
    baseline_ts,
    baseline_ts
  from public.assessments a
  join public.work_items wi on wi.id = a.work_item_id
  cross join (values (1,'Readiness confirmed'),(2,'Theory / knowledge step'),(3,'Practical / observation step'),(4,'Evidence completeness')) s(ord, step_name)
  where a.organisation_id = org_id;

  insert into public.assessment_signatures(
    id, organisation_id, assessment_id, fixture_key, signer_role, is_required,
    signed_at, signed_by_display_name, signature_reference, created_at, updated_at
  )
  select
    public.dd_fixture_uuid('signature:' || a.fixture_key || ':candidate'),
    org_id, a.id, 'signature:' || a.fixture_key || ':candidate', 'Candidate', true,
    case when wi.status = 'In Progress' then null else baseline_ts - interval '50 minutes' end,
    case when wi.status = 'In Progress' then null else p.display_name end,
    case when wi.status = 'In Progress' then null else 'SYNTHETIC-CANDIDATE-ACK' end,
    baseline_ts, baseline_ts
  from public.assessments a
  join public.work_items wi on wi.id = a.work_item_id
  join public.people p on p.id = wi.person_id
  where a.organisation_id = org_id;

  insert into public.assessment_signatures(
    id, organisation_id, assessment_id, fixture_key, signer_role, is_required,
    signed_at, signed_by_display_name, signature_reference, created_at, updated_at
  )
  select
    public.dd_fixture_uuid('signature:' || a.fixture_key || ':assessor'),
    org_id, a.id, 'signature:' || a.fixture_key || ':assessor', 'Trainer Assessor', true,
    case when wi.status in ('In Progress','Delivered','Paperwork Check Required') then null else baseline_ts - interval '45 minutes' end,
    case when wi.status in ('In Progress','Delivered','Paperwork Check Required') then null else 'Mak' end,
    case when wi.status in ('In Progress','Delivered','Paperwork Check Required') then null else 'SYNTHETIC-ASSESSOR-SIGNATURE' end,
    baseline_ts, baseline_ts
  from public.assessments a
  join public.work_items wi on wi.id = a.work_item_id
  where a.organisation_id = org_id;

  -- Evidence and close-out state remains separate from delivery.
  insert into public.evidence_items(
    id, organisation_id, work_item_id, fixture_key, evidence_type, is_required,
    is_complete, evidence_reference, destination, captured_at, source_system_id,
    source_record_id, source_timestamp, last_sync_at, sync_state, created_at, updated_at
  )
  select
    public.dd_fixture_uuid('evidence:' || wi.fixture_key),
    org_id, wi.id, 'evidence:' || wi.fixture_key, 'Assessment evidence bundle', true,
    wi.status in ('Ready to File','Filed or Sent','Closed'),
    case when wi.status in ('Ready to File','Filed or Sent','Closed') then 'SYNTHETIC-EVIDENCE-' || wi.fixture_key else null end,
    'Egnyte (Mock) / Training Evidence',
    case when wi.status in ('Ready to File','Filed or Sent','Closed') then baseline_ts - interval '35 minutes' else null end,
    source_egnyte,
    'DEMO-EVIDENCE-' || wi.fixture_key,
    baseline_ts,
    baseline_ts,
    'Current',
    baseline_ts,
    baseline_ts
  from public.work_items wi
  where wi.organisation_id = org_id
    and wi.status in ('Delivered','Paperwork Check Required','Ready to File','Filed or Sent','Closed','Query');

  insert into public.closeout_items(
    id, organisation_id, work_item_id, fixture_key, signatures_complete, fields_checked,
    attachments_complete, agreed_file_name, destination, filed_or_sent_at, query_reason,
    checked_by_user_id, checked_at, created_at, updated_at
  )
  select
    public.dd_fixture_uuid('closeout:' || wi.fixture_key),
    org_id,
    wi.id,
    'closeout:' || wi.fixture_key,
    wi.status in ('Ready to File','Filed or Sent','Closed'),
    wi.status in ('Ready to File','Filed or Sent','Closed'),
    wi.status in ('Ready to File','Filed or Sent','Closed'),
    'DD_' || replace(p.candidate_code,'-','_') || '_' || replace(wi.pathway_type::text,' ','_') || '_DEMO.pdf',
    wi.destination,
    case when wi.status in ('Filed or Sent','Closed') then baseline_ts - interval '20 minutes' else null end,
    case when wi.status = 'Query' then 'Synthetic query: source/evidence mismatch requires human review.' else null end,
    case when wi.status in ('Ready to File','Filed or Sent','Closed') then admin_id else null end,
    case when wi.status in ('Ready to File','Filed or Sent','Closed') then baseline_ts - interval '30 minutes' else null end,
    baseline_ts,
    baseline_ts
  from public.work_items wi
  join public.people p on p.id = wi.person_id
  where wi.organisation_id = org_id
    and wi.status in ('Delivered','Paperwork Check Required','Ready to File','Filed or Sent','Closed','Query');

  -- Open/closed synthetic permits with positive-only hour logs. No universal hours target is invented.
  insert into public.training_permits(
    id, organisation_id, work_item_id, person_id, fixture_key, permit_code,
    equipment_or_task, issue_date, approval_state, approved_by_user_id, approved_at,
    workplace_trainer_display, progression_rule, progression_status,
    management_signoff_state, management_signed_by_user_id, management_signed_at,
    next_action, source_system_id, source_record_id, source_timestamp, last_sync_at,
    sync_state, created_at, updated_at
  )
  select
    public.dd_fixture_uuid('permit:' || wi.fixture_key),
    org_id,
    wi.id,
    wi.person_id,
    'permit:' || wi.fixture_key,
    'DD-PERMIT-' || right(wi.fixture_key,3),
    'Mobile Plant — Demo Equipment',
    baseline_date - 14,
    'Approved',
    manager_id,
    baseline_ts - interval '14 days',
    'Synthetic Authorised Operator',
    'Client-configured progression rule required; no universal target hours assumed.',
    case when wi.status = 'Closed' then 'Complete' else 'Developing' end,
    case when wi.status = 'Closed' then 'Approved'::public.dd_approval_state else 'Pending'::public.dd_approval_state end,
    case when wi.status = 'Closed' then manager_id else null end,
    case when wi.status = 'Closed' then baseline_ts - interval '1 day' else null end,
    case when wi.status = 'Closed' then 'Permit closed' else 'Continue supervised development and review progression' end,
    source_stems,
    'DEMO-PERMIT-' || wi.fixture_key,
    baseline_ts,
    baseline_ts,
    'Current',
    baseline_ts,
    baseline_ts
  from public.work_items wi
  where wi.organisation_id = org_id and wi.pathway_type = 'Training Permit';

  insert into public.permit_hours(
    id, organisation_id, training_permit_id, fixture_key, activity_date, hours,
    recorded_by_user_id, notes, created_at, updated_at
  )
  select public.dd_fixture_uuid('permit-hours:' || tp.fixture_key || ':1'), org_id, tp.id,
    'permit-hours:' || tp.fixture_key || ':1', baseline_date - 10, 6.00, trainer_id,
    'Synthetic supervised operating hours.', baseline_ts, baseline_ts
  from public.training_permits tp where tp.organisation_id = org_id;

  insert into public.permit_hours(
    id, organisation_id, training_permit_id, fixture_key, activity_date, hours,
    recorded_by_user_id, notes, created_at, updated_at
  )
  select public.dd_fixture_uuid('permit-hours:' || tp.fixture_key || ':2'), org_id, tp.id,
    'permit-hours:' || tp.fixture_key || ':2', baseline_date - 5, 8.50, trainer_id,
    'Synthetic supervised operating hours.', baseline_ts, baseline_ts
  from public.training_permits tp where tp.organisation_id = org_id;

  insert into public.training_requests(
    id, organisation_id, person_id, work_item_id, fixture_key, request_type,
    approval_state, requested_by_user_id, approved_by_user_id, approved_at,
    provider_status, due_date, next_action, source_system_id, source_record_id,
    source_timestamp, last_sync_at, sync_state, created_at, updated_at
  )
  select
    public.dd_fixture_uuid('training-request:' || wi.fixture_key),
    org_id,
    wi.person_id,
    wi.id,
    'training-request:' || wi.fixture_key,
    'External course / provider booking (Demo)',
    case when wi.status in ('Filed or Sent','Closed') then 'Approved'::public.dd_approval_state else 'Pending'::public.dd_approval_state end,
    supervisor_id,
    case when wi.status in ('Filed or Sent','Closed') then manager_id else null end,
    case when wi.status in ('Filed or Sent','Closed') then baseline_ts - interval '2 days' else null end,
    case when wi.status in ('Filed or Sent','Closed') then 'Booked' else 'Awaiting Approval' end,
    wi.due_date,
    case when wi.status in ('Filed or Sent','Closed') then 'Track completion evidence' else 'Obtain configured approval' end,
    source_m365,
    'DEMO-EXT-' || wi.fixture_key,
    baseline_ts,
    baseline_ts,
    'Current',
    baseline_ts,
    baseline_ts
  from public.work_items wi
  where wi.organisation_id = org_id and wi.pathway_type = 'External Training Request';

  insert into public.recurring_tasks(
    id, organisation_id, site_id, fixture_key, task_name, period_start, period_end,
    target_count, current_count, owner_app_user_id, due_date, status, next_action,
    created_at, updated_at
  ) values
    (public.dd_fixture_uuid('task:gap'), org_id, site_id, 'task:gap', 'Training GAP report current', baseline_date - 7, baseline_date + 6, 1, 1, trainer_id, baseline_date, 'Complete', null, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('task:matrix'), org_id, site_id, 'task:matrix', 'Training matrix current', baseline_date - 7, baseline_date + 6, 1, 0, trainer_id, baseline_date + 1, 'In Progress', 'Review and publish current matrix view', baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('task:field-interaction'), org_id, site_id, 'task:field-interaction', 'Field Interaction target (demo configurable)', baseline_date - 7, baseline_date + 6, 2, 1, trainer_id, baseline_date + 4, 'In Progress', 'Complete remaining configured field interaction', baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('task:operator-proficiency'), org_id, site_id, 'task:operator-proficiency', 'Operator Proficiency target (demo configurable)', baseline_date - 7, baseline_date + 6, 2, 0, trainer_id, baseline_date + 5, 'Not Started', 'Plan configured proficiency activity', baseline_ts, baseline_ts);

  insert into public.sync_events(
    id, organisation_id, source_system_id, fixture_key, event_type, started_at,
    completed_at, sync_state, records_read, records_written, error_message, created_at
  ) values
    (public.dd_fixture_uuid('sync:stems-baseline'), org_id, source_stems, 'sync:stems-baseline', 'Synthetic read-only sync example', baseline_ts - interval '1 hour', baseline_ts - interval '59 minutes', 'Current', 50, 0, null, baseline_ts),
    (public.dd_fixture_uuid('sync:lms-pending'), org_id, source_lms, 'sync:lms-pending', 'Synthetic LMS sync example', baseline_ts - interval '20 minutes', null, 'Pending', 0, 0, null, baseline_ts),
    (public.dd_fixture_uuid('sync:egnyte-query'), org_id, source_egnyte, 'sync:egnyte-query', 'Synthetic evidence destination example', baseline_ts - interval '2 hours', baseline_ts - interval '119 minutes', 'Query', 8, 0, 'Mock connector — no live write performed.', baseline_ts);

  insert into public.app_configuration(id, organisation_id, fixture_key, config_key, config_value, created_at, updated_at) values
    (public.dd_fixture_uuid('config:brand'), org_id, 'config:brand', 'brand', '"Dustin & Diesel"'::jsonb, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('config:site'), org_id, 'config:site', 'demo_site', '"Perth Training"'::jsonb, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('config:trainer'), org_id, 'config:trainer', 'demo_trainer', '"Mak"'::jsonb, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('config:data-rule'), org_id, 'config:data-rule', 'data_rule', '"Synthetic demonstration data only"'::jsonb, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('config:reference-date'), org_id, 'config:reference-date', 'demo_reference_date', '"2026-08-26"'::jsonb, baseline_ts, baseline_ts),
    (public.dd_fixture_uuid('config:permit-rule'), org_id, 'config:permit-rule', 'permit_progression_rule', '{"mode":"client_configured","numeric_target":null}'::jsonb, baseline_ts, baseline_ts);

  return jsonb_build_object(
    'organisation', 'Dustin & Diesel',
    'site', 'Perth Training',
    'trainer', 'Mak',
    'people', (select count(*) from public.people where organisation_id = org_id),
    'person_requirements', (select count(*) from public.person_requirements where organisation_id = org_id),
    'work_items', (select count(*) from public.work_items where organisation_id = org_id),
    'ready_checks', (select count(*) from public.ready_checks where organisation_id = org_id),
    'app_users', (select count(*) from public.app_users where organisation_id = org_id),
    'reset_at', baseline_ts,
    'synthetic_only', true
  );
end;
$$;

revoke all on function public.dd_reset_demo() from public, anon, authenticated;

comment on function public.dd_reset_demo() is
'Destructive only to the Dustin & Diesel synthetic organisation fixture. Service/database administration only.';
