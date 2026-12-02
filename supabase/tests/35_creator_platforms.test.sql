-- 多平台：20261206000100_creator_platforms.sql。id 前綴 …0000000f5xxx，handle pltest_*。
begin;
create extension if not exists pgtap with schema extensions;
select plan(31);

insert into auth.users (id, email)
  select ('00000000-0000-0000-0000-0000000f50' || n)::uuid, 'pl-' || n || '@test.local' from unnest(array['01','02','03']) n;

select ok(not has_function_privilege('anon', 'public.create_creator_with_platforms(text, text, jsonb, text, text[], jsonb, boolean)', 'EXECUTE'), 'anon 不能建立');
select ok(not has_function_privilege('service_role', 'public.create_creator_with_platforms(text, text, jsonb, text, text[], jsonb, boolean)', 'EXECUTE'), 'service_role 不能建立');
select ok(not has_function_privilege('authenticated', 'public.write_creator_platforms(uuid, jsonb)', 'EXECUTE'), '不能直接寫平台');
select ok(not has_function_privilege('authenticated', 'public.check_platforms(jsonb)', 'EXECUTE'), '檢查函式不對外');
select ok(not has_table_privilege('authenticated', 'public.creator_platforms', 'SELECT'), '不能直接讀平台資料表');
select ok(not has_table_privilege('anon', 'public.creator_platforms', 'SELECT'), '訪客不能直接讀平台資料表');
select ok(not has_function_privilege('anon', 'public.admin_list_creator_platforms(uuid[])', 'EXECUTE'), '訪客不能用後台函式');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000f5001","role":"authenticated"}', true);

select throws_ok($$select * from public.admin_list_creator_platforms(array[auth.uid()])$$, '42501', null, '一般使用者不能用後台函式');
select throws_ok($$select public.create_creator_with_platforms('甲', 'pltest_a', '[]'::jsonb, '台北市', array['美妝'], '[{"collab_type":"Reels","price_twd":1}]'::jsonb)$$,
  '22023', 'invalid platforms', '至少一個平台');
select throws_ok($$select public.create_creator_with_platforms('甲', 'pltest_a', '[{"platform":"facebook","username":"abc","follower_count":1}]'::jsonb, '台北市', array['美妝'], '[{"collab_type":"Reels","price_twd":1}]'::jsonb)$$,
  '22023', 'invalid platforms', '不認得的平台');
select throws_ok($$select public.create_creator_with_platforms('甲', 'pltest_a',
  '[{"platform":"youtube","username":"abc","follower_count":1},{"platform":"youtube","username":"def","follower_count":1}]'::jsonb,
  '台北市', array['美妝'], '[{"collab_type":"Reels","price_twd":1}]'::jsonb)$$, '22023', 'invalid platforms', '平台不能重複');
select throws_ok($$select public.create_creator_with_platforms('甲', 'pltest_a', '[{"platform":"youtube","username":"a b","follower_count":1}]'::jsonb, '台北市', array['美妝'], '[{"collab_type":"Reels","price_twd":1}]'::jsonb)$$,
  '22023', 'invalid platform username', '帳號格式不對');
select throws_ok($$select public.create_creator_with_platforms('甲', 'pltest_a', '[{"platform":"tiktok","username":"abc","follower_count":"1"}]'::jsonb, '台北市', array['美妝'], '[{"collab_type":"Reels","price_twd":1}]'::jsonb)$$,
  '22023', 'invalid follower_count', '粉絲數要是數字');
select throws_ok($$select public.create_creator_with_platforms('甲', 'pltest_a', '[{"platform":"tiktok","username":"abc","follower_count":100000001}]'::jsonb, '台北市', array['美妝'], '[{"collab_type":"Reels","price_twd":1}]'::jsonb)$$,
  '22023', 'invalid follower_count', '粉絲數有上限');
select throws_ok($$select public.create_creator_with_platforms('甲', 'pltest_a', '[{"platform":"tiktok","username":"abc","follower_count":1}]'::jsonb, '台北市', array['美妝'], '[]'::jsonb)$$,
  '22023', 'invalid rates', '至少一筆報價');
