-- =============================================================================
-- SKS MANAGEMENT — Migration 3: Views (security_invoker), Storage, Realtime & RLS
-- =============================================================================

-- 1. Financial & Operational Views (security_invoker = true so caller RLS applies!)

create or replace view public.v_wallet_balances
with (security_invoker = true) as
select
  w.id as wallet_id,
  w.name,
  w.wallet_type,
  w.custodian_id,
  w.account_masked,
  w.allow_negative,
  w.is_active,
  coalesce(sum(case when we.direction = 'in' then we.amount_paisa else -we.amount_paisa end), 0)::bigint as balance_paisa
from public.wallets w
left join public.wallet_entries we on we.wallet_id = w.id
group by w.id;

create or replace view public.v_staff_financials
with (security_invoker = true) as
select
  p.id as profile_id,
  p.staff_code,
  p.full_name,
  p.role,
  p.designation,
  p.status,
  coalesce((
    select sr.monthly_rate_paisa
    from public.salary_rates sr
    where sr.profile_id = p.id
      and sr.effective_from <= app.today_dhaka()
    order by sr.effective_from desc
    limit 1
  ), 0)::bigint as current_monthly_rate_paisa,
  lp.cash_paid_paisa as last_salary_cash_paisa,
  lp.gross_settled_paisa as last_salary_gross_paisa,
  lp.advance_recovered_paisa as last_salary_recovery_paisa,
  lp.payout_date as last_salary_date,
  lp.channel as last_salary_channel,
  coalesce((
    select sum(pe.amount_paisa)
    from public.party_entries pe
    where pe.person_id = p.id
      and pe.ledger_book = 'staff_earning'
      and pe.source_type <> 'payout'
  ), 0)::bigint as total_earned_paisa,
  coalesce((
    select sum(pe.amount_paisa)
    from public.party_entries pe
    where pe.person_id = p.id
      and pe.ledger_book = 'staff_advance'
  ), 0)::bigint as remaining_advance_paisa,
  coalesce((
    select sum(pe.amount_paisa)
    from public.party_entries pe
    where pe.person_id = p.id
      and pe.ledger_book = 'staff_earning'
  ), 0)::bigint as payable_paisa
from public.profiles p
left join lateral (
  select po.cash_paid_paisa, po.gross_settled_paisa, po.advance_recovered_paisa, po.payout_date, po.channel
  from public.payouts po
  where po.person_id = p.id
    and po.status = 'posted'
    and po.payout_kind in ('salary', 'mixed')
  order by po.payout_date desc, po.created_at desc
  limit 1
) lp on true
where p.role in ('staff', 'manager');

create or replace view public.v_owner_position
with (security_invoker = true) as
select
  p.id as owner_id,
  p.staff_code,
  p.full_name,
  p.status,
  coalesce((
    select es.basis_points
    from public.equity_shares es
    join public.equity_share_sets ess on ess.id = es.share_set_id
    where es.owner_id = p.id
      and ess.effective_from <= app.today_dhaka()
    order by ess.effective_from desc
    limit 1
  ), 0)::integer as current_basis_points,
  coalesce((
    select sum(pe.amount_paisa)
    from public.party_entries pe
    where pe.person_id = p.id and pe.ledger_book = 'owner_partner_q'
  ), 0)::bigint as partner_position_q_paisa,
  coalesce((
    select sum(pe.amount_paisa)
    from public.party_entries pe
    where pe.person_id = p.id and pe.ledger_book = 'owner_company_b'
  ), 0)::bigint as company_account_b_paisa,
  (
    coalesce((
      select sum(pe.amount_paisa)
      from public.party_entries pe
      where pe.person_id = p.id and pe.ledger_book = 'owner_partner_q'
    ), 0) +
    coalesce((
      select sum(pe.amount_paisa)
      from public.party_entries pe
      where pe.person_id = p.id and pe.ledger_book = 'owner_company_b'
    ), 0)
  )::bigint as net_balance_paisa,
  coalesce((
    select sum(pe.amount_paisa)
    from public.party_entries pe
    where pe.person_id = p.id
      and pe.ledger_book = 'owner_partner_q'
      and pe.source_type in ('shared_investment_paid', 'partner_settlement', 'partner_settlement_reversal')
  ), 0)::bigint as capital_invested_paisa,
  coalesce((
    select sum(pe.amount_paisa)
    from public.party_entries pe
    where pe.person_id = p.id
      and pe.ledger_book = 'owner_company_b'
      and pe.source_type in ('profit_allocation', 'profit_allocation_reversal')
  ), 0)::bigint as total_profit_credited_paisa,
  coalesce((
    select -sum(pe.amount_paisa)
    from public.party_entries pe
    where pe.person_id = p.id
      and pe.ledger_book = 'owner_company_b'
      and pe.source_type in ('owner_drawing', 'owner_drawing_reversal')
  ), 0)::bigint as total_drawings_paisa,
  ld.amount_paisa as last_drawing_paisa,
  ld.tx_date as last_drawing_date
