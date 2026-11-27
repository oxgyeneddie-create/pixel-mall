-- sql/fnb_preflight.sql
--
-- READ-ONLY. Run this first in the Supabase SQL editor and check the rows
-- against the notes. It changes nothing.

-- 1. Columns the menu and order SQL rely on. Expect 12 rows.
select table_name, column_name, data_type
  from information_schema.columns
 where table_schema = 'public'
   and (
     (table_name = 'stores' and column_name in
        ('id', 'owner_id', 'store_type', 'is_active', 'name'))
     or (table_name = 'users' and column_name in
        ('id', 'auth_id', 'display_name', 'username', 'phone'))
     or (table_name = 'menu_items' and column_name in ('id', 'store_id'))
   )
 order by table_name, column_name;

-- 2. Is the menu table already on the new photo/spice columns?
--    0 rows = run sql/fnb_menu_photos_spice.sql first.
select column_name
  from information_schema.columns
 where table_schema = 'public'
   and table_name = 'menu_items'
   and column_name in ('image_urls', 'spice_levels');

-- 3. Do the order tables already exist? 0 rows is expected the first time.
select table_name
  from information_schema.tables
 where table_schema = 'public'
   and table_name in ('menu_orders', 'menu_order_items');
