-- Dustin & Diesel — Stages 4–6 acceptance tests
-- Transactional and reset-safe.
begin;
select public.dd_reset_demo();

do $$ declare wi_id uuid; actor_id uuid; result jsonb; begin
  select id into actor_id from public.app_users where fixture_key='app-user:mak';
  select wi.id into wi_id from public.work_items wi join public.ready_checks rc on rc.work_item_id=wi.id where wi.organisation_id=(select id from public.organisations where fixture_key='org:perth-training') and wi.status='Ready Check Required' order by wi.fixture_key limit 1;
  if wi_id is null then raise exception 'FAIL A1: Ready Check Required fixture missing'; end if;
  result:=public.dd_evaluate_ready_check(wi_id,actor_id);
  if result->>'status'<>'Ready' then raise exception 'FAIL A1: expected Ready, got %',result; end if;
  if not exists(select 1 from public.work_items where id=wi_id and status='Ready') then raise exception 'FAIL A1: work item did not become Ready';end if;
end $$;

do $$ declare wi_id uuid;actor_id uuid;rejected boolean:=false;begin
  select id into actor_id from public.app_users where fixture_key='app-user:mak';select id into wi_id from public.work_items where organisation_id=(select id from public.organisations where fixture_key='org:perth-training') and status='Blocked' order by fixture_key limit 1;
  begin perform public.dd_transition_work_item(wi_id,'In Progress',actor_id,'Attempt start while blocked');exception when check_violation then rejected:=true;end;
  if not rejected then raise exception 'FAIL A2: Blocked work was allowed to start';end if;
end $$;

do $$ declare wi_id uuid;rc_id uuid;actor_id uuid;result jsonb;failures integer;begin
  select id into actor_id from public.app_users where fixture_key='app-user:mak';select wi.id,rc.id into wi_id,rc_id from public.work_items wi join public.ready_checks rc on rc.work_item_id=wi.id where wi.organisation_id=(select id from public.organisations where fixture_key='org:perth-training') and wi.status='Blocked' order by wi.fixture_key limit 1;
  result:=public.dd_evaluate_ready_check(wi_id,actor_id);select count(*) into failures from public.ready_check_items where ready_check_id=rc_id and is_required and is_met=false and reason is not null and next_action is not null;
  if result->>'status'<>'Blocked' then raise exception 'FAIL A3: multi-failure check did not remain Blocked';end if;if failures<2 then raise exception 'FAIL A3: expected multiple exact failures, found %',failures;end if;
end $$;

do $$ declare wi_id uuid;rc_id uuid;actor_id uuid;item_id uuid;result jsonb;begin
  select id into actor_id from public.app_users where fixture_key='app-user:mak';select wi.id,rc.id into wi_id,rc_id from public.work_items wi join public.ready_checks rc on rc.work_item_id=wi.id where wi.organisation_id=(select id from public.organisations where fixture_key='org:perth-training') and wi.status='Ready Check Required' order by wi.fixture_key limit 1;
  select id into item_id from public.ready_check_items where ready_check_id=rc_id and is_required order by sort_order limit 1;
  update public.ready_check_items set is_met=true,sync_state='Failed',source_timestamp=now()-interval '4 days',last_sync_at=now()-interval '4 days',reason='Acceptance A4 forced failed source',next_action='Verify authoritative source' where id=item_id;
  result:=public.dd_evaluate_ready_check(wi_id,actor_id);if result->>'status'<>'Query' then raise exception 'FAIL A4: stale/failed source became %, expected Query',result->>'status';end if;if not exists(select 1 from public.ready_checks where id=rc_id and verification_required) then raise exception 'FAIL A4: verification_required was not set';end if;
end $$;

do $$ declare wi_id uuid;actor_id uuid;rejected boolean:=false;begin select id into actor_id from public.app_users where fixture_key='app-user:mak';select id into wi_id from public.work_items where organisation_id=(select id from public.organisations where fixture_key='org:perth-training') and status='Delivered' order by fixture_key limit 1;begin perform public.dd_transition_work_item(wi_id,'Closed',actor_id,'Invalid direct close test');exception when check_violation then rejected:=true;end;if not rejected then raise exception 'FAIL A5: Delivered -> Closed was accepted';end if;end $$;

do $$ declare wi_id uuid;actor_id uuid;rejected boolean:=false;begin select id into actor_id from public.app_users where fixture_key='app-user:mak';select id into wi_id from public.work_items where organisation_id=(select id from public.organisations where fixture_key='org:perth-training') and status='Ready to File' order by fixture_key limit 1;begin perform public.dd_transition_work_item(wi_id,'Closed',actor_id,'Invalid direct close test');exception when check_violation then rejected:=true;end;if not rejected then raise exception 'FAIL A6: Ready to File -> Closed was accepted';end if;end $$;

do $$ declare org_id uuid;begin
  select id into org_id from public.organisations where fixture_key='org:perth-training';
  if (select count(*) from public.v_work_queue_ui)<50 then raise exception 'FAIL DOD: Work Queue UI view lacks demo data';end if;
  if exists(select 1 from public.v_work_queue_ui where next_action is null or btrim(next_action)='') then raise exception 'FAIL DOD: Work Queue item missing next action';end if;
  if exists(select ready_check_id from public.ready_check_items where organisation_id=org_id group by ready_check_id having count(*)<>9) then raise exception 'FAIL DOD: Ready Check does not contain exactly nine controls';end if;
  if not exists(select 1 from public.v_work_queue_ui where verification_required) then raise exception 'FAIL DOD: no verification-required fixture';end if;
end $$;
select 'PASS' as stages_4_6_database_acceptance;
rollback;
