-- =============================================================================
-- SKS MANAGEMENT — Phase 5 pgTAP Tests:
-- Payroll Proration, Advances, Self-Pay Block, Self-Approval Block, Co-Owner
-- Enforcement, Edit Gate Grants, Void Reversal & Governance RPCs.
-- Runs inside BEGIN ... ROLLBACK so DB state remains spotless.
-- =============================================================================

begin;

set local search_path = public, extensions, app;

select plan(16);

do $$
declare
  v_admin_id uuid := '11111111-1111-4111-8111-111111111101';
  v_owner_a  uuid := '11111111-1111-4111-8111-111111111102';
  v_owner_b  uuid := '11111111-1111-4111-8111-111111111103';
  v_mgr_id   uuid := '11111111-1111-4111-8111-111111111104';
  v_staff_a  uuid := '11111111-1111-4111-8111-111111111105';
  v_cash_w   uuid;
  v_set_2    uuid := '22222222-2222-4222-8222-222222222201';
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  values
    (v_admin_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p5admin@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_owner_a,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p5ownera@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_owner_b,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p5ownerb@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_mgr_id,   '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p5mgr@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now()),
    (v_staff_a,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p5staffa@test.sks', 'x', now(), '{"provider":"email"}', '{}', now(), now());

  insert into public.profiles (id, staff_code, full_name, role, designation, phone, email, status)
  values
    (v_admin_id, 'P5-ADM-1', 'P5 Admin', 'super_admin', 'Root Admin', '01700000101', 'p5admin@test.sks', 'active'),
    (v_owner_a,  'P5-OWN-1', 'Lemon Owner', 'owner', 'Managing Partner', '01700000102', 'p5ownera@test.sks', 'active'),
    (v_owner_b,  'P5-OWN-2', 'Partner B', 'owner', 'Co-Owner', '01700000103', 'p5ownerb@test.sks', 'active'),
    (v_mgr_id,   'P5-MGR-1', 'Site Manager', 'manager', 'Site Manager', '01700000104', 'p5mgr@test.sks', 'active'),
    (v_staff_a,  'P5-STF-1', 'Staff A', 'staff', 'Technician', '01700000105', 'p5staffa@test.sks', 'active');

  insert into public.salary_rates (profile_id, monthly_rate_paisa, effective_from)
  values
    (v_mgr_id,  3000000, '2026-01-01'),
    (v_staff_a, 2800000, '2026-01-01'); -- 28,000.00 -> Feb 2026 = 1,000.00/day

  insert into public.equity_share_sets (id, effective_from, notes)
  values (v_set_2, '2026-01-01', '50/50 baseline');

  insert into public.equity_shares (share_set_id, owner_id, basis_points, sort_order)
  values
    (v_set_2, v_owner_a, 5000, 1),
    (v_set_2, v_owner_b, 5000, 2);

  select id into v_cash_w from public.wallets where name = 'Main Cash';
  insert into public.manager_permissions (profile_id, allowed_wallet_id, max_payout_paisa)
  values (v_mgr_id, v_cash_w, 1000000);

  insert into public.wallet_entries (wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id)
  values (v_cash_w, '2026-02-01', 'in', 10000000, 'opening', gen_random_uuid(), 'Seed 100k', v_admin_id);

  insert into public.party_entries (person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id)
  values
    (v_owner_a, '2026-02-01', 'owner_company_b', 2000000, 'opening_balance', gen_random_uuid(), 'Owner A reserve', v_admin_id);
end $$;

-- Sign in Super Admin (desktop aal2), Owner A (mobile), Owner B (desktop), Manager (mobile)
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111101', 'session_id', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1', 'role', 'authenticated', 'aal', 'aal2')::text, true);
set local role authenticated;
select ok((select is_active from public.register_device_session('desktop', 'super_admin', 'fp-p5-adm', 'Admin Web')), 'Super Admin session registered');

select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111102', 'session_id', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok((select is_active from public.register_device_session('mobile', 'owner', 'fp-p5-oa', 'Owner A Phone')), 'Owner A session registered');

select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111103', 'session_id', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb3', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok((select is_active from public.register_device_session('desktop', 'owner', 'fp-p5-ob', 'Owner B PC')), 'Owner B session registered');

