-- BACKUP-09: per-account rate limits for expensive server operations.
-- Only service_role can consume a slot. No client-supplied owner is trusted
-- by the Edge functions: they first verify the authenticated identity.
begin;
create table app.personal_backup_rate (
  user_id uuid primary key references app.user_profiles(user_id) on delete cascade,
  window_start timestamptz not null,
  request_count integer not null check (request_count between 1 and 12)
);
alter table app.personal_backup_rate enable row level security;
revoke all on app.personal_backup_rate from public,anon,authenticated,service_role;

create function public.maker_stars_take_backup_slot(p_user_id uuid)
returns boolean language plpgsql security definer set search_path=''
as $$
declare
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_count integer;
begin
  if p_user_id is null or not exists (
    select 1 from app.user_profiles where user_id=p_user_id
  ) then return false; end if;
  insert into app.personal_backup_rate as r(user_id,window_start,request_count)
    values(p_user_id,v_now,1)
  on conflict(user_id) do update set
    window_start=case when r.window_start <= v_now - interval '1 minute'
      then v_now else r.window_start end,
    request_count=case when r.window_start <= v_now - interval '1 minute'
      then 1 else r.request_count+1 end
  where r.window_start <= v_now - interval '1 minute' or r.request_count < 12
  returning request_count into v_count;
  return v_count is not null;
end;
$$;
revoke all on function public.maker_stars_take_backup_slot(uuid)
  from public,anon,authenticated,service_role;
grant execute on function public.maker_stars_take_backup_slot(uuid) to service_role;

-- Read-only maintenance inventory. Age is not proof that an upload has
-- stopped. Never delete an object or release quota from this list alone.
create function public.maker_stars_list_stale_backup_candidates(p_limit integer default 50)
returns table(user_id uuid,draft_id text,file_format text,created_at timestamptz)
language plpgsql stable security definer set search_path=''
as $$
begin
  if p_limit is null or p_limit not between 1 and 100 then
    raise exception 'Invalid limit' using errcode='22023';
  end if;
  return query select m.user_id,m.draft_id,m.file_format,m.created_at
    from app.personal_backup_manifest m
    where m.verified_at is null and m.created_at < pg_catalog.now() - interval '7 days'
    order by m.created_at,m.user_id,m.draft_id limit p_limit;
end;
$$;
revoke all on function public.maker_stars_list_stale_backup_candidates(integer)
  from public,anon,authenticated,service_role;
grant execute on function public.maker_stars_list_stale_backup_candidates(integer) to service_role;
commit;
