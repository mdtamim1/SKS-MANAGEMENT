-- Fix PL/pgSQL scalar variable v_owner_name in ul_add_staff_txn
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

  select full_name into v_person_name from public.ledger_staff where id = p_person_id;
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
          select name into v_owner_name from public.ledger_owners where id = v_rec.owner_id for update;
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
        select name into v_owner_name from public.ledger_owners where id = p_owner_id for update;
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
        where is_active = true;

        v_n := coalesce(array_length(v_owner_ids, 1), 0);
        if v_n = 0 then
          raise exception 'Add at least one Owner before paying from Owner balance';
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
