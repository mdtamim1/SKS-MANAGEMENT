-- =============================================================================
-- SKS MANAGEMENT — Unified Single-Operator Accounting, TallyKhata Khatas &
-- 1st-of-Month Auto Payroll
-- =============================================================================

-- 1. Unified single-operator security helper + updated device session registration
create or replace function app.is_unified_operator()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select app.session_ok()
    and app.current_role() in ('super_admin', 'owner');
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

-- 2. Unified Accounting Tables (Start clean & empty; added via + in app UI)
create table public.ledger_owners (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  phone text,
  notes text,
  opening_balance_paisa bigint not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.ledger_owner_txns (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.ledger_owners(id) on delete cascade,
  tx_type text not null check (tx_type in (
    'deposit',
    'withdraw',
    'previous_receivable',
    'previous_payable',
    'direct_spend'
  )),
  amount_paisa bigint not null check (amount_paisa > 0),
  tx_date date not null default app.today_dhaka(),
  title text not null,
  notes text,
  ref_entity_type text,
  ref_entity_id uuid,
  idempotency_key uuid unique,
  created_at timestamptz not null default now()
);

create index ledger_owner_txns_owner_date_idx
  on public.ledger_owner_txns (owner_id, tx_date desc, created_at desc);

create table public.ledger_staff (
  id uuid primary key default gen_random_uuid(),
  role_type text not null check (role_type in ('manager', 'staff')),
  full_name text not null,
  phone text,
  designation text,
  monthly_salary_paisa bigint not null default 0 check (monthly_salary_paisa >= 0),
  join_date date not null default app.today_dhaka(),
  notes text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create index ledger_staff_role_active_idx
  on public.ledger_staff (role_type, is_active, created_at desc);

create table public.ledger_staff_txns (
  id uuid primary key default gen_random_uuid(),
  person_id uuid not null references public.ledger_staff(id) on delete cascade,
  tx_type text not null check (tx_type in (
    'monthly_salary',
    'salary_payment',
    'previous_due',
    'advance_taken'
  )),
  amount_paisa bigint not null check (amount_paisa > 0),
  tx_date date not null default app.today_dhaka(),
  salary_month date,
  payment_source text not null default 'ledger_only' check (payment_source in ('company_box', 'owner', 'ledger_only')),
  owner_id uuid references public.ledger_owners(id) on delete set null,
  title text not null,
  notes text,
  idempotency_key uuid unique,
  created_at timestamptz not null default now()
);

create unique index ledger_staff_monthly_uniq
  on public.ledger_staff_txns (person_id, salary_month)
  where tx_type = 'monthly_salary';

create index ledger_staff_txns_person_date_idx
  on public.ledger_staff_txns (person_id, tx_date desc, created_at desc);

create table public.ledger_works (
  id uuid primary key default gen_random_uuid(),
  work_code text not null unique,
  title text not null,
  client_name text,
  client_phone text,
  contract_amount_paisa bigint not null default 0 check (contract_amount_paisa >= 0),
  opening_due_paisa bigint not null default 0,
  work_date date not null default app.today_dhaka(),
  due_date date,
  status text not null default 'active' check (status in ('active', 'completed')),
  notes text,
  created_at timestamptz not null default now()
);

create index ledger_works_date_idx on public.ledger_works (work_date desc, created_at desc);

create table public.ledger_work_txns (
  id uuid primary key default gen_random_uuid(),
  work_id uuid not null references public.ledger_works(id) on delete cascade,
  tx_type text not null check (tx_type in ('work_expense', 'client_payment', 'previous_client_due')),
  amount_paisa bigint not null check (amount_paisa > 0),
  tx_date date not null default app.today_dhaka(),
  category text,
  title text not null,
  payment_source text not null default 'company_box' check (payment_source in ('company_box', 'owner', 'ledger_only')),
  owner_id uuid references public.ledger_owners(id) on delete set null,
  notes text,
  idempotency_key uuid unique,
  created_at timestamptz not null default now()
);

create index ledger_work_txns_work_date_idx
  on public.ledger_work_txns (work_id, tx_date desc, created_at desc);

create table public.ledger_bills_expenses (
  id uuid primary key default gen_random_uuid(),
  sector text not null check (sector in ('bill', 'expense')),
  category text not null,
  title text not null,
  amount_paisa bigint not null check (amount_paisa > 0),
  tx_date date not null default app.today_dhaka(),
  is_paid boolean not null default true,
  paid_date date,
  payment_source text not null default 'company_box' check (payment_source in ('company_box', 'owner', 'unpaid')),
  owner_id uuid references public.ledger_owners(id) on delete set null,
  notes text,
  idempotency_key uuid unique,
  created_at timestamptz not null default now()
);

create index ledger_bills_expenses_sector_date_idx
  on public.ledger_bills_expenses (sector, tx_date desc, created_at desc);

-- 3. Strict Row-Level Security (Operator only; ZERO anon access)
alter table public.ledger_owners enable row level security;
alter table public.ledger_owner_txns enable row level security;
alter table public.ledger_staff enable row level security;
alter table public.ledger_staff_txns enable row level security;
alter table public.ledger_works enable row level security;
alter table public.ledger_work_txns enable row level security;
alter table public.ledger_bills_expenses enable row level security;

revoke all on public.ledger_owners, public.ledger_owner_txns, public.ledger_staff, public.ledger_staff_txns, public.ledger_works, public.ledger_work_txns, public.ledger_bills_expenses from public, anon;
grant select, insert, update, delete on public.ledger_owners, public.ledger_owner_txns, public.ledger_staff, public.ledger_staff_txns, public.ledger_works, public.ledger_work_txns, public.ledger_bills_expenses to authenticated;

create policy ledger_owners_op_all on public.ledger_owners
  for all to authenticated
  using (app.is_unified_operator())
  with check (app.is_unified_operator());

create policy ledger_owner_txns_op_all on public.ledger_owner_txns
  for all to authenticated
  using (app.is_unified_operator())
  with check (app.is_unified_operator());

create policy ledger_staff_op_all on public.ledger_staff
  for all to authenticated
  using (app.is_unified_operator())
  with check (app.is_unified_operator());

create policy ledger_staff_txns_op_all on public.ledger_staff_txns
  for all to authenticated
  using (app.is_unified_operator())
  with check (app.is_unified_operator());

create policy ledger_works_op_all on public.ledger_works
  for all to authenticated
  using (app.is_unified_operator())
  with check (app.is_unified_operator());

create policy ledger_work_txns_op_all on public.ledger_work_txns
  for all to authenticated
  using (app.is_unified_operator())
  with check (app.is_unified_operator());

create policy ledger_bills_expenses_op_all on public.ledger_bills_expenses
  for all to authenticated
  using (app.is_unified_operator())
  with check (app.is_unified_operator());

-- 4. Summary & Analytics Views (security_invoker = true)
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
  coalesce(sum(case when t.tx_type in ('withdraw', 'direct_spend') then t.amount_paisa else 0 end), 0)::bigint as total_withdrawn_paisa,
  (
    o.opening_balance_paisa
    + coalesce(sum(case when t.tx_type = 'previous_receivable' then t.amount_paisa else 0 end), 0)
    - coalesce(sum(case when t.tx_type = 'previous_payable' then t.amount_paisa else 0 end), 0)
  )::bigint as previous_net_paisa,
  (
    o.opening_balance_paisa
    + coalesce(sum(case when t.tx_type in ('deposit', 'previous_receivable') then t.amount_paisa else 0 end), 0)
    - coalesce(sum(case when t.tx_type in ('withdraw', 'previous_payable', 'direct_spend') then t.amount_paisa else 0 end), 0)
  )::bigint as current_balance_paisa
from public.ledger_owners o
left join public.ledger_owner_txns t on t.owner_id = o.id
group by o.id;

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
  max(case when t.tx_type = 'salary_payment' then t.tx_date else null end) as last_paid_date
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
  )::bigint as net_profit_paisa
from public.ledger_works w
left join public.ledger_work_txns t on t.work_id = w.id
group by w.id;

create or replace view public.v_company_box_dashboard
with (security_invoker = true) as
with
owner_cash as (
  select
    coalesce(sum(case when tx_type = 'deposit' then amount_paisa else 0 end), 0)::bigint as deposits_in,
    coalesce(sum(case when tx_type = 'withdraw' then amount_paisa else 0 end), 0)::bigint as withdrawals_out,
    coalesce(sum(case when tx_type = 'deposit' and tx_date >= app.today_dhaka() - 6 then amount_paisa else 0 end), 0)::bigint as deposits_7d,
    coalesce(sum(case when tx_type = 'deposit' and tx_date >= app.today_dhaka() - 29 then amount_paisa else 0 end), 0)::bigint as deposits_30d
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
  (oc.deposits_in + wcm.collected_in)::bigint as total_cash_in_paisa,
  (oc.withdrawals_out + wcm.box_work_exp_out + scm.box_staff_out + bt.box_bills_out)::bigint as total_cash_out_paisa,
  ((oc.deposits_in + wcm.collected_in) - (oc.withdrawals_out + wcm.box_work_exp_out + scm.box_staff_out + bt.box_bills_out))::bigint as company_cash_balance_paisa,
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
  oc.deposits_7d as deposit_7d_paisa,
  wcm.income_30d as income_30d_paisa,
  (wcm.work_exp_30d + scm.staff_out_30d + bt.bills_30d)::bigint as expense_30d_paisa,
  oc.deposits_30d as deposit_30d_paisa
from owner_cash oc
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
  )::bigint as expense_paisa,
  coalesce((
    select sum(amount_paisa)
    from public.ledger_owner_txns ot
    where ot.tx_type = 'deposit' and ot.tx_date = d.day_date
  ), 0)::bigint as deposit_paisa
from days d
order by d.day_date asc;

revoke all on public.v_owner_ledger_summary, public.v_staff_ledger_summary, public.v_works_ledger_summary, public.v_company_box_dashboard, public.v_daily_cashflow_30d from public, anon;
grant select on public.v_owner_ledger_summary, public.v_staff_ledger_summary, public.v_works_ledger_summary, public.v_company_box_dashboard, public.v_daily_cashflow_30d to authenticated;

-- 5. Operator RPCs
create or replace function public.ul_create_owner(
  p_name text,
  p_phone text default null,
  p_opening_balance_paisa bigint default 0,
  p_notes text default null
)
returns public.ledger_owners
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.ledger_owners;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Owner name is required'; end if;

  insert into public.ledger_owners (name, phone, opening_balance_paisa, notes)
  values (trim(p_name), nullif(trim(coalesce(p_phone, '')), ''), coalesce(p_opening_balance_paisa, 0), p_notes)
  returning * into v_row;

  return v_row;
end $$;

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
    when 'previous_receivable' then 'Previous Receivable (পূর্বের পাওনা)'
    when 'previous_payable' then 'Previous Payable (পূর্বের দেনা)'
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
      'ledger_only', 'Previous Due (পূর্বের পাওনা)', p_notes
    );
  elsif coalesce(p_opening_due_paisa, 0) < 0 then
    insert into public.ledger_staff_txns (
      person_id, tx_type, amount_paisa, tx_date, payment_source, title, notes
    )
    values (
      v_row.id, 'advance_taken', abs(p_opening_due_paisa), coalesce(p_join_date, app.today_dhaka()),
      'ledger_only', 'Previous Advance (পূর্বের দেনা)', p_notes
    );
  end if;

  return v_row;
