-- BACKUP-06: restore catalogue, only verified original recordings.
begin;
create function public.maker_stars_list_verified_backups(
  p_after_draft_id text default null,
  p_limit integer default 30
) returns table(draft_id text,file_format text,size_bytes bigint,sha256 text,
  created_at timestamptz,verified_at timestamptz)
language plpgsql stable security definer set search_path=''
as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then
    raise exception 'Authentication required' using errcode='42501';
  end if;
  if p_limit is null or p_limit not between 1 and 100
    or (p_after_draft_id is not null and p_after_draft_id !~ '^[0-9]{13}-[a-f0-9]{32}$') then
    raise exception 'Invalid pagination' using errcode='22023';
  end if;
  return query select m.draft_id,m.file_format,m.size_bytes,m.sha256,m.created_at,m.verified_at
    from app.personal_backup_manifest m
    where m.user_id=v_user and m.verified_at is not null
      and (p_after_draft_id is null or m.draft_id > p_after_draft_id)
    order by m.draft_id limit p_limit;
end;
$$;
revoke all on function public.maker_stars_list_verified_backups(text,integer)
  from public,anon,authenticated;
grant execute on function public.maker_stars_list_verified_backups(text,integer)
  to authenticated;
commit;
