-- 驗證改成不強制：審核不再要求驗證碼；每個平台各自記錄「已驗證」（verified_at、verified_via）。
--   bio_code：管理員在該平台的自我介紹看到驗證碼，在後台標記
--   youtube：創作者用 Google 帳號授權，由伺服器向 YouTube 確認頻道是本人的（src/app/creator/verify/youtube）
-- 帳號改掉時該平台的驗證就失效（write_creator_platforms 只保留平台與帳號都沒變的驗證）。

-- 1. 欄位
alter table public.creator_platforms
  add column verified_at timestamptz,
  add column verified_via text check (verified_via in ('bio_code', 'youtube')),
  add constraint creator_platforms_verified_pair check ((verified_at is null) = (verified_via is null));

-- 2. 整批覆寫時保留沒變的平台的驗證（其餘與 20261206000100_creator_platforms.sql 相同）
create or replace function public.write_creator_platforms(p_uid uuid, p_platforms jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_old jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object('platform', platform, 'username', username,
                                               'verified_at', verified_at, 'verified_via', verified_via)), '[]'::jsonb)
    into v_old
    from public.creator_platforms where creator_id = p_uid;
  delete from public.creator_platforms where creator_id = p_uid;
  insert into public.creator_platforms (creator_id, platform, username, follower_count, verified_at, verified_via)
  select p_uid, e ->> 'platform', e ->> 'username', (e ->> 'follower_count')::integer,
         (o ->> 'verified_at')::timestamptz, o ->> 'verified_via'
    from jsonb_array_elements(p_platforms) as t(e)
    left join lateral (
      select x as o from jsonb_array_elements(v_old) as s(x)
       where x ->> 'platform' = e ->> 'platform' and lower(x ->> 'username') = lower(e ->> 'username')
    ) old on true;
  update public.creator_profiles cp
     set ig_username = (select e ->> 'username' from jsonb_array_elements(p_platforms) as t(e) where e ->> 'platform' = 'instagram'),
         follower_count = least((select sum((e ->> 'follower_count')::bigint) from jsonb_array_elements(p_platforms) as t(e)), 100000000)::integer
   where cp.user_id = p_uid;
end;
$$;

-- 3. 管理員標記（或取消）某個平台已驗證：看到自我介紹裡的驗證碼時用。寫 audit。
create function public.admin_set_platform_verified(p_creator_id uuid, p_platform text, p_verified boolean)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_actor text := public.admin_actor();
begin
  if p_verified is null then
    raise exception 'invalid verified' using errcode = '22023';
  end if;
  update public.creator_platforms
     set verified_at = case when p_verified then now() end,
         verified_via = case when p_verified then 'bio_code' end
   where creator_id = p_creator_id and platform = p_platform;
  if not found then
    raise exception 'platform not found' using errcode = 'P0002';
  end if;
  insert into public.audit_logs (collaboration_id, actor_id, actor_kind, action, subject_id, note)
  values (null, case when v_actor = 'admin' then auth.uid() end, v_actor,
          case when p_verified then 'platform_verified' else 'platform_unverified' end, p_creator_id, p_platform);
end;
$$;
revoke execute on function public.admin_set_platform_verified(uuid, text, boolean) from public, anon, authenticated, service_role;
grant execute on function public.admin_set_platform_verified(uuid, text, boolean) to authenticated;

