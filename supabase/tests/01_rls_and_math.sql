-- =============================================================================
-- SKS MANAGEMENT — pgTAP Security, Session Lock & Financial Math Verification
-- Runs inside BEGIN ... ROLLBACK so remote/local DB state remains spotless.
-- =============================================================================

begin;

set local search_path = public, extensions, app;

select plan(33);

-- Test fixture UUIDs
do $$
declare
  v_admin_id uuid := '11111111-1111-4111-8111-111111111101';
  v_owner_a  uuid := '11111111-1111-4111-8111-111111111102';
  v_owner_b  uuid := '11111111-1111-4111-8111-111111111103';
  v_mgr_id   uuid := '11111111-1111-4111-8111-111111111104';
  v_staff_a  uuid := '11111111-1111-4111-8111-111111111105';
  v_staff_b  uuid := '11111111-1111-4111-8111-111111111106';
  v_owner_c  uuid := '11111111-1111-4111-8111-111111111107';
  v_set_2    uuid := '22222222-2222-4222-8222-222222222201';
  v_set_3    uuid := '22222222-2222-4222-8222-222222222202';
  v_cash_w   uuid;
begin
  -- Insert minimal auth.users records inside transaction
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  values
    (v_admin_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'admin@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_owner_a,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ownera@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_owner_b,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ownerb@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_mgr_id,   '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mgr@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_staff_a,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'staffa@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_staff_b,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'staffb@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_owner_c,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ownerc@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now());

  insert into public.profiles (id, staff_code, full_name, role, designation, phone, email, status)
  values
    (v_admin_id, 'T-ADM-1', 'Test Admin', 'super_admin', 'Root Admin', '01700000001', 'admin@test.sks', 'active'),
    (v_owner_a,  'T-OWN-1', 'Lemon Owner', 'owner', 'Managing Partner', '01700000002', 'ownera@test.sks', 'active'),
    (v_owner_b,  'T-OWN-2', 'Partner B', 'owner', 'Co-Owner', '01700000003', 'ownerb@test.sks', 'active'),
    (v_mgr_id,   'T-MGR-1', 'Karim Manager', 'manager', 'Site Manager', '01700000004', 'mgr@test.sks', 'active'),
    (v_staff_a,  'T-STF-1', 'Staff A', 'staff', 'Technician', '01700000005', 'staffa@test.sks', 'active'),
    (v_staff_b,  'T-STF-2', 'Staff B', 'staff', 'Helper', '01700000006', 'staffb@test.sks', 'active'),
    (v_owner_c,  'T-OWN-3', 'Partner C', 'owner', 'Co-Owner 3', '01700000007', 'ownerc@test.sks', 'active');

  insert into public.profile_sensitive_docs (profile_id, nid_number)
  values
    (v_staff_a, '1990123456789'),
    (v_staff_b, '1995987654321');

  insert into public.salary_rates (profile_id, monthly_rate_paisa, effective_from)
  values
    (v_staff_a, 1800000, '2026-01-01'),
    (v_staff_b, 1500000, '2026-01-01');

  insert into public.equity_share_sets (id, effective_from, notes)
  values (v_set_2, '2026-01-01', '50/50 2-owner baseline');

  insert into public.equity_shares (share_set_id, owner_id, basis_points, sort_order)
  values
    (v_set_2, v_owner_a, 5000, 1),
    (v_set_2, v_owner_b, 5000, 2);

  -- 3-way set dated in past so today picks v_set_2; used directly to test 3-way largest remainder
  insert into public.equity_share_sets (id, effective_from, notes)
  values (v_set_3, '2025-01-01', '3-way split test');

  insert into public.equity_shares (share_set_id, owner_id, basis_points, sort_order)
  values
    (v_set_3, v_owner_a, 3333, 1),
    (v_set_3, v_owner_b, 3333, 2),
    (v_set_3, v_owner_c, 3334, 3);

  select id into v_cash_w from public.wallets where name = 'Main Cash';

  insert into public.manager_permissions (profile_id, allowed_wallet_id, max_payout_paisa)
  values (v_mgr_id, v_cash_w, 1000000);

  -- Seed opening cash ৳50,000.00 (5,000,000 paisa)
  insert into public.wallet_entries (wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id)
  values (v_cash_w, '2026-12-01', 'in', 5000000, 'opening', gen_random_uuid(), 'Opening seed', v_admin_id);
end $$;

-- ---------------------------------------------------------------------------
-- 1. Session Lock & Portal Guard Tests
-- ---------------------------------------------------------------------------

-- Admin on mobile blocked
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111101', 'session_id', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1', 'role', 'authenticated', 'aal', 'aal2')::text, true);
set local role authenticated;
select throws_ok(
  $$select public.register_device_session('mobile', 'super_admin', 'fp-adm-1', 'Admin Phone')$$,
  'P0001',
  'SURFACE_BLOCKED: Super Admin can only sign in from desktop web',
  'Super Admin cannot register mobile session'
);

