-- =============================================================================
-- SKS MANAGEMENT — ERP v3:
-- 1. Staff & Manager Address + Soft-Delete / Deactivate (Zero txn impact)
-- 2. Work TOTP-Gated Delete + Client Address & Full Client Info
-- 3. Keep historical workforce txns intact in Monthly Audit
-- =============================================================================

-- 1. Schema extensions
alter table public.ledger_staff
  add column if not exists address text,
  add column if not exists deleted_at timestamptz;

create index if not exists ledger_staff_active_not_deleted_idx
  on public.ledger_staff (role_type, is_active, created_at desc)
  where deleted_at is null;

alter table public.ledger_works
  add column if not exists client_address text;

-- Block direct client-side DELETE on ledger_staff and ledger_works; force TOTP RPC
revoke delete on public.ledger_staff, public.ledger_works from authenticated;

-- 2. Update Views (append new columns at end of column list)
create or replace view public.v_staff_ledger_summary
with (security_invoker = true) as
select
  s.id,
  s.role_type,
  s.full_name,
  s.phone,
  s.designation,
  s.monthly_salary_paisa,
  s.join_date,
  s.notes,
  s.is_active,
  s.created_at,
  coalesce(sum(case when t.tx_type = 'monthly_salary' then t.amount_paisa else 0 end), 0)::bigint as total_accrued_paisa,
  coalesce(sum(case when t.tx_type = 'previous_due' then t.amount_paisa else 0 end), 0)::bigint as total_previous_due_paisa,
  coalesce(sum(case when t.tx_type = 'advance_taken' then t.amount_paisa else 0 end), 0)::bigint as total_advance_taken_paisa,
  coalesce(sum(case when t.tx_type = 'salary_payment' then t.amount_paisa else 0 end), 0)::bigint as total_paid_paisa,
  (
    coalesce(sum(case when t.tx_type in ('monthly_salary', 'previous_due') then t.amount_paisa else 0 end), 0)
    - coalesce(sum(case when t.tx_type in ('salary_payment', 'advance_taken') then t.amount_paisa else 0 end), 0)
  )::bigint as pending_balance_paisa,
  max(case when t.tx_type = 'monthly_salary' then t.salary_month else null end) as latest_salary_month,
  max(case when t.tx_type = 'salary_payment' then t.tx_date else null end) as last_paid_date,
  s.address,
  s.deleted_at
from public.ledger_staff s
left join public.ledger_staff_txns t on t.person_id = s.id
group by s.id;

create or replace view public.v_works_ledger_summary
with (security_invoker = true) as
select
  w.id,
  w.work_code,
  w.title,
  w.client_name,
  w.client_phone,
  w.contract_amount_paisa,
  w.opening_due_paisa,
  w.work_date,
  w.due_date,
  w.status,
  w.notes,
  w.created_at,
  coalesce(sum(case when t.tx_type = 'work_expense' then t.amount_paisa else 0 end), 0)::bigint as total_expense_paisa,
  coalesce(sum(case when t.tx_type = 'client_payment' then t.amount_paisa else 0 end), 0)::bigint as collected_paisa,
  (
    w.opening_due_paisa
    + coalesce(sum(case when t.tx_type = 'previous_client_due' then t.amount_paisa else 0 end), 0)
  )::bigint as previous_due_paisa,
  (
    w.contract_amount_paisa
    + w.opening_due_paisa
    + coalesce(sum(case when t.tx_type = 'previous_client_due' then t.amount_paisa else 0 end), 0)
    - coalesce(sum(case when t.tx_type = 'client_payment' then t.amount_paisa else 0 end), 0)
  )::bigint as client_due_paisa,
  (
    w.contract_amount_paisa
    - coalesce(sum(case when t.tx_type = 'work_expense' then t.amount_paisa else 0 end), 0)
  )::bigint as net_profit_paisa,
  w.client_address
from public.ledger_works w
left join public.ledger_work_txns t on t.work_id = w.id
group by w.id;

