-- =============================================================================
-- SKS MANAGEMENT — ERP v2: Owner Salary Splits, Transfers, Withdraw Source,
-- Global Insufficient-Balance Enforcement, Completed-Work Lock, TOTP MFA Login &
-- Delete Gate, Yearly Analytics, Monthly Overall Audit & 1st-of-Month Auto-Due
-- =============================================================================

-- 1. Enforce Google Authenticator (AAL2) for unified operator login & RPCs
create or replace function app.is_unified_operator()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select app.session_ok()
    and app.current_role() in ('super_admin', 'owner')
    and app.is_aal2();
$$;

revoke execute on function app.is_unified_operator() from public, anon;
grant execute on function app.is_unified_operator() to authenticated;

create or replace function public.register_device_session(
  p_slot text,
  p_portal text,
  p_fingerprint text,
  p_label text default null,
  p_fcm_token text default null
)
returns public.user_device_sessions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_auth_sid uuid;
  v_profile public.profiles%rowtype;
  v_existing public.user_device_sessions%rowtype;
  v_new public.user_device_sessions%rowtype;
begin
  v_uid := (select auth.uid());
  v_auth_sid := app.current_session_id();

  if v_uid is null or v_auth_sid is null then
    raise exception 'UNAUTHENTICATED: Missing user or JWT session_id claim';
  end if;

  if p_slot not in ('mobile', 'desktop') then
    raise exception 'INVALID_SLOT: device_slot must be mobile or desktop';
  end if;

  if p_portal not in ('super_admin', 'owner', 'manager', 'staff', 'unified') then
    raise exception 'INVALID_PORTAL: unknown portal %', p_portal;
  end if;

  if coalesce(trim(p_fingerprint), '') = '' then
    raise exception 'INVALID_FINGERPRINT: device fingerprint required';
  end if;

  select * into v_profile
  from public.profiles
  where id = v_uid
  for update;

  if not found then
    raise exception 'PROFILE_NOT_FOUND: Account is not provisioned';
  end if;

  if v_profile.status <> 'active' then
    raise exception 'ACCOUNT_INACTIVE: Account status is %', v_profile.status;
  end if;

  if p_portal = 'unified' then
    if v_profile.role not in ('super_admin', 'owner') then
      raise exception 'PORTAL_MISMATCH: Role % is not authorized as primary operator', v_profile.role;
    end if;

    if not app.is_aal2() then
      raise exception 'MFA_REQUIRED: Google Authenticator TOTP verification required';
    end if;
  else
    if v_profile.role <> p_portal then
      raise exception 'PORTAL_MISMATCH: Role % cannot sign into % portal', v_profile.role, p_portal;
    end if;

    if v_profile.role = 'super_admin' and p_slot <> 'desktop' then
      raise exception 'SURFACE_BLOCKED: Super Admin can only sign in from desktop web';
    end if;

    if v_profile.role = 'super_admin' and not app.is_aal2() then
      raise exception 'MFA_REQUIRED: Super Admin requires TOTP MFA (aal2)';
    end if;
  end if;

  select * into v_existing
  from public.user_device_sessions
  where auth_session_id = v_auth_sid;

  if found then
    if not v_existing.is_active then
      raise exception 'SESSION_REVOKED: Displaced or revoked token cannot reclaim slot';
    end if;

    if p_fcm_token is not null and p_fcm_token <> coalesce(v_existing.fcm_token, '') then
      update public.user_device_sessions
      set fcm_token = p_fcm_token
      where id = v_existing.id
      returning * into v_existing;
    end if;
    return v_existing;
  end if;

  update public.user_device_sessions
  set is_active = false,
      revoked_at = now(),
      revoked_reason = 'displaced'
  where user_id = v_uid
    and device_slot = p_slot
    and is_active = true;

  insert into public.user_device_sessions (
    user_id, auth_session_id, device_slot, device_fingerprint, device_label, fcm_token, is_active
  )
  values (
    v_uid, v_auth_sid, p_slot, p_fingerprint, p_label, p_fcm_token, true
  )
  returning * into v_new;

  return v_new;
end $$;

-- 2. Extend Owner & Staff Ledger Tables for Transfers, Withdraw Source & Splits
alter table public.ledger_owner_txns
  drop constraint if exists ledger_owner_txns_tx_type_check;

alter table public.ledger_owner_txns
  add constraint ledger_owner_txns_tx_type_check
  check (tx_type in (
    'deposit',
    'withdraw',
    'previous_receivable',
    'previous_payable',
    'direct_spend',
    'transfer_out',
    'transfer_in'
  ));

alter table public.ledger_owner_txns
  add column if not exists payment_source text not null default 'owner_balance'
  check (payment_source in ('owner_balance', 'company_box'));

alter table public.ledger_staff_txns
  add column if not exists owner_splits jsonb;

-- Revoke direct client-side DELETE on ledger history tables so ALL deletes require Google Authenticator RPC
revoke delete on public.ledger_owner_txns, public.ledger_staff_txns, public.ledger_work_txns, public.ledger_bills_expenses from authenticated;

