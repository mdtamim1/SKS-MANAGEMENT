-- =============================================================================
-- SKS MANAGEMENT — Phase 5: Salary Rate Management, Governance RPCs & Edit Grants
-- =============================================================================

create or replace function public.set_salary_rate(
  p_profile_id uuid,
  p_effective_from date,
  p_monthly_rate_paisa bigint,
  p_reason text default null
)
returns public.salary_rates
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role text;
  v_before public.salary_rates%rowtype;
  v_after public.salary_rates%rowtype;
begin
  if not app.is_admin_or_owner() then
    raise exception 'FORBIDDEN: Only Owner or Super Admin manages salary rates';
  end if;
  if p_monthly_rate_paisa < 0 then
    raise exception 'INVALID_AMOUNT: Salary rate cannot be negative';
  end if;

  select role into v_role from public.profiles where id = p_profile_id;
  if v_role not in ('staff', 'manager') then
    raise exception 'INVALID_PERSON: Salary rates apply only to staff and managers';
  end if;

  select * into v_before
  from public.salary_rates
  where profile_id = p_profile_id and effective_from = p_effective_from;

  insert into public.salary_rates (profile_id, monthly_rate_paisa, effective_from, notes, created_by)
  values (p_profile_id, p_monthly_rate_paisa, p_effective_from, p_reason, (select auth.uid()))
  on conflict (profile_id, effective_from) do update
  set monthly_rate_paisa = excluded.monthly_rate_paisa,
      notes = coalesce(excluded.notes, public.salary_rates.notes),
      created_by = (select auth.uid())
  returning * into v_after;

  perform app.write_audit(
    'set_salary_rate',
    'salary_rate',
    v_after.id,
    coalesce(nullif(trim(coalesce(p_reason, '')), ''), 'Salary rate updated'),
    case when v_before.id is not null then to_jsonb(v_before) else null end,
    to_jsonb(v_after)
  );

  return v_after;
end $$;

create or replace function public.set_approval_threshold(
  p_entity_type text,
  p_threshold_paisa bigint,
  p_reason text default null
)
returns public.approval_thresholds
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_before public.approval_thresholds%rowtype;
  v_after public.approval_thresholds%rowtype;
begin
  if not app.is_super_admin() then
    raise exception 'FORBIDDEN: Only Super Admin (AAL2) can change approval thresholds';
  end if;
  if p_entity_type not in ('expense', 'payout', 'drawing', 'advance', 'job_bill') then
    raise exception 'INVALID_ENTITY_TYPE: %', p_entity_type;
  end if;
  if p_threshold_paisa < 0 then
    raise exception 'INVALID_AMOUNT: Threshold cannot be negative';
  end if;

  select * into v_before from public.approval_thresholds where entity_type = p_entity_type;

  insert into public.approval_thresholds (entity_type, threshold_paisa, updated_by, updated_at)
  values (p_entity_type, p_threshold_paisa, (select auth.uid()), now())
  on conflict (entity_type) do update
  set threshold_paisa = excluded.threshold_paisa,
      updated_by = (select auth.uid()),
      updated_at = now()
  returning * into v_after;

  perform app.write_audit(
    'set_approval_threshold',
    'approval_threshold',
    v_after.id,
    coalesce(nullif(trim(coalesce(p_reason, '')), ''), 'Approval threshold updated'),
    case when v_before.id is not null then to_jsonb(v_before) else null end,
    to_jsonb(v_after)
  );

  return v_after;
end $$;

create or replace function public.set_manager_permissions(
  p_profile_id uuid,
  p_can_create_jobs boolean,
  p_can_edit_own_jobs boolean,
  p_can_create_expenses boolean,
  p_can_edit_own_expenses boolean,
  p_can_issue_payouts boolean,
  p_max_payout_paisa bigint,
  p_allowed_wallet_id uuid default null
)
returns public.manager_permissions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role text;
  v_before public.manager_permissions%rowtype;
  v_after public.manager_permissions%rowtype;
begin
  if not app.is_admin_or_owner() then
    raise exception 'FORBIDDEN: Only Owner or Super Admin manages manager permissions';
  end if;
  if p_max_payout_paisa < 0 then
    raise exception 'INVALID_AMOUNT: Max payout cannot be negative';
  end if;

  select role into v_role from public.profiles where id = p_profile_id;
  if v_role <> 'manager' then
    raise exception 'INVALID_PERSON: Target profile must be a manager';
  end if;

  select * into v_before from public.manager_permissions where profile_id = p_profile_id;

  insert into public.manager_permissions (
    profile_id, can_create_jobs, can_edit_own_jobs, can_create_expenses,
    can_edit_own_expenses, can_issue_payouts, max_payout_paisa, allowed_wallet_id, updated_at
  )
  values (
    p_profile_id, p_can_create_jobs, p_can_edit_own_jobs, p_can_create_expenses,
    p_can_edit_own_expenses, p_can_issue_payouts, p_max_payout_paisa, p_allowed_wallet_id, now()
  )
  on conflict (profile_id) do update
  set can_create_jobs = excluded.can_create_jobs,
      can_edit_own_jobs = excluded.can_edit_own_jobs,
      can_create_expenses = excluded.can_create_expenses,
      can_edit_own_expenses = excluded.can_edit_own_expenses,
      can_issue_payouts = excluded.can_issue_payouts,
      max_payout_paisa = excluded.max_payout_paisa,
      allowed_wallet_id = excluded.allowed_wallet_id,
      updated_at = now()
  returning * into v_after;

  perform app.write_audit(
    'set_manager_permissions',
    'manager_permissions',
    p_profile_id,
    'Manager permissions updated',
    case when v_before.profile_id is not null then to_jsonb(v_before) else null end,
    to_jsonb(v_after)
  );

  return v_after;
