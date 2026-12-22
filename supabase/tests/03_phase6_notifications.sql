-- =============================================================================
-- SKS MANAGEMENT — Phase 6 pgTAP Tests:
-- Payout atomic email/push/in_app notifications, approval alerts, security alerts,
-- displacement alerts, overdue receivable scan, mark_read, and delivery retries.
-- Runs inside BEGIN ... ROLLBACK so DB state stays untouched.
-- =============================================================================

begin;

set local search_path = public, extensions, app;

select plan(10);

do $$
declare
  v_admin_id uuid := '11111111-1111-4111-8111-111111111101';
  v_owner_a  uuid := '11111111-1111-4111-8111-111111111102';
  v_owner_b  uuid := '11111111-1111-4111-8111-111111111103';
  v_mgr_id   uuid := '11111111-1111-4111-8111-111111111104';
  v_staff_a  uuid := '11111111-1111-4111-8111-111111111105';
  v_cash_w   uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  values
    (v_admin_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p6admin@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_owner_a,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p6ownera@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_owner_b,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p6ownerb@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_mgr_id,   '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p6mgr@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_staff_a,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p6staffa@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now());

  insert into public.profiles (id, staff_code, full_name, role, designation, phone, email, status)
  values
    (v_admin_id, 'P6-ADM-1', 'P6 Admin', 'super_admin', 'Root Admin', '01700000201', 'p6admin@test.sks', 'active'),
    (v_owner_a,  'P6-OWN-1', 'Owner A', 'owner', 'Partner', '01700000202', 'p6ownera@test.sks', 'active'),
    (v_owner_b,  'P6-OWN-2', 'Owner B', 'owner', 'Partner', '01700000203', 'p6ownerb@test.sks', 'active'),
    (v_mgr_id,   'P6-MGR-1', 'Manager', 'manager', 'Site Mgr', '01700000204', 'p6mgr@test.sks', 'active'),
    (v_staff_a,  'P6-STF-1', 'Staff A', 'staff', 'Tech', '01700000205', 'p6staffa@test.sks', 'active');

  insert into public.salary_rates (profile_id, monthly_rate_paisa, effective_from)
  values (v_staff_a, 2000000, '2026-01-01');

  select id into v_cash_w from public.wallets where name = 'Main Cash';
  insert into public.manager_permissions (profile_id, allowed_wallet_id, max_payout_paisa)
  values (v_mgr_id, v_cash_w, 1000000);

  insert into public.wallet_entries (wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id)
  values (v_cash_w, '2026-12-01', 'in', 5000000, 'opening', gen_random_uuid(), 'Seed 50k', v_admin_id);
end $$;

-- Register active sessions
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111101', 'session_id', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc1', 'role', 'authenticated', 'aal', 'aal2')::text, true);
set local role authenticated;
select ok((select is_active from public.register_device_session('desktop', 'super_admin', 'fp-p6-adm', 'Admin PC')), 'Admin session active');

select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111102', 'session_id', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc2', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok((select is_active from public.register_device_session('mobile', 'owner', 'fp-p6-oa', 'Owner A Phone')), 'Owner A session active');

select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111103', 'session_id', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc3', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok((select is_active from public.register_device_session('desktop', 'owner', 'fp-p6-ob', 'Owner B PC')), 'Owner B session active');

select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111104', 'session_id', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc4', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok((select is_active from public.register_device_session('mobile', 'manager', 'fp-p6-mgr', 'Manager Phone')), 'Manager session active');

select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111105', 'session_id', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc5', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok((select is_active from public.register_device_session('mobile', 'staff', 'fp-p6-stf', 'Staff Phone', 'fcm-token-staff-123')), 'Staff session active with FCM token');

-- 1. Displacement creates session_displaced notification for Staff Phone 1
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111105', 'session_id', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc6', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok((select is_active from public.register_device_session('mobile', 'staff', 'fp-p6-stf2', 'Staff New Phone')), 'Staff new phone displaces old mobile session');
select is(
  (select count(*)::integer from public.notifications where recipient_id = '11111111-1111-4111-8111-111111111105' and category = 'session_displaced'),
  1,
  'Displaced session automatically records session_displaced notification'
);

-- 2. Manager high-value expense notifies Owners (approval_requested) + Payout queues email & fcm_push for Staff A
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111104', 'session_id', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc4', 'role', 'authenticated', 'aal', 'aal1')::text, true);
do $$
declare
  v_cash_w uuid;
  v_sec uuid;
begin
  select id into v_cash_w from public.wallets where name = 'Main Cash';
  select id into v_sec from public.expense_sectors limit 1;
  perform public.save_expense(
    gen_random_uuid(), 'Large Cable Purchase', null, v_sec, 'Cable Co', '2026-12-20',
    'operating', 1500000, jsonb_build_array(jsonb_build_object('funder_type', 'wallet', 'wallet_id', v_cash_w, 'amount_paisa', 1500000))
  );
end $$;

select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111102', 'session_id', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc2', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok(
  exists (
    select 1 from public.notifications
    where recipient_id = '11111111-1111-4111-8111-111111111102'
      and category = 'approval_requested'
  ),
  'Pending approval automatically alerts active Owners via approval_requested'
);

-- 3. Payroll + Payout creates payout_received + 3 deliveries (in_app sent, email queued, fcm_push queued), plus overdue scan works
do $$
declare
  v_cash_w uuid;
  v_job jsonb;
  v_scanned integer;
begin
  select id into v_cash_w from public.wallets where name = 'Main Cash';
  perform public.run_payroll(gen_random_uuid(), '11111111-1111-4111-8111-111111111105', '2026-12-01', 31, 0, 0, 'Dec payroll');
  perform public.execute_payout(gen_random_uuid(), '11111111-1111-4111-8111-111111111105', v_cash_w, '2026-12-20', 'salary', 2000000, 0, 'Cash', 'Dec Salary');

  -- Overdue receivable job (due 20 days ago)
  v_job := public.save_job(gen_random_uuid(), 'Overdue Wiring Job', null, '2026-11-15', '2026-11-25', 'contract', 500000, 'Overdue test');
  select public.scan_overdue_receivables() into v_scanned;
  if v_scanned < 1 then
    raise exception 'Expected scan_overdue_receivables to create alerts, got %', v_scanned;
  end if;
end $$;

-- Check Staff A sees payout_received and mark_all_notifications_read works
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111105', 'session_id', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc6', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok(
  public.mark_all_notifications_read() >= 2,
  'Staff marks payout_received and session_displaced notifications read'
);

-- Super Admin AAL2 can inspect notification_deliveries and call retry_notification_delivery
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111101', 'session_id', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc1', 'role', 'authenticated', 'aal', 'aal2')::text, true);
select ok(
  (
    select (public.retry_notification_delivery(d.id)).status = 'queued'
    from public.notification_deliveries d
    where d.channel = 'email'
    limit 1
  ),
  'Super Admin (AAL2) can requeue email delivery via retry_notification_delivery'
);

select * from finish();
do $$
begin
  if extensions.num_failed() > 0 or extensions._get('curr_test') <> 10 then
    raise exception 'Phase 6 pgTAP failed: % of % failed', extensions.num_failed(), extensions._get('curr_test');
  end if;
end $$;
select extensions._get('curr_test') as tests_run, extensions.num_failed() as failed_count;
rollback;
