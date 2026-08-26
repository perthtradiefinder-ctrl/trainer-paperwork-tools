-- Dustin & Diesel — Stages 1–3 security hardening after Supabase advisor review.

create schema if not exists private;
revoke all on schema private from public;
revoke all on schema private from anon;
grant usage on schema private to authenticated;

create or replace function private.dd_current_app_user_id()
returns uuid
language sql
stable
security definer
set search_path = public, auth, pg_catalog
as $$
  select u.id
  from public.app_users u
  where u.auth_user_id = auth.uid()
    and u.is_active
  limit 1
$$;

create or replace function private.dd_current_org_id()
returns uuid
language sql
stable
security definer
set search_path = public, auth, pg_catalog
as $$
  select u.organisation_id
  from public.app_users u
  where u.auth_user_id = auth.uid()
    and u.is_active
  limit 1
$$;

create or replace function private.dd_current_app_role()
returns public.dd_app_role
language sql
stable
security definer
set search_path = public, auth, pg_catalog
as $$
  select u.app_role
  from public.app_users u
  where u.auth_user_id = auth.uid()
    and u.is_active
  limit 1
$$;

revoke all on function private.dd_current_app_user_id() from public, anon;
revoke all on function private.dd_current_org_id() from public, anon;
revoke all on function private.dd_current_app_role() from public, anon;
grant execute on function private.dd_current_app_user_id() to authenticated;
grant execute on function private.dd_current_org_id() to authenticated;
grant execute on function private.dd_current_app_role() to authenticated;

create or replace function public.dd_current_app_user_id()
returns uuid
language sql
stable
security invoker
set search_path = private, pg_catalog
as $$ select private.dd_current_app_user_id() $$;

create or replace function public.dd_current_org_id()
returns uuid
language sql
stable
security invoker
set search_path = private, pg_catalog
as $$ select private.dd_current_org_id() $$;

create or replace function public.dd_current_app_role()
returns public.dd_app_role
language sql
stable
security invoker
set search_path = private, pg_catalog
as $$ select private.dd_current_app_role() $$;

revoke all on function public.dd_current_app_user_id() from public, anon;
revoke all on function public.dd_current_org_id() from public, anon;
revoke all on function public.dd_current_app_role() from public, anon;
grant execute on function public.dd_current_app_user_id() to authenticated;
grant execute on function public.dd_current_org_id() to authenticated;
grant execute on function public.dd_current_app_role() to authenticated;

create or replace function public.dd_is_training_staff()
returns boolean
language sql
stable
security invoker
set search_path = public, pg_catalog
as $$
  select coalesce(public.dd_current_app_role() in ('trainer_assessor','training_admin','training_manager'), false)
$$;

create or replace function public.dd_is_admin_or_manager()
returns boolean
language sql
stable
security invoker
set search_path = public, pg_catalog
as $$
  select coalesce(public.dd_current_app_role() in ('training_admin','training_manager'), false)
$$;

create or replace function public.dd_is_manager()
returns boolean
language sql
stable
security invoker
set search_path = public, pg_catalog
as $$
  select coalesce(public.dd_current_app_role() = 'training_manager', false)
$$;

revoke all on function public.dd_is_training_staff() from public, anon;
revoke all on function public.dd_is_admin_or_manager() from public, anon;
revoke all on function public.dd_is_manager() from public, anon;
grant execute on function public.dd_is_training_staff() to authenticated;
grant execute on function public.dd_is_admin_or_manager() to authenticated;
grant execute on function public.dd_is_manager() to authenticated;

alter function public.dd_touch_updated_at() set search_path = public, pg_catalog;
alter function public.dd_fixture_uuid(text) set search_path = pg_catalog;

revoke all on function public.dd_touch_updated_at() from public, anon, authenticated;
revoke all on function public.dd_fixture_uuid(text) from public, anon, authenticated;

-- Trigger functions remain callable only through their triggers.
revoke all on function public.dd_audit_requirement_change() from public, anon, authenticated;
revoke all on function public.dd_audit_state_change() from public, anon, authenticated;
revoke all on function public.dd_enforce_ready_check_manager_approval() from public, anon, authenticated;
revoke all on function public.dd_enforce_permit_management_approval() from public, anon, authenticated;
revoke all on function public.dd_enforce_training_request_approval() from public, anon, authenticated;

-- Approval trigger functions do not need elevated table privileges.
alter function public.dd_enforce_ready_check_manager_approval() security invoker;
alter function public.dd_enforce_permit_management_approval() security invoker;
alter function public.dd_enforce_training_request_approval() security invoker;
