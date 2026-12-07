-- Draft-only reminder review queue. No provider, contact details, dispatch
-- function or "sent" status. A later delivery worker requires a separate audit.
begin;
create table app.solidarity_reviewers (
 user_id uuid primary key references app.user_profiles(user_id) on delete cascade,
 active boolean not null default false
);
create table app.solidarity_reminder_reviews (
 id uuid primary key default gen_random_uuid(),
 workshop_id uuid not null references app.solidarity_workshops(id) on delete cascade,
 user_id uuid not null references app.user_profiles(user_id) on delete cascade,
 channel text not null check (channel in ('email','sms')),
 registration_snapshot timestamptz not null,
 consent_snapshot timestamptz not null,
 starts_snapshot timestamptz not null,
 template_key text not null default 'workshop_reminder_v1' check (template_key='workshop_reminder_v1'),
 state text not null default 'pending' check (state in ('pending','approved','rejected','invalidated')),
 created_at timestamptz not null default now(),
 reviewed_at timestamptz,
 reviewed_by uuid references app.user_profiles(user_id) on delete set null,
 reason_code text check (reason_code in ('approved','human_rejected','no_longer_eligible')),
 check ((state='pending' and reviewed_at is null and reason_code is null)
     or (state<>'pending' and reviewed_at is not null and reason_code is not null)),
 unique(workshop_id,user_id,channel)
);
create index solidarity_review_queue_idx on app.solidarity_reminder_reviews(state,created_at,id);
alter table app.solidarity_reviewers enable row level security;
alter table app.solidarity_reminder_reviews enable row level security;
revoke all on app.solidarity_reviewers,app.solidarity_reminder_reviews from public,anon,authenticated,service_role;
grant select,insert,update,delete on app.solidarity_reviewers to service_role;
grant select on app.solidarity_reminder_reviews to service_role;
-- A protected lookup of eligible enrolment and active consent. No destination
-- or health information can enter the queue.
create function app.solidarity_reminder_eligible(p_user uuid,p_workshop uuid,p_channel text)
returns table(registered_at timestamptz,enabled_at timestamptz,starts_at timestamptz)
language sql stable security definer set search_path=''
as $$
 select r.registered_at,c.enabled_at,w.starts_at
 from app.solidarity_registrations r
 join app.solidarity_reminder_consents c on c.user_id=r.user_id and c.channel=p_channel
 join app.solidarity_workshops w on w.id=r.workshop_id
 join app.solidarity_partners p on p.id=w.partner_id
 where r.user_id=p_user and r.workshop_id=p_workshop and w.published
 and p.published and p.verified_at is not null
 and w.starts_at>now()+interval '15 minutes' and w.starts_at<=now()+interval '48 hours';
$$;
revoke all on function app.solidarity_reminder_eligible(uuid,uuid,text) from public,anon,authenticated,service_role;
create function public.maker_stars_propose_solidarity_reminder(p_user uuid,p_workshop uuid,p_channel text)
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_id uuid; v_e record;
begin
 if p_channel is null or p_channel not in ('email','sms') then raise invalid_parameter_value; end if;
 select * into v_e from app.solidarity_reminder_eligible(p_user,p_workshop,p_channel);
 if not found then return null; end if;
 insert into app.solidarity_reminder_reviews(workshop_id,user_id,channel,registration_snapshot,consent_snapshot,starts_snapshot)
 values(p_workshop,p_user,p_channel,v_e.registered_at,v_e.enabled_at,v_e.starts_at)
 on conflict (workshop_id,user_id,channel) do nothing returning id into v_id;
 if v_id is null then
   select r.id into v_id from app.solidarity_reminder_reviews r
   where r.workshop_id=p_workshop and r.user_id=p_user and r.channel=p_channel;
 end if;
 return v_id;
end;
$$;
create function public.maker_stars_solidarity_review_history(p_limit integer default 50)
returns table(review_id uuid,channel text,state text,template_key text,created_at timestamptz,reviewed_at timestamptz,reason_code text)
language plpgsql stable security definer set search_path=''
as $$
begin
 if not exists(select 1 from app.solidarity_reviewers s where s.user_id=auth.uid() and s.active) then raise insufficient_privilege; end if;
 if p_limit is null or p_limit<1 or p_limit>100 then raise invalid_parameter_value; end if;
 return query select r.id,r.channel,r.state,r.template_key,r.created_at,r.reviewed_at,r.reason_code
 from app.solidarity_reminder_reviews r order by r.created_at desc,r.id desc limit p_limit;
end;
$$;
create function public.maker_stars_decide_solidarity_reminder(p_review uuid,p_approve boolean)
returns text language plpgsql security definer set search_path=''
as $$
declare v_staff uuid:=auth.uid(); v_r app.solidarity_reminder_reviews%rowtype; v_state text; v_reason text;
begin
 if not exists(select 1 from app.solidarity_reviewers s where s.user_id=v_staff and s.active) then raise insufficient_privilege; end if;
 if p_review is null or p_approve is null then raise invalid_parameter_value; end if;
 select * into v_r from app.solidarity_reminder_reviews r where r.id=p_review for update;
 if not found then raise invalid_parameter_value; end if;
 if v_r.state<>'pending' then return v_r.state; end if;
 if not p_approve then v_state:='rejected'; v_reason:='human_rejected';
 elsif not exists(select 1 from app.solidarity_reminder_eligible(v_r.user_id,v_r.workshop_id,v_r.channel) e
 where e.registered_at=v_r.registration_snapshot and e.enabled_at=v_r.consent_snapshot and e.starts_at=v_r.starts_snapshot)
 then v_state:='invalidated'; v_reason:='no_longer_eligible';
 else v_state:='approved'; v_reason:='approved';
 end if;
 update app.solidarity_reminder_reviews set state=v_state,reason_code=v_reason,reviewed_at=now(),reviewed_by=v_staff where id=p_review;
 return v_state;
end;
$$;
revoke all on function public.maker_stars_propose_solidarity_reminder(uuid,uuid,text),public.maker_stars_solidarity_review_history(integer),public.maker_stars_decide_solidarity_reminder(uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function public.maker_stars_propose_solidarity_reminder(uuid,uuid,text) to service_role;
grant execute on function public.maker_stars_solidarity_review_history(integer),public.maker_stars_decide_solidarity_reminder(uuid,boolean) to authenticated;
commit;
