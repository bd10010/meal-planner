-- Privacy check for 5d's friends and browsing (docs/PLAN_5d.md,
-- 20261229200000_friends.sql). Run it with:
--   supabase db query --remote --yes -f supabase/checks/friends_rls.sql
-- Like shared_plans_rls.sql it is ONE statement that always ends in an
-- error, so Postgres rolls back everything it wrote (L-285). Success is
-- the error "ROLLED BACK: all N checks passed".
--
-- Three made-up accounts: A has a recipe of each kind, B becomes A's
-- friend, C is a stranger who also tries to cheat. Real recipes may be on
-- the server, so lists are only checked for A's.
do $check$
declare
  ua constant uuid := 'aaaaaaaa-0000-4000-8000-0000000005da';
  ub constant uuid := 'bbbbbbbb-0000-4000-8000-0000000005db';
  uc constant uuid := 'cccccccc-0000-4000-8000-0000000005dc';
  pa constant uuid := 'aaaaaaaa-1111-4000-8000-0000000005da';
  pb constant uuid := 'bbbbbbbb-1111-4000-8000-0000000005db';
  pc constant uuid := 'cccccccc-1111-4000-8000-0000000005dc';
  r_all constant uuid := 'ffffffff-5d00-4000-8000-000000000001';
  r_friends constant uuid := 'ffffffff-5d00-4000-8000-000000000002';
  r_me constant uuid := 'ffffffff-5d00-4000-8000-000000000003';
  r_cheat constant uuid := 'ffffffff-5d00-4000-8000-000000000004';
  c_plan constant uuid := 'dddddddd-5d00-4000-8000-00000000000d';
  as_a constant text :=
    json_build_object('sub', ua, 'role', 'authenticated')::text;
  as_b constant text :=
    json_build_object('sub', ub, 'role', 'authenticated')::text;
  as_c constant text :=
    json_build_object('sub', uc, 'role', 'authenticated')::text;
  photo_all constant text := ua::text || '/5d-all.jpg';
  photo_friends constant text := ua::text || '/5d-friends.jpg';
  photo_me constant text := ua::text || '/5d-me.jpg';
  answer jsonb;
  code text;
  code2 text;
  one text;
  n integer;
  checks integer := 0;
