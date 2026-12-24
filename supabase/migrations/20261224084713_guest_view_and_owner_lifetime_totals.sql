-- =============================================================================
-- SKS MANAGEMENT — Guest Read-Only View Access + Owner Lifetime Totals
--
-- Security model for Guest (`anon` role):
--   * Strictly READ-ONLY (SELECT) on the 7 unified ledger tables, the 6 unified
--     summary/analytics views, and the read-only `ul_get_monthly_audit` RPC.
--   * ZERO INSERT / UPDATE / DELETE privileges or policies on any table.
--   * ZERO execute privileges on any write RPC, payroll accrual, or JSON backup.
--   * ZERO access to identity/PII/session tables (`profiles`,
--     `profile_sensitive_docs`, `user_device_sessions`, `app_keepalive_heartbeats`,
--     `audit_logs`, etc.).
-- =============================================================================

-- 1. Extend v_owner_ledger_summary with exact Owner Lifetime Taken & Direct Spend columns
--    (Appended at end so column order remains 100% compatible)
create or replace view public.v_owner_ledger_summary
with (security_invoker = true) as
select
  o.id,
  o.name,
  o.phone,
  o.notes,
  o.opening_balance_paisa,
  o.is_active,
  o.created_at,
  coalesce(sum(case when t.tx_type = 'deposit' then t.amount_paisa else 0 end), 0)::bigint as total_deposited_paisa,
  coalesce(sum(case
    when t.tx_type in ('direct_spend', 'transfer_out') then t.amount_paisa
    when t.tx_type = 'withdraw' and t.payment_source = 'owner_balance' then t.amount_paisa
    else 0
  end), 0)::bigint as total_withdrawn_paisa,
  (
    o.opening_balance_paisa
    + coalesce(sum(case when t.tx_type = 'previous_receivable' then t.amount_paisa else 0 end), 0)
    - coalesce(sum(case when t.tx_type = 'previous_payable' then t.amount_paisa else 0 end), 0)
  )::bigint as previous_net_paisa,
  (
    o.opening_balance_paisa
    + coalesce(sum(case when t.tx_type in ('deposit', 'previous_receivable', 'transfer_in') then t.amount_paisa else 0 end), 0)
    - coalesce(sum(case
        when t.tx_type in ('previous_payable', 'direct_spend', 'transfer_out') then t.amount_paisa
        when t.tx_type = 'withdraw' and t.payment_source = 'owner_balance' then t.amount_paisa
        else 0
      end), 0)
  )::bigint as current_balance_paisa,
  coalesce(sum(case when t.tx_type = 'withdraw' and t.payment_source = 'company_box' then t.amount_paisa else 0 end), 0)::bigint as total_company_withdrawn_paisa,
  coalesce(sum(case when t.tx_type = 'transfer_in' then t.amount_paisa else 0 end), 0)::bigint as total_transfer_in_paisa,
  coalesce(sum(case when t.tx_type = 'transfer_out' then t.amount_paisa else 0 end), 0)::bigint as total_transfer_out_paisa,
  o.address,
  o.deleted_at,
  coalesce(sum(case when t.tx_type = 'withdraw' and t.payment_source = 'owner_balance' then t.amount_paisa else 0 end), 0)::bigint as total_owner_bal_withdrawn_paisa,
  coalesce(sum(case when t.tx_type = 'withdraw' then t.amount_paisa else 0 end), 0)::bigint as total_lifetime_withdrawn_paisa,
  coalesce(sum(case when t.tx_type = 'direct_spend' then t.amount_paisa else 0 end), 0)::bigint as total_direct_spend_paisa
from public.ledger_owners o
left join public.ledger_owner_txns t on t.owner_id = o.id
group by o.id;

-- 2. Allow anon ONLY schema usage + pure time helper app.today_dhaka() needed by security_invoker views
grant usage on schema app to anon;
grant execute on function app.today_dhaka() to anon;

-- 3. Strict SELECT-ONLY grants & RLS policies for Guest (`anon`) on unified ledger tables
revoke all on public.ledger_owners,
  public.ledger_owner_txns,
  public.ledger_staff,
  public.ledger_staff_txns,
  public.ledger_works,
  public.ledger_work_txns,
  public.ledger_bills_expenses
from anon;

grant select on public.ledger_owners,
  public.ledger_owner_txns,
  public.ledger_staff,
  public.ledger_staff_txns,
  public.ledger_works,
  public.ledger_work_txns,
  public.ledger_bills_expenses
to anon;

drop policy if exists ledger_owners_anon_read on public.ledger_owners;
create policy ledger_owners_anon_read on public.ledger_owners
  for select to anon using (true);

