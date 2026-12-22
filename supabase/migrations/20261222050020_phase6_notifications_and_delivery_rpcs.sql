-- =============================================================================
-- SKS MANAGEMENT — Phase 6: Notification Triggers, Overdue Scan & Delivery Retry
-- =============================================================================

create or replace function app.enqueue_notification(
  p_recipient_id uuid,
  p_category text,
  p_title_en text,
  p_title_bn text,
  p_body_en text,
  p_body_bn text,
  p_entity_type text default null,
  p_entity_id uuid default null,
  p_metadata jsonb default '{}'::jsonb,
  p_send_email boolean default false,
  p_send_push boolean default true
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_notif_id uuid;
begin
  insert into public.notifications (
    recipient_id, category, title_en, title_bn, body_en, body_bn,
    entity_type, entity_id, metadata
  )
  values (
    p_recipient_id, p_category, p_title_en, p_title_bn, p_body_en, p_body_bn,
    p_entity_type, p_entity_id, coalesce(p_metadata, '{}'::jsonb)
  )
  returning id into v_notif_id;

  insert into public.notification_deliveries (notification_id, channel, status, next_retry_at)
  values (v_notif_id, 'in_app', 'sent', null);

  if p_send_email then
    insert into public.notification_deliveries (notification_id, channel, status, next_retry_at)
    values (v_notif_id, 'email', 'queued', now());
  end if;

  if p_send_push then
    insert into public.notification_deliveries (notification_id, channel, status, next_retry_at)
    values (v_notif_id, 'fcm_push', 'queued', now());
  end if;

  return v_notif_id;
end $$;

create or replace function app.tg_notify_approval_requested()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_rec record;
  v_notified integer := 0;
  v_req_name text;
begin
  select full_name into v_req_name from public.profiles where id = new.requested_by;

  for v_rec in
    select id
    from public.profiles
    where role = 'owner'
      and status = 'active'
      and id <> new.requested_by
  loop
    perform app.enqueue_notification(
      v_rec.id,
      'approval_requested',
      format('Approval Required: %s', upper(new.entity_type)),
      format('অনুমোদন প্রয়োজন: %s', upper(new.entity_type)),
      format('%s requested approval for %s.', coalesce(v_req_name, 'Team member'), new.entity_type),
      format('%s একটি %s অনুমোদনের অনুরোধ করেছেন।', coalesce(v_req_name, 'সদস্য'), new.entity_type),
      new.entity_type,
      new.entity_id,
      jsonb_build_object('approval_id', new.id, 'amount_paisa', new.amount_paisa),
      false,
      true
    );
    v_notified := v_notified + 1;
  end loop;

  if v_notified = 0 then
    for v_rec in
      select id
      from public.profiles
      where role = 'super_admin'
        and status = 'active'
        and id <> new.requested_by
    loop
      perform app.enqueue_notification(
        v_rec.id,
        'approval_requested',
        format('Approval Required: %s', upper(new.entity_type)),
        format('অনুমোদন প্রয়োজন: %s', upper(new.entity_type)),
        format('%s requested approval for %s.', coalesce(v_req_name, 'Owner'), new.entity_type),
        format('%s একটি %s অনুমোদনের অনুরোধ করেছেন।', coalesce(v_req_name, 'মালিক'), new.entity_type),
        new.entity_type,
        new.entity_id,
        jsonb_build_object('approval_id', new.id, 'amount_paisa', new.amount_paisa),
        false,
        true
      );
    end loop;
  end if;

  return new;
end $$;

create or replace function app.tg_notify_approval_decided()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.status = 'pending' and new.status in ('approved', 'rejected') then
    perform app.enqueue_notification(
      new.requested_by,
      'approval_decided',
      format('Request %s: %s', upper(new.status), upper(new.entity_type)),
      format('অনুরোধ %s হয়েছে: %s', case when new.status = 'approved' then 'অনুমোদিত' else 'বাতিল' end, upper(new.entity_type)),
      format('Your %s request was %s.%s', new.entity_type, new.status, case when new.decision_note is not null then ' Note: ' || new.decision_note else '' end),
      format('আপনার %s অনুরোধটি %s হয়েছে।', new.entity_type, case when new.status = 'approved' then 'অনুমোদিত' else 'বাতিল' end),
      new.entity_type,
      new.entity_id,
      jsonb_build_object('approval_id', new.id, 'status', new.status, 'amount_paisa', new.amount_paisa),
      (new.status = 'approved'),
      true
    );
  end if;
  return new;
end $$;

create or replace function app.tg_notify_edit_security()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_rec record;
begin
  if new.action in ('apply_financial_edit', 'unlock_period') then
    for v_rec in
      select id from public.profiles where role in ('owner', 'super_admin') and status = 'active'
    loop
      perform app.enqueue_notification(
        v_rec.id,
        'edit_security_alert',
        format('Security Audit: %s', new.action),
        format('নিরাপত্তা সতর্কতা: %s', new.action),
        format('%s (%s) executed %s on %s. Reason: %s', new.actor_name, new.actor_role, new.action, new.entity_type, coalesce(new.reason, '-')),
        format('%s (%s) %s সম্পাদন করেছেন। কারণ: %s', new.actor_name, new.actor_role, new.action, coalesce(new.reason, '-')),
        new.entity_type,
        new.entity_id,
        jsonb_build_object('audit_id', new.id, 'action', new.action),
        false,
        true
      );
    end loop;
  end if;
  return new;
end $$;

create or replace function app.tg_notify_lockout_alert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_fail_count integer;
  v_actor text;
  v_rec record;
begin
  if new.succeeded = false then
    select count(*) into v_fail_count
    from public.edit_auth_attempts
    where user_id = new.user_id
      and succeeded = false
      and attempted_at >= now() - interval '15 minutes';

    if v_fail_count = 5 then
      select full_name into v_actor from public.profiles where id = new.user_id;
      for v_rec in
        select id from public.profiles where role in ('owner', 'super_admin') and status = 'active'
      loop
        perform app.enqueue_notification(
          v_rec.id,
          'edit_security_alert',
          'Password Gate Cooldown Triggered',
          'পাসওয়ার্ড গেট লকআউট সতর্কতা',
          format('%s triggered 5 failed password attempts on financial edit gate (15-min lockout).', coalesce(v_actor, 'User')),
          format('%s পরপর ৫ বার ভুল পাসওয়ার্ড দিয়েছেন (১৫ মিনিট লকআউট)।', coalesce(v_actor, 'ব্যবহারকারী')),
          'profile',
          new.user_id,
          jsonb_build_object('user_id', new.user_id, 'failed_attempts', 5),
          false,
          true
        );
      end loop;
    end if;
  end if;
  return new;
end $$;

create or replace function app.tg_notify_session_displaced()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.is_active = true and new.is_active = false and new.revoked_reason in ('displaced', 'admin_force_logout') then
    perform app.enqueue_notification(
      new.user_id,
      'session_displaced',
      format('%s Session Signed Out', initcap(new.device_slot)),
      format('%s সেশন লগআউট হয়েছে', case when new.device_slot = 'mobile' then 'মোবাইল' else 'ডেস্কটপ' end),
      format('Your %s session (%s) was ended (%s).', new.device_slot, coalesce(new.device_label, 'Device'), new.revoked_reason),
      format('আপনার %s সেশনটি লগআউট হয়েছে (%s)।', new.device_slot, new.revoked_reason),
      'user_device_session',
      new.id,
      jsonb_build_object('device_slot', new.device_slot, 'revoked_reason', new.revoked_reason),
      false,
      false
    );
  end if;
  return new;
end $$;

drop trigger if exists approvals_notify_insert on public.approvals;
create trigger approvals_notify_insert
after insert on public.approvals
for each row execute function app.tg_notify_approval_requested();

drop trigger if exists approvals_notify_decision on public.approvals;
create trigger approvals_notify_decision
after update on public.approvals
for each row execute function app.tg_notify_approval_decided();

drop trigger if exists audit_logs_notify_security on public.audit_logs;
create trigger audit_logs_notify_security
after insert on public.audit_logs
for each row execute function app.tg_notify_edit_security();

drop trigger if exists edit_auth_attempts_notify_lockout on public.edit_auth_attempts;
create trigger edit_auth_attempts_notify_lockout
after insert on public.edit_auth_attempts
for each row execute function app.tg_notify_lockout_alert();

drop trigger if exists uds_notify_displaced on public.user_device_sessions;
create trigger uds_notify_displaced
after update on public.user_device_sessions
for each row execute function app.tg_notify_session_displaced();

-- Public Phase 6 RPCs
create or replace function public.mark_all_notifications_read()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_cnt integer;
begin
  if not app.session_ok() then
    raise exception 'SESSION_REVOKED';
  end if;

  update public.notifications
  set read_at = now()
  where recipient_id = (select auth.uid())
    and read_at is null;

  get diagnostics v_cnt = row_count;
  return v_cnt;
end $$;

create or replace function public.scan_overdue_receivables()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_job record;
  v_owner record;
  v_created integer := 0;
begin
  if not app.is_admin_or_owner() then
    raise exception 'FORBIDDEN: Only Owner or Super Admin runs receivable scans';
  end if;

  for v_job in
    select job_id, job_code, title, due_paisa, days_past_due
    from public.v_receivable_aging
    where days_past_due >= 7 and due_paisa > 0
  loop
    for v_owner in
      select id from public.profiles where role = 'owner' and status = 'active'
    loop
      if not exists (
        select 1 from public.notifications n
        where n.recipient_id = v_owner.id
          and n.category = 'overdue_receivable'
          and n.entity_id = v_job.job_id
          and n.created_at >= now() - interval '23 hours'
      ) then
        perform app.enqueue_notification(
          v_owner.id,
          'overdue_receivable',
          format('Overdue Receivable: %s (%s days)', v_job.job_code, v_job.days_past_due),
          format('বকেয়া তাগাদা: %s (%s দিন অতিবাহিত)', v_job.job_code, v_job.days_past_due),
          format('Job "%s" has an overdue balance (%s days past due).', v_job.title, v_job.days_past_due),
          format('"%s" কাজের বকেয়া টাকা %s দিন অতিবাহিত হয়েছে।', v_job.title, v_job.days_past_due),
          'job',
          v_job.job_id,
          jsonb_build_object('job_code', v_job.job_code, 'due_paisa', v_job.due_paisa, 'days_past_due', v_job.days_past_due),
          false,
          true
        );
        v_created := v_created + 1;
      end if;
    end loop;
  end loop;

  return v_created;
end $$;

create or replace function public.retry_notification_delivery(p_delivery_id uuid)
returns public.notification_deliveries
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.notification_deliveries%rowtype;
begin
  if not app.is_super_admin() then
    raise exception 'FORBIDDEN: Only Super Admin (AAL2) retries delivery jobs';
  end if;

  update public.notification_deliveries
  set status = 'queued',
      attempt_count = 0,
      last_error = null,
      next_retry_at = now(),
      updated_at = now()
  where id = p_delivery_id
  returning * into v_row;

  if not found then
    raise exception 'DELIVERY_NOT_FOUND';
  end if;

  return v_row;
end $$;

revoke execute on function app.enqueue_notification(uuid, text, text, text, text, text, text, uuid, jsonb, boolean, boolean) from public, anon, authenticated;
revoke execute on function app.tg_notify_approval_requested() from public, anon, authenticated;
revoke execute on function app.tg_notify_approval_decided() from public, anon, authenticated;
revoke execute on function app.tg_notify_edit_security() from public, anon, authenticated;
revoke execute on function app.tg_notify_lockout_alert() from public, anon, authenticated;
revoke execute on function app.tg_notify_session_displaced() from public, anon, authenticated;

revoke all on function public.mark_all_notifications_read() from public, anon;
grant execute on function public.mark_all_notifications_read() to authenticated;

revoke all on function public.scan_overdue_receivables() from public, anon;
grant execute on function public.scan_overdue_receivables() to authenticated;

revoke all on function public.retry_notification_delivery(uuid) from public, anon;
grant execute on function public.retry_notification_delivery(uuid) to authenticated;

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'notification_deliveries'
  ) then
    alter publication supabase_realtime add table public.notification_deliveries;
  end if;
end $$;
