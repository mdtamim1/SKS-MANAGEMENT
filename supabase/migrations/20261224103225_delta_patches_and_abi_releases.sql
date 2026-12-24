-- =============================================================================
-- SKS MANAGEMENT — Split-ABI App Releases + Binary Delta Patches (.bsdiff)
--   1. Upgrade public.app_releases to track per-ABI builds cleanly
--   2. Add public.app_release_patches mapping exact from_apk_sha256 -> .bsdiff
--   3. RLS: Public read-only for active release/patch discovery; operator/service writes
-- =============================================================================

alter table public.app_releases
  add column if not exists abi text not null default 'universal'
  check (abi in ('universal', 'arm64-v8a', 'armeabi-v7a', 'x86_64'));

do $$
declare
  v_conname text;
begin
  select conname into v_conname
  from pg_constraint
  where conrelid = 'public.app_releases'::regclass
    and contype = 'u'
    and pg_get_constraintdef(oid) ~* '\(platform,\s*version_code\)'
  limit 1;
  if v_conname is not null then
    execute format('alter table public.app_releases drop constraint %I', v_conname);
  end if;
end $$;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.app_releases'::regclass
      and contype = 'u'
      and conname = 'app_releases_platform_abi_version_code_key'
  ) then
    alter table public.app_releases
      add constraint app_releases_platform_abi_version_code_key
      unique (platform, abi, version_code);
  end if;
end $$;

create index if not exists idx_app_releases_lookup
  on public.app_releases (platform, abi, is_active, version_code desc);

create table if not exists public.app_release_patches (
  id uuid primary key default gen_random_uuid(),
  release_id uuid not null references public.app_releases(id) on delete cascade,
  abi text not null check (abi in ('universal', 'arm64-v8a', 'armeabi-v7a', 'x86_64')),
  from_version_code integer not null check (from_version_code > 0),
  from_apk_sha256 text not null,
  patch_url text not null,
  patch_sha256 text not null,
  patch_size_bytes bigint not null check (patch_size_bytes > 0),
  created_at timestamptz not null default now(),
  unique (release_id, from_apk_sha256)
);

create index if not exists idx_app_release_patches_lookup
  on public.app_release_patches (release_id, from_apk_sha256);

alter table public.app_release_patches enable row level security;
revoke all on public.app_release_patches from public, anon, authenticated;
grant select on public.app_release_patches to anon, authenticated;

drop policy if exists app_release_patches_public_read on public.app_release_patches;
create policy app_release_patches_public_read on public.app_release_patches
  for select to anon, authenticated
  using (true);

drop function if exists public.ul_publish_app_release(integer, text, text, text, bigint, text, boolean);

create or replace function public.ul_publish_app_release(
  p_version_code integer,
  p_version_name text,
  p_apk_url text,
  p_sha256 text default null,
  p_file_size_bytes bigint default null,
  p_release_notes text default null,
  p_is_mandatory boolean default true,
  p_abi text default 'universal'
)
returns public.app_releases
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.app_releases;
  v_abi text := coalesce(nullif(trim(p_abi), ''), 'universal');
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if coalesce(p_version_code, 0) <= 0 then raise exception 'Version code must be positive'; end if;
  if coalesce(trim(p_version_name), '') = '' then raise exception 'Version name is required'; end if;
  if coalesce(trim(p_apk_url), '') not like 'https://%' then
    raise exception 'APK download URL must start with https://';
  end if;
  if v_abi not in ('universal', 'arm64-v8a', 'armeabi-v7a', 'x86_64') then
    raise exception 'Unsupported ABI: %', v_abi;
  end if;

  insert into public.app_releases (
    platform, abi, version_code, version_name, apk_url, sha256,
    file_size_bytes, release_notes, is_mandatory, is_active, published_at
  )
  values (
    'android', v_abi, p_version_code, trim(p_version_name), trim(p_apk_url),
    nullif(lower(trim(coalesce(p_sha256, ''))), ''),
    p_file_size_bytes, nullif(trim(coalesce(p_release_notes, '')), ''),
    coalesce(p_is_mandatory, true), true, now()
  )
  on conflict (platform, abi, version_code) do update
    set version_name = excluded.version_name,
        apk_url = excluded.apk_url,
        sha256 = excluded.sha256,
        file_size_bytes = excluded.file_size_bytes,
        release_notes = excluded.release_notes,
        is_mandatory = excluded.is_mandatory,
        is_active = true,
        published_at = now()
  returning * into v_row;

  return v_row;
end $$;

revoke all on function public.ul_publish_app_release(integer, text, text, text, bigint, text, boolean, text) from public, anon;
grant execute on function public.ul_publish_app_release(integer, text, text, text, bigint, text, boolean, text) to authenticated;

create or replace function public.ul_publish_app_release_patch(
  p_release_id uuid,
  p_abi text,
  p_from_version_code integer,
  p_from_apk_sha256 text,
  p_patch_url text,
  p_patch_sha256 text,
  p_patch_size_bytes bigint
)
returns public.app_release_patches
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.app_release_patches;
begin
  if not app.is_unified_operator() then raise exception 'FORBIDDEN'; end if;
  if coalesce(trim(p_patch_url), '') not like 'https://%' then
    raise exception 'Patch download URL must start with https://';
  end if;

  insert into public.app_release_patches (
    release_id, abi, from_version_code, from_apk_sha256,
    patch_url, patch_sha256, patch_size_bytes
  )
  values (
    p_release_id,
    trim(p_abi),
    p_from_version_code,
    lower(trim(p_from_apk_sha256)),
    trim(p_patch_url),
    lower(trim(p_patch_sha256)),
    p_patch_size_bytes
  )
  on conflict (release_id, from_apk_sha256) do update
    set abi = excluded.abi,
        from_version_code = excluded.from_version_code,
        patch_url = excluded.patch_url,
        patch_sha256 = excluded.patch_sha256,
        patch_size_bytes = excluded.patch_size_bytes
  returning * into v_row;

  return v_row;
end $$;

revoke all on function public.ul_publish_app_release_patch(uuid, text, integer, text, text, text, bigint) from public, anon;
grant execute on function public.ul_publish_app_release_patch(uuid, text, integer, text, text, text, bigint) to authenticated;