select is((select count(*)::int from public.profiles where id = auth.uid()), 0, '有錯時帳號不會建立');

select matches(public.create_creator_with_platforms('甲', 'pltest_a',
  '[{"platform":"tiktok","username":"@pl.tok","follower_count":3000},{"platform":"youtube","username":"PL-Tube","follower_count":1200}]'::jsonb,
  '台北市', array['美妝'],
  '[{"collab_type":"YouTube 影片","price_twd":20000},{"collab_type":"抖音短影音","price_twd":5000},{"collab_type":"產品互惠","price_twd":0}]'::jsonb),
  '^.+$', '只有 YouTube 與抖音也能建立，並回傳驗證碼');
select results_eq($$select platform, username, follower_count from public.list_creator_platforms(auth.uid())$$,
  $$values ('youtube'::text, 'PL-Tube'::text, 1200), ('tiktok', 'pl.tok', 3000)$$, '平台依固定順序、帳號去掉 @');
select is((select ig_username from public.creator_profiles where user_id = auth.uid()), null, '沒有 Instagram 時 ig_username 是 null');
select is((select follower_count from public.creator_profiles where user_id = auth.uid()), 4200, 'follower_count 是各平台加總');
select is((select count(*)::int from public.creator_rates where creator_id = auth.uid()), 3, '報價已存');

-- 設定頁：審核中修改帳號不會產生新驗證碼
select is(public.update_creator_with_platforms('甲', 'pltest_a',
  '[{"platform":"instagram","username":"pl.gram","follower_count":800},{"platform":"youtube","username":"PL-Tube","follower_count":1500}]'::jsonb,
  '台北市', array['美妝']), null, '審核中修改不需要重新驗證');
select is((select ig_username from public.creator_profiles where user_id = auth.uid()), 'pl.gram', '新增 Instagram 後同步 ig_username');
select is((select count(*)::int from public.list_creator_platforms(auth.uid())), 2, '整批覆寫（抖音已移除）');

-- 審核通過後：粉絲數改變不用重新驗證；新增平台要
reset role;
update public.creator_profiles set status = 'approved' where user_id = '00000000-0000-0000-0000-0000000f5001';
set local role authenticated;
select is(public.update_creator_with_platforms('甲', 'pltest_a',
  '[{"platform":"instagram","username":"PL.GRAM","follower_count":900},{"platform":"youtube","username":"PL-Tube","follower_count":1500}]'::jsonb,
  '台北市', array['美妝']), null, '只改粉絲數或大小寫不用重新驗證');
select matches(public.update_creator_with_platforms('甲', 'pltest_a',
  '[{"platform":"instagram","username":"PL.GRAM","follower_count":900},{"platform":"threads","username":"pl.gram","follower_count":10}]'::jsonb,
  '台北市', array['美妝']), '^.+$', '新增平台要重新驗證');
select is((select status from public.creator_profiles where user_id = auth.uid()), 'pending', '退回審核中');

-- 公開列表的平台篩選
reset role;
update public.creator_profiles set status = 'approved' where user_id = '00000000-0000-0000-0000-0000000f5001';
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select ok(exists (select 1 from public.list_public_creators(p_keyword => 'pltest_a', p_platform => 'threads')), '用 Threads 篩得到');
select ok(not exists (select 1 from public.list_public_creators(p_keyword => 'pltest_a', p_platform => 'youtube')), '用 YouTube 篩不到（已移除）');
select is((select platforms from public.list_public_creators(p_keyword => 'pltest_a')), array['instagram', 'threads'], '列表回傳平台清單');
select results_eq($$select platform, username, follower_count from public.list_creator_platforms('00000000-0000-0000-0000-0000000f5001')$$,
  $$values ('instagram'::text, null::text, null::integer), ('threads', null, null)$$, '訪客只看得到平台名稱');

select * from finish();
rollback;
