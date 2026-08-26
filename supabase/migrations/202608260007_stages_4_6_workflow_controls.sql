-- Dustin & Diesel — Stages 4–6
-- Work Queue / Ready Check controls, central transition guard and reset augmentation.

alter table public.ready_checks
  add column if not exists verification_required boolean not null default false,
  add column if not exists verification_reason text;

alter table public.ready_check_items
  add column if not exists source_system_id uuid references public.source_systems(id) on delete set null,
  add column if not exists source_timestamp timestamptz,
  add column if not exists last_sync_at timestamptz,
  add column if not exists sync_state public.dd_sync_state not null default 'Manual';

create index if not exists idx_ready_check_items_source_system_id on public.ready_check_items(source_system_id);

do $$
begin
  if to_regprocedure('public.dd_reset_demo_stage_1_3()') is null and to_regprocedure('public.dd_reset_demo()') is not null then
    alter function public.dd_reset_demo() rename to dd_reset_demo_stage_1_3;
  end if;
end $$;

create or replace function public.dd_seed_stage_4_6()
returns jsonb language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  org_id uuid := public.dd_fixture_uuid('org:perth-training');
  source_manual uuid := public.dd_fixture_uuid('source:manual-demo');
  source_stems uuid := public.dd_fixture_uuid('source:stems-mock');
  source_lms uuid := public.dd_fixture_uuid('source:lms-one-mock');
  source_m365 uuid := public.dd_fixture_uuid('source:m365-mock');
  baseline_ts timestamptz := '2026-08-26 08:00:00+08';
begin
  delete from public.ready_check_items where organisation_id = org_id;
  insert into public.ready_check_items(id,organisation_id,ready_check_id,fixture_key,control_name,is_required,is_met,reason,next_action,sort_order,source_system_id,source_timestamp,last_sync_at,sync_state,created_at,updated_at)
  select
    public.dd_fixture_uuid('ready-item-v46:'||rc.fixture_key||':'||c.ord),org_id,rc.id,'ready-item-v46:'||rc.fixture_key||':'||c.ord,c.control_name,
    case when c.ord=6 then wi.pathway_type in ('Operator Proficiency','SME-supported VOC') when c.ord=9 then right(wi.fixture_key,3)::int%10=0 else true end,
    case when wi.status='Blocked' and c.ord in (3,5,7) then false else true end,
    case when wi.status='Blocked' and c.ord=3 then 'Perth Training site induction is missing or expired in the synthetic source.' when wi.status='Blocked' and c.ord=5 then 'Required prerequisite training evidence is not current.' when wi.status='Blocked' and c.ord=7 then 'Required licence/ticket evidence has not been verified.' when wi.status='Query' and c.ord=1 then 'Online-learning source is stale and requires verification.' else null end,
    case when wi.status='Blocked' and c.ord=3 then 'Complete or verify the Perth Training site induction before assessment.' when wi.status='Blocked' and c.ord=5 then 'Locate current prerequisite evidence or complete the prerequisite before assessment.' when wi.status='Blocked' and c.ord=7 then 'Verify approved licence/ticket evidence before assessment.' when wi.status='Query' and c.ord=1 then 'Refresh the LMS record or manually verify the authoritative source before progressing.' else null end,
    c.ord,
    case c.ord when 1 then source_lms when 2 then source_stems when 3 then source_stems when 4 then source_manual when 5 then source_stems when 6 then source_stems when 7 then source_stems when 8 then source_m365 else source_manual end,
    case when wi.status='Query' and c.ord=1 then baseline_ts-interval '72 hours' else baseline_ts-interval '30 minutes' end,
    case when wi.status='Query' and c.ord=1 then baseline_ts-interval '72 hours' else baseline_ts-interval '30 minutes' end,
    case when wi.status='Query' and c.ord=1 then 'Stale'::public.dd_sync_state when c.ord in (4,9) then 'Manual'::public.dd_sync_state else 'Current'::public.dd_sync_state end,
    baseline_ts,baseline_ts
  from public.ready_checks rc join public.work_items wi on wi.id=rc.work_item_id
  cross join (values (1,'Online learning complete'),(2,'Company induction complete'),(3,'Site/client induction complete'),(4,'SOP/procedure requirements complete'),(5,'Prerequisite training held'),(6,'Prerequisite VOC held where required'),(7,'Required licence/ticket held'),(8,'Required approval present'),(9,'Support/LLN note recorded where required')) c(ord,control_name)
  where rc.organisation_id=org_id;

  update public.ready_checks rc set
    verification_required=(wi.status='Query'),
    verification_reason=case when wi.status='Query' then 'One or more readiness controls require source verification before progression.' else null end,
    result=case when wi.status='Blocked' then 'Blocked'::public.dd_ready_result when wi.status in ('Ready Check Required','Query') then 'Pending'::public.dd_ready_result else 'Ready'::public.dd_ready_result end,
    blocked_reason=case when wi.status='Blocked' then 'One or more prerequisite controls failed. Review the individual failures below.' else null end,
    next_action=case when wi.status='Blocked' then 'Resolve every failed prerequisite and rerun Candidate Ready Check.' when wi.status='Query' then 'Verify stale or unavailable source evidence and rerun Candidate Ready Check.' when wi.status='Ready Check Required' then 'Review the nine readiness controls and complete Candidate Ready Check.' else 'Proceed under the controlled pathway.' end,
    updated_at=baseline_ts
  from public.work_items wi where rc.work_item_id=wi.id and rc.organisation_id=org_id;

  return jsonb_build_object('ready_checks',(select count(*) from public.ready_checks where organisation_id=org_id),'ready_check_items',(select count(*) from public.ready_check_items where organisation_id=org_id),'controls_per_check',9,'synthetic_only',true);
