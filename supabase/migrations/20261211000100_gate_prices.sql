-- 報價改成登入後才看得到（產品規則變更，2026-12-02；取代 20261203000200 的「起價公開」）：
-- 1. list_public_creators：訪客的 min_price 是 null，也不能用價格排序（會從順序推回價格）
-- 2. list_creator_rates：訪客拿不到任何報價
-- 做法比照粉絲數（20261204000100_gate_followers.sql）：由資料庫決定，不是畫面隱藏。簽章與回傳欄位不變，授權沿用。

CREATE OR REPLACE FUNCTION public.list_public_creators(p_keyword text DEFAULT NULL::text, p_category text DEFAULT NULL::text, p_region text DEFAULT NULL::text, p_sort text DEFAULT 'newest'::text, p_limit integer DEFAULT 12, p_offset integer DEFAULT 0, p_platform text DEFAULT NULL::text)
 RETURNS TABLE(handle text, display_name text, avatar_path text, cover_path text, region text, categories text[], follower_count integer, engagement_rate numeric, avg_rating numeric, review_count integer, min_price integer, platforms text[], verified boolean, total_count bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare
  v_kw text := nullif(left(public.clean_text(p_keyword), 50), '');
  v_cat text := nullif(public.clean_text(p_category), '');
  v_region text := nullif(public.clean_text(p_region), '');
  v_platform text := nullif(public.clean_text(p_platform), '');
  v_pattern text;
  -- 粉絲數與報價登入後才看得到：訪客不能用粉絲數或價格排序（會從順序推回數字）
  v_in boolean := auth.uid() is not null;
  v_sort text := case when p_sort in ('newest', 'rating') or (p_sort in ('followers', 'price') and auth.uid() is not null)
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
         pg.avg_rating, pg.review_count, case when v_in then pg.min_price end,
         coalesce((select array_agg(pl.platform order by array_position(array['instagram', 'youtube', 'threads', 'tiktok'], pl.platform))
                     from public.creator_platforms pl where pl.creator_id = pg.user_id), '{}'),
         exists (select 1 from public.creator_platforms pl where pl.creator_id = pg.user_id and pl.verified_at is not null),
         pg.total_count
    from paged pg
   order by pg.rn;
end;
$function$;

CREATE OR REPLACE FUNCTION public.list_creator_rates(p_creator_id uuid)
 RETURNS TABLE(collab_type text, price_twd integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select r.collab_type, r.price_twd
    from public.creator_rates r
    join public.creator_profiles cp on cp.user_id = r.creator_id
   where r.creator_id = p_creator_id
     and auth.uid() is not null
     and (cp.status = 'approved' or cp.user_id = auth.uid());
$function$;