-- 4. YouTube 授權完成：伺服器（service_role）已經向 YouTube 確認頻道是這位使用者的，
--    用頻道的實際帳號與訂閱數更新（沒有 YouTube 這一筆就新增，最多 4 個平台本來就涵蓋），並標記已驗證。
--    只給 service_role：一般使用者不能自己宣稱已驗證。
create function public.verify_youtube_channel(p_creator_id uuid, p_username text, p_follower_count integer)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_user text := regexp_replace(coalesce(public.clean_text(p_username), ''), '^@', '');
begin
  if v_user !~ '^[A-Za-z0-9_.-]{3,30}$' then
    raise exception 'invalid platform username' using errcode = '22023', detail = 'youtube';
  end if;
  if p_follower_count is null or p_follower_count not between 0 and 100000000 then
    raise exception 'invalid follower_count' using errcode = '22023', detail = 'youtube';
  end if;
  perform 1 from public.creator_profiles where user_id = p_creator_id for update;
  if not found then
    raise exception 'not a creator' using errcode = '42501';
  end if;
  insert into public.creator_platforms (creator_id, platform, username, follower_count, verified_at, verified_via)
  values (p_creator_id, 'youtube', v_user, p_follower_count, now(), 'youtube')
  on conflict (creator_id, platform) do update
    set username = excluded.username, follower_count = excluded.follower_count,
        verified_at = excluded.verified_at, verified_via = excluded.verified_via;
  update public.creator_profiles cp
     set follower_count = least((select sum(p.follower_count::bigint) from public.creator_platforms p where p.creator_id = p_creator_id), 100000000)::integer
   where cp.user_id = p_creator_id;
  insert into public.audit_logs (collaboration_id, actor_id, actor_kind, action, subject_id, note)
  values (null, p_creator_id, 'creator', 'platform_verified', p_creator_id, 'youtube');
end;
$$;
revoke execute on function public.verify_youtube_channel(uuid, text, integer) from public, anon, authenticated, service_role;
grant execute on function public.verify_youtube_channel(uuid, text, integer) to service_role;

-- 5. 讀取：加上 verified（回傳欄位改變，所以先刪掉舊的）。其餘與 20261206000100_creator_platforms.sql 相同。
drop function public.list_creator_platforms(uuid);
create function public.list_creator_platforms(p_creator_id uuid)
returns table (platform text, username text, follower_count integer, verified boolean)
language sql stable security definer set search_path = '' as $$
  select p.platform,
         case when auth.uid() is not null then p.username end,
         case when auth.uid() is not null then p.follower_count end,
         p.verified_at is not null
    from public.creator_platforms p
    join public.creator_profiles cp on cp.user_id = p.creator_id
   where p.creator_id = p_creator_id
     and (cp.status = 'approved' or cp.user_id = auth.uid() or public.is_admin())
   order by array_position(array['instagram', 'youtube', 'threads', 'tiktok'], p.platform);
$$;
revoke execute on function public.list_creator_platforms(uuid) from public, anon, authenticated, service_role;
grant execute on function public.list_creator_platforms(uuid) to anon, authenticated;

drop function public.admin_list_creator_platforms(uuid[]);
create function public.admin_list_creator_platforms(p_creator_ids uuid[])
returns table (creator_id uuid, platform text, username text, follower_count integer, verified_via text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_actor();
  if p_creator_ids is null or cardinality(p_creator_ids) > 100 then
    raise exception 'invalid creator_ids' using errcode = '22023';
  end if;
  return query
  select p.creator_id, p.platform, p.username, p.follower_count, p.verified_via
    from public.creator_platforms p
   where p.creator_id = any (p_creator_ids)
   order by p.creator_id, array_position(array['instagram', 'youtube', 'threads', 'tiktok'], p.platform);
end;
$$;
revoke execute on function public.admin_list_creator_platforms(uuid[]) from public, anon, authenticated, service_role;
grant execute on function public.admin_list_creator_platforms(uuid[]) to authenticated;

-- 6. 公開列表：多回傳 verified（任一個平台已驗證）。
drop function public.list_public_creators(text, text, text, text, integer, integer, text);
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
  verified boolean,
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
         exists (select 1 from public.creator_platforms pl where pl.creator_id = pg.user_id and pl.verified_at is not null),
         pg.total_count
    from paged pg
   order by pg.rn;
end;
$$;
revoke execute on function public.list_public_creators(text, text, text, text, integer, integer, text)
  from public, anon, authenticated, service_role;
grant execute on function public.list_public_creators(text, text, text, text, integer, integer, text) to anon, authenticated;

