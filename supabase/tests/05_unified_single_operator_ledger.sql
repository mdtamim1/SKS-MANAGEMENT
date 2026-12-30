begin;
select extensions.plan(51);

do $$
declare
  v_op_id uuid := '99990001-0000-4000-8000-000000000001';
  v_sid uuid := '99990001-0000-4000-8000-000000000011';
  v_fac_id uuid := '99990001-0000-4000-8000-000000000021';
begin
  insert into auth.users (id, email) values (v_op_id, 't_op@sks.test') on conflict do nothing;
  insert into auth.mfa_factors (id, user_id, friendly_name, factor_type, status, secret, created_at, updated_at)
  values (v_fac_id, v_op_id, 'Test Auth', 'totp', 'verified', 'JBSWY3DPEHPK3PXP', now(), now())
  on conflict (id) do nothing;
  insert into public.profiles (id, staff_code, full_name, role, email, status)
  values (v_op_id, 'T-OP-1', 'Test Operator', 'super_admin', 't_op@sks.test', 'active')
  on conflict (id) do update set status = 'active';
  insert into public.user_device_sessions (user_id, auth_session_id, device_slot, device_fingerprint, device_label, is_active)
  values (v_op_id, v_sid, 'desktop', 't-fp', 'Test PC', true)
  on conflict (auth_session_id) do nothing;
end $$;

set local role anon;
select extensions.lives_ok(
  $$select * from public.v_company_box_dashboard$$,
  'Guest (anon) has read-only SELECT access to v_company_box_dashboard'
);
select extensions.lives_ok(
  $$select * from public.v_owner_ledger_summary$$,
  'Guest (anon) has read-only SELECT access to v_owner_ledger_summary'
);
select extensions.lives_ok(
  $$select public.ul_get_monthly_audit()$$,
  'Guest (anon) can read monthly audit summary'
);
select extensions.throws_ok(
  $$insert into public.ledger_owners (name) values ('Blocked Guest Insert')$$,
  '42501',
  null,
  'Guest (anon) blocked from INSERT on ledger_owners'
);
select extensions.throws_ok(
  $$delete from public.ledger_works$$,
  '42501',
  null,
  'Guest (anon) blocked from DELETE on ledger_works'
);
select extensions.throws_ok(
  $$select * from public.profiles$$,
  '42501',
  null,
  'Guest (anon) blocked from sensitive profiles table'
);
select extensions.throws_ok(
  $$select public.ul_create_owner('Fail', null, 0, null, null)$$,
  '42501',
  null,
  'Anon blocked from ul_create_owner'
);
select extensions.throws_ok(
  $$select * from public.app_keepalive_heartbeats$$,
  '42501',
  null,
  'Anon blocked from app_keepalive_heartbeats'
);
select extensions.throws_ok(
  $$select public.ul_export_full_backup()$$,
  '42501',
  null,
  'Anon blocked from ul_export_full_backup'
);

-- AAL1 (without Google Authenticator TOTP) must be blocked by unified operator gate (#11)
reset role;
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '99990001-0000-4000-8000-000000000001',
  'role', 'authenticated',
  'aal', 'aal1',
  'session_id', '99990001-0000-4000-8000-000000000011'
)::text, true);
set local role authenticated;

select extensions.throws_ok(
  $$select public.ul_create_owner('No MFA Fail', null, 0, null)$$,
  'P0001',
  'FORBIDDEN',
  'AAL1 operator without Google Authenticator blocked from ul_create_owner'
);

-- Switch to AAL2 (authenticated + verified Google Authenticator)
reset role;
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '99990001-0000-4000-8000-000000000001',
  'role', 'authenticated',
  'aal', 'aal2',
  'session_id', '99990001-0000-4000-8000-000000000011'
)::text, true);
set local role authenticated;

-- Clean test isolation inside rolled-back txn to assert deterministic math
reset role;
set local session_replication_role = 'replica';
delete from public.ledger_owner_txns;
delete from public.ledger_staff_txns;
delete from public.ledger_work_txns;
delete from public.ledger_bills_expenses;
delete from public.ledger_owners;
delete from public.ledger_staff;
delete from public.ledger_works;
set local session_replication_role = 'origin';
set local role authenticated;

