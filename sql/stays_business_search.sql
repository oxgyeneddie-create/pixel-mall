-- Lets guests read business names, so search can match them.
drop policy if exists businesses_public_read on public.businesses;
create policy businesses_public_read on public.businesses
  for select using (true);
grant select on public.businesses to anon, authenticated;
