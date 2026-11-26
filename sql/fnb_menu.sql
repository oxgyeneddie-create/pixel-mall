-- sql/fnb_menu.sql
--
-- Food & Beverages service centres: menu items, per-kind details, image bucket.
-- Rename to the next number in your sql/ folder before committing.
--
-- Columns this file relies on (all already read by the app today):
--   stores.id, stores.owner_id, stores.store_type, stores.is_active
-- Run the preflight query at the bottom first if you want to confirm.
--
-- Safe to run twice.

-- 1. Per-kind details on the store row. Namespaced by kind so hotels,
--    schools etc. can add their own key later without another column:
--      {"fnb": {"dine_in": true, "takeaway": true, "delivery": false}}
alter table public.stores
  add column if not exists service_details jsonb not null default '{}'::jsonb;

-- 2. Menu items.
create table if not exists public.menu_items (
  id           uuid primary key default gen_random_uuid(),
  store_id     uuid not null references public.stores(id) on delete cascade,
  name         text not null check (char_length(btrim(name)) between 1 and 80),
  description  text not null default '' check (char_length(description) <= 300),
  price        numeric(12, 0) not null check (price >= 0),
  section      text not null default 'Mains' check (char_length(btrim(section)) between 1 and 40),
  image_url    text,
  is_available boolean not null default true,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create index if not exists menu_items_store_idx
  on public.menu_items (store_id, created_at);

-- Keep updated_at honest without depending on the project's trigger helper.
create or replace function public.menu_items_touch()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_menu_items_touch on public.menu_items;
create trigger trg_menu_items_touch
  before update on public.menu_items
  for each row execute function public.menu_items_touch();

-- 3. Cheapest dish on the card ("From UGX ...") stays in sync with the menu.
--    stores.starting_price is already read by the service centre card.
create or replace function public.menu_items_sync_starting_price()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  target uuid := coalesce(new.store_id, old.store_id);
begin
  update public.stores s
     set starting_price = (
           select min(m.price)
             from public.menu_items m
            where m.store_id = target
              and m.is_available
              and m.price > 0
         )
   where s.id = target;
  return null;
end;
$$;

drop trigger if exists trg_menu_items_starting_price on public.menu_items;
create trigger trg_menu_items_starting_price
  after insert or update or delete on public.menu_items
  for each row execute function public.menu_items_sync_starting_price();

-- 4. RLS. Anyone can read the menu of an active store; only the owner of a
--    service centre can write to it.
alter table public.menu_items enable row level security;

drop policy if exists menu_items_read on public.menu_items;
create policy menu_items_read on public.menu_items
  for select using (
    exists (
      select 1 from public.stores s
       where s.id = menu_items.store_id
         and (s.is_active or s.owner_id = auth.uid())
    )
  );

drop policy if exists menu_items_owner_insert on public.menu_items;
create policy menu_items_owner_insert on public.menu_items
  for insert with check (
    exists (
      select 1 from public.stores s
       where s.id = menu_items.store_id
         and s.owner_id = auth.uid()
         and s.store_type = 'service'
    )
  );

drop policy if exists menu_items_owner_update on public.menu_items;
create policy menu_items_owner_update on public.menu_items
  for update using (
    exists (
      select 1 from public.stores s
       where s.id = menu_items.store_id and s.owner_id = auth.uid()
    )
  ) with check (
    exists (
      select 1 from public.stores s
       where s.id = menu_items.store_id and s.owner_id = auth.uid()
    )
  );

drop policy if exists menu_items_owner_delete on public.menu_items;
create policy menu_items_owner_delete on public.menu_items
  for delete using (
    exists (
      select 1 from public.stores s
       where s.id = menu_items.store_id and s.owner_id = auth.uid()
    )
  );

-- 5. Storage: public bucket, files live under <store_id>/..., owner-only writes.
insert into storage.buckets (id, name, public)
values ('menu-images', 'menu-images', true)
on conflict (id) do nothing;

drop policy if exists menu_images_owner_insert on storage.objects;
create policy menu_images_owner_insert on storage.objects
  for insert to authenticated with check (
    bucket_id = 'menu-images'
    and exists (
      select 1 from public.stores s
       where s.id::text = (storage.foldername(name))[1]
         and s.owner_id = auth.uid()
    )
  );

drop policy if exists menu_images_owner_update on storage.objects;
create policy menu_images_owner_update on storage.objects
  for update to authenticated using (
    bucket_id = 'menu-images'
    and exists (
      select 1 from public.stores s
       where s.id::text = (storage.foldername(name))[1]
         and s.owner_id = auth.uid()
    )
  );

drop policy if exists menu_images_owner_delete on storage.objects;
create policy menu_images_owner_delete on storage.objects
  for delete to authenticated using (
    bucket_id = 'menu-images'
    and exists (
      select 1 from public.stores s
       where s.id::text = (storage.foldername(name))[1]
         and s.owner_id = auth.uid()
    )
  );

-- ---------------------------------------------------------------------------
-- Preflight (run BEFORE the file above; every row should come back):
--   select column_name from information_schema.columns
--    where table_schema = 'public' and table_name = 'stores'
--      and column_name in ('id','owner_id','store_type','is_active','starting_price');
-- Expect 5 rows. If starting_price is missing, delete section 3 and its trigger.
-- ---------------------------------------------------------------------------