end;$$;
revoke all on function public.dd_seed_stage_4_6() from public, anon, authenticated;
grant execute on function public.dd_seed_stage_4_6() to service_role;

create or replace function public.dd_reset_demo()
returns jsonb language plpgsql security definer set search_path=public,pg_temp
as $$declare base_result jsonb;stage_result jsonb;begin base_result:=public.dd_reset_demo_stage_1_3();stage_result:=public.dd_seed_stage_4_6();return base_result||jsonb_build_object('stages_4_6',stage_result);end;$$;
revoke all on function public.dd_reset_demo() from public,anon,authenticated;
grant execute on function public.dd_reset_demo() to service_role;

create or replace function public.dd_current_app_user_id()
returns uuid language sql stable security definer set search_path=public,auth,pg_temp
as $$select coalesce(nullif(current_setting('dd.actor_app_user_id',true),'')::uuid,(select u.id from public.app_users u where u.auth_user_id=auth.uid() and u.is_active limit 1))$$;
revoke all on function public.dd_current_app_user_id() from public,anon,authenticated;

create or replace function public.dd_audit_state_change()
returns trigger language plpgsql security definer set search_path=public,auth,pg_temp
as $$declare transition_reason text:=nullif(current_setting('dd.transition_reason',true),'');begin if new.status::text is distinct from old.status::text then new.status_changed_at=now();insert into public.audit_events(organisation_id,actor_app_user_id,entity_type,entity_id,action,previous_state,new_state,source_system_id,source_record_id,reason) values(new.organisation_id,public.dd_current_app_user_id(),tg_table_name,new.id,'status_change',old.status::text,new.status::text,new.source_system_id,new.source_record_id,coalesce(transition_reason,new.notes));end if;return new;end;$$;
revoke all on function public.dd_audit_state_change() from public,anon,authenticated;