select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111104', 'session_id', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb4', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select ok((select is_active from public.register_device_session('mobile', 'manager', 'fp-p5-mgr', 'Manager Phone')), 'Manager session registered');

-- 1. Manager cannot pay self or give self advance
select throws_ok(
  $$select public.give_advance(gen_random_uuid(), '11111111-1111-4111-8111-111111111104', (select id from public.wallets where name = 'Main Cash'), '2026-02-10', 100000, 'Self adv')$$,
  'P0001',
  'SELF_PAY_FORBIDDEN: Cannot issue advance to self',
  'Manager cannot give advance to self'
);

select throws_ok(
  $$select public.execute_payout(gen_random_uuid(), '11111111-1111-4111-8111-111111111104', (select id from public.wallets where name = 'Main Cash'), '2026-02-10', 'salary', 100000, 0, 'Cash', 'Self payout')$$,
  'P0001',
  'SELF_PAY_FORBIDDEN: Cannot pay self',
  'Manager cannot execute payout to self'
);

-- 2. Manager advance >= threshold (10,000) triggers pending_approval
do $$
declare
  v_adv jsonb;
  v_cash_w uuid;
begin
  select id into v_cash_w from public.wallets where name = 'Main Cash';
  v_adv := public.give_advance(gen_random_uuid(), '11111111-1111-4111-8111-111111111105', v_cash_w, '2026-02-10', 1200000, 'Big advance');
  if (v_adv->>'status') <> 'pending_approval' then
    raise exception 'Expected pending_approval on >= 10k manager advance, got %', v_adv->>'status';
  end if;
end $$;
select ok(true, 'Manager advance >= 10,000 triggers pending_approval');

-- 3. Owner A runs February 2026 prorated payroll (14 of 28 days of 28,000 = 14,000 + 2,000 bonus = 16,000)
select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111102', 'session_id', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2', 'role', 'authenticated', 'aal', 'aal1')::text, true);
select is(
  (select (public.run_payroll(gen_random_uuid(), '11111111-1111-4111-8111-111111111105', '2026-02-01', 14, 200000, 0, 'Half month Feb')->>'gross_accrued_paisa')::bigint),
  1600000::bigint,
  'February proration (14/28 of 28,000 + 2,000 bonus = 16,000)'
);

-- 4. Duplicate payroll accrual in same month blocked
select throws_ok(
  $$select public.run_payroll(gen_random_uuid(), '11111111-1111-4111-8111-111111111105', '2026-02-01', 14, 0, 0, 'Duplicate')$$,
  '23505',
  null,
  'Duplicate payroll accrual in same month blocked by unique index'
);

-- 5. Owner A approves Manager advance request (cannot self-approve, Owner A approves cleanly)
do $$
declare
  v_app_id uuid;
begin
  select id into v_app_id from public.approvals where entity_type = 'advance' and status = 'pending' limit 1;
  perform public.decide_approval(v_app_id, 'approved', 'Approved by Owner A');
end $$;
select is(
  (select remaining_advance_paisa from public.v_staff_financials where profile_id = '11111111-1111-4111-8111-111111111105'),
  1200000::bigint,
  'Approved pending advance posts to staff_advance ledger'
);

-- 6. Owner A drawing enters pending_approval; Owner A cannot self-approve; Super Admin blocked when >1 owners; Owner B approves cleanly
do $$
declare
  v_cash_w uuid;
  v_tx jsonb;
  v_app_id uuid;
begin
  select id into v_cash_w from public.wallets where name = 'Main Cash';
  v_tx := public.record_drawing(gen_random_uuid(), '11111111-1111-4111-8111-111111111102', v_cash_w, '2026-02-15', 500000, 'Owner A self draw');
  if (v_tx->>'status') <> 'pending_approval' then
    raise exception 'Expected self-drawing to require co-owner approval';
  end if;
  select id into v_app_id from public.approvals where entity_type = 'drawing' and entity_id = (v_tx->>'id')::uuid;

  -- Self approval forbidden
  begin
    perform public.decide_approval(v_app_id, 'approved', 'Try self');
    raise exception 'Self approval should fail';
  exception when sqlstate 'P0001' then
    if sqlerrm not like '%SELF_APPROVAL_FORBIDDEN%' then raise; end if;
  end;

  -- Super Admin blocked on drawing when multiple active owners exist
  perform set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111101', 'session_id', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1', 'role', 'authenticated', 'aal', 'aal2')::text, true);
  begin
    perform public.decide_approval(v_app_id, 'approved', 'Admin try draw');
    raise exception 'Admin should not decide multi-owner drawing';
  exception when sqlstate 'P0001' then
    if sqlerrm not like '%CO_OWNER_REQUIRED%' then raise; end if;
  end;

  -- Co-owner B approves drawing
  perform set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111103', 'session_id', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb3', 'role', 'authenticated', 'aal', 'aal1')::text, true);
  perform public.decide_approval(v_app_id, 'approved', 'Co-owner approved');
