-- =============================================================================
-- SKS MANAGEMENT — Migration 4: Atomic Financial RPCs, Approvals & Edit Gate
-- =============================================================================

-- 1. Largest-Remainder Split Helper (deterministic, sum always equals total)
create or replace function app.split_largest_remainder(
  p_total_paisa bigint,
  p_share_set_id uuid
)
returns table (
  owner_id uuid,
  basis_points integer,
  share_paisa bigint,
  sort_order integer
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_sign bigint := case when p_total_paisa < 0 then -1 else 1 end;
  v_abs bigint := abs(p_total_paisa);
  v_base_sum bigint;
  v_leftover bigint;
begin
  select coalesce(sum((v_abs * es.basis_points) / 10000), 0)
  into v_base_sum
  from public.equity_shares es
  where es.share_set_id = p_share_set_id;

  if not exists (select 1 from public.equity_shares es where es.share_set_id = p_share_set_id) then
    raise exception 'EQUITY_NOT_CONFIGURED: No equity shares found for set %', p_share_set_id;
  end if;

  v_leftover := v_abs - v_base_sum;

  return query
  with ranked as (
    select
      es.owner_id,
      es.basis_points,
      es.sort_order,
      ((v_abs * es.basis_points) / 10000)::bigint as base_part,
      ((v_abs * es.basis_points) % 10000)::bigint as rem_part,
      row_number() over (
        order by ((v_abs * es.basis_points) % 10000) desc, es.sort_order asc
      ) as rn
    from public.equity_shares es
    where es.share_set_id = p_share_set_id
  )
  select
    r.owner_id,
    r.basis_points,
    (v_sign * (r.base_part + case when r.rn <= v_leftover then 1 else 0 end))::bigint as share_paisa,
    r.sort_order
  from ranked r
  order by r.sort_order asc;
end $$;

create or replace function app.get_effective_share_set(p_date date)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (
      select id from public.equity_share_sets
      where effective_from <= p_date
      order by effective_from desc
      limit 1
    ),
    (
      select id from public.equity_share_sets
      order by effective_from asc
      limit 1
    )
  );
$$;

create or replace function app.get_threshold(p_entity_type text)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select threshold_paisa from public.approval_thresholds where entity_type = p_entity_type),
    (select approval_threshold_paisa from public.app_settings where id = 1),
    1000000::bigint
  );
$$;

