-- sql/ride_requests.sql
--
-- In-app ride requests for Rides (Transport & Delivery) centres.
--
--   ride_requests   one row per request: who, which rider, where to and from,
--                   and where it stands.
--
-- Run order: fnb_orders.sql (it defines is_store_owner), then this file.
-- Safe to run twice.
--
-- Statuses, as the passenger reads them:
--   sent       "Request sent"          rider has not opened it yet
--   reviewing  "Request under review"  rider opened it
--   confirmed  "Request confirmed"     rider accepted
--   declined   rider said no, passenger is pointed to another rider
--   cancelled  passenger withdrew it
--   completed  rider marked the ride done
--
-- How it is locked down (same as menu_orders):
--   * Nobody inserts or updates the table directly (no write policies).
--     A passenger sends a request through place_ride_request().
--   * Either side moves the status through set_ride_request_status(), which
--     only allows the next legal step for that side.
--   * A passenger reads their own requests; the rider reads their centre's.
--
-- No price is stored: fares are negotiated between rider and passenger.

do $$
begin
  if to_regprocedure('public.is_store_owner(uuid)') is null then
    raise exception 'Run sql/fnb_orders.sql first: it defines is_store_owner().';
  end if;
end
$$;

-- 1. Requests.
create table if not exists public.ride_requests (
  id              uuid primary key default gen_random_uuid(),
  store_id        uuid not null references public.stores(id) on delete cascade,
  passenger_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  passenger_name  text not null check (char_length(btrim(passenger_name)) between 1 and 120),
  passenger_phone text,
  pickup          text not null check (char_length(btrim(pickup)) between 1 and 160),
  destination     text not null check (char_length(btrim(destination)) between 1 and 160),
  note            text check (note is null or char_length(note) <= 200),
  status          text not null default 'sent'
                  check (status in ('sent', 'reviewing', 'confirmed', 'declined', 'cancelled', 'completed')),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);

create index if not exists ride_requests_store_idx
  on public.ride_requests (store_id, created_at desc);
create index if not exists ride_requests_passenger_idx
  on public.ride_requests (passenger_id, created_at desc);

create or replace function public.ride_requests_touch()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_ride_requests_touch on public.ride_requests;
create trigger trg_ride_requests_touch
  before update on public.ride_requests
  for each row execute function public.ride_requests_touch();

-- 2. RLS: read only. All writes go through the functions below.
alter table public.ride_requests enable row level security;

drop policy if exists ride_requests_read on public.ride_requests;
create policy ride_requests_read on public.ride_requests
  for select using (
    passenger_id = auth.uid() or public.is_store_owner(store_id)
  );

-- 3. Send a request.
--    Returns {"id": "<uuid>"}.
create or replace function public.place_ride_request(
  p_store_id    uuid,
  p_pickup      text,
  p_destination text,
  p_note        text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid     uuid := auth.uid();
  v_name    text;
  v_phone   text;
  v_pickup  text := btrim(coalesce(p_pickup, ''));
  v_dest    text := btrim(coalesce(p_destination, ''));
  v_note    text := nullif(btrim(coalesce(p_note, '')), '');
  v_store   record;
  v_id      uuid;
begin
  if v_uid is null then
    raise exception 'Sign in to request a ride.';
  end if;

  if char_length(v_pickup) not between 1 and 160 then
    raise exception 'Enter where you will be picked up.';
  end if;
  if char_length(v_dest) not between 1 and 160 then
    raise exception 'Enter where you are going.';
  end if;
  if v_note is not null and char_length(v_note) > 200 then
    raise exception 'Keep the note under 200 characters.';
  end if;

  -- The centre must be an active Rides centre.
  select s.id, s.service_details
    into v_store
    from public.stores s
    join public.categories c on c.id = s.category_id
   where s.id = p_store_id
     and s.is_active
     and s.store_type = 'service'
     and c.name ilike 'transport%';
  if not found then
    raise exception 'This rider is not taking requests.';
  end if;

  if coalesce(v_store.service_details -> 'ride' ->> 'available', 'true') = 'false' then
    raise exception 'This rider is offline right now.';
  end if;

  if public.is_store_owner(p_store_id) then
    raise exception 'You cannot request a ride from your own centre.';
  end if;

  -- One open request per rider, and a small cap overall, so nobody can
  -- flood a rider or the table.
  if exists (
    select 1 from public.ride_requests r
     where r.store_id = p_store_id
       and r.passenger_id = v_uid
       and r.status in ('sent', 'reviewing')
  ) then
    raise exception 'You already have an open request with this rider.';
  end if;
  if (
    select count(*) from public.ride_requests r
     where r.passenger_id = v_uid
       and r.status in ('sent', 'reviewing')
  ) >= 5 then
    raise exception 'You have too many open requests. Cancel one first.';
  end if;

  select coalesce(nullif(btrim(u.display_name), ''), u.username), u.phone
    into v_name, v_phone
    from public.users u
   where u.auth_id = v_uid
   limit 1;

  insert into public.ride_requests
    (store_id, passenger_id, passenger_name, passenger_phone, pickup, destination, note)
  values
    (p_store_id, v_uid, coalesce(v_name, 'Passenger'), nullif(btrim(v_phone), ''),
     v_pickup, v_dest, v_note)
  returning id into v_id;

  return jsonb_build_object('id', v_id);
end;
$$;

-- 4. Move a request along.
--    Rider:      sent -> reviewing (opening it), reviewing -> confirmed or
--                declined, confirmed -> completed.
--    Passenger:  sent, reviewing or confirmed -> cancelled.
create or replace function public.set_ride_request_status(
  p_request_id uuid,
  p_status     text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid       uuid := auth.uid();
  v_req       public.ride_requests%rowtype;
  v_is_owner  boolean;
  v_is_passenger  boolean;
begin
  if v_uid is null then
    raise exception 'Sign in first.';
  end if;

  select * into v_req
    from public.ride_requests
   where id = p_request_id
   for update;
  if not found then
    raise exception 'Request not found.';
  end if;

  v_is_owner := public.is_store_owner(v_req.store_id);
  v_is_passenger := v_req.passenger_id = v_uid;

  if v_is_owner then
    if not (
         (v_req.status = 'sent'      and p_status = 'reviewing')
      or (v_req.status = 'reviewing' and p_status in ('confirmed', 'declined'))
      or (v_req.status = 'confirmed' and p_status = 'completed')
    ) then
      raise exception 'That change is not allowed for this request.';
    end if;
  elsif v_is_passenger then
    if not (
      v_req.status in ('sent', 'reviewing', 'confirmed') and p_status = 'cancelled'
    ) then
      raise exception 'That change is not allowed for this request.';
    end if;
  else
    raise exception 'Request not found.';
  end if;

  update public.ride_requests set status = p_status where id = p_request_id;
end;
$$;

revoke all on function public.place_ride_request(uuid, text, text, text) from public;
revoke all on function public.set_ride_request_status(uuid, text) from public;
grant execute on function public.place_ride_request(uuid, text, text, text) to authenticated;
grant execute on function public.set_ride_request_status(uuid, text) to authenticated;

-- 5. Live updates: the rider's list and the passenger's status line refresh
--    the moment something changes. RLS still applies to what each person
--    receives.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'ride_requests'
  ) then
    alter publication supabase_realtime add table public.ride_requests;
  end if;
end
$$;

notify pgrst, 'reload schema';
