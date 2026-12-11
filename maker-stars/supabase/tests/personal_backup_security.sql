-- Disposable database only. All fixtures rolled back.
begin;
insert into auth.users(id) values
 ('a0000000-0000-4000-8000-000000000001'),
 ('a0000000-0000-4000-8000-000000000002');
insert into app.user_profiles(user_id,display_name) values
 ('a0000000-0000-4000-8000-000000000001','Test A'),
 ('a0000000-0000-4000-8000-000000000002','Test B');
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
do $$
declare
  d text := '1797000000000-' || repeat('a',32);
  h text := repeat('b',64);
begin
  if public.maker_stars_reserve_backup(d,'wav',52428800,h) <> 'pending'
    or public.maker_stars_reserve_backup(d,'wav',52428800,h) <> 'pending' then
    raise exception 'FAIL: reservation status';
  end if;
  if (select count(*) from app.personal_backup_manifest) <> 1 then
    raise exception 'FAIL: duplicate reservation';
  end if;
  begin
    perform public.maker_stars_reserve_backup(d,'wav',52428800,repeat('c',64));
    raise exception 'FAIL: original overwritten';
  exception when invalid_parameter_value then null;
  end;
  begin
    update app.personal_backup_manifest set verified_at=now();
    raise exception 'FAIL: client can mark backup verified';
  exception when insufficient_privilege then null;
  end;
  for i in 1..4 loop
    perform public.maker_stars_reserve_backup('1797000000000-'||lpad(i::text,32,'0'),'m4a',52428800,h);
  end loop;
  begin
    perform public.maker_stars_reserve_backup('1797000000000-'||repeat('d',32),'wav',1,h);
    raise exception 'FAIL: quota exceeded';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.maker_stars_reserve_backup('../other','wav',1,h);
    raise exception 'FAIL: path accepted';
  exception when invalid_parameter_value then null;
  end;
end $$;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000002',true);
do $$
begin
  if exists(select 1 from app.personal_backup_manifest) then
    raise exception 'FAIL: B sees A manifest';
  end if;
  perform public.maker_stars_reserve_backup('1797000000000-'||repeat('a',32),'wav',1,repeat('c',64));
  if (select count(*) from app.personal_backup_manifest) <> 1 then
    raise exception 'FAIL: account isolation';
  end if;
end $$;
reset role;
set local role anon;
do $$
begin
  begin
    perform public.maker_stars_reserve_backup('1797000000000-'||repeat('a',32),'wav',1,repeat('c',64));
    raise exception 'FAIL: anonymous reservation';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
rollback;
