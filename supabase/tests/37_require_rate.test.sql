-- 至少一種報價：20261209000100_require_rate.sql。id 前綴 …0000000f7xxx，handle rqtest_*。
begin;
create extension if not exists pgtap with schema extensions;
select plan(7);

insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000f7001', 'rq-01@test.local');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000f7001","role":"authenticated"}', true);

select throws_ok($$select public.create_creator_with_platforms('甲', 'rqtest_a', '[{"platform":"instagram","username":"rq.a","follower_count":1}]'::jsonb,
  '台北市', array['美妝'], '[]'::jsonb)$$, '22023', 'invalid rates', '註冊時至少一種報價');
select matches(public.create_creator_with_platforms('甲', 'rqtest_a', '[{"platform":"instagram","username":"rq.a","follower_count":1}]'::jsonb,
  '台北市', array['美妝'], '[{"collab_type":"Reels","price_twd":3000}]'::jsonb), '^.+$', '有一種報價就能註冊');

select throws_ok($$select public.set_creator_rates('[]'::jsonb)$$, '22023', 'invalid rates', '修改報價時不能清空');
select is((select count(*)::int from public.creator_rates where creator_id = auth.uid()), 1, '清空失敗時原本的報價還在');

select throws_ok($$select public.update_creator_public_profile(null, '{}', array['IG 貼文'], null, null, null)$$,
  '22023', 'rates required', '取消勾選不能把報價刪光');
select is((select collab_types from public.creator_profiles where user_id = auth.uid()), array['Reels'], '失敗時合作形式沒有被改');
select lives_ok($$select public.update_creator_public_profile('新自介', '{}', array['Reels', 'IG 貼文'], null, null, null)$$,
  '保留有報價的形式就能照常修改');

select * from finish();
rollback;
