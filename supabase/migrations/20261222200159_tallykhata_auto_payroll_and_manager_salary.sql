-- =============================================================================
-- SKS MANAGEMENT — TallyKhata Auto 1st-of-Month Pending Payroll & Shared
-- Owner/Manager Salary Management
-- =============================================================================

-- 1. Enable pg_cron for automated 1st-of-month Asia/Dhaka payroll accrual
create extension if not exists pg_cron with schema pg_catalog;

-- 2. Extend notifications.category check constraint for pending salary alerts
alter table public.notifications
  drop constraint if exists notifications_category_check;

alter table public.notifications
  add constraint notifications_category_check
  check (category in (
    'payout_received',
    'pending_salary_staff',
    'pending_salary_alert',
    'salary_rate_updated',
    'approval_requested',
    'approval_decided',
    'overdue_receivable',
    'session_displaced',
    'edit_security_alert',
    'system'
  ));

-- 3. Append total_paid_paisa & latest_payroll_month to v_staff_financials
--    (Appends columns at end so dependent v_company_pnl stays intact)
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
  ), 0)::bigint as payable_paisa,
  coalesce((
    select sum(po.gross_settled_paisa)
    from public.payouts po
    where po.person_id = p.id
      and po.status = 'posted'
  ), 0)::bigint as total_paid_paisa,
  (
    select max(pa.payroll_month)
    from public.payroll_accruals pa
    where pa.person_id = p.id
      and pa.status = 'posted'
  ) as latest_payroll_month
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

-- 4. BDT formatting & Pending Salary Notification Helpers
create or replace function app.format_bdt_plain(p_paisa bigint)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when p_paisa < 0 then '-৳' || trim(to_char((abs(p_paisa)::numeric / 100.0), 'FM999,999,999,990.00'))
    else '৳' || trim(to_char((p_paisa::numeric / 100.0), 'FM999,999,999,990.00'))
  end;
$$;

create or replace function app.enqueue_salary_pending_notifications(
  p_person_id uuid,
  p_month date,
  p_amount_paisa bigint,
  p_accrual_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
  v_code text;
  v_month_label text;
  v_amt_text text;
  v_rec record;
begin
  if coalesce(p_amount_paisa, 0) <= 0 then
    return;
  end if;

  select full_name, staff_code into v_name, v_code
  from public.profiles
  where id = p_person_id;

  v_month_label := to_char(p_month, 'Mon YYYY');
  v_amt_text := app.format_bdt_plain(p_amount_paisa);

  -- 1) Employee notification: salary arrived as pending
  perform app.enqueue_notification(
    p_person_id,
    'pending_salary_staff',
    format('Pending Salary: %s', v_month_label),
    format('পেন্ডিং বেতন: %s', v_month_label),
    format('Your monthly salary of %s for %s is pending. It will be credited once paid by the company.', v_amt_text, v_month_label),
    format('%s মাসের নির্ধারিত বেতন %s আপনার অ্যাকাউন্টে পেন্ডিং হিসেবে যুক্ত হয়েছে — কোম্পানি পে করলে তা পরিশোধিত আয়ে যুক্ত হবে।', v_month_label, v_amt_text),
    'payroll_accrual',
    p_accrual_id,
    jsonb_build_object('payroll_month', p_month, 'amount_paisa', p_amount_paisa),
    true,
    true
  );

  -- 2) Notify all active Owners & Managers so salary managers stay alerted
  for v_rec in
    select id
    from public.profiles
    where role in ('owner', 'manager')
      and status = 'active'
      and id <> p_person_id
  loop
    perform app.enqueue_notification(
      v_rec.id,
      'pending_salary_alert',
      format('Pending Salary Alert: %s (%s)', coalesce(v_name, 'Employee'), coalesce(v_code, '')),
      format('বেতন পেন্ডিং নোটিফিকেশন: %s (%s)', coalesce(v_name, 'এমপ্লয়ি'), coalesce(v_code, '')),
      format('%s (%s) has pending salary of %s for %s.', coalesce(v_name, 'Employee'), coalesce(v_code, ''), v_amt_text, v_month_label),
      format('%s (%s)-এর %s মাসের %s বেতন পরিশোধের জন্য পেন্ডিং রয়েছে।', coalesce(v_name, 'এমপ্লয়ি'), coalesce(v_code, ''), v_month_label, v_amt_text),
      'payroll_accrual',
      p_accrual_id,
      jsonb_build_object('person_id', p_person_id, 'payroll_month', p_month, 'amount_paisa', p_amount_paisa),
      false,
      true
    );
  end loop;
end $$;

