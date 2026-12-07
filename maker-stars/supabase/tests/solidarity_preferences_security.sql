-- Synthetic fixtures only. Run after solidarity migrations 005 and 006.
begin;
insert into auth.users(id) values ('a0000000-0000-4000-8000-000000000061'),('a0000000-0000-4000-8000-000000000062');
insert into app.user_profiles(user_id,display_name) values ('a0000000-0000-4000-8000-000000000061','Test A'),('a0000000-0000-4000-8000-000000000062','Test B');
insert into app.solidarity_partners(id,name,description,verified_at,published) values
 ('b0000000-0000-4000-8000-000000000061','Synthetic partner','Fixture only',now(),true);
insert into app.solidarity_workshops(id,partner_id,title,description,category,format,starts_at,ends_at,capacity,published) values
 ('c0000000-0000-4000-8000-000000000061','b0000000-0000-4000-8000-000000000061','Synthetic chant','Fixture','chant','online',now()+interval '1 day',now()+interval '2 days',2,true),
 ('c0000000-0000-4000-8000-000000000062','b0000000-0000-4000-8000-000000000061','Synthetic webinar','Fixture','webinaire','online',now()+interval '2 days',now()+interval '3 days',2,true),
 ('c0000000-0000-4000-8000-000000000063','b0000000-0000-4000-8000-000000000061','Hidden chant','Fixture','chant','online',now()+interval '1 day',now()+interval '2 days',2,false);
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000061',true);
do $$
begin
 if exists(select 1 from public.maker_stars_solidarity_recommendations()) then raise exception 'FAIL: opt-in required'; end if;
 if public.maker_stars_solidarity_set_preferences(array['chant','chant'])<>array['chant'] then raise exception 'FAIL: duplicate selection'; end if;
 if (select count(*) from public.maker_stars_solidarity_recommendations())<>1 then raise exception 'FAIL: category or visibility'; end if;
 begin
   perform public.maker_stars_solidarity_set_preferences(array['invalid']);
   raise exception 'FAIL: unexpected preference accepted';
 exception when invalid_parameter_value then null; end;
 begin
   perform 1 from app.solidarity_preferences;
   raise exception 'FAIL: direct read';
 exception when insufficient_privilege then null; end;
 perform public.maker_stars_solidarity_register('c0000000-0000-4000-8000-000000000061',true);
 if exists(select 1 from public.maker_stars_solidarity_recommendations()) then raise exception 'FAIL: already registered suggested'; end if;
end $$;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000062',true);
do $$
begin
 if cardinality(public.maker_stars_solidarity_get_preferences())<>0 or exists(select 1 from public.maker_stars_solidarity_recommendations()) then raise exception 'FAIL: cross-user leak'; end if;
 perform public.maker_stars_solidarity_set_preferences(array['webinaire']);
 if (select count(*) from public.maker_stars_solidarity_recommendations() where category='webinaire')<>1 then raise exception 'FAIL: preference mismatch'; end if;
 perform public.maker_stars_solidarity_set_preferences(array[]::text[]);
 if cardinality(public.maker_stars_solidarity_get_preferences())<>0 or exists(select 1 from public.maker_stars_solidarity_recommendations()) then raise exception 'FAIL: withdrawal'; end if;
end $$;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000061',true);
do $$
begin
 if public.maker_stars_solidarity_get_preferences()<>array['chant'] then raise exception 'FAIL: other user changed preferences'; end if;
end $$;
reset role;
set local role anon;
do $$
begin
 begin
 perform public.maker_stars_solidarity_recommendations();
 raise exception 'FAIL: anonymous access';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
