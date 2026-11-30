-- 多平台：創作者可以登記 Instagram、YouTube、Threads、抖音（TikTok）的帳號與各自的粉絲數，至少一個。
-- creator_platforms 是唯一的資料來源；creator_profiles 的 ig_username（Instagram 帳號，沒有就是 null）
-- 與 follower_count（各平台粉絲數加總）由下面的 definer 函式同步，舊的讀取端（後台、搜尋、排序）不用改。
-- 報價項目變多（9 種），每人可設定的合作形式上限從 6 放寬到 9。

-- 1. 資料表
create table public.creator_platforms (
  creator_id uuid not null references public.creator_profiles (user_id) on delete cascade,
  platform text not null check (platform in ('instagram', 'youtube', 'threads', 'tiktok')),
  username text not null check (char_length(username) between 1 and 30),
  follower_count integer not null check (follower_count between 0 and 100000000),
  primary key (creator_id, platform)
);
alter table public.creator_platforms enable row level security;
revoke all on public.creator_platforms from public, anon, authenticated;
-- 讀寫一律走下面的函式（帳號登入後才看得到，與 ig_username 相同）

-- 舊資料：每位創作者原本的 IG 帳號與粉絲數成為 Instagram 這一筆
insert into public.creator_platforms (creator_id, platform, username, follower_count)
select user_id, 'instagram', ig_username, follower_count from public.creator_profiles
 where ig_username is not null;

alter table public.creator_profiles alter column ig_username drop not null;

-- 2. 檢查並整理平台清單：[{ "platform": "youtube", "username": "@abc", "follower_count": 1200 }, …]
--    1–4 筆、平台不重複；帳號去掉前面的 @，依平台檢查格式。回傳整理後的陣列（依 instagram、youtube、threads、tiktok 排序）。
create function public.check_platforms(p_platforms jsonb) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare
  v_item jsonb;
  v_platform text;
  v_user text;
  v_count numeric;
  v_seen text[] := '{}';
  v_out jsonb := '[]'::jsonb;
begin
  if p_platforms is null or jsonb_typeof(p_platforms) <> 'array' or jsonb_array_length(p_platforms) not between 1 and 4 then
    raise exception 'invalid platforms' using errcode = '22023';
  end if;
  for v_item in select e from jsonb_array_elements(p_platforms) as t(e) loop
    if jsonb_typeof(v_item) <> 'object' then
      raise exception 'invalid platforms' using errcode = '22023';
    end if;
    v_platform := v_item ->> 'platform';
    if v_platform is null or v_platform not in ('instagram', 'youtube', 'threads', 'tiktok') or v_platform = any (v_seen) then
      raise exception 'invalid platforms' using errcode = '22023';
    end if;
    v_user := regexp_replace(coalesce(public.clean_text(v_item ->> 'username'), ''), '^@', '');
    if not (case v_platform
              when 'youtube' then v_user ~ '^[A-Za-z0-9_.-]{3,30}$'
              when 'tiktok' then v_user ~ '^[A-Za-z0-9_.]{2,24}$'
              else v_user ~ '^[A-Za-z0-9_.]{1,30}$'
            end) then
      raise exception 'invalid platform username' using errcode = '22023', detail = v_platform;
    end if;
    if jsonb_typeof(v_item -> 'follower_count') is distinct from 'number' then
      raise exception 'invalid follower_count' using errcode = '22023', detail = v_platform;
    end if;
    v_count := (v_item ->> 'follower_count')::numeric;
    if v_count <> trunc(v_count) or v_count not between 0 and 100000000 then
      raise exception 'invalid follower_count' using errcode = '22023', detail = v_platform;
    end if;
    v_seen := v_seen || v_platform;
    v_out := v_out || jsonb_build_object('platform', v_platform, 'username', v_user, 'follower_count', v_count::integer);
  end loop;
  return (
    select jsonb_agg(e order by array_position(array['instagram', 'youtube', 'threads', 'tiktok'], e ->> 'platform'))
      from jsonb_array_elements(v_out) as t(e)
  );