from public.profiles p
left join lateral (
  select ot.amount_paisa, ot.tx_date
  from public.owner_transactions ot
  where ot.owner_id = p.id
    and ot.tx_type = 'drawing'
    and ot.status = 'posted'
  order by ot.tx_date desc, ot.created_at desc
  limit 1
) ld on true
where p.role = 'owner';

create or replace view public.v_job_profit
with (security_invoker = true) as
with exp_agg as (
  select job_id, coalesce(sum(amount_paisa), 0)::bigint as total_exp
  from public.expenses
  where job_id is not null and treatment = 'operating' and status = 'posted'
  group by job_id
),
bill_agg as (
  select job_id, coalesce(sum(amount_paisa), 0)::bigint as total_bills
  from public.job_bills
  where status = 'approved'
  group by job_id
),
alloc_agg as (
  select job_id, coalesce(sum(amount_paisa), 0)::bigint as total_alloc
  from public.profit_allocations
  where status = 'posted'
  group by job_id
)
select
  j.id as job_id,
  j.job_code,
  j.title,
  j.client_id,
  j.work_date,
  j.due_date,
  j.status,
  j.is_locked,
  j.agreed_revenue_paisa,
  j.collected_paisa,
  j.written_off_paisa,
  j.client_credit_paisa,
  greatest(0::bigint, j.agreed_revenue_paisa - j.collected_paisa - j.written_off_paisa) as due_paisa,
  coalesce(ea.total_exp, 0::bigint) as approved_expenses_paisa,
  coalesce(ba.total_bills, 0::bigint) as approved_job_bills_paisa,
  (coalesce(ea.total_exp, 0::bigint) + coalesce(ba.total_bills, 0::bigint))::bigint as total_cost_e_paisa,
  (j.agreed_revenue_paisa - (coalesce(ea.total_exp, 0::bigint) + coalesce(ba.total_bills, 0::bigint)))::bigint as net_profit_p_paisa,
  coalesce(aa.total_alloc, 0::bigint) as already_allocated_paisa,
  (
    greatest(0::bigint, least(j.collected_paisa, j.agreed_revenue_paisa) - (coalesce(ea.total_exp, 0::bigint) + coalesce(ba.total_bills, 0::bigint)))
    - coalesce(aa.total_alloc, 0::bigint)
  )::bigint as allocatable_now_paisa,
  (
    greatest(0::bigint, least(j.collected_paisa, j.agreed_revenue_paisa) - (coalesce(ea.total_exp, 0::bigint) + coalesce(ba.total_bills, 0::bigint)))
    - coalesce(aa.total_alloc, 0::bigint)
  ) < 0 as over_allocated,
  j.created_by_name,
  j.created_by_role,
  j.last_edited_by_name,
  j.last_edited_by_role,
  j.last_edited_at,
  j.version
from public.jobs j
left join exp_agg ea on ea.job_id = j.id
left join bill_agg ba on ba.job_id = j.id
left join alloc_agg aa on aa.job_id = j.id;

create or replace view public.v_receivable_aging
with (security_invoker = true) as
select
  jp.job_id,
  jp.job_code,
  jp.title,
  jp.client_id,
  jp.work_date,
  jp.due_date,
  coalesce(jp.due_date, jp.work_date) as reference_date,
  jp.due_paisa,
  (app.today_dhaka() - coalesce(jp.due_date, jp.work_date))::integer as days_past_due,
  case
    when (app.today_dhaka() - coalesce(jp.due_date, jp.work_date)) <= 0 then 'not_due'
    when (app.today_dhaka() - coalesce(jp.due_date, jp.work_date)) between 1 and 7 then '0_7d'
    when (app.today_dhaka() - coalesce(jp.due_date, jp.work_date)) between 8 and 30 then '8_30d'
    else '30d_plus'
  end as aging_bucket
from public.v_job_profit jp
where jp.due_paisa > 0
  and jp.status <> 'voided';

