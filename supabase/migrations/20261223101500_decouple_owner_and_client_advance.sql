-- =============================================================================
-- SKS MANAGEMENT — Decouple Owner Ledger from Dashboard Main Cash Box &
-- Add Client Advance on Work Creation + Pure English Default Labels
-- =============================================================================

-- 1. Update v_company_box_dashboard so Owner deposits/withdrawals DO NOT affect Company Cash Box
create or replace view public.v_company_box_dashboard
with (security_invoker = true) as
with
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
    coalesce(sum(case when tx_type = 'work_expense' and tx_date >= app.today_dhaka() - 6 then amount_paisa else 0 end), 0)::bigint as work_exp_7d,
    coalesce(sum(case when tx_type = 'work_expense' and tx_date >= app.today_dhaka() - 29 then amount_paisa else 0 end), 0)::bigint as work_exp_30d
  from public.ledger_work_txns
),
staff_summary as (
  select
    coalesce(sum(case when pending_balance_paisa > 0 then pending_balance_paisa else 0 end), 0)::bigint as staff_pending_due,
    coalesce(sum(case when pending_balance_paisa < 0 then -pending_balance_paisa else 0 end), 0)::bigint as staff_advance_owed,
    coalesce(sum(total_paid_paisa), 0)::bigint as total_staff_paid
  from public.v_staff_ledger_summary
),
staff_cash_moves as (
  select
    coalesce(sum(case when tx_type in ('salary_payment', 'advance_taken') and payment_source = 'company_box' then amount_paisa else 0 end), 0)::bigint as box_staff_out,
    coalesce(sum(case when tx_type in ('salary_payment', 'advance_taken') and tx_date >= app.today_dhaka() - 6 then amount_paisa else 0 end), 0)::bigint as staff_out_7d,
    coalesce(sum(case when tx_type in ('salary_payment', 'advance_taken') and tx_date >= app.today_dhaka() - 29 then amount_paisa else 0 end), 0)::bigint as staff_out_30d
  from public.ledger_staff_txns
),
bills_totals as (
  select
    coalesce(sum(case when sector = 'bill' then amount_paisa else 0 end), 0)::bigint as total_bills,
    coalesce(sum(case when sector = 'expense' then amount_paisa else 0 end), 0)::bigint as total_company_expenses,
    coalesce(sum(case when not is_paid then amount_paisa else 0 end), 0)::bigint as unpaid_bills_due,
    coalesce(sum(case when is_paid and payment_source = 'company_box' then amount_paisa else 0 end), 0)::bigint as box_bills_out,
    coalesce(sum(case when tx_date >= app.today_dhaka() - 6 then amount_paisa else 0 end), 0)::bigint as bills_7d,
    coalesce(sum(case when tx_date >= app.today_dhaka() - 29 then amount_paisa else 0 end), 0)::bigint as bills_30d
  from public.ledger_bills_expenses
)
select
  wcm.collected_in::bigint as total_cash_in_paisa,
  (wcm.box_work_exp_out + scm.box_staff_out + bt.box_bills_out)::bigint as total_cash_out_paisa,
  (wcm.collected_in - (wcm.box_work_exp_out + scm.box_staff_out + bt.box_bills_out))::bigint as company_cash_balance_paisa,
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
  (wcm.work_exp_7d + scm.staff_out_7d + bt.bills_7d)::bigint as expense_7d_paisa,
  0::bigint as deposit_7d_paisa,
  wcm.income_30d as income_30d_paisa,
  (wcm.work_exp_30d + scm.staff_out_30d + bt.bills_30d)::bigint as expense_30d_paisa,
  0::bigint as deposit_30d_paisa
from work_totals wt
cross join work_cash_moves wcm
cross join staff_summary ss
cross join staff_cash_moves scm
cross join bills_totals bt;

-- 2. Add p_client_advance_paisa to ul_create_work (keeping full backward compatibility)
drop function if exists public.ul_create_work(text, text, text, bigint, bigint, date, date, text, bigint, text, text, uuid);

