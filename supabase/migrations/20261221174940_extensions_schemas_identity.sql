-- =============================================================================
-- SKS MANAGEMENT — Migration 1: Extensions, Private Schema, Identity & Sessions
-- =============================================================================

-- 1. Schemas & Extensions
create schema if not exists app;
create schema if not exists extensions;

create extension if not exists pgcrypto with schema extensions;
create extension if not exists pgtap with schema extensions;

revoke all on schema app from public, anon;
grant usage on schema app to authenticated;

-- Harden default Supabase event trigger helper if present in public
do $$
begin
  if exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'rls_auto_enable'
  ) then
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
  end if;
exception when others then
  null;
end $$;

-- 2. Configurable System Settings (stores Master Prompt DEFAULTs)
create table public.app_settings (
  id integer primary key default 1 check (id = 1),
  company_name text not null default 'SKS MANAGEMENT',
  default_language text not null default 'en' check (default_language in ('en', 'bn')),
  phone_web_blocked boolean not null default true,
  approval_threshold_paisa bigint not null default 1000000 check (approval_threshold_paisa >= 0),
  losses_to_reserve boolean not null default true,
  company_funded_expenses_split boolean not null default false,
  prorate_partial_months boolean not null default true,
  updated_at timestamptz not null default now(),
  updated_by uuid
);

insert into public.app_settings (id) values (1) on conflict (id) do nothing;

-- 3. Profiles (Non-PII directory + role; sensitive NID isolated in profile_sensitive_docs)
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  staff_code text not null unique,
  full_name text not null,
  role text not null check (role in ('super_admin', 'owner', 'manager', 'staff')),
  designation text,
  phone text,
  email text not null unique,
  avatar_path text,
  joining_date date not null default ((now() at time zone 'Asia/Dhaka')::date),
  status text not null default 'active' check (status in ('active', 'suspended', 'archived')),
  notes text,
  version integer not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index profiles_role_status_idx on public.profiles (role, status);
create index profiles_email_idx on public.profiles (email);

-- Column-isolated sensitive identity document table (NID visible only to self, Owners, Super Admin)
create table public.profile_sensitive_docs (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  nid_number text,
  updated_at timestamptz not null default now()
);

-- 4. Effective-Dated Salary Rates (বর্তমান বেতন)
create table public.salary_rates (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  monthly_rate_paisa bigint not null check (monthly_rate_paisa >= 0),
  effective_from date not null,
  notes text,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  unique (profile_id, effective_from)
);

create index salary_rates_profile_eff_idx on public.salary_rates (profile_id, effective_from desc);
create index salary_rates_created_by_idx on public.salary_rates (created_by);

-- 5. Effective-Dated Equity Share Sets (10000 basis points = 100.00%)
create table public.equity_share_sets (
  id uuid primary key default gen_random_uuid(),
  effective_from date not null unique,
  notes text,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create index equity_share_sets_created_by_idx on public.equity_share_sets (created_by);

create table public.equity_shares (
  id uuid primary key default gen_random_uuid(),
  share_set_id uuid not null references public.equity_share_sets(id) on delete cascade,
  owner_id uuid not null references public.profiles(id),
  basis_points integer not null check (basis_points > 0 and basis_points <= 10000),
  sort_order integer not null check (sort_order >= 0),
  created_at timestamptz not null default now(),
  unique (share_set_id, owner_id),
  unique (share_set_id, sort_order)
);

create index equity_shares_owner_idx on public.equity_shares (owner_id);
create index equity_shares_set_idx on public.equity_shares (share_set_id);

-- Deferred constraint trigger verifying every equity_share_set sums to exactly 10000 bps (100%)
create or replace function app.tg_check_equity_sum()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_set_id uuid;
  v_sum integer;
  v_non_owner integer;
begin
  v_set_id := coalesce(new.share_set_id, old.share_set_id);
  if exists (select 1 from public.equity_share_sets where id = v_set_id) then
    select coalesce(sum(basis_points), 0)
    into v_sum
    from public.equity_shares
    where share_set_id = v_set_id;

    if v_sum <> 10000 then
      raise exception 'Equity share set % must sum to exactly 10000 basis points (got %)', v_set_id, v_sum;
    end if;

    select count(*)
    into v_non_owner
    from public.equity_shares es
    join public.profiles p on p.id = es.owner_id
    where es.share_set_id = v_set_id and p.role <> 'owner';

    if v_non_owner > 0 then
      raise exception 'All equity share holders must have role = owner';
    end if;
  end if;
  return null;
end $$;

create constraint trigger equity_shares_sum_check
after insert or update or delete on public.equity_shares
deferrable initially deferred
for each row execute function app.tg_check_equity_sum();

-- 6. User Device Sessions (Max 1 active mobile + 1 active desktop per user)
create table public.user_device_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  auth_session_id uuid not null unique,
  device_slot text not null check (device_slot in ('mobile', 'desktop')),
  device_fingerprint text not null,
  device_label text,
  fcm_token text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  revoked_at timestamptz,
  revoked_reason text
);

