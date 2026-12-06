-- sql/stays.sql
--
-- Stays (Real Estate & Accommodation centres): room types and booking
-- requests.
--
--   stay_room_types  what the owner offers: name, price per night, and how
--                    many rooms of that type exist
--   stay_bookings    a guest's request for dates; the owner confirms it
--
-- Run order: stays_preflight.sql (check it), fnb_orders.sql (already run: it
-- creates is_store_owner), then this file. Safe to run twice.
--
-- How double booking is prevented:
--   * Only CONFIRMED bookings use up rooms. A pending request holds nothing.
--   * respond_stay_booking() locks the room type row, then checks every
--     night of the stay: rooms already confirmed that night + rooms asked
--     for must not exceed rooms_total. Two owners' taps, or two requests for
--     the last room, are therefore handled one after the other.
--   * (An exclusion constraint cannot do this: it only works for one room.
--     A room TYPE has several, so the count is checked per night.)
--
-- Nobody writes stay_bookings directly. Guests use request_stay_booking()
-- and cancel_stay_booking(); owners use respond_stay_booking(). Prices are
-- read from the room type inside the function, never sent by the app.
--
-- A pending request past expires_at is treated as expired by the app and
-- refused by respond_stay_booking(). No scheduled job is needed.

-- 1. Room types.
create table if not exists public.stay_room_types (
  id              uuid primary key default gen_random_uuid(),
  store_id        uuid not null references public.stores(id) on delete cascade,
  name            text not null check (char_length(btrim(name)) between 1 and 80),
  description     text not null default '' check (char_length(description) <= 600),
  price_per_night numeric(12, 0) not null check (price_per_night > 0),
  rooms_total     integer not null check (rooms_total between 1 and 500),
  max_guests      integer not null default 2 check (max_guests between 1 and 20),
  image_urls      text[] not null default '{}',
  is_active       boolean not null default true,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);

create index if not exists stay_room_types_store_idx
  on public.stay_room_types (store_id);

-- 2. Booking requests.
create table if not exists public.stay_bookings (
  id             uuid primary key default gen_random_uuid(),
  booking_no     integer generated always as identity,
  store_id       uuid not null references public.stores(id) on delete cascade,
  room_type_id   uuid not null references public.stay_room_types(id) on delete cascade,
  guest_id       uuid not null default auth.uid() references auth.users(id) on delete cascade,
  guest_name     text not null check (char_length(btrim(guest_name)) between 1 and 120),
  guest_phone    text,
  check_in       date not null,
  check_out      date not null,
  nights         integer generated always as (check_out - check_in) stored,
  rooms          integer not null default 1 check (rooms between 1 and 10),
  adults         integer not null default 1 check (adults between 1 and 40),
  unit_price     numeric(12, 0) not null check (unit_price > 0),
  total          numeric(12, 0) not null check (total > 0),
  payment_method text not null default 'pay_at_hotel'
                 check (payment_method in ('pay_at_hotel', 'online')),
  status         text not null default 'pending'
                 check (status in ('pending', 'confirmed', 'declined',
                                   'cancelled', 'expired')),
  expires_at     timestamptz not null,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  constraint stay_bookings_dates check (
    check_out > check_in and check_out - check_in <= 30
  )
);

create index if not exists stay_bookings_store_idx
  on public.stay_bookings (store_id, status, created_at desc);
create index if not exists stay_bookings_guest_idx
  on public.stay_bookings (guest_id, created_at desc);
create index if not exists stay_bookings_confirmed_idx
  on public.stay_bookings (room_type_id, check_in, check_out)
  where status = 'confirmed';

create or replace function public.stays_touch()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_stay_room_types_touch on public.stay_room_types;
create trigger trg_stay_room_types_touch
  before update on public.stay_room_types
  for each row execute function public.stays_touch();

drop trigger if exists trg_stay_bookings_touch on public.stay_bookings;
create trigger trg_stay_bookings_touch
  before update on public.stay_bookings
  for each row execute function public.stays_touch();

-- 3. RLS.
alter table public.stay_room_types enable row level security;
alter table public.stay_bookings   enable row level security;

drop policy if exists stay_room_types_read on public.stay_room_types;
create policy stay_room_types_read on public.stay_room_types
  for select using (
    public.is_store_owner(store_id)
    or (
      is_active
      and exists (
        select 1 from public.stores s
         where s.id = stay_room_types.store_id and s.is_active
      )
    )
  );

drop policy if exists stay_room_types_owner_insert on public.stay_room_types;
create policy stay_room_types_owner_insert on public.stay_room_types
  for insert with check (
    public.is_store_owner(store_id)
    and exists (
      select 1 from public.stores s
       where s.id = stay_room_types.store_id and s.store_type = 'service'
    )
  );

