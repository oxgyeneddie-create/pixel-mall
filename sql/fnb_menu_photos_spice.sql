-- sql/fnb_menu_photos_spice.sql
--
-- Menu items: up to 5 photos per item and an optional spice-level choice.
-- Run after fnb_menu.sql and fnb_ingredients.sql. Safe to run twice.
--
--   image_urls    all photos of the item, in the order added (max 5)
--   spice_levels  the levels a customer may pick: mild, medium, hot.
--                 Empty means the item has no spice choice.
--
-- menu_items.image_url stays and always mirrors image_urls[1] (the picture on
-- the menu card), so anything that still reads the single photo keeps working.

alter table public.menu_items
  add column if not exists image_urls   text[] not null default '{}'::text[],
  add column if not exists spice_levels text[] not null default '{}'::text[];

-- Existing single photos become the first entry of the new list.
update public.menu_items
   set image_urls = array[image_url]
 where image_url is not null
   and btrim(image_url) <> ''
   and cardinality(image_urls) = 0;

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'menu_items_image_urls_limit'
       and conrelid = 'public.menu_items'::regclass
  ) then
    alter table public.menu_items
      add constraint menu_items_image_urls_limit
      check (cardinality(image_urls) <= 5);
  end if;

  if not exists (
    select 1 from pg_constraint
     where conname = 'menu_items_spice_levels_valid'
       and conrelid = 'public.menu_items'::regclass
  ) then
    alter table public.menu_items
      add constraint menu_items_spice_levels_valid
      check (spice_levels <@ array['mild', 'medium', 'hot']::text[]);
  end if;
end
$$;

notify pgrst, 'reload schema';