end;
$$;
revoke execute on function public.check_platforms(jsonb) from public, anon, authenticated, service_role;

-- 3. 寫入（整批覆寫）並同步 creator_profiles 的 ig_username 與 follower_count。p_platforms 必須已經過 check_platforms。
create function public.write_creator_platforms(p_uid uuid, p_platforms jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.creator_platforms where creator_id = p_uid;
  insert into public.creator_platforms (creator_id, platform, username, follower_count)
  select p_uid, e ->> 'platform', e ->> 'username', (e ->> 'follower_count')::integer
    from jsonb_array_elements(p_platforms) as t(e);
  update public.creator_profiles cp
     set ig_username = (select e ->> 'username' from jsonb_array_elements(p_platforms) as t(e) where e ->> 'platform' = 'instagram'),
         follower_count = least((select sum((e ->> 'follower_count')::bigint) from jsonb_array_elements(p_platforms) as t(e)), 100000000)::integer
   where cp.user_id = p_uid;
end;
$$;
revoke execute on function public.write_creator_platforms(uuid, jsonb) from public, anon, authenticated, service_role;

-- 4. 上限 6 → 9（creator_profiles.collab_types、報價、公開頁設定）
alter table public.creator_profiles drop constraint creator_profiles_collab_types_max;
alter table public.creator_profiles
  add constraint creator_profiles_collab_types_max check (cardinality(collab_types) <= 9);

-- 與 20261124000200_creator_public_profile.sql 相同，只把上限 6 改成 9
create or replace function public.set_creator_rates(p_rates jsonb) returns void
language plpgsql security definer set search_path = '' as $$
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
  if p_rates is null or jsonb_typeof(p_rates) <> 'array' or jsonb_array_length(p_rates) > 9 then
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
$$;

-- 與 20261124000200_creator_public_profile.sql 相同，只把 collab_types 上限 6 改成 9
create or replace function public.update_creator_public_profile(
  p_bio text,
  p_style_tags text[],
  p_collab_types text[],
  p_engagement_rate numeric,
  p_audience_age text,
  p_avatar_path text
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_bio text := nullif(public.clean_text(p_bio), '');
  v_age text := nullif(public.clean_text(p_audience_age), '');
  v_tags text[];
  v_types text[];
  v_avatar text;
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
  delete from public.creator_rates
   where creator_id = v_uid and not (collab_type = any (v_types));
end;
$$;

-- 5. 註冊：建立創作者帳號、平台與報價（同一個交易）。回傳驗證碼。
--    其餘檢查與 create_creator_account（20261129000100_security_hardening.sql）相同。
create function public.create_creator_with_platforms(
  p_display_name text,
  p_handle text,
  p_platforms jsonb,
  p_region text,
  p_categories text[],
  p_rates jsonb
) returns text
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_name text := public.clean_text(p_display_name);
  v_handle text := public.clean_text(p_handle);
  v_region text := public.clean_text(p_region);
  v_platforms jsonb;
  v_cats text[];
  v_types text[];
  v_code text;
  v_constraint text;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if exists (select 1 from public.profiles where id = v_uid) then
    raise exception 'account already exists' using errcode = '23505';
  end if;
  if v_name is null or public.has_bidi(v_name) or char_length(v_name) not between 1 and 40 then
    raise exception 'invalid display_name' using errcode = '22023';
  end if;
  if v_handle is null or v_handle !~ '^[a-z0-9_.]{3,30}$' then
    raise exception 'invalid handle' using errcode = '22023';
  end if;
  v_platforms := public.check_platforms(p_platforms);
  if v_region is null or public.has_bidi(v_region) or char_length(v_region) not between 1 and 30 then
    raise exception 'invalid region' using errcode = '22023';
  end if;
  v_cats := public.check_categories(p_categories);
  if p_rates is null or jsonb_typeof(p_rates) <> 'array' or jsonb_array_length(p_rates) not between 1 and 9 then
    raise exception 'invalid rates' using errcode = '22023';
  end if;
  select array_agg(case when jsonb_typeof(e) = 'object' then e ->> 'collab_type' end order by ord)
    into v_types
    from jsonb_array_elements(p_rates) with ordinality as t(e, ord);
  v_types := public.check_text_list(v_types, 'collab_types', 9, 20);

  begin
    insert into public.profiles (id, role, display_name) values (v_uid, 'creator', v_name);
    insert into public.creator_profiles (user_id, handle, region, categories, collab_types, status)
    values (v_uid, v_handle, v_region, v_cats, v_types, 'pending');
  exception when unique_violation then
    get stacked diagnostics v_constraint = constraint_name;
    if v_constraint = 'creator_profiles_handle_key' then
      raise exception 'handle taken' using errcode = '23505';
    end if;
    raise exception 'account already exists' using errcode = '23505';
  end;
  perform public.write_creator_platforms(v_uid, v_platforms);
  perform public.set_creator_rates(p_rates);

  v_code := public.gen_verification_code();
  insert into public.creator_verifications (user_id, code) values (v_uid, v_code);
  return v_code;
end;
$$;
revoke execute on function public.create_creator_with_platforms(text, text, jsonb, text, text[], jsonb)
  from public, anon, authenticated, service_role;
grant execute on function public.create_creator_with_platforms(text, text, jsonb, text, text[], jsonb) to authenticated;

-- 6. 設定頁：修改基本資料與平台。規則與 update_creator_account 相同：
--    審核通過（或暫停中）後新增平台或更換任一個帳號，要重新驗證；通過的人退回審核中。回傳新驗證碼或 null。
create function public.update_creator_with_platforms(
  p_display_name text,
  p_handle text,
  p_platforms jsonb,
  p_region text,
  p_categories text[]
) returns text
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_name text := public.clean_text(p_display_name);
  v_handle text := public.clean_text(p_handle);
  v_region text := public.clean_text(p_region);
  v_platforms jsonb;
  v_cats text[];
  v_old record;
  v_status text;
  v_code text;
  v_constraint text;
  v_changed boolean;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  select handle, status, handle_locked_at into v_old
    from public.creator_profiles where user_id = v_uid for update;
  if not found then
    raise exception 'not a creator' using errcode = '42501';
  end if;
  if v_name is null or public.has_bidi(v_name) or char_length(v_name) not between 1 and 40 then
    raise exception 'invalid display_name' using errcode = '22023';
  end if;
  if v_handle is null or v_handle !~ '^[a-z0-9_.]{3,30}$' then
    raise exception 'invalid handle' using errcode = '22023';
  end if;
  v_platforms := public.check_platforms(p_platforms);
  if v_region is null or public.has_bidi(v_region) or char_length(v_region) not between 1 and 30 then
    raise exception 'invalid region' using errcode = '22023';
  end if;
  v_cats := public.check_categories(p_categories);
  if v_old.handle_locked_at is not null and v_handle <> v_old.handle then
    raise exception 'handle locked after approval' using errcode = '42501';
  end if;

  -- 有任何一個新平台或帳號（不分大小寫）跟原本不同
  select exists (
    select 1 from jsonb_array_elements(v_platforms) as t(e)
     where not exists (
       select 1 from public.creator_platforms p
        where p.creator_id = v_uid and p.platform = e ->> 'platform' and lower(p.username) = lower(e ->> 'username'))
  ) into v_changed;

  v_status := v_old.status;
  if v_changed and v_old.status in ('approved', 'suspended') then
    if v_old.status = 'approved' then
      v_status := 'pending';
    end if;
    loop
      v_code := public.gen_verification_code();
      exit when not exists (
        select 1 from public.creator_verifications where user_id = v_uid and code = v_code
      );
    end loop;
    insert into public.creator_verifications (user_id, code) values (v_uid, v_code)
    on conflict (user_id) do update set code = excluded.code, created_at = now();
  end if;

  begin
    update public.creator_profiles
      set handle = v_handle, region = v_region, categories = v_cats, status = v_status
      where user_id = v_uid;
  exception when unique_violation then
    get stacked diagnostics v_constraint = constraint_name;
    if v_constraint = 'creator_profiles_handle_key' then
      raise exception 'handle taken' using errcode = '23505';
    end if;
    raise;
  end;
  perform public.write_creator_platforms(v_uid, v_platforms);
  update public.profiles set display_name = v_name where id = v_uid;
  return v_code;
end;
$$;
revoke execute on function public.update_creator_with_platforms(text, text, jsonb, text, text[])
  from public, anon, authenticated, service_role;
grant execute on function public.update_creator_with_platforms(text, text, jsonb, text, text[]) to authenticated;

-- 7. 讀取某位創作者的平台。平台名稱公開；帳號與粉絲數登入後才看得到（與 ig_username、follower_count 相同）。
--    只回傳審核通過的創作者，或自己的資料；後台用 admin 函式另外讀。
create function public.list_creator_platforms(p_creator_id uuid)
returns table (platform text, username text, follower_count integer)
language sql stable security definer set search_path = '' as $$
  select p.platform,
         case when auth.uid() is not null then p.username end,
         case when auth.uid() is not null then p.follower_count end
    from public.creator_platforms p
    join public.creator_profiles cp on cp.user_id = p.creator_id
   where p.creator_id = p_creator_id
     and (cp.status = 'approved' or cp.user_id = auth.uid() or public.is_admin())
   order by array_position(array['instagram', 'youtube', 'threads', 'tiktok'], p.platform);
$$;
revoke execute on function public.list_creator_platforms(uuid) from public, anon, authenticated, service_role;
grant execute on function public.list_creator_platforms(uuid) to anon, authenticated;

-- 8. 公開列表：加上平台篩選（p_platform，null 或空字串＝不篩選）與每人的平台清單（platforms）。
--    其餘與 20261204000100_gate_followers.sql 完全相同。簽章改變，所以先刪掉舊的。
drop function public.list_public_creators(text, text, text, text, integer, integer);
create function public.list_public_creators(
  p_keyword text default null,
  p_category text default null,
  p_region text default null,
  p_sort text default 'newest',
  p_limit integer default 12,
  p_offset integer default 0,
  p_platform text default null
)
returns table (
  handle text,
  display_name text,
  avatar_path text,
  cover_path text,
  region text,
  categories text[],
  follower_count integer,
  engagement_rate numeric,
  avg_rating numeric,
  review_count integer,
  min_price integer,
  platforms text[],
  total_count bigint
)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_kw text := nullif(left(public.clean_text(p_keyword), 50), '');
  v_cat text := nullif(public.clean_text(p_category), '');
  v_region text := nullif(public.clean_text(p_region), '');
  v_platform text := nullif(public.clean_text(p_platform), '');
  v_pattern text;
  -- 粉絲數登入後才看得到：訪客不能用粉絲數排序（會從順序推回數字）
  v_in boolean := auth.uid() is not null;
  v_sort text := case when p_sort in ('newest', 'rating', 'price') or (p_sort = 'followers' and auth.uid() is not null)
                      then p_sort else 'newest' end;
begin
  -- 關鍵字照字面比對：先跳脫 \，再跳脫 % 與 _
  if v_kw is not null then
    v_pattern := '%' || replace(replace(replace(v_kw, '\', '\\'), '%', '\%'), '_', '\_') || '%';
  end if;

  return query
  with base as (
    select cp.user_id, cp.handle, p.display_name, cp.avatar_path, cp.region, cp.categories,
           cp.follower_count, cp.engagement_rate, cp.created_at,
           (select round(avg(r.rating), 1) from public.collaboration_reviews r
             where r.subject_id = cp.user_id and r.visible_from <= now() and r.hidden_at is null) as avg_rating,
           (select count(*)::integer from public.collaboration_reviews r
             where r.subject_id = cp.user_id and r.visible_from <= now() and r.hidden_at is null) as review_count,
           (select min(cr.price_twd) from public.creator_rates cr where cr.creator_id = cp.user_id) as min_price
      from public.creator_profiles cp
      join public.profiles p on p.id = cp.user_id
     where cp.status = 'approved'
       and (v_pattern is null
            or p.display_name ilike v_pattern escape '\'
            or cp.handle ilike v_pattern escape '\'
            -- 平台帳號登入後才看得到：訪客不能用它搜尋
            or (v_in and cp.ig_username ilike v_pattern escape '\')
            or (v_in and exists (select 1 from public.creator_platforms pl
                                  where pl.creator_id = cp.user_id and pl.username ilike v_pattern escape '\')))
       and (v_cat is null or v_cat = any (cp.categories))
       and (v_region is null or cp.region = v_region)
       and (v_platform is null or exists (select 1 from public.creator_platforms pl
                                           where pl.creator_id = cp.user_id and pl.platform = v_platform))
  ),
  paged as (
    select b.*,
           count(*) over () as total_count,
           row_number() over (
             order by
               case when v_sort = 'followers' then b.follower_count end desc nulls last,
               case when v_sort = 'rating' then b.avg_rating end desc nulls last,
               case when v_sort = 'rating' then b.review_count end desc nulls last,
               case when v_sort = 'price' then b.min_price end asc nulls last,
               b.created_at desc,
               b.user_id
           ) as rn
      from base b
     order by rn
     limit least(greatest(coalesce(p_limit, 12), 1), 24)
    offset least(greatest(coalesce(p_offset, 0), 0), 5000)
  )
  select pg.handle, pg.display_name, pg.avatar_path,
         (select pi.image_path from public.creator_portfolio_items pi
           where pi.creator_id = pg.user_id order by pi.position limit 1),
         pg.region, pg.categories, case when v_in then pg.follower_count end, pg.engagement_rate::numeric,
         pg.avg_rating, pg.review_count, pg.min_price,
         coalesce((select array_agg(pl.platform order by array_position(array['instagram', 'youtube', 'threads', 'tiktok'], pl.platform))
                     from public.creator_platforms pl where pl.creator_id = pg.user_id), '{}'),
         pg.total_count
    from paged pg
   order by pg.rn;
end;
$$;
revoke execute on function public.list_public_creators(text, text, text, text, integer, integer, text)
  from public, anon, authenticated, service_role;
grant execute on function public.list_public_creators(text, text, text, text, integer, integer, text) to anon, authenticated;

-- 9. 後台審核列表：一次讀多位創作者的平台（帳號與粉絲數，用來點開核對驗證碼）。只有管理員（含 MFA 檢查）能用。
create function public.admin_list_creator_platforms(p_creator_ids uuid[])
returns table (creator_id uuid, platform text, username text, follower_count integer)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_actor();
  if p_creator_ids is null or cardinality(p_creator_ids) > 100 then
    raise exception 'invalid creator_ids' using errcode = '22023';
  end if;
  return query
  select p.creator_id, p.platform, p.username, p.follower_count
    from public.creator_platforms p
   where p.creator_id = any (p_creator_ids)
   order by p.creator_id, array_position(array['instagram', 'youtube', 'threads', 'tiktok'], p.platform);
end;
$$;
revoke execute on function public.admin_list_creator_platforms(uuid[]) from public, anon, authenticated, service_role;
grant execute on function public.admin_list_creator_platforms(uuid[]) to authenticated;
