-- sql/fnb_orders.sql
--
-- In-app orders for Food & Beverages centres.
--
--   menu_orders        one row per order: who, which centre, status, total
--   menu_order_items   what was ordered. Name and price are copied at order
--                      time, so later menu edits never change an old order.
--
-- Run order: fnb_preflight.sql, fnb_menu_photos_spice.sql, then this file.
-- Safe to run twice.
--
-- How it is locked down:
--   * Nobody inserts or updates these tables directly (no write policies).
--     A customer places an order through place_menu_order(), which re-reads
--     the prices, availability and spice levels from the menu itself, so the
--     app cannot send a made-up total.
--   * The centre's owner changes status through set_menu_order_status(),
--     which only allows the next step (or cancel).
--   * A customer reads their own orders; the owner reads their centre's.
--
-- stores.owner_id may hold public.users.id or the auth uid depending on how
-- the row was created, so is_store_owner() accepts either.

-- 1. Ownership helper (used by the policies and the status function).
create or replace function public.is_store_owner(p_store_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
      from public.stores s
     where s.id = p_store_id
       and (
         s.owner_id = auth.uid()
         or exists (
           select 1 from public.users u
            where u.id = s.owner_id and u.auth_id = auth.uid()
         )
       )
  );
$$;

-- 2. Orders.
create table if not exists public.menu_orders (
  id          uuid primary key default gen_random_uuid(),
  order_no    integer generated always as identity,
  store_id    uuid not null references public.stores(id) on delete cascade,
  buyer_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  buyer_name  text not null check (char_length(btrim(buyer_name)) between 1 and 120),
  buyer_phone text,
  status      text not null default 'new'
              check (status in ('new', 'preparing', 'ready', 'completed', 'cancelled')),
  item_count  integer not null default 0 check (item_count >= 0),
  total       numeric(12, 0) not null default 0 check (total >= 0),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index if not exists menu_orders_store_idx
  on public.menu_orders (store_id, created_at desc);
create index if not exists menu_orders_buyer_idx
  on public.menu_orders (buyer_id, created_at desc);

create table if not exists public.menu_order_items (
  id           uuid primary key default gen_random_uuid(),
  order_id     uuid not null references public.menu_orders(id) on delete cascade,
  menu_item_id uuid references public.menu_items(id) on delete set null,
  name         text not null,
  unit_price   numeric(12, 0) not null check (unit_price >= 0),
  quantity     integer not null check (quantity between 1 and 20),
  spice        text check (spice in ('mild', 'medium', 'hot')),
  line_total   numeric(12, 0) generated always as (unit_price * quantity) stored
);

create index if not exists menu_order_items_order_idx
  on public.menu_order_items (order_id);

create or replace function public.menu_orders_touch()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_menu_orders_touch on public.menu_orders;
create trigger trg_menu_orders_touch
  before update on public.menu_orders
  for each row execute function public.menu_orders_touch();

-- 3. RLS: read only. All writes go through the functions below.
alter table public.menu_orders enable row level security;
alter table public.menu_order_items enable row level security;

drop policy if exists menu_orders_read on public.menu_orders;
create policy menu_orders_read on public.menu_orders
  for select using (
    buyer_id = auth.uid() or public.is_store_owner(store_id)
  );

drop policy if exists menu_order_items_read on public.menu_order_items;
create policy menu_order_items_read on public.menu_order_items
  for select using (
    exists (
      select 1 from public.menu_orders o
       where o.id = menu_order_items.order_id
         and (o.buyer_id = auth.uid() or public.is_store_owner(o.store_id))
    )
  );

-- 4. Place an order. p_items is a JSON list:
--      [{"item_id": "<uuid>", "quantity": 2, "spice": "hot"}, ...]
--    Returns {"id": "<uuid>", "order_no": 1042}.
create or replace function public.place_menu_order(
  p_store_id uuid,
  p_items    jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid      uuid := auth.uid();
  v_name     text;
  v_phone    text;
  v_order_id uuid;
  v_order_no integer;
  v_total    numeric := 0;
  v_count    integer := 0;
  r          record;
  v_item     public.menu_items%rowtype;
  v_spice    text;
begin
  if v_uid is null then
    raise exception 'Sign in to place an order.';
  end if;

  if p_items is null
     or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) not between 1 and 30 then
    raise exception 'Your order is empty.';
  end if;

  perform 1 from public.stores s
   where s.id = p_store_id and s.is_active and s.store_type = 'service';
  if not found then
    raise exception 'This place is not taking orders.';
  end if;

  select coalesce(nullif(btrim(u.display_name), ''), u.username), u.phone
    into v_name, v_phone
    from public.users u
   where u.auth_id = v_uid
   limit 1;

  insert into public.menu_orders (store_id, buyer_id, buyer_name, buyer_phone)
  values (p_store_id, v_uid, coalesce(v_name, 'Customer'), nullif(btrim(v_phone), ''))
  returning id, order_no into v_order_id, v_order_no;

  for r in
    select * from jsonb_to_recordset(p_items)
      as x(item_id uuid, quantity integer, spice text)
  loop
    if r.quantity is null or r.quantity not between 1 and 20 then
      raise exception 'Quantity must be between 1 and 20.';
    end if;

    select * into v_item
      from public.menu_items
     where id = r.item_id and store_id = p_store_id;
    if not found then
      raise exception 'An item is no longer on the menu.';
    end if;
    if not v_item.is_available then
      raise exception '% is sold out.', v_item.name;
    end if;

    v_spice := nullif(btrim(r.spice), '');
    if cardinality(v_item.spice_levels) > 0 then
      if v_spice is null or not (v_spice = any (v_item.spice_levels)) then
        raise exception 'Choose a spice level for %.', v_item.name;
      end if;
    else
      v_spice := null;
    end if;

    insert into public.menu_order_items
      (order_id, menu_item_id, name, unit_price, quantity, spice)
    values
      (v_order_id, v_item.id, v_item.name, v_item.price, r.quantity, v_spice);

    v_total := v_total + v_item.price * r.quantity;
    v_count := v_count + r.quantity;
  end loop;

  update public.menu_orders
     set total = v_total, item_count = v_count
   where id = v_order_id;

  return jsonb_build_object('id', v_order_id, 'order_no', v_order_no);
end;
$$;

-- 5. Move an order along: new -> preparing -> ready -> completed,
--    or cancel while it is still open. Owner only.
create or replace function public.set_menu_order_status(
  p_order_id uuid,
  p_status   text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order public.menu_orders%rowtype;
begin
  select * into v_order from public.menu_orders where id = p_order_id;
  if not found or not public.is_store_owner(v_order.store_id) then
    raise exception 'Order not found.';
  end if;

  if not (
       (v_order.status = 'new'       and p_status in ('preparing', 'cancelled'))
    or (v_order.status = 'preparing' and p_status in ('ready', 'cancelled'))
    or (v_order.status = 'ready'     and p_status in ('completed', 'cancelled'))
  ) then
    raise exception 'That change is not allowed for this order.';
  end if;

  update public.menu_orders set status = p_status where id = p_order_id;
end;
$$;

revoke all on function public.place_menu_order(uuid, jsonb) from public;
revoke all on function public.set_menu_order_status(uuid, text) from public;
grant execute on function public.place_menu_order(uuid, jsonb) to authenticated;
grant execute on function public.set_menu_order_status(uuid, text) to authenticated;

-- 6. Live updates: the owner's order screen refreshes the moment an order
--    arrives. RLS still applies to what each person receives.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'menu_orders'
  ) then
    alter publication supabase_realtime add table public.menu_orders;
  end if;
end
$$;

notify pgrst, 'reload schema';
