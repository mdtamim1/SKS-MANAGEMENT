-- =============================================================================
-- SKS MANAGEMENT — Handover Pack:
--   1. Task 6: Cross-screen math parity (v_company_box_dashboard + v_daily_cashflow_30d)
--              + REPLICA IDENTITY FULL on all 7 realtime ledger tables
--   2. Task 5: app_releases table + RLS + Realtime for in-app Android updates
--   3. Task 2: Clean business database reset for client handover
--   4. Task 3: Disconnect existing device sessions & TOTP MFA authenticator
-- =============================================================================

-- 1. Task 6 — Unify staff advance_taken into Company Invest & Overhead so
--    Dashboard, 7d/1m/Yearly Analytics, and Monthly Audit match 100% identically.
create or replace view public.v_company_box_dashboard
with (security_invoker = true) as
with
owner_box_draws as (
  select
    coalesce(sum(case when tx_type = 'withdraw' and payment_source = 'company_box' then amount_paisa else 0 end), 0)::bigint as owner_box_withdraw_out,
    coalesce(sum(case when tx_type = 'withdraw' and payment_source = 'company_box' and tx_date >= app.today_dhaka() - 6 then amount_paisa else 0 end), 0)::bigint as owner_box_7d,
    coalesce(sum(case when tx_type = 'withdraw' and payment_source = 'company_box' and tx_date >= app.today_dhaka() - 29 then amount_paisa else 0 end), 0)::bigint as owner_box_30d,
    coalesce(sum(case when tx_type = 'withdraw' and payment_source = 'company_box' and tx_date >= (date_trunc('month', app.today_dhaka())::date - interval '11 months')::date then amount_paisa else 0 end), 0)::bigint as owner_box_1y
  from public.ledger_owner_txns
),
work_totals as (
  select
    count(*)::integer as works_count,
    coalesce(sum(contract_amount_paisa), 0)::bigint as total_contract,
    coalesce(sum(total_expense_paisa), 0)::bigint as total_work_expense,
    coalesce(sum(collected_paisa), 0)::bigint as total_work_collected,
    coalesce(sum(greatest(0, client_due_paisa)), 0)::bigint as total_client_due,
    coalesce(sum(net_profit_paisa), 0)::bigint as total_work_profit
  from public.v_works_ledger_summary
),
work_cash_moves as (
  select
    coalesce(sum(case when tx_type = 'client_payment' then amount_paisa else 0 end), 0)::bigint as collected_in,
    coalesce(sum(case when tx_type = 'work_expense' and payment_source = 'company_box' then amount_paisa else 0 end), 0)::bigint as box_work_exp_out,
    coalesce(sum(case when tx_type = 'client_payment' and tx_date >= app.today_dhaka() - 6 then amount_paisa else 0 end), 0)::bigint as income_7d,
    coalesce(sum(case when tx_type = 'client_payment' and tx_date >= app.today_dhaka() - 29 then amount_paisa else 0 end), 0)::bigint as income_30d,
    coalesce(sum(case when tx_type = 'client_payment' and tx_date >= (date_trunc('month', app.today_dhaka())::date - interval '11 months')::date then amount_paisa else 0 end), 0)::bigint as income_1y,
    coalesce(sum(case when tx_type = 'work_expense' and tx_date >= app.today_dhaka() - 6 then amount_paisa else 0 end), 0)::bigint as work_exp_7d,
    coalesce(sum(case when tx_type = 'work_expense' and tx_date >= app.today_dhaka() - 29 then amount_paisa else 0 end), 0)::bigint as work_exp_30d,
    coalesce(sum(case when tx_type = 'work_expense' and tx_date >= (date_trunc('month', app.today_dhaka())::date - interval '11 months')::date then amount_paisa else 0 end), 0)::bigint as work_exp_1y
  from public.ledger_work_txns
),
staff_summary as (
  select
    coalesce(sum(case when pending_balance_paisa > 0 then pending_balance_paisa else 0 end), 0)::bigint as staff_pending_due,
    coalesce(sum(case when pending_balance_paisa < 0 then -pending_balance_paisa else 0 end), 0)::bigint as staff_advance_owed,
    coalesce(sum(total_paid_paisa + total_advance_taken_paisa), 0)::bigint as total_staff_paid
  from public.v_staff_ledger_summary
),
staff_cash_moves as (
  select
    coalesce(sum(case when tx_type in ('salary_payment', 'advance_taken') and payment_source = 'company_box' then amount_paisa else 0 end), 0)::bigint as box_staff_out,
    coalesce(sum(case when tx_type in ('salary_payment', 'advance_taken') and tx_date >= app.today_dhaka() - 6 then amount_paisa else 0 end), 0)::bigint as staff_out_7d,
    coalesce(sum(case when tx_type in ('salary_payment', 'advance_taken') and tx_date >= app.today_dhaka() - 29 then amount_paisa else 0 end), 0)::bigint as staff_out_30d,
    coalesce(sum(case when tx_type in ('salary_payment', 'advance_taken') and tx_date >= (date_trunc('month', app.today_dhaka())::date - interval '11 months')::date then amount_paisa else 0 end), 0)::bigint as staff_out_1y
  from public.ledger_staff_txns
),
bills_totals as (
  select
    coalesce(sum(case when sector = 'bill' then amount_paisa else 0 end), 0)::bigint as total_bills,
    coalesce(sum(case when sector = 'expense' then amount_paisa else 0 end), 0)::bigint as total_company_expenses,
    coalesce(sum(case when not is_paid then amount_paisa else 0 end), 0)::bigint as unpaid_bills_due,
    coalesce(sum(case when is_paid and payment_source = 'company_box' then amount_paisa else 0 end), 0)::bigint as box_bills_out,
    coalesce(sum(case when tx_date >= app.today_dhaka() - 6 then amount_paisa else 0 end), 0)::bigint as bills_7d,
    coalesce(sum(case when tx_date >= app.today_dhaka() - 29 then amount_paisa else 0 end), 0)::bigint as bills_30d,
    coalesce(sum(case when tx_date >= (date_trunc('month', app.today_dhaka())::date - interval '11 months')::date then amount_paisa else 0 end), 0)::bigint as bills_1y
  from public.ledger_bills_expenses
)
select
  wcm.collected_in::bigint as total_cash_in_paisa,
  (wcm.box_work_exp_out + scm.box_staff_out + bt.box_bills_out + obd.owner_box_withdraw_out)::bigint as total_cash_out_paisa,
  (wcm.collected_in - (wcm.box_work_exp_out + scm.box_staff_out + bt.box_bills_out + obd.owner_box_withdraw_out))::bigint as company_cash_balance_paisa,
  wt.works_count,
  wt.total_contract as total_works_contract_paisa,
  wt.total_work_expense as total_work_expense_paisa,
  wt.total_work_collected as total_work_collected_paisa,
  wt.total_client_due as client_due_total_paisa,
  wt.total_work_profit as total_work_profit_paisa,
  ss.staff_pending_due as staff_pending_total_paisa,
  ss.staff_advance_owed as staff_advance_owed_paisa,
  bt.total_bills as total_bills_paisa,
  bt.total_company_expenses as total_company_expenses_paisa,
  bt.unpaid_bills_due as unpaid_bills_total_paisa,
  (ss.staff_pending_due + bt.unpaid_bills_due)::bigint as total_payable_due_paisa,
  ss.total_staff_paid as total_staff_paid_paisa,
  (bt.total_bills + bt.total_company_expenses + ss.total_staff_paid)::bigint as total_company_invest_paisa,
  (wt.total_work_expense + bt.total_bills + bt.total_company_expenses + ss.total_staff_paid)::bigint as total_all_invest_paisa,
  (wt.total_work_profit - (bt.total_bills + bt.total_company_expenses + ss.total_staff_paid))::bigint as merged_net_profit_paisa,
  wcm.income_7d as income_7d_paisa,
  (wcm.work_exp_7d + scm.staff_out_7d + bt.bills_7d + obd.owner_box_7d)::bigint as expense_7d_paisa,
  0::bigint as deposit_7d_paisa,
  wcm.income_30d as income_30d_paisa,
  (wcm.work_exp_30d + scm.staff_out_30d + bt.bills_30d + obd.owner_box_30d)::bigint as expense_30d_paisa,
  0::bigint as deposit_30d_paisa,
  wcm.income_1y as income_1y_paisa,
  (wcm.work_exp_1y + scm.staff_out_1y + bt.bills_1y + obd.owner_box_1y)::bigint as expense_1y_paisa