create or replace function public.dd_transition_work_item(p_work_item_id uuid,p_target_status public.dd_workflow_status,p_actor_app_user_id uuid,p_reason text default null)
returns jsonb language plpgsql security definer set search_path=public,pg_temp
as $$
declare wi public.work_items%rowtype;actor public.app_users%rowtype;rc public.ready_checks%rowtype;incomplete_count integer;freshness_count integer;transition_allowed boolean:=false;
begin
  select * into wi from public.work_items where id=p_work_item_id for update;if not found then raise exception 'Work item not found' using errcode='P0002';end if;
  select * into actor from public.app_users where id=p_actor_app_user_id and is_active;if not found or actor.organisation_id<>wi.organisation_id then raise exception 'Valid same-organisation actor is required' using errcode='42501';end if;
  if actor.app_role not in ('trainer_assessor','training_admin','training_manager') then raise exception 'Role is not permitted to transition training work' using errcode='42501';end if;
  if wi.status=p_target_status then return jsonb_build_object('work_item_id',wi.id,'status',wi.status,'changed',false);end if;
  if wi.status='Blocked' and p_target_status='In Progress' then raise exception 'Blocked work cannot move to In Progress. Resolve failed prerequisites and rerun Candidate Ready Check.' using errcode='23514';end if;
  if wi.status='Delivered' and p_target_status='Closed' then raise exception 'Delivered cannot jump directly to Closed. Paperwork Check and filing controls must be completed.' using errcode='23514';end if;
  if wi.status='Ready to File' and p_target_status='Closed' then raise exception 'Ready to File cannot become Closed before Filed or Sent.' using errcode='23514';end if;
  if wi.status='Query' and coalesce(btrim(p_reason),'')='' then raise exception 'Query requires a recorded resolution or verification reason before normal progression.' using errcode='23514';end if;
  if p_target_status='In Progress' then
    if wi.status<>'Ready' then raise exception 'Only Ready work can start In Progress.' using errcode='23514';end if;
    select * into rc from public.ready_checks where work_item_id=wi.id;
    if not found or rc.result<>'Ready' or rc.verification_required then raise exception 'Candidate Ready Check is not fully Ready.' using errcode='23514';end if;
    select count(*) into incomplete_count from public.ready_check_items rci where rci.ready_check_id=rc.id and rci.is_required and rci.is_met is distinct from true;
    select count(*) into freshness_count from public.ready_check_items rci where rci.ready_check_id=rc.id and rci.is_required and (rci.sync_state in ('Pending','Stale','Failed','Query') or (rci.source_system_id is not null and rci.sync_state<>'Manual' and (rci.source_timestamp is null or rci.last_sync_at is null)));
    if incomplete_count>0 then raise exception 'Candidate Ready Check contains incomplete required controls.' using errcode='23514';end if;
    if freshness_count>0 then raise exception 'Candidate Ready Check contains stale, failed, pending or unverifiable source evidence.' using errcode='23514';end if;
  end if;
  transition_allowed:=case wi.status when 'Planned' then p_target_status in ('Ready Check Required','Ready','Blocked','Query') when 'Ready Check Required' then p_target_status in ('Ready','Blocked','Query') when 'Ready' then p_target_status in ('In Progress','Query','Blocked') when 'Blocked' then p_target_status in ('Ready Check Required','Ready','Query') when 'Query' then p_target_status in ('Ready Check Required','Ready','Blocked') when 'In Progress' then p_target_status in ('Delivered','Query') when 'Delivered' then p_target_status in ('Paperwork Check Required','Query') when 'Paperwork Check Required' then p_target_status in ('Ready to File','Query') when 'Ready to File' then p_target_status in ('Filed or Sent','Query') when 'Filed or Sent' then p_target_status in ('Closed','Query') else false end;
  if not transition_allowed then raise exception 'Transition from % to % is not permitted',wi.status,p_target_status using errcode='23514';end if;
  perform set_config('dd.actor_app_user_id',actor.id::text,true);perform set_config('dd.transition_reason',coalesce(p_reason,''),true);
  update public.work_items set status=p_target_status,ready_check_at=case when p_target_status in ('Ready','Blocked','Query') then coalesce(ready_check_at,now()) else ready_check_at end,delivered_at=case when p_target_status='Delivered' then coalesce(delivered_at,now()) else delivered_at end,paperwork_checked_at=case when p_target_status='Ready to File' then coalesce(paperwork_checked_at,now()) else paperwork_checked_at end,filed_or_sent_at=case when p_target_status='Filed or Sent' then coalesce(filed_or_sent_at,now()) else filed_or_sent_at end,closed_at=case when p_target_status='Closed' then coalesce(closed_at,now()) else closed_at end where id=wi.id;
  return jsonb_build_object('work_item_id',wi.id,'previous_status',wi.status,'status',p_target_status,'changed',true,'actor',actor.display_name);
end;$$;
revoke all on function public.dd_transition_work_item(uuid,public.dd_workflow_status,uuid,text) from public,anon,authenticated;
grant execute on function public.dd_transition_work_item(uuid,public.dd_workflow_status,uuid,text) to service_role;

