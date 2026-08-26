-- Dustin & Diesel — Stages 7–10 final evidence-integrity control and acceptance gate.
-- Scope only: Profiles, Pathways, Human Outcomes, Training Permits.
-- Do not add Stage 11–14 Close-Out, Matrix, Dashboard or Alerts here.

create or replace function public.dd_remove_evidence_item(
  p_evidence_item_id uuid,
  p_actor_app_user_id uuid,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = 'public', 'pg_temp'
as $$
declare
  ev public.evidence_items%rowtype;
  actor public.app_users%rowtype;
  before_outcome public.human_outcomes%rowtype;
  after_outcome public.human_outcomes%rowtype;
begin
  if coalesce(btrim(p_reason), '') = '' then
    raise exception 'Evidence removal requires a recorded reason' using errcode='23514';
  end if;

  select * into ev from public.evidence_items where id=p_evidence_item_id for update;
  if not found then raise exception 'Evidence item not found' using errcode='P0002'; end if;

  select * into actor from public.app_users where id=p_actor_app_user_id and is_active;
  if not found or actor.organisation_id<>ev.organisation_id or actor.app_role not in ('trainer_assessor','training_admin','training_manager') then
    raise exception 'Authorised training staff actor required' using errcode='42501';
  end if;

  select * into before_outcome
  from public.human_outcomes
  where work_item_id=ev.work_item_id and is_current
  limit 1;

  delete from public.evidence_items where id=ev.id;

  select * into after_outcome
  from public.human_outcomes
  where work_item_id=ev.work_item_id and is_current
  limit 1;

  insert into public.audit_events(
    organisation_id, actor_app_user_id, entity_type, entity_id, action,
    previous_state, new_state, evidence_reference, reason
  ) values (
    ev.organisation_id, actor.id, 'evidence_items', ev.id, 'remove_evidence_item',
    case when ev.is_complete then 'Complete' else 'Incomplete' end,
    'Removed', ev.evidence_reference, p_reason
  );

  return jsonb_build_object(
    'evidence_item_id', ev.id,
    'work_item_id', ev.work_item_id,
    'removed', true,
    'human_outcome_id', after_outcome.id,
    'human_outcome_before', before_outcome.outcome,
    'human_outcome_after', after_outcome.outcome,
    'human_outcome_unchanged', before_outcome.id is null or (after_outcome.id=before_outcome.id and after_outcome.outcome=before_outcome.outcome),
    'inconsistency_flag', coalesce(after_outcome.inconsistency_flag,false),
    'inconsistency_reason', after_outcome.inconsistency_reason
  );
end;
$$;

revoke all on function public.dd_remove_evidence_item(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.dd_remove_evidence_item(uuid,uuid,text) to service_role;

-- Full Stage 7–10 acceptance gate. It deliberately mutates synthetic fixtures, then
-- calls dd_reset_demo() before exit so the public demonstration returns to baseline.
do $$
declare
  mak_id uuid;
  manager_id uuid;
  wi_id uuid;
  run_id uuid;
  ev_id uuid;
  permit_id uuid;
  request_id uuid;
  person_rec record;
  step_rec record;
  before_count integer;
  after_count integer;
  before_hours numeric;
  after_hours numeric;
  before_audit integer;
  after_audit integer;
  result jsonb;
  failed_as_expected boolean;
  current_outcome text;
  inconsistent boolean;
  work_status text;
begin
  perform public.dd_reset_demo();
  select id into mak_id from public.app_users where fixture_key='app-user:mak' and is_active;
  select id into manager_id from public.app_users where fixture_key='app-user:training-manager' and is_active;
  if mak_id is null or manager_id is null then raise exception 'Acceptance: required synthetic actors missing'; end if;

  -- 1. Five People profiles reconcile with the same requirements shown in Work Queue.
  for person_rec in select p.id from public.people p order by p.candidate_code limit 5 loop
    if exists (
      select 1 from public.v_work_queue_ui q
      where q.person_id=person_rec.id
        and not exists (
          select 1 from public.v_people_requirements pr
          where pr.person_id=q.person_id and pr.requirement_code=q.requirement_code
        )
    ) then raise exception 'Acceptance 1 failed: profile/work-queue mismatch for person %',person_rec.id; end if;
  end loop;

  -- 2. NRT request-through-processing, explicit human outcome, then Delivered.
  select w.id,r.id into wi_id,run_id from public.work_items w join public.pathway_runs r on r.work_item_id=w.id where w.fixture_key='work:primary:035';
  perform public.dd_transition_work_item(wi_id,'In Progress'::public.dd_workflow_status,mak_id,'Stage 7-10 acceptance NRT start');
  for step_rec in select psd.step_key from public.pathway_step_records psr join public.pathway_step_definitions psd on psd.id=psr.step_definition_id where psr.pathway_run_id=run_id order by psd.sort_order loop
    perform public.dd_complete_pathway_step(run_id,step_rec.step_key,mak_id,'Stage 7-10 acceptance NRT step','DEMO-ACCEPT-NRT-'||step_rec.step_key);
  end loop;
  perform public.dd_record_human_outcome(run_id,mak_id,'Completed'::public.dd_human_outcome,'Explicit synthetic NRT human outcome','DEMO-ACCEPT-NRT-OUTCOME');
  perform public.dd_transition_work_item(wi_id,'Delivered'::public.dd_workflow_status,mak_id,'Stage 7-10 acceptance NRT delivered');
  select status::text into work_status from public.work_items where id=wi_id;
  if work_status<>'Delivered' then raise exception 'Acceptance 2 failed: NRT did not reach Delivered'; end if;
  if exists (select 1 from public.pathway_step_records psr join public.pathway_step_definitions psd on psd.id=psr.step_definition_id where psr.pathway_run_id=run_id and psd.step_key='processing' and psr.step_state<>'Complete') then raise exception 'Acceptance 2 failed: NRT processing step incomplete'; end if;

  -- 3. VOC through explicit Competent judgement and Delivered; judgement does not mutate admin state.
  select w.id,r.id into wi_id,run_id from public.work_items w join public.pathway_runs r on r.work_item_id=w.id where w.fixture_key='work:primary:015';
  for step_rec in select psd.step_key from public.pathway_step_records psr join public.pathway_step_definitions psd on psd.id=psr.step_definition_id where psr.pathway_run_id=run_id order by psd.sort_order loop
    perform public.dd_complete_pathway_step(run_id,step_rec.step_key,mak_id,'Stage 7-10 acceptance VOC step','DEMO-ACCEPT-VOC-'||step_rec.step_key);
  end loop;
  result:=public.dd_record_human_outcome(run_id,mak_id,'Competent'::public.dd_human_outcome,'Explicit synthetic assessor judgement','DEMO-ACCEPT-VOC-OUTCOME');
  if result->>'administrative_status_unchanged'<>'In Progress' then raise exception 'Acceptance 3 failed: human outcome changed administrative status'; end if;
  perform public.dd_transition_work_item(wi_id,'Delivered'::public.dd_workflow_status,mak_id,'Stage 7-10 acceptance VOC delivered');
  if (select status::text from public.work_items where id=wi_id)<>'Delivered' then raise exception 'Acceptance 3 failed: VOC did not reach Delivered'; end if;

  -- 4. SME-supported VOC requires separate Training Manager approval.
  select w.id,r.id into wi_id,run_id from public.work_items w join public.pathway_runs r on r.work_item_id=w.id where w.fixture_key='work:primary:002';
  perform public.dd_transition_work_item(wi_id,'In Progress'::public.dd_workflow_status,mak_id,'Stage 7-10 acceptance SME start');
  perform public.dd_record_sme_control(run_id,mak_id,'Alex Acceptance SME','Synthetic equipment SME',true,'DEMO-ACCEPT-SME','Approved'::public.dd_approval_state,'Pending'::public.dd_approval_state);
  failed_as_expected:=false;
  begin
    perform public.dd_record_sme_control(run_id,mak_id,'Alex Acceptance SME','Synthetic equipment SME',true,'DEMO-ACCEPT-SME','Approved'::public.dd_approval_state,'Approved'::public.dd_approval_state);
  exception when others then
    if position('Management approval requires Training Manager role' in sqlerrm)>0 then failed_as_expected:=true; else raise; end if;
  end;
  if not failed_as_expected then raise exception 'Acceptance 4 failed: trainer granted management approval'; end if;
  perform public.dd_record_sme_control(run_id,manager_id,'Alex Acceptance SME','Synthetic equipment SME',true,'DEMO-ACCEPT-SME','Approved'::public.dd_approval_state,'Approved'::public.dd_approval_state);
  for step_rec in select psd.step_key from public.pathway_step_records psr join public.pathway_step_definitions psd on psd.id=psr.step_definition_id where psr.pathway_run_id=run_id order by psd.sort_order loop
    perform public.dd_complete_pathway_step(run_id,step_rec.step_key,mak_id,'Stage 7-10 acceptance SME step','DEMO-ACCEPT-SME-'||step_rec.step_key);
  end loop;
  perform public.dd_record_human_outcome(run_id,mak_id,'Competent'::public.dd_human_outcome,'Explicit SME-supported human judgement','DEMO-ACCEPT-SME-OUTCOME');
  perform public.dd_transition_work_item(wi_id,'Delivered'::public.dd_workflow_status,mak_id,'Stage 7-10 acceptance SME delivered');
  if not exists(select 1 from public.sme_pathway_controls where pathway_run_id=run_id and sme_requirement_verified and sme_approval_state='Approved' and management_approval_state='Approved') then raise exception 'Acceptance 4 failed: SME/management controls not retained'; end if;

  -- 5. Proficiency development action remains a human entry; no numeric threshold logic.
  select w.id,r.id into wi_id,run_id from public.work_items w join public.pathway_runs r on r.work_item_id=w.id where w.fixture_key='work:primary:004';
  result:=public.dd_create_development_action(run_id,mak_id,'Repeat supervised positioning practice for acceptance','Human-entered action; no automatic threshold.');
  if not exists(select 1 from public.development_actions where id=(result->>'development_action_id')::uuid and action_text like 'Repeat supervised positioning%') then raise exception 'Acceptance 5 failed: development action missing'; end if;

  -- 6. Signed Field Interaction increments the recurring period count.
  select w.id,r.id into wi_id,run_id from public.work_items w join public.pathway_runs r on r.work_item_id=w.id where w.fixture_key='work:primary:026';
  select coalesce(completed_count,0) into before_count from public.v_field_interaction_counts where person_id=(select person_id from public.work_items where id=wi_id) and period_key=to_char(current_date,'YYYY-MM');
  before_count:=coalesce(before_count,0);
  perform public.dd_complete_field_interaction(run_id,mak_id,current_date,'DEMO-ACCEPT-FIELD-EVIDENCE','DEMO-ACCEPT-FIELD-SIGNATURE','Stage 7-10 acceptance');
  select coalesce(completed_count,0) into after_count from public.v_field_interaction_counts where person_id=(select person_id from public.work_items where id=wi_id) and period_key=to_char(current_date,'YYYY-MM');
  if coalesce(after_count,0)<>before_count+1 then raise exception 'Acceptance 6 failed: Field Interaction count did not increment'; end if;
  perform public.dd_transition_work_item(wi_id,'Delivered'::public.dd_workflow_status,mak_id,'Stage 7-10 acceptance Field Interaction delivered');

  -- 7. External Training Request progresses with supervisor/manager approval states still explicit.
  select w.id,r.id,tr.id into wi_id,run_id,request_id from public.work_items w join public.pathway_runs r on r.work_item_id=w.id join public.training_requests tr on tr.work_item_id=w.id where w.fixture_key='work:primary:048';
  perform public.dd_update_external_training_request(request_id,mak_id,'Synthetic Acceptance Provider','Evidence received','Processing',current_date,current_date,'Synthetic Perth logistics',true);
  if not exists(select 1 from public.training_requests where id=request_id and processing_state='Processing' and supervisor_approval_state is not null and manager_approval_state is not null) then raise exception 'Acceptance 7 failed: external request did not progress cleanly'; end if;

  -- 8. Removing complete required evidence flags inconsistency but preserves human judgement.
  select w.id,r.id,e.id into wi_id,run_id,ev_id from public.work_items w join public.pathway_runs r on r.work_item_id=w.id join public.evidence_items e on e.work_item_id=w.id where w.fixture_key='work:primary:029' and e.is_required and e.is_complete limit 1;
  perform public.dd_record_human_outcome(run_id,mak_id,'Competent'::public.dd_human_outcome,'Acceptance outcome before evidence removal','DEMO-ACCEPT-EVIDENCE-OUTCOME');
  result:=public.dd_remove_evidence_item(ev_id,mak_id,'Acceptance removes complete required synthetic evidence');
  select outcome::text,inconsistency_flag into current_outcome,inconsistent from public.human_outcomes where work_item_id=wi_id and is_current;
  if current_outcome<>'Competent' or not inconsistent or coalesce((result->>'human_outcome_unchanged')::boolean,false) is not true then raise exception 'Acceptance 8 failed: human judgement not preserved/flagged'; end if;

  -- 9. Multiple positive permit-hour entries accumulate exactly and create audit history.
  select tp.id into permit_id from public.training_permits tp join public.work_items w on w.id=tp.work_item_id where w.fixture_key='work:primary:024';
  select total_hours into before_hours from public.v_training_permit_summary where id=permit_id;
  select count(*) into before_audit from public.audit_events where action='log_permit_hours' and entity_type='permit_hours';
  perform public.dd_log_permit_hours(permit_id,mak_id,current_date,1.25,'Synthetic mobile equipment task','Pat Acceptance Operator','Acceptance hours A');
  perform public.dd_log_permit_hours(permit_id,mak_id,current_date,2.75,'Synthetic mobile equipment task','Pat Acceptance Operator','Acceptance hours B');
  select total_hours into after_hours from public.v_training_permit_summary where id=permit_id;
  select count(*) into after_audit from public.audit_events where action='log_permit_hours' and entity_type='permit_hours';
  if after_hours<>before_hours+4.00 or after_audit<>before_audit+2 then raise exception 'Acceptance 9 failed: permit totals/audit incorrect'; end if;
  if not exists(select 1 from public.training_permits where id=permit_id and progression_rule ilike '%no universal target hours%') then raise exception 'Acceptance 9 failed: progression rule does not reject a universal target'; end if;

  -- 10. Negative permit hours are rejected fail-closed.
  failed_as_expected:=false;
  begin
    perform public.dd_log_permit_hours(permit_id,mak_id,current_date,-1,'Synthetic mobile equipment task','Pat Acceptance Operator','Must be rejected');
  exception when others then
    if position('cannot be negative' in sqlerrm)>0 then failed_as_expected:=true; else raise; end if;
  end;
  if not failed_as_expected then raise exception 'Acceptance 10 failed: negative hours accepted'; end if;

  -- Final synthetic baseline reset — required after destructive acceptance activity.
  perform public.dd_reset_demo();
  if (select count(*) from public.people)<>50 then raise exception 'Final reset failed: people'; end if;
  if (select count(*) from public.work_items)<>54 then raise exception 'Final reset failed: work items'; end if;
  if (select count(*) from public.pathway_runs)<>54 then raise exception 'Final reset failed: pathway runs'; end if;
  if (select count(*) from public.training_permits)<>7 then raise exception 'Final reset failed: permits'; end if;
  if (select count(*) from public.permit_hours)<>14 then raise exception 'Final reset failed: permit hours'; end if;
end;
$$;