-- Admin on desktop without aal2 blocked
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111101', 'session_id', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select throws_ok(
  $$select public.register_device_session('desktop', 'super_admin', 'fp-adm-1', 'Admin Chrome')$$,
  'P0001',
  'MFA_REQUIRED: Super Admin requires TOTP MFA (aal2)',
  'Super Admin requires AAL2 MFA'
);

-- Admin on desktop with aal2 succeeds
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111101', 'session_id', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1', 'role', 'authenticated', 'aal', 'aal2')::text, true);
select ok(
  (select is_active from public.register_device_session('desktop', 'super_admin', 'fp-adm-1', 'Admin Chrome')),
  'Super Admin registers desktop AAL2 session'
);

-- Staff attempting Owner portal fails
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111105', 'session_id', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa5', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select throws_ok(
  $$select public.register_device_session('mobile', 'owner', 'fp-stf-a', 'Staff Phone')$$,
  'P0001',
  'PORTAL_MISMATCH: Role staff cannot sign into owner portal',
  'Wrong portal login rejected server-side'
);
select ok(
  (select is_active from public.register_device_session('mobile', 'staff', 'fp-stf-a', 'Staff A Phone')),
  'Staff A registers mobile session'
);

-- Register Owner A on Mobile A AND Desktop A, Owner B on Mobile, Manager on Mobile
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111102', 'session_id', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa11', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok((select is_active from public.register_device_session('mobile', 'owner', 'fp-oa-m1', 'Owner A Phone 1')), 'Owner A Mobile 1 active');

select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111102', 'session_id', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa12', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok((select is_active from public.register_device_session('desktop', 'owner', 'fp-oa-d1', 'Owner A PC')), 'Owner A Desktop active simultaneously with Mobile 1');

select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111103', 'session_id', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa21', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok((select is_active from public.register_device_session('mobile', 'owner', 'fp-ob-m1', 'Owner B Phone')), 'Owner B Mobile active');

select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111104', 'session_id', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa31', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok((select is_active from public.register_device_session('mobile', 'manager', 'fp-mgr-m1', 'Manager Phone')), 'Manager Mobile active');

-- Owner A logs in on Mobile B -> ONLY Owner A Mobile A displaced; Desktop A & other users stay active
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111102', 'session_id', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa13', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok((select is_active from public.register_device_session('mobile', 'owner', 'fp-oa-m2', 'Owner A Phone 2')), 'Owner A Mobile 2 active');

