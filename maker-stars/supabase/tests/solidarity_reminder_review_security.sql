-- Synthetic accounts and workshops only. No outbound delivery exists.
begin;
insert into auth.users(id) values ('a0000000-0000-4000-8000-000000000081'),('a0000000-0000-4000-8000-000000000082');
insert into app.user_profiles(user_id,display_name) values ('a0000000-0000-4000-8000-000000000081','Test member'),('a0000000-0000-4000-8000-000000000082','Test reviewer');
insert into app.solidarity_reviewers(user_id,active) values ('a0000000-0000-4000-8000-000000000082',true);
insert into app.solidarity_partners(id,name,description,verified_at,published) values
 ('b0000000-0000-4000-8000-000000000081','Synthetic partner','Fixture only',now(),true);
insert into app.solidarity_workshops(id,partner_id,title,description,category,format,starts_at,ends_at,capacity,published) values
 ('c0000000-0000-4000-8000-000000000081','b0000000-0000-4000-8000-000000000081','Synthetic chant','Fixture','chant','online',now()+interval '1 day',now()+interval '25 hours',3,true),
 ('c0000000-0000-4000-8000-000000000082','b0000000-0000-4000-8000-000000000081','Synthetic partage','Fixture','partage','online',now()+interval '1 day',now()+interval '25 hours',3,true);
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000081',true);
select public.maker_stars_solidarity_register('c0000000-0000-4000-8000-000000000081',true);
select public.maker_stars_solidarity_register('c0000000-0000-4000-8000-000000000082',true);
do $$
begin
 begin
 perform public.maker_stars_solidarity_review_history();
 raise exception 'FAIL: ordinary member viewed queue';
 exception when insufficient_privilege then null; end;
 begin
 perform public.maker_stars_propose_solidarity_reminder('a0000000-0000-4000-8000-000000000081','c0000000-0000-4000-8000-000000000081','email');
 raise exception 'FAIL: ordinary member proposed reminder';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
set local role service_role;
do $$
begin
 if public.maker_stars_propose_solidarity_reminder('a0000000-0000-4000-8000-000000000081','c0000000-0000-4000-8000-000000000081','email') is not null then
 raise exception 'FAIL: missing consent'; end if;
end $$;
reset role;
set local role authenticated;
select public.maker_stars_solidarity_set_reminder_choice('email',true);
reset role;
set local role service_role;
do $$
declare a uuid; b uuid;
begin
 a:=public.maker_stars_propose_solidarity_reminder('a0000000-0000-4000-8000-000000000081','c0000000-0000-4000-8000-000000000081','email');
 b:=public.maker_stars_propose_solidarity_reminder('a0000000-0000-4000-8000-000000000081','c0000000-0000-4000-8000-000000000081','email');
 if a is null or a is distinct from b then raise exception 'FAIL: proposal idempotency'; end if;
 if public.maker_stars_propose_solidarity_reminder('a0000000-0000-4000-8000-000000000081','c0000000-0000-4000-8000-000000000082','email') is null then raise exception 'FAIL: second proposal'; end if;
 if public.maker_stars_propose_solidarity_reminder('a0000000-0000-4000-8000-000000000081','c0000000-0000-4000-8000-000000000081','sms') is not null then raise exception 'FAIL: independent channel'; end if;
end $$;
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000082',true);
do $$
declare a uuid;
begin
 select review_id into a from public.maker_stars_solidarity_review_history() where state='pending' order by review_id limit 1;
 if a is null or public.maker_stars_decide_solidarity_reminder(a,true)<>'approved' then raise exception 'FAIL: human approval'; end if;
 if public.maker_stars_decide_solidarity_reminder(a,false)<>'approved' then raise exception 'FAIL: terminal decision mutated'; end if;
end $$;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000081',true);
select public.maker_stars_solidarity_set_reminder_choice('email',false);
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000082',true);
do $$
declare a uuid;
begin
 select review_id into a from public.maker_stars_solidarity_review_history() where state='pending';
 if a is null or public.maker_stars_decide_solidarity_reminder(a,true)<>'invalidated' then raise exception 'FAIL: withdrawn consent ignored'; end if;
 if (select count(*) from public.maker_stars_solidarity_review_history() where state='invalidated' and reason_code='no_longer_eligible')<>1 then raise exception 'FAIL: review audit'; end if;
end $$;
reset role;
rollback;
