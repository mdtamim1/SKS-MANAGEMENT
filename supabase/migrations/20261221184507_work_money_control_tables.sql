-- =============================================================================
-- SKS MANAGEMENT — Migration 2: Work, Ledger, Control & Notification Tables
-- =============================================================================

-- 1. Control Tables (needed early for triggers)
create table public.period_locks (
  period_month date primary key check (period_month = date_trunc('month', period_month)::date),
  is_locked boolean not null default true,
  locked_by uuid references public.profiles(id),
  locked_at timestamptz not null default now(),
  unlocked_by uuid references public.profiles(id),
  unlocked_at timestamptz,
  reason text
);

create index period_locks_locked_by_idx on public.period_locks (locked_by);
create index period_locks_unlocked_by_idx on public.period_locks (unlocked_by);

create table public.approval_thresholds (
  id uuid primary key default gen_random_uuid(),
  entity_type text not null unique check (entity_type in ('expense', 'payout', 'drawing', 'advance', 'job_bill')),
  threshold_paisa bigint not null check (threshold_paisa >= 0),
  updated_by uuid references public.profiles(id),
  updated_at timestamptz not null default now()
);

create index approval_thresholds_updated_by_idx on public.approval_thresholds (updated_by);

create table public.expense_sectors (
  id uuid primary key default gen_random_uuid(),
  name_en text not null unique,
  name_bn text not null,
  is_active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

-- 2. Work Tables
create table public.clients (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  phone text,
  email text,
  company text,
  address text,
  notes text,
  is_active boolean not null default true,
  created_by_id uuid references public.profiles(id),
  created_by_name text not null default 'System',
  created_by_role text not null default 'super_admin',
  last_edited_by_id uuid references public.profiles(id),
  last_edited_by_name text not null default 'System',
  last_edited_by_role text not null default 'super_admin',
  last_edited_at timestamptz not null default now(),
  version integer not null default 1,
  created_at timestamptz not null default now()
);

create index clients_created_by_idx on public.clients (created_by_id);
create index clients_last_edited_by_idx on public.clients (last_edited_by_id);

create table public.jobs (
  id uuid primary key default gen_random_uuid(),
  job_code text not null unique,
  title text not null,
  client_id uuid references public.clients(id),
  work_date date not null,
  due_date date,
  work_method text,
  notes text,
  agreed_revenue_paisa bigint not null check (agreed_revenue_paisa >= 0),
  collected_paisa bigint not null default 0 check (collected_paisa >= 0),
  written_off_paisa bigint not null default 0 check (written_off_paisa >= 0),
  client_credit_paisa bigint not null default 0 check (client_credit_paisa >= 0),
  status text not null default 'active' check (status in ('active', 'settled', 'voided')),
  is_locked boolean not null default false,
  locked_at timestamptz,
  locked_by uuid references public.profiles(id),
  equity_share_set_id uuid references public.equity_share_sets(id),
  adjustment_of_id uuid references public.jobs(id),
  created_by_id uuid references public.profiles(id),
  created_by_name text not null default 'System',
  created_by_role text not null default 'super_admin',
  last_edited_by_id uuid references public.profiles(id),
  last_edited_by_name text not null default 'System',
  last_edited_by_role text not null default 'super_admin',
  last_edited_at timestamptz not null default now(),
  version integer not null default 1,
  created_at timestamptz not null default now()
);

create index jobs_client_idx on public.jobs (client_id);
create index jobs_work_date_idx on public.jobs (work_date desc);
create index jobs_created_by_idx on public.jobs (created_by_id);
create index jobs_last_edited_by_idx on public.jobs (last_edited_by_id);
create index jobs_locked_by_idx on public.jobs (locked_by);
create index jobs_equity_set_idx on public.jobs (equity_share_set_id);
create index jobs_adjustment_of_idx on public.jobs (adjustment_of_id);
create index jobs_status_idx on public.jobs (status);

create table public.job_collections (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs(id),
  wallet_id uuid not null references public.wallets(id),
  amount_paisa bigint not null check (amount_paisa > 0),
  collection_date date not null,
  reference_no text,
  notes text,
  status text not null default 'posted' check (status in ('posted', 'reversed')),
  reversal_of_id uuid references public.job_collections(id),
  created_by_id uuid references public.profiles(id),
  created_by_name text not null default 'System',
  created_by_role text not null default 'super_admin',
  last_edited_by_id uuid references public.profiles(id),
  last_edited_by_name text not null default 'System',
  last_edited_by_role text not null default 'super_admin',
  last_edited_at timestamptz not null default now(),
  version integer not null default 1,
  created_at timestamptz not null default now()
);

create index job_collections_job_idx on public.job_collections (job_id);
create index job_collections_wallet_idx on public.job_collections (wallet_id);
create index job_collections_date_idx on public.job_collections (collection_date desc);
create index job_collections_created_by_idx on public.job_collections (created_by_id);
create index job_collections_last_edited_by_idx on public.job_collections (last_edited_by_id);
create index job_collections_reversal_idx on public.job_collections (reversal_of_id);

create table public.job_bills (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs(id),
  person_id uuid not null references public.profiles(id),
  description text not null,
  amount_paisa bigint not null check (amount_paisa > 0),
  bill_date date not null,
  status text not null default 'approved' check (status in ('pending_approval', 'approved', 'rejected', 'voided')),
  notes text,
  reversal_of_id uuid references public.job_bills(id),
  created_by_id uuid references public.profiles(id),
  created_by_name text not null default 'System',
  created_by_role text not null default 'super_admin',
  last_edited_by_id uuid references public.profiles(id),
  last_edited_by_name text not null default 'System',
  last_edited_by_role text not null default 'super_admin',
  last_edited_at timestamptz not null default now(),
  version integer not null default 1,
  created_at timestamptz not null default now()
);

create index job_bills_job_idx on public.job_bills (job_id);
create index job_bills_person_idx on public.job_bills (person_id);
create index job_bills_status_idx on public.job_bills (status);
create index job_bills_created_by_idx on public.job_bills (created_by_id);
create index job_bills_last_edited_by_idx on public.job_bills (last_edited_by_id);
create index job_bills_reversal_idx on public.job_bills (reversal_of_id);

create table public.expenses (
  id uuid primary key default gen_random_uuid(),
  voucher_no text not null unique,
  title text not null,
  job_id uuid references public.jobs(id),
  sector_id uuid not null references public.expense_sectors(id),
  vendor_name text,
  expense_date date not null,
  treatment text not null check (treatment in ('operating', 'shared_investment')),
  amount_paisa bigint not null check (amount_paisa > 0),
  voucher_photo_path text,
  notes text,
  status text not null default 'posted' check (status in ('pending_approval', 'posted', 'rejected', 'voided')),
  is_locked boolean not null default false,
  equity_share_set_id uuid references public.equity_share_sets(id),
  reversal_of_id uuid references public.expenses(id),
  created_by_id uuid references public.profiles(id),
  created_by_name text not null default 'System',
  created_by_role text not null default 'super_admin',
  last_edited_by_id uuid references public.profiles(id),
  last_edited_by_name text not null default 'System',
  last_edited_by_role text not null default 'super_admin',
  last_edited_at timestamptz not null default now(),
  version integer not null default 1,
  created_at timestamptz not null default now()
);

create index expenses_job_idx on public.expenses (job_id);
create index expenses_sector_idx on public.expenses (sector_id);
create index expenses_date_idx on public.expenses (expense_date desc);
create index expenses_status_idx on public.expenses (status);
create index expenses_treatment_idx on public.expenses (treatment);
create index expenses_created_by_idx on public.expenses (created_by_id);
create index expenses_last_edited_by_idx on public.expenses (last_edited_by_id);
create index expenses_equity_set_idx on public.expenses (equity_share_set_id);
create index expenses_reversal_idx on public.expenses (reversal_of_id);

create table public.expense_funders (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid not null references public.expenses(id) on delete cascade,
  funder_type text not null check (funder_type in ('wallet', 'owner_out_of_pocket')),
  wallet_id uuid references public.wallets(id),
  owner_id uuid references public.profiles(id),
  amount_paisa bigint not null check (amount_paisa > 0),
  check (
    (funder_type = 'wallet' and wallet_id is not null and owner_id is null) or
    (funder_type = 'owner_out_of_pocket' and owner_id is not null and wallet_id is null)
  )
);

create index expense_funders_expense_idx on public.expense_funders (expense_id);
create index expense_funders_wallet_idx on public.expense_funders (wallet_id);
create index expense_funders_owner_idx on public.expense_funders (owner_id);

create table public.expense_splits (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid not null references public.expenses(id) on delete cascade,
  owner_id uuid not null references public.profiles(id),
  basis_points integer not null check (basis_points > 0 and basis_points <= 10000),
  share_paisa bigint not null check (share_paisa >= 0),
  sort_order integer not null check (sort_order >= 0),
  unique (expense_id, owner_id)
);

create index expense_splits_expense_idx on public.expense_splits (expense_id);
create index expense_splits_owner_idx on public.expense_splits (owner_id);

-- 3. Money & Append-Only Ledger Tables
create table public.wallet_entries (
  id uuid primary key default gen_random_uuid(),
  wallet_id uuid not null references public.wallets(id),
  entry_date date not null,
  direction text not null check (direction in ('in', 'out')),
  amount_paisa bigint not null check (amount_paisa > 0),
  source_type text not null check (source_type in (
    'job_collection', 'expense', 'payout', 'advance',
    'owner_drawing', 'owner_deposit', 'owner_reimbursement',
    'transfer', 'opening', 'reversal'
  )),
  source_id uuid not null,
  description text not null,
  created_by_id uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create index wallet_entries_wallet_date_idx on public.wallet_entries (wallet_id, entry_date desc);
create index wallet_entries_source_idx on public.wallet_entries (source_type, source_id);
create index wallet_entries_created_by_idx on public.wallet_entries (created_by_id);

create table public.payroll_accruals (
  id uuid primary key default gen_random_uuid(),
  person_id uuid not null references public.profiles(id),
  payroll_month date not null check (payroll_month = date_trunc('month', payroll_month)::date),
  base_rate_paisa bigint not null check (base_rate_paisa >= 0),
  calendar_days_in_month integer not null check (calendar_days_in_month between 28 and 31),
  worked_days integer not null check (worked_days >= 0 and worked_days <= calendar_days_in_month),
  prorated_salary_paisa bigint not null check (prorated_salary_paisa >= 0),
  bonus_paisa bigint not null default 0 check (bonus_paisa >= 0),
  manual_adjustment_paisa bigint not null default 0,
  gross_accrued_paisa bigint not null check (gross_accrued_paisa >= 0),
  status text not null default 'posted' check (status in ('posted', 'reversed')),
  notes text,
  reversal_of_id uuid references public.payroll_accruals(id),
  created_by_id uuid references public.profiles(id),
  created_by_name text not null default 'System',
  created_by_role text not null default 'super_admin',
  last_edited_by_id uuid references public.profiles(id),
  last_edited_by_name text not null default 'System',
  last_edited_by_role text not null default 'super_admin',
  last_edited_at timestamptz not null default now(),
  version integer not null default 1,
  created_at timestamptz not null default now()
);

create unique index payroll_accruals_one_per_month
  on public.payroll_accruals (person_id, payroll_month) where status = 'posted';

create index payroll_accruals_person_idx on public.payroll_accruals (person_id, payroll_month desc);
create index payroll_accruals_created_by_idx on public.payroll_accruals (created_by_id);
create index payroll_accruals_last_edited_by_idx on public.payroll_accruals (last_edited_by_id);
create index payroll_accruals_reversal_idx on public.payroll_accruals (reversal_of_id);

create table public.advances (
  id uuid primary key default gen_random_uuid(),
  person_id uuid not null references public.profiles(id),
  wallet_id uuid not null references public.wallets(id),
  advance_date date not null,
  amount_paisa bigint not null check (amount_paisa > 0),
  status text not null default 'posted' check (status in ('pending_approval', 'posted', 'rejected', 'voided')),
  notes text,
  reversal_of_id uuid references public.advances(id),
  created_by_id uuid references public.profiles(id),
  created_by_name text not null default 'System',
  created_by_role text not null default 'super_admin',
  last_edited_by_id uuid references public.profiles(id),
  last_edited_by_name text not null default 'System',
  last_edited_by_role text not null default 'super_admin',
  last_edited_at timestamptz not null default now(),
  version integer not null default 1,
  created_at timestamptz not null default now()
);

create index advances_person_idx on public.advances (person_id, advance_date desc);
create index advances_wallet_idx on public.advances (wallet_id);
create index advances_status_idx on public.advances (status);
create index advances_created_by_idx on public.advances (created_by_id);
create index advances_last_edited_by_idx on public.advances (last_edited_by_id);
create index advances_reversal_idx on public.advances (reversal_of_id);

create table public.payouts (
  id uuid primary key default gen_random_uuid(),
  payout_no text not null unique,
  person_id uuid not null references public.profiles(id),
  wallet_id uuid references public.wallets(id),
  payout_date date not null,
  payout_kind text not null check (payout_kind in ('salary', 'job_bill', 'bonus', 'mixed')),
  gross_settled_paisa bigint not null check (gross_settled_paisa > 0),
  advance_recovered_paisa bigint not null default 0 check (advance_recovered_paisa >= 0 and advance_recovered_paisa <= gross_settled_paisa),
  cash_paid_paisa bigint not null generated always as (gross_settled_paisa - advance_recovered_paisa) stored,
  channel text not null,
  payslip_path text,
  status text not null default 'posted' check (status in ('pending_approval', 'posted', 'rejected', 'voided')),
  notes text,
  reversal_of_id uuid references public.payouts(id),
  created_by_id uuid references public.profiles(id),
  created_by_name text not null default 'System',
  created_by_role text not null default 'super_admin',
  last_edited_by_id uuid references public.profiles(id),
  last_edited_by_name text not null default 'System',
  last_edited_by_role text not null default 'super_admin',
  last_edited_at timestamptz not null default now(),
  version integer not null default 1,
  created_at timestamptz not null default now(),
  check ((gross_settled_paisa - advance_recovered_paisa) = 0 or wallet_id is not null)
);

create index payouts_person_date_idx on public.payouts (person_id, payout_date desc);
create index payouts_wallet_idx on public.payouts (wallet_id);
create index payouts_status_idx on public.payouts (status);
create index payouts_created_by_idx on public.payouts (created_by_id);
create index payouts_last_edited_by_idx on public.payouts (last_edited_by_id);
create index payouts_reversal_idx on public.payouts (reversal_of_id);

create table public.profit_allocations (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs(id),
  allocation_date date not null,
  target_type text not null check (target_type in ('business_reserve', 'owner_ledger')),
  owner_id uuid references public.profiles(id),
  amount_paisa bigint not null check (amount_paisa > 0),
  status text not null default 'posted' check (status in ('pending_approval', 'posted', 'reversed')),
  notes text,
  reversal_of_id uuid references public.profit_allocations(id),
  created_by_id uuid references public.profiles(id),
  created_by_name text not null default 'System',
  created_by_role text not null default 'super_admin',
  last_edited_by_id uuid references public.profiles(id),
  last_edited_by_name text not null default 'System',
  last_edited_by_role text not null default 'super_admin',
  last_edited_at timestamptz not null default now(),
  version integer not null default 1,
  created_at timestamptz not null default now(),
  check (
    (target_type = 'business_reserve' and owner_id is null) or
    (target_type = 'owner_ledger' and owner_id is not null)
  )
);

create index profit_allocations_job_idx on public.profit_allocations (job_id);
create index profit_allocations_owner_idx on public.profit_allocations (owner_id);
create index profit_allocations_status_idx on public.profit_allocations (status);
create index profit_allocations_created_by_idx on public.profit_allocations (created_by_id);
create index profit_allocations_last_edited_by_idx on public.profit_allocations (last_edited_by_id);
create index profit_allocations_reversal_idx on public.profit_allocations (reversal_of_id);

create table public.owner_transactions (
  id uuid primary key default gen_random_uuid(),
  tx_no text not null unique,
  tx_type text not null check (tx_type in ('drawing', 'reimbursement', 'partner_settlement', 'capital_deposit', 'opening_balance')),
  tx_date date not null,
  owner_id uuid not null references public.profiles(id),
  counterparty_owner_id uuid references public.profiles(id),
  wallet_id uuid references public.wallets(id),
  amount_paisa bigint not null check (amount_paisa > 0),
  status text not null default 'posted' check (status in ('pending_approval', 'posted', 'rejected', 'voided')),
  notes text,
  reversal_of_id uuid references public.owner_transactions(id),
  created_by_id uuid references public.profiles(id),
  created_by_name text not null default 'System',
  created_by_role text not null default 'super_admin',
  last_edited_by_id uuid references public.profiles(id),
  last_edited_by_name text not null default 'System',
  last_edited_by_role text not null default 'super_admin',
  last_edited_at timestamptz not null default now(),
  version integer not null default 1,
  created_at timestamptz not null default now(),
  check (tx_type <> 'partner_settlement' or (counterparty_owner_id is not null and counterparty_owner_id <> owner_id))
);

create index owner_tx_owner_date_idx on public.owner_transactions (owner_id, tx_date desc);
create index owner_tx_counterparty_idx on public.owner_transactions (counterparty_owner_id);
create index owner_tx_wallet_idx on public.owner_transactions (wallet_id);
create index owner_tx_status_idx on public.owner_transactions (status);
create index owner_tx_created_by_idx on public.owner_transactions (created_by_id);
create index owner_tx_last_edited_by_idx on public.owner_transactions (last_edited_by_id);
create index owner_tx_reversal_idx on public.owner_transactions (reversal_of_id);

create table public.party_entries (
  id uuid primary key default gen_random_uuid(),
  person_id uuid not null references public.profiles(id),
  entry_date date not null,
  ledger_book text not null check (ledger_book in ('staff_earning', 'staff_advance', 'owner_partner_q', 'owner_company_b')),
  amount_paisa bigint not null check (amount_paisa <> 0),
  source_type text not null,
  source_id uuid not null,
  description text not null,
  created_by_id uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create index party_entries_person_book_idx on public.party_entries (person_id, ledger_book, entry_date desc);
create index party_entries_source_idx on public.party_entries (source_type, source_id);
create index party_entries_created_by_idx on public.party_entries (created_by_id);

-- 4. Approvals, Edit Gate, Audit & Idempotency
create table public.approvals (
  id uuid primary key default gen_random_uuid(),
  entity_type text not null check (entity_type in ('expense', 'payout', 'drawing', 'advance', 'job_bill')),
  entity_id uuid not null,
  requested_by uuid not null references public.profiles(id),
  amount_paisa bigint not null check (amount_paisa >= 0),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  decided_by uuid references public.profiles(id),
  decided_at timestamptz,
  decision_note text,
  payload_snapshot jsonb not null,
  created_at timestamptz not null default now(),
  unique (entity_type, entity_id)
);

create index approvals_status_idx on public.approvals (status, created_at desc);
create index approvals_requested_by_idx on public.approvals (requested_by);
create index approvals_decided_by_idx on public.approvals (decided_by);

create table public.edit_grants (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  auth_session_id uuid not null,
  target_table text not null,
  target_id uuid not null,
  target_version integer not null,
  payload_sha256 text not null,
  grant_hash text not null unique,
  expires_at timestamptz not null,
  consumed_at timestamptz,
  created_at timestamptz not null default now()
);

create index edit_grants_user_idx on public.edit_grants (user_id, expires_at desc);

create table public.edit_auth_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  succeeded boolean not null,
  attempted_at timestamptz not null default now()
);

create index edit_auth_attempts_user_time_idx on public.edit_auth_attempts (user_id, attempted_at desc);

create table public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references public.profiles(id),
  actor_name text not null,
  actor_role text not null,
  device_slot text,
  action text not null,
  entity_type text not null,
  entity_id uuid not null,
  reason text,
  before_json jsonb,
  after_json jsonb,
  created_at timestamptz not null default now()
);

create index audit_logs_entity_idx on public.audit_logs (entity_type, entity_id, created_at desc);
create index audit_logs_actor_idx on public.audit_logs (actor_id, created_at desc);

create table public.idempotency_keys (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  action_name text not null,
  idempotency_key uuid not null,
  request_hash text not null,
  response_json jsonb not null,
  created_at timestamptz not null default now(),
  unique (user_id, action_name, idempotency_key)
);

-- 5. Notifications & Delivery Tracking
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  category text not null check (category in (
    'payout_received', 'approval_requested', 'approval_decided',
    'overdue_receivable', 'session_displaced', 'edit_security_alert', 'system'
  )),
  title_en text not null,
  title_bn text not null,
  body_en text not null,
  body_bn text not null,
  entity_type text,
  entity_id uuid,
  metadata jsonb not null default '{}'::jsonb,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create index notifications_recipient_unread_idx on public.notifications (recipient_id, created_at desc);

create table public.notification_deliveries (
  id uuid primary key default gen_random_uuid(),
  notification_id uuid not null references public.notifications(id) on delete cascade,
  channel text not null check (channel in ('email', 'fcm_push', 'in_app')),
  status text not null default 'queued' check (status in ('queued', 'processing', 'sent', 'failed', 'skipped')),
  attempt_count integer not null default 0,
  provider_message_id text,
  last_error text,
  next_retry_at timestamptz,
  updated_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (notification_id, channel)
);

create index notification_deliveries_retry_idx
  on public.notification_deliveries (status, next_retry_at)
  where status in ('queued', 'failed');

-- 6. Attribution, Immutability & Period-Lock Triggers
create or replace function app.tg_set_attribution()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_name text;
  v_role text;
begin
  v_uid := (select auth.uid());

  if v_uid is not null then
    select full_name, role into v_name, v_role
    from public.profiles
    where id = v_uid;
  end if;

  if v_name is null then
    v_name := coalesce(nullif(new.last_edited_by_name, ''), 'System');
    v_role := coalesce(nullif(new.last_edited_by_role, ''), 'super_admin');
  end if;

  if tg_op = 'INSERT' then
    new.created_by_id := coalesce(v_uid, new.created_by_id);
    new.created_by_name := v_name;
    new.created_by_role := v_role;
    new.last_edited_by_id := coalesce(v_uid, new.last_edited_by_id);
    new.last_edited_by_name := v_name;
    new.last_edited_by_role := v_role;
    new.last_edited_at := now();
    new.version := 1;
  elsif tg_op = 'UPDATE' then
    new.created_by_id := old.created_by_id;
    new.created_by_name := old.created_by_name;
    new.created_by_role := old.created_by_role;
    new.created_at := old.created_at;
    new.last_edited_by_id := coalesce(v_uid, old.last_edited_by_id);
    new.last_edited_by_name := v_name;
    new.last_edited_by_role := v_role;
    new.last_edited_at := now();
    new.version := old.version + 1;
  end if;

  return new;
end $$;

create or replace function app.tg_block_mutation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  raise exception 'IMMUTABLE_TABLE: UPDATE and DELETE are forbidden on %', tg_table_name;
end $$;

create or replace function app.period_is_locked(p_date date)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.period_locks
    where period_month = date_trunc('month', p_date)::date
      and is_locked = true
  );
