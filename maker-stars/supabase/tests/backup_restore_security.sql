-- Run only against disposable DB after BACKUP-04/05/06 migrations.
begin;
insert into auth.users(id) values
 ('a0000000-0000-4000-8000-000000000001'),
 ('a0000000-0000-4000-8000-000000000002');
insert into app.user_profiles(user_id,display_name) values
 ('a0000000-0000-4000-8000-000000000001','Test A'),
 ('a0000000-0000-4000-8000-000000000002','Test B');
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
select public.maker_stars_reserve_backup('1797000000000-'||repeat('a',32),'wav',123,repeat('b',64));
select public.maker_stars_reserve_backup('1797000000001-'||repeat('a',32),'m4a',456,repeat('c',64));
do $$
begin
  if exists(select 1 from public.maker_stars_list_verified_backups()) then
    raise exception 'FAIL: pending backup exposed';
  end if;
  begin
    perform public.maker_stars_confirm_backup(auth.uid(),'1797000000000-'||repeat('a',32),123,repeat('b',64));
    raise exception 'FAIL: client confirmed backup';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
set local role service_role;
do $$
begin
  if public.maker_stars_confirm_backup('a0000000-0000-4000-8000-000000000001',
    '1797000000000-'||repeat('a',32),123,repeat('d',64)) then
    raise exception 'FAIL: incorrect hash accepted';
  end if;
  if public.maker_stars_confirm_backup('a0000000-0000-4000-8000-000000000001',
    '1797000000000-'||repeat('a',32),124,repeat('b',64)) then
    raise exception 'FAIL: incorrect size accepted';
  end if;
  if not public.maker_stars_confirm_backup('a0000000-0000-4000-8000-000000000001',
    '1797000000000-'||repeat('a',32),123,repeat('b',64)) then
    raise exception 'FAIL: correct verification rejected';
  end if;
end $$;
reset role;
set local role authenticated;
do $$
begin
  if (select count(*) from public.maker_stars_list_verified_backups()) <> 1 then
    raise exception 'FAIL: verified list incorrect';
  end if;
  if exists(select 1 from public.maker_stars_list_verified_backups('1797000000000-'||repeat('a',32),1)) then
    raise exception 'FAIL: cursor or pending filter incorrect';
  end if;
  begin
    perform public.maker_stars_list_verified_backups(null,101);
    raise exception 'FAIL: invalid page size';
  exception when invalid_parameter_value then null;
  end;
end $$;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000002',true);
do $$
begin
  if exists(select 1 from public.maker_stars_list_verified_backups())
    or exists(select 1 from public.maker_stars_backup_details('1797000000000-'||repeat('a',32))) then
    raise exception 'FAIL: another member sees backup';
  end if;
end $$;
reset role;
set local role anon;
do $$
begin
  begin
    perform public.maker_stars_list_verified_backups();
    raise exception 'FAIL: anonymous list';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
rollback;
