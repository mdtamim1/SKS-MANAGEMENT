-- =============================================================================
-- SKS MANAGEMENT — Phase 4 Migration: save_client, save_equity_share_set & voucher paths
-- =============================================================================

create or replace function public.save_client(
  p_idempotency_key uuid,
  p_name text,
  p_phone text default null,
  p_email text default null,
  p_company text default null,
  p_address text default null,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb := jsonb_build_object(
    'name', p_name, 'phone', p_phone, 'email', p_email,
    'company', p_company, 'address', p_address, 'notes', p_notes
  );
  v_cached jsonb;
  v_role text;
  v_client public.clients%rowtype;
  v_resp jsonb;
begin
  if not app.session_ok() then raise exception 'SESSION_REVOKED'; end if;
  v_role := app.current_role();
  if v_role not in ('super_admin', 'owner', 'manager') then raise exception 'FORBIDDEN'; end if;
  if v_role = 'super_admin' and not app.is_super_admin() then raise exception 'MFA_REQUIRED'; end if;
  if trim(coalesce(p_name, '')) = '' then raise exception 'INVALID_NAME'; end if;

  v_cached := app.check_idempotency('save_client', p_idempotency_key, v_payload);
  if v_cached is not null then return v_cached; end if;

  insert into public.clients (name, phone, email, company, address, notes)
  values (trim(p_name), nullif(trim(p_phone), ''), nullif(trim(p_email), ''), nullif(trim(p_company), ''), nullif(trim(p_address), ''), nullif(trim(p_notes), ''))
  returning * into v_client;

  perform app.write_audit('save_client', 'client', v_client.id, 'Client created', null, to_jsonb(v_client));
  v_resp := to_jsonb(v_client);
  perform app.store_idempotency('save_client', p_idempotency_key, v_payload, v_resp);
  return v_resp;
end $$;

create or replace function public.save_equity_share_set(
  p_effective_from date,
  p_shares jsonb,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_set public.equity_share_sets%rowtype;
  v_item jsonb;
  v_idx integer := 0;
  v_items jsonb := '[]'::jsonb;
  v_row public.equity_shares%rowtype;
begin
  if not app.is_admin_or_owner() then raise exception 'FORBIDDEN: Only Owner or Super Admin configures equity'; end if;
  if jsonb_typeof(p_shares) <> 'array' or jsonb_array_length(p_shares) = 0 then
    raise exception 'INVALID_SHARES: Provide non-empty array of owner_id + basis_points';
  end if;

  insert into public.equity_share_sets (effective_from, notes, created_by)
  values (p_effective_from, p_notes, (select auth.uid()))
  returning * into v_set;

  for v_item in select * from jsonb_array_elements(p_shares) loop
    v_idx := v_idx + 1;
    insert into public.equity_shares (share_set_id, owner_id, basis_points, sort_order)
    values (
      v_set.id,
      (v_item->>'owner_id')::uuid,
      (v_item->>'basis_points')::integer,
      coalesce((v_item->>'sort_order')::integer, v_idx)
    )
    returning * into v_row;
    v_items := v_items || to_jsonb(v_row);
  end loop;

  perform app.write_audit('save_equity_share_set', 'equity_share_set', v_set.id, coalesce(p_notes, 'Equity share set configured'), null, jsonb_build_object('set', v_set, 'shares', v_items));
  return jsonb_build_object('set', v_set, 'shares', v_items);
end $$;

revoke execute on function public.save_client(uuid, text, text, text, text, text, text) from public, anon;
grant execute on function public.save_client(uuid, text, text, text, text, text, text) to authenticated;

revoke execute on function public.save_equity_share_set(date, jsonb, text) from public, anon;
grant execute on function public.save_equity_share_set(date, jsonb, text) to authenticated;

-- Refine vouchers storage bucket path policy to support pre-commit treatment folder isolation:
-- vouchers/operating/<uuid>.jpg (Admin/Owner/Manager)
-- vouchers/shared_investment/<uuid>.jpg (Admin/Owner ONLY)
drop policy if exists vouchers_select on storage.objects;
drop policy if exists vouchers_insert on storage.objects;

create policy vouchers_select on storage.objects
  for select to authenticated
  using (
    bucket_id = 'vouchers'
    and (
      (select app.is_admin_or_owner())
      or (
        (select app.is_manager())
        and (storage.foldername(name))[1] = 'operating'
      )
    )
  );

create policy vouchers_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'vouchers'
    and (
      (select app.is_admin_or_owner())
      or (
        (select app.is_manager())
        and (storage.foldername(name))[1] = 'operating'
      )
    )
  );