$$;

create or replace function app.tg_enforce_period_lock()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_col text := tg_argv[0];
  v_new_date date;
  v_old_date date;
begin
  if tg_op in ('INSERT', 'UPDATE') then
    execute format('select ($1).%I', v_col) using new into v_new_date;
    if app.period_is_locked(v_new_date) then
      raise exception 'PERIOD_LOCKED: Period % is locked', to_char(v_new_date, 'YYYY-MM');
    end if;
  end if;

  if tg_op in ('UPDATE', 'DELETE') then
    execute format('select ($1).%I', v_col) using old into v_old_date;
    if app.period_is_locked(v_old_date) then
      raise exception 'PERIOD_LOCKED: Period % is locked', to_char(v_old_date, 'YYYY-MM');
    end if;
  end if;

  return coalesce(new, old);
end $$;

-- Attach attribution triggers
create trigger clients_attribution before insert or update on public.clients for each row execute function app.tg_set_attribution();
create trigger jobs_attribution before insert or update on public.jobs for each row execute function app.tg_set_attribution();
create trigger job_collections_attribution before insert or update on public.job_collections for each row execute function app.tg_set_attribution();
create trigger job_bills_attribution before insert or update on public.job_bills for each row execute function app.tg_set_attribution();
create trigger expenses_attribution before insert or update on public.expenses for each row execute function app.tg_set_attribution();
create trigger payroll_accruals_attribution before insert or update on public.payroll_accruals for each row execute function app.tg_set_attribution();
create trigger advances_attribution before insert or update on public.advances for each row execute function app.tg_set_attribution();
create trigger payouts_attribution before insert or update on public.payouts for each row execute function app.tg_set_attribution();
create trigger profit_allocations_attribution before insert or update on public.profit_allocations for each row execute function app.tg_set_attribution();
create trigger owner_transactions_attribution before insert or update on public.owner_transactions for each row execute function app.tg_set_attribution();

