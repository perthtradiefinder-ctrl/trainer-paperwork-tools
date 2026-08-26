-- Dustin & Diesel — Stages 1–3 acceptance tests
-- Run after migrations and seed on the dedicated Dustin & Diesel Supabase project.
-- Tests are transactional and finish with a rollback to preserve the approved baseline.

begin;

-- Ensure baseline exists.
select public.dd_reset_demo();

-- Gate: expected synthetic foundation exists.
do $$
declare
  org_id uuid := public.dd_fixture_uuid('org:perth-training');
begin
  if (select count(*) from public.people where organisation_id = org_id) <> 50 then
    raise exception 'FAIL: expected exactly 50 synthetic people';
  end if;

  if (select count(*) from public.app_users where organisation_id = org_id) <> 4 then
    raise exception 'FAIL: expected four synthetic app roles';
  end if;

  if (select count(distinct pathway_type) from public.work_items where organisation_id = org_id) <> 7 then
    raise exception 'FAIL: not every required pathway is represented';
  end if;

  if (select count(distinct status) from public.work_items where organisation_id = org_id) <> 11 then
    raise exception 'FAIL: not every controlled workflow status is represented';
  end if;
end $$;

-- Acceptance 1:
-- Change one linked person requirement and prove the same record is visible through
-- People, Work Queue, Matrix, Dashboard feed, report feed and Handover feed.
do $$
declare
  target_pr uuid;
begin
  select person_requirement_id into target_pr
  from public.v_handover_requirement_feed
  where person_requirement_id is not null
  order by work_item_id
  limit 1;

  if target_pr is null then
    raise exception 'FAIL A1: no linked open person requirement found';
  end if;

  update public.person_requirements
  set status = 'Expired', notes = 'Acceptance test A1 — shared source record'
  where id = target_pr;

  if not exists (select 1 from public.v_people_requirements where person_requirement_id = target_pr and requirement_status = 'Expired') then
    raise exception 'FAIL A1: People requirement view did not reflect changed record';
  end if;
  if not exists (select 1 from public.v_work_queue where person_requirement_id = target_pr and requirement_status = 'Expired') then
    raise exception 'FAIL A1: Work Queue did not reflect changed record';
  end if;
  if not exists (select 1 from public.v_matrix where person_requirement_id = target_pr and status = 'Expired') then
    raise exception 'FAIL A1: Matrix did not reflect changed record';
  end if;
  if not exists (select 1 from public.v_dashboard_requirement_feed where person_requirement_id = target_pr and status = 'Expired') then
    raise exception 'FAIL A1: Dashboard feed did not reflect changed record';
  end if;
  if not exists (select 1 from public.v_report_training_gap where person_requirement_id = target_pr and requirement_status = 'Expired') then
    raise exception 'FAIL A1: Training GAP report feed did not reflect changed record';
  end if;
  if not exists (select 1 from public.v_handover_requirement_feed where person_requirement_id = target_pr and requirement_status = 'Expired') then
    raise exception 'FAIL A1: Handover feed did not reflect changed record';
  end if;
end $$;

-- Acceptance 2:
-- Reset twice and compare stable fixture identity plus counts.
do $$
declare
  people_count_1 integer;
  people_count_2 integer;
  requirement_count_1 integer;
  requirement_count_2 integer;
  work_count_1 integer;
  work_count_2 integer;
  person_001_id_1 uuid;
  person_001_id_2 uuid;
  work_001_id_1 uuid;
  work_001_id_2 uuid;