begin
  insert into auth.users (id, aud, role, email)
  values (ua, 'authenticated', 'authenticated', 'rls-5d-a@example.invalid'),
         (ub, 'authenticated', 'authenticated', 'rls-5d-b@example.invalid'),
         (uc, 'authenticated', 'authenticated', 'rls-5d-c@example.invalid');
  insert into public.profiles (id, user_id, display_name)
  values (pa, ua, 'RLS5D Anna'), (pb, ub, 'RLS5D Bert'), (pc, uc, 'RLS5D 50%');

  -- Anonymous: no RPC, no table.
  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  foreach one in array array[
    'select public.browse_recipes()',
    'select public.search_recipes(''zz'')',
    'select public.search_people(''zz'')',
    'select public.my_friends()',
    format('select public.person_page(%L)', pa),
    format('select public.open_recipe(%L)', r_all),
    'select count(*) from public.friend_links',
    'select count(*) from public.friend_codes',
    'select count(*) from public.recipe_likes'
  ] loop
    begin
      execute one;
      raise exception 'FAIL anon ran: %', one;
    exception when insufficient_privilege then checks := checks + 1;
    end;
  end loop;

  -- A's recipes and photos.
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', as_a, true);
  insert into public.recipes (id, owner_id, title, visibility, data) values
    (r_all, pa, 'Rls5d chili', 'public', jsonb_build_object('recipe',
      jsonb_build_object('coverPhoto', photo_all, 'ingredients',
        jsonb_build_array(jsonb_build_object('name', 'rls5d_bean'))))),
    (r_friends, pa, 'Rls5d stew', 'friends', jsonb_build_object('recipe',
      jsonb_build_object('steps',
        jsonb_build_array(jsonb_build_object('photo', photo_friends))))),
    (r_me, pa, 'Rls5d secret', 'private', jsonb_build_object('recipe',
      jsonb_build_object('coverPhoto', photo_me)));
  insert into storage.objects (bucket_id, name)
  values ('photos', photo_all), ('photos', photo_friends),
         ('photos', photo_me);
  begin
    update public.recipes set visibility = 'anyone' where id = r_me;
    raise exception 'FAIL an unknown visibility was stored';
  exception when check_violation then checks := checks + 1;
  end;
  -- A's own page shows what others see: not the Only me one.
  answer := public.person_page(pa);
  if jsonb_array_length(answer -> 'recipes') <> 2 then
    raise exception 'FAIL own page: %', answer;
  end if;
  begin
    perform public.like_recipe(r_all, true);
    raise exception 'FAIL A liked their own recipe';
  exception when raise_exception then
    if sqlerrm <> 'own_recipe' then raise; end if;
  end;
  checks := checks + 2;

  -- C, a stranger, signed in: the tables and helpers stay shut.
  perform set_config('request.jwt.claims', as_c, true);
  foreach one in array array[
    'select count(*) from public.friend_links',
    'select count(*) from public.friend_codes',
    'select count(*) from public.recipe_likes',
    format('insert into public.friend_links (from_id, to_id, accepted_at) '
      'values (%L, %L, now())', pa, pc),
    format('insert into public.recipe_likes values (%L, %L)', r_all, pb),
    format('select private.can_browse(%L)', r_me),
    format('select private.recipe_card(%L, %L)', r_me, pa),
    format('select private.new_code(%L)', pa)
  ] loop
    begin
      execute one;
      raise exception 'FAIL C ran: %', one;
    exception when insufficient_privilege then checks := checks + 1;
    end;
  end loop;

  -- Phones still pull nothing of a stranger's (rows allowed by the read
  -- policies are copied to the phone).
  select count(*) into n from public.recipes where owner_id = pa;
  if n <> 0 then raise exception 'FAIL C can pull % of A''s recipes', n; end if;
  select count(*) into n from public.profiles where id <> pc;
  if n <> 0 then raise exception 'FAIL C can pull % profiles', n; end if;
  checks := checks + 2;

  -- C sees the Everyone one, everywhere, and only that.
  select count(*) into n from jsonb_array_elements(public.browse_recipes()) x
  where x ->> 'owner_id' = pa::text;
  if n <> 1 then raise exception 'FAIL C browsed % of A''s', n; end if;
  if jsonb_array_length(public.browse_recipes(true)) <> 0 then
    raise exception 'FAIL C has friends'' recipes without friends';
  end if;
  if jsonb_array_length(public.search_recipes('rls5d')) <> 1
    or jsonb_array_length(public.search_recipes('RLS5D_bean')) <> 1
    or jsonb_array_length(public.search_recipes('rls5d%bean')) <> 0 then
    raise exception 'FAIL C''s search: %', public.search_recipes('rls5d');
  end if;
  answer := public.person_page(pa);
  if jsonb_array_length(answer -> 'recipes') <> 1
    or answer ->> 'status' <> 'none' then
    raise exception 'FAIL C''s view of A''s page: %', answer;
  end if;
  answer := public.open_recipe(r_all);
  if answer #>> '{recipe,id}' <> r_all::text
    or answer ->> 'owner_name' <> 'RLS5D Anna' then
    raise exception 'FAIL C opening it: %', answer;
  end if;
  checks := checks + 5;
  foreach one in array array[
    format('select public.open_recipe(%L)', r_friends),
    format('select public.open_recipe(%L)', r_me),
    format('select public.like_recipe(%L, true)', r_friends),
    format('select public.recipe_likes_of(%L)', r_me)
  ] loop
    begin
      execute one;
      raise exception 'FAIL C ran: %', one;
    exception when raise_exception then
      if sqlerrm <> 'no_recipe' then raise; end if;
      checks := checks + 1;
    end;
  end loop;
  select count(*) into n from storage.objects
  where bucket_id = 'photos' and split_part(name, '/', 1) = ua::text;
  if n <> 1 then raise exception 'FAIL C sees % of A''s photos', n; end if;
  checks := checks + 1;

  -- People by name: never an email or an account id; % means itself.
  answer := public.search_people('rls5d');
  if jsonb_array_length(answer) <> 2
    or answer::text ~ '(example\.invalid|0000-4000-8000-0000000005d)'
    or (select string_agg(k, ',' order by k)
        from jsonb_object_keys(answer -> 0) k)
      <> 'id,is_private,name,status,username' then
    raise exception 'FAIL people: %', answer;
  end if;
  if jsonb_array_length(public.search_people('5D%A')) <> 0 then
    raise exception 'FAIL %% matched anything';
  end if;
  checks := checks + 2;

  -- C names A's private photo in a recipe of C's: still not shown.
  insert into public.recipes (id, owner_id, title, visibility, data)
  values (r_cheat, pc, 'Rls5d cheat', 'public', jsonb_build_object('recipe',
    jsonb_build_object('coverPhoto', photo_me)));
  select count(*) into n from storage.objects
  where bucket_id = 'photos' and name = photo_me;
  if n <> 0 then raise exception 'FAIL C saw a photo by naming it'; end if;
  checks := checks + 1;

  -- C puts A's recipes on a plan of C's: still not readable.
  perform public.create_shared_plan(c_plan, 'Cheat', '2027-01-09',
    '2027-01-09');
  insert into public.planned_meals (id, plan_id, day, slot, mode, recipe_id)
  values (gen_random_uuid(), c_plan, '2027-01-09', 'dinner', 'cook', r_all),
         (gen_random_uuid(), c_plan, '2027-01-09', 'dinner', 'cook', r_me);
  select count(*) into n from public.recipes where owner_id = pa;
  if n <> 0 then raise exception 'FAIL C read % through a plan', n; end if;
  select count(*) into n from storage.objects
  where bucket_id = 'photos' and name = photo_me;
  if n <> 0 then raise exception 'FAIL C saw a photo through a plan'; end if;
  checks := checks + 2;

  -- B likes: counted once, and says who only to friends (D-310); A and B
  -- aren't yet.
  perform set_config('request.jwt.claims', as_b, true);
  perform public.like_recipe(r_all, true);
  answer := public.like_recipe(r_all, true);
  if answer <> '{"likes": 1, "liked": true, "liked_by": []}'::jsonb then
    raise exception 'FAIL like: %', answer;
  end if;
  perform set_config('request.jwt.claims', as_a, true);
  answer := public.recipe_likes_of(r_all);
  if answer <> '{"likes": 1, "liked": false, "liked_by": []}'::jsonb then
    raise exception 'FAIL A''s view of the like: %', answer;
  end if;
  checks := checks + 2;

  -- B asks A. Nobody but A can say yes, and asking shows B nothing new.
  perform set_config('request.jwt.claims', as_b, true);
  if public.request_friend(pa) ->> 'status' <> 'sent' then
    raise exception 'FAIL request';
  end if;
  if public.request_friend(pa) ->> 'status' <> 'sent'
    or public.accept_friend(pa) ->> 'status' <> 'sent' then
    raise exception 'FAIL B said yes for A';
  end if;
  if jsonb_array_length(public.person_page(pa) -> 'recipes') <> 1 then
    raise exception 'FAIL asking showed B more';
  end if;
  perform set_config('request.jwt.claims', as_c, true);
  if public.accept_friend(pb) ->> 'status' <> 'none'
    or public.accept_friend(pa) ->> 'status' <> 'none' then
    raise exception 'FAIL C accepted someone else''s request';
  end if;
  perform set_config('request.jwt.claims', as_a, true);
  if public.my_friends() #>> '{people,0,status}' <> 'received'
    or public.accept_friend(pb) ->> 'status' <> 'friend' then
    raise exception 'FAIL A accepting';
  end if;
  checks := checks + 5;

  -- Friends: B sees two, their photos too; never the Only me one.
  perform set_config('request.jwt.claims', as_b, true);
  if jsonb_array_length(public.browse_recipes(true)) <> 2
    or jsonb_array_length(public.person_page(pa) -> 'recipes') <> 2 then
    raise exception 'FAIL friend sees: %', public.browse_recipes(true);
  end if;
  perform public.open_recipe(r_friends);
  begin
    perform public.open_recipe(r_me);
    raise exception 'FAIL a friend opened an Only me recipe';
  exception when raise_exception then
    if sqlerrm <> 'no_recipe' then raise; end if;
  end;
  select count(*) into n from storage.objects
  where bucket_id = 'photos' and split_part(name, '/', 1) = ua::text;
  if n <> 2 then raise exception 'FAIL a friend sees % photos', n; end if;
  select count(*) into n from public.recipes where owner_id = pa;
  if n <> 0 then raise exception 'FAIL a friend pulls % recipes', n; end if;
  checks := checks + 5;

  -- A's account goes private: strangers see nothing, friends still do.
  perform set_config('request.jwt.claims', as_a, true);
  perform public.set_account_private(true);
  perform set_config('request.jwt.claims', as_c, true);
  answer := public.person_page(pa);
  if jsonb_array_length(answer -> 'recipes') <> 0
    or not (answer ->> 'is_private')::boolean
    or jsonb_array_length(public.search_recipes('rls5d')) <> 0 then
    raise exception 'FAIL private account: %', answer;
  end if;
  begin
    perform public.open_recipe(r_all);
    raise exception 'FAIL C opened a private account''s recipe';
  exception when raise_exception then
    if sqlerrm <> 'no_recipe' then raise; end if;
  end;
  select count(*) into n from storage.objects
  where bucket_id = 'photos' and split_part(name, '/', 1) = ua::text;
  if n <> 0 then raise exception 'FAIL C sees % private photos', n; end if;
  perform set_config('request.jwt.claims', as_b, true);
  if jsonb_array_length(public.browse_recipes(true)) <> 2 then
    raise exception 'FAIL a private account hid from a friend';
  end if;
  -- Only A's own setting changed.
  if (public.my_friends() ->> 'is_private')::boolean then
    raise exception 'FAIL B went private too';
  end if;
  checks := checks + 5;

  -- Not friends any more: like a stranger again.
  -- Its own statement: a `stable` function sees the data as it was when
  -- the statement calling it began, so looking in the same one would still
  -- show them as friends. (The app's calls are always separate.)
  answer := public.remove_friend(pa);
  if answer ->> 'status' <> 'none' then
    raise exception 'FAIL unfriending: %', answer;
  end if;
  answer := public.browse_recipes(true);
  if jsonb_array_length(answer) <> 0 then
    raise exception 'FAIL browsing after unfriending: %', answer;
  end if;
  answer := public.person_page(pa);
  if jsonb_array_length(answer -> 'recipes') <> 0 then
    raise exception 'FAIL the page after unfriending: %', answer;
  end if;
  select count(*) into n from storage.objects
  where bucket_id = 'photos' and split_part(name, '/', 1) = ua::text;
  if n <> 0 then raise exception 'FAIL % photos after unfriending', n; end if;
  checks := checks + 4;

  -- Codes: typed any way, friends at once; a new one ends the old one.
  perform set_config('request.jwt.claims', as_a, true);
  code := public.my_friends() ->> 'code';
  if code !~ '^[2-9A-HJ-NP-Z]{8}$' or public.my_friends() ->> 'code' <> code then
    raise exception 'FAIL code %', code;
  end if;
  begin
    perform public.add_friend_by_code(code);
    raise exception 'FAIL A added themselves';
  exception when raise_exception then
    if sqlerrm <> 'own_code' then raise; end if;
  end;
  perform set_config('request.jwt.claims', as_c, true);
  if public.add_friend_by_code(
    lower(substr(code, 1, 4) || '-' || substr(code, 5))
  ) ->> 'status' <> 'friend' then
    raise exception 'FAIL adding by code';
  end if;
  perform set_config('request.jwt.claims', as_a, true);
  code2 := public.new_friend_code();
  perform set_config('request.jwt.claims', as_b, true);
  begin
    perform public.add_friend_by_code(code);
    raise exception 'FAIL an old code still works';
  exception when raise_exception then
    if sqlerrm <> 'no_friend_code' then raise; end if;
  end;
  if public.add_friend_by_code(code2) ->> 'status' <> 'friend' then
    raise exception 'FAIL the new code';
  end if;
  checks := checks + 5;

  -- Hidden or deleted later: gone for friends as well.
  perform set_config('request.jwt.claims', as_a, true);
  update public.recipes set visibility = 'private' where id = r_friends;
  update public.recipes set deleted_at = now() where id = r_all;
  perform set_config('request.jwt.claims', as_b, true);
  if jsonb_array_length(public.browse_recipes(true)) <> 0 then
    raise exception 'FAIL hidden recipes still show: %',
      public.browse_recipes(true);
  end if;
  checks := checks + 1;

  raise exception 'ROLLED BACK: all % checks passed', checks;
end
$check$;