create or replace function public.ul_create_work(
  p_title text,
  p_client_name text default null,
  p_client_phone text default null,
  p_contract_amount_paisa bigint default 0,
  p_opening_due_paisa bigint default 0,
  p_work_date date default app.today_dhaka(),
  p_due_date date default null,
  p_notes text default null,
  p_initial_expense_paisa bigint default 0,
  p_initial_expense_title text default null,
  p_initial_expense_source text default 'company_box',
  p_initial_owner_id uuid default null,
  p_client_advance_paisa bigint default 0
)
returns public.ledger_works
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.ledger_works;
  v_code text;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if coalesce(trim(p_title), '') = '' then raise exception 'Work title is required'; end if;
  if coalesce(p_contract_amount_paisa, 0) < 0 then raise exception 'Contract amount cannot be negative'; end if;
  if coalesce(p_client_advance_paisa, 0) < 0 then raise exception 'Client advance cannot be negative'; end if;

  v_code := 'WRK-' || to_char(coalesce(p_work_date, app.today_dhaka()), 'YYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 4));

  insert into public.ledger_works (
    work_code, title, client_name, client_phone, contract_amount_paisa, opening_due_paisa, work_date, due_date, notes
  )
  values (
    v_code,
    trim(p_title),
    nullif(trim(coalesce(p_client_name, '')), ''),
    nullif(trim(coalesce(p_client_phone, '')), ''),
    coalesce(p_contract_amount_paisa, 0),
    coalesce(p_opening_due_paisa, 0),
    coalesce(p_work_date, app.today_dhaka()),
    p_due_date,
    p_notes
  )
  returning * into v_row;

  if coalesce(p_initial_expense_paisa, 0) > 0 then
    perform public.ul_add_work_txn(
      gen_random_uuid(),
      v_row.id,
      'work_expense',
      p_initial_expense_paisa,
      coalesce(p_work_date, app.today_dhaka()),
      'Initial Invest',
      coalesce(nullif(trim(coalesce(p_initial_expense_title, '')), ''), 'Initial Work Expense'),
      coalesce(p_initial_expense_source, 'company_box'),
      p_initial_owner_id,
      'Added on work creation'
    );
  end if;

  if coalesce(p_client_advance_paisa, 0) > 0 then
    perform public.ul_add_work_txn(
      gen_random_uuid(),
      v_row.id,
      'client_payment',
      p_client_advance_paisa,
      coalesce(p_work_date, app.today_dhaka()),
      'Advance',
      'Client Advance Received',
      'company_box',
      null,
      'Advance collected on work creation'
    );
  end if;

  return v_row;
end $$;

revoke all on function public.ul_create_work(text, text, text, bigint, bigint, date, date, text, bigint, text, text, uuid, bigint) from public, anon;
grant execute on function public.ul_create_work(text, text, text, bigint, bigint, date, date, text, bigint, text, text, uuid, bigint) to authenticated;

-- 3. Clean English default titles in Owner / Staff RPCs
create or replace function public.ul_add_owner_txn(
  p_idempotency_key uuid,
  p_owner_id uuid,
  p_tx_type text,
  p_amount_paisa bigint,
  p_tx_date date default app.today_dhaka(),
  p_title text default null,
  p_notes text default null
)
returns public.ledger_owner_txns
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_existing public.ledger_owner_txns;
  v_row public.ledger_owner_txns;
  v_default_title text;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if p_amount_paisa <= 0 then raise exception 'Amount must be positive'; end if;

  select * into v_existing from public.ledger_owner_txns where idempotency_key = p_idempotency_key;
  if found then return v_existing; end if;

  v_default_title := case p_tx_type
    when 'deposit' then 'Owner Capital Deposit'
    when 'withdraw' then 'Owner Withdrawal'
    when 'previous_receivable' then 'Previous Receivable'
    when 'previous_payable' then 'Previous Payable'
    else 'Direct Owner Spend'
  end;

  insert into public.ledger_owner_txns (
    idempotency_key, owner_id, tx_type, amount_paisa, tx_date, title, notes
  )
  values (
    p_idempotency_key, p_owner_id, p_tx_type, p_amount_paisa, coalesce(p_tx_date, app.today_dhaka()),
    coalesce(nullif(trim(coalesce(p_title, '')), ''), v_default_title), p_notes
  )
  returning * into v_row;

  return v_row;
end $$;

create or replace function public.ul_create_staff(
  p_role_type text,
  p_full_name text,
  p_phone text default null,
  p_designation text default null,
  p_monthly_salary_paisa bigint default 0,
  p_join_date date default app.today_dhaka(),
  p_opening_due_paisa bigint default 0,
  p_notes text default null
)
returns public.ledger_staff
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.ledger_staff;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if p_role_type not in ('manager', 'staff') then raise exception 'Invalid role_type'; end if;
  if coalesce(trim(p_full_name), '') = '' then raise exception 'Full name is required'; end if;
  if coalesce(p_monthly_salary_paisa, 0) < 0 then raise exception 'Salary cannot be negative'; end if;

  insert into public.ledger_staff (
    role_type, full_name, phone, designation, monthly_salary_paisa, join_date, notes
  )
  values (
    p_role_type,
    trim(p_full_name),
    nullif(trim(coalesce(p_phone, '')), ''),
    nullif(trim(coalesce(p_designation, '')), ''),
    coalesce(p_monthly_salary_paisa, 0),
    coalesce(p_join_date, app.today_dhaka()),
    p_notes
  )
  returning * into v_row;

  if coalesce(p_opening_due_paisa, 0) > 0 then
    insert into public.ledger_staff_txns (
      person_id, tx_type, amount_paisa, tx_date, payment_source, title, notes
    )
    values (
      v_row.id, 'previous_due', p_opening_due_paisa, coalesce(p_join_date, app.today_dhaka()),
      'ledger_only', 'Previous Due', p_notes
    );
  elsif coalesce(p_opening_due_paisa, 0) < 0 then
    insert into public.ledger_staff_txns (
      person_id, tx_type, amount_paisa, tx_date, payment_source, title, notes
    )
    values (
      v_row.id, 'advance_taken', abs(p_opening_due_paisa), coalesce(p_join_date, app.today_dhaka()),
      'ledger_only', 'Previous Advance', p_notes
    );
  end if;

  return v_row;
end $$;

create or replace function public.ul_add_staff_txn(
  p_idempotency_key uuid,
  p_person_id uuid,
  p_tx_type text,
  p_amount_paisa bigint,
  p_tx_date date default app.today_dhaka(),
  p_payment_source text default 'company_box',
  p_owner_id uuid default null,
  p_title text default null,
  p_notes text default null
)
returns public.ledger_staff_txns
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_existing public.ledger_staff_txns;
  v_row public.ledger_staff_txns;
  v_person_name text;
  v_source text;
  v_default_title text;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if p_amount_paisa <= 0 then raise exception 'Amount must be positive'; end if;

  select * into v_existing from public.ledger_staff_txns where idempotency_key = p_idempotency_key;
  if found then return v_existing; end if;

  select full_name into v_person_name from public.ledger_staff where id = p_person_id;
  if not found then raise exception 'Staff/Manager not found'; end if;

  v_source := case
    when p_tx_type = 'previous_due' then 'ledger_only'
    else coalesce(p_payment_source, 'company_box')
  end;

  if v_source = 'owner' and p_owner_id is null then
    raise exception 'Select an Owner when paying from Owner balance';
  end if;

  v_default_title := case p_tx_type
    when 'salary_payment' then 'Salary Paid • ' || v_person_name
    when 'advance_taken' then 'Advance / Previous Payable • ' || v_person_name
    when 'previous_due' then 'Previous Due • ' || v_person_name
    else 'Monthly Salary • ' || v_person_name
  end;

  insert into public.ledger_staff_txns (
    idempotency_key, person_id, tx_type, amount_paisa, tx_date, payment_source, owner_id, title, notes
  )
  values (
    p_idempotency_key, p_person_id, p_tx_type, p_amount_paisa, coalesce(p_tx_date, app.today_dhaka()),
    v_source, p_owner_id, coalesce(nullif(trim(coalesce(p_title, '')), ''), v_default_title), p_notes
  )
  returning * into v_row;

  if p_tx_type in ('salary_payment', 'advance_taken') and v_source = 'owner' then
    insert into public.ledger_owner_txns (
      owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id
    )
    values (
      p_owner_id, 'direct_spend', p_amount_paisa, coalesce(p_tx_date, app.today_dhaka()),
      'Paid to ' || v_person_name, p_notes, 'ledger_staff_txn', v_row.id
    );
  end if;

  return v_row;
end $$;
