begin;
select extensions.plan(13);

-- Seed test auth user as super_admin operator + active unified desktop session
do $$
declare
  v_op_id uuid := '99990001-0000-4000-8000-000000000001';
  v_sid uuid := '99990001-0000-4000-8000-000000000011';
begin
  insert into auth.users (id, email) values (v_op_id, 't_op@sks.test') on conflict do nothing;
  insert into public.profiles (id, staff_code, full_name, role, email, status)
  values (v_op_id, 'T-OP-1', 'Test Operator', 'super_admin', 't_op@sks.test', 'active')
  on conflict (id) do update set status = 'active';
  insert into public.user_device_sessions (user_id, auth_session_id, device_slot, device_fingerprint, device_label, is_active)
  values (v_op_id, v_sid, 'desktop', 't-fp', 'Test PC', true)
  on conflict (auth_session_id) do nothing;
end $$;

-- 1. Anon has ZERO access
set local role anon;
select extensions.throws_ok(
  $$select * from public.v_company_box_dashboard$$,
  '42501',
  null,
  'Anon blocked from v_company_box_dashboard'
);
select extensions.throws_ok(
  $$select public.ul_create_owner('Fail', null, 0, null)$$,
  '42501',
  null,
  'Anon blocked from ul_create_owner'
);

-- Switch to authenticated operator WITHOUT TOTP AAL2 (unified desktop login)
reset role;
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '99990001-0000-4000-8000-000000000001',
  'role', 'authenticated',
  'aal', 'aal1',
  'session_id', '99990001-0000-4000-8000-000000000011'
)::text, true);
set local role authenticated;

-- 2. Verify empty Company Box starts at 0
select extensions.is(
  (select company_cash_balance_paisa from public.v_company_box_dashboard),
  0::bigint,
  'Empty company box starts at 0'
);

-- 3. Owner deposit 10,000 -> Box becomes 10,000; Staff paid 10,000 -> Box drops back to 0 and Staff pending becomes 0
do $$
declare
  v_owner public.ledger_owners;
  v_staff public.ledger_staff;
  v_mgr public.ledger_staff;
  v_work public.ledger_works;
begin
  v_owner := public.ul_create_owner('Test Owner A', '01700000000', 0, 'Co-founder');
  perform public.ul_add_owner_txn(gen_random_uuid(), v_owner.id, 'deposit', 1000000, app.today_dhaka(), 'Cash Capital', null);

  if (select company_cash_balance_paisa from public.v_company_box_dashboard) <> 1000000 then
    raise exception 'Expected box = 1000000 after deposit';
  end if;

  v_staff := public.ul_create_staff('staff', 'Kamrul Staff', '01800000001', 'Electrician', 1000000, app.today_dhaka(), 0, null);
  v_mgr := public.ul_create_staff('manager', 'Lemon Manager', '01800000002', 'Site Lead', 1500000, app.today_dhaka(), 500000, 'Previous Due 5k');

  -- Accrue current month auto-salary (once, then verify idempotency)
  perform app.run_unified_monthly_payroll(date_trunc('month', app.today_dhaka())::date);
  perform app.run_unified_monthly_payroll(date_trunc('month', app.today_dhaka())::date);

  if (select pending_balance_paisa from public.v_staff_ledger_summary where id = v_staff.id) <> 1000000 then
    raise exception 'Expected staff pending = 1000000 after 1st-of-month accrual';
  end if;
  if (select pending_balance_paisa from public.v_staff_ledger_summary where id = v_mgr.id) <> 2000000 then
    raise exception 'Expected manager pending = 500000 previous + 1500000 rate = 2000000';
  end if;

  -- Pay staff 10,000 from Company Cash Box -> Box drops to 0 and staff pending drops to 0
  perform public.ul_add_staff_txn(gen_random_uuid(), v_staff.id, 'salary_payment', 1000000, app.today_dhaka(), 'company_box', null, 'Monthly salary paid', null);

  if (select company_cash_balance_paisa from public.v_company_box_dashboard) <> 0 then
    raise exception 'Expected box = 0 after paying 10k salary from 10k box';
  end if;
  if (select pending_balance_paisa from public.v_staff_ledger_summary where id = v_staff.id) <> 0 then
    raise exception 'Expected staff pending = 0 after full payment';
  end if;

  -- Owner previous receivable 5,000 increases Owner balance without changing cash box
  perform public.ul_add_owner_txn(gen_random_uuid(), v_owner.id, 'previous_receivable', 500000, app.today_dhaka(), 'Old Due', null);
  if (select current_balance_paisa from public.v_owner_ledger_summary where id = v_owner.id) <> 1500000 then
    raise exception 'Expected owner balance = 1500000 (10k + 5k prev)';
  end if;

  -- Work contract 20,000 with 5,000 expense => +15,000 Work Profit
  v_work := public.ul_create_work('Gulshan Setup', 'Mr. Rahim', null, 2000000, 0, app.today_dhaka(), null, null, 500000, 'Cable Cost', 'owner', v_owner.id);
  if (select net_profit_paisa from public.v_works_ledger_summary where id = v_work.id) <> 1500000 then
    raise exception 'Expected work net profit = 1500000 (20k - 5k)';
  end if;

  -- Add unpaid Bill 2,000 + paid Asset Expense 3,000 from Owner
  perform public.ul_add_bill_expense(gen_random_uuid(), 'bill', 'Electricity Bill', 'Dec DESCO Bill', 200000, app.today_dhaka(), false, 'unpaid', null, null);
  perform public.ul_add_bill_expense(gen_random_uuid(), 'expense', 'Office Table', 'Work Desk', 300000, app.today_dhaka(), true, 'owner', v_owner.id, null);

  if (select unpaid_bills_total_paisa from public.v_company_box_dashboard) <> 200000 then
    raise exception 'Expected unpaid bills = 200000';
  end if;
