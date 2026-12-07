-- Synthetic accounts; no actual contacts or outbound messaging.
begin;
insert into auth.users(id) values ('a0000000-0000-4000-8000-000000000071'),('a0000000-0000-4000-8000-000000000072');
insert into app.user_profiles(user_id,display_name) values ('a0000000-0000-4000-8000-000000000071','Test A'),('a0000000-0000-4000-8000-000000000072','Test B');
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000071',true);
do $$
begin
 if exists(select 1 from public.maker_stars_solidarity_reminder_choices()) then raise exception 'FAIL: enabled by default'; end if;
 perform public.maker_stars_solidarity_set_preferences(array['chant']);
 if exists(select 1 from public.maker_stars_solidarity_reminder_choices()) then raise exception 'FAIL: preferences implied reminder consent'; end if;
 if not public.maker_stars_solidarity_set_reminder_choice('email',true) then raise exception 'FAIL: explicit email consent'; end if;
 perform public.maker_stars_solidarity_set_reminder_choice('email',true);
 if (select count(*) from public.maker_stars_solidarity_reminder_choices())<>1 or
 exists(select 1 from public.maker_stars_solidarity_reminder_choices() where channel='sms') then raise exception 'FAIL: consent channel isolation'; end if;
 begin
   perform public.maker_stars_solidarity_set_reminder_choice('invalid',true);
   raise exception 'FAIL: invalid channel accepted';
 exception when invalid_parameter_value then null; end;
 begin
   perform 1 from app.solidarity_reminder_consents;
   raise exception 'FAIL: direct read';
 exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000072',true);
do $$
begin
 if exists(select 1 from public.maker_stars_solidarity_reminder_choices()) then raise exception 'FAIL: cross-user access'; end if;
 perform public.maker_stars_solidarity_set_reminder_choice('email',false);
end $$;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000071',true);
do $$
begin
 if not exists(select 1 from public.maker_stars_solidarity_reminder_choices() where channel='email') then raise exception 'FAIL: other user revoked consent'; end if;
 perform public.maker_stars_solidarity_set_reminder_choice('sms',true);
 if public.maker_stars_solidarity_set_reminder_choice('email',false) then raise exception 'FAIL: withdrawal'; end if;
 if (select count(*) from public.maker_stars_solidarity_reminder_choices())<>1 or
 not exists(select 1 from public.maker_stars_solidarity_reminder_choices() where channel='sms') then raise exception 'FAIL: selective withdrawal'; end if;
 perform public.maker_stars_solidarity_set_reminder_choice('sms',false);
 if exists(select 1 from public.maker_stars_solidarity_reminder_choices()) then raise exception 'FAIL: complete withdrawal'; end if;
end $$;
reset role;
set local role anon;
do $$
begin
 begin
 perform public.maker_stars_solidarity_reminder_choices();
 raise exception 'FAIL: anonymous access';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
