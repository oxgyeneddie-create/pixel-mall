-- sql/stays_saved.sql  (safe to run twice)
create table if not exists public.saved_places (
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  store_id   uuid not null references public.stores(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, store_id)
);
alter table public.saved_places enable row level security;
drop policy if exists saved_places_own on public.saved_places;
create policy saved_places_own on public.saved_places
  for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, delete on public.saved_places to authenticated;
notify pgrst, 'reload schema';
