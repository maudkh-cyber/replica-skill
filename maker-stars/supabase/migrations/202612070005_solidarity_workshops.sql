-- Maker Stars Solidaire: voluntary participation, no health information.
-- Only verified and published partners/events are exposed through authenticated RPCs.
begin;
create table app.solidarity_partners (
 id uuid primary key default gen_random_uuid(),
 name text not null check (char_length(btrim(name)) between 1 and 150),
 description text not null check (char_length(description) between 1 and 1000),
 website text check (website is null or (char_length(website)<=500 and website ~ '^https://[a-zA-Z0-9][a-zA-Z0-9.-]+(/[^[:space:]]*)?$')),
 verified_at timestamptz,
 published boolean not null default false,
 check (not published or verified_at is not null)
);
create table app.solidarity_workshops (
 id uuid primary key default gen_random_uuid(),
 partner_id uuid not null references app.solidarity_partners(id) on delete restrict,
 title text not null check (char_length(btrim(title)) between 1 and 160),
 description text not null check (char_length(description) between 1 and 1500),
 category text not null check (category in ('chant','creation_musicale','partage','webinaire')),
 format text not null check (format in ('online','in_person')),
 starts_at timestamptz not null,
 ends_at timestamptz not null check (ends_at>starts_at),
 capacity integer not null check (capacity between 1 and 500),
 published boolean not null default false
);
create index solidarity_workshops_upcoming on app.solidarity_workshops(starts_at,id) where published;
create table app.solidarity_registrations (
 workshop_id uuid not null references app.solidarity_workshops(id) on delete cascade,
 user_id uuid not null references app.user_profiles(user_id) on delete cascade,
 registered_at timestamptz not null default now(),
 primary key (workshop_id,user_id)
);
create index solidarity_registration_user on app.solidarity_registrations(user_id,workshop_id);
alter table app.solidarity_partners enable row level security;
alter table app.solidarity_workshops enable row level security;
alter table app.solidarity_registrations enable row level security;
revoke all on app.solidarity_partners,app.solidarity_workshops,app.solidarity_registrations from public,anon,authenticated;
grant all on app.solidarity_partners,app.solidarity_workshops,app.solidarity_registrations to service_role;
-- No direct client table privileges. All outputs omit private participant data.
create function public.maker_stars_solidarity_partners()
returns table(partner_id uuid,name text,description text,website text)
language sql stable security definer set search_path=''
as $$
 select p.id,p.name,p.description,p.website
 from app.solidarity_partners p
 where auth.uid() is not null and p.published and p.verified_at is not null
 order by p.name,p.id limit 100;
$$;
create function public.maker_stars_solidarity_workshops()
returns table(workshop_id uuid,title text,description text,category text,format text,starts_at timestamptz,ends_at timestamptz,partner_name text,remaining integer,registered boolean)
language sql stable security definer set search_path=''
as $$
 select w.id,w.title,w.description,w.category,w.format,w.starts_at,w.ends_at,p.name,
 greatest(0,w.capacity-(select count(*)::integer from app.solidarity_registrations r where r.workshop_id=w.id)),
 exists(select 1 from app.solidarity_registrations r where r.workshop_id=w.id and r.user_id=auth.uid())
 from app.solidarity_workshops w join app.solidarity_partners p on p.id=w.partner_id
 where auth.uid() is not null and w.published and p.published and p.verified_at is not null and w.starts_at>now()
 order by w.starts_at,w.id limit 100;
$$;
create function public.maker_stars_solidarity_register(p_workshop_id uuid,p_join boolean)
returns boolean language plpgsql security definer set search_path=''
as $$
declare
 v_user uuid:=auth.uid();
 v_workshop app.solidarity_workshops%rowtype;
begin
 if v_user is null then raise insufficient_privilege using message='Authentication required'; end if;
 if p_workshop_id is null or p_join is null then raise invalid_parameter_value using message='Invalid registration request'; end if;
 -- Cancellation is always possible, even if the workshop was hidden or ended.
 if not p_join then
   delete from app.solidarity_registrations where workshop_id=p_workshop_id and user_id=v_user;
   return false;
 end if;
 if not exists(select 1 from app.user_profiles where user_id=v_user) then
   raise insufficient_privilege using message='Profile required';
 end if;
 -- Serialize enrolment attempts for one workshop to prevent oversubscription.
 select w.* into v_workshop from app.solidarity_workshops w
 where w.id=p_workshop_id for update;
 if not found or not v_workshop.published or v_workshop.starts_at<=now() then
   raise invalid_parameter_value using message='Workshop unavailable';
 end if;
 if not exists(select 1 from app.solidarity_partners p where p.id=v_workshop.partner_id and p.published and p.verified_at is not null) then
   raise invalid_parameter_value using message='Partner unavailable';
 end if;
 if exists(select 1 from app.solidarity_registrations where workshop_id=p_workshop_id and user_id=v_user) then return true; end if;
 if (select count(*) from app.solidarity_registrations where workshop_id=p_workshop_id)>=v_workshop.capacity then
   raise invalid_parameter_value using message='Workshop full';
 end if;
 insert into app.solidarity_registrations(workshop_id,user_id) values(p_workshop_id,v_user);
 return true;
end;
$$;
-- A member can see their own registrations, including withdrawn events, without
-- exposing hidden descriptions or personal information about other participants.
create function public.maker_stars_solidarity_my_registrations()
returns table(workshop_id uuid,title text,starts_at timestamptz,available boolean)
language sql stable security definer set search_path=''
as $$
 select w.id, case when w.published and p.published and p.verified_at is not null then w.title else null end,
 case when w.published and p.published and p.verified_at is not null then w.starts_at else null end,
 w.published and p.published and p.verified_at is not null and w.starts_at>now()
 from app.solidarity_registrations r join app.solidarity_workshops w on w.id=r.workshop_id
 join app.solidarity_partners p on p.id=w.partner_id
 where auth.uid() is not null and r.user_id=auth.uid() order by w.starts_at,w.id;
$$;
revoke all on function public.maker_stars_solidarity_partners(),public.maker_stars_solidarity_workshops(),public.maker_stars_solidarity_register(uuid,boolean),public.maker_stars_solidarity_my_registrations() from public,anon,authenticated;
grant execute on function public.maker_stars_solidarity_partners(),public.maker_stars_solidarity_workshops(),public.maker_stars_solidarity_register(uuid,boolean),public.maker_stars_solidarity_my_registrations() to authenticated;
commit;
