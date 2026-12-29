-- 5c-1 step 7: recipe photos for shared plans (D-271, PLAN_5c1).
-- A private bucket: any signed-in account reads (the paths are random
-- UUIDs, and only photos of recipes on shared plans go up); each account
-- writes only its own folder, named after its user id:
-- photos/<auth.uid()>/<uuid>.jpg.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'photos',
  'photos',
  false,
  10485760,
  array['image/jpeg', 'image/png', 'image/webp', 'image/gif']
)
on conflict (id) do nothing;

create policy "Photos: signed-in accounts read"
  on storage.objects for select to authenticated
  using (bucket_id = 'photos');

create policy "Photos: you add to your own folder"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'photos'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  );

create policy "Photos: you replace in your own folder"
  on storage.objects for update to authenticated
  using (
    bucket_id = 'photos'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  )
  with check (
    bucket_id = 'photos'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  );

create policy "Photos: you delete from your own folder"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'photos'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  );
