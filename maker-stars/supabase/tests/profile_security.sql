-- Execute on disposable staging only, after migrations 001–003.
-- Any failed assertion aborts. Use psql -v ON_ERROR_STOP=1.
begin;
insert into auth.users(id) values
 ('a0000000-0000-4000-8000-000000000011'),
 ('a0000000-0000-4000-8000-000000000012');
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000011',true);
select set_config('request.jwt.claims','{"sub":"a0000000-0000-4000-8000-000000000011","role":"authenticated"}',true);
do $$
begin
  if public.maker_stars_get_profile() is not null then
    raise exception 'FAIL: new account already has profile';
  end if;
  if public.maker_stars_save_profile('  Voix A  ') is distinct from 'Voix A' then
    raise exception 'FAIL: trim';
  end if;
  perform public.maker_stars_save_profile('Voix A');
  if (select count(*) from app.user_profiles) <> 1 then
    raise exception 'FAIL: duplicate profile';
  end if;
  begin
    perform public.maker_stars_save_profile('   ');
    raise exception 'FAIL: empty profile name allowed';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.maker_stars_save_profile(repeat('x',81));
    raise exception 'FAIL: long profile name allowed';
  exception when invalid_parameter_value then null;
  end;
  begin
    update app.user_profiles set display_name='Bypass';
    raise exception 'FAIL: direct profile update allowed';
  exception when insufficient_privilege then null;
  end;
end $$;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000012',true);
select set_config('request.jwt.claims','{"sub":"a0000000-0000-4000-8000-000000000012","role":"authenticated"}',true);
do $$
begin
  if public.maker_stars_get_profile() is not null or
     exists(select 1 from app.user_profiles) then
    raise exception 'FAIL: B sees A profile';
  end if;
  perform public.maker_stars_save_profile('Voix B');
  if public.maker_stars_get_profile() is distinct from 'Voix B' then
    raise exception 'FAIL: wrong B profile';
  end if;
end $$;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000011',true);
select set_config('request.jwt.claims','{"sub":"a0000000-0000-4000-8000-000000000011","role":"authenticated"}',true);
do $$
begin
  if public.maker_stars_get_profile() is distinct from 'Voix A' then
    raise exception 'FAIL: B changed A profile';
  end if;
end $$;
reset role;
set local role anon;
do $$
begin
  begin
    perform public.maker_stars_get_profile();
    raise exception 'FAIL: anonymous read allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.maker_stars_save_profile('Anonymous');
    raise exception 'FAIL: anonymous write allowed';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
rollback;
