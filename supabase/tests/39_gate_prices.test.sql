-- 報價登入後才看得到：20261211000100_gate_prices.sql。id 前綴 …0000000f9xxx，handle gptest_*。
begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000f9001', 'gp-01@test.local'), ('00000000-0000-0000-0000-0000000f9002', 'gp-02@test.local');
insert into public.profiles (id, role, display_name) values ('00000000-0000-0000-0000-0000000f9001', 'creator', '報價測試');
insert into public.creator_profiles (user_id, handle, region, categories, collab_types, status)
values ('00000000-0000-0000-0000-0000000f9001', 'gptest_a', '台北市', array['美妝'], array['Reels'], 'approved');
insert into public.creator_rates (creator_id, collab_type, price_twd) values ('00000000-0000-0000-0000-0000000f9001', 'Reels', 4500);

set local role anon;
select is((select min_price from public.list_public_creators('gptest_a')), null, '訪客：列表沒有起價');
select is((select count(*)::int from public.list_creator_rates('00000000-0000-0000-0000-0000000f9001')), 0, '訪客：公開頁沒有報價');
select is((select handle from public.list_public_creators(p_sort => 'price', p_keyword => 'gptest_a')), 'gptest_a', '訪客用價格排序會改用最新，不會出錯');

reset role;
set local role authenticated;
-- 登入但還沒建立帳號的使用者也看得到（只要登入）
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000f9002","role":"authenticated"}', true);
select is((select min_price from public.list_public_creators('gptest_a')), 4500, '登入：列表有起價');
select is((select price_twd from public.list_creator_rates('00000000-0000-0000-0000-0000000f9001')), 4500, '登入：公開頁有報價');
select is((select count(*)::int from public.creator_rates), 0, '登入的非品牌仍然不能直接讀報價資料表');

select * from finish();
rollback;
