-- sql/talent_profiles_v2.sql
--
-- Run AFTER sql/talent_profiles.sql. Safe to run twice.
--
-- Makes the "Open to work" profile the application itself, so nobody has to
-- upload a CV to apply:
--
--   1. talent_profiles gets full_name.
--   2. talent_private holds what only the owner and employers they applied
--      to may see: phone, email, age. It is a separate table on purpose:
--      talent_profiles is readable by everyone while open_to_work is on, and
--      Postgres policies work per row, not per column.
--   3. applications.cv_url becomes optional (the profile travels with the
--      application instead).
--   4. Employers can read the applications to their own jobs, and the
--      profile and contact details of the people who applied to them.
--
-- phone_verified is there for later (SMS verification). Nothing sets it yet.

-- 1. Full name on the public profile.
alter table public.talent_profiles
  add column if not exists full_name text
  check (char_length(btrim(full_name)) between 2 and 80);

-- 2. Private contact details.
create table if not exists public.talent_private (
  user_id        uuid primary key references public.users(id) on delete cascade,
  phone          text check (phone ~ '^\+256[0-9]{9}$'),
  email          text check (char_length(email) <= 254 and position('@' in email) > 1),
  age            smallint check (age between 16 and 80),
  phone_verified boolean not null default false,
  updated_at     timestamptz not null default now(),
  check (phone is not null or email is not null)
);

drop trigger if exists talent_private_touch on public.talent_private;
create trigger talent_private_touch
  before update on public.talent_private
  for each row execute function public.touch_talent_profile();

alter table public.talent_private enable row level security;

-- Owner, or the poster of a job this person applied to.
drop policy if exists talent_private_read on public.talent_private;
create policy talent_private_read on public.talent_private
  for select using (
    user_id = public.my_user_id()
    or exists (
      select 1
        from public.applications a
        join public.jobs j on j.id = a.job_id
       where a.applicant_id = talent_private.user_id
         and j.poster_id = public.my_user_id()
    )
  );

drop policy if exists talent_private_insert on public.talent_private;
create policy talent_private_insert on public.talent_private
  for insert with check (user_id = public.my_user_id());

drop policy if exists talent_private_update on public.talent_private;
create policy talent_private_update on public.talent_private
  for update using (user_id = public.my_user_id())
  with check (user_id = public.my_user_id());

drop policy if exists talent_private_delete on public.talent_private;
create policy talent_private_delete on public.talent_private
  for delete using (user_id = public.my_user_id());

revoke all on public.talent_private from anon;
grant select, insert, update, delete on public.talent_private to authenticated;

-- 3. A profile can replace the CV.
alter table public.applications alter column cv_url drop not null;

-- 4. Employers read their own applicants.
drop policy if exists applications_poster_read on public.applications;
create policy applications_poster_read on public.applications
  for select using (
    exists (
      select 1 from public.jobs j
       where j.id = applications.job_id
         and j.poster_id = public.my_user_id()
    )
  );

-- An applicant's profile stays readable to the employer even if they later
-- switch open_to_work off.
drop policy if exists talent_profiles_read on public.talent_profiles;
create policy talent_profiles_read on public.talent_profiles
  for select using (
    open_to_work
    or user_id = public.my_user_id()
    or exists (
      select 1
        from public.applications a
        join public.jobs j on j.id = a.job_id
       where a.applicant_id = talent_profiles.user_id
         and j.poster_id = public.my_user_id()
    )
  );
