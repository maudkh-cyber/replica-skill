-- Maker Stars — bibliothèque personnelle, étape 1.
-- Prérequis : replica/schema.sql installé et validé sur Supabase.
-- À appliquer en préproduction seulement après vérification du schéma.
begin;

create table app.library_favorites (
  user_id uuid not null references app.user_profiles(user_id) on delete cascade,
  track_id uuid not null references app.catalog_tracks(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, track_id)
);

create index library_favorites_recent_idx
  on app.library_favorites (user_id, created_at desc, track_id);

alter table app.library_favorites enable row level security;

create policy library_favorites_owner_read on app.library_favorites
  for select to authenticated
  using (user_id = (select auth.uid()));

revoke all on app.library_favorites from public, anon, authenticated;
grant select on app.library_favorites to authenticated;
grant all on app.library_favorites to service_role;

-- Le client indique l'état souhaité, jamais l'identité du propriétaire.
-- Un favori n'accorde aucun droit de lecture, de chant ou de publication.
-- Le catalogue serveur doit revérifier les licences pour chaque action.
create function public.maker_stars_set_favorite(
  p_track_id uuid,
  p_is_favorite boolean
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if p_track_id is null or p_is_favorite is null then
    raise exception 'Invalid favorite request' using errcode = '22023';
  end if;

  if not p_is_favorite then
    delete from app.library_favorites
      where user_id = v_user_id and track_id = p_track_id;
    return false;
  end if;

  if not exists (
    select 1 from app.user_profiles where user_id = v_user_id
  ) then
    raise exception 'Profile required' using errcode = '42501';
  end if;

  -- Un titre retiré ne peut plus être ajouté. Aucun renseignement sur
  -- l'existence des titres non publiés n'est communiqué.
  if not exists (
    select 1 from app.catalog_tracks where id = p_track_id and published
  ) then
    raise exception 'Track unavailable' using errcode = '22023';
  end if;

  insert into app.library_favorites (user_id, track_id)
    values (v_user_id, p_track_id)
    on conflict (user_id, track_id) do nothing;
  return true;
end;
$$;

revoke all on function public.maker_stars_set_favorite(uuid, boolean)
  from public, anon, authenticated;
grant execute on function public.maker_stars_set_favorite(uuid, boolean)
  to authenticated;

-- Révocation de droits musicaux : elle doit bloquer l'accès aux médias,
-- même lorsque le titre reste dans la liste des favoris.
commit;