create or replace function app.check_idempotency(
  p_action text,
  p_key uuid,
  p_payload jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_hash text;
  v_existing public.idempotency_keys%rowtype;
begin
  if p_key is null then
    raise exception 'IDEMPOTENCY_KEY_REQUIRED';
  end if;

  v_hash := encode(extensions.digest(p_payload::text, 'sha256'), 'hex');

  select * into v_existing
  from public.idempotency_keys
  where user_id = v_uid
    and action_name = p_action
    and idempotency_key = p_key;

  if found then
    if v_existing.request_hash <> v_hash then
      raise exception 'IDEMPOTENCY_CONFLICT: Key % reused with a different payload', p_key;
    end if;
    return v_existing.response_json;
  end if;

  return null;
end $$;

create or replace function app.store_idempotency(
  p_action text,
  p_key uuid,
  p_payload jsonb,
  p_response jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_hash text := encode(extensions.digest(p_payload::text, 'sha256'), 'hex');
begin
  insert into public.idempotency_keys (user_id, action_name, idempotency_key, request_hash, response_json)
  values ((select auth.uid()), p_action, p_key, v_hash, p_response);
end $$;

create or replace function app.lock_and_check_wallet_out(
  p_wallet_id uuid,
  p_amount_paisa bigint
)
returns public.wallets
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_wallet public.wallets%rowtype;
  v_bal bigint;
begin
  select * into v_wallet
  from public.wallets
  where id = p_wallet_id
  for update;

  if not found or not v_wallet.is_active then
    raise exception 'WALLET_NOT_FOUND: Active wallet % not found', p_wallet_id;
  end if;

  select coalesce(sum(case when direction = 'in' then amount_paisa else -amount_paisa end), 0)::bigint
  into v_bal
  from public.wallet_entries
  where wallet_id = p_wallet_id;

  if not v_wallet.allow_negative and (v_bal - p_amount_paisa) < 0 then
    raise exception 'INSUFFICIENT_WALLET_BALANCE: Wallet % has %, requires %', v_wallet.name, v_bal, p_amount_paisa;
  end if;

  return v_wallet;
end $$;

create or replace function app.write_audit(
  p_action text,
  p_entity_type text,
  p_entity_id uuid,
  p_reason text,
  p_before jsonb,
  p_after jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_name text := 'System';
  v_role text := 'super_admin';
  v_slot text := null;
begin
  if v_uid is not null then
    select full_name, role into v_name, v_role from public.profiles where id = v_uid;
    select device_slot into v_slot
    from public.user_device_sessions
    where user_id = v_uid and auth_session_id = app.current_session_id() and is_active = true
    limit 1;
  end if;

  insert into public.audit_logs (
    actor_id, actor_name, actor_role, device_slot, action, entity_type, entity_id, reason, before_json, after_json
  )
  values (
    v_uid, coalesce(v_name, 'System'), coalesce(v_role, 'super_admin'), v_slot,
    p_action, p_entity_type, p_entity_id, p_reason, p_before, p_after
  );
end $$;

-- Internal helper to post an approved/posted expense's ledger effects
create or replace function app.post_expense_ledger(p_expense_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_exp public.expenses%rowtype;
  v_funder record;
  v_split record;
  v_share_set uuid;
  v_company_split boolean;
begin
  select * into v_exp from public.expenses where id = p_expense_id;

  select company_funded_expenses_split into v_company_split from public.app_settings where id = 1;

  for v_funder in
    select * from public.expense_funders where expense_id = p_expense_id
  loop
    if v_funder.funder_type = 'wallet' then
      perform app.lock_and_check_wallet_out(v_funder.wallet_id, v_funder.amount_paisa);
      insert into public.wallet_entries (
        wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id
      )
      values (
        v_funder.wallet_id, v_exp.expense_date, 'out', v_funder.amount_paisa,
        'expense', v_exp.id, v_exp.title, v_exp.created_by_id
      );
    elsif v_funder.funder_type = 'owner_out_of_pocket' then
      if v_exp.treatment = 'operating' then
        insert into public.party_entries (
          person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id
        )
        values (
          v_funder.owner_id, v_exp.expense_date, 'owner_company_b', v_funder.amount_paisa,
          'operating_out_of_pocket', v_exp.id, v_exp.title, v_exp.created_by_id
        );
      elsif v_exp.treatment = 'shared_investment' then
        insert into public.party_entries (
          person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id
        )
        values (
          v_funder.owner_id, v_exp.expense_date, 'owner_partner_q', v_funder.amount_paisa,
          'shared_investment_paid', v_exp.id, v_exp.title, v_exp.created_by_id
        );
      end if;
    end if;
  end loop;

  if v_exp.treatment = 'shared_investment' then
    -- Only split across owners if funded out-of-pocket OR company_funded_expenses_split = true
    if exists (select 1 from public.expense_funders where expense_id = p_expense_id and funder_type = 'owner_out_of_pocket')
       or coalesce(v_company_split, false) then
      v_share_set := coalesce(v_exp.equity_share_set_id, app.get_effective_share_set(v_exp.expense_date));
      update public.expenses set equity_share_set_id = v_share_set where id = v_exp.id;

      for v_split in
        select * from app.split_largest_remainder(v_exp.amount_paisa, v_share_set)
      loop
        insert into public.expense_splits (expense_id, owner_id, basis_points, share_paisa, sort_order)
        values (v_exp.id, v_split.owner_id, v_split.basis_points, v_split.share_paisa, v_split.sort_order);

        if v_split.share_paisa <> 0 then
          insert into public.party_entries (
            person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id
          )
          values (
            v_split.owner_id, v_exp.expense_date, 'owner_partner_q', -v_split.share_paisa,
            'shared_investment_share', v_exp.id, v_exp.title, v_exp.created_by_id
          );
        end if;
      end loop;
    end if;
  end if;
end $$;

-- Internal helper to post an approved payout's ledger + notification effects
create or replace function app.post_payout_ledger(p_payout_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_po public.payouts%rowtype;
  v_payable bigint;
  v_adv bigint;
  v_notif_id uuid;
  v_staff_name text;
begin
  select * into v_po from public.payouts where id = p_payout_id;

  select full_name into v_staff_name from public.profiles where id = v_po.person_id for update;

  select coalesce(sum(amount_paisa), 0)::bigint into v_payable
  from public.party_entries
  where person_id = v_po.person_id and ledger_book = 'staff_earning';

  if v_po.gross_settled_paisa > v_payable then
    raise exception 'PAYOUT_EXCEEDS_PAYABLE: Gross % exceeds payable %', v_po.gross_settled_paisa, v_payable;
  end if;

  select coalesce(sum(amount_paisa), 0)::bigint into v_adv
  from public.party_entries
  where person_id = v_po.person_id and ledger_book = 'staff_advance';

  if v_po.advance_recovered_paisa > least(v_adv, v_po.gross_settled_paisa) then
    raise exception 'RECOVERY_EXCEEDS_ADVANCE: Recovery % exceeds limit %', v_po.advance_recovered_paisa, least(v_adv, v_po.gross_settled_paisa);
  end if;

  if v_po.cash_paid_paisa > 0 then
    perform app.lock_and_check_wallet_out(v_po.wallet_id, v_po.cash_paid_paisa);
    insert into public.wallet_entries (
      wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id
    )
    values (
      v_po.wallet_id, v_po.payout_date, 'out', v_po.cash_paid_paisa,
      'payout', v_po.id, 'Payout ' || v_po.payout_no || ' to ' || v_staff_name, v_po.created_by_id
    );
  end if;

  insert into public.party_entries (
    person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id
  )
  values (
    v_po.person_id, v_po.payout_date, 'staff_earning', -v_po.gross_settled_paisa,
    'payout', v_po.id, 'Payout ' || v_po.payout_no, v_po.created_by_id
  );

  if v_po.advance_recovered_paisa > 0 then
    insert into public.party_entries (
      person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id
    )
    values (
      v_po.person_id, v_po.payout_date, 'staff_advance', -v_po.advance_recovered_paisa,
      'payout_recovery', v_po.id, 'Advance recovery on ' || v_po.payout_no, v_po.created_by_id
    );
  end if;

  -- Atomic notification + delivery rows (failed email/push never rolls back payout!)
  insert into public.notifications (
    recipient_id, category, title_en, title_bn, body_en, body_bn, entity_type, entity_id, metadata
  )
  values (
    v_po.person_id,
    'payout_received',
    'Salary / Payout Received',
    'বেতন / পেমেন্ট সম্পন্ন হয়েছে',
    format('Payout %s processed via %s.', v_po.payout_no, v_po.channel),
    format('%s মাধ্যমে %s পেমেন্ট সম্পন্ন হয়েছে।', v_po.channel, v_po.payout_no),
    'payout',
    v_po.id,
    jsonb_build_object(
      'payout_id', v_po.id,
      'payout_no', v_po.payout_no,
      'gross_settled_paisa', v_po.gross_settled_paisa,
      'advance_recovered_paisa', v_po.advance_recovered_paisa,
      'cash_paid_paisa', v_po.cash_paid_paisa,
      'channel', v_po.channel,
      'payout_date', v_po.payout_date
    )
  )
  returning id into v_notif_id;

  insert into public.notification_deliveries (notification_id, channel, status, next_retry_at)
  values
    (v_notif_id, 'in_app', 'sent', null),
    (v_notif_id, 'email', 'queued', now()),
    (v_notif_id, 'fcm_push', 'queued', now());
end $$;

-- 2. Public Financial RPCs

create or replace function public.save_job(
  p_idempotency_key uuid,
  p_title text,
  p_client_id uuid,
  p_work_date date,
  p_due_date date,
  p_work_method text,
  p_agreed_revenue_paisa bigint,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb := jsonb_build_object(
    'title', p_title, 'client_id', p_client_id, 'work_date', p_work_date,
    'due_date', p_due_date, 'work_method', p_work_method,
    'agreed_revenue_paisa', p_agreed_revenue_paisa, 'notes', p_notes
  );
  v_cached jsonb;
  v_role text;
  v_can boolean;
  v_share_set uuid;
  v_code text;
  v_job public.jobs%rowtype;
  v_resp jsonb;
begin
  if not app.session_ok() then raise exception 'SESSION_REVOKED'; end if;
  v_role := app.current_role();

  if v_role not in ('super_admin', 'owner', 'manager') then
    raise exception 'FORBIDDEN: Role % cannot create jobs', v_role;
  end if;
  if v_role = 'super_admin' and not app.is_super_admin() then
    raise exception 'MFA_REQUIRED';
  end if;
  if v_role = 'manager' then
    select can_create_jobs into v_can from public.manager_permissions where profile_id = (select auth.uid());
    if not coalesce(v_can, false) then raise exception 'FORBIDDEN: Manager lacks job creation permission'; end if;
  end if;

  if app.period_is_locked(p_work_date) then
    raise exception 'PERIOD_LOCKED: % is locked', to_char(p_work_date, 'YYYY-MM');
  end if;

  v_cached := app.check_idempotency('save_job', p_idempotency_key, v_payload);
  if v_cached is not null then return v_cached; end if;

  v_share_set := app.get_effective_share_set(p_work_date);
  v_code := 'JOB-' || to_char(now() at time zone 'Asia/Dhaka', 'YYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 4));

  insert into public.jobs (
    job_code, title, client_id, work_date, due_date, work_method, notes,
    agreed_revenue_paisa, equity_share_set_id
  )
  values (
    v_code, trim(p_title), p_client_id, p_work_date, p_due_date, p_work_method, p_notes,
    p_agreed_revenue_paisa, v_share_set
  )
  returning * into v_job;

  perform app.write_audit('create_job', 'job', v_job.id, 'Job created', null, to_jsonb(v_job));
  v_resp := to_jsonb(v_job);
  perform app.store_idempotency('save_job', p_idempotency_key, v_payload, v_resp);
  return v_resp;
end $$;

create or replace function public.record_collection(
  p_idempotency_key uuid,
  p_job_id uuid,
  p_wallet_id uuid,
  p_amount_paisa bigint,
  p_collection_date date,
  p_reference_no text default null,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb := jsonb_build_object(
    'job_id', p_job_id, 'wallet_id', p_wallet_id, 'amount_paisa', p_amount_paisa,
    'collection_date', p_collection_date, 'reference_no', p_reference_no, 'notes', p_notes
  );
  v_cached jsonb;
  v_role text;
  v_job public.jobs%rowtype;
  v_col public.job_collections%rowtype;
  v_new_collected bigint;
  v_credit bigint;
  v_resp jsonb;
begin
  if not app.session_ok() then raise exception 'SESSION_REVOKED'; end if;
  v_role := app.current_role();
  if v_role not in ('super_admin', 'owner', 'manager') then raise exception 'FORBIDDEN'; end if;
  if v_role = 'super_admin' and not app.is_super_admin() then raise exception 'MFA_REQUIRED'; end if;
  if app.period_is_locked(p_collection_date) then raise exception 'PERIOD_LOCKED'; end if;

  v_cached := app.check_idempotency('record_collection', p_idempotency_key, v_payload);
  if v_cached is not null then return v_cached; end if;

  select * into v_job from public.jobs where id = p_job_id for update;
  if not found or v_job.status = 'voided' then raise exception 'JOB_NOT_AVAILABLE'; end if;

  insert into public.job_collections (job_id, wallet_id, amount_paisa, collection_date, reference_no, notes)
  values (p_job_id, p_wallet_id, p_amount_paisa, p_collection_date, p_reference_no, p_notes)
  returning * into v_col;

  v_new_collected := v_job.collected_paisa + p_amount_paisa;
  v_credit := greatest(0::bigint, v_new_collected - v_job.agreed_revenue_paisa - v_job.written_off_paisa);

  update public.jobs
  set collected_paisa = v_new_collected,
      client_credit_paisa = v_credit
  where id = p_job_id;

  insert into public.wallet_entries (
    wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id
  )
  values (
    p_wallet_id, p_collection_date, 'in', p_amount_paisa,
    'job_collection', v_col.id, 'Collection for ' || v_job.job_code, (select auth.uid())
  );

  perform app.write_audit('record_collection', 'job_collection', v_col.id, 'Collection recorded', null, to_jsonb(v_col));
  v_resp := to_jsonb(v_col);
  perform app.store_idempotency('record_collection', p_idempotency_key, v_payload, v_resp);
  return v_resp;
end $$;

create or replace function public.add_job_bill(
  p_idempotency_key uuid,
  p_job_id uuid,
  p_person_id uuid,
  p_description text,
  p_amount_paisa bigint,
  p_bill_date date,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb := jsonb_build_object(
    'job_id', p_job_id, 'person_id', p_person_id, 'description', p_description,
    'amount_paisa', p_amount_paisa, 'bill_date', p_bill_date, 'notes', p_notes
  );
  v_cached jsonb;
  v_role text;
  v_job public.jobs%rowtype;
  v_person_role text;
  v_threshold bigint;
  v_status text := 'approved';
  v_bill public.job_bills%rowtype;
  v_resp jsonb;
begin
  if not app.session_ok() then raise exception 'SESSION_REVOKED'; end if;
  v_role := app.current_role();
  if v_role not in ('super_admin', 'owner', 'manager') then raise exception 'FORBIDDEN'; end if;
  if v_role = 'super_admin' and not app.is_super_admin() then raise exception 'MFA_REQUIRED'; end if;
  if app.period_is_locked(p_bill_date) then raise exception 'PERIOD_LOCKED'; end if;

  v_cached := app.check_idempotency('add_job_bill', p_idempotency_key, v_payload);
  if v_cached is not null then return v_cached; end if;

  select * into v_job from public.jobs where id = p_job_id for update;
  if not found or v_job.status = 'voided' or v_job.is_locked then raise exception 'JOB_LOCKED_OR_INVALID'; end if;

  select role into v_person_role from public.profiles where id = p_person_id and status = 'active';
  if v_person_role not in ('staff', 'manager') then
    raise exception 'INVALID_PERSON: Job bills apply only to active staff or manager';
  end if;

  v_threshold := app.get_threshold('job_bill');
  if v_role = 'manager' and p_amount_paisa >= v_threshold then
    v_status := 'pending_approval';
  end if;

  insert into public.job_bills (job_id, person_id, description, amount_paisa, bill_date, status, notes)
  values (p_job_id, p_person_id, trim(p_description), p_amount_paisa, p_bill_date, v_status, p_notes)
  returning * into v_bill;

  if v_status = 'approved' then
    insert into public.party_entries (
      person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id
    )
    values (
      p_person_id, p_bill_date, 'staff_earning', p_amount_paisa,
      'job_bill', v_bill.id, v_job.job_code || ': ' || v_bill.description, (select auth.uid())
    );
  else
    insert into public.approvals (entity_type, entity_id, requested_by, amount_paisa, payload_snapshot)
    values ('job_bill', v_bill.id, (select auth.uid()), p_amount_paisa, to_jsonb(v_bill));
  end if;

  perform app.write_audit('add_job_bill', 'job_bill', v_bill.id, 'Job bill created', null, to_jsonb(v_bill));
  v_resp := to_jsonb(v_bill);
  perform app.store_idempotency('add_job_bill', p_idempotency_key, v_payload, v_resp);
  return v_resp;
end $$;

create or replace function public.save_expense(
  p_idempotency_key uuid,
  p_title text,
  p_job_id uuid,
  p_sector_id uuid,
  p_vendor_name text,
  p_expense_date date,
  p_treatment text,
  p_amount_paisa bigint,
  p_funders jsonb,
  p_voucher_photo_path text default null,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb := jsonb_build_object(
    'title', p_title, 'job_id', p_job_id, 'sector_id', p_sector_id,
    'vendor_name', p_vendor_name, 'expense_date', p_expense_date,
    'treatment', p_treatment, 'amount_paisa', p_amount_paisa,
    'funders', p_funders, 'voucher_photo_path', p_voucher_photo_path, 'notes', p_notes
  );
  v_cached jsonb;
  v_role text;
  v_can boolean;
  v_funder jsonb;
  v_funder_sum bigint := 0;
  v_threshold bigint;
  v_status text := 'posted';
  v_voucher text;
  v_exp public.expenses%rowtype;
  v_resp jsonb;
begin
  if not app.session_ok() then raise exception 'SESSION_REVOKED'; end if;
  v_role := app.current_role();
  if v_role not in ('super_admin', 'owner', 'manager') then raise exception 'FORBIDDEN'; end if;
  if v_role = 'super_admin' and not app.is_super_admin() then raise exception 'MFA_REQUIRED'; end if;
  if app.period_is_locked(p_expense_date) then raise exception 'PERIOD_LOCKED'; end if;

  if p_treatment not in ('operating', 'shared_investment') then
    raise exception 'INVALID_TREATMENT';
  end if;

  if v_role = 'manager' then
    select can_create_expenses into v_can from public.manager_permissions where profile_id = (select auth.uid());
    if not coalesce(v_can, false) then raise exception 'FORBIDDEN: Manager lacks expense permission'; end if;
    if p_treatment <> 'operating' then raise exception 'FORBIDDEN: Managers can only log operating expenses'; end if;
  end if;

  if jsonb_typeof(p_funders) <> 'array' or jsonb_array_length(p_funders) = 0 then
    raise exception 'INVALID_FUNDERS: Must specify at least one funder';
  end if;

  for v_funder in select * from jsonb_array_elements(p_funders) loop
    v_funder_sum := v_funder_sum + (v_funder->>'amount_paisa')::bigint;
    if v_role = 'manager' and (v_funder->>'funder_type') <> 'wallet' then
      raise exception 'FORBIDDEN: Manager expenses must be funded from a wallet';
    end if;
  end loop;

  if v_funder_sum <> p_amount_paisa then
    raise exception 'FUNDER_MISMATCH: Funder sum % does not equal amount %', v_funder_sum, p_amount_paisa;
  end if;

  v_cached := app.check_idempotency('save_expense', p_idempotency_key, v_payload);
  if v_cached is not null then return v_cached; end if;

  v_threshold := app.get_threshold('expense');
  if p_amount_paisa >= v_threshold and v_role = 'manager' then
    v_status := 'pending_approval';
  end if;

  v_voucher := 'EXP-' || to_char(now() at time zone 'Asia/Dhaka', 'YYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 4));

  insert into public.expenses (
    voucher_no, title, job_id, sector_id, vendor_name, expense_date,
    treatment, amount_paisa, voucher_photo_path, notes, status
  )
  values (
    v_voucher, trim(p_title), p_job_id, p_sector_id, p_vendor_name, p_expense_date,
    p_treatment, p_amount_paisa, p_voucher_photo_path, p_notes, v_status
  )
  returning * into v_exp;

  for v_funder in select * from jsonb_array_elements(p_funders) loop
    insert into public.expense_funders (expense_id, funder_type, wallet_id, owner_id, amount_paisa)
    values (
      v_exp.id,
      v_funder->>'funder_type',
      nullif(v_funder->>'wallet_id', '')::uuid,
      nullif(v_funder->>'owner_id', '')::uuid,
      (v_funder->>'amount_paisa')::bigint
    );
  end loop;

  if v_status = 'posted' then
    perform app.post_expense_ledger(v_exp.id);
  else
    insert into public.approvals (entity_type, entity_id, requested_by, amount_paisa, payload_snapshot)
    values ('expense', v_exp.id, (select auth.uid()), p_amount_paisa, to_jsonb(v_exp));
  end if;

  perform app.write_audit('save_expense', 'expense', v_exp.id, 'Expense recorded', null, to_jsonb(v_exp));
  v_resp := to_jsonb(v_exp);
  perform app.store_idempotency('save_expense', p_idempotency_key, v_payload, v_resp);
  return v_resp;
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
    'person_id', p_person_id, 'payroll_month', v_month,
    'worked_days', p_worked_days, 'bonus_paisa', p_bonus_paisa,
    'manual_adjustment_paisa', p_manual_adjustment_paisa, 'notes', p_notes
  );
  v_cached jsonb;
  v_days integer;
  v_worked integer;
  v_rate bigint;
  v_prorated bigint;
  v_gross bigint;
  v_role text;
  v_acc public.payroll_accruals%rowtype;
  v_resp jsonb;
begin
  if not app.is_admin_or_owner() then raise exception 'FORBIDDEN: Only Owner or Super Admin runs payroll'; end if;
  if app.period_is_locked(v_month) then raise exception 'PERIOD_LOCKED'; end if;

  v_cached := app.check_idempotency('run_payroll', p_idempotency_key, v_payload);
  if v_cached is not null then return v_cached; end if;

  select role into v_role from public.profiles where id = p_person_id and status = 'active';
  if v_role not in ('staff', 'manager') then raise exception 'INVALID_PERSON'; end if;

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
  end if;

  perform app.write_audit('run_payroll', 'payroll_accrual', v_acc.id, 'Payroll posted', null, to_jsonb(v_acc));
  v_resp := to_jsonb(v_acc);
  perform app.store_idempotency('run_payroll', p_idempotency_key, v_payload, v_resp);
  return v_resp;
end $$;

create or replace function public.give_advance(
  p_idempotency_key uuid,
  p_person_id uuid,
  p_wallet_id uuid,
  p_advance_date date,
  p_amount_paisa bigint,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb := jsonb_build_object(
    'person_id', p_person_id, 'wallet_id', p_wallet_id,
    'advance_date', p_advance_date, 'amount_paisa', p_amount_paisa, 'notes', p_notes
  );
  v_cached jsonb;
  v_role text;
  v_adv public.advances%rowtype;
  v_status text := 'posted';
  v_resp jsonb;
begin
  if not app.session_ok() then raise exception 'SESSION_REVOKED'; end if;
  v_role := app.current_role();
  if v_role not in ('super_admin', 'owner', 'manager') then raise exception 'FORBIDDEN'; end if;
  if v_role = 'super_admin' and not app.is_super_admin() then raise exception 'MFA_REQUIRED'; end if;
  if p_person_id = (select auth.uid()) then raise exception 'SELF_PAY_FORBIDDEN: Cannot issue advance to self'; end if;
  if app.period_is_locked(p_advance_date) then raise exception 'PERIOD_LOCKED'; end if;

  v_cached := app.check_idempotency('give_advance', p_idempotency_key, v_payload);
  if v_cached is not null then return v_cached; end if;

  if v_role = 'manager' and p_amount_paisa >= app.get_threshold('advance') then
    v_status := 'pending_approval';
  end if;

  insert into public.advances (person_id, wallet_id, advance_date, amount_paisa, status, notes)
  values (p_person_id, p_wallet_id, p_advance_date, p_amount_paisa, v_status, p_notes)
  returning * into v_adv;

  if v_status = 'posted' then
    perform app.lock_and_check_wallet_out(p_wallet_id, p_amount_paisa);
    insert into public.wallet_entries (
      wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id
    )
    values (
      p_wallet_id, p_advance_date, 'out', p_amount_paisa,
      'advance', v_adv.id, 'Advance issued', (select auth.uid())
    );
    insert into public.party_entries (
      person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id
    )
    values (
      p_person_id, p_advance_date, 'staff_advance', p_amount_paisa,
      'advance', v_adv.id, 'Advance issued', (select auth.uid())
    );
  else
    insert into public.approvals (entity_type, entity_id, requested_by, amount_paisa, payload_snapshot)
    values ('advance', v_adv.id, (select auth.uid()), p_amount_paisa, to_jsonb(v_adv));
  end if;

  perform app.write_audit('give_advance', 'advance', v_adv.id, 'Advance issued', null, to_jsonb(v_adv));
  v_resp := to_jsonb(v_adv);
  perform app.store_idempotency('give_advance', p_idempotency_key, v_payload, v_resp);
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

  if v_role = 'manager' then
    select * into v_mp from public.manager_permissions where profile_id = (select auth.uid());
    if not coalesce(v_mp.can_issue_payouts, false) then raise exception 'FORBIDDEN: Manager cannot issue payouts'; end if;
    if v_mp.allowed_wallet_id is not null and p_wallet_id is not null and p_wallet_id <> v_mp.allowed_wallet_id then
      raise exception 'FORBIDDEN: Manager restricted to assigned wallet';
    end if;
    if p_gross_settled_paisa >= least(coalesce(v_mp.max_payout_paisa, 1000000), app.get_threshold('payout')) then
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

create or replace function public.allocate_profit(
  p_idempotency_key uuid,
  p_job_id uuid,
  p_allocation_date date,
  p_target_type text,
  p_amount_paisa bigint,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb := jsonb_build_object(
    'job_id', p_job_id, 'allocation_date', p_allocation_date,
    'target_type', p_target_type, 'amount_paisa', p_amount_paisa, 'notes', p_notes
  );
  v_cached jsonb;
  v_job public.jobs%rowtype;
  v_allocatable bigint;
  v_free_cash bigint;
  v_share_set uuid;
  v_split record;
  v_pa public.profit_allocations%rowtype;
  v_created jsonb := '[]'::jsonb;
  v_resp jsonb;
begin
  if not app.is_admin_or_owner() then raise exception 'FORBIDDEN: Only Owner or Super Admin allocates profit'; end if;
  if app.period_is_locked(p_allocation_date) then raise exception 'PERIOD_LOCKED'; end if;
  if p_target_type not in ('business_reserve', 'owner_ledger') then raise exception 'INVALID_TARGET'; end if;

  v_cached := app.check_idempotency('allocate_profit', p_idempotency_key, v_payload);
  if v_cached is not null then return v_cached; end if;

  select * into v_job from public.jobs where id = p_job_id for update;
  if not found or v_job.status = 'voided' then raise exception 'JOB_NOT_FOUND'; end if;

  select allocatable_now_paisa into v_allocatable from public.v_job_profit where job_id = p_job_id;
  select company_free_cash_paisa into v_free_cash from public.v_company_pnl;

  if p_amount_paisa > least(coalesce(v_allocatable, 0), coalesce(v_free_cash, 0)) then
    raise exception 'ALLOCATION_CAP_EXCEEDED: Requested %, allocatable %, free cash %', p_amount_paisa, v_allocatable, v_free_cash;
  end if;

  if p_target_type = 'business_reserve' then
    insert into public.profit_allocations (job_id, allocation_date, target_type, owner_id, amount_paisa, notes)
    values (p_job_id, p_allocation_date, 'business_reserve', null, p_amount_paisa, p_notes)
    returning * into v_pa;
    v_created := v_created || to_jsonb(v_pa);
  else
    v_share_set := coalesce(v_job.equity_share_set_id, app.get_effective_share_set(v_job.work_date));
    for v_split in select * from app.split_largest_remainder(p_amount_paisa, v_share_set) loop
      if v_split.share_paisa > 0 then
        insert into public.profit_allocations (job_id, allocation_date, target_type, owner_id, amount_paisa, notes)
        values (p_job_id, p_allocation_date, 'owner_ledger', v_split.owner_id, v_split.share_paisa, p_notes)
        returning * into v_pa;

        insert into public.party_entries (
          person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id
        )
        values (
          v_split.owner_id, p_allocation_date, 'owner_company_b', v_split.share_paisa,
          'profit_allocation', v_pa.id, 'Profit share from ' || v_job.job_code, (select auth.uid())
        );

        v_created := v_created || to_jsonb(v_pa);
      end if;
    end loop;
  end if;

  perform app.write_audit('allocate_profit', 'job', p_job_id, 'Profit allocated', null, v_created);
  v_resp := jsonb_build_object('allocations', v_created);
  perform app.store_idempotency('allocate_profit', p_idempotency_key, v_payload, v_resp);
  return v_resp;
end $$;

create or replace function public.record_drawing(
  p_idempotency_key uuid,
  p_owner_id uuid,
  p_wallet_id uuid,
  p_tx_date date,
  p_amount_paisa bigint,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb := jsonb_build_object(
    'owner_id', p_owner_id, 'wallet_id', p_wallet_id, 'tx_date', p_tx_date,
    'amount_paisa', p_amount_paisa, 'notes', p_notes
  );
  v_cached jsonb;
  v_b_bal bigint;
  v_threshold bigint;
  v_status text := 'posted';
  v_no text;
  v_tx public.owner_transactions%rowtype;
  v_resp jsonb;
begin
  if not app.is_admin_or_owner() then raise exception 'FORBIDDEN'; end if;
  if app.period_is_locked(p_tx_date) then raise exception 'PERIOD_LOCKED'; end if;

  v_cached := app.check_idempotency('record_drawing', p_idempotency_key, v_payload);
  if v_cached is not null then return v_cached; end if;

  select company_account_b_paisa into v_b_bal from public.v_owner_position where owner_id = p_owner_id;
  v_threshold := app.get_threshold('drawing');

  if p_amount_paisa >= v_threshold or p_amount_paisa > coalesce(v_b_bal, 0) or p_owner_id = (select auth.uid()) then
    v_status := 'pending_approval';
  end if;

  v_no := 'DRW-' || to_char(now() at time zone 'Asia/Dhaka', 'YYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 4));

  insert into public.owner_transactions (tx_no, tx_type, tx_date, owner_id, wallet_id, amount_paisa, status, notes)
  values (v_no, 'drawing', p_tx_date, p_owner_id, p_wallet_id, p_amount_paisa, v_status, p_notes)
  returning * into v_tx;

  if v_status = 'posted' then
    perform app.lock_and_check_wallet_out(p_wallet_id, p_amount_paisa);
    insert into public.wallet_entries (
      wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id
    )
    values (
      p_wallet_id, p_tx_date, 'out', p_amount_paisa,
      'owner_drawing', v_tx.id, 'Owner drawing ' || v_no, (select auth.uid())
    );
    insert into public.party_entries (
      person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id
    )
    values (
      p_owner_id, p_tx_date, 'owner_company_b', -p_amount_paisa,
      'owner_drawing', v_tx.id, 'Owner drawing ' || v_no, (select auth.uid())
    );
  else
    insert into public.approvals (entity_type, entity_id, requested_by, amount_paisa, payload_snapshot)
    values ('drawing', v_tx.id, (select auth.uid()), p_amount_paisa, to_jsonb(v_tx));
  end if;

  perform app.write_audit('record_drawing', 'owner_transaction', v_tx.id, 'Owner drawing recorded', null, to_jsonb(v_tx));
  v_resp := to_jsonb(v_tx);
  perform app.store_idempotency('record_drawing', p_idempotency_key, v_payload, v_resp);
  return v_resp;
end $$;

create or replace function public.record_settlement(
  p_idempotency_key uuid,
  p_tx_type text,
  p_owner_id uuid,
  p_counterparty_owner_id uuid,
  p_wallet_id uuid,
  p_tx_date date,
  p_amount_paisa bigint,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb := jsonb_build_object(
    'tx_type', p_tx_type, 'owner_id', p_owner_id, 'counterparty_owner_id', p_counterparty_owner_id,
    'wallet_id', p_wallet_id, 'tx_date', p_tx_date, 'amount_paisa', p_amount_paisa, 'notes', p_notes
  );
  v_cached jsonb;
  v_no text;
  v_tx public.owner_transactions%rowtype;
  v_resp jsonb;
begin
  if not app.is_admin_or_owner() then raise exception 'FORBIDDEN'; end if;
  if app.period_is_locked(p_tx_date) then raise exception 'PERIOD_LOCKED'; end if;
  if p_tx_type not in ('reimbursement', 'partner_settlement', 'capital_deposit', 'opening_balance') then
    raise exception 'INVALID_SETTLEMENT_TYPE';
  end if;

  v_cached := app.check_idempotency('record_settlement', p_idempotency_key, v_payload);
  if v_cached is not null then return v_cached; end if;

  v_no := 'STL-' || to_char(now() at time zone 'Asia/Dhaka', 'YYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 4));

  insert into public.owner_transactions (
    tx_no, tx_type, tx_date, owner_id, counterparty_owner_id, wallet_id, amount_paisa, status, notes
  )
  values (
    v_no, p_tx_type, p_tx_date, p_owner_id, p_counterparty_owner_id, p_wallet_id, p_amount_paisa, 'posted', p_notes
  )
  returning * into v_tx;

  if p_tx_type = 'reimbursement' then
    perform app.lock_and_check_wallet_out(p_wallet_id, p_amount_paisa);
    insert into public.wallet_entries (wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id)
    values (p_wallet_id, p_tx_date, 'out', p_amount_paisa, 'owner_reimbursement', v_tx.id, 'Reimbursement ' || v_no, (select auth.uid()));
    insert into public.party_entries (person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id)
    values (p_owner_id, p_tx_date, 'owner_company_b', -p_amount_paisa, 'reimbursement', v_tx.id, 'Reimbursement ' || v_no, (select auth.uid()));
  elsif p_tx_type = 'partner_settlement' then
    -- owner_id pays counterparty_owner_id: preserves SUM(Q_i) = 0
    insert into public.party_entries (person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id)
    values
      (p_owner_id, p_tx_date, 'owner_partner_q', p_amount_paisa, 'partner_settlement', v_tx.id, 'Paid partner settlement ' || v_no, (select auth.uid())),
      (p_counterparty_owner_id, p_tx_date, 'owner_partner_q', -p_amount_paisa, 'partner_settlement', v_tx.id, 'Received partner settlement ' || v_no, (select auth.uid()));
  elsif p_tx_type = 'capital_deposit' then
    insert into public.wallet_entries (wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id)
    values (p_wallet_id, p_tx_date, 'in', p_amount_paisa, 'owner_deposit', v_tx.id, 'Capital deposit ' || v_no, (select auth.uid()));
    insert into public.party_entries (person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id)
    values (p_owner_id, p_tx_date, 'owner_company_b', p_amount_paisa, 'capital_deposit', v_tx.id, 'Capital deposit ' || v_no, (select auth.uid()));
  elsif p_tx_type = 'opening_balance' then
    insert into public.party_entries (person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id)
    values (p_owner_id, p_tx_date, 'owner_company_b', p_amount_paisa, 'opening_balance', v_tx.id, 'Opening balance ' || v_no, (select auth.uid()));
  end if;

  perform app.write_audit('record_settlement', 'owner_transaction', v_tx.id, 'Settlement posted', null, to_jsonb(v_tx));
  v_resp := to_jsonb(v_tx);
  perform app.store_idempotency('record_settlement', p_idempotency_key, v_payload, v_resp);
  return v_resp;
end $$;

create or replace function public.transfer_wallet(
  p_idempotency_key uuid,
  p_from_wallet_id uuid,
  p_to_wallet_id uuid,
  p_transfer_date date,
  p_amount_paisa bigint,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb := jsonb_build_object(
    'from_wallet_id', p_from_wallet_id, 'to_wallet_id', p_to_wallet_id,
    'transfer_date', p_transfer_date, 'amount_paisa', p_amount_paisa, 'notes', p_notes
  );
  v_cached jsonb;
  v_transfer_id uuid := gen_random_uuid();
  v_resp jsonb;
begin
  if not app.is_admin_or_owner() then raise exception 'FORBIDDEN'; end if;
  if p_from_wallet_id = p_to_wallet_id then raise exception 'INVALID_WALLET: Cannot transfer to same wallet'; end if;
  if app.period_is_locked(p_transfer_date) then raise exception 'PERIOD_LOCKED'; end if;

  v_cached := app.check_idempotency('transfer_wallet', p_idempotency_key, v_payload);
  if v_cached is not null then return v_cached; end if;

  perform app.lock_and_check_wallet_out(p_from_wallet_id, p_amount_paisa);

  insert into public.wallet_entries (wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id)
  values
    (p_from_wallet_id, p_transfer_date, 'out', p_amount_paisa, 'transfer', v_transfer_id, coalesce(p_notes, 'Wallet transfer out'), (select auth.uid())),
    (p_to_wallet_id, p_transfer_date, 'in', p_amount_paisa, 'transfer', v_transfer_id, coalesce(p_notes, 'Wallet transfer in'), (select auth.uid()));

  v_resp := jsonb_build_object('transfer_id', v_transfer_id, 'amount_paisa', p_amount_paisa, 'transfer_date', p_transfer_date);
  perform app.write_audit('transfer_wallet', 'wallet_transfer', v_transfer_id, coalesce(p_notes, 'Wallet transfer'), null, v_resp);
  perform app.store_idempotency('transfer_wallet', p_idempotency_key, v_payload, v_resp);
  return v_resp;
end $$;

create or replace function public.decide_approval(
  p_approval_id uuid,
  p_decision text,
  p_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_app public.approvals%rowtype;
  v_owner_count integer;
  v_uid uuid := (select auth.uid());
  v_role text := app.current_role();
  v_po public.payouts%rowtype;
  v_adv public.advances%rowtype;
  v_tx public.owner_transactions%rowtype;
  v_bill public.job_bills%rowtype;
  v_job public.jobs%rowtype;
begin
  if not app.is_admin_or_owner() then raise exception 'FORBIDDEN: Only Owner or Super Admin decides approvals'; end if;
  if p_decision not in ('approved', 'rejected') then raise exception 'INVALID_DECISION'; end if;

  select * into v_app from public.approvals where id = p_approval_id for update;
  if not found or v_app.status <> 'pending' then raise exception 'APPROVAL_NOT_PENDING'; end if;

  if v_app.requested_by = v_uid then
    raise exception 'SELF_APPROVAL_FORBIDDEN: Nobody approves their own request';
  end if;

  select count(*) into v_owner_count from public.profiles where role = 'owner' and status = 'active';
  if v_role = 'super_admin' and v_owner_count > 1 then
    -- Allow super_admin on drawings if only 1 other owner? Rule: With only one Owner, Super Admin approves.
    if v_app.entity_type = 'drawing' and v_owner_count > 1 then
      raise exception 'CO_OWNER_REQUIRED: Multiple active owners exist; co-owner must decide';
    end if;
  end if;

  update public.approvals
  set status = p_decision,
      decided_by = v_uid,
      decided_at = now(),
      decision_note = p_note
  where id = p_approval_id;

  if v_app.entity_type = 'expense' then
    update public.expenses set status = case when p_decision = 'approved' then 'posted' else 'rejected' end where id = v_app.entity_id;
    if p_decision = 'approved' then perform app.post_expense_ledger(v_app.entity_id); end if;
  elsif v_app.entity_type = 'payout' then
    update public.payouts set status = case when p_decision = 'approved' then 'posted' else 'rejected' end where id = v_app.entity_id returning * into v_po;
    if p_decision = 'approved' then perform app.post_payout_ledger(v_po.id); end if;
  elsif v_app.entity_type = 'advance' then
    update public.advances set status = case when p_decision = 'approved' then 'posted' else 'rejected' end where id = v_app.entity_id returning * into v_adv;
    if p_decision = 'approved' then
      perform app.lock_and_check_wallet_out(v_adv.wallet_id, v_adv.amount_paisa);
      insert into public.wallet_entries (wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id)
      values (v_adv.wallet_id, v_adv.advance_date, 'out', v_adv.amount_paisa, 'advance', v_adv.id, 'Approved advance', v_adv.created_by_id);
      insert into public.party_entries (person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id)
      values (v_adv.person_id, v_adv.advance_date, 'staff_advance', v_adv.amount_paisa, 'advance', v_adv.id, 'Approved advance', v_adv.created_by_id);
    end if;
  elsif v_app.entity_type = 'drawing' then
    update public.owner_transactions set status = case when p_decision = 'approved' then 'posted' else 'rejected' end where id = v_app.entity_id returning * into v_tx;
    if p_decision = 'approved' then
      perform app.lock_and_check_wallet_out(v_tx.wallet_id, v_tx.amount_paisa);
      insert into public.wallet_entries (wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id)
      values (v_tx.wallet_id, v_tx.tx_date, 'out', v_tx.amount_paisa, 'owner_drawing', v_tx.id, 'Approved drawing ' || v_tx.tx_no, v_tx.created_by_id);
      insert into public.party_entries (person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id)
      values (v_tx.owner_id, v_tx.tx_date, 'owner_company_b', -v_tx.amount_paisa, 'owner_drawing', v_tx.id, 'Approved drawing ' || v_tx.tx_no, v_tx.created_by_id);
    end if;
  elsif v_app.entity_type = 'job_bill' then
    update public.job_bills set status = case when p_decision = 'approved' then 'approved' else 'rejected' end where id = v_app.entity_id returning * into v_bill;
    if p_decision = 'approved' then
      select * into v_job from public.jobs where id = v_bill.job_id;
      insert into public.party_entries (person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id)
      values (v_bill.person_id, v_bill.bill_date, 'staff_earning', v_bill.amount_paisa, 'job_bill', v_bill.id, v_job.job_code || ': ' || v_bill.description, v_bill.created_by_id);
    end if;
  end if;

  perform app.write_audit('decide_approval', v_app.entity_type, v_app.entity_id, p_note, jsonb_build_object('status', 'pending'), jsonb_build_object('status', p_decision));
  return jsonb_build_object('approval_id', v_app.id, 'status', p_decision);
end $$;

create or replace function public.apply_financial_edit(
  p_grant_token text,
  p_target_table text,
  p_target_id uuid,
  p_payload jsonb,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_sid uuid := app.current_session_id();
  v_role text := app.current_role();
  v_grant_hash text;
  v_payload_hash text;
  v_grant public.edit_grants%rowtype;
  v_job public.jobs%rowtype;
  v_exp public.expenses%rowtype;
  v_before jsonb;
  v_after jsonb;
  v_can boolean;
begin
  if not app.session_ok() then raise exception 'SESSION_REVOKED'; end if;
  if v_role not in ('super_admin', 'owner', 'manager') then raise exception 'FORBIDDEN'; end if;
  if v_role = 'super_admin' and not app.is_super_admin() then raise exception 'MFA_REQUIRED'; end if;
  if length(trim(coalesce(p_reason, ''))) < 10 then
    raise exception 'REASON_TOO_SHORT: Edit reason must be at least 10 characters';
  end if;

  v_grant_hash := encode(extensions.digest(p_grant_token, 'sha256'), 'hex');
  v_payload_hash := encode(extensions.digest(p_payload::text, 'sha256'), 'hex');

  select * into v_grant
  from public.edit_grants
  where grant_hash = v_grant_hash
  for update;

  if not found then raise exception 'INVALID_EDIT_GRANT'; end if;
  if v_grant.consumed_at is not null then raise exception 'EDIT_GRANT_REUSED'; end if;
  if v_grant.expires_at < now() then raise exception 'EDIT_GRANT_EXPIRED'; end if;
  if v_grant.user_id <> v_uid or v_grant.auth_session_id <> v_sid then raise exception 'EDIT_GRANT_SESSION_MISMATCH'; end if;
  if v_grant.target_table <> p_target_table or v_grant.target_id <> p_target_id then raise exception 'EDIT_GRANT_TARGET_MISMATCH'; end if;
  if v_grant.payload_sha256 <> v_payload_hash then raise exception 'EDIT_GRANT_PAYLOAD_TAMPERED'; end if;

  update public.edit_grants set consumed_at = now() where id = v_grant.id;

  if p_target_table = 'jobs' then
    select * into v_job from public.jobs where id = p_target_id for update;
    if not found then raise exception 'RECORD_NOT_FOUND'; end if;
    if v_job.version <> v_grant.target_version then raise exception 'VERSION_CONFLICT: Refresh record before editing'; end if;
    if v_job.is_locked or app.period_is_locked(v_job.work_date) then
      raise exception 'LOCKED_RECORD: Cannot overwrite locked job or period; create linked adjustment in open period';
    end if;
    if v_role = 'manager' then
      select can_edit_own_jobs into v_can from public.manager_permissions where profile_id = v_uid;
      if not coalesce(v_can, false) or v_job.created_by_id <> v_uid then
        raise exception 'FORBIDDEN: Manager can only edit own unlocked jobs';
      end if;
    end if;

    v_before := to_jsonb(v_job);
    update public.jobs
    set title = coalesce(nullif(p_payload->>'title', ''), title),
        work_method = coalesce(p_payload->>'work_method', work_method),
        notes = coalesce(p_payload->>'notes', notes),
        agreed_revenue_paisa = coalesce((p_payload->>'agreed_revenue_paisa')::bigint, agreed_revenue_paisa),
        due_date = coalesce((p_payload->>'due_date')::date, due_date),
        status = coalesce(nullif(p_payload->>'status', ''), status)
    where id = p_target_id
    returning * into v_job;
    v_after := to_jsonb(v_job);

  elsif p_target_table = 'expenses' then
    select * into v_exp from public.expenses where id = p_target_id for update;
    if not found then raise exception 'RECORD_NOT_FOUND'; end if;
    if v_exp.version <> v_grant.target_version then raise exception 'VERSION_CONFLICT: Refresh record before editing'; end if;
    if v_exp.is_locked or app.period_is_locked(v_exp.expense_date) then
      raise exception 'LOCKED_RECORD: Cannot overwrite locked expense or period; create reversal in open period';
    end if;
    if v_role = 'manager' then
      select can_edit_own_expenses into v_can from public.manager_permissions where profile_id = v_uid;
      if not coalesce(v_can, false) or v_exp.created_by_id <> v_uid or v_exp.treatment <> 'operating' then
        raise exception 'FORBIDDEN: Manager can only edit own operating expenses';
      end if;
    end if;

    v_before := to_jsonb(v_exp);
    -- If status changes to voided, reverse ledger postings cleanly via negative/opposite entries
    if (p_payload->>'status') = 'voided' and v_exp.status = 'posted' then
      insert into public.wallet_entries (wallet_id, entry_date, direction, amount_paisa, source_type, source_id, description, created_by_id)
      select wallet_id, app.today_dhaka(), case when direction = 'out' then 'in' else 'out' end, amount_paisa, 'reversal', v_exp.id, 'Void reversal: ' || v_exp.voucher_no, v_uid
      from public.wallet_entries where source_type = 'expense' and source_id = v_exp.id;

      insert into public.party_entries (person_id, entry_date, ledger_book, amount_paisa, source_type, source_id, description, created_by_id)
      select person_id, app.today_dhaka(), ledger_book, -amount_paisa, 'expense_reversal', v_exp.id, 'Void reversal: ' || v_exp.voucher_no, v_uid
      from public.party_entries where source_type in ('operating_out_of_pocket', 'shared_investment_paid', 'shared_investment_share') and source_id = v_exp.id;
    end if;

    update public.expenses
    set title = coalesce(nullif(p_payload->>'title', ''), title),
        vendor_name = coalesce(p_payload->>'vendor_name', vendor_name),
        notes = coalesce(p_payload->>'notes', notes),
        status = coalesce(nullif(p_payload->>'status', ''), status)
    where id = p_target_id
    returning * into v_exp;
    v_after := to_jsonb(v_exp);
  else
    raise exception 'UNSUPPORTED_EDIT_TABLE: %', p_target_table;
  end if;

  perform app.write_audit('apply_financial_edit', p_target_table, p_target_id, p_reason, v_before, v_after);
  return v_after;
end $$;

create or replace function public.lock_period(
  p_period_month date,
  p_reason text default 'Period closed'
)
returns public.period_locks
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_month date := date_trunc('month', p_period_month)::date;
  v_lock public.period_locks%rowtype;
begin
  if not app.is_admin_or_owner() then raise exception 'FORBIDDEN'; end if;

  insert into public.period_locks (period_month, is_locked, locked_by, locked_at, reason)
  values (v_month, true, (select auth.uid()), now(), p_reason)
  on conflict (period_month) do update
  set is_locked = true,
      locked_by = (select auth.uid()),
      locked_at = now(),
      reason = p_reason
  returning * into v_lock;

  perform app.write_audit('lock_period', 'period_lock', gen_random_uuid(), p_reason, null, to_jsonb(v_lock));
  return v_lock;
end $$;

create or replace function public.unlock_period(
  p_period_month date,
  p_reason text
)
returns public.period_locks
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_month date := date_trunc('month', p_period_month)::date;
  v_lock public.period_locks%rowtype;
begin
  if not app.is_super_admin() then raise exception 'FORBIDDEN: Only Super Admin (AAL2) can unlock a closed period'; end if;
  if length(trim(coalesce(p_reason, ''))) < 10 then raise exception 'REASON_TOO_SHORT'; end if;

  update public.period_locks
  set is_locked = false,
      unlocked_by = (select auth.uid()),
      unlocked_at = now(),
      reason = p_reason
  where period_month = v_month
  returning * into v_lock;

  perform app.write_audit('unlock_period', 'period_lock', gen_random_uuid(), p_reason, jsonb_build_object('is_locked', true), to_jsonb(v_lock));
  return v_lock;
end $$;

create or replace function public.mark_notification_read(p_notification_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not app.session_ok() then raise exception 'SESSION_REVOKED'; end if;

  update public.notifications
  set read_at = coalesce(read_at, now())
  where id = p_notification_id
    and recipient_id = (select auth.uid());

  return found;
end $$;

-- Lock down all internal helpers & expose ONLY intended public RPCs to authenticated
revoke execute on all functions in schema app from public, anon;
grant execute on all functions in schema app to authenticated;

revoke execute on function app.post_expense_ledger(uuid) from public, anon, authenticated;
revoke execute on function app.post_payout_ledger(uuid) from public, anon, authenticated;
revoke execute on function app.check_idempotency(text, uuid, jsonb) from public, anon, authenticated;
revoke execute on function app.store_idempotency(text, uuid, jsonb, jsonb) from public, anon, authenticated;
revoke execute on function app.lock_and_check_wallet_out(uuid, bigint) from public, anon, authenticated;
revoke execute on function app.write_audit(text, text, uuid, text, jsonb, jsonb) from public, anon, authenticated;

do $$
declare
  v_fn text;
  v_rpcs text[] := array[
    'public.save_job(uuid, text, uuid, date, date, text, bigint, text)',
    'public.record_collection(uuid, uuid, uuid, bigint, date, text, text)',
    'public.add_job_bill(uuid, uuid, uuid, text, bigint, date, text)',
    'public.save_expense(uuid, text, uuid, uuid, text, date, text, bigint, jsonb, text, text)',
    'public.run_payroll(uuid, uuid, date, integer, bigint, bigint, text)',
    'public.give_advance(uuid, uuid, uuid, date, bigint, text)',
    'public.execute_payout(uuid, uuid, uuid, date, text, bigint, bigint, text, text)',
    'public.allocate_profit(uuid, uuid, date, text, bigint, text)',
    'public.record_drawing(uuid, uuid, uuid, date, bigint, text)',
    'public.record_settlement(uuid, text, uuid, uuid, uuid, date, bigint, text)',
    'public.transfer_wallet(uuid, uuid, uuid, date, bigint, text)',
    'public.decide_approval(uuid, text, text)',
    'public.apply_financial_edit(text, text, uuid, jsonb, text)',
    'public.lock_period(date, text)',
    'public.unlock_period(date, text)',
    'public.mark_notification_read(uuid)'
  ];
begin
  foreach v_fn in array v_rpcs loop
    execute format('revoke execute on function %s from public, anon', v_fn);
    execute format('grant execute on function %s to authenticated', v_fn);
  end loop;
end $$;
