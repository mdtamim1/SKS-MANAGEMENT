# SKS MANAGEMENT — Backup, Restore & Release Runbook

## 1. Empty-Database Rebuild Verification
All schema objects, RLS policies, views (`security_invoker = true`), triggers, RPCs, storage policies, and Realtime publications live deterministically in `supabase/migrations/` in chronological order, followed by idempotent defaults in `supabase/seed.sql`:

1. `20261221174940_extensions_schemas_identity.sql`
2. `20261221184507_work_money_control_tables.sql`
3. `20261221184508_views_storage_realtime_rls.sql`
4. `20261221184509_financial_rpcs.sql`
5. `20261222043343_phase4_client_equity_and_voucher_paths.sql`
6. `20261222044742_phase5_payroll_edit_gate_and_governance.sql`
7. `20261222050020_phase6_notifications_and_delivery_rpcs.sql`
8. `20261222053524_phase7_realtime_publication_fix.sql`
9. `supabase/seed.sql`

To rebuild a staging/recovery project from scratch and verify integrity:
```bash
supabase link --project-ref <NEW_PROJECT_REF>
supabase db push --yes
supabase db query --remote=<NEW_PROJECT_REF> -f supabase/seed.sql --yes
supabase db query --remote=<NEW_PROJECT_REF> -f supabase/tests/01_rls_and_math.sql --yes
supabase db query --remote=<NEW_PROJECT_REF> -f supabase/tests/02_phase5_payroll_approvals_edit_gate.sql --yes
supabase db query --remote=<NEW_PROJECT_REF> -f supabase/tests/03_phase6_notifications.sql --yes
```

---

## 2. Scheduled Encrypted `pg_dump` + Storage Off-Site Backup
> Run this from a trusted ops host / CI runner outside the Supabase project. Never store database credentials or backup archives inside the app repo or Supabase Storage.

```bash
# Daily encrypted schema + data dump (replace with Direct Postgres / Session Pooler URI)
STAMP=$(date -u +%Y-%m-%dT%H%M%SZ)
pg_dump "$SUPABASE_DB_URL" --format=custom --no-owner --no-privileges --file="sks_${STAMP}.dump"
gpg --symmetric --cipher-algo AES256 --batch --passphrase-file "$BACKUP_PASSPHRASE_FILE" "sks_${STAMP}.dump"
shred -u "sks_${STAMP}.dump"
# Upload sks_${STAMP}.dump.gpg to external cold object storage (e.g. Cloudflare R2 / S3 / encrypted NAS)
```

### Private Storage Bucket Backup (`vouchers`, `avatars`, `payslips`)
Use Supabase Storage S3 compatibility or signed URL export listed by `export-backup`:
- Buckets: `vouchers`, `avatars`, `payslips` (all private; RLS + `app.session_ok()` enforced).
- Replicate bucket objects daily to off-site encrypted archive alongside `pg_dump`.

### Restore Drill Checklist (Before Production Cutover)
1. Decrypt `sks_<STAMP>.dump.gpg` into an isolated staging Postgres 17 instance.
2. Restore with `pg_restore --clean --if-exists --no-owner --dbname="$STAGING_DB_URL" sks_<STAMP>.dump`.
3. Confirm row counts across `profiles`, `jobs`, `expenses`, `wallet_entries`, `party_entries`, and `audit_logs`, and run `supabase/tests/*.sql`.
4. Confirm `v_company_pnl` and `v_owner_position` match pre-backup `export-backup` totals (`SUM(Q_i) = 0`).

---

## 3. On-Demand Admin JSON Snapshot (`export-backup` Edge Function)
Super Admin (Web Desktop + TOTP AAL2) can click **Export Backup** in the Admin Control Center header to invoke `export-backup`. Every export:
- Verifies JWT, `aal2` MFA, active `desktop` device session, and `role = super_admin`.
- Paginates all 29 application tables cleanly (omitting ephemeral `edit_grants` / `idempotency_keys` hashes) and lists Storage inventory paths across `vouchers`, `avatars`, and `payslips`.
- Writes an immutable `export_backup` entry in `audit_logs`.

---

## 4. Android Release Keystore Custody
- Release keystore path: `android/keystore/sks-release.jks` (`alias: sks_upload`, RSA 2048, 10,000 days).
- Credentials file: `android/key.properties` (excluded by `android/.gitignore`).
- **Critical:** Back up both `android/keystore/sks-release.jks` and `android/key.properties` to an offline password manager / encrypted vault. Losing the upload keystore prevents future updates under `com.sks.sks_management`.