-- 3. Completed Work Immutability Trigger (#5 & #6)
create or replace function app.tg_lock_completed_work()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status text;
begin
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

drop trigger if exists trg_lock_completed_work on public.ledger_works;
create trigger trg_lock_completed_work
before update or delete on public.ledger_works
for each row execute function app.tg_lock_completed_work();

drop trigger if exists trg_lock_completed_work_txns on public.ledger_work_txns;
create trigger trg_lock_completed_work_txns
before insert or update or delete on public.ledger_work_txns
for each row execute function app.tg_lock_completed_work();

-- 4. Private Balance Helpers & Formatting
create or replace function app.get_owner_balance_paisa(p_owner_id uuid)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select (
    o.opening_balance_paisa
    + coalesce((
      select sum(
        case
          when t.tx_type in ('deposit', 'previous_receivable', 'transfer_in') then t.amount_paisa
          when t.tx_type in ('direct_spend', 'previous_payable', 'transfer_out') then -t.amount_paisa
          when t.tx_type = 'withdraw' and t.payment_source = 'owner_balance' then -t.amount_paisa
          else 0
        end
      )
      from public.ledger_owner_txns t
      where t.owner_id = o.id
    ), 0)
  )::bigint
  from public.ledger_owners o
  where o.id = p_owner_id;
$$;

create or replace function app.get_company_box_balance_paisa()
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select (
    coalesce((select sum(amount_paisa) from public.ledger_work_txns where tx_type = 'client_payment'), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_work_txns where tx_type = 'work_expense' and payment_source = 'company_box'), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_staff_txns where tx_type in ('salary_payment', 'advance_taken') and payment_source = 'company_box'), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_bills_expenses where is_paid = true and payment_source = 'company_box'), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_owner_txns where tx_type = 'withdraw' and payment_source = 'company_box'), 0)
  )::bigint;
$$;

create or replace function app.verify_fresh_totp_for_delete()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not app.is_unified_operator() then
    raise exception 'MFA_REQUIRED: Google Authenticator verification required';
  end if;

  if not exists (
    select 1
    from auth.mfa_challenges mc
    join auth.mfa_factors mf on mf.id = mc.factor_id
    where mf.user_id = (select auth.uid())
      and mf.factor_type = 'totp'
      and mf.status = 'verified'
      and mc.verified_at is not null
      and mc.verified_at >= now() - interval '90 seconds'
  ) then
    raise exception 'MFA_REVERIFY_REQUIRED: Enter a fresh 6-digit Google Authenticator code to delete history';
  end if;
end $$;

-- 5. Updated Views (Owner Balance, Withdrawals from Company Box, Yearly Analytics)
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
  coalesce(sum(case when t.tx_type = 'transfer_out' then t.amount_paisa else 0 end), 0)::bigint as total_transfer_out_paisa
from public.ledger_owners o
left join public.ledger_owner_txns t on t.owner_id = o.id
group by o.id;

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
    coalesce(sum(total_paid_paisa), 0)::bigint as total_staff_paid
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

create or replace view public.v_yearly_cashflow_12m
with (security_invoker = true) as
with months as (
  select gs::date as month_date
  from generate_series(
    (date_trunc('month', app.today_dhaka())::date - interval '11 months')::date,
    date_trunc('month', app.today_dhaka())::date,
    interval '1 month'
  ) as gs
)
select
  to_char(m.month_date, 'YYYY-MM-DD') as month_date,
  to_char(m.month_date, 'Mon YY') as month_label,
  coalesce((
    select sum(amount_paisa)
    from public.ledger_work_txns wt
    where wt.tx_type = 'client_payment'
      and date_trunc('month', wt.tx_date)::date = m.month_date
  ), 0)::bigint as income_paisa,
  (
    coalesce((
      select sum(amount_paisa)
      from public.ledger_work_txns wt
      where wt.tx_type = 'work_expense'
        and date_trunc('month', wt.tx_date)::date = m.month_date
    ), 0)
    + coalesce((
      select sum(amount_paisa)
      from public.ledger_staff_txns st
      where st.tx_type in ('salary_payment', 'advance_taken')
        and date_trunc('month', st.tx_date)::date = m.month_date
    ), 0)
    + coalesce((
      select sum(amount_paisa)
      from public.ledger_bills_expenses be
      where date_trunc('month', be.tx_date)::date = m.month_date
    ), 0)
    + coalesce((
      select sum(amount_paisa)
      from public.ledger_owner_txns ot
      where ot.tx_type = 'withdraw'
        and ot.payment_source = 'company_box'
        and date_trunc('month', ot.tx_date)::date = m.month_date
    ), 0)
  )::bigint as expense_paisa
from months m
order by m.month_date asc;

revoke all on public.v_yearly_cashflow_12m from public, anon;
grant select on public.v_yearly_cashflow_12m to authenticated;