create or replace view public.v_company_pnl
with (security_invoker = true) as
select
  coalesce((
    select sum(jp.net_profit_p_paisa)
    from public.v_job_profit jp
    where jp.status <> 'voided'
  ), 0)::bigint as total_job_profit_paisa,
  coalesce((
    select sum(e.amount_paisa)
    from public.expenses e
    where e.treatment = 'operating'
      and e.status = 'posted'
      and e.job_id is null
  ), 0)::bigint as non_job_operating_expenses_paisa,
  coalesce((
    select sum(pa.gross_accrued_paisa)
    from public.payroll_accruals pa
    where pa.status = 'posted'
  ), 0)::bigint as non_job_payroll_paisa,
  (
    coalesce((select sum(jp.net_profit_p_paisa) from public.v_job_profit jp where jp.status <> 'voided'), 0)
    - coalesce((select sum(e.amount_paisa) from public.expenses e where e.treatment = 'operating' and e.status = 'posted' and e.job_id is null), 0)
    - coalesce((select sum(pa.gross_accrued_paisa) from public.payroll_accruals pa where pa.status = 'posted'), 0)
  )::bigint as net_company_profit_paisa,
  coalesce((
    select sum(wb.balance_paisa)
    from public.v_wallet_balances wb
    where wb.is_active = true
  ), 0)::bigint as total_wallet_cash_paisa,
  coalesce((
    select sum(greatest(0::bigint, sf.payable_paisa))
    from public.v_staff_financials sf
  ), 0)::bigint as unpaid_staff_payables_paisa,
  coalesce((
    select sum(greatest(0::bigint, op.company_account_b_paisa))
    from public.v_owner_position op
  ), 0)::bigint as undrawn_owner_obligations_paisa,
  greatest(0::bigint, (
    coalesce((select sum(wb.balance_paisa) from public.v_wallet_balances wb where wb.is_active = true), 0)
    - coalesce((select sum(greatest(0::bigint, sf.payable_paisa)) from public.v_staff_financials sf), 0)
    - coalesce((select sum(greatest(0::bigint, op.company_account_b_paisa)) from public.v_owner_position op), 0)
  ))::bigint as company_free_cash_paisa;

-- 2. Least-Privilege Grants (Deny direct INSERT/UPDATE/DELETE from client roles)
revoke all on all tables in schema public from public, anon, authenticated;
revoke all on all sequences in schema public from public, anon, authenticated;

grant select on all tables in schema public to authenticated;

-- 3. Enable RLS on ALL public tables
alter table public.app_settings enable row level security;
alter table public.profiles enable row level security;
alter table public.profile_sensitive_docs enable row level security;
alter table public.salary_rates enable row level security;
alter table public.equity_share_sets enable row level security;
alter table public.equity_shares enable row level security;
alter table public.user_device_sessions enable row level security;
alter table public.wallets enable row level security;
alter table public.manager_permissions enable row level security;
alter table public.period_locks enable row level security;
alter table public.approval_thresholds enable row level security;
alter table public.expense_sectors enable row level security;
alter table public.clients enable row level security;
alter table public.jobs enable row level security;
alter table public.job_collections enable row level security;
alter table public.job_bills enable row level security;
alter table public.expenses enable row level security;
alter table public.expense_funders enable row level security;
alter table public.expense_splits enable row level security;
alter table public.wallet_entries enable row level security;
alter table public.payroll_accruals enable row level security;
alter table public.advances enable row level security;
alter table public.payouts enable row level security;
alter table public.profit_allocations enable row level security;
alter table public.owner_transactions enable row level security;
alter table public.party_entries enable row level security;
alter table public.approvals enable row level security;
alter table public.edit_grants enable row level security;
alter table public.edit_auth_attempts enable row level security;
alter table public.audit_logs enable row level security;
alter table public.idempotency_keys enable row level security;
alter table public.notifications enable row level security;
alter table public.notification_deliveries enable row level security;

-- 4. Strict RLS Policies (Wrapped auth.uid(), app.session_ok(), strict role isolation)

-- Config & reference tables
create policy app_settings_read on public.app_settings
  for select to authenticated
  using ((select app.session_ok()));

create policy expense_sectors_read on public.expense_sectors
  for select to authenticated
  using ((select app.session_ok()));

create policy approval_thresholds_read on public.approval_thresholds
  for select to authenticated
  using ((select app.session_ok()));

create policy period_locks_read on public.period_locks
  for select to authenticated
  using ((select app.session_ok()));

