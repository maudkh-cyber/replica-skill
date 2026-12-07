-- Disposable fixtures only; no real organisations or participant data.
begin;
insert into auth.users(id) values ('a0000000-0000-4000-8000-000000000051'),('a0000000-0000-4000-8000-000000000052');
insert into app.user_profiles(user_id,display_name) values ('a0000000-0000-4000-8000-000000000051','Test A'),('a0000000-0000-4000-8000-000000000052','Test B');
insert into app.solidarity_partners(id,name,description,verified_at,published) values
 ('b0000000-0000-4000-8000-000000000051','Synthetic verified','Fixture only',now(),true),
 ('b0000000-0000-4000-8000-000000000052','Synthetic hidden','Fixture only',null,false);
insert into app.solidarity_workshops(id,partner_id,title,description,category,format,starts_at,ends_at,capacity,published) values
 ('c0000000-0000-4000-8000-000000000051','b0000000-0000-4000-8000-000000000051','Synthetic song','Fixture','chant','online',now()+interval '1 day',now()+interval '2 days',1,true),
 ('c0000000-0000-4000-8000-000000000052','b0000000-0000-4000-8000-000000000052','Hidden workshop','Fixture','chant','online',now()+interval '1 day',now()+interval '2 days',1,true),
 ('c0000000-0000-4000-8000-000000000053','b0000000-0000-4000-8000-000000000051','Past workshop','Fixture','chant','online',now()-interval '2 days',now()-interval '1 day',1,true);
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000051',true);
do $$
begin
 if (select count(*) from public.maker_stars_solidarity_partners())<>1 or
    (select count(*) from public.maker_stars_solidarity_workshops())<>1 then raise exception 'FAIL: visibility'; end if;
 if not public.maker_stars_solidarity_register('c0000000-0000-4000-8000-000000000051',true) then raise exception 'FAIL: enrolment'; end if;
 perform public.maker_stars_solidarity_register('c0000000-0000-4000-8000-000000000051',true);
 if not exists(select 1 from public.maker_stars_solidarity_workshops() where registered and remaining=0) then raise exception 'FAIL: remaining capacity'; end if;
 if (select count(*) from public.maker_stars_solidarity_my_registrations())<>1 then raise exception 'FAIL: duplicate'; end if;
 begin
   perform 1 from app.solidarity_registrations;
   raise exception 'FAIL: direct read';
 exception when insufficient_privilege then null; end;
 begin
   perform public.maker_stars_solidarity_register('c0000000-0000-4000-8000-000000000052',true);
   raise exception 'FAIL: hidden partner';
 exception when invalid_parameter_value then null; end;
 begin
   perform public.maker_stars_solidarity_register('c0000000-0000-4000-8000-000000000053',true);
   raise exception 'FAIL: past event';
 exception when invalid_parameter_value then null; end;
end $$;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000052',true);
do $$
begin
 if exists(select 1 from public.maker_stars_solidarity_my_registrations()) or
 exists(select 1 from public.maker_stars_solidarity_workshops() where registered) then raise exception 'FAIL: cross-user visibility'; end if;
 perform public.maker_stars_solidarity_register('c0000000-0000-4000-8000-000000000051',false);
 begin
   perform public.maker_stars_solidarity_register('c0000000-0000-4000-8000-000000000051',true);
   raise exception 'FAIL: capacity exceeded or other user removed';
 exception when invalid_parameter_value then null; end;
end $$;
reset role;
update app.solidarity_partners set published=false where id='b0000000-0000-4000-8000-000000000051';
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000051',true);
do $$
begin
 if not exists(select 1 from public.maker_stars_solidarity_my_registrations() where title is null and not available) then raise exception 'FAIL: hidden event'; end if;
 if public.maker_stars_solidarity_register('c0000000-0000-4000-8000-000000000051',false) then raise exception 'FAIL: cancellation'; end if;
 if exists(select 1 from public.maker_stars_solidarity_my_registrations()) then raise exception 'FAIL: cancellation not applied'; end if;
end $$;
reset role;
set local role anon;
do $$
begin
 begin
 perform public.maker_stars_solidarity_workshops();
 raise exception 'FAIL: anonymous access';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
