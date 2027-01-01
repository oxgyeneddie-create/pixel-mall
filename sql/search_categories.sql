-- Adds the three categories from the search sketch, if missing.
insert into public.categories (name, slug, type, sort_order)
select v.name, v.slug, 'product', v.sort_order
from (values ('Stationery','stationery',90),
             ('Baby care','baby-care',91),
             ('Fragrance','fragrance',92)) as v(name, slug, sort_order)
where not exists (select 1 from public.categories c where c.slug = v.slug);