-- 6. Owner Transactions, Sufficiency & Owner-to-Owner Transfer (#2, #3, #4)
drop function if exists public.ul_add_owner_txn(uuid, uuid, text, bigint, date, text, text);

create or replace function public.ul_add_owner_txn(
  p_idempotency_key uuid,
  p_owner_id uuid,
  p_tx_type text,
  p_amount_paisa bigint,
  p_tx_date date default app.today_dhaka(),
  p_title text default null,
  p_notes text default null,
  p_payment_source text default 'owner_balance'
)
returns public.ledger_owner_txns
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_existing public.ledger_owner_txns;
  v_row public.ledger_owner_txns;
  v_owner public.ledger_owners;
  v_source text;
  v_avail bigint;
  v_default_title text;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if p_amount_paisa <= 0 then raise exception 'Amount must be positive'; end if;
  if p_tx_type not in ('deposit', 'withdraw', 'previous_receivable', 'previous_payable') then
    raise exception 'Invalid owner transaction type';
  end if;

  select * into v_existing from public.ledger_owner_txns where idempotency_key = p_idempotency_key;
  if found then return v_existing; end if;

  select * into v_owner from public.ledger_owners where id = p_owner_id for update;
  if not found then raise exception 'Owner not found'; end if;

  v_source := case
    when p_tx_type = 'withdraw' then coalesce(p_payment_source, 'owner_balance')
    else 'owner_balance'
  end;
  if v_source not in ('owner_balance', 'company_box') then
    raise exception 'Invalid withdraw balance source';
  end if;

  if p_tx_type = 'withdraw' then
    if v_source = 'company_box' then
      perform pg_advisory_xact_lock(hashtext('sks_company_cash_box'));
      v_avail := app.get_company_box_balance_paisa();
      if v_avail < p_amount_paisa then
        raise exception 'INSUFFICIENT_BALANCE: Company Cash Box has % available, required %',
          app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
      end if;
    else
      v_avail := app.get_owner_balance_paisa(p_owner_id);
      if v_avail < p_amount_paisa then
        raise exception 'INSUFFICIENT_BALANCE: % balance is % available, required %',
          v_owner.name, app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
      end if;
    end if;
  end if;

  v_default_title := case p_tx_type
    when 'deposit' then 'Owner Capital Deposit'
    when 'withdraw' then case when v_source = 'company_box' then 'Owner Withdrawal (Company Box)' else 'Owner Withdrawal' end
    when 'previous_receivable' then 'Previous Receivable'
    when 'previous_payable' then 'Previous Payable'
    else 'Owner Ledger Entry'
  end;

  insert into public.ledger_owner_txns (
    idempotency_key, owner_id, tx_type, amount_paisa, tx_date, title, notes, payment_source
  )
  values (
    p_idempotency_key, p_owner_id, p_tx_type, p_amount_paisa, coalesce(p_tx_date, app.today_dhaka()),
    coalesce(nullif(trim(coalesce(p_title, '')), ''), v_default_title), p_notes, v_source
  )
  returning * into v_row;

  return v_row;
end $$;

create or replace function public.ul_transfer_between_owners(
  p_idempotency_key uuid,
  p_from_owner_id uuid,
  p_to_owner_id uuid,
  p_amount_paisa bigint,
  p_tx_date date default app.today_dhaka(),
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_existing public.ledger_owner_txns;
  v_from public.ledger_owners;
  v_to public.ledger_owners;
  v_avail bigint;
  v_pair_id uuid := gen_random_uuid();
  v_date date := coalesce(p_tx_date, app.today_dhaka());
  v_out public.ledger_owner_txns;
  v_in public.ledger_owner_txns;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if p_from_owner_id is null or p_to_owner_id is null then raise exception 'Select both From and To owners'; end if;
  if p_from_owner_id = p_to_owner_id then raise exception 'Cannot transfer to the same owner'; end if;
  if coalesce(p_amount_paisa, 0) <= 0 then raise exception 'Transfer amount must be positive'; end if;

  select * into v_existing from public.ledger_owner_txns where idempotency_key = p_idempotency_key;
  if found then
    return jsonb_build_object('transfer_id', v_existing.ref_entity_id, 'out_txn_id', v_existing.id);
  end if;

  -- Deterministic lock order to avoid deadlocks
  if p_from_owner_id < p_to_owner_id then
    select * into v_from from public.ledger_owners where id = p_from_owner_id for update;
    select * into v_to from public.ledger_owners where id = p_to_owner_id for update;
  else
    select * into v_to from public.ledger_owners where id = p_to_owner_id for update;
    select * into v_from from public.ledger_owners where id = p_from_owner_id for update;
  end if;

  if v_from.id is null or v_to.id is null then
    raise exception 'Owner not found';
  end if;

  v_avail := app.get_owner_balance_paisa(p_from_owner_id);
  if v_avail < p_amount_paisa then
    raise exception 'INSUFFICIENT_BALANCE: % has % available, required %',
      v_from.name, app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
  end if;

  insert into public.ledger_owner_txns (
    idempotency_key, owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id, payment_source
  )
  values (
    p_idempotency_key, p_from_owner_id, 'transfer_out', p_amount_paisa, v_date,
    'Transfer / Loan to ' || v_to.name, p_notes, 'owner_transfer', v_pair_id, 'owner_balance'
  )
  returning * into v_out;

  insert into public.ledger_owner_txns (
    owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id, payment_source
  )
  values (
    p_to_owner_id, 'transfer_in', p_amount_paisa, v_date,
    'Transfer / Loan from ' || v_from.name, p_notes, 'owner_transfer', v_pair_id, 'owner_balance'
  )
  returning * into v_in;

  return jsonb_build_object(
    'transfer_id', v_pair_id,
    'out_txn_id', v_out.id,
    'in_txn_id', v_in.id
  );
end $$;

-- 7. Staff / Manager Salary Payment with Multi-Owner Equal/Custom Split + Sufficiency (#1 & #2)
drop function if exists public.ul_add_staff_txn(uuid, uuid, text, bigint, date, text, uuid, text, text);

create or replace function public.ul_add_staff_txn(
  p_idempotency_key uuid,
  p_person_id uuid,
  p_tx_type text,
  p_amount_paisa bigint,
  p_tx_date date default app.today_dhaka(),
  p_payment_source text default 'company_box',
  p_owner_id uuid default null,
  p_title text default null,
  p_notes text default null,
  p_owner_splits jsonb default null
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
  v_avail bigint;
  v_date date := coalesce(p_tx_date, app.today_dhaka());
  v_splits jsonb := '[]'::jsonb;
  v_owner_ids uuid[];
  v_owner_names text[];
  v_n integer;
  v_base bigint;
  v_rem bigint;
  v_idx integer;
  v_amt bigint;
  v_sum bigint := 0;
  v_rec record;
  v_single_owner uuid := null;
  v_split_summary text := '';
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

  if v_source not in ('company_box', 'owner', 'ledger_only') then
    raise exception 'Invalid payment source';
  end if;

  -- Resolve & check sufficiency on outflows
  if p_tx_type in ('salary_payment', 'advance_taken') then
    if v_source = 'company_box' then
      perform pg_advisory_xact_lock(hashtext('sks_company_cash_box'));
      v_avail := app.get_company_box_balance_paisa();
      if v_avail < p_amount_paisa then
        raise exception 'INSUFFICIENT_BALANCE: Company Cash Box has % available, required %',
          app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
      end if;
    elsif v_source = 'owner' then
      if p_owner_splits is not null and jsonb_typeof(p_owner_splits) = 'array' and jsonb_array_length(p_owner_splits) > 0 then
        -- Custom / explicit split provided
        for v_rec in
          select
            (el->>'owner_id')::uuid as owner_id,
            coalesce((el->>'amount_paisa')::bigint, 0) as amount_paisa
          from jsonb_array_elements(p_owner_splits) as el
          order by (el->>'owner_id')::uuid
        loop
          if v_rec.amount_paisa < 0 then
            raise exception 'Split amount cannot be negative';
          end if;
          if v_rec.amount_paisa = 0 then
            continue;
          end if;
          select name into v_owner_names[1] from public.ledger_owners where id = v_rec.owner_id for update;
          if not found then raise exception 'Selected owner not found'; end if;

          v_avail := app.get_owner_balance_paisa(v_rec.owner_id);
          if v_avail < v_rec.amount_paisa then
            raise exception 'INSUFFICIENT_BALANCE: Owner % has % available, required %',
              v_owner_names[1], app.format_bdt_plain(v_avail), app.format_bdt_plain(v_rec.amount_paisa);
          end if;
          v_sum := v_sum + v_rec.amount_paisa;
          v_splits := v_splits || jsonb_build_array(jsonb_build_object(
            'owner_id', v_rec.owner_id,
            'owner_name', v_owner_names[1],
            'amount_paisa', v_rec.amount_paisa
          ));
        end loop;

        if v_sum <> p_amount_paisa then
          raise exception 'Owner split total (%) must equal payment amount (%)',
            app.format_bdt_plain(v_sum), app.format_bdt_plain(p_amount_paisa);
        end if;
      elsif p_owner_id is not null then
        -- Backward-compatible explicit single owner
        select name into v_owner_names[1] from public.ledger_owners where id = p_owner_id for update;
        if not found then raise exception 'Owner not found'; end if;
        v_avail := app.get_owner_balance_paisa(p_owner_id);
        if v_avail < p_amount_paisa then
          raise exception 'INSUFFICIENT_BALANCE: Owner % has % available, required %',
            v_owner_names[1], app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
        end if;
        v_splits := jsonb_build_array(jsonb_build_object(
          'owner_id', p_owner_id,
          'owner_name', v_owner_names[1],
          'amount_paisa', p_amount_paisa
        ));
      else
        -- Default: Divide equally across ALL active owners!
        select
          array_agg(id order by created_at asc, id asc),
          array_agg(name order by created_at asc, id asc)
        into v_owner_ids, v_owner_names
        from public.ledger_owners
        where is_active = true;

        v_n := coalesce(array_length(v_owner_ids, 1), 0);
        if v_n = 0 then
          raise exception 'Add at least one Owner before paying from Owner balance';
        end if;

        -- Lock all owners in deterministic id order
        perform 1 from public.ledger_owners where id = any(v_owner_ids) order by id for update;

        v_base := p_amount_paisa / v_n;
        v_rem := p_amount_paisa % v_n;

        for v_idx in 1..v_n loop
          v_amt := v_base + case when v_idx <= v_rem then 1 else 0 end;
          if v_amt <= 0 then continue; end if;
          v_avail := app.get_owner_balance_paisa(v_owner_ids[v_idx]);
          if v_avail < v_amt then
            raise exception 'INSUFFICIENT_BALANCE: Owner % has % available, required split share %',
              v_owner_names[v_idx], app.format_bdt_plain(v_avail), app.format_bdt_plain(v_amt);
          end if;
          v_splits := v_splits || jsonb_build_array(jsonb_build_object(
            'owner_id', v_owner_ids[v_idx],
            'owner_name', v_owner_names[v_idx],
            'amount_paisa', v_amt
          ));
        end loop;
      end if;

      if jsonb_array_length(v_splits) = 1 then
        v_single_owner := (v_splits->0->>'owner_id')::uuid;
      end if;

      select string_agg((el->>'owner_name') || ': ' || app.format_bdt_plain((el->>'amount_paisa')::bigint), ', ')
      into v_split_summary
      from jsonb_array_elements(v_splits) as el;
    end if;
  end if;

  v_default_title := case p_tx_type
    when 'salary_payment' then 'Salary Paid • ' || v_person_name
    when 'advance_taken' then 'Advance Paid • ' || v_person_name
    when 'previous_due' then 'Previous Due • ' || v_person_name
    else 'Monthly Salary • ' || v_person_name
  end;

  insert into public.ledger_staff_txns (
    idempotency_key, person_id, tx_type, amount_paisa, tx_date, payment_source, owner_id, owner_splits, title, notes
  )
  values (
    p_idempotency_key,
    p_person_id,
    p_tx_type,
    p_amount_paisa,
    v_date,
    v_source,
    v_single_owner,
    case when jsonb_array_length(v_splits) > 0 then v_splits else null end,
    coalesce(nullif(trim(coalesce(p_title, '')), ''), v_default_title),
    coalesce(
      nullif(trim(coalesce(p_notes, '')), ''),
      case when v_split_summary <> '' and jsonb_array_length(v_splits) > 1 then 'Owners: ' || v_split_summary else null end
    )
  )
  returning * into v_row;

  if p_tx_type in ('salary_payment', 'advance_taken') and v_source = 'owner' then
    for v_rec in
      select
        (el->>'owner_id')::uuid as owner_id,
        (el->>'amount_paisa')::bigint as amount_paisa
      from jsonb_array_elements(v_splits) as el
    loop
      insert into public.ledger_owner_txns (
        owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id, payment_source
      )
      values (
        v_rec.owner_id, 'direct_spend', v_rec.amount_paisa, v_date,
        'Salary Paid to ' || v_person_name, p_notes, 'ledger_staff_txn', v_row.id, 'owner_balance'
      );
    end loop;
  end if;

  return v_row;
end $$;

-- 8. Works Editing Before Completion, Completion Lock & Sufficiency Checks (#2, #5, #6)
create or replace function public.ul_update_work(
  p_work_id uuid,
  p_title text,
  p_client_name text default null,
  p_client_phone text default null,
  p_contract_amount_paisa bigint default 0,
  p_work_date date default null,
  p_due_date date default null,
  p_notes text default null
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
      contract_amount_paisa = coalesce(p_contract_amount_paisa, 0),
      work_date = coalesce(p_work_date, work_date),
      due_date = p_due_date,
      notes = p_notes
  where id = p_work_id
  returning * into v_row;

  return v_row;
end $$;

create or replace function public.ul_add_work_txn(
  p_idempotency_key uuid,
  p_work_id uuid,
  p_tx_type text,
  p_amount_paisa bigint,
  p_tx_date date default app.today_dhaka(),
  p_category text default null,
  p_title text default null,
  p_payment_source text default 'company_box',
  p_owner_id uuid default null,
  p_notes text default null
)
returns public.ledger_work_txns
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_existing public.ledger_work_txns;
  v_row public.ledger_work_txns;
  v_work public.ledger_works;
  v_source text;
  v_default_title text;
  v_avail bigint;
  v_owner_name text;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if p_amount_paisa <= 0 then raise exception 'Amount must be positive'; end if;

  select * into v_existing from public.ledger_work_txns where idempotency_key = p_idempotency_key;
  if found then return v_existing; end if;

  select * into v_work from public.ledger_works where id = p_work_id for update;
  if not found then raise exception 'Work not found'; end if;
  if v_work.status = 'completed' then
    raise exception 'WORK_COMPLETED: Completed work cannot be edited';
  end if;

  v_source := case
    when p_tx_type = 'client_payment' then 'company_box'
    when p_tx_type = 'previous_client_due' then 'ledger_only'
    else coalesce(p_payment_source, 'company_box')
  end;

  if v_source = 'owner' and p_owner_id is null then
    raise exception 'Select an Owner when paying from Owner balance';
  end if;

  if p_tx_type = 'work_expense' then
    if v_source = 'company_box' then
      perform pg_advisory_xact_lock(hashtext('sks_company_cash_box'));
      v_avail := app.get_company_box_balance_paisa();
      if v_avail < p_amount_paisa then
        raise exception 'INSUFFICIENT_BALANCE: Company Cash Box has % available, required %',
          app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
      end if;
    elsif v_source = 'owner' then
      select name into v_owner_name from public.ledger_owners where id = p_owner_id for update;
      if not found then raise exception 'Owner not found'; end if;
      v_avail := app.get_owner_balance_paisa(p_owner_id);
      if v_avail < p_amount_paisa then
        raise exception 'INSUFFICIENT_BALANCE: Owner % has % available, required %',
          v_owner_name, app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
      end if;
    end if;
  end if;

  v_default_title := case p_tx_type
    when 'work_expense' then 'Work Expense • ' || v_work.title
    when 'client_payment' then 'Client Payment • ' || v_work.title
    else 'Previous Receivable • ' || v_work.title
  end;

  insert into public.ledger_work_txns (
    idempotency_key, work_id, tx_type, amount_paisa, tx_date, category, title, payment_source, owner_id, notes
  )
  values (
    p_idempotency_key, p_work_id, p_tx_type, p_amount_paisa, coalesce(p_tx_date, app.today_dhaka()),
    nullif(trim(coalesce(p_category, '')), ''),
    coalesce(nullif(trim(coalesce(p_title, '')), ''), v_default_title),
    v_source, p_owner_id, p_notes
  )
  returning * into v_row;

  if p_tx_type = 'work_expense' and v_source = 'owner' then
    insert into public.ledger_owner_txns (
      owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id, payment_source
    )
    values (
      p_owner_id, 'direct_spend', p_amount_paisa, coalesce(p_tx_date, app.today_dhaka()),
      'Work Expense: ' || coalesce(nullif(trim(coalesce(p_title, '')), ''), v_work.title),
      p_notes, 'ledger_work_txn', v_row.id, 'owner_balance'
    );
  end if;

  return v_row;
end $$;

create or replace function public.ul_set_work_status(
  p_work_id uuid,
  p_status text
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
  if p_status not in ('active', 'completed') then raise exception 'Invalid status'; end if;

  select * into v_row from public.ledger_works where id = p_work_id for update;
  if not found then raise exception 'Work not found'; end if;
  if v_row.status = 'completed' then
    raise exception 'WORK_COMPLETED: Completed work is locked and cannot be modified';
  end if;

  update public.ledger_works set status = p_status where id = p_work_id returning * into v_row;
  return v_row;
end $$;

-- 9. Bills & Expenses Sufficiency Enforcement (#2)
create or replace function public.ul_add_bill_expense(
  p_idempotency_key uuid,
  p_sector text,
  p_category text,
  p_title text,
  p_amount_paisa bigint,
  p_tx_date date default app.today_dhaka(),
  p_is_paid boolean default true,
  p_payment_source text default 'company_box',
  p_owner_id uuid default null,
  p_notes text default null
)
returns public.ledger_bills_expenses
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_existing public.ledger_bills_expenses;
  v_row public.ledger_bills_expenses;
  v_source text;
  v_avail bigint;
  v_owner_name text;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if p_sector not in ('bill', 'expense') then raise exception 'Sector must be bill or expense'; end if;
  if coalesce(trim(p_title), '') = '' then raise exception 'Title is required'; end if;
  if p_amount_paisa <= 0 then raise exception 'Amount must be positive'; end if;

  select * into v_existing from public.ledger_bills_expenses where idempotency_key = p_idempotency_key;
  if found then return v_existing; end if;

  v_source := case when coalesce(p_is_paid, true) then coalesce(p_payment_source, 'company_box') else 'unpaid' end;
  if v_source = 'owner' and p_owner_id is null then
    raise exception 'Select an Owner when paying from Owner balance';
  end if;

  if coalesce(p_is_paid, true) then
    if v_source = 'company_box' then
      perform pg_advisory_xact_lock(hashtext('sks_company_cash_box'));
      v_avail := app.get_company_box_balance_paisa();
      if v_avail < p_amount_paisa then
        raise exception 'INSUFFICIENT_BALANCE: Company Cash Box has % available, required %',
          app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
      end if;
    elsif v_source = 'owner' then
      select name into v_owner_name from public.ledger_owners where id = p_owner_id for update;
      if not found then raise exception 'Owner not found'; end if;
      v_avail := app.get_owner_balance_paisa(p_owner_id);
      if v_avail < p_amount_paisa then
        raise exception 'INSUFFICIENT_BALANCE: Owner % has % available, required %',
          v_owner_name, app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
      end if;
    end if;
  end if;

  insert into public.ledger_bills_expenses (
    idempotency_key, sector, category, title, amount_paisa, tx_date, is_paid, paid_date, payment_source, owner_id, notes
  )
  values (
    p_idempotency_key, p_sector, coalesce(nullif(trim(coalesce(p_category, '')), ''), 'General'),
    trim(p_title), p_amount_paisa, coalesce(p_tx_date, app.today_dhaka()),
    coalesce(p_is_paid, true),
    case when coalesce(p_is_paid, true) then coalesce(p_tx_date, app.today_dhaka()) else null end,
    v_source, p_owner_id, p_notes
  )
  returning * into v_row;

  if coalesce(p_is_paid, true) and v_source = 'owner' then
    insert into public.ledger_owner_txns (
      owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id, payment_source
    )
    values (
      p_owner_id, 'direct_spend', p_amount_paisa, coalesce(p_tx_date, app.today_dhaka()),
      'Bill/Expense: ' || trim(p_title), p_notes, 'ledger_bill_expense', v_row.id, 'owner_balance'
    );
  end if;

  return v_row;
end $$;

create or replace function public.ul_mark_bill_paid(
  p_bill_id uuid,
  p_paid_date date default app.today_dhaka(),
  p_payment_source text default 'company_box',
  p_owner_id uuid default null
)
returns public.ledger_bills_expenses
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.ledger_bills_expenses;
  v_avail bigint;
  v_owner_name text;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if p_payment_source = 'owner' and p_owner_id is null then
    raise exception 'Select an Owner when paying from Owner balance';
  end if;

  select * into v_row from public.ledger_bills_expenses where id = p_bill_id and is_paid = false for update;
  if not found then raise exception 'Unpaid bill not found'; end if;

  if p_payment_source = 'company_box' then
    perform pg_advisory_xact_lock(hashtext('sks_company_cash_box'));
    v_avail := app.get_company_box_balance_paisa();
    if v_avail < v_row.amount_paisa then
      raise exception 'INSUFFICIENT_BALANCE: Company Cash Box has % available, required %',
        app.format_bdt_plain(v_avail), app.format_bdt_plain(v_row.amount_paisa);
    end if;
  elsif p_payment_source = 'owner' then
    select name into v_owner_name from public.ledger_owners where id = p_owner_id for update;
    if not found then raise exception 'Owner not found'; end if;
    v_avail := app.get_owner_balance_paisa(p_owner_id);
    if v_avail < v_row.amount_paisa then
      raise exception 'INSUFFICIENT_BALANCE: Owner % has % available, required %',
        v_owner_name, app.format_bdt_plain(v_avail), app.format_bdt_plain(v_row.amount_paisa);
    end if;
  end if;

  update public.ledger_bills_expenses
  set is_paid = true,
      paid_date = coalesce(p_paid_date, app.today_dhaka()),
      payment_source = coalesce(p_payment_source, 'company_box'),
      owner_id = p_owner_id
  where id = p_bill_id
  returning * into v_row;

  if p_payment_source = 'owner' then
    insert into public.ledger_owner_txns (
      owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id, payment_source
    )
    values (
      p_owner_id, 'direct_spend', v_row.amount_paisa, coalesce(p_paid_date, app.today_dhaka()),
      'Paid Bill: ' || v_row.title, v_row.notes, 'ledger_bill_expense', v_row.id, 'owner_balance'
    );
  end if;

  return v_row;
end $$;

-- 10. Google Authenticator Protected Delete RPC (#8)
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
begin
  perform app.verify_fresh_totp_for_delete();

  if p_entity_type not in ('owner_txn', 'staff_txn', 'work_txn', 'bill_expense') then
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

-- 11. Reliable 1st-of-Month Payroll Accrual (pg_cron + Auto-Catchup on Launch) (#12)
drop function if exists app.run_unified_monthly_payroll(date);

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
      and s.monthly_salary_paisa > 0
      and s.join_date <= v_cutoff
    on conflict (person_id, salary_month) where tx_type = 'monthly_salary' do nothing
    returning id
  )
  select count(*)::integer into v_cnt from inserted;

  return coalesce(v_cnt, 0);
end $$;

-- Keep zero-arg/1-arg compatibility helper
create or replace function app.run_scheduled_monthly_payroll_on_first()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_legacy integer := 0;
  v_unified integer := 0;
  v_today date := app.today_dhaka();
  v_month date := date_trunc('month', v_today)::date;
begin
  if extract(day from v_today)::integer = 1 then
    v_legacy := app.run_scheduled_monthly_payroll(v_month, true);
    v_unified := app.run_unified_monthly_payroll(v_month, false);
    return v_legacy + v_unified;
  end if;
  return 0;
end $$;

create or replace function public.ul_ensure_current_month_payroll()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_today date := app.today_dhaka();
  v_month date := date_trunc('month', v_today)::date;
  v_is_first boolean := extract(day from v_today)::integer = 1;
  v_cnt integer;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  -- On the 1st: accrue all active staff/managers; on days 2..31: catch up only staff who joined on or before the 1st
  v_cnt := app.run_unified_monthly_payroll(v_month, not v_is_first);
  return jsonb_build_object(
    'payroll_month', v_month,
    'accrued_count', v_cnt,
    'is_first_day', v_is_first
  );
end $$;

create or replace function public.sync_unified_monthly_payroll(
  p_month date default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_month date := date_trunc('month', coalesce(p_month, app.today_dhaka()))::date;
  v_cnt integer;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  v_cnt := app.run_unified_monthly_payroll(v_month, false);
  return jsonb_build_object(
    'payroll_month', v_month,
    'accrued_count', v_cnt
  );
end $$;

-- 12. Comprehensive Monthly Audit Report RPC (#10)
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

  -- Cash box opening before v_start
  select (
    coalesce((select sum(amount_paisa) from public.ledger_work_txns where tx_type = 'client_payment' and tx_date < v_start), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_work_txns where tx_type = 'work_expense' and payment_source = 'company_box' and tx_date < v_start), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_staff_txns where tx_type in ('salary_payment', 'advance_taken') and payment_source = 'company_box' and tx_date < v_start), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_bills_expenses where is_paid = true and payment_source = 'company_box' and tx_date < v_start), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_owner_txns where tx_type = 'withdraw' and payment_source = 'company_box' and tx_date < v_start), 0)
  )::bigint into v_opening_cash;

  -- Cash movements inside [v_start, v_end]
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

  -- Works dated inside this month (with total ledger breakdown for those works)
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

  -- Bills & Company Expenses in this month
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

  -- Workforce Payroll summary for this month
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
    where s.is_active = true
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

  -- Owners Monthly Activity & Closing Balance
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

-- 13. Security Grants & Revokes
revoke execute on function app.tg_lock_completed_work() from public, anon, authenticated;
revoke execute on function app.get_owner_balance_paisa(uuid) from public, anon, authenticated;
revoke execute on function app.get_company_box_balance_paisa() from public, anon, authenticated;
revoke execute on function app.verify_fresh_totp_for_delete() from public, anon, authenticated;
revoke execute on function app.run_unified_monthly_payroll(date, boolean) from public, anon, authenticated;
revoke execute on function app.run_scheduled_monthly_payroll_on_first() from public, anon, authenticated;

revoke all on function public.ul_add_owner_txn(uuid, uuid, text, bigint, date, text, text, text) from public, anon;
grant execute on function public.ul_add_owner_txn(uuid, uuid, text, bigint, date, text, text, text) to authenticated;

revoke all on function public.ul_transfer_between_owners(uuid, uuid, uuid, bigint, date, text) from public, anon;
grant execute on function public.ul_transfer_between_owners(uuid, uuid, uuid, bigint, date, text) to authenticated;

revoke all on function public.ul_add_staff_txn(uuid, uuid, text, bigint, date, text, uuid, text, text, jsonb) from public, anon;
grant execute on function public.ul_add_staff_txn(uuid, uuid, text, bigint, date, text, uuid, text, text, jsonb) to authenticated;

revoke all on function public.ul_update_work(uuid, text, text, text, bigint, date, date, text) from public, anon;
grant execute on function public.ul_update_work(uuid, text, text, text, bigint, date, date, text) to authenticated;

revoke all on function public.ul_add_work_txn(uuid, uuid, text, bigint, date, text, text, text, uuid, text) from public, anon;
grant execute on function public.ul_add_work_txn(uuid, uuid, text, bigint, date, text, text, text, uuid, text) to authenticated;

revoke all on function public.ul_set_work_status(uuid, text) from public, anon;
grant execute on function public.ul_set_work_status(uuid, text) to authenticated;

revoke all on function public.ul_add_bill_expense(uuid, text, text, text, bigint, date, boolean, text, uuid, text) from public, anon;
grant execute on function public.ul_add_bill_expense(uuid, text, text, text, bigint, date, boolean, text, uuid, text) to authenticated;

revoke all on function public.ul_mark_bill_paid(uuid, date, text, uuid) from public, anon;
grant execute on function public.ul_mark_bill_paid(uuid, date, text, uuid) to authenticated;

revoke all on function public.ul_delete_ledger_entry(text, uuid) from public, anon;
grant execute on function public.ul_delete_ledger_entry(text, uuid) to authenticated;

revoke all on function public.ul_ensure_current_month_payroll() from public, anon;
grant execute on function public.ul_ensure_current_month_payroll() to authenticated;

revoke all on function public.sync_unified_monthly_payroll(date) from public, anon;
grant execute on function public.sync_unified_monthly_payroll(date) to authenticated;

revoke all on function public.ul_get_monthly_audit(date) from public, anon;
grant execute on function public.ul_get_monthly_audit(date) to authenticated;
