-- sql/education.sql
--
-- Education infrastructure for Pixel Mall schools (Education service centres).
--
--   school_profiles            motto, about, agenda, gallery and the school's
--                              short code (the prefix of every child ID)
--   school_admissions          "Register a child" requests from parents
--   school_students            the school's roll; every child has a unique ID
--                              like KING-0427
--   school_classrooms          a class group (S3, P5 ...) with a password
--   school_classroom_secrets   the password hashes (no policies: unreadable)
--   classroom_members          which child (and account) entered which room
--   classroom_posts            homework, notes, results, research, notices
--   school_join_attempts       failed entries, for the brute-force limit
--
-- Run order: fnb_orders.sql (it defines is_store_owner), then this file.
-- Safe to run twice.
--
-- How it is locked down (same as ride_requests):
--   * Nobody inserts, updates or deletes a table directly (no write
--     policies, and the table privileges are revoked). Every change goes
--     through a function below that checks who is asking.
--   * Reads: the school reads its own roll, admissions and rooms; a parent
--     reads their own applications and children; a room's posts are read
--     only by its members and by the school.
--   * Classroom files live in a PRIVATE bucket and are opened with a
--     short-lived signed link, because they belong to children.
--   * A classroom password is stored as a bcrypt hash. The school sees it
--     once, when it sets it, and can set a new one any time.
--
-- Entering a classroom needs three things: the child's ID, the classroom's
-- password, and the room itself. A leaked password alone is not enough, and
-- an ID that is already on another account is refused until the school
-- releases it.

do $$
begin
  if to_regprocedure('public.is_store_owner(uuid)') is null then
    raise exception 'Run sql/fnb_orders.sql first: it defines is_store_owner().';
  end if;
end
$$;

create extension if not exists pgcrypto with schema extensions;

-- ────────────────────────────────────────────────────────────────
-- 1. Tables
-- ────────────────────────────────────────────────────────────────

create table if not exists public.school_profiles (
  store_id    uuid primary key references public.stores(id) on delete cascade,
  school_code text unique check (school_code ~ '^[A-Z0-9]{3,8}$'),
  motto       text check (motto is null or char_length(motto) <= 120),
  about       text check (about is null or char_length(about) <= 1500),
  agenda      jsonb not null default '[]'::jsonb,
  gallery     text[] not null default '{}',
  updated_at  timestamptz not null default now()
);

create table if not exists public.school_students (
  id             uuid primary key default gen_random_uuid(),
  store_id       uuid not null references public.stores(id) on delete cascade,
  student_code   text not null unique,
  full_name      text not null check (char_length(btrim(full_name)) between 2 and 120),
  date_of_birth  date,
  class_label    text check (class_label is null or char_length(class_label) <= 40),
  guardian_name  text check (guardian_name is null or char_length(guardian_name) <= 120),
  guardian_phone text check (guardian_phone is null or char_length(guardian_phone) <= 30),
  user_id        uuid references auth.users(id) on delete set null,
  admission_id   uuid,
  status         text not null default 'active' check (status in ('active', 'left')),
  created_at     timestamptz not null default now()
);

create index if not exists school_students_store_idx
  on public.school_students (store_id, full_name);
create index if not exists school_students_user_idx
  on public.school_students (user_id);

create table if not exists public.school_admissions (
  id             uuid primary key default gen_random_uuid(),
  store_id       uuid not null references public.stores(id) on delete cascade,
  applicant_id   uuid not null default auth.uid() references auth.users(id) on delete cascade,
  child_name     text not null check (char_length(btrim(child_name)) between 2 and 120),
  date_of_birth  date not null,
  level          text not null check (level in ('nursery', 'primary', 'secondary', 'tertiary', 'vocational')),
  class_wanted   text check (class_wanted is null or char_length(class_wanted) <= 40),
  previous_school text check (previous_school is null or char_length(previous_school) <= 120),
  guardian_name  text not null check (char_length(btrim(guardian_name)) between 2 and 120),
  guardian_phone text not null check (char_length(btrim(guardian_phone)) between 7 and 30),
  note           text check (note is null or char_length(note) <= 300),
  status         text not null default 'pending'
                 check (status in ('pending', 'approved', 'declined', 'withdrawn')),
  student_id     uuid references public.school_students(id) on delete set null,
  student_code   text,
  decline_reason text check (decline_reason is null or char_length(decline_reason) <= 200),
  created_at     timestamptz not null default now(),
  reviewed_at    timestamptz
);

