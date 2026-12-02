-- 創作者至少要有一種報價：註冊時本來就要求（create_creator_with_platforms 1–9 筆），
-- 這裡補上註冊後的兩個漏洞：報價整批覆寫不能是空的；公開頁取消勾選合作形式時不能把報價刪光。
-- 函式內容取自目前的定義，只改上述兩處。

CREATE OR REPLACE FUNCTION public.set_creator_rates(p_rates jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_types text[];
  v_seen text[] := '{}';
  v_item jsonb;
  v_type text;
  v_price numeric;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  select collab_types into v_types from public.creator_profiles where user_id = v_uid for update;
  if not found then
    raise exception 'not a creator' using errcode = '42501';
  end if;
  if p_rates is null or jsonb_typeof(p_rates) <> 'array' or jsonb_array_length(p_rates) not between 1 and 9 then
    raise exception 'invalid rates' using errcode = '22023';
  end if;

  delete from public.creator_rates where creator_id = v_uid;
  for v_item in select e from jsonb_array_elements(p_rates) with ordinality as t(e, ord) order by ord loop
    if jsonb_typeof(v_item) <> 'object' then
      raise exception 'invalid rates' using errcode = '22023';
    end if;
    v_type := public.clean_text(v_item ->> 'collab_type');
    if v_type is null or not (v_type = any (v_types)) or v_type = any (v_seen) then
      raise exception 'invalid collab_type' using errcode = '22023';
    end if;
    if jsonb_typeof(v_item -> 'price_twd') is distinct from 'number' then
      raise exception 'invalid price_twd' using errcode = '22023';
    end if;
    v_price := (v_item ->> 'price_twd')::numeric;
    if v_price <> trunc(v_price) or v_price not between 0 and 10000000 then
      raise exception 'invalid price_twd' using errcode = '22023';
    end if;
    insert into public.creator_rates (creator_id, collab_type, price_twd)
    values (v_uid, v_type, v_price::integer);
    v_seen := v_seen || v_type;
  end loop;
end;
$function$;

CREATE OR REPLACE FUNCTION public.update_creator_public_profile(p_bio text, p_style_tags text[], p_collab_types text[], p_engagement_rate numeric, p_audience_age text, p_avatar_path text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_bio text := nullif(public.clean_text(p_bio), '');
  v_age text := nullif(public.clean_text(p_audience_age), '');
  v_tags text[];
  v_types text[];
  v_avatar text;
  v_had_rates boolean;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  perform 1 from public.creator_profiles where user_id = v_uid for update;
  if not found then
    raise exception 'not a creator' using errcode = '42501';
  end if;
  if v_bio is not null and (public.has_bidi(v_bio) or char_length(v_bio) > 300) then
    raise exception 'invalid bio' using errcode = '22023';
  end if;
  v_tags := public.check_text_list(p_style_tags, 'style_tags', 8, 12);
  v_types := public.check_text_list(p_collab_types, 'collab_types', 9, 20);
  if p_engagement_rate is not null and p_engagement_rate not between 0 and 100 then
    raise exception 'invalid engagement_rate' using errcode = '22023';
  end if;
  if v_age is not null and (public.has_bidi(v_age) or char_length(v_age) > 10) then
    raise exception 'invalid audience_age' using errcode = '22023';
  end if;
  v_avatar := public.check_media_path(v_uid, p_avatar_path, 'avatar', 'avatar_path');

  update public.creator_profiles
     set bio = v_bio, style_tags = v_tags, collab_types = v_types,
         engagement_rate = p_engagement_rate, audience_age = v_age, avatar_path = v_avatar
   where user_id = v_uid;
  v_had_rates := exists (select 1 from public.creator_rates where creator_id = v_uid);
  delete from public.creator_rates
   where creator_id = v_uid and not (collab_type = any (v_types));
  -- 至少保留一種報價：取消勾選不能把報價刪光（原本就沒有報價的舊帳號不受影響，才能照常修改公開頁）
  if v_had_rates and not exists (select 1 from public.creator_rates where creator_id = v_uid) then
    raise exception 'rates required' using errcode = '22023';
  end if;
end;
$function$;