drop policy if exists ledger_owner_txns_anon_read on public.ledger_owner_txns;
create policy ledger_owner_txns_anon_read on public.ledger_owner_txns
  for select to anon using (true);

drop policy if exists ledger_staff_anon_read on public.ledger_staff;
create policy ledger_staff_anon_read on public.ledger_staff
  for select to anon using (true);

drop policy if exists ledger_staff_txns_anon_read on public.ledger_staff_txns;
create policy ledger_staff_txns_anon_read on public.ledger_staff_txns
  for select to anon using (true);

drop policy if exists ledger_works_anon_read on public.ledger_works;
create policy ledger_works_anon_read on public.ledger_works
  for select to anon using (true);

drop policy if exists ledger_work_txns_anon_read on public.ledger_work_txns;
create policy ledger_work_txns_anon_read on public.ledger_work_txns
  for select to anon using (true);

drop policy if exists ledger_bills_expenses_anon_read on public.ledger_bills_expenses;
create policy ledger_bills_expenses_anon_read on public.ledger_bills_expenses
  for select to anon using (true);

-- 4. Grant SELECT to anon on the 6 unified summary & analytics views
grant select on public.v_owner_ledger_summary,
  public.v_staff_ledger_summary,
  public.v_works_ledger_summary,
  public.v_company_box_dashboard,
  public.v_daily_cashflow_30d,
  public.v_yearly_cashflow_12m
to anon, authenticated;