begin
  perform public.dd_reset_demo();

  select count(*) into people_count_1 from public.people where organisation_id = public.dd_fixture_uuid('org:perth-training');
  select count(*) into requirement_count_1 from public.person_requirements where organisation_id = public.dd_fixture_uuid('org:perth-training');
  select count(*) into work_count_1 from public.work_items where organisation_id = public.dd_fixture_uuid('org:perth-training');
  select id into person_001_id_1 from public.people where fixture_key = 'person:001';
  select id into work_001_id_1 from public.work_items where fixture_key = 'work:primary:001';

  perform public.dd_reset_demo();

  select count(*) into people_count_2 from public.people where organisation_id = public.dd_fixture_uuid('org:perth-training');
  select count(*) into requirement_count_2 from public.person_requirements where organisation_id = public.dd_fixture_uuid('org:perth-training');
  select count(*) into work_count_2 from public.work_items where organisation_id = public.dd_fixture_uuid('org:perth-training');
  select id into person_001_id_2 from public.people where fixture_key = 'person:001';
  select id into work_001_id_2 from public.work_items where fixture_key = 'work:primary:001';

  if people_count_1 <> people_count_2 or requirement_count_1 <> requirement_count_2 or work_count_1 <> work_count_2 then
    raise exception 'FAIL A2: reset changed seeded record counts';
  end if;
  if person_001_id_1 is distinct from person_001_id_2 or work_001_id_1 is distinct from work_001_id_2 then
    raise exception 'FAIL A2: reset changed stable fixture IDs';
  end if;
end $$;

-- Acceptance 3:
-- Negative permit hours must be rejected at the database layer.
do $$
declare
  org_id uuid := public.dd_fixture_uuid('org:perth-training');
  permit_id uuid;
  rejected boolean := false;
begin
  select id into permit_id from public.training_permits where organisation_id = org_id limit 1;
  if permit_id is null then
    raise exception 'FAIL A3: no seeded Training Permit available';
  end if;

  begin
    insert into public.permit_hours(
      id, organisation_id, training_permit_id, fixture_key, activity_date, hours,
      recorded_by_user_id, notes
    ) values (
      public.dd_fixture_uuid('acceptance:negative-hours'), org_id, permit_id,
      'acceptance:negative-hours', date '2026-08-26', -1,
      public.dd_fixture_uuid('app-user:mak'), 'Must fail'
    );
  exception when check_violation then
    rejected := true;
  end;

  if not rejected then
    raise exception 'FAIL A3: negative permit hours were accepted';
  end if;
end $$;

-- Acceptance 4:
-- Invalid workflow status values must be rejected.
do $$
declare
  rejected boolean := false;
begin
  begin
    perform 'Definitely Not A Valid Status'::public.dd_workflow_status;
  exception when invalid_text_representation then
    rejected := true;
  end;

  if not rejected then
    raise exception 'FAIL A4: invalid workflow status was accepted';
  end if;
end $$;

-- Acceptance 5:
-- No real-looking government identifier fields are present on the synthetic person model,
-- and every candidate identifier is explicitly demo-scoped.
do $$
declare
  forbidden_column_count integer;
  non_demo_code_count integer;
  non_synthetic_signature_count integer;
begin
  select count(*) into forbidden_column_count
  from information_schema.columns
  where table_schema = 'public'
    and table_name = 'people'
    and lower(column_name) in (
      'usi','usi_number','licence_number','license_number','drivers_licence',
      'drivers_license','government_id','passport_number','medicare_number'
    );

  if forbidden_column_count <> 0 then
    raise exception 'FAIL A5: people table contains prohibited government identifier field(s)';
  end if;

  select count(*) into non_demo_code_count
  from public.people
  where candidate_code !~ '^DD-DEMO-[0-9]{3}$';

  if non_demo_code_count <> 0 then
    raise exception 'FAIL A5: candidate code is not explicitly synthetic/demo-scoped';
  end if;

  select count(*) into non_synthetic_signature_count
  from public.assessment_signatures
  where signature_reference is not null
    and signature_reference not like 'SYNTHETIC-%';

  if non_synthetic_signature_count <> 0 then
    raise exception 'FAIL A5: non-synthetic signature reference detected';
  end if;
end $$;

-- Acceptance 6:
-- Trainer may update workflow data but cannot masquerade as a Training Manager approval actor.
do $$
declare
  trainer_auth uuid := public.dd_fixture_uuid('auth:mak');
  trainer_id uuid := public.dd_fixture_uuid('app-user:mak');
  manager_auth uuid := public.dd_fixture_uuid('auth:training-manager');
  manager_id uuid := public.dd_fixture_uuid('app-user:training-manager');
  target_ready_check uuid;
  trainer_rejected boolean := false;
