-- sql/talent_profiles.sql
--
-- "Open to work" profiles: a person tells the Talent tab what they do, so
-- employers and customers can find and message them (a LinkedIn-style
-- profile card, not a CV file).
--
--   talent_profiles  one row per person: profession, skills, short summary,
--                    place, years of experience, and an open_to_work switch
--
-- Who can see what:
--   * Anyone can read a profile while open_to_work is true.
--   * The owner can always read, create, edit and delete their own row.
--   * The CV file itself (users.cv_url) is NOT exposed here. Employers
--     message the person; the CV is sent when the person chooses to apply.
--
-- Run order: this file only. It needs public.users, public.categories and
-- the existing public.my_user_id() function (the same one the jobs and
-- services policies use). Safe to run twice.

-- 0. Preflight: stop early with a clear message if my_user_id() is missing.
do $$
begin
  if to_regprocedure('public.my_user_id()') is null then
    raise exception 'public.my_user_id() not found - run the jobs/services setup first';
  end if;
end
$$;

-- 1. The table.
create table if not exists public.talent_profiles (
  user_id          uuid primary key references public.users(id) on delete cascade,
  profession       text not null
                   check (char_length(btrim(profession)) between 2 and 80),
  category_id      uuid references public.categories(id) on delete set null,
  skills           text[] not null default '{}'
                   check (cardinality(skills) <= 15),
  summary          text not null default ''
                   check (char_length(summary) <= 600),
  location         text check (char_length(location) <= 120),
  experience_years smallint check (experience_years between 0 and 60),
  open_to_work     boolean not null default true,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

create index if not exists talent_profiles_open_idx
  on public.talent_profiles (updated_at desc)
  where open_to_work;

create index if not exists talent_profiles_category_idx
  on public.talent_profiles (category_id)
  where open_to_work;

-- 2. Keep updated_at honest, so the newest edits float to the top.
create or replace function public.touch_talent_profile()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end
$$;

drop trigger if exists talent_profiles_touch on public.talent_profiles;
create trigger talent_profiles_touch
  before update on public.talent_profiles
  for each row execute function public.touch_talent_profile();

-- 3. Row level security.
alter table public.talent_profiles enable row level security;

drop policy if exists talent_profiles_read on public.talent_profiles;
create policy talent_profiles_read on public.talent_profiles
  for select using (open_to_work or user_id = public.my_user_id());

drop policy if exists talent_profiles_insert on public.talent_profiles;
create policy talent_profiles_insert on public.talent_profiles
  for insert with check (user_id = public.my_user_id());

drop policy if exists talent_profiles_update on public.talent_profiles;
create policy talent_profiles_update on public.talent_profiles
  for update using (user_id = public.my_user_id())
  with check (user_id = public.my_user_id());

drop policy if exists talent_profiles_delete on public.talent_profiles;
create policy talent_profiles_delete on public.talent_profiles
  for delete using (user_id = public.my_user_id());

grant select on public.talent_profiles to anon, authenticated;
grant insert, update, delete on public.talent_profiles to authenticated;