end $$;

create or replace function public.ul_update_staff_rate(
  p_person_id uuid,
  p_monthly_salary_paisa bigint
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
  if p_monthly_salary_paisa < 0 then raise exception 'Salary cannot be negative'; end if;

  update public.ledger_staff
  set monthly_salary_paisa = p_monthly_salary_paisa
  where id = p_person_id
  returning * into v_row;

  if not found then raise exception 'Person not found'; end if;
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
    when 'previous_due' then 'Previous Due (পূর্বের পাওনা) • ' || v_person_name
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
  p_initial_owner_id uuid default null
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
  v_work_title text;
  v_source text;
  v_default_title text;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if p_amount_paisa <= 0 then raise exception 'Amount must be positive'; end if;

  select * into v_existing from public.ledger_work_txns where idempotency_key = p_idempotency_key;
  if found then return v_existing; end if;

  select title into v_work_title from public.ledger_works where id = p_work_id;
  if not found then raise exception 'Work not found'; end if;

  v_source := case
    when p_tx_type = 'client_payment' then 'company_box'
    when p_tx_type = 'previous_client_due' then 'ledger_only'
    else coalesce(p_payment_source, 'company_box')
  end;

  if v_source = 'owner' and p_owner_id is null then
    raise exception 'Select an Owner when paying from Owner balance';
  end if;

  v_default_title := case p_tx_type
    when 'work_expense' then 'Work Expense • ' || v_work_title
    when 'client_payment' then 'Client Payment • ' || v_work_title
    else 'Previous Receivable • ' || v_work_title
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
      owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id
    )
    values (
      p_owner_id, 'direct_spend', p_amount_paisa, coalesce(p_tx_date, app.today_dhaka()),
      'Work Expense: ' || coalesce(nullif(trim(coalesce(p_title, '')), ''), v_work_title),
      p_notes, 'ledger_work_txn', v_row.id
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

  update public.ledger_works set status = p_status where id = p_work_id returning * into v_row;
  if not found then raise exception 'Work not found'; end if;
  return v_row;
end $$;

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
      owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id
    )
    values (
      p_owner_id, 'direct_spend', p_amount_paisa, coalesce(p_tx_date, app.today_dhaka()),
      'Bill/Expense: ' || trim(p_title), p_notes, 'ledger_bill_expense', v_row.id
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
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if p_payment_source = 'owner' and p_owner_id is null then
    raise exception 'Select an Owner when paying from Owner balance';
  end if;

  update public.ledger_bills_expenses
  set is_paid = true,
      paid_date = coalesce(p_paid_date, app.today_dhaka()),
      payment_source = coalesce(p_payment_source, 'company_box'),
      owner_id = p_owner_id
  where id = p_bill_id
    and is_paid = false
  returning * into v_row;

  if not found then raise exception 'Unpaid bill not found'; end if;

  if p_payment_source = 'owner' then
    insert into public.ledger_owner_txns (
      owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id
    )
    values (
      p_owner_id, 'direct_spend', v_row.amount_paisa, coalesce(p_paid_date, app.today_dhaka()),
      'Paid Bill: ' || v_row.title, v_row.notes, 'ledger_bill_expense', v_row.id
    );
  end if;

  return v_row;
end $$;

-- 6. Automated 1st-of-Month Unified Payroll (Manager + Staff)
create or replace function app.run_unified_monthly_payroll(
  p_month date default date_trunc('month', app.today_dhaka())::date
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_month date := date_trunc('month', coalesce(p_month, app.today_dhaka()))::date;
  v_month_end date := (date_trunc('month', coalesce(p_month, app.today_dhaka())) + interval '1 month' - interval '1 day')::date;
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
      and s.join_date <= v_month_end
    on conflict (person_id, salary_month) where tx_type = 'monthly_salary' do nothing
    returning id
  )
  select count(*)::integer into v_cnt from inserted;

  return coalesce(v_cnt, 0);
end $$;

create or replace function app.run_scheduled_monthly_payroll_on_first()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_legacy integer := 0;
  v_unified integer := 0;
begin
  if extract(day from app.today_dhaka())::integer = 1 then
    v_legacy := app.run_scheduled_monthly_payroll(date_trunc('month', app.today_dhaka())::date, true);
    v_unified := app.run_unified_monthly_payroll(date_trunc('month', app.today_dhaka())::date);
    return v_legacy + v_unified;
  end if;
  return 0;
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
  v_cnt := app.run_unified_monthly_payroll(v_month);
  return jsonb_build_object(
    'payroll_month', v_month,
    'accrued_count', v_cnt
  );
end $$;

revoke execute on all functions in schema app from public, anon;
grant execute on function app.run_unified_monthly_payroll(date) to authenticated;

revoke all on function public.ul_create_owner(text, text, bigint, text) from public, anon;
revoke all on function public.ul_add_owner_txn(uuid, uuid, text, bigint, date, text, text) from public, anon;
revoke all on function public.ul_create_staff(text, text, text, text, bigint, date, bigint, text) from public, anon;
revoke all on function public.ul_update_staff_rate(uuid, bigint) from public, anon;
revoke all on function public.ul_add_staff_txn(uuid, uuid, text, bigint, date, text, uuid, text, text) from public, anon;
revoke all on function public.ul_create_work(text, text, text, bigint, bigint, date, date, text, bigint, text, text, uuid) from public, anon;
revoke all on function public.ul_add_work_txn(uuid, uuid, text, bigint, date, text, text, text, uuid, text) from public, anon;
revoke all on function public.ul_set_work_status(uuid, text) from public, anon;
revoke all on function public.ul_add_bill_expense(uuid, text, text, text, bigint, date, boolean, text, uuid, text) from public, anon;
revoke all on function public.ul_mark_bill_paid(uuid, date, text, uuid) from public, anon;
revoke all on function public.sync_unified_monthly_payroll(date) from public, anon;

grant execute on function public.ul_create_owner(text, text, bigint, text) to authenticated;
grant execute on function public.ul_add_owner_txn(uuid, uuid, text, bigint, date, text, text) to authenticated;
grant execute on function public.ul_create_staff(text, text, text, text, bigint, date, bigint, text) to authenticated;
grant execute on function public.ul_update_staff_rate(uuid, bigint) to authenticated;
grant execute on function public.ul_add_staff_txn(uuid, uuid, text, bigint, date, text, uuid, text, text) to authenticated;
grant execute on function public.ul_create_work(text, text, text, bigint, bigint, date, date, text, bigint, text, text, uuid) to authenticated;
grant execute on function public.ul_add_work_txn(uuid, uuid, text, bigint, date, text, text, text, uuid, text) to authenticated;
grant execute on function public.ul_set_work_status(uuid, text) to authenticated;
grant execute on function public.ul_add_bill_expense(uuid, text, text, text, bigint, date, boolean, text, uuid, text) to authenticated;
grant execute on function public.ul_mark_bill_paid(uuid, date, text, uuid) to authenticated;
grant execute on function public.sync_unified_monthly_payroll(date) to authenticated;

-- 7. Realtime Publication
do $$
declare
  v_tbl text;
begin
  foreach v_tbl in array array[
    'ledger_owners',
    'ledger_owner_txns',
    'ledger_staff',
    'ledger_staff_txns',
    'ledger_works',
    'ledger_work_txns',
    'ledger_bills_expenses'
  ]
  loop
    begin
      execute format('alter publication supabase_realtime add table public.%I', v_tbl);
    exception
      when duplicate_object then null;
    end;
  end loop;
end $$;
