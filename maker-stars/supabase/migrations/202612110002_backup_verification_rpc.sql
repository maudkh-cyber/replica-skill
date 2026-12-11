-- BACKUP-05: RPC access without exposing the app schema in PostgREST.
begin;
create function public.maker_stars_backup_details(p_draft_id text)
returns table(file_format text,size_bytes bigint,sha256 text,verified_at timestamptz)
language sql stable security definer set search_path=''
as $$
  select m.file_format,m.size_bytes,m.sha256,m.verified_at
  from app.personal_backup_manifest m
  where m.user_id=auth.uid() and m.draft_id=p_draft_id;
$$;
revoke all on function public.maker_stars_backup_details(text) from public,anon,authenticated;
grant execute on function public.maker_stars_backup_details(text) to authenticated;

-- Called exclusively by the trusted verifier after reading the actual bytes.
create function public.maker_stars_confirm_backup(
  p_user_id uuid,p_draft_id text,p_size_bytes bigint,p_sha256 text
) returns boolean
language plpgsql security definer set search_path=''
as $$
begin
  update app.personal_backup_manifest
    set verified_at=coalesce(verified_at,pg_catalog.now())
    where user_id=p_user_id and draft_id=p_draft_id
      and size_bytes=p_size_bytes and sha256=p_sha256;
  return found;
end;
$$;
revoke all on function public.maker_stars_confirm_backup(uuid,text,bigint,text)
  from public,anon,authenticated;
grant execute on function public.maker_stars_confirm_backup(uuid,text,bigint,text)
  to service_role;
commit;
