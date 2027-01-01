-- Run after stays.sql and tour_places.sql. Safe to run twice.
alter table public.stay_bookings alter column room_type_id drop not null;
alter table public.stay_bookings add column if not exists place_id uuid
  references public.tour_places(id) on delete set null;

create or replace function public.request_place_visit(
  p_place_id uuid, p_date date, p_people integer)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_place public.tour_places%rowtype;
  v_name text; v_phone text;
begin
  if auth.uid() is null then raise exception 'Sign in to reserve.'; end if;
  select p.* into v_place from public.tour_places p
    join public.stores s on s.id = p.store_id and s.is_active
   where p.id = p_place_id;
  if not found or v_place.price is null then
    raise exception 'This place cannot be reserved. Send an inquiry instead.';
  end if;
  if p_date < (now() at time zone 'Africa/Kampala')::date then
    raise exception 'Choose a date from today.';
  end if;
  if p_people is null or p_people not between 1 and 40 then
    raise exception 'Choose 1 to 40 people.';
  end if;
  if (select count(*) from public.stay_bookings
       where guest_id = auth.uid() and status = 'pending'
         and expires_at > now()) >= 5 then
    raise exception 'You already have 5 requests waiting.';
  end if;
  select coalesce(nullif(btrim(display_name), ''), username), phone
    into v_name, v_phone from public.users where id = auth.uid();
  insert into public.stay_bookings
    (store_id, place_id, guest_name, guest_phone, check_in, check_out,
     adults, unit_price, total, expires_at)
  values
    (v_place.store_id, v_place.id, coalesce(v_name, 'Guest'),
     nullif(btrim(v_phone), ''), p_date, p_date + 1, p_people,
     v_place.price, v_place.price * p_people, now() + interval '24 hours');
end $$;
revoke all on function public.request_place_visit(uuid, date, integer) from public;
grant execute on function public.request_place_visit(uuid, date, integer) to authenticated;
