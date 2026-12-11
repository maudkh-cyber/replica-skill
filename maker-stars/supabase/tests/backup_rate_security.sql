-- BACKUP-09: disposable DB only. Fixtures rolled back.
begin;
insert into auth.users(id) values
 ('a0000000-0000-4000-8000-000000000001'),
 ('a0000000-0000-4000-8000-000000000002');
insert into app.user_profiles(user_id,display_name) values
 ('a0000000-0000-4000-8000-000000000001','Test A'),
 ('a0000000-0000-4000-8000-000000000002','Test B');
insert into app.personal_backup_manifest(user_id,draft_id,file_format,size_bytes,sha256,created_at,verified_at)
values
 ('a0000000-0000-4000-8000-000000000001','1797000000000-'||repeat('a',32),'wav',1,repeat('b',64),now()-interval '8 days',null),
 ('a0000000-0000-4000-8000-000000000001','1797000000001-'||repeat('a',32),'wav',1,repeat('b',64),now()-interval '8 days',now()),
 ('a0000000-0000-4000-8000-000000000002','1797000000002-'||repeat('a',32),'wav',1,repeat('b',64),now(),null);
set local role service_role;
do $$
begin
  for i in 1..12 loop
    if not public.maker_stars_take_backup_slot('a0000000-0000-4000-8000-000000000001') then
      raise exception 'FAIL: allowed slot rejected';
    end if;
  end loop;
  if public.maker_stars_take_backup_slot('a0000000-0000-4000-8000-000000000001') then
    raise exception 'FAIL: rate limit bypassed';
  end if;
  if not public.maker_stars_take_backup_slot('a0000000-0000-4000-8000-000000000002') then
    raise exception 'FAIL: another account blocked';
  end if;
  if (select count(*) from public.maker_stars_list_stale_backup_candidates()) <> 1 then
    raise exception 'FAIL: maintenance inventory incorrect';
  end if;
end $$;
reset role;
update app.personal_backup_rate set window_start=now()-interval '2 minutes';
set local role service_role;
do $$
begin
  if not public.maker_stars_take_backup_slot('a0000000-0000-4000-8000-000000000001') then
    raise exception 'FAIL: rate window did not reset';
  end if;
end $$;
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
do $$
begin
  begin
    perform public.maker_stars_take_backup_slot(auth.uid());
    raise exception 'FAIL: client can consume rate slots';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.maker_stars_list_stale_backup_candidates();
    raise exception 'FAIL: client can list maintenance inventory';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
rollback;