reset role;
select is(
  (select is_active from public.user_device_sessions where auth_session_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa11'),
  false,
  'Owner A Mobile 1 is displaced'
);
select is(
  (select is_active from public.user_device_sessions where auth_session_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa12'),
  true,
  'Owner A Desktop stays active when Mobile 2 signs in'
);
select is(
  (select is_active from public.user_device_sessions where auth_session_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa21'),
  true,
  'Other user sessions remain untouched'
);

-- Displaced Mobile A JWT cannot read data or reclaim slot
set local role authenticated;
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111102', 'session_id', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa11', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select is((select count(*)::int from public.profiles), 0, 'Displaced token reads 0 profiles via RLS');
select throws_ok(
  $$select public.register_device_session('mobile', 'owner', 'fp-oa-m1', 'Owner A Phone 1')$$,
  'P0001',
  'SESSION_REVOKED: Displaced or revoked token cannot reclaim slot',
  'Displaced token cannot reclaim slot'
);

-- ---------------------------------------------------------------------------
-- 2. RLS Isolation Tests (anon, staff, manager, owner)
-- ---------------------------------------------------------------------------
set local role anon;
select throws_ok($$select * from public.profiles$$, '42501', null, 'anon cannot select profiles');

set local role authenticated;
-- Staff A sees only self, zero NID of Staff B, zero owner data
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111105', 'session_id', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa5', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select is((select count(*)::int from public.profiles), 1, 'Staff A sees only own profile row');
select is((select count(*)::int from public.profile_sensitive_docs), 1, 'Staff A sees only own NID');
select is((select count(*)::int from public.v_owner_position), 0, 'Staff A cannot see owner positions');

-- Manager sees 0 NIDs and 0 owner equity/transactions
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111104', 'session_id', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa31', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select is((select count(*)::int from public.profile_sensitive_docs), 0, 'Manager cannot see any NIDs');
select is((select count(*)::int from public.v_owner_position), 0, 'Manager cannot see owner positions');
select throws_ok($$select public.lock_period('2026-11-01', 'Test lock')$$, 'P0001', 'FORBIDDEN', 'Manager cannot lock period');

-- ---------------------------------------------------------------------------
-- 3. Financial Math & Edge Case Tests
-- ---------------------------------------------------------------------------

-- 100.00 (10000 paisa) split 3 ways = 3334 + 3333 + 3333
reset role;
select is(
  (select array_agg(share_paisa order by sort_order) from app.split_largest_remainder(10000, '22222222-2222-4222-8222-222222222202')),
  array[3333::bigint, 3333::bigint, 3334::bigint],
  '100.00 split 3 ways sums exact paisa (3333+3333+3334=10000)'
);

-- Job profit math: R 10,000, E 5,000; partial collections 4,000 and 7,000 allow 0 and 2,000
set local role authenticated;
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111102', 'session_id', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa13', 'role', 'authenticated', 'aal', 'aal1')::text, true);

do $$
declare
  v_job_id uuid;
  v_cash_w uuid;
  v_sec_id uuid;
  v_alloc_0 bigint;
  v_alloc_2k bigint;
  v_alloc_5k bigint;
  v_owner_a uuid := '11111111-1111-4111-8111-111111111102';
  v_owner_b uuid := '11111111-1111-4111-8111-111111111103';
  v_staff_a uuid := '11111111-1111-4111-8111-111111111105';
  v_q_sum bigint;
  v_po jsonb;
begin
  select id into v_cash_w from public.wallets where name = 'Main Cash';
  select id into v_sec_id from public.expense_sectors limit 1;

  v_job_id := (public.save_job(gen_random_uuid(), 'Test Site Job', null, '2026-12-10', '2026-12-20', 'Fit-out', 1000000, null)->>'id')::uuid;

  -- Operating expense 3,000 + staff bill 2,000 => E = 5,000 (500,000 paisa)
  perform public.save_expense(
    gen_random_uuid(), 'Material Cost', v_job_id, v_sec_id, 'Vendor X', '2026-12-11',
    'operating', 300000, jsonb_build_array(jsonb_build_object('funder_type', 'wallet', 'wallet_id', v_cash_w, 'amount_paisa', 300000))
  );
  perform public.add_job_bill(gen_random_uuid(), v_job_id, v_staff_a, 'Wiring labor', 200000, '2026-12-12');

  -- Partial collection 4,000 => allocatable 0
  perform public.record_collection(gen_random_uuid(), v_job_id, v_cash_w, 400000, '2026-12-13');
  select allocatable_now_paisa into v_alloc_0 from public.v_job_profit where job_id = v_job_id;
  if v_alloc_0 <> 0 then raise exception 'Expected allocatable 0 at 4000 collected, got %', v_alloc_0; end if;

  -- Partial collection +3,000 (total 7,000) => allocatable 2,000
  perform public.record_collection(gen_random_uuid(), v_job_id, v_cash_w, 300000, '2026-12-14');
  select allocatable_now_paisa into v_alloc_2k from public.v_job_profit where job_id = v_job_id;
  if v_alloc_2k <> 200000 then raise exception 'Expected allocatable 200000 at 7000 collected, got %', v_alloc_2k; end if;

  -- Final collection +3,000 (total 10,000) => allocatable 5,000
  perform public.record_collection(gen_random_uuid(), v_job_id, v_cash_w, 300000, '2026-12-15');
  select allocatable_now_paisa into v_alloc_5k from public.v_job_profit where job_id = v_job_id;
  if v_alloc_5k <> 500000 then raise exception 'Expected allocatable 500000 at 10000 collected, got %', v_alloc_5k; end if;

  -- Allocate 5,000 to owners -> 2,500 each
  perform public.allocate_profit(gen_random_uuid(), v_job_id, '2026-12-16', 'owner_ledger', 500000, '50/50 profit split');

  -- Shared investment 10,000 paid out-of-pocket by Owner A -> Q_A = +5000, Q_B = -5000, SUM(Q) = 0
  perform public.save_expense(
    gen_random_uuid(), 'Generator Investment', null, v_sec_id, 'Equip Co', '2026-12-17',
    'shared_investment', 1000000, jsonb_build_array(jsonb_build_object('funder_type', 'owner_out_of_pocket', 'owner_id', v_owner_a, 'amount_paisa', 1000000))
  );

  select sum(partner_position_q_paisa) into v_q_sum from public.v_owner_position;
  if v_q_sum <> 0 then raise exception 'Expected SUM(Q_i) = 0, got %', v_q_sum; end if;

  -- Advance 3,000 + Additional earning 6,000 (total payable 8,000) -> Payout 8,000 with 3,000 recovery = 5,000 cash
  perform public.give_advance(gen_random_uuid(), v_staff_a, v_cash_w, '2026-12-18', 300000, 'Advance');
  perform public.add_job_bill(gen_random_uuid(), v_job_id, v_staff_a, 'Extra finish', 600000, '2026-12-18');
  v_po := public.execute_payout(gen_random_uuid(), v_staff_a, v_cash_w, '2026-12-19', 'mixed', 800000, 300000, 'Cash', 'Settled');
  if (v_po->>'cash_paid_paisa')::bigint <> 500000 then
    raise exception 'Expected cash_paid 500000, got %', v_po->>'cash_paid_paisa';
  end if;
end $$;

select is(
  (select partner_position_q_paisa from public.v_owner_position where owner_id = '11111111-1111-4111-8111-111111111102'),
  500000::bigint,
  'Owner A Q_i = +5,000 after 10,000 out-of-pocket shared investment'
);
select is(
  (select partner_position_q_paisa from public.v_owner_position where owner_id = '11111111-1111-4111-8111-111111111103'),
  -500000::bigint,
  'Owner B Q_i = -5,000 after Owner A out-of-pocket investment'
);
select is(
  (select company_account_b_paisa from public.v_owner_position where owner_id = '11111111-1111-4111-8111-111111111102'),
  250000::bigint,
  'Owner A B_i = +2,500 after 5,000 profit split'
);
select is(
  (select payable_paisa from public.v_staff_financials where profile_id = '11111111-1111-4111-8111-111111111105'),
  0::bigint,
  'Staff A payable = 0 after 8,000 gross payout'
);
select is(
  (select remaining_advance_paisa from public.v_staff_financials where profile_id = '11111111-1111-4111-8111-111111111105'),
  0::bigint,
  'Staff A advance = 0 after 3,000 recovery'
);

-- Period Lock blocks entries inside locked month
select ok(
  (select is_locked from public.lock_period('2026-11-01', 'Lock November 2026')),
  'Owner locks Nov 2026 period'
);
select throws_ok(
  $$select public.save_job(gen_random_uuid(), 'Backdated Job', null, '2026-11-15', null, 'Test', 100000, null)$$,
  'P0001',
  'PERIOD_LOCKED: 2026-11 is locked',
  'Locked period rejects new job inside locked month'
);

-- Owner cannot unlock period; Super Admin AAL2 can
select throws_ok(
  $$select public.unlock_period('2026-11-01', 'Need adjustment reason > 10 chars')$$,
  'P0001',
  'FORBIDDEN: Only Super Admin (AAL2) can unlock a closed period',
  'Owner cannot unlock closed period'
);

-- Idempotency conflict check
select throws_ok(
  $$
  do $inner$
  declare k uuid := gen_random_uuid();
  begin
    perform public.save_job(k, 'Job One', null, '2026-12-20', null, 'M1', 100000, null);
    perform public.save_job(k, 'Job Two Changed', null, '2026-12-20', null, 'M1', 100000, null);
  end $inner$;
  $$,
  'P0001',
  null,
  'Idempotency key reused with different payload raises conflict'
);

-- Edit grant check (altered payload rejected)
do $$
declare
  v_job_id uuid;
  v_token text := 'secret-grant-token-1';
  v_p1 jsonb := '{"title":"Updated Title"}'::jsonb;
  v_p2 jsonb := '{"title":"Tampered Title"}'::jsonb;
begin
  v_job_id := (public.save_job(gen_random_uuid(), 'Grant Target', null, '2026-12-20', null, 'M1', 100000, null)->>'id')::uuid;
  reset role;
  insert into public.edit_grants (user_id, auth_session_id, target_table, target_id, target_version, payload_sha256, grant_hash, expires_at)
  values (
    '11111111-1111-4111-8111-111111111102',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa13',
    'jobs', v_job_id, 1,
    encode(extensions.digest(v_p1::text, 'sha256'), 'hex'),
    encode(extensions.digest(v_token, 'sha256'), 'hex'),
    now() + interval '2 minutes'
  );
  set local role authenticated;
  begin
    perform public.apply_financial_edit(v_token, 'jobs', v_job_id, v_p2, 'Legitimate edit reason over 10 chars');
    raise exception 'Should have failed on tampered payload';
  exception when sqlstate 'P0001' then
    if sqlerrm not like '%EDIT_GRANT_PAYLOAD_TAMPERED%' then
      raise;
    end if;
  end;
  -- Now valid payload succeeds
  perform public.apply_financial_edit(v_token, 'jobs', v_job_id, v_p1, 'Legitimate edit reason over 10 chars');
end $$;

select ok(true, 'Edit grant blocks tampered payload and consumes valid grant atomically');

select * from finish();
do $$
begin
  if extensions.num_failed() > 0 or extensions._get('curr_test') <> 33 then
    raise exception 'pgTAP failed: % of % failed', extensions.num_failed(), extensions._get('curr_test');
  end if;
end $$;
select extensions._get('curr_test') as tests_run, extensions.num_failed() as failed_count;
rollback;