create index if not exists school_admissions_store_idx
  on public.school_admissions (store_id, status, created_at desc);
create index if not exists school_admissions_applicant_idx
  on public.school_admissions (applicant_id, created_at desc);

create table if not exists public.school_classrooms (
  id          uuid primary key default gen_random_uuid(),
  store_id    uuid not null references public.stores(id) on delete cascade,
  name        text not null check (char_length(btrim(name)) between 1 and 40),
  level_label text check (level_label is null or char_length(level_label) <= 40),
  created_at  timestamptz not null default now()
);

create unique index if not exists school_classrooms_name_idx
  on public.school_classrooms (store_id, lower(btrim(name)));

create table if not exists public.school_classroom_secrets (
  classroom_id  uuid primary key references public.school_classrooms(id) on delete cascade,
  password_hash text not null
);

create table if not exists public.classroom_members (
  classroom_id uuid not null references public.school_classrooms(id) on delete cascade,
  student_id   uuid not null references public.school_students(id) on delete cascade,
  user_id      uuid not null references auth.users(id) on delete cascade,
  joined_at    timestamptz not null default now(),
  primary key (classroom_id, student_id)
);

create index if not exists classroom_members_user_idx
  on public.classroom_members (user_id);

create table if not exists public.classroom_posts (
  id           uuid primary key default gen_random_uuid(),
  classroom_id uuid not null references public.school_classrooms(id) on delete cascade,
  author_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  kind         text not null
               check (kind in ('homework', 'notes', 'results', 'research', 'announcement')),
  title        text not null check (char_length(btrim(title)) between 1 and 120),
  body         text check (body is null or char_length(body) <= 2000),
  due_date     date,
  file_path    text,
  file_name    text check (file_name is null or char_length(file_name) <= 160),
  file_size    integer check (file_size is null or file_size >= 0),
  file_mime    text,
  created_at   timestamptz not null default now()
);

create index if not exists classroom_posts_room_idx
  on public.classroom_posts (classroom_id, created_at desc);

create table if not exists public.school_join_attempts (
  id         bigint generated always as identity primary key,
  user_id    uuid not null,
  created_at timestamptz not null default now()
);

create index if not exists school_join_attempts_user_idx
  on public.school_join_attempts (user_id, created_at desc);

-- ────────────────────────────────────────────────────────────────
-- 2. Helpers
-- ────────────────────────────────────────────────────────────────

create or replace function public.is_classroom_owner(p_classroom_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.school_classrooms c
     where c.id = p_classroom_id
       and public.is_store_owner(c.store_id)
  );
$$;

create or replace function public.is_classroom_member(p_classroom_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.classroom_members m
     where m.classroom_id = p_classroom_id
       and m.user_id = auth.uid()
  );
$$;