select extensions.is(
  (select company_cash_balance_paisa from public.v_company_box_dashboard),
  0::bigint,
  'Empty company box starts at 0'
);

-- Every financial settlement RPC rejects without a fresh 90s Google Authenticator challenge
select extensions.throws_ok(
  $$select public.ul_add_owner_txn(gen_random_uuid(), gen_random_uuid(), 'deposit', 100000, app.today_dhaka(), 'Blocked Deposit', null, 'owner_balance')$$,
  'P0001',
  null,
  'Owner settlement rejects when no fresh 90s Google Authenticator verification exists'
);
select extensions.throws_ok(
  $$select public.ul_add_staff_txn(gen_random_uuid(), gen_random_uuid(), 'salary_payment', 100000, app.today_dhaka(), 'company_box', null, null, null, null)$$,
  'P0001',
  null,
  'Staff settlement rejects when no fresh 90s Google Authenticator verification exists'
);
select extensions.throws_ok(
  $$select public.ul_create_work('Blocked Work', null, null, 100000, 0, app.today_dhaka(), null, null, 0, null, 'company_box', null, 0, null)$$,
  'P0001',
  null,
  'Work contract creation rejects when no fresh 90s Google Authenticator verification exists'
);
select extensions.throws_ok(
  $$select public.ul_add_bill_expense(gen_random_uuid(), 'bill', 'Rent', 'Blocked Bill', 100000, app.today_dhaka(), false, 'unpaid', null, null)$$,
  'P0001',
  null,
  'Bill/expense creation rejects when no fresh 90s Google Authenticator verification exists'
);

-- Simulate verified Google Authenticator challenge for settlement tests
reset role;
insert into auth.mfa_challenges (id, factor_id, created_at, verified_at, ip_address)
values (gen_random_uuid(), '99990001-0000-4000-8000-000000000021', now(), now(), '127.0.0.1');
set local role authenticated;

