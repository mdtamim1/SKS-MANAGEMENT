-- =============================================================================
-- SKS MANAGEMENT — Phase 7 Fix: Ensure EVERY ledger & directory table
-- subscribed by ledgerRealtimeSyncProvider is registered in supabase_realtime.
-- =============================================================================

do $$
declare
  v_table text;
  v_tables text[] := array[
    'profiles',
    'clients',
    'equity_share_sets',
    'equity_shares',
    'expense_sectors',
    'jobs',
    'job_collections',
    'job_bills',
    'expenses',
    'expense_funders',
    'expense_splits',
    'wallet_entries',
    'profit_allocations',
    'owner_transactions',
    'payouts',
    'advances',
    'payroll_accruals',
    'salary_rates',
    'approvals',
    'period_locks',
    'approval_thresholds',
    'manager_permissions',
    'audit_logs',
    'notifications',
    'notification_deliveries',
    'user_device_sessions'
  ];
begin
  foreach v_table in array v_tables loop
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = v_table
    ) then
      execute format('alter publication supabase_realtime add table public.%I', v_table);
    end if;
  end loop;
end $$;
