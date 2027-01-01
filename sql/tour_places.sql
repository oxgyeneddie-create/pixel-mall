-- Run after stays.sql. Safe to run twice.
create table if not exists public.tour_places (
  id          uuid primary key default gen_random_uuid(),
  store_id    uuid not null references public.stores(id) on delete cascade,
  name        text not null check (char_length(trim(name)) between 2 and 80),
  price       integer check (price > 0),
  image_urls  text[] not null check (cardinality(image_urls) between 1 and 12),
  created_at  timestamptz not null default now()
);
create index if not exists tour_places_store on public.tour_places (store_id, created_at);
alter table public.tour_places enable row level security;

drop policy if exists tour_places_read on public.tour_places;
create policy tour_places_read on public.tour_places for select using (
  public.is_store_owner(store_id)
  or exists (select 1 from public.stores s where s.id = store_id and s.is_active)
);
drop policy if exists tour_places_write on public.tour_places;
create policy tour_places_write on public.tour_places for all
  using (public.is_store_owner(store_id))
  with check (public.is_store_owner(store_id));
