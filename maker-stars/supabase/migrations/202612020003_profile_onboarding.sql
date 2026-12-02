-- Maker Stars: authenticated profile onboarding.
-- Requires replica/schema.sql. Apply only to a validated staging database.
begin;

-- Keep RLS and the existing owner-only SELECT policy. Centralize name
-- writes in a narrowly scoped RPC, rather than exposing table mutations.
revoke insert (user_id, display_name), update (display_name)
  on app.user_profiles from authenticated;
revoke insert, update on app.user_profiles from public, anon, authenticated;

create function public.maker_stars_get_profile()
returns text
language sql stable security invoker
set search_path = ''
as $$
  select p.display_name from app.user_profiles p
  where p.user_id = (select auth.uid())
$$;

create function public.maker_stars_save_profile(p_display_name text)
returns text
language plpgsql security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_name text;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  v_name := pg_catalog.btrim(p_display_name);
  if v_name is null or pg_catalog.char_length(v_name) not between 1 and 80
    or v_name !~ '[^[:space:]]' or v_name ~ '[[:cntrl:]]' then
    raise exception 'Invalid display name' using errcode = '22023';
  end if;
  insert into app.user_profiles(user_id, display_name)
    values (v_user_id, v_name)
    on conflict (user_id) do update
      set display_name = excluded.display_name;
  return v_name;
end;
$$;

revoke all on function public.maker_stars_get_profile()
  from public, anon, authenticated;
revoke all on function public.maker_stars_save_profile(text)
  from public, anon, authenticated;
grant execute on function public.maker_stars_get_profile() to authenticated;
grant execute on function public.maker_stars_save_profile(text) to authenticated;
commit;
