-- Test dashboard access, filtering, cursor and redaction using synthetic data.
begin;
insert into auth.users(id) values ('a0000000-0000-4000-8000-000000000091'),('a0000000-0000-4000-8000-000000000092');
insert into app.user_profiles(user_id,display_name) values ('a0000000-0000-4000-8000-000000000091','Member test'),('a0000000-0000-4000-8000-000000000092','Reviewer test');
insert into app.solidarity_reviewers(user_id,active) values ('a0000000-0000-4000-8000-000000000092',true);
insert into app.solidarity_partners(id,name,description,verified_at,published) values
 ('b0000000-0000-4000-8000-000000000091','Synthetic partner','Fixture only',now(),true);
insert into app.solidarity_workshops(id,partner_id,title,description,category,format,starts_at,ends_at,capacity,published) values
 ('c0000000-0000-4000-8000-000000000091','b0000000-0000-4000-8000-000000000091','Synthetic workshop','Fixture','chant','online',now()+interval '1 day',now()+interval '25 hours',3,true);
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000091',true);
select public.maker_stars_solidarity_register('c0000000-0000-4000-8000-000000000091',true);
select public.maker_stars_solidarity_set_reminder_choice('email',true);
select public.maker_stars_solidarity_set_reminder_choice('sms',true);
do $$
begin
 if public.maker_stars_solidarity_is_reviewer() then raise exception 'FAIL: member classified as reviewer'; end if;
 begin
   perform public.maker_stars_solidarity_review_dashboard();
   raise exception 'FAIL: member dashboard access';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
set local role service_role;
select public.maker_stars_propose_solidarity_reminder('a0000000-0000-4000-8000-000000000091','c0000000-0000-4000-8000-000000000091','email');
select public.maker_stars_propose_solidarity_reminder('a0000000-0000-4000-8000-000000000091','c0000000-0000-4000-8000-000000000091','sms');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000092',true);
do $$
declare first_row record; second_row record;
begin
 if not public.maker_stars_solidarity_is_reviewer() then raise exception 'FAIL: reviewer access'; end if;
 if (select count(*) from public.maker_stars_solidarity_review_dashboard())<>2 then raise exception 'FAIL: dashboard count'; end if;
 if (select count(*) from public.maker_stars_solidarity_review_dashboard(p_channel=>'email',p_state=>'pending'))<>1 then raise exception 'FAIL: filters'; end if;
 if exists(select 1 from public.maker_stars_solidarity_review_dashboard(p_from=>now()+interval '1 day')) then raise exception 'FAIL: date filter'; end if;
 select * into first_row from public.maker_stars_solidarity_review_dashboard(p_limit=>1);
 select * into second_row from public.maker_stars_solidarity_review_dashboard(p_limit=>1,p_cursor_time=>first_row.created_at,p_cursor_id=>first_row.review_id);
 if first_row.review_id is null or second_row.review_id is null or first_row.review_id=second_row.review_id then raise exception 'FAIL: pagination'; end if;
 if not first_row.eligible then raise exception 'FAIL: eligible draft'; end if;
 begin
   perform public.maker_stars_solidarity_review_dashboard(p_limit=>101);
   raise exception 'FAIL: unbounded limit';
 exception when invalid_parameter_value then null; end;
 perform public.maker_stars_decide_solidarity_reminder(first_row.review_id,false);
 if (select count(*) from public.maker_stars_solidarity_review_dashboard(p_state=>'rejected'))<>1 then raise exception 'FAIL: decision filter'; end if;
end $$;
reset role;
update app.solidarity_partners set published=false where id='b0000000-0000-4000-8000-000000000091';
set local role authenticated;
do $$
begin
 if exists(select 1 from public.maker_stars_solidarity_review_dashboard() where workshop_title is not null or starts_at is not null or eligible) then raise exception 'FAIL: hidden workshop data'; end if;
end $$;
reset role;
update app.solidarity_reviewers set active=false where user_id='a0000000-0000-4000-8000-000000000092';
set local role authenticated;
do $$
begin
 if public.maker_stars_solidarity_is_reviewer() then raise exception 'FAIL: revoked role'; end if;
 begin
 perform public.maker_stars_solidarity_review_dashboard();
 raise exception 'FAIL: revoked access';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
