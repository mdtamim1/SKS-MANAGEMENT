-- =============================================================================
-- SKS MANAGEMENT — Idempotent Seed Script (Defaults & Base Reference Data)
-- =============================================================================

-- 1. System Defaults (Master Prompt DEFAULTs)
insert into public.app_settings (
  id,
  company_name,
  default_language,
  phone_web_blocked,
  approval_threshold_paisa,
  losses_to_reserve,
  company_funded_expenses_split,
  prorate_partial_months
)
values (
  1,
  'SKS MANAGEMENT',
  'en',
  true,
  1000000, -- ৳10,000.00
  true,
  false,
  true
)
on conflict (id) do nothing;

-- 2. Default Approval Thresholds (৳10,000.00 = 1,000,000 paisa)
insert into public.approval_thresholds (entity_type, threshold_paisa)
values
  ('expense', 1000000),
  ('payout', 1000000),
  ('drawing', 1000000),
  ('advance', 1000000),
  ('job_bill', 1000000)
on conflict (entity_type) do nothing;

-- 3. Default Wallets (4 Core Accounts: Cash, Bank, bKash, Nagad)
insert into public.wallets (name, wallet_type, allow_negative, is_active)
values
  ('Main Cash', 'cash', false, true),
  ('Bank Account', 'bank', false, true),
  ('bKash Business', 'bkash', false, true),
  ('Nagad Business', 'nagad', false, true)
on conflict (name) do nothing;

-- 4. Default Expense Sectors (English + Bangla)
insert into public.expense_sectors (name_en, name_bn, sort_order)
values
  ('Contractor & Labor Bill', 'কন্ট্রাক্টর ও মজুরি বিল', 1),
  ('Materials & Hardware', 'মালামাল ও হার্ডওয়্যার', 2),
  ('Transport & Logistics', 'পরিবহন ও যাতায়াত', 3),
  ('Equipment & Tools', 'যন্ত্রপাতি ও সরঞ্জাম', 4),
  ('Site Utilities & Office', 'সাইট খরচ ও অফিস ব্যয়', 5)
on conflict (name_en) do nothing;

-- =============================================================================
-- ONE-TIME FIRST SUPER ADMIN BOOTSTRAP TEMPLATE (Run manually after creating
-- the first auth user in Supabase Auth Dashboard; do not commit real secrets):
--
-- insert into public.profiles (id, staff_code, full_name, role, designation, email, status)
-- values (
--   '<AUTH_USER_UUID>',
--   'ADM-001',
--   'System Super Admin',
--   'super_admin',
--   'Root Administrator',
--   '<SUPER_ADMIN_EMAIL>',
--   'active'
-- );
-- =============================================================================