end $$;

select extensions.is(
  (select company_cash_balance_paisa from public.v_company_box_dashboard),
  0::bigint,
  'Company Cash Box remains 0 when owner paid work & office desk directly'
);
select extensions.is(
  (select total_work_profit_paisa from public.v_company_box_dashboard),
  1500000::bigint,
  'Work profit equals 15,000 (20k contract - 5k cost)'
);
select extensions.is(
  (select total_company_invest_paisa from public.v_company_box_dashboard),
  1500000::bigint,
  'Company invest/overhead = 2k bill + 3k table + 10k paid salary = 15,000'
);
select extensions.is(
  (select merged_net_profit_paisa from public.v_company_box_dashboard),
  0::bigint,
  'Merged net = 15,000 work profit - 15,000 company invest = 0'
);

-- Add another profitable work (Contract 10k, cost 0 => Work profit +10k -> Merged +10k)
do $$
begin
  perform public.ul_create_work('Extra Design', 'Client X', null, 1000000, 0, app.today_dhaka(), null, null, 0, null, 'company_box', null);
end $$;

select extensions.is(
  (select merged_net_profit_paisa from public.v_company_box_dashboard),
  1000000::bigint,
  'Merged net updates live to +10,000 after adding +10,000 work profit'
);

-- Collect 20,000 from first work => Cash Box jumps to +20,000 and 7d/30d income updates
do $$
declare
  v_wid uuid;
begin
  select id into v_wid from public.ledger_works where title = 'Gulshan Setup' limit 1;
  perform public.ul_add_work_txn(gen_random_uuid(), v_wid, 'client_payment', 2000000, app.today_dhaka(), 'Collection', 'Full payment', 'company_box', null, null);
end $$;

select extensions.is(
  (select company_cash_balance_paisa from public.v_company_box_dashboard),
  2000000::bigint,
  'Cash Box equals +20,000 after client payment'
);
select extensions.is(
  (select income_7d_paisa from public.v_company_box_dashboard),
  2000000::bigint,
  '7-day income tracks 20,000 collection'
);
select extensions.is(
  (select count(*)::integer from public.v_daily_cashflow_30d),
  30,
  '30-day cashflow analytics returns exact 30 day buckets'
);

-- Mark unpaid bill paid from company box -> Box drops from 20,000 to 18,000 & unpaid drops to 0
do $$
declare
  v_bid uuid;
begin
  select id into v_bid from public.ledger_bills_expenses where is_paid = false limit 1;
  perform public.ul_mark_bill_paid(v_bid, app.today_dhaka(), 'company_box', null);
end $$;

select extensions.is(
  (select company_cash_balance_paisa from public.v_company_box_dashboard),
  1800000::bigint,
  'Marking 2k unpaid bill paid from box lowers cash box to 18,000'
);
select extensions.is(
  (select unpaid_bills_total_paisa from public.v_company_box_dashboard),
  0::bigint,
  'Unpaid bills drops to 0 once marked paid'
);

select * from extensions.finish();
rollback;