end $$;

-- Service-role-only helper used by verify-edit-password Edge Function to guarantee
-- payload SHA-256 parity with Postgres apply_financial_edit(p_payload::text).
create or replace function public.issue_edit_grant(
  p_user_id uuid,
  p_auth_session_id uuid,
  p_target_table text,
  p_target_id uuid,
  p_payload jsonb,
  p_grant_hash text,
  p_ttl_seconds integer default 120
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role text;
  v_job public.jobs%rowtype;
  v_exp public.expenses%rowtype;
  v_version integer;
  v_can boolean;
  v_payload_sha text;
  v_expires timestamptz := now() + make_interval(secs => greatest(30, least(300, coalesce(p_ttl_seconds, 120))));
begin
  select role into v_role from public.profiles where id = p_user_id and status = 'active';
  if v_role not in ('super_admin', 'owner', 'manager') then
    raise exception 'FORBIDDEN';
  end if;

  if p_target_table = 'jobs' then
    select * into v_job from public.jobs where id = p_target_id for share;
    if not found then raise exception 'RECORD_NOT_FOUND'; end if;
    if v_job.is_locked or app.period_is_locked(v_job.work_date) then
      raise exception 'LOCKED_RECORD: Cannot overwrite locked job or period; create linked adjustment in open period';
    end if;
    if v_role = 'manager' then
      select can_edit_own_jobs into v_can from public.manager_permissions where profile_id = p_user_id;
      if not coalesce(v_can, false) or v_job.created_by_id <> p_user_id then
        raise exception 'FORBIDDEN: Manager can only edit own unlocked jobs';
      end if;
    end if;
    v_version := v_job.version;
  elsif p_target_table = 'expenses' then
    select * into v_exp from public.expenses where id = p_target_id for share;
    if not found then raise exception 'RECORD_NOT_FOUND'; end if;
    if v_exp.is_locked or app.period_is_locked(v_exp.expense_date) then
      raise exception 'LOCKED_RECORD: Cannot overwrite locked expense or period; create reversal in open period';
    end if;
    if v_role = 'manager' then
      select can_edit_own_expenses into v_can from public.manager_permissions where profile_id = p_user_id;
      if not coalesce(v_can, false) or v_exp.created_by_id <> p_user_id or v_exp.treatment <> 'operating' then
        raise exception 'FORBIDDEN: Manager can only edit own operating expenses';
      end if;
    end if;
    v_version := v_exp.version;
  else
    raise exception 'UNSUPPORTED_EDIT_TABLE: %', p_target_table;
  end if;

  v_payload_sha := encode(extensions.digest(p_payload::text, 'sha256'), 'hex');

  insert into public.edit_grants (
    user_id, auth_session_id, target_table, target_id,
    target_version, payload_sha256, grant_hash, expires_at
  )
  values (
    p_user_id, p_auth_session_id, p_target_table, p_target_id,
    v_version, v_payload_sha, p_grant_hash, v_expires
  );

  return jsonb_build_object(
    'target_version', v_version,
    'expires_at', v_expires
  );
end $$;

revoke all on function public.set_salary_rate(uuid, date, bigint, text) from public, anon;
grant execute on function public.set_salary_rate(uuid, date, bigint, text) to authenticated;

revoke all on function public.set_approval_threshold(text, bigint, text) from public, anon;
grant execute on function public.set_approval_threshold(text, bigint, text) to authenticated;

revoke all on function public.set_manager_permissions(uuid, boolean, boolean, boolean, boolean, boolean, bigint, uuid) from public, anon;
grant execute on function public.set_manager_permissions(uuid, boolean, boolean, boolean, boolean, boolean, bigint, uuid) to authenticated;

revoke all on function public.issue_edit_grant(uuid, uuid, text, uuid, jsonb, text, integer) from public, anon, authenticated;
grant execute on function public.issue_edit_grant(uuid, uuid, text, uuid, jsonb, text, integer) to service_role;

-- Ensure Phase 5 governance & payroll tables stream to Realtime
do $$
declare
  v_table text;
  v_tables text[] := array[
    'payroll_accruals',
    'salary_rates',
    'approval_thresholds',
    'manager_permissions',
    'audit_logs'
  ];
begin
  foreach v_table in array v_tables loop
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = v_table
    ) then
      execute format('alter publication supabase_realtime add table public.%I', v_table);
    end if;
  end loop;
end $$;