create or replace function public.dd_evaluate_ready_check(p_work_item_id uuid,p_actor_app_user_id uuid)
returns jsonb language plpgsql security definer set search_path=public,pg_temp
as $$
declare wi public.work_items%rowtype;rc public.ready_checks%rowtype;actor public.app_users%rowtype;failed_count integer;unknown_count integer;freshness_count integer;target_status public.dd_workflow_status;target_result public.dd_ready_result;reason_text text;
begin
  select * into wi from public.work_items where id=p_work_item_id for update;if not found then raise exception 'Work item not found' using errcode='P0002';end if;
  select * into actor from public.app_users where id=p_actor_app_user_id and is_active;if not found or actor.organisation_id<>wi.organisation_id then raise exception 'Valid same-organisation actor is required' using errcode='42501';end if;
  if actor.app_role not in ('trainer_assessor','training_admin','training_manager') then raise exception 'Role is not permitted to evaluate Candidate Ready Check' using errcode='42501';end if;
  select * into rc from public.ready_checks where work_item_id=wi.id for update;if not found then raise exception 'Candidate Ready Check is required before progression' using errcode='23514';end if;
  select count(*) into failed_count from public.ready_check_items where ready_check_id=rc.id and is_required and is_met=false;
  select count(*) into unknown_count from public.ready_check_items where ready_check_id=rc.id and is_required and is_met is null;
  select count(*) into freshness_count from public.ready_check_items rci where rci.ready_check_id=rc.id and rci.is_required and (rci.sync_state in ('Pending','Stale','Failed','Query') or (rci.source_system_id is not null and rci.sync_state<>'Manual' and (rci.source_timestamp is null or rci.last_sync_at is null)));
  if failed_count>0 then target_status:='Blocked';target_result:='Blocked';reason_text:=failed_count||' required prerequisite control(s) failed.';elsif unknown_count>0 or freshness_count>0 then target_status:='Query';target_result:='Pending';reason_text:='Verification required: '||(unknown_count+freshness_count)||' readiness control(s) are incomplete, stale, failed, pending or unavailable.';else target_status:='Ready';target_result:='Ready';reason_text:='All required readiness controls passed with acceptable source freshness.';end if;
  update public.ready_checks set result=target_result,checked_by_user_id=actor.id,checked_at=now(),blocked_reason=case when target_status='Blocked' then reason_text else null end,verification_required=(target_status='Query'),verification_reason=case when target_status='Query' then reason_text else null end,next_action=case when target_status='Blocked' then 'Resolve every failed prerequisite and rerun Candidate Ready Check.' when target_status='Query' then 'Verify source evidence and rerun Candidate Ready Check.' else 'Candidate is Ready. Start is now permitted.' end where id=rc.id;
  perform public.dd_transition_work_item(wi.id,target_status,actor.id,reason_text);
  return jsonb_build_object('work_item_id',wi.id,'ready_check_id',rc.id,'status',target_status,'result',target_result,'failed_controls',failed_count,'unknown_controls',unknown_count,'freshness_issues',freshness_count,'verification_required',target_status='Query','message',reason_text);
end;$$;
revoke all on function public.dd_evaluate_ready_check(uuid,uuid) from public,anon,authenticated;
grant execute on function public.dd_evaluate_ready_check(uuid,uuid) to service_role;

create or replace view public.v_work_queue_ui with(security_invoker=true) as
select wi.id work_item_id,wi.fixture_key,p.id person_id,p.candidate_code,p.display_name candidate_name,req.name requirement_name,req.code requirement_code,wi.pathway_type,d.name department_name,r.name role_name,p.availability_state,wi.priority,wi.due_date,pr.expiry_date,wi.status,wi.blocking_prerequisite,ss.system_name source_system,wi.source_timestamp,wi.last_sync_at,wi.sync_state,au.display_name owner_name,wi.outstanding_action next_action,rc.id ready_check_id,rc.result ready_check_result,rc.verification_required,rc.verification_reason
from public.work_items wi join public.people p on p.id=wi.person_id left join public.requirements req on req.id=wi.requirement_id left join public.person_requirements pr on pr.id=wi.person_requirement_id left join public.departments d on d.id=p.department_id left join public.roles r on r.id=p.role_id left join public.source_systems ss on ss.id=wi.source_system_id left join public.app_users au on au.id=wi.owner_app_user_id left join public.ready_checks rc on rc.work_item_id=wi.id;

create or replace view public.v_ready_check_detail with(security_invoker=true) as
select rc.id ready_check_id,rc.work_item_id,rc.result ready_check_result,rc.blocked_reason,rc.verification_required,rc.verification_reason,rc.next_action ready_check_next_action,rc.checked_at,p.candidate_code,p.display_name candidate_name,req.name requirement_name,wi.pathway_type,wi.status work_status,rci.id ready_check_item_id,rci.sort_order,rci.control_name,rci.is_required,rci.is_met,rci.reason,rci.next_action,ss.system_name source_system,rci.source_timestamp,rci.last_sync_at,rci.sync_state
from public.ready_checks rc join public.work_items wi on wi.id=rc.work_item_id join public.people p on p.id=wi.person_id left join public.requirements req on req.id=wi.requirement_id join public.ready_check_items rci on rci.ready_check_id=rc.id left join public.source_systems ss on ss.id=rci.source_system_id;

select public.dd_reset_demo();