-- Signed in, owns the centre, and the centre is an Education centre.
create or replace function public.school_require_owner(p_store_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in first.';
  end if;
  if not public.is_store_owner(p_store_id) then
    raise exception 'Only the school can do that.';
  end if;
  if not exists (
    select 1
      from public.stores s
      join public.categories c on c.id = s.category_id
     where s.id = p_store_id
       and s.store_type = 'service'
       and c.name ilike 'educat%'
  ) then
    raise exception 'This is not an Education centre.';
  end if;
end;
$$;

-- The school's short code, made from its name the first time it is needed
-- (King's College -> KING). Taken codes get a longer prefix, then a number.
create or replace function public.school_ensure_code(p_store_id uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text;
  v_name text;
  v_base text;
  v_len  int;
  v_try  text;
  v_n    int;
begin
  select school_code into v_code
    from public.school_profiles where store_id = p_store_id;
  if v_code is not null then
    return v_code;
  end if;

  select name into v_name from public.stores where id = p_store_id;
  v_base := upper(regexp_replace(coalesce(v_name, ''), '[^A-Za-z]', '', 'g'));
  if char_length(v_base) < 3 then
    v_base := rpad(v_base, 3, 'X');
  end if;

  for v_len in 4 .. least(8, greatest(4, char_length(v_base))) loop
    v_try := left(v_base, v_len);
    if not exists (select 1 from public.school_profiles where school_code = v_try) then
      v_code := v_try;
      exit;
    end if;
  end loop;

  if v_code is null then
    for v_n in 2 .. 99 loop
      v_try := left(v_base, 4) || v_n::text;
      if not exists (select 1 from public.school_profiles where school_code = v_try) then
        v_code := v_try;
        exit;
      end if;
    end loop;
  end if;

  if v_code is null then
    raise exception 'Could not make a school code. Contact support.';
  end if;

  insert into public.school_profiles (store_id, school_code)
  values (p_store_id, v_code)
  on conflict (store_id) do update
    set school_code = excluded.school_code
    where public.school_profiles.school_code is null;

  select school_code into v_code
    from public.school_profiles where store_id = p_store_id;
  return v_code;
end;
$$;

-- A new child ID: SCHOOLCODE-NNNN, e.g. KING-0427.
create or replace function public.school_new_student_code(p_store_id uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_prefix text := public.school_ensure_code(p_store_id);
  v_try    text;
  v_i      int;
begin
  for v_i in 1 .. 60 loop
    v_try := v_prefix || '-' || lpad(floor(random() * 10000)::int::text, 4, '0');
    if not exists (select 1 from public.school_students where student_code = v_try) then
      return v_try;
    end if;
  end loop;
  -- A very large school: fall back to five digits.
  for v_i in 1 .. 60 loop
    v_try := v_prefix || '-' || lpad(floor(random() * 100000)::int::text, 5, '0');
    if not exists (select 1 from public.school_students where student_code = v_try) then
      return v_try;
    end if;
  end loop;
  raise exception 'Could not make a child ID. Try again.';
end;
$$;

-- ────────────────────────────────────────────────────────────────
-- 3. RLS: read only. Writes go through the functions in section 4.
-- ────────────────────────────────────────────────────────────────

alter table public.school_profiles         enable row level security;
alter table public.school_students         enable row level security;
alter table public.school_admissions       enable row level security;
alter table public.school_classrooms       enable row level security;
alter table public.school_classroom_secrets enable row level security;
alter table public.classroom_members       enable row level security;
alter table public.classroom_posts         enable row level security;
alter table public.school_join_attempts    enable row level security;

drop policy if exists school_profiles_read on public.school_profiles;
create policy school_profiles_read on public.school_profiles
  for select using (true);

drop policy if exists school_students_read on public.school_students;
create policy school_students_read on public.school_students
  for select using (user_id = auth.uid() or public.is_store_owner(store_id));

drop policy if exists school_admissions_read on public.school_admissions;
create policy school_admissions_read on public.school_admissions
  for select using (applicant_id = auth.uid() or public.is_store_owner(store_id));

-- Room names are not secret (a parent has to see which rooms exist to enter
-- one); everything inside a room is.
drop policy if exists school_classrooms_read on public.school_classrooms;
create policy school_classrooms_read on public.school_classrooms
  for select to authenticated using (true);

drop policy if exists classroom_members_read on public.classroom_members;
create policy classroom_members_read on public.classroom_members
  for select using (user_id = auth.uid() or public.is_classroom_owner(classroom_id));

drop policy if exists classroom_posts_read on public.classroom_posts;
create policy classroom_posts_read on public.classroom_posts
  for select using (
    public.is_classroom_member(classroom_id) or public.is_classroom_owner(classroom_id)
  );

-- school_classroom_secrets and school_join_attempts have no policy at all:
-- only the functions below can touch them.

revoke insert, update, delete on
  public.school_profiles, public.school_students, public.school_admissions,
  public.school_classrooms, public.classroom_members, public.classroom_posts
  from anon, authenticated;
revoke all on public.school_classroom_secrets, public.school_join_attempts
  from anon, authenticated;

-- ────────────────────────────────────────────────────────────────
-- 4. Functions
-- ────────────────────────────────────────────────────────────────

-- 4.1 The school's own page: motto, about, agenda, photos.
--     p_agenda: [{"title": "...", "date": "...", "note": "..."}, ...]
create or replace function public.save_school_profile(
  p_store_id uuid,
  p_motto    text,
  p_about    text,
  p_agenda   jsonb,
  p_gallery  text[]
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_motto  text := nullif(btrim(coalesce(p_motto, '')), '');
  v_about  text := nullif(btrim(coalesce(p_about, '')), '');
  v_agenda jsonb := coalesce(p_agenda, '[]'::jsonb);
  v_item   jsonb;
  v_url    text;
begin
  perform public.school_require_owner(p_store_id);

  if v_motto is not null and char_length(v_motto) > 120 then
    raise exception 'Keep the motto under 120 characters.';
  end if;
  if v_about is not null and char_length(v_about) > 1500 then
    raise exception 'Keep the about text under 1500 characters.';
  end if;

  if jsonb_typeof(v_agenda) <> 'array' or jsonb_array_length(v_agenda) > 30 then
    raise exception 'The agenda can hold up to 30 items.';
  end if;
  for v_item in select * from jsonb_array_elements(v_agenda) loop
    if jsonb_typeof(v_item) <> 'object'
       or char_length(btrim(coalesce(v_item ->> 'title', ''))) not between 1 and 80
       or char_length(coalesce(v_item ->> 'date', '')) > 40
       or char_length(coalesce(v_item ->> 'note', '')) > 200 then
      raise exception 'Each agenda item needs a title (up to 80 characters).';
    end if;
  end loop;

  if coalesce(array_length(p_gallery, 1), 0) > 12 then
    raise exception 'Up to 12 photos.';
  end if;
  foreach v_url in array coalesce(p_gallery, '{}') loop
    if v_url !~ '^https://' then
      raise exception 'A photo link is not valid.';
    end if;
  end loop;

  perform public.school_ensure_code(p_store_id);

  update public.school_profiles
     set motto = v_motto,
         about = v_about,
         agenda = v_agenda,
         gallery = coalesce(p_gallery, '{}'),
         updated_at = now()
   where store_id = p_store_id;
end;
$$;

-- 4.2 A parent registers a child. Returns {"id": "<uuid>"}.
create or replace function public.submit_admission(
  p_store_id       uuid,
  p_child_name     text,
  p_date_of_birth  date,
  p_level          text,
  p_class_wanted   text,
  p_previous_school text,
  p_guardian_name  text,
  p_guardian_phone text,
  p_note           text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid   uuid := auth.uid();
  v_id    uuid;
begin
  if v_uid is null then
    raise exception 'Sign in to register a child.';
  end if;

  if char_length(btrim(coalesce(p_child_name, ''))) not between 2 and 120 then
    raise exception 'Enter the child''s full name.';
  end if;
  if p_date_of_birth is null or p_date_of_birth > current_date
     or p_date_of_birth < date '1990-01-01' then
    raise exception 'Enter a valid date of birth.';
  end if;
  if p_level not in ('nursery', 'primary', 'secondary', 'tertiary', 'vocational') then
    raise exception 'Choose a level.';
  end if;
  if char_length(btrim(coalesce(p_guardian_name, ''))) not between 2 and 120 then
    raise exception 'Enter the parent or guardian''s name.';
  end if;
  if char_length(btrim(coalesce(p_guardian_phone, ''))) not between 7 and 30 then
    raise exception 'Enter a phone number the school can call.';
  end if;

  if not exists (
    select 1
      from public.stores s
      join public.categories c on c.id = s.category_id
     where s.id = p_store_id
       and s.is_active
       and s.store_type = 'service'
       and c.name ilike 'educat%'
  ) then
    raise exception 'This school is not taking registrations.';
  end if;

  if public.is_store_owner(p_store_id) then
    raise exception 'Add children to your own school from Pupils and students.';
  end if;

  if exists (
    select 1 from public.school_admissions a
     where a.store_id = p_store_id
       and a.applicant_id = v_uid
       and a.status = 'pending'
       and lower(btrim(a.child_name)) = lower(btrim(p_child_name))
  ) then
    raise exception 'You already registered this child here. Wait for the school.';
  end if;
  if (
    select count(*) from public.school_admissions a
     where a.applicant_id = v_uid and a.status = 'pending'
  ) >= 8 then
    raise exception 'You have too many open registrations. Withdraw one first.';
  end if;

  insert into public.school_admissions
    (store_id, applicant_id, child_name, date_of_birth, level, class_wanted,
     previous_school, guardian_name, guardian_phone, note)
  values
    (p_store_id, v_uid, btrim(p_child_name), p_date_of_birth, p_level,
     nullif(btrim(coalesce(p_class_wanted, '')), ''),
     nullif(btrim(coalesce(p_previous_school, '')), ''),
     btrim(p_guardian_name), btrim(p_guardian_phone),
     nullif(btrim(coalesce(p_note, '')), ''))
  returning id into v_id;

  return jsonb_build_object('id', v_id);
end;
$$;

-- 4.3 A parent takes a pending registration back.
create or replace function public.withdraw_admission(p_admission_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.school_admissions
     set status = 'withdrawn', reviewed_at = now()
   where id = p_admission_id
     and applicant_id = auth.uid()
     and status = 'pending';
  if not found then
    raise exception 'That registration can no longer be withdrawn.';
  end if;
end;
$$;

-- 4.4 The school approves or declines a registration.
--     Approving creates the child on the roll with a new ID and returns it:
--     {"student_code": "KING-0427"}.
create or replace function public.review_admission(
  p_admission_id uuid,
  p_approve      boolean,
  p_class_label  text default null,
  p_reason       text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_adm     public.school_admissions%rowtype;
  v_code    text;
  v_student uuid;
  v_reason  text := nullif(btrim(coalesce(p_reason, '')), '');
  v_class   text := nullif(btrim(coalesce(p_class_label, '')), '');
begin
  select * into v_adm
    from public.school_admissions
   where id = p_admission_id
   for update;
  if not found then
    raise exception 'Registration not found.';
  end if;

  perform public.school_require_owner(v_adm.store_id);

  if v_adm.status <> 'pending' then
    raise exception 'This registration was already dealt with.';
  end if;

  if not p_approve then
    if v_reason is not null and char_length(v_reason) > 200 then
      raise exception 'Keep the reason under 200 characters.';
    end if;
    update public.school_admissions
       set status = 'declined', decline_reason = v_reason, reviewed_at = now()
     where id = p_admission_id;
    return jsonb_build_object('student_code', null);
  end if;

  if v_class is not null and char_length(v_class) > 40 then
    raise exception 'Keep the class under 40 characters.';
  end if;

  v_code := public.school_new_student_code(v_adm.store_id);

  insert into public.school_students
    (store_id, student_code, full_name, date_of_birth, class_label,
     guardian_name, guardian_phone, admission_id)
  values
    (v_adm.store_id, v_code, v_adm.child_name, v_adm.date_of_birth,
     coalesce(v_class, v_adm.class_wanted),
     v_adm.guardian_name, v_adm.guardian_phone, v_adm.id)
  returning id into v_student;

  update public.school_admissions
     set status = 'approved', student_id = v_student, student_code = v_code,
         reviewed_at = now()
   where id = p_admission_id;

  return jsonb_build_object('student_code', v_code);
end;
$$;

-- 4.5 The school adds a child directly (children already on its roll).
--     Returns {"id": "<uuid>", "student_code": "KING-0427"}.
create or replace function public.add_school_student(
  p_store_id       uuid,
  p_full_name      text,
  p_date_of_birth  date,
  p_class_label    text,
  p_guardian_name  text,
  p_guardian_phone text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text;
  v_id   uuid;
begin
  perform public.school_require_owner(p_store_id);

  if char_length(btrim(coalesce(p_full_name, ''))) not between 2 and 120 then
    raise exception 'Enter the child''s full name.';
  end if;
  if p_date_of_birth is not null
     and (p_date_of_birth > current_date or p_date_of_birth < date '1990-01-01') then
    raise exception 'Enter a valid date of birth.';
  end if;
  if char_length(coalesce(p_class_label, '')) > 40 then
    raise exception 'Keep the class under 40 characters.';
  end if;

  v_code := public.school_new_student_code(p_store_id);

  insert into public.school_students
    (store_id, student_code, full_name, date_of_birth, class_label,
     guardian_name, guardian_phone)
  values
    (p_store_id, v_code, btrim(p_full_name), p_date_of_birth,
     nullif(btrim(coalesce(p_class_label, '')), ''),
     nullif(btrim(coalesce(p_guardian_name, '')), ''),
     nullif(btrim(coalesce(p_guardian_phone, '')), ''))
  returning id into v_id;

  return jsonb_build_object('id', v_id, 'student_code', v_code);
end;
$$;

-- 4.6 Change a child's class, or mark them as left / active again.
--     A child who left loses access to every room.
create or replace function public.set_school_student(
  p_student_id  uuid,
  p_class_label text,
  p_status      text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_store uuid;
begin
  select store_id into v_store from public.school_students where id = p_student_id;
  if v_store is null then
    raise exception 'Child not found.';
  end if;
  perform public.school_require_owner(v_store);

  if p_status not in ('active', 'left') then
    raise exception 'Unknown status.';
  end if;
  if char_length(coalesce(p_class_label, '')) > 40 then
    raise exception 'Keep the class under 40 characters.';
  end if;

  update public.school_students
     set class_label = nullif(btrim(coalesce(p_class_label, '')), ''),
         status = p_status
   where id = p_student_id;

  if p_status = 'left' then
    delete from public.classroom_members where student_id = p_student_id;
  end if;
end;
$$;

-- 4.7 Free a child's ID from the account that claimed it (lost phone, wrong
--     account). The ID stays the same; the child leaves their rooms and must
--     enter again.
create or replace function public.release_student_code(p_student_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_store uuid;
begin
  select store_id into v_store from public.school_students where id = p_student_id;
  if v_store is null then
    raise exception 'Child not found.';
  end if;
  perform public.school_require_owner(v_store);

  update public.school_students set user_id = null where id = p_student_id;
  delete from public.classroom_members where student_id = p_student_id;
end;
$$;

-- 4.8 Rooms.
create or replace function public.create_classroom(
  p_store_id    uuid,
  p_name        text,
  p_level_label text,
  p_password    text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_id   uuid;
begin
  perform public.school_require_owner(p_store_id);

  if char_length(v_name) not between 1 and 40 then
    raise exception 'Give the classroom a name (up to 40 characters).';
  end if;
  if char_length(coalesce(p_password, '')) not between 4 and 40 then
    raise exception 'The password must be 4 to 40 characters.';
  end if;
  if char_length(coalesce(p_level_label, '')) > 40 then
    raise exception 'Keep the level under 40 characters.';
  end if;
  if (select count(*) from public.school_classrooms where store_id = p_store_id) >= 60 then
    raise exception 'A school can have up to 60 classrooms.';
  end if;
  if exists (
    select 1 from public.school_classrooms
     where store_id = p_store_id and lower(btrim(name)) = lower(v_name)
  ) then
    raise exception 'You already have a classroom with that name.';
  end if;

  insert into public.school_classrooms (store_id, name, level_label)
  values (p_store_id, v_name, nullif(btrim(coalesce(p_level_label, '')), ''))
  returning id into v_id;

  insert into public.school_classroom_secrets (classroom_id, password_hash)
  values (v_id, crypt(p_password, gen_salt('bf')));

  return jsonb_build_object('id', v_id);
end;
$$;

create or replace function public.set_classroom_password(
  p_classroom_id uuid,
  p_password     text
)
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_classroom_owner(p_classroom_id) then
    raise exception 'Only the school can do that.';
  end if;
  if char_length(coalesce(p_password, '')) not between 4 and 40 then
    raise exception 'The password must be 4 to 40 characters.';
  end if;

  update public.school_classroom_secrets
     set password_hash = crypt(p_password, gen_salt('bf'))
   where classroom_id = p_classroom_id;
end;
$$;

-- Deletes the room, its members and its posts. The app removes the room's
-- files from storage first (they sit under <classroom id>/).
create or replace function public.delete_classroom(p_classroom_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_classroom_owner(p_classroom_id) then
    raise exception 'Only the school can do that.';
  end if;
  delete from public.school_classrooms where id = p_classroom_id;
end;
$$;

-- 4.9 A child enters a room.
--     Wrong ID or password does not raise (a raise would also roll back the
--     failed-attempt row that powers the limit); it returns
--     {"ok": false, "message": "..."}.
create or replace function public.enter_classroom(
  p_classroom_id uuid,
  p_student_code text,
  p_password     text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid     uuid := auth.uid();
  v_room    public.school_classrooms%rowtype;
  v_student public.school_students%rowtype;
  v_hash    text;
  v_code    text := upper(btrim(coalesce(p_student_code, '')));
  v_fail    text := 'That ID or password is not right. Check both and try again.';
begin
  if v_uid is null then
    raise exception 'Sign in to enter a classroom.';
  end if;

  delete from public.school_join_attempts
   where created_at < now() - interval '1 day';

  if (
    select count(*) from public.school_join_attempts
     where user_id = v_uid and created_at > now() - interval '15 minutes'
  ) >= 8 then
    return jsonb_build_object(
      'ok', false,
      'message', 'Too many tries. Wait 15 minutes and try again.'
    );
  end if;

  select * into v_room from public.school_classrooms where id = p_classroom_id;
  if not found then
    return jsonb_build_object('ok', false, 'message', 'That classroom no longer exists.');
  end if;

  select * into v_student
    from public.school_students
   where student_code = v_code
     and store_id = v_room.store_id
     and status = 'active';

  select password_hash into v_hash
    from public.school_classroom_secrets where classroom_id = p_classroom_id;

  if v_student.id is null
     or v_hash is null
     or crypt(coalesce(p_password, ''), v_hash) <> v_hash then
    insert into public.school_join_attempts (user_id) values (v_uid);
    return jsonb_build_object('ok', false, 'message', v_fail);
  end if;

  if v_student.user_id is not null and v_student.user_id <> v_uid then
    return jsonb_build_object(
      'ok', false,
      'message', 'This ID is already used on another account. Ask the school to release it.'
    );
  end if;

  if v_student.user_id is null then
    update public.school_students set user_id = v_uid where id = v_student.id;
  end if;

  insert into public.classroom_members (classroom_id, student_id, user_id)
  values (p_classroom_id, v_student.id, v_uid)
  on conflict (classroom_id, student_id) do nothing;

  return jsonb_build_object('ok', true, 'message', 'Welcome to ' || v_room.name || '.');
end;
$$;

-- 4.10 The school posts into a room. The file (if any) is uploaded first, to
--      classroom-files under <classroom id>/.
create or replace function public.post_to_classroom(
  p_classroom_id uuid,
  p_kind         text,
  p_title        text,
  p_body         text,
  p_due_date     date,
  p_file_path    text,
  p_file_name    text,
  p_file_size    integer,
  p_file_mime    text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id uuid;
begin
  if not public.is_classroom_owner(p_classroom_id) then
    raise exception 'Only the school can post here.';
  end if;

  if p_kind not in ('homework', 'notes', 'results', 'research', 'announcement') then
    raise exception 'Choose what you are posting.';
  end if;
  if char_length(btrim(coalesce(p_title, ''))) not between 1 and 120 then
    raise exception 'Give the post a title (up to 120 characters).';
  end if;
  if char_length(coalesce(p_body, '')) > 2000 then
    raise exception 'Keep the message under 2000 characters.';
  end if;
  if p_file_path is not null
     and left(p_file_path, char_length(p_classroom_id::text) + 1) <> p_classroom_id::text || '/' then
    raise exception 'That file does not belong to this classroom.';
  end if;

  insert into public.classroom_posts
    (classroom_id, kind, title, body, due_date, file_path, file_name, file_size, file_mime)
  values
    (p_classroom_id, p_kind, btrim(p_title),
     nullif(btrim(coalesce(p_body, '')), ''),
     case when p_kind = 'homework' then p_due_date else null end,
     p_file_path, p_file_name, p_file_size, p_file_mime)
  returning id into v_id;

  return jsonb_build_object('id', v_id);
end;
$$;

-- Returns the file path (or null) so the app can remove the file too.
create or replace function public.delete_classroom_post(p_post_id uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_room uuid;
  v_path text;
begin
  select classroom_id, file_path into v_room, v_path
    from public.classroom_posts where id = p_post_id;
  if v_room is null then
    raise exception 'Post not found.';
  end if;
  if not public.is_classroom_owner(v_room) then
    raise exception 'Only the school can do that.';
  end if;

  delete from public.classroom_posts where id = p_post_id;
  return v_path;
end;
$$;

-- Internal helpers are not callable from the app.
revoke all on function public.school_require_owner(uuid) from public;
revoke all on function public.school_ensure_code(uuid) from public;
revoke all on function public.school_new_student_code(uuid) from public;

revoke all on function public.save_school_profile(uuid, text, text, jsonb, text[]) from public;
revoke all on function public.submit_admission(uuid, text, date, text, text, text, text, text, text) from public;
revoke all on function public.withdraw_admission(uuid) from public;
revoke all on function public.review_admission(uuid, boolean, text, text) from public;
revoke all on function public.add_school_student(uuid, text, date, text, text, text) from public;
revoke all on function public.set_school_student(uuid, text, text) from public;
revoke all on function public.release_student_code(uuid) from public;
revoke all on function public.create_classroom(uuid, text, text, text) from public;
revoke all on function public.set_classroom_password(uuid, text) from public;
revoke all on function public.delete_classroom(uuid) from public;
revoke all on function public.enter_classroom(uuid, text, text) from public;
revoke all on function public.post_to_classroom(uuid, text, text, text, date, text, text, integer, text) from public;
revoke all on function public.delete_classroom_post(uuid) from public;

grant execute on function public.save_school_profile(uuid, text, text, jsonb, text[]) to authenticated;
grant execute on function public.submit_admission(uuid, text, date, text, text, text, text, text, text) to authenticated;
grant execute on function public.withdraw_admission(uuid) to authenticated;
grant execute on function public.review_admission(uuid, boolean, text, text) to authenticated;
grant execute on function public.add_school_student(uuid, text, date, text, text, text) to authenticated;
grant execute on function public.set_school_student(uuid, text, text) to authenticated;
grant execute on function public.release_student_code(uuid) to authenticated;
grant execute on function public.create_classroom(uuid, text, text, text) to authenticated;
grant execute on function public.set_classroom_password(uuid, text) to authenticated;
grant execute on function public.delete_classroom(uuid) to authenticated;
grant execute on function public.enter_classroom(uuid, text, text) to authenticated;
grant execute on function public.post_to_classroom(uuid, text, text, text, date, text, text, integer, text) to authenticated;
grant execute on function public.delete_classroom_post(uuid) to authenticated;

-- ────────────────────────────────────────────────────────────────
-- 5. Storage
-- ────────────────────────────────────────────────────────────────

-- School photos are public (they are the school's shop window). Only the
-- school writes, and only under <store id>/.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'school-photos', 'school-photos', true, 2097152,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
  set public = true,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists school_photos_insert on storage.objects;
create policy school_photos_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'school-photos'
    and public.is_store_owner(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists school_photos_delete on storage.objects;
create policy school_photos_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'school-photos'
    and public.is_store_owner(((storage.foldername(name))[1])::uuid)
  );

-- Classroom files are private: 15 MB, documents and pictures only. The
-- school writes under <classroom id>/; the school and the room's members
-- read, through a signed link.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'classroom-files', 'classroom-files', false, 15728640,
  array[
    'application/pdf',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.ms-powerpoint',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'text/plain',
    'text/csv',
    'image/jpeg',
    'image/png',
    'image/webp'
  ]
)
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists classroom_files_insert on storage.objects;
create policy classroom_files_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'classroom-files'
    and public.is_classroom_owner(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists classroom_files_delete on storage.objects;
create policy classroom_files_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'classroom-files'
    and public.is_classroom_owner(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists classroom_files_select on storage.objects;
create policy classroom_files_select on storage.objects
  for select to authenticated
  using (
    bucket_id = 'classroom-files'
    and (
      public.is_classroom_owner(((storage.foldername(name))[1])::uuid)
      or public.is_classroom_member(((storage.foldername(name))[1])::uuid)
    )
  );

notify pgrst, 'reload schema';
