-- Run BEFORE the app update: Profile and My properties read this column.
alter table public.stores add column if not exists deleted_at timestamptz;
notify pgrst, 'reload schema';