from owner_box_draws obd
cross join work_totals wt
cross join work_cash_moves wcm
cross join staff_summary ss
cross join staff_cash_moves scm
cross join bills_totals bt;

create or replace view public.v_daily_cashflow_30d
with (security_invoker = true) as
with days as (
  select gs::date as day_date
  from generate_series(app.today_dhaka() - 29, app.today_dhaka(), interval '1 day') as gs
)
select
  d.day_date,
  coalesce((
    select sum(amount_paisa)
    from public.ledger_work_txns wt
    where wt.tx_type = 'client_payment' and wt.tx_date = d.day_date
  ), 0)::bigint as income_paisa,
  (
    coalesce((
      select sum(amount_paisa)
      from public.ledger_work_txns wt
      where wt.tx_type = 'work_expense' and wt.tx_date = d.day_date
    ), 0)
    + coalesce((
      select sum(amount_paisa)
      from public.ledger_staff_txns st
      where st.tx_type in ('salary_payment', 'advance_taken') and st.tx_date = d.day_date
    ), 0)
    + coalesce((
      select sum(amount_paisa)
      from public.ledger_bills_expenses be
      where be.tx_date = d.day_date
    ), 0)
    + coalesce((
      select sum(amount_paisa)
      from public.ledger_owner_txns ot
      where ot.tx_type = 'withdraw'
        and ot.payment_source = 'company_box'
        and ot.tx_date = d.day_date
    ), 0)
  )::bigint as expense_paisa,
  coalesce((
    select sum(amount_paisa)
    from public.ledger_owner_txns ot
    where ot.tx_type = 'deposit' and ot.tx_date = d.day_date
  ), 0)::bigint as deposit_paisa
