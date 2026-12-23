-- =============================================================================
-- SKS MANAGEMENT — ERP v4:
-- Owner Address + Deactivate/Reactivate + Google Authenticator TOTP Soft-Delete
-- (Preserves 100% of historical transactions, Company Box & Monthly Audits)
-- =============================================================================

-- 1. Schema & delete lock
alter table public.ledger_owners
  add column if not exists address text,
  add column if not exists deleted_at timestamptz;

create index if not exists ledger_owners_active_not_deleted_idx
  on public.ledger_owners (is_active, created_at asc)
  where deleted_at is null;

-- Block direct client-side DELETE; force Google Authenticator TOTP RPC
revoke delete on public.ledger_owners from authenticated;

-- 2. Update v_owner_ledger_summary (append address & deleted_at at end)
create or replace view public.v_owner_ledger_summary
with (security_invoker = true) as
select
  o.id,
  o.name,
  o.phone,
  o.notes,
  o.opening_balance_paisa,
  o.is_active,
  o.created_at,
  coalesce(sum(case when t.tx_type = 'deposit' then t.amount_paisa else 0 end), 0)::bigint as total_deposited_paisa,
  coalesce(sum(case
    when t.tx_type in ('direct_spend', 'transfer_out') then t.amount_paisa
    when t.tx_type = 'withdraw' and t.payment_source = 'owner_balance' then t.amount_paisa
    else 0
  end), 0)::bigint as total_withdrawn_paisa,
  (
    o.opening_balance_paisa
    + coalesce(sum(case when t.tx_type = 'previous_receivable' then t.amount_paisa else 0 end), 0)
    - coalesce(sum(case when t.tx_type = 'previous_payable' then t.amount_paisa else 0 end), 0)
  )::bigint as previous_net_paisa,
  (
    o.opening_balance_paisa
    + coalesce(sum(case when t.tx_type in ('deposit', 'previous_receivable', 'transfer_in') then t.amount_paisa else 0 end), 0)
    - coalesce(sum(case
        when t.tx_type in ('previous_payable', 'direct_spend', 'transfer_out') then t.amount_paisa
        when t.tx_type = 'withdraw' and t.payment_source = 'owner_balance' then t.amount_paisa
        else 0
      end), 0)
  )::bigint as current_balance_paisa,
  coalesce(sum(case when t.tx_type = 'withdraw' and t.payment_source = 'company_box' then t.amount_paisa else 0 end), 0)::bigint as total_company_withdrawn_paisa,
  coalesce(sum(case when t.tx_type = 'transfer_in' then t.amount_paisa else 0 end), 0)::bigint as total_transfer_in_paisa,
  coalesce(sum(case when t.tx_type = 'transfer_out' then t.amount_paisa else 0 end), 0)::bigint as total_transfer_out_paisa,
  o.address,
  o.deleted_at
from public.ledger_owners o
left join public.ledger_owner_txns t on t.owner_id = o.id
group by o.id;

-- 3. Owner Create, Profile Update & Active Toggle RPCs
drop function if exists public.ul_create_owner(text, text, bigint, text);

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

