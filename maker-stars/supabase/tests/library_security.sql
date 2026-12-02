-- Run ONLY against a disposable local/staging Supabase DB with both library
-- migrations installed. All fixtures are rolled back; never run on production.
begin;
insert into auth.users (id) values
 ('a0000000-0000-4000-8000-000000000001'),
 ('a0000000-0000-4000-8000-000000000002');
insert into app.user_profiles (user_id,display_name) values
 ('a0000000-0000-4000-8000-000000000001','Test A'),
 ('a0000000-0000-4000-8000-000000000002','Test B');
insert into app.catalog_tracks (id,title,primary_artist,language_code,duration_ms,published) values
 ('b0000000-0000-4000-8000-000000000001','Original test A','Synthetic','fr',120000,true),
 ('b0000000-0000-4000-8000-000000000002','Original test B','Synthetic','fr',120000,true),
 ('b0000000-0000-4000-8000-000000000003','Hidden test','Synthetic','fr',120000,false);
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
do $$
begin
  perform public.maker_stars_set_favorite('b0000000-0000-4000-8000-000000000001',true);
  perform public.maker_stars_set_favorite('b0000000-0000-4000-8000-000000000001',true);
  if (select count(*) from public.maker_stars_list_favorites()) <> 1 then
    raise exception 'FAIL: duplicate favorite';
  end if;
  begin
    perform public.maker_stars_set_favorite('b0000000-0000-4000-8000-000000000003',true);
    raise exception 'FAIL: unpublished track accepted';
  exception when invalid_parameter_value then null;
  end;
  begin
    insert into app.library_favorites(user_id,track_id) values
      ('a0000000-0000-4000-8000-000000000002','b0000000-0000-4000-8000-000000000001');
    raise exception 'FAIL: direct write accepted';
  exception when insufficient_privilege then null;
  end;
end $$;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
do $$
begin
  if exists(select 1 from public.maker_stars_list_favorites()) or
     exists(select 1 from app.library_favorites) then
    raise exception 'FAIL: member B can see member A favorites';
  end if;
  perform public.maker_stars_set_favorite('b0000000-0000-4000-8000-000000000002',true);
  perform public.maker_stars_set_favorite('b0000000-0000-4000-8000-000000000001',false);
  if (select count(*) from public.maker_stars_list_favorites()) <> 1 then
    raise exception 'FAIL: unexpected B favorites';
  end if;
end $$;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
do $$
begin
  if (select count(*) from public.maker_stars_list_favorites()) <> 1 then
    raise exception 'FAIL: B removed A favorite';
  end if;
  perform public.maker_stars_set_favorite('b0000000-0000-4000-8000-000000000002',true);
  if (select count(*) from public.maker_stars_list_favorites(1)) <> 1 then
    raise exception 'FAIL: page limit';
  end if;
  if (select count(*) from public.maker_stars_list_favorites(1,
    (select saved_at from public.maker_stars_list_favorites(1)),
    (select track_id from public.maker_stars_list_favorites(1)))) <> 1 then
    raise exception 'FAIL: keyset pagination';
  end if;
end $$;
reset role;
update app.catalog_tracks set published=false
 where id='b0000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$
begin
  if not exists(select 1 from public.maker_stars_list_favorites() f
    where f.track_id='b0000000-0000-4000-8000-000000000001'
      and not f.catalog_published and f.title is null and f.artist is null
      and f.language_code is null and f.duration_ms is null) then
    raise exception 'FAIL: withdrawn metadata exposed or favorite lost';
  end if;
  perform public.maker_stars_set_favorite('b0000000-0000-4000-8000-000000000001',false);
  if (select count(*) from public.maker_stars_list_favorites()) <> 1 then
    raise exception 'FAIL: owner cannot remove withdrawn favorite';
  end if;
end $$;
reset role;
set local role anon;
do $$
begin
  begin
    perform public.maker_stars_list_favorites();
    raise exception 'FAIL: anonymous list allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.maker_stars_set_favorite('b0000000-0000-4000-8000-000000000002',true);
    raise exception 'FAIL: anonymous write allowed';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
rollback;
