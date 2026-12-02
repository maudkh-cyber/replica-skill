-- Maker Stars: metadata-only catalog discovery, initial FR catalog.
-- Requires replica/schema.sql and library/profile migrations.
-- A grant row is not proof of legal authorization. Staff must verify
-- actual agreements before entering rights or publishing tracks.
begin;
create function public.maker_stars_search_catalog(
  p_query text default '',
  p_limit integer default 30,
  p_after_id uuid default null
)
returns table (
  track_id uuid,
  title text,
  artist text,
  language_code text,
  duration_ms integer,
  is_favorite boolean
)
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_query text := pg_catalog.lower(pg_catalog.btrim(p_query));
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if v_query is null or pg_catalog.char_length(v_query) > 100
    or p_limit is null or p_limit < 1 or p_limit > 100 then
    raise exception 'Invalid catalog query' using errcode = '22023';
  end if;
  return query
    select t.id, t.title, t.primary_artist, t.language_code, t.duration_ms,
      exists (
        select 1 from app.library_favorites f
        where f.user_id = v_user_id and f.track_id = t.id
      )
    from app.catalog_tracks t
    where t.published
      and (p_after_id is null or t.id > p_after_id)
      and (v_query = '' or
        pg_catalog.strpos(pg_catalog.lower(t.title), v_query) > 0 or
        pg_catalog.strpos(pg_catalog.lower(t.primary_artist), v_query) > 0)
      -- France is a provisional catalog scope, not a proof of user location.
      -- Only list tracks with current records for all required asset kinds.
      and not exists (
        select 1
        from (values ('composition'::app.track_asset_kind),
                     ('lyrics'::app.track_asset_kind),
                     ('backing_recording'::app.track_asset_kind)) k(kind)
        where not exists (
          select 1 from app.track_rights r
          where r.track_id = t.id and r.asset_kind = k.kind
            and r.territory_code = 'FR'
            and r.valid_from <= pg_catalog.now()
            and (r.valid_until is null or r.valid_until > pg_catalog.now())
        )
      )
      and exists (select 1 from app.catalog_assets a
                  where a.track_id=t.id and a.asset_kind='lyrics')
      and exists (select 1 from app.catalog_assets a
                  where a.track_id=t.id and a.asset_kind='backing_recording')
    order by t.id
    limit p_limit;
end;
$$;
revoke all on function public.maker_stars_search_catalog(text,integer,uuid)
  from public, anon, authenticated;
grant execute on function public.maker_stars_search_catalog(text,integer,uuid)
  to authenticated;
-- No playback URLs, storage keys or license references are exposed.
-- Streaming/recording/export MUST remain disabled until a server implements
-- actual territory and action-specific license checks and media access.
commit;