end $$;
select is(
  (select total_drawings_paisa from public.v_owner_position where owner_id = '11111111-1111-4111-8111-111111111102'),
  500000::bigint,
  'Co-owner approved drawing deducts from Owner Account B'
);

-- 7. Service-role issue_edit_grant + apply_financial_edit void reversal test on expenses
do $$
declare
  v_cash_w uuid;
  v_sec uuid;
  v_exp_id uuid;
  v_token text := 'p5-edit-token-hex';
  v_payload jsonb := '{"status":"voided"}'::jsonb;
  v_grant jsonb;
  v_before_w bigint;
  v_after_w bigint;
begin
  select id into v_cash_w from public.wallets where name = 'Main Cash';
  select id into v_sec from public.expense_sectors limit 1;

  select balance_paisa into v_before_w from public.v_wallet_balances where wallet_id = v_cash_w;

  v_exp_id := (public.save_expense(
    gen_random_uuid(), 'Mistyped Fuel', null, v_sec, 'Pump', '2026-02-18',
    'operating', 250000, jsonb_build_array(jsonb_build_object('funder_type', 'wallet', 'wallet_id', v_cash_w, 'amount_paisa', 250000))
  )->>'id')::uuid;

  reset role;
  v_grant := public.issue_edit_grant(
    '11111111-1111-4111-8111-111111111103',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb3',
    'expenses',
    v_exp_id,
    v_payload,
    encode(extensions.digest(v_token, 'sha256'), 'hex'),
    120
  );

  set local role authenticated;
  perform public.apply_financial_edit(v_token, 'expenses', v_exp_id, v_payload, 'Entered wrong amount on voucher, voiding');

  select balance_paisa into v_after_w from public.v_wallet_balances where wallet_id = v_cash_w;
  if v_before_w <> v_after_w then
    raise exception 'Expected wallet balance restored (%) after voiding expense, got %', v_before_w, v_after_w;
  end if;
end $$;
select ok(true, 'issue_edit_grant + apply_financial_edit voids expense and reverses wallet ledger cleanly');

-- 8. Governance RPCs: set_salary_rate, set_manager_permissions, set_approval_threshold
select is(
  (select monthly_rate_paisa from public.set_salary_rate('11111111-1111-4111-8111-111111111105', '2026-03-01', 3100000, 'Annual increment')),
  3100000::bigint,
  'Owner updates salary_rates for future effective month'
);

select is(
  (select can_issue_payouts from public.set_manager_permissions('11111111-1111-4111-8111-111111111104', true, true, true, true, false, 500000, null)),
  false,
  'Owner restricts manager payout permission cleanly'
);

-- Owner cannot alter approval threshold; Super Admin AAL2 can
select throws_ok(
  $$select public.set_approval_threshold('expense', 500000, 'Lower threshold')$$,
  'P0001',
  'FORBIDDEN: Only Super Admin (AAL2) can change approval thresholds',
  'Owner blocked from changing Super Admin approval threshold'
);

select set_config('request.jwt.claims', jsonb_build_object('sub', '11111111-1111-4111-8111-111111111101', 'session_id', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1', 'role', 'authenticated', 'aal', 'aal2')::text, true);
select is(
  (select threshold_paisa from public.set_approval_threshold('expense', 500000, 'Tighten approval limit')),
  500000::bigint,
  'Super Admin (AAL2) updates approval_thresholds cleanly'
);

select * from finish();
do $$
begin
  if extensions.num_failed() > 0 or extensions._get('curr_test') <> 16 then
    raise exception 'Phase 5 pgTAP failed: % of % failed', extensions.num_failed(), extensions._get('curr_test');
  end if;
end $$;
select extensions._get('curr_test') as tests_run, extensions.num_failed() as failed_count;
rollback;