begin
  select id into target_ready_check
  from public.ready_checks
  where organisation_id = public.dd_fixture_uuid('org:perth-training')
  order by fixture_key
  limit 1;

  if target_ready_check is null then
    raise exception 'FAIL A6: no Ready Check available';
  end if;

  perform set_config('request.jwt.claim.sub', trainer_auth::text, true);

  begin
    update public.ready_checks
    set manager_approval_state = 'Approved',
        approved_by_user_id = trainer_id,
        approved_at = now()
    where id = target_ready_check;
  exception when insufficient_privilege then
    trainer_rejected := true;
  end;

  if not trainer_rejected then
    raise exception 'FAIL A6: Trainer was allowed to record Management approval';
  end if;

  -- Positive control: authenticated Training Manager can record own approval.
  perform set_config('request.jwt.claim.sub', manager_auth::text, true);

  update public.ready_checks
  set manager_approval_state = 'Approved',
      approved_by_user_id = manager_id,
      approved_at = now()
  where id = target_ready_check;

  if not exists (
    select 1 from public.ready_checks
    where id = target_ready_check
      and manager_approval_state = 'Approved'
      and approved_by_user_id = manager_id
  ) then
    raise exception 'FAIL A6: Training Manager positive control failed';
  end if;

  perform set_config('request.jwt.claim.sub', '', true);
end $$;

-- Additional definition-of-done integrity checks.
do $$
declare
  org_id uuid := public.dd_fixture_uuid('org:perth-training');
begin
  if exists (select 1 from public.permit_hours where organisation_id = org_id and hours < 0) then
    raise exception 'FAIL DOD: negative permit hours found';
  end if;

  if exists (
    select person_id, requirement_id
    from public.person_requirements
    where organisation_id = org_id and active
    group by person_id, requirement_id
    having count(*) > 1
  ) then
    raise exception 'FAIL DOD: duplicate active person-requirement pair found';
  end if;

  if not exists (select 1 from public.work_items where organisation_id = org_id and status = 'Blocked') then
    raise exception 'FAIL DOD: missing Blocked workflow example';
  end if;
  if not exists (select 1 from public.work_items where organisation_id = org_id and status = 'Query') then
    raise exception 'FAIL DOD: missing Query workflow example';
  end if;
  if not exists (select 1 from public.work_items where organisation_id = org_id and status = 'Closed') then
    raise exception 'FAIL DOD: missing Closed workflow example';
  end if;
  if not exists (
    select 1 from public.assessment_signatures s
    where s.organisation_id = org_id and s.is_required and s.signed_at is null
  ) then
    raise exception 'FAIL DOD: missing-signature example not seeded';
  end if;
  if not exists (
    select 1 from public.work_items
    where organisation_id = org_id and status = 'Delivered' and paperwork_checked_at is null
  ) then
    raise exception 'FAIL DOD: delivered-but-unchecked example not seeded';
  end if;
  if not exists (
    select 1 from public.work_items
    where organisation_id = org_id and status = 'Ready to File' and filed_or_sent_at is null
  ) then
    raise exception 'FAIL DOD: checked-but-unfiled example not seeded';
  end if;
end $$;

select
  'PASS' as stages_1_3_acceptance,
  (select count(*) from public.people where organisation_id = public.dd_fixture_uuid('org:perth-training')) as people,
  (select count(*) from public.person_requirements where organisation_id = public.dd_fixture_uuid('org:perth-training')) as person_requirements,
  (select count(*) from public.work_items where organisation_id = public.dd_fixture_uuid('org:perth-training')) as work_items,
  (select count(*) from public.ready_checks where organisation_id = public.dd_fixture_uuid('org:perth-training')) as ready_checks,
  (select count(*) from public.training_permits where organisation_id = public.dd_fixture_uuid('org:perth-training')) as permits,
  (select count(*) from public.app_users where organisation_id = public.dd_fixture_uuid('org:perth-training')) as app_users;

rollback;
