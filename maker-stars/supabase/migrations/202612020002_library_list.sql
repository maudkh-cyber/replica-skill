-- Maker Stars — read API for a private library.
-- Requires replica/schema.sql and migration 202612020001.
begin;
create function public.maker_stars_list_favorites(
  p_limit integer default 30,
  p_before_created_at timestamptz default null,
  p_before_track_id uuid default null
)
returns table (
  track_id uuid,
  title text,
  artist text,
  language_code text,
  duration_ms integer,
  saved_at timestamptz,
  catalog_published boolean
)
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 100
    or ((p_before_created_at is null) <> (p_before_track_id is null))
  then
    raise exception 'Invalid pagination' using errcode = '22023';
  end if;

  return query
    select f.track_id,
      case when t.published then t.title else null end,
      case when t.published then t.primary_artist else null end,
      case when t.published then t.language_code else null end,
      case when t.published then t.duration_ms else null end,
      f.created_at, t.published
    from app.library_favorites f
    join app.catalog_tracks t on t.id = f.track_id
    where f.user_id = v_user_id
      and (p_before_created_at is null or
        (f.created_at, f.track_id) < (p_before_created_at, p_before_track_id))
    order by f.created_at desc, f.track_id desc
    limit p_limit;
end;
$$;
revoke all on function public.maker_stars_list_favorites(integer,timestamptz,uuid)
  from public, anon, authenticated;
grant execute on function public.maker_stars_list_favorites(integer,timestamptz,uuid)
  to authenticated;
-- catalog_published is a metadata flag, NOT a media entitlement.
-- No asset paths, tokens, licenses or URLs are returned. The playback
-- API must separately enforce action-specific rights and territory.
commit;