-- 3. Allow TOTP-authenticated ul_delete_ledger_entry to remove completed works
-- while preserving strict immutability against edits & direct deletes.
create or replace function app.tg_lock_completed_work()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status text;
begin
  if tg_op = 'DELETE' and current_setting('app.allow_totp_work_delete', true) = 'on' then
    return old;
  end if;

  if tg_table_name = 'ledger_works' then
    if old.status = 'completed' then
      raise exception 'WORK_COMPLETED: Completed work cannot be edited or deleted';
    end if;
    return case when tg_op = 'DELETE' then old else new end;
  end if;

  if tg_table_name = 'ledger_work_txns' then
    select status into v_status
    from public.ledger_works
    where id = coalesce(new.work_id, old.work_id);

    if v_status = 'completed' then
      raise exception 'WORK_COMPLETED: Completed work entries cannot be modified';
    end if;
    return case when tg_op = 'DELETE' then old else new end;
  end if;

  return case when tg_op = 'DELETE' then old else new end;
end $$;

-- 4. Staff / Manager Profile, Address & Active Toggle RPCs
drop function if exists public.ul_create_staff(text, text, text, text, bigint, date, bigint, text);

create or replace function public.ul_create_staff(
  p_role_type text,
  p_full_name text,
  p_phone text default null,
  p_designation text default null,
  p_monthly_salary_paisa bigint default 0,
  p_join_date date default app.today_dhaka(),
  p_opening_due_paisa bigint default 0,
  p_notes text default null,
  p_address text default null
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
    role_type, full_name, phone, designation, address, monthly_salary_paisa, join_date, notes
  )
  values (
    p_role_type,
    trim(p_full_name),
    nullif(trim(coalesce(p_phone, '')), ''),
    nullif(trim(coalesce(p_designation, '')), ''),
    nullif(trim(coalesce(p_address, '')), ''),
    coalesce(p_monthly_salary_paisa, 0),
    coalesce(p_join_date, app.today_dhaka()),
    nullif(trim(coalesce(p_notes, '')), '')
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

create or replace function public.ul_update_staff_profile(
  p_person_id uuid,
  p_full_name text,
  p_phone text default null,
  p_designation text default null,
  p_address text default null,
  p_monthly_salary_paisa bigint default 0,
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
  if coalesce(trim(p_full_name), '') = '' then raise exception 'Full name is required'; end if;
  if coalesce(p_monthly_salary_paisa, 0) < 0 then raise exception 'Salary cannot be negative'; end if;

  update public.ledger_staff
  set full_name = trim(p_full_name),
      phone = nullif(trim(coalesce(p_phone, '')), ''),
      designation = nullif(trim(coalesce(p_designation, '')), ''),
      address = nullif(trim(coalesce(p_address, '')), ''),
      monthly_salary_paisa = coalesce(p_monthly_salary_paisa, 0),
      notes = nullif(trim(coalesce(p_notes, '')), '')
  where id = p_person_id
    and deleted_at is null
  returning * into v_row;

  if not found then raise exception 'Staff/Manager not found'; end if;
  return v_row;
end $$;

create or replace function public.ul_set_staff_active(
  p_person_id uuid,
  p_is_active boolean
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

  update public.ledger_staff
  set is_active = coalesce(p_is_active, false)
  where id = p_person_id
    and deleted_at is null
  returning * into v_row;

  if not found then raise exception 'Staff/Manager not found'; end if;
  return v_row;
end $$;

-- Ensure monthly auto-payroll skips both inactive & soft-deleted personnel
create or replace function app.run_unified_monthly_payroll(
  p_month date default date_trunc('month', app.today_dhaka())::date,
  p_only_joined_on_or_before_start boolean default false
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_month date := date_trunc('month', coalesce(p_month, app.today_dhaka()))::date;
  v_month_end date := (date_trunc('month', coalesce(p_month, app.today_dhaka())) + interval '1 month' - interval '1 day')::date;
  v_cutoff date := case when coalesce(p_only_joined_on_or_before_start, false) then v_month else v_month_end end;
  v_label text := 'Monthly Salary • ' || to_char(v_month, 'Mon YYYY');
  v_cnt integer := 0;
begin
  with inserted as (
    insert into public.ledger_staff_txns (
      person_id, tx_type, amount_paisa, tx_date, salary_month, payment_source, title, notes
    )
    select
      s.id,
      'monthly_salary',
      s.monthly_salary_paisa,
      v_month,
      v_month,
      'ledger_only',
      v_label,
      'Auto 1st-of-month salary accrued'
    from public.ledger_staff s
    where s.is_active = true
      and s.deleted_at is null
      and s.monthly_salary_paisa > 0
      and s.join_date <= v_cutoff
    on conflict (person_id, salary_month) where tx_type = 'monthly_salary' do nothing
    returning id
  )
  select count(*)::integer into v_cnt from inserted;

  return coalesce(v_cnt, 0);
end $$;

-- 5. Work Create & Update with Client Address
drop function if exists public.ul_create_work(text, text, text, bigint, bigint, date, date, text, bigint, text, text, uuid, bigint);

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
  p_client_advance_paisa bigint default 0,
  p_client_address text default null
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
    work_code, title, client_name, client_phone, client_address, contract_amount_paisa, opening_due_paisa, work_date, due_date, notes
  )
  values (
    v_code,
    trim(p_title),
    nullif(trim(coalesce(p_client_name, '')), ''),
    nullif(trim(coalesce(p_client_phone, '')), ''),
    nullif(trim(coalesce(p_client_address, '')), ''),
    coalesce(p_contract_amount_paisa, 0),
    coalesce(p_opening_due_paisa, 0),
    coalesce(p_work_date, app.today_dhaka()),
    p_due_date,
    nullif(trim(coalesce(p_notes, '')), '')
  )
  returning * into v_row;

  -- Record advance before initial expense so box outflow can use same-work advance cash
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

  return v_row;
end $$;

drop function if exists public.ul_update_work(uuid, text, text, text, bigint, date, date, text);

create or replace function public.ul_update_work(
  p_work_id uuid,
  p_title text,
  p_client_name text default null,
  p_client_phone text default null,
  p_contract_amount_paisa bigint default 0,
  p_work_date date default null,
  p_due_date date default null,
  p_notes text default null,
  p_client_address text default null
)
returns public.ledger_works
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.ledger_works;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if coalesce(trim(p_title), '') = '' then raise exception 'Work title is required'; end if;
  if coalesce(p_contract_amount_paisa, 0) < 0 then raise exception 'Contract amount cannot be negative'; end if;

  select * into v_row from public.ledger_works where id = p_work_id for update;
  if not found then raise exception 'Work not found'; end if;
  if v_row.status = 'completed' then
    raise exception 'WORK_COMPLETED: Completed work cannot be edited';
  end if;

  update public.ledger_works
  set title = trim(p_title),
      client_name = nullif(trim(coalesce(p_client_name, '')), ''),
      client_phone = nullif(trim(coalesce(p_client_phone, '')), ''),
      client_address = nullif(trim(coalesce(p_client_address, '')), ''),
      contract_amount_paisa = coalesce(p_contract_amount_paisa, 0),
      work_date = coalesce(p_work_date, work_date),
      due_date = p_due_date,
      notes = nullif(trim(coalesce(p_notes, '')), '')
  where id = p_work_id
  returning * into v_row;

  return v_row;
end $$;

-- 6. Google Authenticator Protected Delete RPC (extends to staff_person & work)
create or replace function public.ul_delete_ledger_entry(
  p_entity_type text,
  p_entry_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_owner_txn public.ledger_owner_txns;
  v_work_txn public.ledger_work_txns;
  v_work_status text;
  v_staff_id uuid;
  v_work_id uuid;
begin
  perform app.verify_fresh_totp_for_delete();

  if p_entity_type not in ('owner_txn', 'staff_txn', 'work_txn', 'bill_expense', 'staff_person', 'work') then
    raise exception 'Invalid delete entity type';
  end if;

  if p_entity_type = 'owner_txn' then
    select * into v_owner_txn from public.ledger_owner_txns where id = p_entry_id for update;
    if not found then return false; end if;

    if v_owner_txn.ref_entity_type = 'owner_transfer' and v_owner_txn.ref_entity_id is not null then
      delete from public.ledger_owner_txns
      where ref_entity_type = 'owner_transfer' and ref_entity_id = v_owner_txn.ref_entity_id;
    else
      delete from public.ledger_owner_txns where id = p_entry_id;
    end if;
    return true;
  elsif p_entity_type = 'staff_txn' then
    delete from public.ledger_owner_txns where ref_entity_type = 'ledger_staff_txn' and ref_entity_id = p_entry_id;
    delete from public.ledger_staff_txns where id = p_entry_id;
    return true;
  elsif p_entity_type = 'staff_person' then
    -- Soft-delete / discontinue personnel ONLY: zero effect on historical transactions
    update public.ledger_staff
    set is_active = false,
        deleted_at = coalesce(deleted_at, now())
    where id = p_entry_id
    returning id into v_staff_id;
    return v_staff_id is not null;
  elsif p_entity_type = 'work' then
    perform set_config('app.allow_totp_work_delete', 'on', true);
    delete from public.ledger_owner_txns
    where ref_entity_type = 'ledger_work_txn'
      and ref_entity_id in (
        select id from public.ledger_work_txns where work_id = p_entry_id
      );
    delete from public.ledger_works where id = p_entry_id returning id into v_work_id;
    return v_work_id is not null;
  elsif p_entity_type = 'work_txn' then
    select * into v_work_txn from public.ledger_work_txns where id = p_entry_id for update;
    if not found then return false; end if;
    select status into v_work_status from public.ledger_works where id = v_work_txn.work_id;
    if v_work_status = 'completed' then
      raise exception 'WORK_COMPLETED: Completed work history cannot be deleted';
    end if;
    delete from public.ledger_owner_txns where ref_entity_type = 'ledger_work_txn' and ref_entity_id = p_entry_id;
    delete from public.ledger_work_txns where id = p_entry_id;
    return true;
  else
    delete from public.ledger_owner_txns where ref_entity_type = 'ledger_bill_expense' and ref_entity_id = p_entry_id;
    delete from public.ledger_bills_expenses where id = p_entry_id;
    return true;
  end if;
end $$;

-- 7. Update Monthly Audit so deactivated/deleted staff transactions in that month are always preserved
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
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;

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

-- 8. Explicit Function Permissions
revoke execute on function app.run_unified_monthly_payroll(date, boolean) from public, anon, authenticated;

revoke all on function public.ul_create_staff(text, text, text, text, bigint, date, bigint, text, text) from public, anon;
grant execute on function public.ul_create_staff(text, text, text, text, bigint, date, bigint, text, text) to authenticated;

revoke all on function public.ul_update_staff_profile(uuid, text, text, text, text, bigint, text) from public, anon;
grant execute on function public.ul_update_staff_profile(uuid, text, text, text, text, bigint, text) to authenticated;

revoke all on function public.ul_set_staff_active(uuid, boolean) from public, anon;
grant execute on function public.ul_set_staff_active(uuid, boolean) to authenticated;

revoke all on function public.ul_create_work(text, text, text, bigint, bigint, date, date, text, bigint, text, text, uuid, bigint, text) from public, anon;
grant execute on function public.ul_create_work(text, text, text, bigint, bigint, date, date, text, bigint, text, text, uuid, bigint, text) to authenticated;

revoke all on function public.ul_update_work(uuid, text, text, text, bigint, date, date, text, text) from public, anon;
grant execute on function public.ul_update_work(uuid, text, text, text, bigint, date, date, text, text) to authenticated;