create unique index uds_one_active
  on public.user_device_sessions (user_id, device_slot) where is_active;

create index uds_user_active_idx on public.user_device_sessions (user_id, is_active);
create index uds_auth_session_idx on public.user_device_sessions (auth_session_id);

-- 7. Wallets & Manager Permissions
create table public.wallets (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  wallet_type text not null check (wallet_type in ('cash', 'bank', 'bkash', 'nagad', 'petty_cash')),
  custodian_id uuid references public.profiles(id),
  account_masked text,
  allow_negative boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  check (wallet_type not in ('cash', 'petty_cash') or allow_negative = false)
);

create index wallets_custodian_idx on public.wallets (custodian_id);

create table public.manager_permissions (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  can_create_jobs boolean not null default true,
  can_edit_own_jobs boolean not null default true,
  can_create_expenses boolean not null default true,
  can_edit_own_expenses boolean not null default true,
  can_issue_payouts boolean not null default true,
  max_payout_paisa bigint not null default 1000000 check (max_payout_paisa >= 0),
  allowed_wallet_id uuid references public.wallets(id),
  updated_at timestamptz not null default now()
);

create index manager_permissions_wallet_idx on public.manager_permissions (allowed_wallet_id);

-- 8. Private Security & Time Helper Functions (app schema)
create or replace function app.today_dhaka()
returns date
language sql
stable
set search_path = ''
as $$
  select (now() at time zone 'Asia/Dhaka')::date;
$$;

create or replace function app.period_month(p_date date)
returns date
language sql
immutable
set search_path = ''
as $$
  select date_trunc('month', p_date)::date;
$$;

create or replace function app.current_session_id()
returns uuid
language sql
stable
set search_path = ''
as $$
  select nullif((select auth.jwt())->>'session_id', '')::uuid;
$$;

create or replace function app.session_ok()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.user_device_sessions s
    join public.profiles p on p.id = s.user_id
    where s.user_id = (select auth.uid())
      and s.auth_session_id = app.current_session_id()
      and s.is_active = true
      and p.status = 'active'
  );
$$;

create or replace function app.current_role()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select p.role
  from public.profiles p
  join public.user_device_sessions s on s.user_id = p.id
  where p.id = (select auth.uid())
    and p.status = 'active'
    and s.auth_session_id = app.current_session_id()
    and s.is_active = true
  limit 1;
$$;

create or replace function app.is_aal2()
returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce((select auth.jwt())->>'aal', '') = 'aal2';
$$;

create or replace function app.is_desktop_session()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.user_device_sessions s
    where s.user_id = (select auth.uid())
      and s.auth_session_id = app.current_session_id()
      and s.is_active = true
      and s.device_slot = 'desktop'
  );
$$;

create or replace function app.is_super_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select app.session_ok()
    and app.current_role() = 'super_admin'
    and app.is_aal2()
    and app.is_desktop_session();
$$;

create or replace function app.is_owner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select app.session_ok() and app.current_role() = 'owner';
$$;

create or replace function app.is_admin_or_owner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select app.is_super_admin() or app.is_owner();
$$;

create or replace function app.is_manager()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select app.session_ok() and app.current_role() = 'manager';
$$;

create or replace function app.is_staff()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select app.session_ok() and app.current_role() = 'staff';
$$;

revoke execute on all functions in schema app from public, anon;
grant execute on all functions in schema app to authenticated;

-- 9. Session Registration & Revocation RPCs
create or replace function public.register_device_session(
  p_slot text,
  p_portal text,
  p_fingerprint text,
  p_label text default null,
  p_fcm_token text default null
)
returns public.user_device_sessions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_auth_sid uuid;
  v_profile public.profiles%rowtype;
  v_existing public.user_device_sessions%rowtype;
  v_new public.user_device_sessions%rowtype;
