-- Explicit, independent consent for workshop reminders.
-- This migration does not send messages or store addresses/phone numbers.
-- A future trusted worker must re-check consent and verified contact channel at send time.
begin;
create table app.solidarity_reminder_consents (
 user_id uuid not null references app.user_profiles(user_id) on delete cascade,
 channel text not null check (channel in ('email','sms')),
 enabled_at timestamptz not null default now(),
 primary key(user_id,channel)
);
alter table app.solidarity_reminder_consents enable row level security;
revoke all on app.solidarity_reminder_consents from public,anon,authenticated;
grant all on app.solidarity_reminder_consents to service_role;
create function public.maker_stars_solidarity_reminder_choices()
returns table(channel text,enabled_at timestamptz)
language sql stable security definer set search_path=''
as $$
 select c.channel,c.enabled_at from app.solidarity_reminder_consents c
 where c.user_id=auth.uid() order by c.channel;
$$;
create function public.maker_stars_solidarity_set_reminder_choice(p_channel text,p_enabled boolean)
returns boolean language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid();
begin
 if v_user is null then raise insufficient_privilege using message='Authentication required'; end if;
 if p_channel is null or p_channel not in ('email','sms') or p_enabled is null then
   raise invalid_parameter_value using message='Invalid channel or choice';
 end if;
 if not p_enabled then
   delete from app.solidarity_reminder_consents c where c.user_id=v_user and c.channel=p_channel;
   return false;
 end if;
 if not exists(select 1 from app.user_profiles p where p.user_id=v_user) then
   raise insufficient_privilege using message='Profile required';
 end if;
 insert into app.solidarity_reminder_consents(user_id,channel) values(v_user,p_channel)
 on conflict (user_id,channel) do nothing;
 return true;
end;
$$;
revoke all on function public.maker_stars_solidarity_reminder_choices(),public.maker_stars_solidarity_set_reminder_choice(text,boolean) from public,anon,authenticated;
grant execute on function public.maker_stars_solidarity_reminder_choices(),public.maker_stars_solidarity_set_reminder_choice(text,boolean) to authenticated;
commit;