-- Profiles (Staff sees self; Manager sees self + staff; Owner/Super Admin see all)
create policy profiles_read on public.profiles
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or ((select app.is_manager()) and role in ('manager', 'staff'))
    or ((select app.session_ok()) and id = (select auth.uid()))
  );

-- Sensitive NID table (NEVER visible to Managers or other Staff)
create policy profile_sensitive_docs_read on public.profile_sensitive_docs
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or ((select app.session_ok()) and profile_id = (select auth.uid()))
  );

-- Salary rates
create policy salary_rates_read on public.salary_rates
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or (
      (select app.is_manager())
      and exists (
        select 1 from public.profiles p
        where p.id = salary_rates.profile_id and p.role in ('manager', 'staff')
      )
    )
    or ((select app.is_staff()) and profile_id = (select auth.uid()))
  );

-- Equity shares (Owners & Super Admin ONLY)
create policy equity_share_sets_read on public.equity_share_sets
  for select to authenticated
  using ((select app.is_admin_or_owner()));

create policy equity_shares_read on public.equity_shares
  for select to authenticated
  using ((select app.is_admin_or_owner()));

-- User device sessions (Exception: allow user to read their own session row even when revoked so displaced device reacts!)
create policy uds_read on public.user_device_sessions
  for select to authenticated
  using (
    user_id = (select auth.uid())
    or (select app.is_super_admin())
  );

-- Wallets & manager permissions (Staff NEVER see company wallets)
create policy wallets_read on public.wallets
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or (
      (select app.is_manager())
      and (
        custodian_id = (select auth.uid())
        or exists (
          select 1 from public.manager_permissions mp
          where mp.profile_id = (select auth.uid())
            and (mp.allowed_wallet_id is null or mp.allowed_wallet_id = wallets.id)
        )
      )
    )
  );

create policy manager_permissions_read on public.manager_permissions
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or ((select app.is_manager()) and profile_id = (select auth.uid()))
  );

-- Clients, Jobs, Collections (Admin, Owner, Manager; Staff NEVER see company work revenue)
create policy clients_read on public.clients
  for select to authenticated
  using ((select app.is_admin_or_owner()) or (select app.is_manager()));

create policy jobs_read on public.jobs
  for select to authenticated
  using ((select app.is_admin_or_owner()) or (select app.is_manager()));

create policy job_collections_read on public.job_collections
  for select to authenticated
  using ((select app.is_admin_or_owner()) or (select app.is_manager()));

-- Job bills (Admin/Owner see all; Manager sees staff/self; Staff sees ONLY own bills)
create policy job_bills_read on public.job_bills
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or (
      (select app.is_manager())
      and exists (
        select 1 from public.profiles p
        where p.id = job_bills.person_id and p.role in ('manager', 'staff')
      )
    )
    or ((select app.is_staff()) and person_id = (select auth.uid()))
  );

-- Expenses & Funders (Managers see ONLY operating expenses; shared_investment is Owner/Admin ONLY)
create policy expenses_read on public.expenses
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or ((select app.is_manager()) and treatment = 'operating')
  );

create policy expense_funders_read on public.expense_funders
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or (
      (select app.is_manager())
      and funder_type = 'wallet'
      and exists (
        select 1 from public.expenses e
        where e.id = expense_funders.expense_id and e.treatment = 'operating'
      )
    )
  );

create policy expense_splits_read on public.expense_splits
  for select to authenticated
  using ((select app.is_admin_or_owner()));

-- Wallet entries (Admin/Owner see all; Manager sees entries for accessible wallets)
create policy wallet_entries_read on public.wallet_entries
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or (
      (select app.is_manager())
      and exists (
        select 1 from public.wallets w
        where w.id = wallet_entries.wallet_id
          and (
            w.custodian_id = (select auth.uid())
            or exists (
              select 1 from public.manager_permissions mp
              where mp.profile_id = (select auth.uid())
                and (mp.allowed_wallet_id is null or mp.allowed_wallet_id = w.id)
            )
          )
      )
    )
  );

-- Payroll accruals, Advances, Payouts (Staff sees ONLY own; Manager sees staff/self; Owner/Admin see all)
create policy payroll_accruals_read on public.payroll_accruals
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or (
      (select app.is_manager())
      and exists (
        select 1 from public.profiles p
        where p.id = payroll_accruals.person_id and p.role in ('manager', 'staff')
      )
    )
    or ((select app.is_staff()) and person_id = (select auth.uid()))
  );

create policy advances_read on public.advances
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or (
      (select app.is_manager())
      and exists (
        select 1 from public.profiles p
        where p.id = advances.person_id and p.role in ('manager', 'staff')
      )
    )
    or ((select app.is_staff()) and person_id = (select auth.uid()))
  );

