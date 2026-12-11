-- Supabase Storage only: apply in staging after the numbered SQL migrations.
-- Deliberately separate from the vanilla PostgreSQL CI migrations.
-- No client upload yet: actual byte quota enforcement and retry cleanup
-- must be implemented before enabling upload.
begin;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('maker-stars-voice-backups','maker-stars-voice-backups',false,52428800,
  array['audio/wav','audio/x-wav','audio/mp4','audio/m4a','audio/x-m4a'])
on conflict (id) do update set public=false,file_size_limit=52428800,
  allowed_mime_types=excluded.allowed_mime_types;

-- The restrictive policy also prevents another permissive read policy
-- from granting access to unverified files in this dedicated bucket.
create policy ms_backup_verified_read_guard on storage.objects
  as restrictive for select to authenticated
  using (bucket_id <> 'maker-stars-voice-backups' or exists (
    select 1 from app.personal_backup_manifest m
    where m.user_id=auth.uid() and m.verified_at is not null
      and storage.objects.name=m.user_id::text||'/'||m.draft_id||'.'||m.file_format
  ));
create policy ms_backup_verified_read on storage.objects
  for select to authenticated
  using (bucket_id='maker-stars-voice-backups' and exists (
    select 1 from app.personal_backup_manifest m
    where m.user_id=auth.uid() and m.verified_at is not null
      and storage.objects.name=m.user_id::text||'/'||m.draft_id||'.'||m.file_format
  ));
create policy ms_backup_anonymous_guard on storage.objects
  as restrictive for all to anon
  using (bucket_id <> 'maker-stars-voice-backups')
  with check (bucket_id <> 'maker-stars-voice-backups');
create policy ms_backup_no_client_insert on storage.objects
  as restrictive for insert to authenticated
  with check (bucket_id <> 'maker-stars-voice-backups');
create policy ms_backup_no_client_update on storage.objects
  as restrictive for update to authenticated
  using (bucket_id <> 'maker-stars-voice-backups')
  with check (bucket_id <> 'maker-stars-voice-backups');
create policy ms_backup_no_client_delete on storage.objects
  as restrictive for delete to authenticated
  using (bucket_id <> 'maker-stars-voice-backups');
commit;
