-- =============================================================================
-- SKS MANAGEMENT — TallyKhata Auto 1st-of-Month Payroll & Shared Manager Salary Tests
-- Runs inside BEGIN ... ROLLBACK so DB state remains spotless.
-- =============================================================================

begin;

set local search_path = public, extensions, app;

select plan(14);

do $$
declare
  v_admin_id uuid := '31111111-1111-4111-8111-111111111101';
  v_owner_a  uuid := '31111111-1111-4111-8111-111111111102';
  v_mgr_id   uuid := '31111111-1111-4111-8111-111111111103';
  v_staff_a  uuid := '31111111-1111-4111-8111-111111111104';
  v_cash_w   uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  values
    (v_admin_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 't4adm@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_owner_a,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 't4own@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_mgr_id,   '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 't4mgr@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_staff_a,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 't4stf@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now());

  insert into public.profiles (id, staff_code, full_name, role, designation, phone, email, status)
  values
    (v_admin_id, 'T4-ADM-1', 'T4 Admin', 'super_admin', 'Admin', '01700000301', 't4adm@test.sks', 'active'),
    (v_owner_a,  'T4-OWN-1', 'T4 Owner', 'owner', 'Owner', '01700000302', 't4own@test.sks', 'active'),
    (v_mgr_id,   'T4-MGR-1', 'T4 Manager', 'manager', 'Site Manager', '01700000303', 't4mgr@test.sks', 'active'),
    (v_staff_a,  'T4-STF-1', 'T4 Staff', 'staff', 'Technician', '01700000304', 't4stf@test.sks', 'active');

  insert into public.salary_rates (profile_id, monthly_rate_paisa, effective_from)
  values
    (v_mgr_id,  2200000, '2026-01-01'), -- 22,000
    (v_staff_a, 1500000, '2026-01-01'); -- 15,000 (> 10,000 threshold)

  select id into v_cash_w from public.wallets where name = 'Main Cash';
  insert into public.manager_permissions (profile_id, allowed_wallet_id, can_issue_payouts, max_payout_paisa)
  values (v_mgr_id, v_cash_w, true, 1000000);

  insert into public.wallet_entries (wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id)
  values (v_cash_w, '2026-12-01', 'in', 10000000, 'opening', gen_random_uuid(), 'Seed 100k', v_admin_id);
end $$;

-- 1. pg_cron job is scheduled cleanly
select ok(
  exists (select 1 from cron.job where jobname = 'sks-monthly-auto-payroll' and schedule = '5 18 * * *'),
  'pg_cron sks-monthly-auto-payroll job scheduled cleanly'
);

-- 2. System 1st-of-month auto payroll posts pending salary for both Staff (15,000) & Manager (22,000) with zero auth.uid()
select ok(
  app.run_scheduled_monthly_payroll('2026-12-01', true) >= 2,
  'Scheduled monthly payroll accrues pending salaries atomically'
);
select is(
  (
    select count(*)::int from public.payroll_accruals
    where person_id in ('31111111-1111-4111-8111-111111111103', '31111111-1111-4111-8111-111111111104')
      and payroll_month = '2026-12-01'
  ),
  2,
  'Scheduled monthly payroll created exact rows for test Staff and Manager'
);

-- 3. Re-running scheduled payroll for the same month is idempotent (0 new rows)
select is(
  app.run_scheduled_monthly_payroll('2026-12-01', true),
  0,
  'Scheduled monthly payroll is idempotent within the same month'
);

-- 4. Staff receives pending_salary_staff notification; Manager receives pending_salary_alert for Staff
select ok(
  exists (
    select 1 from public.notifications
    where recipient_id = '31111111-1111-4111-8111-111111111104'
      and category = 'pending_salary_staff'
  ),
  'Staff received 1st-of-month pending salary notification'
);

select ok(
  exists (
    select 1 from public.notifications
    where recipient_id = '31111111-1111-4111-8111-111111111103'
      and category = 'pending_salary_alert'
      and entity_id is not null
  ),
  'Manager received pending salary alert notification for staff'
);

-- Sign in Manager session & Staff session
set local role authenticated;
select set_config('request.jwt.claims', jsonb_build_object('sub', '31111111-1111-4111-8111-111111111103', 'session_id', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc3', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok((select is_active from public.register_device_session('desktop', 'manager', 'fp-t4-mgr', 'T4 Mgr PC')), 'Manager session active');

-- 5. Staff before payout shows payable = 15,000 (Pending) and total_paid = 0 (Paid)
select is(
  (select payable_paisa from public.v_staff_financials where profile_id = '31111111-1111-4111-8111-111111111104'),
  1500000::bigint,
  'Staff pending payable is 15,000 before payment'
);
select is(
  (select total_paid_paisa from public.v_staff_financials where profile_id = '31111111-1111-4111-8111-111111111104'),
  0::bigint,
  'Staff total_paid_paisa is 0 before company pays'
);

-- 6. Manager can update Staff salary rate cleanly, but is blocked from altering own rate
select is(
  (select monthly_rate_paisa from public.set_salary_rate('31111111-1111-4111-8111-111111111104', '2027-01-01', 1800000, 'Manager approved raise')),
  1800000::bigint,
  'Manager sets staff salary rate cleanly'
);
select throws_ok(
  $$select public.set_salary_rate('31111111-1111-4111-8111-111111111103', '2027-01-01', 5000000, 'Self raise')$$,
  'P0001',
  'SELF_EDIT_FORBIDDEN: Manager cannot alter own salary rate',
  'Manager blocked from altering own salary rate'
);

-- 7. Manager pays Staff 15,000 monthly salary directly (posted immediately per approved rule A2) -> total_paid = 15,000, payable = 0
select is(
  (select (public.execute_payout(gen_random_uuid(), '31111111-1111-4111-8111-111111111104', (select id from public.wallets where name = 'Main Cash'), '2026-12-02', 'salary', 1500000, 0, 'Cash', 'Dec Salary')->>'status')),
  'posted',
  'Manager pays >10k monthly salary directly without pending_approval gate'
);
select is(
  (select total_paid_paisa from public.v_staff_financials where profile_id = '31111111-1111-4111-8111-111111111104'),
  1500000::bigint,
  'Staff total_paid_paisa updates to 15,000 once paid'
);
select is(
  (select payable_paisa from public.v_staff_financials where profile_id = '31111111-1111-4111-8111-111111111104'),
  0::bigint,
  'Staff pending payable drops to 0 once paid'
);

select * from finish();

rollback;