-- Create two Owners (A = 10,000, B = 6,000) & Test Insufficient Balance + Transfers + Equal/Custom Splits (#1, #2, #3, #4)
do $$
declare
  v_owner_a public.ledger_owners;
  v_owner_b public.ledger_owners;
  v_staff public.ledger_staff;
  v_mgr public.ledger_staff;
  v_work public.ledger_works;
begin
  v_owner_a := public.ul_create_owner('Test Owner A', '01700000000', 0, 'Founder A', 'Gulshan-1, Dhaka');
  v_owner_b := public.ul_create_owner('Test Owner B', '01700000009', 0, 'Founder B', 'Uttara, Dhaka');
  perform public.ul_add_owner_txn(gen_random_uuid(), v_owner_a.id, 'deposit', 1000000, app.today_dhaka(), 'Capital A', null, 'owner_balance');
  perform public.ul_add_owner_txn(gen_random_uuid(), v_owner_b.id, 'deposit', 600000, app.today_dhaka(), 'Capital B', null, 'owner_balance');

  -- Owner deposits remain decoupled from Company Cash Box
  if (select company_cash_balance_paisa from public.v_company_box_dashboard) <> 0 then
    raise exception 'Expected Company Cash Box = 0 after Owner deposits';
  end if;

  -- Owner-to-Owner Transfer (#3): Owner A sends 2,000 to Owner B -> A=8,000, B=8,000
  perform public.ul_transfer_between_owners(gen_random_uuid(), v_owner_a.id, v_owner_b.id, 200000, app.today_dhaka(), 'Loan share');
  if (select current_balance_paisa from public.v_owner_ledger_summary where id = v_owner_a.id) <> 800000 then
    raise exception 'Expected Owner A = 800000 after transfer out';
  end if;
  if (select current_balance_paisa from public.v_owner_ledger_summary where id = v_owner_b.id) <> 800000 then
    raise exception 'Expected Owner B = 800000 after transfer in';
  end if;

  -- Workforce Setup + Jan 1 Auto Payroll Accrual (#12)
  v_staff := public.ul_create_staff('staff', 'Kamrul Staff', '01800000001', 'Electrician', 1000000, app.today_dhaka(), 0, null, 'Mirpur-10, Dhaka');
  v_mgr := public.ul_create_staff('manager', 'Lemon Manager', '01800000002', 'Site Lead', 1500000, app.today_dhaka(), 500000, 'Prev Due 5k', 'Dhanmondi, Dhaka');

  perform public.sync_unified_monthly_payroll('2027-01-01'::date);
  perform public.sync_unified_monthly_payroll('2027-01-01'::date);
  perform public.ul_ensure_current_month_payroll();
  if (select pending_balance_paisa from public.v_staff_ledger_summary where id = v_staff.id) <> 1000000 then
    raise exception 'Expected 1st-of-month auto accrual pending = 1000000';
  end if;
  if (select pending_balance_paisa from public.v_staff_ledger_summary where id = v_mgr.id) <> 2000000 then
    raise exception 'Expected Manager total pending = 2000000';
  end if;

  -- Pay Staff 6,000 using Owner Balance with NO p_owner_id => Equal Split across A (3k) & B (3k) (#1)
  perform public.ul_add_staff_txn(gen_random_uuid(), v_staff.id, 'salary_payment', 600000, app.today_dhaka(), 'owner', null, 'Equal Split Salary', null, null);
  if (select current_balance_paisa from public.v_owner_ledger_summary where id = v_owner_a.id) <> 500000 then
    raise exception 'Expected Owner A = 500000 after 3k equal split';
  end if;
  if (select current_balance_paisa from public.v_owner_ledger_summary where id = v_owner_b.id) <> 500000 then
    raise exception 'Expected Owner B = 500000 after 3k equal split';
  end if;

  -- Pay Remaining Staff 4,000 using Custom Owner Split (3k from A, 1k from B) (#1)
  perform public.ul_add_staff_txn(
    gen_random_uuid(), v_staff.id, 'salary_payment', 400000, app.today_dhaka(), 'owner', null, 'Custom Split Salary', null,
    jsonb_build_array(
      jsonb_build_object('owner_id', v_owner_a.id, 'amount_paisa', 300000),
      jsonb_build_object('owner_id', v_owner_b.id, 'amount_paisa', 100000)
    )
  );
  if (select pending_balance_paisa from public.v_staff_ledger_summary where id = v_staff.id) <> 0 then
    raise exception 'Expected staff pending = 0 after split payments';
  end if;
  if (select current_balance_paisa from public.v_owner_ledger_summary where id = v_owner_a.id) <> 200000 then
    raise exception 'Expected Owner A = 200000 after custom split';
  end if;
  if (select current_balance_paisa from public.v_owner_ledger_summary where id = v_owner_b.id) <> 400000 then
    raise exception 'Expected Owner B = 400000 after custom split';
  end if;

  -- Work creation + Client Advance 10,000 + Client Address + Edit Contract before completion (#6)
  v_work := public.ul_create_work(
    'Gulshan Setup', 'Mr. Rahim', '01711000111', 2000000, 0, app.today_dhaka(), null, null,
    200000, 'Cable Cost', 'owner', v_owner_a.id, 1000000, 'House 12, Road 7, Gulshan-2'
  );
  if (select net_profit_paisa from public.v_works_ledger_summary where id = v_work.id) <> 1800000 then
    raise exception 'Expected initial work net profit = 1800000 (20k - 2k)';
  end if;

  -- Edit Contract amount up to 25,000 while active (#6)
  perform public.ul_update_work(v_work.id, 'Gulshan Setup v2', 'Mr. Rahim', '01711000111', 2500000, app.today_dhaka(), null, 'Revised contract', 'Banani DOHS, Dhaka');
  if (select net_profit_paisa from public.v_works_ledger_summary where id = v_work.id) <> 2300000 then
    raise exception 'Expected revised work net profit = 2300000 (25k - 2k)';
  end if;

  -- Owner B withdraws 3,000 from Company Cash Box (#4): Box drops 10,000 -> 7,000, Owner B personal remains 4,000!
  perform public.ul_add_owner_txn(gen_random_uuid(), v_owner_b.id, 'withdraw', 300000, app.today_dhaka(), 'Profit Draw', null, 'company_box');
  if (select company_cash_balance_paisa from public.v_company_box_dashboard) <> 700000 then
    raise exception 'Expected Company Cash Box = 700000 after 3k company_box withdraw';
  end if;
  if (select current_balance_paisa from public.v_owner_ledger_summary where id = v_owner_b.id) <> 400000 then
    raise exception 'Expected Owner B personal balance preserved at 400000';
  end if;
end $$;

select extensions.is(
  (select company_cash_balance_paisa from public.v_company_box_dashboard),
  700000::bigint,
  'Company Cash Box reflects 10k advance minus 3k owner company_box draw = 7,000'
);

-- Insufficient Balance Checks Everywhere (#2)
select extensions.throws_ok(
  $$select public.ul_add_owner_txn(gen_random_uuid(), (select id from public.ledger_owners where name='Test Owner B' limit 1), 'withdraw', 900000, app.today_dhaka(), 'Too much', null, 'company_box')$$,
  'P0001',
  null,
  'Company Box withdraw exceeding 7,000 raises INSUFFICIENT_BALANCE'
);
select extensions.throws_ok(
  $$select public.ul_add_owner_txn(gen_random_uuid(), (select id from public.ledger_owners where name='Test Owner B' limit 1), 'withdraw', 500000, app.today_dhaka(), 'Over personal', null, 'owner_balance')$$,
  'P0001',
  null,
  'Owner personal withdraw exceeding 4,000 raises INSUFFICIENT_BALANCE'
);
select extensions.throws_ok(
  $$select public.ul_transfer_between_owners(gen_random_uuid(), (select id from public.ledger_owners where name='Test Owner B' limit 1), (select id from public.ledger_owners where name='Test Owner A' limit 1), 900000, app.today_dhaka(), null)$$,
  'P0001',
  null,
  'Owner transfer exceeding balance raises INSUFFICIENT_BALANCE'
);
select extensions.throws_ok(
  $$select public.ul_add_staff_txn(gen_random_uuid(), (select id from public.ledger_staff where full_name='Lemon Manager' limit 1), 'salary_payment', 900000, app.today_dhaka(), 'company_box', null, null, null, null)$$,
  'P0001',
  null,
  'Staff salary exceeding Company Cash Box raises INSUFFICIENT_BALANCE'
);
select extensions.throws_ok(
  $$select public.ul_add_bill_expense(gen_random_uuid(), 'bill', 'Rent', 'Office Rent', 900000, app.today_dhaka(), true, 'company_box', null, null)$$,
  'P0001',
  null,
  'Paid Bill exceeding Company Cash Box raises INSUFFICIENT_BALANCE'
);

-- Unpaid Bill allowed, then paying it from Owner B (4k avail >= 2k) succeeds
do $$
declare
  v_bid uuid;
  v_oid uuid;
begin
  select id into v_oid from public.ledger_owners where name = 'Test Owner B' limit 1;
  perform public.ul_add_bill_expense(gen_random_uuid(), 'bill', 'Electricity Bill', 'Dec DESCO Bill', 200000, app.today_dhaka(), false, 'unpaid', null, null);
  select id into v_bid from public.ledger_bills_expenses where is_paid = false limit 1;
  perform public.ul_mark_bill_paid(v_bid, app.today_dhaka(), 'owner', v_oid);
end $$;

select extensions.is(
  (select unpaid_bills_total_paisa from public.v_company_box_dashboard),
  0::bigint,
  'Paid unpaid bill via Owner B lowers unpaid bills to 0'
);

-- Mark Work Completed & verify Completed Work Immutability (#5 & #6)
do $$
declare
  v_wid uuid;
begin
  select id into v_wid from public.ledger_works where title = 'Gulshan Setup v2' limit 1;
  perform public.ul_set_work_status(v_wid, 'completed');
end $$;

select extensions.throws_ok(
  $$select public.ul_update_work((select id from public.ledger_works where title='Gulshan Setup v2' limit 1), 'Tampered', null, null, 999900, app.today_dhaka(), null, null)$$,
  'P0001',
  null,
  'Completed work contract cannot be edited'
);
select extensions.throws_ok(
  $$select public.ul_add_work_txn(gen_random_uuid(), (select id from public.ledger_works where title='Gulshan Setup v2' limit 1), 'work_expense', 10000, app.today_dhaka(), null, 'Extra', 'company_box', null, null)$$,
  'P0001',
  null,
  'Completed work cannot receive new transactions'
);
select extensions.throws_ok(
  $$select public.ul_set_work_status((select id from public.ledger_works where title='Gulshan Setup v2' limit 1), 'active')$$,
  'P0001',
  null,
  'Completed work cannot be reopened'
);

-- Direct SQL DELETE blocked & ul_delete_ledger_entry requires fresh Google Authenticator challenge (#8)
reset role;
delete from auth.mfa_challenges where factor_id = '99990001-0000-4000-8000-000000000021';
set local role authenticated;

select extensions.throws_ok(
  $$delete from public.ledger_owner_txns where tx_type = 'deposit'$$,
  '42501',
  null,
  'Direct SQL DELETE on history table blocked from authenticated role'
);
select extensions.throws_ok(
  $$select public.ul_delete_ledger_entry('owner_txn', (select id from public.ledger_owner_txns where tx_type='transfer_out' limit 1))$$,
  'P0001',
  null,
  'Delete RPC rejects when no fresh 90s Google Authenticator verification exists'
);

-- Simulate verified Google Authenticator challenge -> ul_delete_ledger_entry removes BOTH paired transfer rows
reset role;
insert into auth.mfa_challenges (id, factor_id, created_at, verified_at, ip_address)
values (gen_random_uuid(), '99990001-0000-4000-8000-000000000021', now(), now(), '127.0.0.1');
set local role authenticated;

do $$
declare
  v_tid uuid;
begin
  select id into v_tid from public.ledger_owner_txns where tx_type = 'transfer_out' limit 1;
  perform public.ul_delete_ledger_entry('owner_txn', v_tid);
end $$;

select extensions.is(
  (select count(*)::integer from public.ledger_owner_txns where tx_type in ('transfer_out', 'transfer_in')),
  0,
  'Verified Google Authenticator code deletes paired owner transfer cleanly'
);

-- Yearly Cashflow 12m & Monthly Audit RPC (#9 & #10)
select extensions.is(
  (select count(*)::integer from public.v_yearly_cashflow_12m),
  12,
  'Yearly cashflow view returns exact 12 monthly buckets'
);
select extensions.is(
  (public.ul_get_monthly_audit(date_trunc('month', app.today_dhaka())::date)->'profit_merge'->>'works_contract_paisa')::bigint,
  2500000::bigint,
  'Monthly overall audit returns revised month works contract & full breakdown'
);
select extensions.is(
  (select count(*)::integer from public.v_daily_cashflow_30d),
  30,
  '30-day cashflow view returns exact 30 daily buckets'
);

-- ERP v3 Checks: Staff & Work Addresses, Direct Delete Blocks, Deactivate & Soft-Delete with ZERO Txn Impact, and TOTP Work Delete
select extensions.is(
  (select address from public.v_staff_ledger_summary where full_name = 'Kamrul Staff' limit 1),
  'Mirpur-10, Dhaka',
  'Staff address stored and exposed via v_staff_ledger_summary'
);
select extensions.is(
  (select client_address from public.v_works_ledger_summary where title = 'Gulshan Setup v2' limit 1),
  'Banani DOHS, Dhaka',
  'Client address updated and exposed via v_works_ledger_summary'
);
select extensions.throws_ok(
  $$delete from public.ledger_staff where full_name = 'Kamrul Staff'$$,
  '42501',
  null,
  'Direct SQL DELETE on ledger_staff blocked from authenticated role'
);
select extensions.throws_ok(
  $$delete from public.ledger_works where title = 'Gulshan Setup v2'$$,
  '42501',
  null,
  'Direct SQL DELETE on ledger_works blocked from authenticated role'
);

do $$
declare
  v_paid_before bigint;
  v_cash_before bigint;
  v_staff_id uuid;
  v_mgr_id uuid;
  v_work_id uuid;
begin
  select total_staff_paid_paisa, company_cash_balance_paisa
  into v_paid_before, v_cash_before
  from public.v_company_box_dashboard;

  select id into v_mgr_id from public.ledger_staff where full_name = 'Lemon Manager' limit 1;
  select id into v_staff_id from public.ledger_staff where full_name = 'Kamrul Staff' limit 1;
  select id into v_work_id from public.ledger_works where title = 'Gulshan Setup v2' limit 1;

  -- Deactivate manager and ensure Feb auto payroll skips inactive manager
  perform public.ul_set_staff_active(v_mgr_id, false);
  perform public.sync_unified_monthly_payroll('2027-02-01'::date);

  if exists (select 1 from public.ledger_staff_txns where person_id = v_mgr_id and salary_month = '2027-02-01'::date) then
    raise exception 'Deactivated manager must not receive future auto salary';
  end if;

  -- Soft-delete staff via TOTP (keeps ALL historical txns & totals intact)
  perform public.ul_delete_ledger_entry('staff_person', v_staff_id);
  perform public.sync_unified_monthly_payroll('2027-03-01'::date);
  if (select deleted_at is null or is_active from public.ledger_staff where id = v_staff_id) then
    raise exception 'Expected soft-deleted staff to have is_active=false and deleted_at set';
  end if;
  if exists (select 1 from public.ledger_staff_txns where person_id = v_staff_id and salary_month = '2027-03-01'::date) then
    raise exception 'Soft-deleted staff must not receive future auto salary';
  end if;
  if (select total_staff_paid_paisa from public.v_company_box_dashboard) <> v_paid_before
     or (select company_cash_balance_paisa from public.v_company_box_dashboard) <> v_cash_before then
    raise exception 'Staff soft-delete must NOT alter historical staff paid totals or cash balance';
  end if;
  if (select (ul_get_monthly_audit(date_trunc('month', app.today_dhaka())::date)->'profit_merge'->>'salaries_paid_paisa')::bigint) <> 1000000 then
    raise exception 'Monthly Audit must preserve historical paid salary after staff soft-delete';
  end if;

  -- TOTP-authenticated delete of completed work cleanly deletes work & linked txns
  perform public.ul_delete_ledger_entry('work', v_work_id);
end $$;

select extensions.is(
  (select count(*)::integer from public.ledger_staff_txns where person_id = (select id from public.ledger_staff where full_name = 'Kamrul Staff' limit 1)),
  4,
  'Soft-deleted staff retains all 4 historical staff ledger transactions untouched (Jan+Feb+2 payments)'
);
select extensions.is(
  (select count(*)::integer from public.ledger_works where title = 'Gulshan Setup v2'),
  0,
  'TOTP-authorized delete removes work cleanly'
);

-- ERP v4 Checks: Owner Address, Profile Update, Direct Delete Block, Deactivate & TOTP Soft-Delete (Zero txn impact)
select extensions.is(
  (select address from public.v_owner_ledger_summary where name = 'Test Owner A' limit 1),
  'Gulshan-1, Dhaka',
  'Owner address stored and exposed via v_owner_ledger_summary'
);
select extensions.throws_ok(
  $$delete from public.ledger_owners where name = 'Test Owner B'$$,
  '42501',
  null,
  'Direct SQL DELETE on ledger_owners blocked from authenticated role'
);

do $$
declare
  v_ob_id uuid;
  v_cash_before bigint;
  v_ob_txns_before integer;
begin
  select id into v_ob_id from public.ledger_owners where name = 'Test Owner B' limit 1;
  select company_cash_balance_paisa into v_cash_before from public.v_company_box_dashboard;
  select count(*)::integer into v_ob_txns_before from public.ledger_owner_txns where owner_id = v_ob_id;

  perform public.ul_update_owner_profile(v_ob_id, 'Test Owner B Updated', '01799999999', 'Banani, Dhaka', 'Partner B');
  if (select address from public.v_owner_ledger_summary where id = v_ob_id) <> 'Banani, Dhaka' then
    raise exception 'Expected updated Owner B address = Banani, Dhaka';
  end if;

  perform public.ul_set_owner_active(v_ob_id, false);
  if (select is_active from public.ledger_owners where id = v_ob_id) then
    raise exception 'Expected Owner B to be deactivated';
  end if;

  perform public.ul_delete_ledger_entry('owner_person', v_ob_id);
  if (select deleted_at is null or is_active from public.ledger_owners where id = v_ob_id) then
    raise exception 'Expected soft-deleted Owner B to have is_active=false and deleted_at set';
  end if;
  if (select company_cash_balance_paisa from public.v_company_box_dashboard) <> v_cash_before then
    raise exception 'Owner soft-delete must NOT change Company Cash Box balance';
  end if;
  if (select count(*)::integer from public.ledger_owner_txns where owner_id = v_ob_id) <> v_ob_txns_before then
    raise exception 'Owner soft-delete must retain all historical owner transactions';
  end if;
end $$;

select extensions.is(
  (select count(*)::integer from public.v_owner_ledger_summary where name = 'Test Owner B Updated' and deleted_at is null),
  0,
  'Soft-deleted owner excluded when filtering active deleted_at is null directory'
);
select extensions.is(
  (select count(*)::integer from public.ledger_owner_txns where owner_id = (select id from public.ledger_owners where name = 'Test Owner B Updated' limit 1)),
  5,
  'Soft-deleted owner retains all 5 historical txns (capital + 2 salary splits + box draw + paid bill)'
);

-- ERP v5 Free-Tier Backup Check: Full JSON snapshot includes all 7 ledger_* tables
select extensions.is(
  (
    select (
      (b->'tables' ? 'ledger_owners')
      and (b->'tables' ? 'ledger_owner_txns')
      and (b->'tables' ? 'ledger_staff')
      and (b->'tables' ? 'ledger_staff_txns')
      and (b->'tables' ? 'ledger_works')
      and (b->'tables' ? 'ledger_work_txns')
      and (b->'tables' ? 'ledger_bills_expenses')
      and ((b->'counts'->>'ledger_owners')::integer = 2)
    )
    from public.ul_export_full_backup() as b
  ),
  true,
  'ul_export_full_backup returns full JSON backup covering all 7 unified ledger tables'
);

-- ERP v6 Checks: Owner Lifetime Given/Taken + Direct Spend + Guest Post-Setup Read-Only Check
select extensions.is(
  (select total_deposited_paisa from public.v_owner_ledger_summary where name = 'Test Owner B Updated' limit 1),
  600000::bigint,
  'Owner lifetime deposited total tracks 600000'
);
select extensions.is(
  (select total_lifetime_withdrawn_paisa from public.v_owner_ledger_summary where name = 'Test Owner B Updated' limit 1),
  300000::bigint,
  'Owner lifetime withdrawn total tracks both owner-bal + company-box draws (300000)'
);
select extensions.is(
  (select total_direct_spend_paisa from public.v_owner_ledger_summary where name = 'Test Owner B Updated' limit 1),
  600000::bigint,
  'Owner direct spend tracks company outlays separately from personal draws'
);

-- Task 6 Math Parity: Dashboard and Monthly Audit staff paid/advances totals match identically
select extensions.is(
  (select total_staff_paid_paisa from public.v_company_box_dashboard),
  (public.ul_get_monthly_audit(date_trunc('month', app.today_dhaka())::date)->'profit_merge'->>'salaries_paid_paisa')::bigint,
  'Dashboard and Monthly Audit total staff paid match cleanly'
);

set local role anon;
select extensions.lives_ok(
  $$select * from public.app_releases$$,
  'Anon / app can query active public.app_releases feed'
);
select extensions.lives_ok(
  $$select * from public.app_release_patches$$,
  'Anon / app can query binary delta patches feed'
);
select extensions.throws_ok(
  $$insert into public.app_releases (version_code, version_name, apk_url) values (99, '9.9.9', 'https://evil.test/a.apk')$$,
  '42501',
  null,
  'Anon blocked from inserting into public.app_releases'
);
select extensions.throws_ok(
  $$insert into public.app_release_patches (release_id, abi, from_version_code, from_apk_sha256, patch_url, patch_sha256, patch_size_bytes) values ('00000000-0000-0000-0000-000000000000', 'arm64-v8a', 1, 'abc', 'https://evil.test/p.bsdiff', 'def', 100)$$,
  '42501',
  null,
  'Anon blocked from inserting into public.app_release_patches'
);
select extensions.throws_ok(
  $$update public.ledger_owners set name = 'Hacked'$$,
  '42501',
  null,
  'Guest (anon) blocked from UPDATE on ledger_owners'
);
select extensions.throws_ok(
  $$select public.ul_delete_ledger_entry('owner_person', '00000000-0000-0000-0000-000000000000')$$,
  '42501',
  null,
  'Guest (anon) blocked from TOTP delete RPC'
);

select * from extensions.finish();
rollback;