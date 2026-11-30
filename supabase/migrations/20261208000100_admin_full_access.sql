-- 管理員有最高權限：拿掉「管理員不能處理自己」（admin is subject）與「管理員是參與者時不能處理」（admin is participant）的限制。
-- 使用者（平台唯一的營運者）的決定，2026-11-30。所有管理員動作仍照常寫進 audit_logs，可以事後查。
-- 以下函式內容取自目前的定義，只刪掉那幾段檢查，其餘不變（授權沿用，create or replace 不會改到 grant）。

-- admin_lock_collab
CREATE OR REPLACE FUNCTION public.admin_lock_collab(p_collab_id uuid, p_actor text)
 RETURNS collaborations
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c public.collaborations%rowtype;
begin
  select * into c from public.collaborations where id = p_collab_id for update;
  if not found then
    raise exception 'collaboration not found' using errcode = 'P0002';
  end if;
  return c;
end;
$function$;

-- admin_get_payout_account
CREATE OR REPLACE FUNCTION public.admin_get_payout_account(p_collab_id uuid)
 RETURNS TABLE(bank_code text, branch_code text, account_number text, account_name text, updated_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare
  v_actor text := public.admin_actor();
  v_uid uuid := auth.uid();
  c public.collaborations%rowtype;
begin
  select * into c from public.collaborations where id = p_collab_id;
  if not found or c.status <> 'awaiting_payout' then
    return;
  end if;
  if not exists (select 1 from public.creator_payout_accounts a where a.user_id = c.creator_id) then
    return;
  end if;
  if not exists (select 1 from public.audit_logs l
                  where l.subject_id = c.creator_id and l.action = 'payout_account_viewed'
                    and l.actor_id is not distinct from (case when v_actor = 'admin' then v_uid end)
                    and l.created_at > now() - interval '10 minutes') then
    insert into public.audit_logs (collaboration_id, actor_id, actor_kind, action, subject_id, note)
    values (null, case when v_actor = 'admin' then v_uid end, v_actor, 'payout_account_viewed', c.creator_id,
            'case ' || left(c.id::text, 8));
  end if;
  return query
  select a.bank_code, a.branch_code, a.account_number, a.account_name, a.updated_at
    from public.creator_payout_accounts a where a.user_id = c.creator_id;
end;
$function$;

-- resolve_payment_anomaly
CREATE OR REPLACE FUNCTION public.resolve_payment_anomaly(p_id bigint, p_note text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_note text := nullif(public.clean_text(p_note), '');
  a public.payment_anomalies%rowtype;
  -- 資安修正（L2）：記下身分與異常對應的合作案
  v_system boolean := coalesce(auth.role(), '') = 'service_role'
                      and coalesce(current_setting('role', true), '') = 'service_role';
  v_collab uuid;
begin
  if not (v_system or public.is_admin()) then
    raise exception 'not admin' using errcode = '42501';
  end if;
  if v_note is null or char_length(v_note) > 500 or public.has_bidi(v_note) then
    raise exception 'invalid note' using errcode = '22023';
  end if;
  select * into a from public.payment_anomalies where id = p_id for update;
  if not found then
    raise exception 'anomaly not found' using errcode = 'P0002';
  end if;
  if a.resolved_at is not null then
    raise exception 'anomaly already resolved' using errcode = '55000';
  end if;
  -- 資安修正（L2）：異常對應的合作案（異常本身的，或付款單所屬的）由參與者以外的管理員處理；對不到合作案的照常處理
  v_collab := coalesce(a.collaboration_id,
                       (select p.collaboration_id from public.payments p where p.id = a.payment_id));
  update public.payment_anomalies
     set resolved_at = now(), resolved_note = v_note,
         resolved_by = case when v_system then null else auth.uid() end
   where id = a.id;
  -- 資安修正（L2）：寫 audit。collaboration_id 留 null（參與者讀不到；說明只在 resolved_note），合作案記在 subject_id
  insert into public.audit_logs (collaboration_id, actor_id, actor_kind, action, subject_id, note)
  values (null, case when v_system then null else auth.uid() end, case when v_system then 'system' else 'admin' end,
          'payment_anomaly_resolved', v_collab, 'anomaly ' || a.id::text);
end;
$function$;

-- set_creator_status
CREATE OR REPLACE FUNCTION public.set_creator_status(p_user_id uuid, p_action text, p_reason text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_actor text := public.admin_actor();
  v_reason text;
  v_old text;
  v_new text;
begin
  if p_action is null or p_action not in ('approve', 'reject', 'suspend', 'unsuspend') then
    raise exception 'invalid action' using errcode = '22023';
  end if;
  if p_action in ('reject', 'suspend') then
    v_reason := public.admin_clean_note(p_reason, 'reason');
  elsif nullif(public.clean_text(p_reason), '') is not null then
    v_reason := public.admin_clean_note(p_reason, 'reason');
  end if;

  select cp.status into v_old from public.creator_profiles cp where cp.user_id = p_user_id for update;
  if not found then
    raise exception 'creator not found' using errcode = 'P0002';
  end if;
  v_new := case
    when p_action = 'approve' and v_old in ('pending', 'rejected') then 'approved'
    when p_action = 'reject' and v_old = 'pending' then 'rejected'
    when p_action = 'suspend' and v_old = 'approved' then 'suspended'
    when p_action = 'unsuspend' and v_old = 'suspended' then 'approved'
  end;
  if v_new is null then
    raise exception 'creator status changed' using errcode = '55000';
  end if;

  update public.creator_profiles
     set status = v_new,
         review_note = case when v_new in ('rejected', 'suspended') then v_reason end
   where user_id = p_user_id;

  insert into public.audit_logs (collaboration_id, actor_id, actor_kind, action, subject_id, note)
  values (null, case when v_actor = 'admin' then auth.uid() end, v_actor, 'creator_' || p_action, p_user_id, v_reason);
  return v_new;
end;
$function$;

-- mark_message_reviewed
CREATE OR REPLACE FUNCTION public.mark_message_reviewed(p_message_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_actor text := public.admin_actor();
  v_sender uuid;
  v_flagged boolean;
  v_inserted uuid;
begin
  select m.sender_id, m.flagged_contact into v_sender, v_flagged from public.messages m where m.id = p_message_id;
  if not found then
    raise exception 'message not found' using errcode = 'P0002';
  end if;
  if not v_flagged then
    raise exception 'message not flagged' using errcode = '22023';
  end if;
  insert into public.message_reviews (message_id, reviewed_by)
  values (p_message_id, case when v_actor = 'admin' then auth.uid() end)
  on conflict (message_id) do nothing
  returning message_id into v_inserted;
  if v_inserted is null then
    return false;
  end if;
  insert into public.audit_logs (collaboration_id, actor_id, actor_kind, action, subject_id, note)
  values (null, case when v_actor = 'admin' then auth.uid() end, v_actor, 'message_reviewed', v_sender,
          'message ' || p_message_id::text);
  return true;
end;
$function$;

-- resolve_payment_refund
CREATE OR REPLACE FUNCTION public.resolve_payment_refund(p_payment_id uuid, p_note text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_actor text;
  v_note text := nullif(public.clean_text(p_note), '');
  p public.payments%rowtype;
  v_status public.collab_status;
begin
  if coalesce(auth.role(), '') = 'service_role'
     and coalesce(current_setting('role', true), '') = 'service_role' then
    v_actor := 'system';
  elsif public.is_admin() then
    v_actor := 'admin';
  else
    raise exception 'not admin' using errcode = '42501';
  end if;
  if v_note is null or char_length(v_note) > 500 or public.has_bidi(v_note) then
    raise exception 'invalid note' using errcode = '22023';
  end if;
  select * into p from public.payments where id = p_payment_id for update;
  if not found then
    raise exception 'payment not found' using errcode = 'P0002';
  end if;
  if not p.refund_required then
    raise exception 'refund not required' using errcode = '55000';
  end if;

  update public.payments
  set refund_required = false, refunded_at = now(), refund_note = v_note
  where id = p.id;

  select c.status into v_status from public.collaborations c where c.id = p.collaboration_id;
  insert into public.audit_logs
    (collaboration_id, actor_id, actor_kind, action, from_status, to_status, note)
  values
    (p.collaboration_id, case when v_actor = 'admin' then v_uid end, v_actor, 'payment_refunded',
     v_status, v_status, null);  -- 管理員備註只存 payments.refund_note；audit_logs 參與者看得到，不放備註
end;
$function$;

-- admin_set_review_hidden
CREATE OR REPLACE FUNCTION public.admin_set_review_hidden(p_review_id uuid, p_hidden boolean, p_reason text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_actor text := public.admin_actor();
  v_reason text := public.admin_clean_note(p_reason, 'reason');
  r public.collaboration_reviews;
begin
  select * into r from public.collaboration_reviews x where x.id = p_review_id for update;
  if not found then
    raise exception 'review not found' using errcode = 'P0002';
  end if;
  if p_hidden is null or (r.hidden_at is not null) = p_hidden then
    return false;
  end if;
  update public.collaboration_reviews x
     set hidden_at = case when p_hidden then now() end
   where x.id = r.id;
  insert into public.audit_logs (collaboration_id, actor_id, actor_kind, action, subject_id, note)
  values (null, case when v_actor = 'admin' then auth.uid() end, v_actor,
          case when p_hidden then 'review_hidden' else 'review_unhidden' end, r.subject_id,
          'review ' || r.id::text || '：' || v_reason);
  return true;
end;
$function$;

-- transition_collaboration：身分判斷原本是 system > 品牌 > 創作者 > 管理員；只有管理員能做的動作（標記付款、撥款、平台取消）改成先認管理員
CREATE OR REPLACE FUNCTION public.transition_collaboration(p_collab_id uuid, p_action text, p_note text DEFAULT NULL::text, p_published_url text DEFAULT NULL::text)
 RETURNS collab_status
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c public.collaborations%rowtype;
  v_uid uuid := auth.uid();
  v_actor text;
  v_to public.collab_status;
  -- 與 src/lib/validation/collab.ts 的 NOTE_MAX（1000）、POST_URL_MAX（500）、hasBadChar 一致
  v_note text := nullif(public.clean_text(p_note), '');
  v_url text := nullif(public.clean_text(p_published_url), '');
begin
  if v_note is not null and (public.has_bidi(v_note) or char_length(v_note) > 1000) then
    raise exception 'invalid note' using errcode = '22023';
  end if;
  if v_url is not null and (public.has_bidi(v_url) or char_length(v_url) > 500) then
    raise exception 'invalid published_url' using errcode = '22023';
  end if;

  select * into c from public.collaborations where id = p_collab_id for update;
  if not found then
    raise exception 'collaboration % not found', p_collab_id using errcode = 'P0002';
  end if;

  -- 身分優先順序：system > brand > creator > admin（參與者永遠以參與者身分行動）
  if coalesce(auth.role(), '') = 'service_role'
     and coalesce(current_setting('role', true), '') = 'service_role' then
    v_actor := 'system';
  -- 只有管理員能做的動作：管理員同時是這個合作案的品牌或創作者時，仍以管理員身分處理（20261208000100_admin_full_access.sql）
  elsif p_action in ('mark_paid', 'payout', 'admin_cancel') and public.is_admin() then
    v_actor := 'admin';
  elsif v_uid = c.brand_id then
    v_actor := 'brand';
  elsif v_uid = c.creator_id then
    v_actor := 'creator';
  elsif public.is_admin() then
    v_actor := 'admin';
  else
    raise exception 'not a participant of collaboration %', p_collab_id using errcode = '42501';
  end if;

  -- 資安修正（M3）：停權（或其他非 approved）的創作者不能接受邀約；已在進行中的合作案不受影響
  if c.status = 'invited' and p_action = 'accept' and v_actor = 'creator'
     and not exists (select 1 from public.creator_profiles cp
                      where cp.user_id = c.creator_id and cp.status = 'approved') then
    raise exception 'creator not approved' using errcode = '55000';
  end if;

  -- 品牌已取得 ATM 轉帳帳號（尚未逾期）時，創作者不能退出，避免品牌轉帳後合作案已取消
  if c.status = 'awaiting_payment' and p_action = 'cancel' and v_actor = 'creator'
     and exists (select 1 from public.payments pm
                  where pm.collaboration_id = c.id and pm.status = 'pending'
                    and pm.atm_v_account is not null and pm.atm_expire_date >= public.today_tw()) then
    raise exception 'payment in progress' using errcode = '55000';
  end if;

  v_to := case
    when c.status = 'invited' and p_action = 'accept' and v_actor = 'creator'
      then 'awaiting_payment'::public.collab_status
    when c.status = 'invited' and p_action = 'decline' and v_actor = 'creator'
      then 'declined'::public.collab_status
    when c.status in ('invited', 'awaiting_payment') and p_action = 'cancel' and v_actor = 'brand'
      then 'cancelled'::public.collab_status
    -- 資安修正（M1）：創作者付款前可以退出（品牌錄取報名時直接進 awaiting_payment，創作者沒有其他拒絕的機會）
    when c.status = 'awaiting_payment' and p_action = 'cancel' and v_actor = 'creator'
      then 'cancelled'::public.collab_status
    when c.status = 'awaiting_payment' and p_action = 'mark_paid' and v_actor in ('system', 'admin')
         and coalesce(current_setting('kollink.recording_payment', true), '') = 'on'
      then 'awaiting_submission'::public.collab_status
    when c.status = 'awaiting_submission' and p_action = 'submit' and v_actor = 'creator'
         and coalesce(current_setting('kollink.submitting_deliverables', true), '') = 'on'
      then 'in_review'::public.collab_status
    when c.status = 'in_review' and p_action = 'approve' and v_actor = 'brand'
      then 'awaiting_publish'::public.collab_status
    when c.status = 'in_review' and p_action = 'auto_approve' and v_actor = 'system'
         and c.review_due_at <= now()
      then 'awaiting_publish'::public.collab_status
    when c.status = 'in_review' and p_action = 'request_changes' and v_actor = 'brand'
         and v_note is not null
      then 'awaiting_submission'::public.collab_status
    when c.status = 'awaiting_publish' and p_action = 'publish' and v_actor = 'creator'
         and v_url ~ '^https://[A-Za-z0-9.-]+\.[A-Za-z]{2,}/\S+$'
      then 'awaiting_payout'::public.collab_status
    when c.status = 'awaiting_payout' and p_action = 'payout' and v_actor in ('admin', 'system')
         and coalesce(current_setting('kollink.paying_out', true), '') = 'on'
      then 'completed'::public.collab_status
    when c.status in ('invited', 'awaiting_payment', 'awaiting_submission', 'in_review',
                      'awaiting_publish', 'awaiting_payout')
         and p_action = 'admin_cancel' and v_actor in ('admin', 'system')
         and coalesce(current_setting('kollink.admin_cancelling', true), '') = 'on'
         and v_note is not null
      then 'cancelled'::public.collab_status
    else null
  end;

  if v_to is null then
    raise exception 'invalid transition: % from % by %', p_action, c.status, v_actor
      using errcode = '22023';
  end if;

  perform set_config('kollink.in_transition', 'on', true);
  update public.collaborations
  set status = v_to,
      updated_at = now(),
      review_due_at = case when v_to = 'in_review' then now() + interval '3 days' else review_due_at end,
      published_url = case when v_to = 'awaiting_payout' then v_url else published_url end
  where id = c.id;
  perform set_config('kollink.in_transition', 'off', true);

  insert into public.audit_logs (collaboration_id, actor_id, actor_kind, action, from_status, to_status, note)
  values (c.id, case when v_actor = 'system' then null else v_uid end, v_actor, p_action, c.status, v_to, v_note);

  return v_to;
end;
$function$;