from days d
order by d.day_date asc;

grant select on public.v_company_box_dashboard, public.v_daily_cashflow_30d to anon, authenticated;

alter table public.ledger_owners replica identity full;
alter table public.ledger_owner_txns replica identity full;
alter table public.ledger_staff replica identity full;
alter table public.ledger_staff_txns replica identity full;
alter table public.ledger_works replica identity full;
alter table public.ledger_work_txns replica identity full;
alter table public.ledger_bills_expenses replica identity full;

-- 2. Task 5 — App Releases metadata table for high-speed Android in-app self-updates
create table if not exists public.app_releases (
  id uuid primary key default gen_random_uuid(),
  platform text not null default 'android' check (platform in ('android')),
  version_code integer not null check (version_code > 0),
  version_name text not null,
  apk_url text not null,
  sha256 text,
  file_size_bytes bigint,
  release_notes text,
  is_mandatory boolean not null default false,
  is_active boolean not null default true,
  published_at timestamptz not null default now(),
  unique (platform, version_code)
);

alter table public.app_releases enable row level security;
revoke all on public.app_releases from public, anon, authenticated;
grant select on public.app_releases to anon, authenticated;

drop policy if exists app_releases_public_read on public.app_releases;
create policy app_releases_public_read on public.app_releases
  for select to anon, authenticated
  using (is_active = true);

create or replace function public.ul_publish_app_release(
  p_version_code integer,
  p_version_name text,
  p_apk_url text,
  p_sha256 text default null,
  p_file_size_bytes bigint default null,
  p_release_notes text default null,
  p_is_mandatory boolean default false
)
returns public.app_releases
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.app_releases;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if coalesce(p_version_code, 0) <= 0 then raise exception 'Version code must be positive'; end if;
  if coalesce(trim(p_version_name), '') = '' then raise exception 'Version name is required'; end if;
  if coalesce(trim(p_apk_url), '') not like 'https://%' then
    raise exception 'APK download URL must start with https://';
  end if;

  insert into public.app_releases (
    platform, version_code, version_name, apk_url, sha256,
    file_size_bytes, release_notes, is_mandatory, is_active, published_at
  )
  values (
    'android', p_version_code, trim(p_version_name), trim(p_apk_url),
    nullif(lower(trim(coalesce(p_sha256, ''))), ''),
    p_file_size_bytes, nullif(trim(coalesce(p_release_notes, '')), ''),
    coalesce(p_is_mandatory, false), true, now()
  )
  on conflict (platform, version_code) do update
    set version_name = excluded.version_name,
        apk_url = excluded.apk_url,
        sha256 = excluded.sha256,
        file_size_bytes = excluded.file_size_bytes,
        release_notes = excluded.release_notes,
        is_mandatory = excluded.is_mandatory,
        is_active = true,
        published_at = now()
  returning * into v_row;

  return v_row;
end $$;

revoke all on function public.ul_publish_app_release(integer, text, text, text, bigint, text, boolean) from public, anon;
grant execute on function public.ul_publish_app_release(integer, text, text, text, bigint, text, boolean) to authenticated;

-- 3. Task 2 & Task 3 — Full Business Data Reset & Disconnect Device/MFA for Client Handover
--    Preserves schema, RPCs, system defaults (app_settings), and the admin profile.
truncate table
  public.ledger_owner_txns,
  public.ledger_owners,
  public.ledger_staff_txns,
  public.ledger_staff,
  public.ledger_work_txns,
  public.ledger_works,
  public.ledger_bills_expenses,
  public.user_device_sessions,
  public.notification_deliveries,
  public.notifications,
  public.approvals,
  public.edit_grants,
  public.edit_auth_attempts,
  public.audit_logs,
  public.idempotency_keys,
  public.wallet_entries,
  public.owner_transactions,
  public.party_entries,
  public.profit_allocations,
  public.payouts,
  public.advances,
  public.payroll_accruals,
  public.expense_splits,
  public.expense_funders,
  public.expenses,
  public.job_bills,
  public.job_collections,
  public.jobs,
  public.clients,
  public.period_locks,
  public.equity_shares,
  public.equity_share_sets,
  public.salary_rates,
  public.manager_permissions
restart identity cascade;

-- Disconnect developer Google Authenticator factors & active auth sessions
do $$
begin
  delete from auth.mfa_challenges;
  delete from auth.mfa_factors;
  delete from auth.refresh_tokens;
  delete from auth.sessions;
  raise notice 'AUTH_MFA_AND_SESSIONS_DISCONNECTED';
exception
  when insufficient_privilege then
    raise notice 'AUTH_SCHEMA_NEEDS_ADMIN_API';
end $$;