create policy payouts_read on public.payouts
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or (
      (select app.is_manager())
      and exists (
        select 1 from public.profiles p
        where p.id = payouts.person_id and p.role in ('manager', 'staff')
      )
    )
    or ((select app.is_staff()) and person_id = (select auth.uid()))
  );

-- Owner ledger tables (Owner & Super Admin ONLY)
create policy profit_allocations_read on public.profit_allocations
  for select to authenticated
  using ((select app.is_admin_or_owner()));

create policy owner_transactions_read on public.owner_transactions
  for select to authenticated
  using ((select app.is_admin_or_owner()));

-- Party entries (strict book & role isolation)
create policy party_entries_read on public.party_entries
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or (
      (select app.is_manager())
      and ledger_book in ('staff_earning', 'staff_advance')
      and exists (
        select 1 from public.profiles p
        where p.id = party_entries.person_id and p.role in ('manager', 'staff')
      )
    )
    or (
      (select app.is_staff())
      and person_id = (select auth.uid())
      and ledger_book in ('staff_earning', 'staff_advance')
    )
  );

-- Approvals (Admin/Owner see all; Manager sees only own requests)
create policy approvals_read on public.approvals
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or ((select app.is_manager()) and requested_by = (select auth.uid()))
  );

-- Internal security tables (no direct client select on edit_grants/attempts/idempotency_keys; audit_logs scoped)
create policy edit_grants_deny on public.edit_grants
  for select to authenticated
  using (false);

create policy edit_auth_attempts_read on public.edit_auth_attempts
  for select to authenticated
  using ((select app.is_super_admin()));

create policy idempotency_keys_deny on public.idempotency_keys
  for select to authenticated
  using (false);

create policy audit_logs_read on public.audit_logs
  for select to authenticated
  using (
    (select app.is_admin_or_owner())
    or ((select app.is_manager()) and actor_id = (select auth.uid()))
  );

-- Notifications (own recipient only) & Notification Deliveries (Super Admin only)
create policy notifications_read on public.notifications
  for select to authenticated
  using ((select app.session_ok()) and recipient_id = (select auth.uid()));

create policy notification_deliveries_read on public.notification_deliveries
  for select to authenticated
  using ((select app.is_super_admin()));

-- 5. Storage Private Buckets & RLS
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('vouchers', 'vouchers', false, 5242880, array['image/jpeg', 'image/png', 'image/webp']),
  ('avatars', 'avatars', false, 2097152, array['image/jpeg', 'image/png', 'image/webp']),
  ('payslips', 'payslips', false, 5242880, array['application/pdf', 'image/png'])
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create policy avatars_select on storage.objects
  for select to authenticated
  using (
    bucket_id = 'avatars'
    and (
      (select app.is_admin_or_owner())
      or ((select app.is_manager()) and (storage.foldername(name))[1] = (select auth.uid())::text)
      or ((select app.session_ok()) and (storage.foldername(name))[1] = (select auth.uid())::text)
    )
  );

create policy avatars_write on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (
      (select app.is_super_admin())
      or ((select app.session_ok()) and (storage.foldername(name))[1] = (select auth.uid())::text)
    )
  );

create policy vouchers_select on storage.objects
  for select to authenticated
  using (
    bucket_id = 'vouchers'
    and (
      (select app.is_admin_or_owner())
      or (
        (select app.is_manager())
        and exists (
          select 1 from public.expenses e
          where e.id::text = (storage.foldername(name))[1]
            and e.treatment = 'operating'
        )
      )
    )
  );

create policy vouchers_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'vouchers'
    and ((select app.is_admin_or_owner()) or (select app.is_manager()))
  );

create policy payslips_select on storage.objects
  for select to authenticated
  using (
    bucket_id = 'payslips'
    and (
      (select app.is_admin_or_owner())
      or ((select app.session_ok()) and (storage.foldername(name))[1] = (select auth.uid())::text)
    )
  );

create policy payslips_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'payslips'
    and ((select app.is_admin_or_owner()) or (select app.is_manager()))
  );

-- 6. Realtime Publication
do $$
declare
  v_table text;
  v_tables text[] := array[
    'user_device_sessions',
    'notifications',
    'approvals',
    'jobs',
    'job_collections',
    'job_bills',
    'expenses',
    'payouts',
    'advances',
    'owner_transactions',
    'wallet_entries',
    'party_entries',
    'period_locks'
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
