-- Scoped reviewer dashboard; pseudonymous, no destination or personal notes.
-- A pending draft is not permission to deliver a message.
begin;
create function public.maker_stars_solidarity_is_reviewer()
returns boolean language sql stable security definer set search_path=''
as $$
 select exists(select 1 from app.solidarity_reviewers r where r.user_id=auth.uid() and r.active);
$$;
create function public.maker_stars_solidarity_review_dashboard(
 p_state text default null,
 p_channel text default null,
 p_from timestamptz default null,
 p_before timestamptz default null,
 p_limit integer default 50,
 p_cursor_time timestamptz default null,
 p_cursor_id uuid default null
)
returns table(review_id uuid,channel text,state text,template_key text,
 workshop_title text,starts_at timestamptz,created_at timestamptz,
 reviewed_at timestamptz,reason_code text,eligible boolean)
language plpgsql stable security definer set search_path=''
as $$
begin
 if not public.maker_stars_solidarity_is_reviewer() then raise insufficient_privilege; end if;
 if (p_state is not null and p_state not in ('pending','approved','rejected','invalidated'))
 or (p_channel is not null and p_channel not in ('email','sms'))
 or (p_from is not null and p_before is not null and p_from>=p_before)
 or p_limit is null or p_limit<1 or p_limit>100
 or ((p_cursor_time is null)<>(p_cursor_id is null)) then
   raise invalid_parameter_value using message='Invalid review filter';
 end if;
 return query
 select r.id,r.channel,r.state,r.template_key,
 case when w.published and p.published and p.verified_at is not null then w.title else null end,
 case when w.published and p.published and p.verified_at is not null then w.starts_at else null end,
 r.created_at,r.reviewed_at,r.reason_code,
 exists(select 1 from app.solidarity_reminder_eligible(r.user_id,r.workshop_id,r.channel) e
 where e.registered_at=r.registration_snapshot and e.enabled_at=r.consent_snapshot and e.starts_at=r.starts_snapshot)
 from app.solidarity_reminder_reviews r
 join app.solidarity_workshops w on w.id=r.workshop_id
 join app.solidarity_partners p on p.id=w.partner_id
 where (p_state is null or r.state=p_state)
 and (p_channel is null or r.channel=p_channel)
 and (p_from is null or r.created_at>=p_from)
 and (p_before is null or r.created_at<p_before)
 and (p_cursor_time is null or (r.created_at,r.id)<(p_cursor_time,p_cursor_id))
 order by r.created_at desc,r.id desc limit p_limit;
end;
$$;
revoke all on function public.maker_stars_solidarity_is_reviewer(),public.maker_stars_solidarity_review_dashboard(text,text,timestamptz,timestamptz,integer,timestamptz,uuid) from public,anon,authenticated,service_role;
grant execute on function public.maker_stars_solidarity_is_reviewer(),public.maker_stars_solidarity_review_dashboard(text,text,timestamptz,timestamptz,integer,timestamptz,uuid) to authenticated;
commit;
