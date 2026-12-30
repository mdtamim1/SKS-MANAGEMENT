-- =============================================================================
-- SKS MANAGEMENT — Mandatory Google Authenticator Verification on ALL Money &
-- Settlement Operations + Clean Business Database Reset (Preserving Client 2FA)
-- =============================================================================

-- 1. Centralized Google Authenticator Challenge Gate (used across all money RPCs)
create or replace function app.verify_fresh_totp_action(
  p_action text default 'financial settlement'
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not app.is_unified_operator() then
    raise exception 'MFA_REQUIRED: Google Authenticator verification required';
  end if;

  if not exists (
    select 1
    from auth.mfa_challenges mc
    join auth.mfa_factors mf on mf.id = mc.factor_id
    where mf.user_id = (select auth.uid())
      and mf.factor_type = 'totp'
      and mf.status = 'verified'
      and mc.verified_at is not null
      and mc.verified_at >= now() - interval '90 seconds'
  ) then
    raise exception 'MFA_REVERIFY_REQUIRED: Enter a fresh 6-digit Google Authenticator code for %',
      coalesce(nullif(trim(p_action), ''), 'financial settlement');
  end if;
end $$;

revoke all on function app.verify_fresh_totp_action(text) from public, anon, authenticated;

create or replace function app.verify_fresh_totp_for_delete()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform app.verify_fresh_totp_action('history deletion');
end $$;

-- 2. Gate Owner Creation (when non-zero opening balance is recorded)
create or replace function public.ul_create_owner(
  p_name text,
  p_phone text default null,
  p_opening_balance_paisa bigint default 0,
  p_notes text default null,
  p_address text default null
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
  if coalesce(p_opening_balance_paisa, 0) <> 0 then
    perform app.verify_fresh_totp_action('owner opening balance settlement');
  end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'Owner name is required'; end if;

  insert into public.ledger_owners (name, phone, address, opening_balance_paisa, notes)
  values (
    trim(p_name),
    nullif(trim(coalesce(p_phone, '')), ''),
    nullif(trim(coalesce(p_address, '')), ''),
    coalesce(p_opening_balance_paisa, 0),
    nullif(trim(coalesce(p_notes, '')), '')
  )
  returning * into v_row;

  return v_row;
end $$;

-- 3. Gate Owner Deposit, Withdraw, Previous Receivable/Payable
create or replace function public.ul_add_owner_txn(
  p_idempotency_key uuid,
  p_owner_id uuid,
  p_tx_type text,
  p_amount_paisa bigint,
  p_tx_date date default app.today_dhaka(),
  p_title text default null,
  p_notes text default null,
  p_payment_source text default 'owner_balance'
)
returns public.ledger_owner_txns
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_existing public.ledger_owner_txns;
  v_row public.ledger_owner_txns;
  v_owner public.ledger_owners;
  v_source text;
  v_avail bigint;
  v_default_title text;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  perform app.verify_fresh_totp_action('owner settlement');
  if p_amount_paisa <= 0 then raise exception 'Amount must be positive'; end if;
  if p_tx_type not in ('deposit', 'withdraw', 'previous_receivable', 'previous_payable') then
    raise exception 'Invalid owner transaction type';
  end if;

  select * into v_existing from public.ledger_owner_txns where idempotency_key = p_idempotency_key;
  if found then return v_existing; end if;

  select * into v_owner from public.ledger_owners where id = p_owner_id and deleted_at is null for update;
  if not found then raise exception 'Owner not found'; end if;

  v_source := case
    when p_tx_type = 'withdraw' then coalesce(p_payment_source, 'owner_balance')
    else 'owner_balance'
  end;
  if v_source not in ('owner_balance', 'company_box') then
    raise exception 'Invalid withdraw balance source';
  end if;

  if p_tx_type = 'withdraw' then
    if v_source = 'company_box' then
      perform pg_advisory_xact_lock(hashtext('sks_company_cash_box'));
      v_avail := app.get_company_box_balance_paisa();
      if v_avail < p_amount_paisa then
        raise exception 'INSUFFICIENT_BALANCE: Company Cash Box has % available, required %',
          app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
      end if;
    else
      v_avail := app.get_owner_balance_paisa(p_owner_id);
      if v_avail < p_amount_paisa then
        raise exception 'INSUFFICIENT_BALANCE: % balance is % available, required %',
          v_owner.name, app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
      end if;
    end if;
  end if;

  v_default_title := case p_tx_type
    when 'deposit' then 'Owner Capital Deposit'
    when 'withdraw' then case when v_source = 'company_box' then 'Owner Withdrawal (Company Box)' else 'Owner Withdrawal' end
    when 'previous_receivable' then 'Previous Receivable'
    when 'previous_payable' then 'Previous Payable'
    else 'Owner Ledger Entry'
  end;

  insert into public.ledger_owner_txns (
    idempotency_key, owner_id, tx_type, amount_paisa, tx_date, title, notes, payment_source
  )
  values (
    p_idempotency_key, p_owner_id, p_tx_type, p_amount_paisa, coalesce(p_tx_date, app.today_dhaka()),
    coalesce(nullif(trim(coalesce(p_title, '')), ''), v_default_title), p_notes, v_source
  )
  returning * into v_row;

  return v_row;
end $$;

-- 4. Gate Owner-to-Owner Transfer / Borrow
create or replace function public.ul_transfer_between_owners(
  p_idempotency_key uuid,
  p_from_owner_id uuid,
  p_to_owner_id uuid,
  p_amount_paisa bigint,
  p_tx_date date default app.today_dhaka(),
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_existing public.ledger_owner_txns;
  v_from public.ledger_owners;
  v_to public.ledger_owners;
  v_avail bigint;
  v_pair_id uuid := gen_random_uuid();
  v_date date := coalesce(p_tx_date, app.today_dhaka());
  v_out public.ledger_owner_txns;
  v_in public.ledger_owner_txns;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  perform app.verify_fresh_totp_action('owner transfer');
  if p_from_owner_id is null or p_to_owner_id is null then raise exception 'Select both From and To owners'; end if;
  if p_from_owner_id = p_to_owner_id then raise exception 'Cannot transfer to the same owner'; end if;
  if coalesce(p_amount_paisa, 0) <= 0 then raise exception 'Transfer amount must be positive'; end if;

  select * into v_existing from public.ledger_owner_txns where idempotency_key = p_idempotency_key;
  if found then
    return jsonb_build_object('transfer_id', v_existing.ref_entity_id, 'out_txn_id', v_existing.id);
  end if;

  if p_from_owner_id < p_to_owner_id then
    select * into v_from from public.ledger_owners where id = p_from_owner_id and deleted_at is null for update;
    select * into v_to from public.ledger_owners where id = p_to_owner_id and deleted_at is null for update;
  else
    select * into v_to from public.ledger_owners where id = p_to_owner_id and deleted_at is null for update;
    select * into v_from from public.ledger_owners where id = p_from_owner_id and deleted_at is null for update;
  end if;

  if v_from.id is null or v_to.id is null then
    raise exception 'Owner not found';
  end if;

  v_avail := app.get_owner_balance_paisa(p_from_owner_id);
  if v_avail < p_amount_paisa then
    raise exception 'INSUFFICIENT_BALANCE: % has % available, required %',
      v_from.name, app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
  end if;

  insert into public.ledger_owner_txns (
    idempotency_key, owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id, payment_source
  )
  values (
    p_idempotency_key, p_from_owner_id, 'transfer_out', p_amount_paisa, v_date,
    'Transfer / Loan to ' || v_to.name, p_notes, 'owner_transfer', v_pair_id, 'owner_balance'
  )
  returning * into v_out;

  insert into public.ledger_owner_txns (
    owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id, payment_source
  )
  values (
    p_to_owner_id, 'transfer_in', p_amount_paisa, v_date,
    'Transfer / Loan from ' || v_from.name, p_notes, 'owner_transfer', v_pair_id, 'owner_balance'
  )
  returning * into v_in;

  return jsonb_build_object(
    'transfer_id', v_pair_id,
    'out_txn_id', v_out.id,
    'in_txn_id', v_in.id
  );
end $$;

-- 5. Gate Workforce Setup & Salary Changes + Staff/Manager Settlements
create or replace function public.ul_create_staff(
  p_role_type text,
  p_full_name text,
  p_phone text default null,
  p_designation text default null,
  p_monthly_salary_paisa bigint default 0,
  p_join_date date default app.today_dhaka(),
  p_opening_due_paisa bigint default 0,
  p_notes text default null,
  p_address text default null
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
  if coalesce(p_monthly_salary_paisa, 0) > 0 or coalesce(p_opening_due_paisa, 0) <> 0 then
    perform app.verify_fresh_totp_action('staff salary & opening due setup');
  end if;
  if p_role_type not in ('manager', 'staff') then raise exception 'Invalid role_type'; end if;
  if coalesce(trim(p_full_name), '') = '' then raise exception 'Full name is required'; end if;
  if coalesce(p_monthly_salary_paisa, 0) < 0 then raise exception 'Salary cannot be negative'; end if;

  insert into public.ledger_staff (
    role_type, full_name, phone, designation, address, monthly_salary_paisa, join_date, notes
  )
  values (
    p_role_type,
    trim(p_full_name),
    nullif(trim(coalesce(p_phone, '')), ''),
    nullif(trim(coalesce(p_designation, '')), ''),
    nullif(trim(coalesce(p_address, '')), ''),
    coalesce(p_monthly_salary_paisa, 0),
    coalesce(p_join_date, app.today_dhaka()),
    nullif(trim(coalesce(p_notes, '')), '')
  )
  returning * into v_row;

  if coalesce(p_opening_due_paisa, 0) > 0 then
    insert into public.ledger_staff_txns (
      person_id, tx_type, amount_paisa, tx_date, payment_source, title, notes
    )
    values (
      v_row.id, 'previous_due', p_opening_due_paisa, coalesce(p_join_date, app.today_dhaka()),
      'ledger_only', 'Previous Due', p_notes
    );
  elsif coalesce(p_opening_due_paisa, 0) < 0 then
    insert into public.ledger_staff_txns (
      person_id, tx_type, amount_paisa, tx_date, payment_source, title, notes
    )
    values (
      v_row.id, 'advance_taken', abs(p_opening_due_paisa), coalesce(p_join_date, app.today_dhaka()),
      'ledger_only', 'Previous Advance', p_notes
    );
  end if;

  return v_row;
end $$;

create or replace function public.ul_update_staff_profile(
  p_person_id uuid,
  p_full_name text,
  p_phone text default null,
  p_designation text default null,
  p_address text default null,
  p_monthly_salary_paisa bigint default 0,
  p_notes text default null
)
returns public.ledger_staff
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.ledger_staff;
  v_old_rate bigint;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if coalesce(trim(p_full_name), '') = '' then raise exception 'Full name is required'; end if;
  if coalesce(p_monthly_salary_paisa, 0) < 0 then raise exception 'Salary cannot be negative'; end if;

  select monthly_salary_paisa into v_old_rate
  from public.ledger_staff
  where id = p_person_id
    and deleted_at is null
  for update;
  if not found then raise exception 'Staff/Manager not found'; end if;

  if coalesce(p_monthly_salary_paisa, 0) <> coalesce(v_old_rate, 0) then
    perform app.verify_fresh_totp_action('salary rate update');
  end if;

  update public.ledger_staff
  set full_name = trim(p_full_name),
      phone = nullif(trim(coalesce(p_phone, '')), ''),
      designation = nullif(trim(coalesce(p_designation, '')), ''),
      address = nullif(trim(coalesce(p_address, '')), ''),
      monthly_salary_paisa = coalesce(p_monthly_salary_paisa, 0),
      notes = nullif(trim(coalesce(p_notes, '')), '')
  where id = p_person_id
    and deleted_at is null
  returning * into v_row;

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
  perform app.verify_fresh_totp_action('salary rate update');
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
  p_notes text default null,
  p_owner_splits jsonb default null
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
  v_avail bigint;
  v_date date := coalesce(p_tx_date, app.today_dhaka());
  v_splits jsonb := '[]'::jsonb;
  v_owner_ids uuid[];
  v_owner_names text[];
  v_owner_name text;
  v_n integer;
  v_base bigint;
  v_rem bigint;
  v_idx integer;
  v_amt bigint;
  v_sum bigint := 0;
  v_rec record;
  v_single_owner uuid := null;
  v_split_summary text := '';
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  perform app.verify_fresh_totp_action('staff or manager settlement');
  if p_amount_paisa <= 0 then raise exception 'Amount must be positive'; end if;

  select * into v_existing from public.ledger_staff_txns where idempotency_key = p_idempotency_key;
  if found then return v_existing; end if;

  select full_name into v_person_name from public.ledger_staff where id = p_person_id and deleted_at is null;
  if not found then raise exception 'Staff/Manager not found'; end if;

  v_source := case
    when p_tx_type = 'previous_due' then 'ledger_only'
    else coalesce(p_payment_source, 'company_box')
  end;

  if v_source not in ('company_box', 'owner', 'ledger_only') then
    raise exception 'Invalid payment source';
  end if;

  if p_tx_type in ('salary_payment', 'advance_taken') then
    if v_source = 'company_box' then
      perform pg_advisory_xact_lock(hashtext('sks_company_cash_box'));
      v_avail := app.get_company_box_balance_paisa();
      if v_avail < p_amount_paisa then
        raise exception 'INSUFFICIENT_BALANCE: Company Cash Box has % available, required %',
          app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
      end if;
    elsif v_source = 'owner' then
      if p_owner_splits is not null and jsonb_typeof(p_owner_splits) = 'array' and jsonb_array_length(p_owner_splits) > 0 then
        for v_rec in
          select
            (el->>'owner_id')::uuid as owner_id,
            coalesce((el->>'amount_paisa')::bigint, 0) as amount_paisa
          from jsonb_array_elements(p_owner_splits) as el
          order by (el->>'owner_id')::uuid
        loop
          if v_rec.amount_paisa < 0 then
            raise exception 'Split amount cannot be negative';
          end if;
          if v_rec.amount_paisa = 0 then
            continue;
          end if;
          select name into v_owner_name from public.ledger_owners where id = v_rec.owner_id and deleted_at is null for update;
          if not found then raise exception 'Selected owner not found'; end if;

          v_avail := app.get_owner_balance_paisa(v_rec.owner_id);
          if v_avail < v_rec.amount_paisa then
            raise exception 'INSUFFICIENT_BALANCE: Owner % has % available, required %',
              v_owner_name, app.format_bdt_plain(v_avail), app.format_bdt_plain(v_rec.amount_paisa);
          end if;
          v_sum := v_sum + v_rec.amount_paisa;
          v_splits := v_splits || jsonb_build_array(jsonb_build_object(
            'owner_id', v_rec.owner_id,
            'owner_name', v_owner_name,
            'amount_paisa', v_rec.amount_paisa
          ));
        end loop;

        if v_sum <> p_amount_paisa then
          raise exception 'Owner split total (%) must equal payment amount (%)',
            app.format_bdt_plain(v_sum), app.format_bdt_plain(p_amount_paisa);
        end if;
      elsif p_owner_id is not null then
        select name into v_owner_name from public.ledger_owners where id = p_owner_id and deleted_at is null for update;
        if not found then raise exception 'Owner not found'; end if;
        v_avail := app.get_owner_balance_paisa(p_owner_id);
        if v_avail < p_amount_paisa then
          raise exception 'INSUFFICIENT_BALANCE: Owner % has % available, required %',
            v_owner_name, app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
        end if;
        v_splits := jsonb_build_array(jsonb_build_object(
          'owner_id', p_owner_id,
          'owner_name', v_owner_name,
          'amount_paisa', p_amount_paisa
        ));
      else
        select
          array_agg(id order by created_at asc, id asc),
          array_agg(name order by created_at asc, id asc)
        into v_owner_ids, v_owner_names
        from public.ledger_owners
        where is_active = true
          and deleted_at is null;

        v_n := coalesce(array_length(v_owner_ids, 1), 0);
        if v_n = 0 then
          raise exception 'Add at least one Active Owner before paying from Owner balance';
        end if;

        perform 1 from public.ledger_owners where id = any(v_owner_ids) order by id for update;

        v_base := p_amount_paisa / v_n;
        v_rem := p_amount_paisa % v_n;

        for v_idx in 1..v_n loop
          v_amt := v_base + case when v_idx <= v_rem then 1 else 0 end;
          if v_amt <= 0 then continue; end if;
          v_avail := app.get_owner_balance_paisa(v_owner_ids[v_idx]);
          if v_avail < v_amt then
            raise exception 'INSUFFICIENT_BALANCE: Owner % has % available, required split share %',
              v_owner_names[v_idx], app.format_bdt_plain(v_avail), app.format_bdt_plain(v_amt);
          end if;
          v_splits := v_splits || jsonb_build_array(jsonb_build_object(
            'owner_id', v_owner_ids[v_idx],
            'owner_name', v_owner_names[v_idx],
            'amount_paisa', v_amt
          ));
        end loop;
      end if;

      if jsonb_array_length(v_splits) = 1 then
        v_single_owner := (v_splits->0->>'owner_id')::uuid;
      end if;

      select string_agg((el->>'owner_name') || ': ' || app.format_bdt_plain((el->>'amount_paisa')::bigint), ', ')
      into v_split_summary
      from jsonb_array_elements(v_splits) as el;
    end if;
  end if;

  v_default_title := case p_tx_type
    when 'salary_payment' then 'Salary Paid • ' || v_person_name
    when 'advance_taken' then 'Advance Paid • ' || v_person_name
    when 'previous_due' then 'Previous Due • ' || v_person_name
    else 'Monthly Salary • ' || v_person_name
  end;

  insert into public.ledger_staff_txns (
    idempotency_key, person_id, tx_type, amount_paisa, tx_date, payment_source, owner_id, owner_splits, title, notes
  )
  values (
    p_idempotency_key,
    p_person_id,
    p_tx_type,
    p_amount_paisa,
    v_date,
    v_source,
    v_single_owner,
    case when jsonb_array_length(v_splits) > 0 then v_splits else null end,
    coalesce(nullif(trim(coalesce(p_title, '')), ''), v_default_title),
    coalesce(
      nullif(trim(coalesce(p_notes, '')), ''),
      case when v_split_summary <> '' and jsonb_array_length(v_splits) > 1 then 'Owners: ' || v_split_summary else null end
    )
  )
  returning * into v_row;

  if p_tx_type in ('salary_payment', 'advance_taken') and v_source = 'owner' then
    for v_rec in
      select
        (el->>'owner_id')::uuid as owner_id,
        (el->>'amount_paisa')::bigint as amount_paisa
      from jsonb_array_elements(v_splits) as el
    loop
      insert into public.ledger_owner_txns (
        owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id, payment_source
      )
      values (
        v_rec.owner_id, 'direct_spend', v_rec.amount_paisa, v_date,
        'Salary Paid to ' || v_person_name, p_notes, 'ledger_staff_txn', v_row.id, 'owner_balance'
      );
    end loop;
  end if;

  return v_row;
end $$;

-- 6. Gate Work Creation, Contract Update, Transactions & Completion Lock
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
  p_initial_owner_id uuid default null,
  p_client_advance_paisa bigint default 0,
  p_client_address text default null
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
  perform app.verify_fresh_totp_action('work contract & advance setup');
  if coalesce(trim(p_title), '') = '' then raise exception 'Work title is required'; end if;
  if coalesce(p_contract_amount_paisa, 0) < 0 then raise exception 'Contract amount cannot be negative'; end if;
  if coalesce(p_client_advance_paisa, 0) < 0 then raise exception 'Client advance cannot be negative'; end if;

  v_code := 'WRK-' || to_char(coalesce(p_work_date, app.today_dhaka()), 'YYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 4));

  insert into public.ledger_works (
    work_code, title, client_name, client_phone, client_address, contract_amount_paisa, opening_due_paisa, work_date, due_date, notes
  )
  values (
    v_code,
    trim(p_title),
    nullif(trim(coalesce(p_client_name, '')), ''),
    nullif(trim(coalesce(p_client_phone, '')), ''),
    nullif(trim(coalesce(p_client_address, '')), ''),
    coalesce(p_contract_amount_paisa, 0),
    coalesce(p_opening_due_paisa, 0),
    coalesce(p_work_date, app.today_dhaka()),
    p_due_date,
    nullif(trim(coalesce(p_notes, '')), '')
  )
  returning * into v_row;

  if coalesce(p_client_advance_paisa, 0) > 0 then
    perform public.ul_add_work_txn(
      gen_random_uuid(),
      v_row.id,
      'client_payment',
      p_client_advance_paisa,
      coalesce(p_work_date, app.today_dhaka()),
      'Advance',
      'Client Advance Received',
      'company_box',
      null,
      'Advance collected on work creation'
    );
  end if;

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

create or replace function public.ul_update_work(
  p_work_id uuid,
  p_title text,
  p_client_name text default null,
  p_client_phone text default null,
  p_contract_amount_paisa bigint default 0,
  p_work_date date default null,
  p_due_date date default null,
  p_notes text default null,
  p_client_address text default null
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
  perform app.verify_fresh_totp_action('work contract update');
  if coalesce(trim(p_title), '') = '' then raise exception 'Work title is required'; end if;
  if coalesce(p_contract_amount_paisa, 0) < 0 then raise exception 'Contract amount cannot be negative'; end if;

  select * into v_row from public.ledger_works where id = p_work_id for update;
  if not found then raise exception 'Work not found'; end if;
  if v_row.status = 'completed' then
    raise exception 'WORK_COMPLETED: Completed work cannot be edited';
  end if;

  update public.ledger_works
  set title = trim(p_title),
      client_name = nullif(trim(coalesce(p_client_name, '')), ''),
      client_phone = nullif(trim(coalesce(p_client_phone, '')), ''),
      client_address = nullif(trim(coalesce(p_client_address, '')), ''),
      contract_amount_paisa = coalesce(p_contract_amount_paisa, 0),
      work_date = coalesce(p_work_date, work_date),
      due_date = p_due_date,
      notes = nullif(trim(coalesce(p_notes, '')), '')
  where id = p_work_id
  returning * into v_row;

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
  v_work public.ledger_works;
  v_source text;
  v_default_title text;
  v_avail bigint;
  v_owner_name text;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  perform app.verify_fresh_totp_action('work financial entry');
  if p_amount_paisa <= 0 then raise exception 'Amount must be positive'; end if;

  select * into v_existing from public.ledger_work_txns where idempotency_key = p_idempotency_key;
  if found then return v_existing; end if;

  select * into v_work from public.ledger_works where id = p_work_id for update;
  if not found then raise exception 'Work not found'; end if;
  if v_work.status = 'completed' then
    raise exception 'WORK_COMPLETED: Completed work cannot be edited';
  end if;

  v_source := case
    when p_tx_type = 'client_payment' then 'company_box'
    when p_tx_type = 'previous_client_due' then 'ledger_only'
    else coalesce(p_payment_source, 'company_box')
  end;

  if v_source = 'owner' and p_owner_id is null then
    raise exception 'Select an Owner when paying from Owner balance';
  end if;

  if p_tx_type = 'work_expense' then
    if v_source = 'company_box' then
      perform pg_advisory_xact_lock(hashtext('sks_company_cash_box'));
      v_avail := app.get_company_box_balance_paisa();
      if v_avail < p_amount_paisa then
        raise exception 'INSUFFICIENT_BALANCE: Company Cash Box has % available, required %',
          app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
      end if;
    elsif v_source = 'owner' then
      select name into v_owner_name from public.ledger_owners where id = p_owner_id for update;
      if not found then raise exception 'Owner not found'; end if;
      v_avail := app.get_owner_balance_paisa(p_owner_id);
      if v_avail < p_amount_paisa then
        raise exception 'INSUFFICIENT_BALANCE: Owner % has % available, required %',
          v_owner_name, app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
      end if;
    end if;
  end if;

  v_default_title := case p_tx_type
    when 'work_expense' then 'Work Expense • ' || v_work.title
    when 'client_payment' then 'Client Payment • ' || v_work.title
    else 'Previous Receivable • ' || v_work.title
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
      owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id, payment_source
    )
    values (
      p_owner_id, 'direct_spend', p_amount_paisa, coalesce(p_tx_date, app.today_dhaka()),
      'Work Expense: ' || coalesce(nullif(trim(coalesce(p_title, '')), ''), v_work.title),
      p_notes, 'ledger_work_txn', v_row.id, 'owner_balance'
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
  perform app.verify_fresh_totp_action('work completion lock');
  if p_status not in ('active', 'completed') then raise exception 'Invalid status'; end if;

  select * into v_row from public.ledger_works where id = p_work_id for update;
  if not found then raise exception 'Work not found'; end if;
  if v_row.status = 'completed' then
    raise exception 'WORK_COMPLETED: Completed work is locked and cannot be modified';
  end if;

  update public.ledger_works set status = p_status where id = p_work_id returning * into v_row;
  return v_row;
end $$;

-- 7. Gate Bills & Company Expenses + Unpaid Bill Settlement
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
  v_avail bigint;
  v_owner_name text;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  perform app.verify_fresh_totp_action('bill or expense settlement');
  if p_sector not in ('bill', 'expense') then raise exception 'Sector must be bill or expense'; end if;
  if coalesce(trim(p_title), '') = '' then raise exception 'Title is required'; end if;
  if p_amount_paisa <= 0 then raise exception 'Amount must be positive'; end if;

  select * into v_existing from public.ledger_bills_expenses where idempotency_key = p_idempotency_key;
  if found then return v_existing; end if;

  v_source := case when coalesce(p_is_paid, true) then coalesce(p_payment_source, 'company_box') else 'unpaid' end;
  if v_source = 'owner' and p_owner_id is null then
    raise exception 'Select an Owner when paying from Owner balance';
  end if;

  if coalesce(p_is_paid, true) then
    if v_source = 'company_box' then
      perform pg_advisory_xact_lock(hashtext('sks_company_cash_box'));
      v_avail := app.get_company_box_balance_paisa();
      if v_avail < p_amount_paisa then
        raise exception 'INSUFFICIENT_BALANCE: Company Cash Box has % available, required %',
          app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
      end if;
    elsif v_source = 'owner' then
      select name into v_owner_name from public.ledger_owners where id = p_owner_id for update;
      if not found then raise exception 'Owner not found'; end if;
      v_avail := app.get_owner_balance_paisa(p_owner_id);
      if v_avail < p_amount_paisa then
        raise exception 'INSUFFICIENT_BALANCE: Owner % has % available, required %',
          v_owner_name, app.format_bdt_plain(v_avail), app.format_bdt_plain(p_amount_paisa);
      end if;
    end if;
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
      owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id, payment_source
    )
    values (
      p_owner_id, 'direct_spend', p_amount_paisa, coalesce(p_tx_date, app.today_dhaka()),
      'Bill/Expense: ' || trim(p_title), p_notes, 'ledger_bill_expense', v_row.id, 'owner_balance'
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
  v_avail bigint;
  v_owner_name text;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  perform app.verify_fresh_totp_action('bill payment settlement');
  if p_payment_source = 'owner' and p_owner_id is null then
    raise exception 'Select an Owner when paying from Owner balance';
  end if;

  select * into v_row from public.ledger_bills_expenses where id = p_bill_id and is_paid = false for update;
  if not found then raise exception 'Unpaid bill not found'; end if;

  if p_payment_source = 'company_box' then
    perform pg_advisory_xact_lock(hashtext('sks_company_cash_box'));
    v_avail := app.get_company_box_balance_paisa();
    if v_avail < v_row.amount_paisa then
      raise exception 'INSUFFICIENT_BALANCE: Company Cash Box has % available, required %',
        app.format_bdt_plain(v_avail), app.format_bdt_plain(v_row.amount_paisa);
    end if;
  elsif p_payment_source = 'owner' then
    select name into v_owner_name from public.ledger_owners where id = p_owner_id for update;
    if not found then raise exception 'Owner not found'; end if;
    v_avail := app.get_owner_balance_paisa(p_owner_id);
    if v_avail < v_row.amount_paisa then
      raise exception 'INSUFFICIENT_BALANCE: Owner % has % available, required %',
        v_owner_name, app.format_bdt_plain(v_avail), app.format_bdt_plain(v_row.amount_paisa);
    end if;
  end if;

  update public.ledger_bills_expenses
  set is_paid = true,
      paid_date = coalesce(p_paid_date, app.today_dhaka()),
      payment_source = coalesce(p_payment_source, 'company_box'),
      owner_id = p_owner_id
  where id = p_bill_id
  returning * into v_row;

  if p_payment_source = 'owner' then
    insert into public.ledger_owner_txns (
      owner_id, tx_type, amount_paisa, tx_date, title, notes, ref_entity_type, ref_entity_id, payment_source
    )
    values (
      p_owner_id, 'direct_spend', v_row.amount_paisa, coalesce(p_paid_date, app.today_dhaka()),
      'Paid Bill: ' || v_row.title, v_row.notes, 'ledger_bill_expense', v_row.id, 'owner_balance'
    );
  end if;

  return v_row;
end $$;

-- 8. Full Clean Business Database Reset (Preserves Client 2FA, Device Session,
--    Profiles, App Settings, Keep-Alive & App Releases / Delta Patches!)
truncate table
  public.ledger_owner_txns,
  public.ledger_owners,
  public.ledger_staff_txns,
  public.ledger_staff,
  public.ledger_work_txns,
  public.ledger_works,
  public.ledger_bills_expenses,
  public.notification_deliveries,
  public.notifications,
  public.approvals,
  public.edit_grants,
  public.edit_auth_attempts,
  public.audit_logs,
  public.idempotency_keys,
  public.wallet_entries,
  public.owner_transactions,
  public.party_entries,
  public.profit_allocations,
  public.payouts,
  public.advances,
  public.payroll_accruals,
  public.expense_splits,
  public.expense_funders,
  public.expenses,
  public.job_bills,
  public.job_collections,
  public.jobs,
  public.clients,
  public.period_locks,
  public.equity_shares,
  public.equity_share_sets,
  public.salary_rates,
  public.manager_permissions
restart identity cascade;
