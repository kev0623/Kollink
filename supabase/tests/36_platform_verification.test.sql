-- 平台驗證：20261207000100_platform_verification.sql。id 前綴 …0000000f6xxx，handle vftest_*。
begin;
create extension if not exists pgtap with schema extensions;
select plan(17);

insert into auth.users (id, email)
  select ('00000000-0000-0000-0000-0000000f60' || n)::uuid, 'vf-' || n || '@test.local' from unnest(array['01','02']) n;
insert into public.admins (user_id) values ('00000000-0000-0000-0000-0000000f6002');

select ok(not has_function_privilege('authenticated', 'public.verify_youtube_channel(uuid, text, integer)', 'EXECUTE'), '使用者不能自己宣稱 YouTube 已驗證');
select ok(not has_function_privilege('anon', 'public.verify_youtube_channel(uuid, text, integer)', 'EXECUTE'), '訪客不能呼叫');
select ok(has_function_privilege('service_role', 'public.verify_youtube_channel(uuid, text, integer)', 'EXECUTE'), '伺服器可以呼叫');
select ok(not has_function_privilege('anon', 'public.admin_set_platform_verified(uuid, text, boolean)', 'EXECUTE'), '訪客不能標記');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000f6001","role":"authenticated"}', true);
select matches(public.create_creator_with_platforms('驗', 'vftest_a',
  '[{"platform":"instagram","username":"vf.gram","follower_count":100},{"platform":"youtube","username":"typo-tube","follower_count":5}]'::jsonb,
  '台北市', array['美妝'], '[{"collab_type":"Reels","price_twd":1}]'::jsonb), '^.+$', '建立創作者');
select throws_ok($$select public.admin_set_platform_verified(auth.uid(), 'instagram', true)$$, '42501', 'not admin', '一般使用者不能標記');
select is((select bool_or(verified) from public.list_creator_platforms(auth.uid())), false, '一開始都沒有驗證');

-- 管理員標記 Instagram
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000f6002","role":"authenticated","aal":"aal2"}', true);
select lives_ok($$select public.admin_set_platform_verified('00000000-0000-0000-0000-0000000f6001', 'instagram', true)$$, '管理員可以標記');
select throws_ok($$select public.admin_set_platform_verified('00000000-0000-0000-0000-0000000f6001', 'threads', true)$$, 'P0002', 'platform not found', '沒有這個平台時報錯');
select results_eq($$select platform, verified_via from public.admin_list_creator_platforms(array['00000000-0000-0000-0000-0000000f6001'::uuid])$$,
  $$values ('instagram'::text, 'bio_code'::text), ('youtube', null)$$, '後台看得到驗證方式');

-- 本人修改：沒變的平台保留驗證；改了帳號就失效
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000f6001","role":"authenticated"}', true);
select public.update_creator_with_platforms('驗', 'vftest_a',
  '[{"platform":"instagram","username":"VF.GRAM","follower_count":300},{"platform":"youtube","username":"typo-tube","follower_count":5}]'::jsonb,
  '台北市', array['美妝']);
select is((select verified from public.list_creator_platforms(auth.uid()) where platform = 'instagram'), true, '只改粉絲數與大小寫，驗證保留');
select public.update_creator_with_platforms('驗', 'vftest_a',
  '[{"platform":"instagram","username":"other.gram","follower_count":300},{"platform":"youtube","username":"typo-tube","follower_count":5}]'::jsonb,
  '台北市', array['美妝']);
select is((select verified from public.list_creator_platforms(auth.uid()) where platform = 'instagram'), false, '換帳號後驗證失效');

-- YouTube 授權：用頻道的實際帳號與訂閱數取代自填的
reset role;
set local role service_role;
select set_config('request.jwt.claims', '{"role":"service_role"}', true);
select lives_ok($$select public.verify_youtube_channel('00000000-0000-0000-0000-0000000f6001', '@RealTube', 12000)$$, '伺服器標記 YouTube 已驗證');
reset role;
select results_eq($$select username, follower_count, verified_via from public.creator_platforms
  where creator_id = '00000000-0000-0000-0000-0000000f6001' and platform = 'youtube'$$,
  $$values ('RealTube'::text, 12000, 'youtube'::text)$$, '帳號與訂閱數換成頻道的實際資料');
select is((select follower_count from public.creator_profiles where user_id = '00000000-0000-0000-0000-0000000f6001'), 12300, '總粉絲數重算');

-- 公開列表的 verified
update public.creator_profiles set status = 'approved' where user_id = '00000000-0000-0000-0000-0000000f6001';
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select is((select verified from public.list_public_creators(p_keyword => 'vftest_a')), true, '任一平台已驗證，列表就是 verified');
select results_eq($$select platform, verified from public.list_creator_platforms('00000000-0000-0000-0000-0000000f6001')$$,
  $$values ('instagram'::text, false), ('youtube', true)$$, '訪客看得到哪些平台已驗證');

select * from finish();
rollback;
