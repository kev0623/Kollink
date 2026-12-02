-- 報價可以選「待議」：創作者「至少填一種報價」或「勾選待議」二選一，兩者互斥。
-- 待議的創作者沒有任何 creator_rates，列表的 min_price 是 null，畫面上顯示「待議」。
-- 1. creator_profiles.rate_negotiable
-- 2. set_creator_rates 多一個 p_negotiable：true 時報價必須是空陣列（清空報價）；false 時 1–9 筆（同 20261209000100）
-- 3. create_creator_with_platforms 多一個 p_rate_negotiable：true 時 p_rates 只用來決定想接的合作形式（價格不寫入）
-- update_creator_public_profile 不用改：待議的人本來就沒有報價，「不能把報價刪光」的檢查不會擋到。

alter table public.creator_profiles add column rate_negotiable boolean not null default false;

-- 2. set_creator_rates
drop function public.set_creator_rates(jsonb);
create function public.set_creator_rates(p_rates jsonb, p_negotiable boolean default false)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_types text[];
  v_seen text[] := '{}';
  v_item jsonb;
  v_type text;
  v_price numeric;
  v_negotiable boolean := coalesce(p_negotiable, false);
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  select collab_types into v_types from public.creator_profiles where user_id = v_uid for update;
  if not found then
    raise exception 'not a creator' using errcode = '42501';
  end if;
  if p_rates is null or jsonb_typeof(p_rates) <> 'array'
     or jsonb_array_length(p_rates) not between (case when v_negotiable then 0 else 1 end) and (case when v_negotiable then 0 else 9 end) then
    raise exception 'invalid rates' using errcode = '22023';
  end if;

  delete from public.creator_rates where creator_id = v_uid;
  update public.creator_profiles set rate_negotiable = v_negotiable where user_id = v_uid;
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
revoke execute on function public.set_creator_rates(jsonb, boolean) from public, anon, authenticated, service_role;
grant execute on function public.set_creator_rates(jsonb, boolean) to authenticated;

-- 3. create_creator_with_platforms
drop function public.create_creator_with_platforms(text, text, jsonb, text, text[], jsonb);
create function public.create_creator_with_platforms(
  p_display_name text, p_handle text, p_platforms jsonb, p_region text, p_categories text[], p_rates jsonb,
  p_rate_negotiable boolean default false
)
 returns text
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_name text := public.clean_text(p_display_name);
  v_handle text := public.clean_text(p_handle);
  v_region text := public.clean_text(p_region);
  v_negotiable boolean := coalesce(p_rate_negotiable, false);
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
  -- 待議也要選至少一種想接的合作形式（只是不填價格）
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
  if v_negotiable then
    perform public.set_creator_rates('[]'::jsonb, true);
  else
    perform public.set_creator_rates(p_rates);
  end if;

  v_code := public.gen_verification_code();
  insert into public.creator_verifications (user_id, code) values (v_uid, v_code);
  return v_code;
end;
$function$;
revoke execute on function public.create_creator_with_platforms(text, text, jsonb, text, text[], jsonb, boolean)
  from public, anon, authenticated, service_role;
grant execute on function public.create_creator_with_platforms(text, text, jsonb, text, text[], jsonb, boolean) to authenticated;