create or replace function public.ul_update_owner_profile(
  p_owner_id uuid,
  p_name text,
  p_phone text default null,
  p_address text default null,
  p_notes text default null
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
  if coalesce(trim(p_name), '') = '' then raise exception 'Owner name is required'; end if;

  update public.ledger_owners
  set name = trim(p_name),
      phone = nullif(trim(coalesce(p_phone, '')), ''),
      address = nullif(trim(coalesce(p_address, '')), ''),
      notes = nullif(trim(coalesce(p_notes, '')), ''),
      updated_at = now()
  where id = p_owner_id
    and deleted_at is null
  returning * into v_row;

  if not found then raise exception 'Owner not found'; end if;
  return v_row;
end $$;

create or replace function public.ul_set_owner_active(
  p_owner_id uuid,
  p_is_active boolean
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

  update public.ledger_owners
  set is_active = coalesce(p_is_active, false),
      updated_at = now()
  where id = p_owner_id
    and deleted_at is null
  returning * into v_row;

  if not found then raise exception 'Owner not found'; end if;
  return v_row;
end $$;

-- 4. Guard existing owner txns/transfers/splits against soft-deleted owners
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

-- 5. Extend Google Authenticator TOTP Delete RPC to support 'owner_person' soft-delete
create or replace function public.ul_delete_ledger_entry(
  p_entity_type text,
  p_entry_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_owner_txn public.ledger_owner_txns;
  v_work_txn public.ledger_work_txns;
  v_work_status text;
  v_staff_id uuid;
  v_owner_id uuid;
  v_work_id uuid;
begin
  perform app.verify_fresh_totp_for_delete();

  if p_entity_type not in ('owner_txn', 'staff_txn', 'work_txn', 'bill_expense', 'staff_person', 'owner_person', 'work') then
    raise exception 'Invalid delete entity type';
  end if;

  if p_entity_type = 'owner_txn' then
    select * into v_owner_txn from public.ledger_owner_txns where id = p_entry_id for update;
    if not found then return false; end if;

    if v_owner_txn.ref_entity_type = 'owner_transfer' and v_owner_txn.ref_entity_id is not null then
      delete from public.ledger_owner_txns
      where ref_entity_type = 'owner_transfer' and ref_entity_id = v_owner_txn.ref_entity_id;
    else
      delete from public.ledger_owner_txns where id = p_entry_id;
    end if;
    return true;
  elsif p_entity_type = 'owner_person' then
    -- Soft-delete / discontinue owner ONLY: zero effect on historical transactions
    update public.ledger_owners
    set is_active = false,
        deleted_at = coalesce(deleted_at, now()),
        updated_at = now()
    where id = p_entry_id
    returning id into v_owner_id;
    return v_owner_id is not null;
  elsif p_entity_type = 'staff_txn' then
    delete from public.ledger_owner_txns where ref_entity_type = 'ledger_staff_txn' and ref_entity_id = p_entry_id;
    delete from public.ledger_staff_txns where id = p_entry_id;
    return true;
  elsif p_entity_type = 'staff_person' then
    update public.ledger_staff
    set is_active = false,
        deleted_at = coalesce(deleted_at, now())
    where id = p_entry_id
    returning id into v_staff_id;
    return v_staff_id is not null;
  elsif p_entity_type = 'work' then
    perform set_config('app.allow_totp_work_delete', 'on', true);
    delete from public.ledger_owner_txns
    where ref_entity_type = 'ledger_work_txn'
      and ref_entity_id in (
        select id from public.ledger_work_txns where work_id = p_entry_id
      );
    delete from public.ledger_works where id = p_entry_id returning id into v_work_id;
    return v_work_id is not null;
  elsif p_entity_type = 'work_txn' then
    select * into v_work_txn from public.ledger_work_txns where id = p_entry_id for update;
    if not found then return false; end if;
    select status into v_work_status from public.ledger_works where id = v_work_txn.work_id;
    if v_work_status = 'completed' then
      raise exception 'WORK_COMPLETED: Completed work history cannot be deleted';
    end if;
    delete from public.ledger_owner_txns where ref_entity_type = 'ledger_work_txn' and ref_entity_id = p_entry_id;
    delete from public.ledger_work_txns where id = p_entry_id;
    return true;
  else
    delete from public.ledger_owner_txns where ref_entity_type = 'ledger_bill_expense' and ref_entity_id = p_entry_id;
    delete from public.ledger_bills_expenses where id = p_entry_id;
    return true;
  end if;
end $$;

-- 6. Preserve soft-deleted owners with monthly activity in ul_get_monthly_audit
create or replace function public.ul_get_monthly_audit(
  p_month date default date_trunc('month', app.today_dhaka())::date
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_start date := date_trunc('month', coalesce(p_month, app.today_dhaka()))::date;
  v_end date := (date_trunc('month', coalesce(p_month, app.today_dhaka())) + interval '1 month' - interval '1 day')::date;
  v_today date := app.today_dhaka();
  v_opening_cash bigint := 0;
  v_m_work_in bigint := 0;
  v_m_work_exp_box bigint := 0;
  v_m_staff_box bigint := 0;
  v_m_bills_box bigint := 0;
  v_m_owner_draw_box bigint := 0;
  v_m_cash_out bigint := 0;
  v_closing_cash bigint := 0;

  v_m_works_contract bigint := 0;
  v_m_works_cost bigint := 0;
  v_m_works_collected bigint := 0;
  v_m_works_profit bigint := 0;
  v_m_client_due bigint := 0;

  v_m_bills_total bigint := 0;
  v_m_expenses_total bigint := 0;
  v_m_unpaid_bills bigint := 0;
  v_m_salaries_accrued bigint := 0;
  v_m_salaries_paid bigint := 0;
  v_m_pending_salaries bigint := 0;
  v_m_company_invest bigint := 0;
  v_m_merged_net bigint := 0;

  v_works_json jsonb := '[]'::jsonb;
  v_staff_json jsonb := '[]'::jsonb;
  v_bills_json jsonb := '[]'::jsonb;
  v_owners_json jsonb := '[]'::jsonb;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;

  select (
    coalesce((select sum(amount_paisa) from public.ledger_work_txns where tx_type = 'client_payment' and tx_date < v_start), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_work_txns where tx_type = 'work_expense' and payment_source = 'company_box' and tx_date < v_start), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_staff_txns where tx_type in ('salary_payment', 'advance_taken') and payment_source = 'company_box' and tx_date < v_start), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_bills_expenses where is_paid = true and payment_source = 'company_box' and tx_date < v_start), 0)
    - coalesce((select sum(amount_paisa) from public.ledger_owner_txns where tx_type = 'withdraw' and payment_source = 'company_box' and tx_date < v_start), 0)
  )::bigint into v_opening_cash;

  select
    coalesce(sum(case when tx_type = 'client_payment' then amount_paisa else 0 end), 0)::bigint,
    coalesce(sum(case when tx_type = 'work_expense' and payment_source = 'company_box' then amount_paisa else 0 end), 0)::bigint
  into v_m_work_in, v_m_work_exp_box
  from public.ledger_work_txns
  where tx_date between v_start and v_end;

  select coalesce(sum(amount_paisa), 0)::bigint
  into v_m_staff_box
  from public.ledger_staff_txns
  where tx_type in ('salary_payment', 'advance_taken')
    and payment_source = 'company_box'
    and tx_date between v_start and v_end;

  select coalesce(sum(amount_paisa), 0)::bigint
  into v_m_bills_box
  from public.ledger_bills_expenses
  where is_paid = true
    and payment_source = 'company_box'
    and tx_date between v_start and v_end;

  select coalesce(sum(amount_paisa), 0)::bigint
  into v_m_owner_draw_box
  from public.ledger_owner_txns
  where tx_type = 'withdraw'
    and payment_source = 'company_box'
    and tx_date between v_start and v_end;

  v_m_cash_out := v_m_work_exp_box + v_m_staff_box + v_m_bills_box + v_m_owner_draw_box;
  v_closing_cash := v_opening_cash + v_m_work_in - v_m_cash_out;

  with month_works as (
    select
      w.id,
      w.work_code,
      w.title,
      w.client_name,
      w.work_date,
      w.status,
      w.contract_amount_paisa,
      coalesce(sum(case when wt.tx_type = 'work_expense' then wt.amount_paisa else 0 end), 0)::bigint as expense_paisa,
      coalesce(sum(case when wt.tx_type = 'client_payment' then wt.amount_paisa else 0 end), 0)::bigint as collected_paisa,
      (w.contract_amount_paisa + w.opening_due_paisa
        + coalesce(sum(case when wt.tx_type = 'previous_client_due' then wt.amount_paisa else 0 end), 0)
        - coalesce(sum(case when wt.tx_type = 'client_payment' then wt.amount_paisa else 0 end), 0))::bigint as client_due_paisa,
      (w.contract_amount_paisa - coalesce(sum(case when wt.tx_type = 'work_expense' then wt.amount_paisa else 0 end), 0))::bigint as net_profit_paisa
    from public.ledger_works w
    left join public.ledger_work_txns wt on wt.work_id = w.id
    where w.work_date between v_start and v_end
    group by w.id
    order by w.work_date desc, w.created_at desc
  )
  select
    coalesce(sum(contract_amount_paisa), 0)::bigint,
    coalesce(sum(expense_paisa), 0)::bigint,
    coalesce(sum(collected_paisa), 0)::bigint,
    coalesce(sum(net_profit_paisa), 0)::bigint,
    coalesce(sum(greatest(0, client_due_paisa)), 0)::bigint,
    coalesce(jsonb_agg(to_jsonb(month_works.*)), '[]'::jsonb)
  into v_m_works_contract, v_m_works_cost, v_m_works_collected, v_m_works_profit, v_m_client_due, v_works_json
  from month_works;

  with month_bills as (
    select
      id, sector, category, title, amount_paisa, tx_date, is_paid, paid_date, payment_source
    from public.ledger_bills_expenses
    where tx_date between v_start and v_end
    order by tx_date desc, created_at desc
  )
  select
    coalesce(sum(case when sector = 'bill' then amount_paisa else 0 end), 0)::bigint,
    coalesce(sum(case when sector = 'expense' then amount_paisa else 0 end), 0)::bigint,
    coalesce(sum(case when not is_paid then amount_paisa else 0 end), 0)::bigint,
    coalesce(jsonb_agg(to_jsonb(month_bills.*)), '[]'::jsonb)
  into v_m_bills_total, v_m_expenses_total, v_m_unpaid_bills, v_bills_json
  from month_bills;

  with month_staff as (
    select
      s.id,
      s.role_type,
      s.full_name,
      s.designation,
      s.monthly_salary_paisa,
      coalesce(sum(case when st.tx_type = 'monthly_salary' and st.tx_date between v_start and v_end then st.amount_paisa else 0 end), 0)::bigint as accrued_in_month_paisa,
      coalesce(sum(case when st.tx_type in ('salary_payment', 'advance_taken') and st.tx_date between v_start and v_end then st.amount_paisa else 0 end), 0)::bigint as paid_in_month_paisa,
      (coalesce(sum(case when st.tx_type in ('monthly_salary', 'previous_due') and st.tx_date <= v_end then st.amount_paisa else 0 end), 0)
        - coalesce(sum(case when st.tx_type in ('salary_payment', 'advance_taken') and st.tx_date <= v_end then st.amount_paisa else 0 end), 0))::bigint as pending_end_paisa
    from public.ledger_staff s
    left join public.ledger_staff_txns st on st.person_id = s.id
    where (s.is_active = true and s.deleted_at is null)
       or exists (
         select 1 from public.ledger_staff_txns st2
         where st2.person_id = s.id
           and st2.tx_date between v_start and v_end
       )
    group by s.id
    order by s.role_type asc, s.full_name asc
  )
  select
    coalesce(sum(accrued_in_month_paisa), 0)::bigint,
    coalesce(sum(paid_in_month_paisa), 0)::bigint,
    coalesce(sum(greatest(0, pending_end_paisa)), 0)::bigint,
    coalesce(jsonb_agg(to_jsonb(month_staff.*)), '[]'::jsonb)
  into v_m_salaries_accrued, v_m_salaries_paid, v_m_pending_salaries, v_staff_json
  from month_staff;

  v_m_company_invest := v_m_bills_total + v_m_expenses_total + v_m_salaries_paid;
  v_m_merged_net := v_m_works_profit - v_m_company_invest;

  with month_owners as (
    select
      o.id,
      o.name,
      coalesce(sum(case when ot.tx_type = 'deposit' and ot.tx_date between v_start and v_end then ot.amount_paisa else 0 end), 0)::bigint as deposit_month_paisa,
      coalesce(sum(case when ot.tx_type = 'withdraw' and ot.payment_source = 'owner_balance' and ot.tx_date between v_start and v_end then ot.amount_paisa else 0 end), 0)::bigint as owner_withdraw_month_paisa,
      coalesce(sum(case when ot.tx_type = 'withdraw' and ot.payment_source = 'company_box' and ot.tx_date between v_start and v_end then ot.amount_paisa else 0 end), 0)::bigint as box_withdraw_month_paisa,
      coalesce(sum(case when ot.tx_type = 'direct_spend' and ot.tx_date between v_start and v_end then ot.amount_paisa else 0 end), 0)::bigint as direct_spend_month_paisa,
      coalesce(sum(case when ot.tx_type = 'transfer_in' and ot.tx_date between v_start and v_end then ot.amount_paisa else 0 end), 0)::bigint as transfer_in_month_paisa,
      coalesce(sum(case when ot.tx_type = 'transfer_out' and ot.tx_date between v_start and v_end then ot.amount_paisa else 0 end), 0)::bigint as transfer_out_month_paisa,
      app.get_owner_balance_paisa(o.id) as current_balance_paisa
    from public.ledger_owners o
    left join public.ledger_owner_txns ot on ot.owner_id = o.id
    where o.deleted_at is null
       or exists (
         select 1 from public.ledger_owner_txns ot2
         where ot2.owner_id = o.id
           and ot2.tx_date between v_start and v_end
       )
    group by o.id
    order by o.created_at asc
  )
  select coalesce(jsonb_agg(to_jsonb(month_owners.*)), '[]'::jsonb)
  into v_owners_json
  from month_owners;

  return jsonb_build_object(
    'month', to_char(v_start, 'YYYY-MM-DD'),
    'month_label', trim(to_char(v_start, 'Month YYYY')),
    'period_start', to_char(v_start, 'YYYY-MM-DD'),
    'period_end', to_char(v_end, 'YYYY-MM-DD'),
    'is_month_closed', (v_today > v_end),
    'generated_at', to_char(now() at time zone 'Asia/Dhaka', 'YYYY-MM-DD HH24:MI'),
    'cash_box', jsonb_build_object(
      'opening_balance_paisa', v_opening_cash,
      'cash_in_paisa', v_m_work_in,
      'cash_out_paisa', v_m_cash_out,
      'closing_balance_paisa', v_closing_cash,
      'work_exp_box_paisa', v_m_work_exp_box,
      'staff_paid_box_paisa', v_m_staff_box,
      'bills_paid_box_paisa', v_m_bills_box,
      'owner_draw_box_paisa', v_m_owner_draw_box
    ),
    'profit_merge', jsonb_build_object(
      'works_contract_paisa', v_m_works_contract,
      'works_cost_paisa', v_m_works_cost,
      'works_collected_paisa', v_m_works_collected,
      'works_profit_paisa', v_m_works_profit,
      'client_due_paisa', v_m_client_due,
      'bills_total_paisa', v_m_bills_total,
      'expenses_total_paisa', v_m_expenses_total,
      'unpaid_bills_paisa', v_m_unpaid_bills,
      'salaries_accrued_paisa', v_m_salaries_accrued,
      'salaries_paid_paisa', v_m_salaries_paid,
      'pending_salaries_paisa', v_m_pending_salaries,
      'company_invest_total_paisa', v_m_company_invest,
      'merged_net_profit_paisa', v_m_merged_net
    ),
    'works', v_works_json,
    'workforce', v_staff_json,
    'bills_expenses', v_bills_json,
    'owners', v_owners_json
  );
end $$;

-- 7. Permissions
revoke all on function public.ul_create_owner(text, text, bigint, text, text) from public, anon;
grant execute on function public.ul_create_owner(text, text, bigint, text, text) to authenticated;

revoke all on function public.ul_update_owner_profile(uuid, text, text, text, text) from public, anon;
grant execute on function public.ul_update_owner_profile(uuid, text, text, text, text) to authenticated;

revoke all on function public.ul_set_owner_active(uuid, boolean) from public, anon;
grant execute on function public.ul_set_owner_active(uuid, boolean) to authenticated;
