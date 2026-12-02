-- 報價待議：20261210000100_rate_negotiable.sql。id 前綴 …0000000f8xxx，handle rntest_*。
begin;
create extension if not exists pgtap with schema extensions;
select plan(11);

insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000f8001', 'rn-01@test.local');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000f8001","role":"authenticated"}', true);

select throws_ok($$select public.create_creator_with_platforms('甲', 'rntest_a', '[{"platform":"instagram","username":"rn.a","follower_count":1}]'::jsonb,
  '台北市', array['美妝'], '[]'::jsonb, true)$$, '22023', 'invalid rates', '待議也要選至少一種合作形式');
select matches(public.create_creator_with_platforms('甲', 'rntest_a', '[{"platform":"instagram","username":"rn.a","follower_count":1}]'::jsonb,
  '台北市', array['美妝'], '[{"collab_type":"Reels"},{"collab_type":"IG 貼文"}]'::jsonb, true), '^.+$', '勾待議、不填價格就能註冊');
select is((select rate_negotiable from public.creator_profiles where user_id = auth.uid()), true, '註冊後是待議');
select is((select collab_types from public.creator_profiles where user_id = auth.uid()), array['Reels', 'IG 貼文'], '合作形式照選的存');
select is((select count(*)::int from public.creator_rates where creator_id = auth.uid()), 0, '待議不寫入報價');

select throws_ok($$select public.set_creator_rates('[{"collab_type":"Reels","price_twd":3000}]'::jsonb, true)$$,
  '22023', 'invalid rates', '待議不能同時有報價');
select lives_ok($$select public.set_creator_rates('[{"collab_type":"Reels","price_twd":3000}]'::jsonb)$$, '改回填報價');
select is((select rate_negotiable from public.creator_profiles where user_id = auth.uid()), false, '填報價後不再是待議');
select lives_ok($$select public.set_creator_rates('[]'::jsonb, true)$$, '改成待議');
select is((select count(*)::int from public.creator_rates where creator_id = auth.uid()), 0, '改成待議會清空報價');
select lives_ok($$select public.update_creator_public_profile(null, '{}', array['IG 貼文'], null, null, null)$$,
  '待議的人取消勾選合作形式不會被「不能刪光報價」擋下');

select * from finish();
rollback;
