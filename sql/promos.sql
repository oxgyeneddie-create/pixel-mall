-- Public bucket for promo banners. You upload in the Supabase dashboard;
-- the app can only list and read.
insert into storage.buckets (id, name, public) values ('promos', 'promos', true)
on conflict (id) do nothing;
drop policy if exists promos_read on storage.objects;
create policy promos_read on storage.objects for select using (bucket_id = 'promos');
