-- =============================================================================
-- SKS MANAGEMENT — Free Tier Protection:
-- 1. Heartbeat table for scheduled external Keep-Alive pings
-- 2. Authenticated + AAL2 Full Unified Ledger JSON Backup RPC
-- =============================================================================

-- 1. Keep-alive heartbeat table (Service Role only; zero public/authenticated exposure)
create table if not exists public.app_keepalive_heartbeats (
  id smallint primary key check (id = 1),
  last_ping_at timestamptz not null default now(),
  ping_count bigint not null default 0,
  source text not null default 'github_actions'
);

alter table public.app_keepalive_heartbeats enable row level security;
revoke all on public.app_keepalive_heartbeats from public, anon, authenticated;

insert into public.app_keepalive_heartbeats (id, last_ping_at, ping_count, source)
values (1, now(), 0, 'migration_init')
on conflict (id) do nothing;

-- 2. One-click Full Ledger Backup RPC for Monthly Audit export
create or replace function public.ul_export_full_backup()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_backup_id uuid := gen_random_uuid();
  v_owners jsonb := '[]'::jsonb;
  v_owner_txns jsonb := '[]'::jsonb;
  v_staff jsonb := '[]'::jsonb;
  v_staff_txns jsonb := '[]'::jsonb;
  v_works jsonb := '[]'::jsonb;
  v_work_txns jsonb := '[]'::jsonb;
  v_bills jsonb := '[]'::jsonb;
  v_dashboard jsonb := '{}'::jsonb;
begin
  if not app.is_unified_operator() then
    raise exception 'FORBIDDEN';
  end if;

  select coalesce(jsonb_agg(to_jsonb(t.*) order by t.created_at asc, t.id asc), '[]'::jsonb)
  into v_owners from public.ledger_owners t;

  select coalesce(jsonb_agg(to_jsonb(t.*) order by t.tx_date desc, t.created_at desc), '[]'::jsonb)
  into v_owner_txns from public.ledger_owner_txns t;

  select coalesce(jsonb_agg(to_jsonb(t.*) order by t.created_at asc, t.id asc), '[]'::jsonb)
  into v_staff from public.ledger_staff t;

  select coalesce(jsonb_agg(to_jsonb(t.*) order by t.tx_date desc, t.created_at desc), '[]'::jsonb)
  into v_staff_txns from public.ledger_staff_txns t;

  select coalesce(jsonb_agg(to_jsonb(t.*) order by t.work_date desc, t.created_at desc), '[]'::jsonb)
  into v_works from public.ledger_works t;

  select coalesce(jsonb_agg(to_jsonb(t.*) order by t.tx_date desc, t.created_at desc), '[]'::jsonb)
  into v_work_txns from public.ledger_work_txns t;

  select coalesce(jsonb_agg(to_jsonb(t.*) order by t.tx_date desc, t.created_at desc), '[]'::jsonb)
  into v_bills from public.ledger_bills_expenses t;

  select coalesce(to_jsonb(d.*), '{}'::jsonb)
  into v_dashboard from public.v_company_box_dashboard d limit 1;

  return jsonb_build_object(
    'backup_id', v_backup_id,
    'schema_version', 'sks-management-unified-v1',
    'exported_at', now(),
    'exported_at_dhaka', to_char(now() at time zone 'Asia/Dhaka', 'YYYY-MM-DD HH24:MI:SS'),
    'counts', jsonb_build_object(
      'ledger_owners', jsonb_array_length(v_owners),
      'ledger_owner_txns', jsonb_array_length(v_owner_txns),
      'ledger_staff', jsonb_array_length(v_staff),
      'ledger_staff_txns', jsonb_array_length(v_staff_txns),
      'ledger_works', jsonb_array_length(v_works),
      'ledger_work_txns', jsonb_array_length(v_work_txns),
      'ledger_bills_expenses', jsonb_array_length(v_bills)
    ),
    'dashboard_snapshot', v_dashboard,
    'tables', jsonb_build_object(
      'ledger_owners', v_owners,
      'ledger_owner_txns', v_owner_txns,
      'ledger_staff', v_staff,
      'ledger_staff_txns', v_staff_txns,
      'ledger_works', v_works,
      'ledger_work_txns', v_work_txns,
      'ledger_bills_expenses', v_bills
    )
  );
end $$;

revoke all on function public.ul_export_full_backup() from public, anon;
grant execute on function public.ul_export_full_backup() to authenticated;
