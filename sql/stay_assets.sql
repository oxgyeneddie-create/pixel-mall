-- sql/stay_assets.sql
--
-- Public bucket for the fixed Stays home photos (hero, destinations,
-- Discovery chips). Anyone can read a public bucket's files by URL; nobody
-- can write to it from the app, because no insert/update/delete policy is
-- created. Upload the files from the Supabase dashboard (Storage >
-- stay-assets) under the names listed in lib/utils/stay_assets.dart.
--
-- Safe to run twice.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'stay-assets',
  'stay-assets',
  true,
  1048576,
  array['image/webp', 'image/jpeg', 'image/png']
)
on conflict (id) do update
  set public = true,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;
