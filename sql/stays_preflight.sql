-- sql/stays_preflight.sql
--
-- READ-ONLY. Run this first in the Supabase SQL editor and check the rows
-- against the notes. It changes nothing.

-- 1. Columns the Stays SQL and app rely on. Expect 17 rows.
select table_name, column_name, data_type
  from information_schema.columns
 where table_schema = 'public'
   and (
     (table_name = 'stores' and column_name in
        ('id', 'owner_id', 'store_type', 'is_active', 'name', 'category_id',
         'location', 'phone', 'whatsapp', 'logo_url', 'cover_url',
         'rating', 'review_count', 'description'))
     or (table_name = 'categories' and column_name in ('id', 'name'))
     or (table_name = 'users' and column_name in
        ('auth_id', 'display_name', 'username', 'phone'))
   )
 order by table_name, column_name;

-- 2. Does the owner helper from fnb_orders.sql exist? Expect 1 row.
select proname from pg_proc
 where pronamespace = 'public'::regnamespace and proname = 'is_store_owner';

-- 3. The exact name of the Stays category. Expect 1 row starting "Real Estate".
select id, name from public.categories where lower(name) like 'real estate%';

-- 4. Do the Stays tables already exist? 0 rows is expected the first time.
select table_name from information_schema.tables
 where table_schema = 'public'
   and table_name in ('stay_room_types', 'stay_bookings');