drop policy if exists stay_room_types_owner_update on public.stay_room_types;
create policy stay_room_types_owner_update on public.stay_room_types
  for update using (public.is_store_owner(store_id))
  with check (public.is_store_owner(store_id));

drop policy if exists stay_room_types_owner_delete on public.stay_room_types;
create policy stay_room_types_owner_delete on public.stay_room_types
  for delete using (public.is_store_owner(store_id));

-- Bookings: read only. A guest reads their own; the owner reads their centre's.
drop policy if exists stay_bookings_read on public.stay_bookings;
create policy stay_bookings_read on public.stay_bookings
  for select using (
    guest_id = auth.uid() or public.is_store_owner(store_id)
  );

-- 4. Most rooms of one type confirmed on any single night of [p_in, p_out).
create or replace function public.stay_max_booked(
  p_room_type_id uuid,
  p_in           date,
  p_out          date,
  p_exclude      uuid default null
)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(max(n.booked), 0)::integer
    from (
      select coalesce((
               select sum(b.rooms)
                 from public.stay_bookings b
                where b.room_type_id = p_room_type_id
                  and b.status = 'confirmed'
                  and (p_exclude is null or b.id <> p_exclude)
                  and b.check_in <= p_in + i
                  and b.check_out > p_in + i
             ), 0) as booked
        from generate_series(0, p_out - p_in - 1) as i
    ) n;
$$;

-- 5. Nights with no room left, for the calendar. At most one year at a time.
create or replace function public.stay_unavailable_nights(
  p_room_type_id uuid,
  p_from         date,
  p_to           date
)
returns setof date
language sql
stable
security definer
set search_path = public
as $$
  select (p_from + i)::date
    from generate_series(0, least(p_to - p_from, 366) - 1) as i
   where (
           select coalesce(sum(b.rooms), 0)
             from public.stay_bookings b
            where b.room_type_id = p_room_type_id
              and b.status = 'confirmed'
              and b.check_in <= p_from + i
              and b.check_out > p_from + i
         ) >= coalesce((
           select r.rooms_total
             from public.stay_room_types r
            where r.id = p_room_type_id and r.is_active
         ), 0);
$$;