-- Attach append-only immutability triggers
create trigger wallet_entries_immutable before update or delete on public.wallet_entries for each row execute function app.tg_block_mutation();
create trigger party_entries_immutable before update or delete on public.party_entries for each row execute function app.tg_block_mutation();
create trigger audit_logs_immutable before update or delete on public.audit_logs for each row execute function app.tg_block_mutation();

-- Attach period-lock enforcement triggers to dated ledger/transaction entries
create trigger wallet_entries_period_lock before insert on public.wallet_entries for each row execute function app.tg_enforce_period_lock('entry_date');
create trigger party_entries_period_lock before insert on public.party_entries for each row execute function app.tg_enforce_period_lock('entry_date');
create trigger job_collections_period_lock before insert or update on public.job_collections for each row execute function app.tg_enforce_period_lock('collection_date');
create trigger job_bills_period_lock before insert or update on public.job_bills for each row execute function app.tg_enforce_period_lock('bill_date');
create trigger expenses_period_lock before insert or update on public.expenses for each row execute function app.tg_enforce_period_lock('expense_date');
create trigger payroll_accruals_period_lock before insert or update on public.payroll_accruals for each row execute function app.tg_enforce_period_lock('payroll_month');
create trigger advances_period_lock before insert or update on public.advances for each row execute function app.tg_enforce_period_lock('advance_date');
create trigger payouts_period_lock before insert or update on public.payouts for each row execute function app.tg_enforce_period_lock('payout_date');
create trigger profit_allocations_period_lock before insert or update on public.profit_allocations for each row execute function app.tg_enforce_period_lock('allocation_date');
create trigger owner_transactions_period_lock before insert or update on public.owner_transactions for each row execute function app.tg_enforce_period_lock('tx_date');

revoke execute on function app.tg_set_attribution() from public, anon, authenticated;
revoke execute on function app.tg_block_mutation() from public, anon, authenticated;
revoke execute on function app.tg_enforce_period_lock() from public, anon, authenticated;
revoke execute on function app.period_is_locked(date) from public, anon;
grant execute on function app.period_is_locked(date) to authenticated;
