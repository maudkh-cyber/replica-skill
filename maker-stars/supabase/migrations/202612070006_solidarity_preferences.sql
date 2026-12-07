-- Recommendations are opt-in and based solely on explicitly selected activities.
-- No medical data, inferred interests, activity tracking or communications consent.
begin;
create table app.solidarity_preferences (
 user_id uuid primary key references app.user_profiles(user_id) on delete cascade,
 categories text[] not null check (
   cardinality(categories) between 1 and 4
   and array_position(categories,null) is null
   and categories <@ array['chant','creation_musicale','partage','webinaire']::text[]
 ),
 consented_at timestamptz not null default now()
);
alter table app.solidarity_preferences enable row level security;
revoke all on app.solidarity_preferences from public,anon,authenticated;
grant all on app.solidarity_preferences to service_role;
create function public.maker_stars_solidarity_set_preferences(p_categories text[])
returns text[] language plpgsql security definer set search_path=''
as $$
declare
 v_user uuid:=auth.uid();
 v_categories text[];
begin
 if v_user is null then raise insufficient_privilege using message='Authentication required'; end if;
 if not exists(select 1 from app.user_profiles where user_id=v_user) then
   raise insufficient_privilege using message='Profile required';
 end if;
 if p_categories is null then raise invalid_parameter_value using message='Explicit selection required'; end if;
 if cardinality(p_categories)=0 then
   delete from app.solidarity_preferences where user_id=v_user;
   return array[]::text[];
 end if;
 if array_ndims(p_categories)<>1 or cardinality(p_categories)>4
    or array_position(p_categories,null) is not null
    or not (p_categories <@ array['chant','creation_musicale','partage','webinaire']::text[]) then
   raise invalid_parameter_value using message='Invalid activity categories';
 end if;
 select array_agg(distinct category order by category) into v_categories from unnest(p_categories) as c(category);
 insert into app.solidarity_preferences(user_id,categories)
 values(v_user,v_categories)
 on conflict(user_id) do update set categories=excluded.categories,consented_at=now();
 return v_categories;
end;
$$;
create function public.maker_stars_solidarity_get_preferences()
returns text[] language sql stable security definer set search_path=''
as $$
 select coalesce((select p.categories from app.solidarity_preferences p where p.user_id=auth.uid()),array[]::text[]);
$$;
create function public.maker_stars_solidarity_recommendations()
returns table(workshop_id uuid,title text,description text,category text,format text,starts_at timestamptz,ends_at timestamptz,partner_name text,remaining integer,reason text)
language sql stable security definer set search_path=''
as $$
 select w.id,w.title,w.description,w.category,w.format,w.starts_at,w.ends_at,p.name,
 w.capacity-(select count(*)::integer from app.solidarity_registrations r where r.workshop_id=w.id),
 'Correspond à une activité que tu as choisie'::text
 from app.solidarity_preferences s
 join app.solidarity_workshops w on w.category=any(s.categories)
 join app.solidarity_partners p on p.id=w.partner_id
 where s.user_id=auth.uid() and w.published and p.published and p.verified_at is not null and w.starts_at>now()
 and not exists(select 1 from app.solidarity_registrations r where r.workshop_id=w.id and r.user_id=s.user_id)
 and (select count(*) from app.solidarity_registrations r where r.workshop_id=w.id)<w.capacity
 order by w.starts_at,w.id limit 30;
$$;
revoke all on function public.maker_stars_solidarity_set_preferences(text[]),public.maker_stars_solidarity_get_preferences(),public.maker_stars_solidarity_recommendations() from public,anon,authenticated;
grant execute on function public.maker_stars_solidarity_set_preferences(text[]),public.maker_stars_solidarity_get_preferences(),public.maker_stars_solidarity_recommendations() to authenticated;
commit;