-- 5. Allow read-only Guest (`anon`) access to ul_get_monthly_audit while keeping
--    authenticated non-operator/AAL1 callers strictly blocked (`FORBIDDEN`).
create or replace function public.ul_get_monthly_audit(
  p_month date default date_trunc('month', app.today_dhaka())::date
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_start date := date_trunc('month', coalesce(p_month, app.today_dhaka()))::date;
  v_end date := (date_trunc('month', coalesce(p_month, app.today_dhaka())) + interval '1 month' - interval '1 day')::date;
  v_today date := app.today_dhaka();
  v_opening_cash bigint := 0;
  v_m_work_in bigint := 0;
  v_m_work_exp_box bigint := 0;
  v_m_staff_box bigint := 0;
  v_m_bills_box bigint := 0;
  v_m_owner_draw_box bigint := 0;
  v_m_cash_out bigint := 0;
  v_closing_cash bigint := 0;

  v_m_works_contract bigint := 0;
  v_m_works_cost bigint := 0;
  v_m_works_collected bigint := 0;
  v_m_works_profit bigint := 0;
  v_m_client_due bigint := 0;

  v_m_bills_total bigint := 0;
  v_m_expenses_total bigint := 0;
  v_m_unpaid_bills bigint := 0;
  v_m_salaries_accrued bigint := 0;
  v_m_salaries_paid bigint := 0;
  v_m_pending_salaries bigint := 0;
  v_m_company_invest bigint := 0;
  v_m_merged_net bigint := 0;

  v_works_json jsonb := '[]'::jsonb;
  v_staff_json jsonb := '[]'::jsonb;
  v_bills_json jsonb := '[]'::jsonb;
  v_owners_json jsonb := '[]'::jsonb;
begin
  if not (
    ((select auth.uid()) is null and coalesce((select auth.jwt())->>'role', 'anon') = 'anon')
    or app.is_unified_operator()
  ) then
    raise exception 'FORBIDDEN';
  end if;

  select (
    coalesce((select sum(amount_paisa) from public.ledger_work_txns where tx_type = 'client_payment' and tx_date < v_start), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_work_txns where tx_type = 'work_expense' and payment_source = 'company_box' and tx_date < v_start), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_staff_txns where tx_type in ('salary_payment', 'advance_taken') and payment_source = 'company_box' and tx_date < v_start), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_bills_expenses where is_paid = true and payment_source = 'company_box' and tx_date < v_start), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_owner_txns where tx_type = 'withdraw' and payment_source = 'company_box' and tx_date < v_start), 0)
  )::bigint into v_opening_cash;

  select
    coalesce(sum(case when tx_type = 'client_payment' then amount_paisa else 0 end), 0)::bigint,
    coalesce(sum(case when tx_type = 'work_expense' and payment_source = 'company_box' then amount_paisa else 0 end), 0)::bigint
  into v_m_work_in, v_m_work_exp_box
  from public.ledger_work_txns
  where tx_date between v_start and v_end;

  select coalesce(sum(amount_paisa), 0)::bigint
  into v_m_staff_box
  from public.ledger_staff_txns
  where tx_type in ('salary_payment', 'advance_taken')
    and payment_source = 'company_box'
    and tx_date between v_start and v_end;

  select coalesce(sum(amount_paisa), 0)::bigint
  into v_m_bills_box
  from public.ledger_bills_expenses
  where is_paid = true
    and payment_source = 'company_box'
    and tx_date between v_start and v_end;

  select coalesce(sum(amount_paisa), 0)::bigint
  into v_m_owner_draw_box
  from public.ledger_owner_txns
  where tx_type = 'withdraw'
    and payment_source = 'company_box'
    and tx_date between v_start and v_end;

  v_m_cash_out := v_m_work_exp_box + v_m_staff_box + v_m_bills_box + v_m_owner_draw_box;
  v_closing_cash := v_opening_cash + v_m_work_in - v_m_cash_out;

  with month_works as (
    select
      w.id,
      w.work_code,
      w.title,
      w.client_name,
      w.work_date,
      w.status,
      w.contract_amount_paisa,
      coalesce(sum(case when wt.tx_type = 'work_expense' then wt.amount_paisa else 0 end), 0)::bigint as expense_paisa,
      coalesce(sum(case when wt.tx_type = 'client_payment' then wt.amount_paisa else 0 end), 0)::bigint as collected_paisa,
      (w.contract_amount_paisa + w.opening_due_paisa
        + coalesce(sum(case when wt.tx_type = 'previous_client_due' then wt.amount_paisa else 0 end), 0)
        - coalesce(sum(case when wt.tx_type = 'client_payment' then wt.amount_paisa else 0 end), 0))::bigint as client_due_paisa,
      (w.contract_amount_paisa - coalesce(sum(case when wt.tx_type = 'work_expense' then wt.amount_paisa else 0 end), 0))::bigint as net_profit_paisa
    from public.ledger_works w
    left join public.ledger_work_txns wt on wt.work_id = w.id
    where w.work_date between v_start and v_end
    group by w.id
    order by w.work_date desc, w.created_at desc
  )
  select
    coalesce(sum(contract_amount_paisa), 0)::bigint,
    coalesce(sum(expense_paisa), 0)::bigint,
    coalesce(sum(collected_paisa), 0)::bigint,
    coalesce(sum(net_profit_paisa), 0)::bigint,
    coalesce(sum(greatest(0, client_due_paisa)), 0)::bigint,
    coalesce(jsonb_agg(to_jsonb(month_works.*)), '[]'::jsonb)
  into v_m_works_contract, v_m_works_cost, v_m_works_collected, v_m_works_profit, v_m_client_due, v_works_json
  from month_works;

  with month_bills as (
    select
      id, sector, category, title, amount_paisa, tx_date, is_paid, paid_date, payment_source
    from public.ledger_bills_expenses
    where tx_date between v_start and v_end
    order by tx_date desc, created_at desc
  )
  select
    coalesce(sum(case when sector = 'bill' then amount_paisa else 0 end), 0)::bigint,
    coalesce(sum(case when sector = 'expense' then amount_paisa else 0 end), 0)::bigint,
    coalesce(sum(case when not is_paid then amount_paisa else 0 end), 0)::bigint,
    coalesce(jsonb_agg(to_jsonb(month_bills.*)), '[]'::jsonb)
  into v_m_bills_total, v_m_expenses_total, v_m_unpaid_bills, v_bills_json
  from month_bills;

  with month_staff as (
    select
      s.id,
      s.role_type,
      s.full_name,
      s.designation,
      s.monthly_salary_paisa,
      coalesce(sum(case when st.tx_type = 'monthly_salary' and st.tx_date between v_start and v_end then st.amount_paisa else 0 end), 0)::bigint as accrued_in_month_paisa,
      coalesce(sum(case when st.tx_type in ('salary_payment', 'advance_taken') and st.tx_date between v_start and v_end then st.amount_paisa else 0 end), 0)::bigint as paid_in_month_paisa,
      (coalesce(sum(case when st.tx_type in ('monthly_salary', 'previous_due') and st.tx_date <= v_end then st.amount_paisa else 0 end), 0)
        - coalesce(sum(case when st.tx_type in ('salary_payment', 'advance_taken') and st.tx_date <= v_end then st.amount_paisa else 0 end), 0))::bigint as pending_end_paisa
    from public.ledger_staff s
    left join public.ledger_staff_txns st on st.person_id = s.id
    where (s.is_active = true and s.deleted_at is null)
       or exists (
         select 1 from public.ledger_staff_txns st2
         where st2.person_id = s.id
           and st2.tx_date between v_start and v_end
       )
    group by s.id
    order by s.role_type asc, s.full_name asc
  )
  select
    coalesce(sum(accrued_in_month_paisa), 0)::bigint,
    coalesce(sum(paid_in_month_paisa), 0)::bigint,
    coalesce(sum(greatest(0, pending_end_paisa)), 0)::bigint,
    coalesce(jsonb_agg(to_jsonb(month_staff.*)), '[]'::jsonb)
  into v_m_salaries_accrued, v_m_salaries_paid, v_m_pending_salaries, v_staff_json
  from month_staff;

  v_m_company_invest := v_m_bills_total + v_m_expenses_total + v_m_salaries_paid;
  v_m_merged_net := v_m_works_profit - v_m_company_invest;

  with month_owners as (
    select
      o.id,
      o.name,
      coalesce(sum(case when ot.tx_type = 'deposit' and ot.tx_date between v_start and v_end then ot.amount_paisa else 0 end), 0)::bigint as deposit_month_paisa,
      coalesce(sum(case when ot.tx_type = 'withdraw' and ot.payment_source = 'owner_balance' and ot.tx_date between v_start and v_end then ot.amount_paisa else 0 end), 0)::bigint as owner_withdraw_month_paisa,
      coalesce(sum(case when ot.tx_type = 'withdraw' and ot.payment_source = 'company_box' and ot.tx_date between v_start and v_end then ot.amount_paisa else 0 end), 0)::bigint as box_withdraw_month_paisa,
      coalesce(sum(case when ot.tx_type = 'direct_spend' and ot.tx_date between v_start and v_end then ot.amount_paisa else 0 end), 0)::bigint as direct_spend_month_paisa,
      coalesce(sum(case when ot.tx_type = 'transfer_in' and ot.tx_date between v_start and v_end then ot.amount_paisa else 0 end), 0)::bigint as transfer_in_month_paisa,
      coalesce(sum(case when ot.tx_type = 'transfer_out' and ot.tx_date between v_start and v_end then ot.amount_paisa else 0 end), 0)::bigint as transfer_out_month_paisa,
      app.get_owner_balance_paisa(o.id) as current_balance_paisa
    from public.ledger_owners o
    left join public.ledger_owner_txns ot on ot.owner_id = o.id
    where o.deleted_at is null
       or exists (
         select 1 from public.ledger_owner_txns ot2
         where ot2.owner_id = o.id
           and ot2.tx_date between v_start and v_end
       )
    group by o.id
    order by o.created_at asc
  )
  select coalesce(jsonb_agg(to_jsonb(month_owners.*)), '[]'::jsonb)
  into v_owners_json
  from month_owners;

  return jsonb_build_object(
    'month', to_char(v_start, 'YYYY-MM-DD'),
    'month_label', trim(to_char(v_start, 'Month YYYY')),
    'period_start', to_char(v_start, 'YYYY-MM-DD'),
    'period_end', to_char(v_end, 'YYYY-MM-DD'),
    'is_month_closed', (v_today > v_end),
    'generated_at', to_char(now() at time zone 'Asia/Dhaka', 'YYYY-MM-DD HH24:MI'),
    'cash_box', jsonb_build_object(
      'opening_balance_paisa', v_opening_cash,
      'cash_in_paisa', v_m_work_in,
      'cash_out_paisa', v_m_cash_out,
      'closing_balance_paisa', v_closing_cash,
      'work_exp_box_paisa', v_m_work_exp_box,
      'staff_paid_box_paisa', v_m_staff_box,
      'bills_paid_box_paisa', v_m_bills_box,
      'owner_draw_box_paisa', v_m_owner_draw_box
    ),
    'profit_merge', jsonb_build_object(
      'works_contract_paisa', v_m_works_contract,
      'works_cost_paisa', v_m_works_cost,
      'works_collected_paisa', v_m_works_collected,
      'works_profit_paisa', v_m_works_profit,
      'client_due_paisa', v_m_client_due,
      'bills_total_paisa', v_m_bills_total,
      'expenses_total_paisa', v_m_expenses_total,
      'unpaid_bills_paisa', v_m_unpaid_bills,
      'salaries_accrued_paisa', v_m_salaries_accrued,
      'salaries_paid_paisa', v_m_salaries_paid,
      'pending_salaries_paisa', v_m_pending_salaries,
      'company_invest_total_paisa', v_m_company_invest,
      'merged_net_profit_paisa', v_m_merged_net
    ),
    'works', v_works_json,
    'workforce', v_staff_json,
    'bills_expenses', v_bills_json,
    'owners', v_owners_json
  );
end $$;

revoke all on function public.ul_get_monthly_audit(date) from public;
grant execute on function public.ul_get_monthly_audit(date) to anon, authenticated;