begin
  v_uid := (select auth.uid());
  v_auth_sid := app.current_session_id();

  if v_uid is null or v_auth_sid is null then
    raise exception 'UNAUTHENTICATED: Missing user or JWT session_id claim';
  end if;

  if p_slot not in ('mobile', 'desktop') then
    raise exception 'INVALID_SLOT: device_slot must be mobile or desktop';
  end if;

  if p_portal not in ('super_admin', 'owner', 'manager', 'staff') then
    raise exception 'INVALID_PORTAL: unknown portal %', p_portal;
  end if;

  if coalesce(trim(p_fingerprint), '') = '' then
    raise exception 'INVALID_FINGERPRINT: device fingerprint required';
  end if;

  -- Lock profile row to serialize concurrent logins for this user
  select * into v_profile
  from public.profiles
  where id = v_uid
  for update;

  if not found then
    raise exception 'PROFILE_NOT_FOUND: Account is not provisioned';
  end if;

  if v_profile.status <> 'active' then
    raise exception 'ACCOUNT_INACTIVE: Account status is %', v_profile.status;
  end if;

  -- Enforce portal match and surface separation
  if v_profile.role <> p_portal then
    raise exception 'PORTAL_MISMATCH: Role % cannot sign into % portal', v_profile.role, p_portal;
  end if;

  if v_profile.role = 'super_admin' and p_slot <> 'desktop' then
    raise exception 'SURFACE_BLOCKED: Super Admin can only sign in from desktop web';
  end if;

  if v_profile.role = 'super_admin' and not app.is_aal2() then
    raise exception 'MFA_REQUIRED: Super Admin requires TOTP MFA (aal2)';
  end if;

  -- Check if this exact JWT session_id was already registered
  select * into v_existing
  from public.user_device_sessions
  where auth_session_id = v_auth_sid;

  if found then
    if not v_existing.is_active then
      raise exception 'SESSION_REVOKED: Displaced or revoked token cannot reclaim slot';
    end if;

    if p_fcm_token is not null and p_fcm_token <> coalesce(v_existing.fcm_token, '') then
      update public.user_device_sessions
      set fcm_token = p_fcm_token
      where id = v_existing.id
      returning * into v_existing;
    end if;
    return v_existing;
  end if;

  -- Displace ONLY same user's same slot
  update public.user_device_sessions
  set is_active = false,
      revoked_at = now(),
      revoked_reason = 'displaced'
  where user_id = v_uid
    and device_slot = p_slot
    and is_active = true;

  insert into public.user_device_sessions (
    user_id, auth_session_id, device_slot, device_fingerprint, device_label, fcm_token, is_active
  )
  values (
    v_uid, v_auth_sid, p_slot, p_fingerprint, p_label, p_fcm_token, true
  )
  returning * into v_new;

  return v_new;
end $$;

create or replace function public.revoke_session(
  p_session_id uuid,
  p_reason text default 'manual_logout'
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_target public.user_device_sessions%rowtype;
begin
  if not app.session_ok() then
    raise exception 'SESSION_REVOKED';
  end if;

  select * into v_target
  from public.user_device_sessions
  where id = p_session_id;

  if not found then
    return false;
  end if;

  if v_target.user_id <> (select auth.uid()) and not app.is_super_admin() then
    raise exception 'FORBIDDEN: Only session owner or Super Admin (AAL2) can revoke session';
  end if;

  update public.user_device_sessions
  set is_active = false,
      revoked_at = coalesce(revoked_at, now()),
      revoked_reason = coalesce(revoked_reason, p_reason)
  where id = p_session_id and is_active = true;

  return true;
end $$;

create or replace function public.update_fcm_token(p_fcm_token text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not app.session_ok() then
    raise exception 'SESSION_REVOKED';
  end if;

  update public.user_device_sessions
  set fcm_token = nullif(trim(p_fcm_token), '')
  where user_id = (select auth.uid())
    and auth_session_id = app.current_session_id()
    and is_active = true;
end $$;

create or replace function public.update_my_profile(
  p_phone text default null,
  p_avatar_path text default null
)
returns public.profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.profiles%rowtype;
begin
  if not app.session_ok() then
    raise exception 'SESSION_REVOKED';
  end if;

  update public.profiles
  set phone = coalesce(p_phone, phone),
      avatar_path = coalesce(p_avatar_path, avatar_path),
      version = version + 1,
      updated_at = now()
  where id = (select auth.uid())
  returning * into v_row;

  return v_row;
end $$;

revoke execute on function public.register_device_session(text, text, text, text, text) from public, anon;
grant execute on function public.register_device_session(text, text, text, text, text) to authenticated;

revoke execute on function public.revoke_session(uuid, text) from public, anon;
grant execute on function public.revoke_session(uuid, text) to authenticated;

revoke execute on function public.update_fcm_token(text) from public, anon;
grant execute on function public.update_fcm_token(text) to authenticated;

revoke execute on function public.update_my_profile(text, text) from public, anon;
grant execute on function public.update_my_profile(text, text) to authenticated;
