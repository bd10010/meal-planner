-- Row-level security check for the `photos` bucket (5c-1 step 7,
-- 20261228000000_photos_bucket.sql). Run it with:
--   supabase db query --remote --yes -f supabase/checks/photos_rls.sql
-- Like shared_plans_rls.sql it is ONE statement that always ends in an
-- error, so Postgres rolls back everything it wrote (L-285). Success is
-- the error "ROLLED BACK: all N checks passed".
--
-- Two made-up accounts: A puts a photo in its own folder; B sees it only
-- once a recipe B may look at names it (5d), can never change it, and
-- can't write into A's folder. Anonymous sees none.
do $check$
declare
  ua constant uuid := 'aaaaaaaa-0000-4000-8000-0000000000a7';
  ub constant uuid := 'bbbbbbbb-0000-4000-8000-0000000000b7';
  pa constant uuid := 'aaaaaaaa-1111-4000-8000-0000000000a7';
  pb constant uuid := 'bbbbbbbb-1111-4000-8000-0000000000b7';
  photo_a text := ua::text || '/11111111-2222-4000-8000-000000000001.jpg';
  n integer;
  checks integer := 0;
  failed boolean;
begin
  insert into auth.users (id, aud, role, email)
  values (ua, 'authenticated', 'authenticated', 'rls-photo-a@example.invalid'),
         (ub, 'authenticated', 'authenticated', 'rls-photo-b@example.invalid');
  insert into public.profiles (id, user_id, display_name)
  values (pa, ua, 'RLS photo A'), (pb, ub, 'RLS photo B');

  -- A adds a photo to its own folder.
  perform set_config('role', 'authenticated', true);
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', ua, 'role', 'authenticated')::text,
    true
  );
  insert into storage.objects (bucket_id, name) values ('photos', photo_a);
  checks := checks + 1;

  -- A can't write into B's folder.
  failed := false;
  begin
    insert into storage.objects (bucket_id, name)
    values ('photos', ub::text || '/x.jpg');
  exception when insufficient_privilege then
    failed := true;
  end;
  if not failed then raise exception 'A wrote into B''s folder'; end if;
  checks := checks + 1;

  -- B doesn't see A's photo: no recipe names it.
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', ub, 'role', 'authenticated')::text,
    true
  );
  select count(*) into n from storage.objects
  where bucket_id = 'photos' and name = photo_a;
  if n <> 0 then raise exception 'B saw a photo no recipe names'; end if;
  checks := checks + 1;

  -- With a recipe for everyone that names it, B does...
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', ua, 'role', 'authenticated')::text,
    true
  );
  insert into public.recipes (id, owner_id, title, visibility, data)
  values (gen_random_uuid(), pa, 'Photo recipe', 'public',
    jsonb_build_object('recipe', jsonb_build_object('coverPhoto', photo_a)));
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', ub, 'role', 'authenticated')::text,
    true
  );
  select count(*) into n from storage.objects
  where bucket_id = 'photos' and name = photo_a;
  if n <> 1 then raise exception 'B could not see A''s photo (%)', n; end if;
  checks := checks + 1;

  -- ...but can't rename or replace it. (Deleting can't be tried here:
  -- storage.protect_delete() refuses every SQL delete on the table; the
  -- delete policy is the same folder rule as insert and update.)
  update storage.objects set name = ub::text || '/stolen.jpg'
  where bucket_id = 'photos' and name = photo_a;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'B changed A''s photo'; end if;
  checks := checks + 1;

  -- Nor can B add a photo under A's folder name.
  failed := false;
  begin
    insert into storage.objects (bucket_id, name)
    values ('photos', ua::text || '/y.jpg');
  exception when insufficient_privilege then
    failed := true;
  end;
  if not failed then raise exception 'B wrote into A''s folder'; end if;
  checks := checks + 1;

  -- Anonymous sees nothing.
  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  select count(*) into n from storage.objects where bucket_id = 'photos';
  if n <> 0 then raise exception 'anon saw % photos', n; end if;
  checks := checks + 1;

  raise exception 'ROLLED BACK: all % checks passed', checks;
end
$check$;
