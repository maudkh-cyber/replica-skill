-- BACKUP-04 phase 1: private manifest for original voice drafts only.
-- No upload policy or bucket creation here. A trusted verifier and storage
-- policies must be installed before enabling upload in the mobile client.
begin;
create table app.personal_backup_manifest (
  user_id uuid not null references app.user_profiles(user_id) on delete cascade,
  draft_id text not null check (draft_id ~ '^[0-9]{13}-[a-f0-9]{32}$'),
  file_format text not null check (file_format in ('wav','m4a')),
  size_bytes bigint not null check (size_bytes between 1 and 52428800),
  sha256 text not null check (sha256 ~ '^[a-f0-9]{64}$'),
  created_at timestamptz not null default now(),
  verified_at timestamptz,
  primary key(user_id,draft_id)
);
alter table app.personal_backup_manifest enable row level security;
create policy personal_backup_owner_read on app.personal_backup_manifest
  for select to authenticated using (user_id = (select auth.uid()));
revoke all on app.personal_backup_manifest from public, anon, authenticated;
grant select on app.personal_backup_manifest to authenticated;
grant select, update on app.personal_backup_manifest to service_role;

-- Idempotent reservation, identity always derived from JWT.
-- Provisional beta cap: 250 MiB per account, including pending reservations.
-- No client can set verified_at or replace an existing original.
create function public.maker_stars_reserve_backup(
  p_draft_id text, p_file_format text, p_size_bytes bigint, p_sha256 text
) returns text
language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_existing app.personal_backup_manifest%rowtype;
begin
  if v_user is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if p_draft_id is null or p_draft_id !~ '^[0-9]{13}-[a-f0-9]{32}$'
    or p_file_format is null or p_file_format not in ('wav','m4a')
    or p_size_bytes is null or p_size_bytes not between 1 and 52428800
    or p_sha256 is null or p_sha256 !~ '^[a-f0-9]{64}$' then
    raise exception 'Invalid backup request' using errcode = '22023';
  end if;
  -- Serialize reservations per account to prevent quota races.
  perform 1 from app.user_profiles where user_id = v_user for update;
  if not found then
    raise exception 'Profile required' using errcode = '42501';
  end if;
  select * into v_existing from app.personal_backup_manifest
    where user_id = v_user and draft_id = p_draft_id;
  if found then
    if v_existing.sha256 <> p_sha256 or v_existing.size_bytes <> p_size_bytes
      or v_existing.file_format <> p_file_format then
      raise exception 'Original metadata conflict' using errcode = '22023';
    end if;
    return case when v_existing.verified_at is null then 'pending' else 'verified' end;
  end if;
  if (select coalesce(sum(size_bytes),0) from app.personal_backup_manifest
      where user_id = v_user) + p_size_bytes > 262144000 then
    raise exception 'Backup quota reached' using errcode = '22023';
  end if;
  insert into app.personal_backup_manifest(user_id,draft_id,file_format,size_bytes,sha256)
    values (v_user,p_draft_id,p_file_format,p_size_bytes,p_sha256);
  return 'pending';
end;
$$;
revoke all on function public.maker_stars_reserve_backup(text,text,bigint,text)
  from public, anon, authenticated;
grant execute on function public.maker_stars_reserve_backup(text,text,bigint,text)
  to authenticated;
commit;
