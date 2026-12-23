-- sql/stays_v2.sql  (run after stays.sql; safe to run twice)
-- Removes the 30-night limit and adds monthly rentals.

alter table public.stay_room_types
  add column if not exists price_period text not null default 'night'
    check (price_period in ('night', 'month')),
  add column if not exists deposit numeric(12, 0) check (deposit >= 0);
-- For monthly rooms, price_per_night holds the monthly rent.

alter table public.stay_bookings drop constraint if exists stay_bookings_dates;
alter table public.stay_bookings
  add constraint stay_bookings_dates check (check_out > check_in);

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

  -- No night limit. The calendar covers one year, so that is the ceiling.
  if p_check_out > v_today + 366 then
    raise exception 'Choose dates within the next year.';
  end if;
  v_nights := p_check_out - p_check_in;

  if p_rooms is null or p_rooms not between 1 and 10 then
    raise exception 'Choose between 1 and 10 rooms.';
  end if;

  select r.* into v_room
    from public.stay_room_types r
    join public.stores s on s.id = r.store_id
    join public.categories c on c.id = s.category_id
   where r.id = p_room_type_id
     and r.is_active
     and r.price_period = 'night'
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

notify pgrst, 'reload schema';
