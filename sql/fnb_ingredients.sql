-- sql/fnb_ingredients.sql
--
-- Adds the optional "ingredients" list to menu items.
-- Run after fnb_menu_v2.sql. Safe to run twice.

alter table public.menu_items
  add column if not exists ingredients text[] not null default '{}'::text[];

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'menu_items_ingredients_limit'
       and conrelid = 'public.menu_items'::regclass
  ) then
    alter table public.menu_items
      add constraint menu_items_ingredients_limit
      check (cardinality(ingredients) <= 30);
  end if;
end
$$;

notify pgrst, 'reload schema';