-- 6. Guest: ask for a stay. Returns {"id", "booking_no", "total"}.
create or replace function public.request_stay_booking(
  p_room_type_id uuid,
  p_check_in     date,
  p_check_out    date,
  p_rooms        integer,
  p_adults       integer
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid    uuid := auth.uid();
  v_today  date := (now() at time zone 'Africa/Kampala')::date;
  v_room   public.stay_room_types%rowtype;
  v_nights integer;
  v_name   text;
  v_phone  text;
  v_id     uuid;
  v_no     integer;
  v_total  numeric;
begin
  if v_uid is null then
    raise exception 'Sign in to request a stay.';
  end if;

  if p_check_in is null or p_check_out is null
     or p_check_in < v_today
     or p_check_out <= p_check_in then
    raise exception 'Choose valid dates.';
  end if;

  v_nights := p_check_out - p_check_in;
  if v_nights > 30 then
    raise exception 'You can book up to 30 nights at a time.';
  end if;

  if p_rooms is null or p_rooms not between 1 and 10 then
    raise exception 'Choose between 1 and 10 rooms.';
  end if;

  select r.* into v_room
    from public.stay_room_types r
    join public.stores s on s.id = r.store_id
    join public.categories c on c.id = s.category_id
   where r.id = p_room_type_id
     and r.is_active
     and s.is_active
     and s.store_type = 'service'
     and lower(c.name) like 'real estate%';
  if not found then
    raise exception 'This room is not available to book.';
  end if;

  if p_rooms > v_room.rooms_total then
    raise exception 'This property has only % of these rooms.', v_room.rooms_total;
  end if;

  if p_adults is null or p_adults < 1 or p_adults > v_room.max_guests * p_rooms then
    raise exception 'Too many guests for the rooms chosen.';
  end if;

  if public.stay_max_booked(v_room.id, p_check_in, p_check_out) + p_rooms
     > v_room.rooms_total then
    raise exception 'Those dates are fully booked. Try other dates.';
  end if;

  if (select count(*) from public.stay_bookings
       where guest_id = v_uid and status = 'pending' and expires_at > now()) >= 5 then
    raise exception 'You have 5 requests waiting. Wait for a reply first.';
  end if;

  if exists (
    select 1 from public.stay_bookings
     where guest_id = v_uid
       and room_type_id = v_room.id
       and status = 'pending'
       and expires_at > now()
       and check_in < p_check_out
       and check_out > p_check_in
  ) then
    raise exception 'You already have a request for these dates.';
  end if;

  select coalesce(nullif(btrim(u.display_name), ''), u.username), u.phone
    into v_name, v_phone
    from public.users u
   where u.auth_id = v_uid
   limit 1;

  v_total := v_room.price_per_night * v_nights * p_rooms;

  insert into public.stay_bookings
    (store_id, room_type_id, guest_id, guest_name, guest_phone,
     check_in, check_out, rooms, adults, unit_price, total, expires_at)
  values
    (v_room.store_id, v_room.id, v_uid, coalesce(v_name, 'Guest'),
     nullif(btrim(v_phone), ''), p_check_in, p_check_out, p_rooms, p_adults,
     v_room.price_per_night, v_total, now() + interval '24 hours')
  returning id, booking_no into v_id, v_no;

  return jsonb_build_object('id', v_id, 'booking_no', v_no, 'total', v_total);
end;
$$;

-- 7. Owner: confirm or decline a pending request.
create or replace function public.respond_stay_booking(
  p_booking_id uuid,
  p_action     text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_b     public.stay_bookings%rowtype;
  v_total integer;
begin
  if p_action not in ('confirm', 'decline') then
    raise exception 'Unknown action.';
  end if;

  select * into v_b from public.stay_bookings where id = p_booking_id;
  if not found or not public.is_store_owner(v_b.store_id) then
    raise exception 'Booking not found.';
  end if;

  -- Serialise every confirmation for this room type, then re-read the row.
  perform 1 from public.stay_room_types where id = v_b.room_type_id for update;
  select * into v_b from public.stay_bookings where id = p_booking_id for update;

  if v_b.status <> 'pending' then
    raise exception 'This request has already been answered.';
  end if;

  if p_action = 'decline' then
    update public.stay_bookings set status = 'declined' where id = v_b.id;
    return;
  end if;

  if v_b.expires_at <= now() then
    raise exception 'This request has expired. Ask the guest to send it again.';
  end if;

  select rooms_total into v_total
    from public.stay_room_types where id = v_b.room_type_id;

  if public.stay_max_booked(v_b.room_type_id, v_b.check_in, v_b.check_out, v_b.id)
     + v_b.rooms > v_total then
    raise exception 'Not enough rooms are free on these dates.';
  end if;

  update public.stay_bookings set status = 'confirmed' where id = v_b.id;
end;
$$;

-- 8. Guest: cancel their own request or a stay that has not started.
create or replace function public.cancel_stay_booking(p_booking_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_b     public.stay_bookings%rowtype;
  v_today date := (now() at time zone 'Africa/Kampala')::date;
begin
  select * into v_b from public.stay_bookings
   where id = p_booking_id and guest_id = auth.uid()
   for update;
  if not found then
    raise exception 'Booking not found.';
  end if;

  if v_b.status not in ('pending', 'confirmed') then
    raise exception 'This booking cannot be cancelled.';
  end if;
  if v_b.status = 'confirmed' and v_b.check_in <= v_today then
    raise exception 'This stay has started. Contact the property to cancel.';
  end if;

  update public.stay_bookings set status = 'cancelled' where id = v_b.id;
end;
$$;

revoke all on function public.stay_max_booked(uuid, date, date, uuid) from public;
revoke all on function public.stay_unavailable_nights(uuid, date, date) from public;
revoke all on function public.request_stay_booking(uuid, date, date, integer, integer) from public;
revoke all on function public.respond_stay_booking(uuid, text) from public;
revoke all on function public.cancel_stay_booking(uuid) from public;
grant execute on function public.stay_unavailable_nights(uuid, date, date) to authenticated;
grant execute on function public.request_stay_booking(uuid, date, date, integer, integer) to authenticated;
grant execute on function public.respond_stay_booking(uuid, text) to authenticated;
grant execute on function public.cancel_stay_booking(uuid) to authenticated;

-- 9. Room photos: public bucket, files under <store_id>/..., owner-only writes.
insert into storage.buckets (id, name, public)
values ('stay-images', 'stay-images', true)
on conflict (id) do nothing;

drop policy if exists stay_images_owner_insert on storage.objects;
create policy stay_images_owner_insert on storage.objects
  for insert to authenticated with check (
    bucket_id = 'stay-images'
    and public.is_store_owner(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists stay_images_owner_update on storage.objects;
create policy stay_images_owner_update on storage.objects
  for update to authenticated using (
    bucket_id = 'stay-images'
    and public.is_store_owner(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists stay_images_owner_delete on storage.objects;
create policy stay_images_owner_delete on storage.objects
  for delete to authenticated using (
    bucket_id = 'stay-images'
    and public.is_store_owner(((storage.foldername(name))[1])::uuid)
  );

-- 10. Live updates: the owner's inbox and the guest's list refresh on change.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'stay_bookings'
  ) then
    alter publication supabase_realtime add table public.stay_bookings;
  end if;
end
$$;

notify pgrst, 'reload schema';