-- 5. Automated 1st-of-month Payroll Accrual (idempotent per person + month)
create or replace function app.run_scheduled_monthly_payroll(
  p_month date default date_trunc('month', app.today_dhaka())::date,
  p_notify boolean default true
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_month date := date_trunc('month', coalesce(p_month, app.today_dhaka()))::date;
  v_month_end date := (date_trunc('month', coalesce(p_month, app.today_dhaka())) + interval '1 month' - interval '1 day')::date;
  v_days integer := extract(day from (date_trunc('month', coalesce(p_month, app.today_dhaka())) + interval '1 month' - interval '1 day'))::integer;
  v_person record;
  v_rate bigint;
  v_acc public.payroll_accruals%rowtype;
  v_count integer := 0;
  v_uid uuid := (select auth.uid());
begin
  if app.period_is_locked(v_month) then
    return 0;
  end if;

  for v_person in
    select id, role
    from public.profiles
    where role in ('staff', 'manager')
      and status = 'active'
    order by staff_code asc
  loop
    if exists (
      select 1
      from public.payroll_accruals pa
      where pa.person_id = v_person.id
        and pa.payroll_month = v_month
        and pa.status = 'posted'
    ) then
      continue;
    end if;

    select sr.monthly_rate_paisa into v_rate
    from public.salary_rates sr
    where sr.profile_id = v_person.id
      and sr.effective_from <= v_month_end
    order by sr.effective_from desc
    limit 1;

    v_rate := coalesce(v_rate, 0);
    if v_rate <= 0 then
      continue;
    end if;

    insert into public.payroll_accruals (
      person_id, payroll_month, base_rate_paisa, calendar_days_in_month,
      worked_days, prorated_salary_paisa, bonus_paisa, manual_adjustment_paisa,
      gross_accrued_paisa, notes
    )
    values (
      v_person.id, v_month, v_rate, v_days, v_days,
      v_rate, 0, 0, v_rate, 'Auto 1st-of-month scheduled salary'
    )
    returning * into v_acc;

    insert into public.party_entries (
      person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id
    )
    values (
      v_person.id, v_month, 'staff_earning', v_rate,
      'payroll_accrual', v_acc.id, 'Monthly salary pending for ' || to_char(v_month, 'Mon YYYY'), v_uid
    );

    perform app.write_audit(
      'auto_monthly_payroll',
      'payroll_accrual',
      v_acc.id,
      'Scheduled 1st-of-month pending salary accrued',
      null,
      to_jsonb(v_acc)
    );

    if p_notify then
      perform app.enqueue_salary_pending_notifications(v_person.id, v_month, v_rate, v_acc.id);
    end if;

    v_count := v_count + 1;
  end loop;

  return v_count;
end $$;

create or replace function app.run_scheduled_monthly_payroll_on_first()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
begin
  if extract(day from app.today_dhaka())::integer = 1 then
    return app.run_scheduled_monthly_payroll(date_trunc('month', app.today_dhaka())::date, true);
  end if;
  return 0;
end $$;

-- Schedule pg_cron at 18:05 UTC daily (= 00:05 Asia/Dhaka); runs accrual on the 1st in Asia/Dhaka
do $$
begin
  perform cron.schedule(
    'sks-monthly-auto-payroll',
    '5 18 * * *',
    $cmd$select app.run_scheduled_monthly_payroll_on_first();$cmd$
  );
end $$;

-- 6. Public RPCs for Owner & Manager shared salary management
create or replace function public.sync_monthly_pending_payroll(
  p_month date default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role text;
  v_month date := date_trunc('month', coalesce(p_month, app.today_dhaka()))::date;
  v_cnt integer;
begin
  if not app.session_ok() then raise exception 'SESSION_REVOKED'; end if;
  v_role := app.current_role();
  if v_role not in ('super_admin', 'owner', 'manager') then
    raise exception 'FORBIDDEN: Only Owner, Manager, or Super Admin syncs monthly payroll';
  end if;
  if v_role = 'super_admin' and not app.is_super_admin() then
    raise exception 'MFA_REQUIRED';
  end if;

  v_cnt := app.run_scheduled_monthly_payroll(v_month, true);
  return jsonb_build_object(
    'payroll_month', v_month,
    'accrued_count', v_cnt
  );
end $$;

create or replace function public.remind_pending_salaries()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role text;
  v_staff record;
  v_mgr record;
  v_created integer := 0;
  v_amt text;
begin
  if not app.session_ok() then raise exception 'SESSION_REVOKED'; end if;
  v_role := app.current_role();
  if v_role not in ('super_admin', 'owner', 'manager') then
    raise exception 'FORBIDDEN';
  end if;
  if v_role = 'super_admin' and not app.is_super_admin() then
    raise exception 'MFA_REQUIRED';
  end if;

  for v_staff in
    select profile_id, staff_code, full_name, payable_paisa
    from public.v_staff_financials
    where payable_paisa > 0
      and status = 'active'
  loop
    v_amt := app.format_bdt_plain(v_staff.payable_paisa);
    for v_mgr in
      select id
      from public.profiles
      where role in ('owner', 'manager')
        and status = 'active'
        and id <> v_staff.profile_id
    loop
      if not exists (
        select 1 from public.notifications n
        where n.recipient_id = v_mgr.id
          and n.category = 'pending_salary_alert'
          and n.entity_id = v_staff.profile_id
          and n.created_at >= now() - interval '23 hours'
      ) then
        perform app.enqueue_notification(
          v_mgr.id,
          'pending_salary_alert',
          format('Salary Due: %s (%s)', v_staff.full_name, v_staff.staff_code),
          format('বেতন পেন্ডিং: %s (%s)', v_staff.full_name, v_staff.staff_code),
          format('%s (%s) still has %s pending salary payable.', v_staff.full_name, v_staff.staff_code, v_amt),
          format('%s (%s)-এর %s বেতন পরিশোধের জন্য পেন্ডিং আছে।', v_staff.full_name, v_staff.staff_code, v_amt),
          'profile',
          v_staff.profile_id,
          jsonb_build_object('person_id', v_staff.profile_id, 'payable_paisa', v_staff.payable_paisa),
          false,
          true
        );
        v_created := v_created + 1;
      end if;
    end loop;
  end loop;

  return v_created;
end $$;

-- 7. Update set_salary_rate, run_payroll, and execute_payout for shared Owner + Manager control
create or replace function public.set_salary_rate(
  p_profile_id uuid,
  p_effective_from date,
  p_monthly_rate_paisa bigint,
  p_reason text default null
)
returns public.salary_rates
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_caller_role text;
  v_target_role text;
  v_target_name text;
  v_before public.salary_rates%rowtype;
  v_after public.salary_rates%rowtype;
  v_amt_text text;
begin
  if not app.session_ok() then raise exception 'SESSION_REVOKED'; end if;
  v_caller_role := app.current_role();
  if v_caller_role not in ('super_admin', 'owner', 'manager') then
    raise exception 'FORBIDDEN: Only Owner, Manager, or Super Admin manages salary rates';
  end if;
  if v_caller_role = 'super_admin' and not app.is_super_admin() then
    raise exception 'MFA_REQUIRED';
  end if;
  if p_monthly_rate_paisa < 0 then
    raise exception 'INVALID_AMOUNT: Salary rate cannot be negative';
  end if;

  select role, full_name into v_target_role, v_target_name
  from public.profiles
  where id = p_profile_id;

  if v_target_role not in ('staff', 'manager') then
    raise exception 'INVALID_PERSON: Salary rates apply only to staff and managers';
  end if;

  if v_caller_role = 'manager' then
    if p_profile_id = (select auth.uid()) then
      raise exception 'SELF_EDIT_FORBIDDEN: Manager cannot alter own salary rate';
    end if;
    if v_target_role <> 'staff' then
      raise exception 'FORBIDDEN: Managers can set salary rates for staff accounts only';
    end if;
  end if;

  select * into v_before
  from public.salary_rates
  where profile_id = p_profile_id and effective_from = p_effective_from;

  insert into public.salary_rates (profile_id, monthly_rate_paisa, effective_from, notes, created_by)
  values (p_profile_id, p_monthly_rate_paisa, p_effective_from, p_reason, (select auth.uid()))
  on conflict (profile_id, effective_from) do update
  set monthly_rate_paisa = excluded.monthly_rate_paisa,
      notes = coalesce(excluded.notes, public.salary_rates.notes),
      created_by = (select auth.uid())
  returning * into v_after;

  perform app.write_audit(
    'set_salary_rate',
    'salary_rate',
    v_after.id,
    coalesce(nullif(trim(coalesce(p_reason, '')), ''), 'Salary rate updated'),
    case when v_before.id is not null then to_jsonb(v_before) else null end,
    to_jsonb(v_after)
  );

  v_amt_text := app.format_bdt_plain(p_monthly_rate_paisa);
  perform app.enqueue_notification(
    p_profile_id,
    'salary_rate_updated',
    format('Monthly Salary Rate Updated: %s', v_amt_text),
    format('মাসিক বেতন নির্ধারিত: %s', v_amt_text),
    format('Your monthly salary rate effective %s is now %s.', p_effective_from, v_amt_text),
    format('%s তারিখ থেকে আপনার মাসিক বেতন হার %s নির্ধারণ করা হয়েছে।', p_effective_from, v_amt_text),
    'salary_rate',
    v_after.id,
    jsonb_build_object('monthly_rate_paisa', p_monthly_rate_paisa, 'effective_from', p_effective_from),
    false,
    true
  );

  return v_after;
end $$;

create or replace function public.run_payroll(
  p_idempotency_key uuid,
  p_person_id uuid,
  p_payroll_month date,
  p_worked_days integer default null,
  p_bonus_paisa bigint default 0,
  p_manual_adjustment_paisa bigint default 0,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_month date := date_trunc('month', p_payroll_month)::date;
  v_payload jsonb := jsonb_build_object(
    'person_id', p_person_id, 'payroll_month', v_month, 'worked_days', p_worked_days,
    'bonus_paisa', p_bonus_paisa, 'manual_adjustment_paisa', p_manual_adjustment_paisa, 'notes', p_notes
  );
  v_cached jsonb;
  v_days integer;
  v_worked integer;
  v_rate bigint;
  v_prorated bigint;
  v_gross bigint;
  v_caller_role text;
  v_target_role text;
  v_acc public.payroll_accruals%rowtype;
  v_resp jsonb;
begin
  if not app.session_ok() then raise exception 'SESSION_REVOKED'; end if;
  v_caller_role := app.current_role();
  if v_caller_role not in ('super_admin', 'owner', 'manager') then
    raise exception 'FORBIDDEN: Only Owner, Manager, or Super Admin runs payroll';
  end if;
  if v_caller_role = 'super_admin' and not app.is_super_admin() then
    raise exception 'MFA_REQUIRED';
  end if;
  if app.period_is_locked(v_month) then raise exception 'PERIOD_LOCKED'; end if;

  v_cached := app.check_idempotency('run_payroll', p_idempotency_key, v_payload);
  if v_cached is not null then return v_cached; end if;

  select role into v_target_role from public.profiles where id = p_person_id and status = 'active';
  if v_target_role not in ('staff', 'manager') then raise exception 'INVALID_PERSON'; end if;

  if v_caller_role = 'manager' then
    if p_person_id = (select auth.uid()) then
      raise exception 'SELF_PAY_FORBIDDEN: Manager cannot run own payroll';
    end if;
    if v_target_role <> 'staff' then
      raise exception 'FORBIDDEN: Managers run payroll for staff accounts only';
    end if;
  end if;

  v_days := extract(day from (v_month + interval '1 month' - interval '1 day'))::integer;
  v_worked := coalesce(p_worked_days, v_days);

  select monthly_rate_paisa into v_rate
  from public.salary_rates
  where profile_id = p_person_id and effective_from <= (v_month + interval '1 month' - interval '1 day')::date
  order by effective_from desc
  limit 1;

  v_rate := coalesce(v_rate, 0);
  v_prorated := round((v_rate::numeric * v_worked::numeric) / v_days::numeric)::bigint;
  v_gross := greatest(0::bigint, v_prorated + p_bonus_paisa + p_manual_adjustment_paisa);

  insert into public.payroll_accruals (
    person_id, payroll_month, base_rate_paisa, calendar_days_in_month,
    worked_days, prorated_salary_paisa, bonus_paisa, manual_adjustment_paisa, gross_accrued_paisa, notes
  )
  values (
    p_person_id, v_month, v_rate, v_days, v_worked,
    v_prorated, p_bonus_paisa, p_manual_adjustment_paisa, v_gross, p_notes
  )
  returning * into v_acc;

  if v_gross > 0 then
    insert into public.party_entries (
      person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id
    )
    values (
      p_person_id, v_month, 'staff_earning', v_gross,
      'payroll_accrual', v_acc.id, 'Payroll for ' || to_char(v_month, 'Mon YYYY'), (select auth.uid())
    );
    perform app.enqueue_salary_pending_notifications(p_person_id, v_month, v_gross, v_acc.id);
  end if;

  perform app.write_audit('run_payroll', 'payroll_accrual', v_acc.id, 'Payroll posted', null, to_jsonb(v_acc));
  v_resp := to_jsonb(v_acc);
  perform app.store_idempotency('run_payroll', p_idempotency_key, v_payload, v_resp);
  return v_resp;
end $$;

create or replace function public.execute_payout(
  p_idempotency_key uuid,
  p_person_id uuid,
  p_wallet_id uuid,
  p_payout_date date,
  p_payout_kind text,
  p_gross_settled_paisa bigint,
  p_advance_recovered_paisa bigint default 0,
  p_channel text default 'Cash',
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb := jsonb_build_object(
    'person_id', p_person_id, 'wallet_id', p_wallet_id, 'payout_date', p_payout_date,
    'payout_kind', p_payout_kind, 'gross_settled_paisa', p_gross_settled_paisa,
    'advance_recovered_paisa', p_advance_recovered_paisa, 'channel', p_channel, 'notes', p_notes
  );
  v_cached jsonb;
  v_role text;
  v_target_role text;
  v_mp public.manager_permissions%rowtype;
  v_status text := 'posted';
  v_no text;
  v_po public.payouts%rowtype;
  v_resp jsonb;
begin
  if not app.session_ok() then raise exception 'SESSION_REVOKED'; end if;
  v_role := app.current_role();
  if v_role not in ('super_admin', 'owner', 'manager') then raise exception 'FORBIDDEN'; end if;
  if v_role = 'super_admin' and not app.is_super_admin() then raise exception 'MFA_REQUIRED'; end if;
  if p_person_id = (select auth.uid()) then raise exception 'SELF_PAY_FORBIDDEN: Cannot pay self'; end if;
  if app.period_is_locked(p_payout_date) then raise exception 'PERIOD_LOCKED'; end if;

  select role into v_target_role from public.profiles where id = p_person_id;
  if v_target_role not in ('staff', 'manager') then raise exception 'INVALID_PERSON'; end if;

  if v_role = 'manager' then
    if v_target_role <> 'staff' then
      raise exception 'FORBIDDEN: Managers can disburse payouts to staff accounts only';
    end if;
    select * into v_mp from public.manager_permissions where profile_id = (select auth.uid());
    if not coalesce(v_mp.can_issue_payouts, false) then raise exception 'FORBIDDEN: Manager cannot issue payouts'; end if;
    if v_mp.allowed_wallet_id is not null and p_wallet_id is not null and p_wallet_id <> v_mp.allowed_wallet_id then
      raise exception 'FORBIDDEN: Manager restricted to assigned wallet';
    end if;
    -- Pre-accrued monthly salary payouts ('salary') post directly within payable & wallet balance;
    -- extra bonus/mixed/job_bill above threshold continue to enter Owner approval.
    if p_payout_kind <> 'salary' and p_gross_settled_paisa >= least(coalesce(v_mp.max_payout_paisa, 1000000), app.get_threshold('payout')) then
      v_status := 'pending_approval';
    end if;
  end if;

  v_cached := app.check_idempotency('execute_payout', p_idempotency_key, v_payload);
  if v_cached is not null then return v_cached; end if;

  v_no := 'PAY-' || to_char(now() at time zone 'Asia/Dhaka', 'YYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 4));

  insert into public.payouts (
    payout_no, person_id, wallet_id, payout_date, payout_kind,
    gross_settled_paisa, advance_recovered_paisa, channel, status, notes
  )
  values (
    v_no, p_person_id, p_wallet_id, p_payout_date, p_payout_kind,
    p_gross_settled_paisa, p_advance_recovered_paisa, p_channel, v_status, p_notes
  )
  returning * into v_po;

  if v_status = 'posted' then
    perform app.post_payout_ledger(v_po.id);
  else
    insert into public.approvals (entity_type, entity_id, requested_by, amount_paisa, payload_snapshot)
    values ('payout', v_po.id, (select auth.uid()), p_gross_settled_paisa, to_jsonb(v_po));
  end if;

  perform app.write_audit('execute_payout', 'payout', v_po.id, 'Payout executed', null, to_jsonb(v_po));
  v_resp := to_jsonb(v_po);
  perform app.store_idempotency('execute_payout', p_idempotency_key, v_payload, v_resp);
  return v_resp;
end $$;

-- 8. Explicit Function Grants
revoke execute on function app.format_bdt_plain(bigint) from public, anon, authenticated;
revoke execute on function app.enqueue_salary_pending_notifications(uuid, date, bigint, uuid) from public, anon, authenticated;
revoke execute on function app.run_scheduled_monthly_payroll(date, boolean) from public, anon, authenticated;
revoke execute on function app.run_scheduled_monthly_payroll_on_first() from public, anon, authenticated;

revoke all on function public.sync_monthly_pending_payroll(date) from public, anon;
grant execute on function public.sync_monthly_pending_payroll(date) to authenticated;

revoke all on function public.remind_pending_salaries() from public, anon;
grant execute on function public.remind_pending_salaries() to authenticated;
