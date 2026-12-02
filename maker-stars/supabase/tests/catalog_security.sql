-- Synthetic fixtures only. Run after migrations 001–004 on disposable staging.
-- No actual media is uploaded or licensed by this test.
begin;
insert into auth.users(id) values ('a0000000-0000-4000-8000-000000000021');
insert into app.user_profiles(user_id,display_name) values ('a0000000-0000-4000-8000-000000000021','Catalog test');
insert into app.catalog_tracks(id,title,primary_artist,language_code,duration_ms,published) values
 ('b0000000-0000-4000-8000-000000000021','Fixture available','Synthetic artist','fr',120000,true),
 ('b0000000-0000-4000-8000-000000000022','Fixture expired','Synthetic artist','fr',120000,true),
 ('b0000000-0000-4000-8000-000000000023','Fixture unpublished','Synthetic artist','fr',120000,false),
 ('b0000000-0000-4000-8000-000000000024','Fixture without rights','Synthetic artist','fr',120000,true);
insert into app.track_rights(track_id,asset_kind,territory_code,valid_from,valid_until,grant_reference)
select t.id, k.kind::app.track_asset_kind, 'FR', now()-interval '2 days',
 case when t.id='b0000000-0000-4000-8000-000000000022'::uuid then now()-interval '1 day' else now()+interval '1 day' end,
 'SYNTHETIC TEST ONLY'
from app.catalog_tracks t
cross join (values ('composition'),('lyrics'),('backing_recording')) k(kind)
where t.id in ('b0000000-0000-4000-8000-000000000021','b0000000-0000-4000-8000-000000000022','b0000000-0000-4000-8000-000000000023');
insert into app.catalog_assets(track_id,asset_kind,object_key,content_type,size_bytes,checksum_sha256)
select t.id,k.kind::app.track_asset_kind, 'test/'||t.id||'/'||k.kind,k.mime,100,repeat('a',64)
from app.catalog_tracks t
cross join (values ('lyrics','text/vtt'),('backing_recording','audio/mp4')) k(kind,mime)
where t.id in ('b0000000-0000-4000-8000-000000000021','b0000000-0000-4000-8000-000000000022','b0000000-0000-4000-8000-000000000023','b0000000-0000-4000-8000-000000000024');
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000021',true);
select set_config('request.jwt.claims','{"sub":"a0000000-0000-4000-8000-000000000021","role":"authenticated"}',true);
do $$
begin
  if (select count(*) from public.maker_stars_search_catalog('Fixture')) <> 1 then
    raise exception 'FAIL: catalog rights/visibility filtering';
  end if;
  if not exists(select 1 from public.maker_stars_search_catalog('AVAILABLE')
    where track_id='b0000000-0000-4000-8000-000000000021' and not is_favorite) then
    raise exception 'FAIL: case-insensitive search';
  end if;
  perform public.maker_stars_set_favorite('b0000000-0000-4000-8000-000000000021',true);
  if not exists(select 1 from public.maker_stars_search_catalog('available') where is_favorite) then
    raise exception 'FAIL: favorite state';
  end if;
  if exists(select 1 from public.maker_stars_search_catalog('Fixture',30,'b0000000-0000-4000-8000-000000000021')) then
    raise exception 'FAIL: cursor not respected';
  end if;
  begin
    perform public.maker_stars_search_catalog('',101);
    raise exception 'FAIL: limit not validated';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform 1 from app.catalog_assets;
    raise exception 'FAIL: direct media metadata exposed';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
delete from app.track_rights where track_id='b0000000-0000-4000-8000-000000000021' and asset_kind='lyrics';
set local role authenticated;
do $$
begin
  if exists(select 1 from public.maker_stars_search_catalog('Fixture')) then
    raise exception 'FAIL: revoked rights not enforced';
  end if;
end $$;
reset role;
set local role anon;
do $$
begin
  begin
    perform public.maker_stars_search_catalog();
    raise exception 'FAIL: anonymous access';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
rollback;
