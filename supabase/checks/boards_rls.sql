-- Check for discussion boards (5f, 20261230200000_boards.sql,
-- 20261230500000_board_photos.sql). Run it with:
--   supabase db query --remote --yes -f supabase/checks/boards_rls.sql
-- Like friends_rls.sql it is ONE statement that always ends in an error,
-- so Postgres rolls back everything it wrote (L-285). Success is the error
-- "ROLLED BACK: all N checks passed".
--
-- A makes a board and has recipes; B posts there; C is a stranger who
-- also tries to cheat; D is an admin.
do $check$
declare
  ua constant uuid := 'aaaaaaaa-0000-4000-8000-0000000005fa';
  ub constant uuid := 'bbbbbbbb-0000-4000-8000-0000000005fb';
  uc constant uuid := 'cccccccc-0000-4000-8000-0000000005fc';
  ud constant uuid := 'dddddddd-0000-4000-8000-0000000005fd';
  pa constant uuid := 'aaaaaaaa-1111-4000-8000-0000000005fa';
  pb constant uuid := 'bbbbbbbb-1111-4000-8000-0000000005fb';
  pc constant uuid := 'cccccccc-1111-4000-8000-0000000005fc';
  pd constant uuid := 'dddddddd-1111-4000-8000-0000000005fd';
  questions constant uuid := '5f000000-0000-4000-8000-000000000001';
  bo constant uuid := 'eeeeeeee-5f00-4000-8000-000000000001';
  bo2 constant uuid := 'eeeeeeee-5f00-4000-8000-000000000002';
  p1 constant uuid := 'ffffffff-5f00-4000-8000-000000000001';
  p2 constant uuid := 'ffffffff-5f00-4000-8000-000000000002';
  p3 constant uuid := 'ffffffff-5f00-4000-8000-000000000003';
  p4 constant uuid := 'ffffffff-5f00-4000-8000-000000000004';
  r1 constant uuid := '99999999-5f00-4000-8000-000000000001';
  r2 constant uuid := '99999999-5f00-4000-8000-000000000002';
  r3 constant uuid := '99999999-5f00-4000-8000-000000000003';
  rec_all constant uuid := '88888888-5f00-4000-8000-000000000001';
  rec_friends constant uuid := '88888888-5f00-4000-8000-000000000002';
  rec_me constant uuid := '88888888-5f00-4000-8000-000000000003';
  p5 constant uuid := 'ffffffff-5f00-4000-8000-000000000005';
  photo_1 constant text := ub || '/12345678-5f00-4000-8000-000000000001.jpg';
  photo_2 constant text := ub || '/12345678-5f00-4000-8000-000000000002.png';
  photo_c constant text := uc || '/12345678-5f00-4000-8000-000000000003.jpg';
  as_a constant text :=
    json_build_object('sub', ua, 'role', 'authenticated')::text;
  as_b constant text :=
    json_build_object('sub', ub, 'role', 'authenticated')::text;
  as_c constant text :=
    json_build_object('sub', uc, 'role', 'authenticated')::text;
  as_d constant text :=
    json_build_object('sub', ud, 'role', 'authenticated')::text;
  answer jsonb;
  one text;
  pair text[];
  n integer;
  checks integer := 0;
begin
  insert into auth.users (id, aud, role, email)
  values (ua, 'authenticated', 'authenticated', 'rls-5f-a@example.invalid'),
         (ub, 'authenticated', 'authenticated', 'rls-5f-b@example.invalid'),
         (uc, 'authenticated', 'authenticated', 'rls-5f-c@example.invalid'),
         (ud, 'authenticated', 'authenticated', 'rls-5f-d@example.invalid');
  insert into public.profiles (id, user_id, display_name, is_private)
  values (pa, ua, 'Rls5f Anna', false), (pb, ub, 'Rls5f Bert', true),
         (pc, uc, 'Rls5f Cleo', false), (pd, ud, 'Rls5f Dora', false);
  insert into public.app_admins (profile_id) values (pd);
  insert into public.friend_links (from_id, to_id, accepted_at)
  values (pa, pb, now());
  insert into public.recipes (id, owner_id, title, visibility, data) values
    (rec_all, pa, 'Rls5f chili', 'public', '{"recipe": {}}'),
    (rec_friends, pa, 'Rls5f stew', 'friends', '{"recipe": {}}'),
    (rec_me, pa, 'Rls5f secret', 'private', '{"recipe": {}}');

  -- Anonymous: no RPC, no table.
  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  foreach one in array array[
    'select public.board_list()',
    'select public.board_feed()',
    format('select public.board_thread(%L)', p1),
    format('select public.create_board(%L, ''Rls5f x'', '''')', bo),
    format('select public.add_board_post(%L, %L, ''x'')', p1, questions),
    format('select public.board_vote(%L, null, 1)', p1),
    'select count(*) from public.boards',
    'select count(*) from public.board_posts',
    'select count(*) from public.board_replies'
  ] loop
    begin
      execute one;
      raise exception 'FAIL anon ran: %', one;
    exception when insufficient_privilege then checks := checks + 1;
    end;
  end loop;

  -- Signed in: the tables and helpers stay shut.
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', as_c, true);
  foreach one in array array[
    'select count(*) from public.boards',
    'select count(*) from public.board_posts',
    'select count(*) from public.board_replies',
    'select count(*) from public.board_votes',
    'select count(*) from public.board_hides',
    'select count(*) from public.app_admins',
    format('insert into public.app_admins values (%L)', pc),
    format('insert into public.board_posts (id, board_id, author_id, title) '
      'values (%L, %L, %L, ''x'')', p4, questions, pa),
    format('select private.keeps_board(%L, %L)', questions, pd),
    format('select private.board_recipe(%L, %L)', rec_me, pa),
    format('select private.board_post_card(%L, %L, true)', p1, pa)
  ] loop
    begin
      execute one;
      raise exception 'FAIL C ran: %', one;
    exception when insufficient_privilege then checks := checks + 1;
    end;
  end loop;

  -- A makes a board. Names are tidied, and each is taken once.
  perform set_config('request.jwt.claims', as_a, true);
  answer := public.create_board(bo, '  Rls5f   Air fryer ', ' Crispy ');
  if answer ->> 'name' <> 'Rls5f Air fryer' or answer ->> 'about' <> 'Crispy'
    or not (answer ->> 'keeper')::boolean
    or (answer ->> 'posts')::integer <> 0 then
    raise exception 'FAIL making a board: %', answer;
  end if;
  -- Sent again: the same one.
  perform public.create_board(bo, 'Rls5f Air fryer', 'Crispy');
  checks := checks + 2;
  perform set_config('request.jwt.claims', as_b, true);
  foreach pair slice 1 in array array[
    [format('select public.create_board(%L, ''rls5f AIRFRYER'', '''')', bo2),
      'board_taken'],
    [format('select public.create_board(%L, '' x '', '''')', bo2),
      'bad_board'],
    [format('select public.create_board(%L, %L, '''')', bo2, repeat('x', 31)),
      'bad_board'],
    [format('select public.create_board(%L, ''Rls5f B'', %L)', bo2,
      repeat('x', 201)), 'bad_board'],
    [format('select public.create_board(%L, ''Rls5f mine now'', '''')', bo),
      'bad_board'],
    [format('select public.update_board(%L, ''Rls5f B'', '''')', bo),
      'not_yours'],
    [format('select public.delete_board(%L)', bo), 'not_yours'],
    [format('select public.restore_board(%L)', bo), 'no_board'],
    [format('select public.delete_board(%L)', questions), 'not_yours'],
    [format('select public.add_board_post(%L, %L, '' '')', p1, bo),
      'bad_post'],
    [format('select public.add_board_post(%L, %L, %L)', p1, bo,
      repeat('x', 201)), 'bad_post'],
    [format('select public.add_board_post(%L, %L, ''x'', %L)', p1, bo,
      repeat('x', 5001)), 'bad_post'],
    [format('select public.add_board_post(%L, %L, ''x'')', p1, bo2),
      'no_board'],
    [format('select public.board_feed(%L)', bo2), 'no_board'],
    [format('select public.board_thread(%L)', p1), 'no_post']
  ] loop
    begin
      execute pair[1];
      raise exception 'FAIL B ran: %', pair[1];
    exception when raise_exception then
      if sqlerrm <> pair[2] then raise; end if;
      checks := checks + 1;
    end;
  end loop;

  -- B, a private account, posts: everyone sees it, by username, without
  -- an email or an account id. Sent twice, it's there once.
  answer := public.add_board_post(p1, bo, ' Mushy   rice? ',
    E'\n It sticks. 100% of the time \n', rec_friends);
  if answer ->> 'title' <> 'Mushy rice?'
    or answer ->> 'body' <> 'It sticks. 100% of the time'
    or not (answer ->> 'mine')::boolean
    or answer ->> 'recipe_id' <> rec_friends::text
    or answer #>> '{recipe,title}' <> 'Rls5f stew' then
    raise exception 'FAIL posting: %', answer;
  end if;
  perform public.add_board_post(p1, bo, 'Mushy rice?', 'again', null);
  perform set_config('request.jwt.claims', as_c, true);
  answer := public.board_feed(bo);
  if jsonb_array_length(answer -> 'posts') <> 1
    or (answer ->> 'more')::boolean
    or answer #>> '{posts,0,body}' <> 'It sticks. 100% of the time'
    or answer #>> '{posts,0,author,username}' <> 'rls5fbert'
    or (answer #>> '{posts,0,mine}')::boolean
    or (answer #>> '{posts,0,can_remove}')::boolean
    or answer::text ~ '(example\.invalid|0000-4000-8000-0000000005f[a-d])' then
    raise exception 'FAIL C reads the board: %', answer;
  end if;
  checks := checks + 3;

  -- Its recipe is for A's friends: C learns only that there is one.
  if answer #> '{posts,0,recipe}' <> '{"hidden": true}'::jsonb
    or answer #> '{posts,0}' ? 'recipe_id'
    or answer::text like '%stew%' or answer::text like '%' || rec_friends || '%'
  then
    raise exception 'FAIL C learned of a friends'' recipe: %', answer;
  end if;
  answer := public.board_thread(p1);
  if answer #> '{post,recipe}' <> '{"hidden": true}'::jsonb
    or answer::text like '%' || rec_friends || '%' then
    raise exception 'FAIL C learned of it in the thread: %', answer;
  end if;
  -- Naming someone's Only me recipe in a post of your own shows nothing.
  answer := public.add_board_post(p2, questions, 'Rls5f cheat', '', rec_me);
  if answer -> 'recipe' <> '{"hidden": true}'::jsonb
    or answer::text like '%secret%' then
    raise exception 'FAIL C saw an Only me recipe: %', answer;
  end if;
  answer := public.edit_board_post(p2, 'Rls5f cheat', '', rec_all);
  if answer #>> '{recipe,title}' <> 'Rls5f chili'
    or not (answer ->> 'edited')::boolean then
    raise exception 'FAIL an Everyone recipe: %', answer;
  end if;
  checks := checks + 4;

  -- C can't change, remove or restore B's post; nor vote on C's own.
  foreach pair slice 1 in array array[
    [format('select public.edit_board_post(%L, ''x'', '''', null)', p1),
      'not_yours'],
    [format('select public.remove_board_post(%L)', p1), 'not_yours'],
    [format('select public.restore_board_post(%L)', p1), 'no_post'],
    [format('select public.add_board_post(%L, %L, ''mine'')', p1, bo),
      'bad_post'],
    [format('select public.board_vote(%L, null, 1)', p2), 'own_vote'],
    [format('select public.board_vote(%L, null, 2)', p1), 'bad_vote'],
    [format('select public.board_vote(%L, %L, 1)', p1, r1), 'bad_vote'],
    ['select public.board_vote(null, null, 1)', 'bad_vote'],
    [format('select public.board_vote(%L, null, null)', p1), 'bad_vote'],
    [format('select public.board_vote(%L, null, 1)', p4), 'no_post'],
    [format('select public.add_board_reply(%L, %L, null, '' '')', r1, p1),
      'bad_reply'],
    [format('select public.add_board_reply(%L, %L, null, ''x'')', r1, p4),
      'no_post'],
    [format('select public.add_board_reply(%L, %L, %L, ''x'')', r1, p1, r2),
      'no_reply']
  ] loop
    begin
      execute pair[1];
      raise exception 'FAIL C ran: %', pair[1];
    exception when raise_exception then
      if sqlerrm <> pair[2] then raise; end if;
      checks := checks + 1;
    end;
  end loop;

  -- Votes: one each, changed or taken back, below zero too.
  if public.board_vote(p1, null, 1) <> '{"score": 1, "my_vote": 1}'::jsonb
    or public.board_vote(p1, null, 1) <> '{"score": 1, "my_vote": 1}'::jsonb
    or public.board_vote(p1, null, -1)
      <> '{"score": -1, "my_vote": -1}'::jsonb then
    raise exception 'FAIL C''s votes';
  end if;
  perform set_config('request.jwt.claims', as_a, true);
  if public.board_vote(p1, null, -1) <> '{"score": -2, "my_vote": -1}'::jsonb
    or public.board_vote(p1, null, 0) <> '{"score": -1, "my_vote": 0}'::jsonb
  then
    raise exception 'FAIL A''s votes';
  end if;
  checks := checks + 2;

  -- Replies under replies. One can't hang under another post's.
  perform set_config('request.jwt.claims', as_c, true);
  answer := public.add_board_reply(r1, p1, null, ' Add more water ');
  if answer ->> 'body' <> 'Add more water' or answer ->> 'parent_id' is not null
  then
    raise exception 'FAIL a reply: %', answer;
  end if;
  perform set_config('request.jwt.claims', as_b, true);
  perform public.add_board_reply(r2, p1, r1, 'That made it worse');
  begin
    perform public.add_board_reply(r3, p2, r1, 'x');
    raise exception 'FAIL a reply under another post''s';
  exception when raise_exception then
    if sqlerrm <> 'no_reply' then raise; end if;
  end;
  if public.board_vote(null, r1, -1) <> '{"score": -1, "my_vote": -1}'::jsonb
  then
    raise exception 'FAIL a vote on a reply';
  end if;
  -- B wrote the post, but the board isn't B's: C's reply stays.
  foreach pair slice 1 in array array[
    [format('select public.remove_board_reply(%L)', r1), 'not_yours'],
    [format('select public.edit_board_reply(%L, ''x'')', r1), 'not_yours'],
    [format('select public.board_vote(null, %L, 1)', r2), 'own_vote'],
    [format('select public.edit_board_reply(%L, '''')', r2), 'bad_reply']
  ] loop
    begin
      execute pair[1];
      raise exception 'FAIL B ran: %', pair[1];
    exception when raise_exception then
      if sqlerrm <> pair[2] then raise; end if;
      checks := checks + 1;
    end;
  end loop;
  answer := public.edit_board_reply(r2, 'That made it worse');
  if (answer ->> 'edited')::boolean then
    raise exception 'FAIL edited without a change';
  end if;
  answer := public.edit_board_reply(r2, 'That made it much worse');
  if not (answer ->> 'edited')::boolean then
    raise exception 'FAIL editing a reply';
  end if;
  checks := checks + 6;

  -- C deletes theirs: the one under it stays, its own words are gone.
  perform set_config('request.jwt.claims', as_c, true);
  perform public.remove_board_reply(r1);
  answer := public.board_thread(p1);
  if jsonb_array_length(answer -> 'replies') <> 2
    or not (answer #>> '{replies,0,deleted}')::boolean
    or answer #> '{replies,0}' ? 'author'
    or answer::text like '%more water%'
    or (answer #>> '{post,replies}')::integer <> 1 then
    raise exception 'FAIL a deleted reply: %', answer;
  end if;
  perform set_config('request.jwt.claims', as_b, true);
  perform public.remove_board_reply(r2);
  answer := public.board_thread(p1);
  if jsonb_array_length(answer -> 'replies') <> 0 then
    raise exception 'FAIL only deleted ones left: %', answer;
  end if;
  begin
    perform public.restore_board_reply(r1);
    raise exception 'FAIL B restored C''s';
  exception when raise_exception then
    if sqlerrm <> 'no_reply' then raise; end if;
  end;
  perform public.restore_board_reply(r2);
  checks := checks + 3;

  -- Order: active (a reply counts), new, top; search; hiding a board.
  perform set_config('request.jwt.claims', as_a, true);
  answer := public.add_board_post(p3, bo, 'Rls5f newer', '');
  -- now() stands still in here: put them apart in time.
  perform set_config('role', 'postgres', true);
  update public.board_posts set created_at = now() - interval '3 hours'
    where id = p1;
  update public.board_posts set created_at = now() - interval '2 hours'
    where id = p3;
  update public.board_replies set created_at = now() - interval '1 hour'
    where id = r2;
  perform set_config('role', 'authenticated', true);
  if public.board_feed(bo, 'active') #>> '{posts,0,id}' <> p1::text
    or public.board_feed(bo, 'new') #>> '{posts,0,id}' <> p3::text
    or public.board_feed(bo, 'top') #>> '{posts,0,id}' <> p3::text then
    raise exception 'FAIL the order';
  end if;
  if jsonb_array_length(public.board_feed(bo, 'new', 'MUCH worse') -> 'posts')
      <> 1
    or jsonb_array_length(public.board_feed(bo, 'new', '100%') -> 'posts')
      <> 1
    or jsonb_array_length(public.board_feed(bo, 'new', '1%0') -> 'posts')
      <> 0
    or jsonb_array_length(public.board_feed(bo, 'new', 'more water')
      -> 'posts') <> 0
    or jsonb_array_length(public.board_feed(bo, 'new', '', 1) -> 'posts')
      <> 1 then
    raise exception 'FAIL searching';
  end if;
  perform public.hide_board(bo, true);
  select count(*) into n
  from jsonb_array_elements(public.board_feed() -> 'posts') x
  where x ->> 'board_id' = bo::text;
  if n <> 0 or jsonb_array_length(public.board_feed(bo) -> 'posts') <> 2 then
    raise exception 'FAIL hiding';
  end if;
  perform set_config('request.jwt.claims', as_b, true);
  select count(*) into n
  from jsonb_array_elements(public.board_feed(null, 'new') -> 'posts') x
  where x ->> 'board_id' = bo::text;
  if n <> 2 then raise exception 'FAIL A''s hiding hid it from B: %', n; end if;
  checks := checks + 4;

  -- A made the board, so A can take B's post down; B can't put it back,
  -- A can. A can't edit it.
  perform set_config('request.jwt.claims', as_a, true);
  if not (public.board_thread(p1) #>> '{post,can_remove}')::boolean then
    raise exception 'FAIL A may remove, but isn''t told';
  end if;
  begin
    perform public.edit_board_post(p1, 'x', '', null);
    raise exception 'FAIL A put words in B''s mouth';
  exception when raise_exception then
    if sqlerrm <> 'not_yours' then raise; end if;
  end;
  perform public.remove_board_post(p1);
  perform set_config('request.jwt.claims', as_b, true);
  foreach pair slice 1 in array array[
    [format('select public.restore_board_post(%L)', p1), 'no_post'],
    [format('select public.edit_board_post(%L, ''x'', '''', null)', p1),
      'no_post'],
    [format('select public.add_board_post(%L, %L, ''again'')', p1, bo),
      'bad_post'],
    [format('select public.board_thread(%L)', p1), 'no_post'],
    [format('select public.add_board_reply(%L, %L, null, ''x'')', r3, p1),
      'no_post'],
    [format('select public.board_vote(null, %L, 1)', r2), 'no_reply']
  ] loop
    begin
      execute pair[1];
      raise exception 'FAIL B, after it was taken down, ran: %', pair[1];
    exception when raise_exception then
      if sqlerrm <> pair[2] then raise; end if;
      checks := checks + 1;
    end;
  end loop;
  perform set_config('request.jwt.claims', as_a, true);
  perform public.restore_board_post(p1);
  checks := checks + 3;
  -- But not on a board that isn't A's.
  begin
    perform public.remove_board_post(p2);
    raise exception 'FAIL A removed a post on another board';
  exception when raise_exception then
    if sqlerrm <> 'not_yours' then raise; end if;
    checks := checks + 1;
  end;

  -- D, an admin, looks after every board.
  perform set_config('request.jwt.claims', as_d, true);
  perform public.remove_board_post(p2);
  perform public.remove_board_reply(r2);
  perform public.update_board(bo, 'Rls5f Fryers', '');
  perform public.delete_board(bo);
  checks := checks + 4;

  -- A deleted board takes its posts along, frees its name, and comes back
  -- with them, unless its name is taken by then.
  perform set_config('request.jwt.claims', as_b, true);
  begin
    perform public.board_thread(p1);
    raise exception 'FAIL a deleted board''s post still opens';
  exception when raise_exception then
    if sqlerrm <> 'no_post' then raise; end if;
  end;
  select count(*) into n
  from jsonb_array_elements(public.board_list()) x
  where x ->> 'id' = bo::text;
  if n <> 0 then raise exception 'FAIL a deleted board is listed'; end if;
  perform public.create_board(bo2, 'rls5f fryers', '');
  perform set_config('request.jwt.claims', as_d, true);
  begin
    perform public.restore_board(bo);
    raise exception 'FAIL two boards of one name';
  exception when raise_exception then
    if sqlerrm <> 'board_taken' then raise; end if;
  end;
  perform public.delete_board(bo2);
  perform public.restore_board(bo);
  perform public.board_thread(p1);
  checks := checks + 4;

  -- The app's own boards come first.
  if public.board_list() #>> '{0,name}' <> 'Questions'
    or public.board_list() #>> '{1,name}' <> 'General' then
    raise exception 'FAIL the first boards';
  end if;
  checks := checks + 1;

  -- Photos (D-370): B's post with two, in B's order.
  perform set_config('role', 'postgres', true);
  insert into storage.objects (bucket_id, name)
  values ('photos', photo_1), ('photos', photo_2), ('photos', photo_c);
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', as_b, true);
  answer := public.add_board_post(p5, bo, 'Rls5f photos', '',
    p_photos => array[photo_2, photo_1]);
  if answer -> 'photos' <> jsonb_build_array(photo_2, photo_1)
    or public.board_thread(p1) #> '{post,photos}' <> '[]'::jsonb then
    raise exception 'FAIL a post with photos: %', answer;
  end if;
  -- A build that doesn't know photos edits the words: the photos stay.
  answer := public.edit_board_post(p5, 'Rls5f photos', 'more', null);
  if answer -> 'photos' <> jsonb_build_array(photo_2, photo_1) then
    raise exception 'FAIL an older build took the photos off: %', answer;
  end if;
  checks := checks + 2;
  foreach one in array array[
    -- Someone else's, a way round to it, no path at all, one of nothing,
    -- an array of arrays, too many.
    format('array[%L]', photo_c),
    format('array[%L, %L]', photo_1, photo_c),
    format('array[%L]', ub || '/../' || photo_c),
    'array[''x.jpg'']',
    format('array[%L, null]', photo_1),
    format('array[array[%L]]', photo_1),
    format('array_fill(%L::text, array[5])', photo_1)
  ] loop
    begin
      execute format('select public.add_board_post(%L, %L, ''x'', '
        'p_photos => %s)', p4, bo, one);
      raise exception 'FAIL B posted with %', one;
    exception when raise_exception then
      if sqlerrm <> 'bad_post' then raise; end if;
    end;
    begin
      execute format('select public.edit_board_post(%L, ''x'', '''', null, '
        '%s)', p5, one);
      raise exception 'FAIL B changed it to %', one;
    exception when raise_exception then
      if sqlerrm <> 'bad_post' then raise; end if;
    end;
    checks := checks + 2;
  end loop;
  -- C, a stranger to B's private account, sees them; signed out, nobody.
  perform set_config('request.jwt.claims', as_c, true);
  select count(*) into n from storage.objects
  where name in (photo_1, photo_2);
  if n <> 2 then raise exception 'FAIL C sees % of 2 photos', n; end if;
  if public.board_feed(bo, 'new') #>> '{posts,0,photos,0}' <> photo_2 then
    raise exception 'FAIL the list has no photo';
  end if;
  begin
    perform private.check_board_photos('{}');
    raise exception 'FAIL C ran a helper';
  exception when insufficient_privilege then null;
  end;
  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  select count(*) into n from storage.objects
  where name in (photo_1, photo_2);
  if n <> 0 then raise exception 'FAIL anon sees photos'; end if;
  checks := checks + 4;
  -- One taken off is nobody's but B's from then on.
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', as_b, true);
  answer := public.edit_board_post(p5, 'Rls5f photos', 'more', null,
    array[photo_1]);
  if answer -> 'photos' <> jsonb_build_array(photo_1) then
    raise exception 'FAIL taking a photo off: %', answer;
  end if;
  perform set_config('request.jwt.claims', as_c, true);
  select count(*) into n from storage.objects
  where name in (photo_1, photo_2);
  if n <> 1 then raise exception 'FAIL C sees a photo taken off'; end if;
  -- Taken down: C sees none. Nothing to clear away for a day.
  perform set_config('request.jwt.claims', as_b, true);
  perform public.remove_board_post(p5);
  if public.removed_board_photos() <> '[]'::jsonb then
    raise exception 'FAIL cleared away too soon';
  end if;
  perform public.forget_board_photos(array[p5]);
  perform public.restore_board_post(p5);
  if public.board_thread(p5) #> '{post,photos}'
    <> jsonb_build_array(photo_1) then
    raise exception 'FAIL Undo lost the photo';
  end if;
  perform public.remove_board_post(p5);
  perform set_config('request.jwt.claims', as_c, true);
  select count(*) into n from storage.objects where name = photo_1;
  if n <> 0 then raise exception 'FAIL C sees a deleted post''s photo'; end if;
  perform set_config('role', 'postgres', true);
  update public.board_posts set deleted_at = now() - interval '2 days'
    where id = p5;
  perform set_config('role', 'authenticated', true);
  -- Only B is told, and only B can say they're gone.
  if public.removed_board_photos() <> '[]'::jsonb then
    raise exception 'FAIL C is told of B''s photos';
  end if;
  perform public.forget_board_photos(array[p5]);
  perform set_config('request.jwt.claims', as_b, true);
  if public.removed_board_photos()
    <> jsonb_build_array(jsonb_build_object(
      'id', p5, 'photos', jsonb_build_array(photo_1))) then
    raise exception 'FAIL B isn''t told: %', public.removed_board_photos();
  end if;
  perform public.forget_board_photos(array[p5]);
  if public.removed_board_photos() <> '[]'::jsonb then
    raise exception 'FAIL told twice';
  end if;
  checks := checks + 7;

  raise exception 'ROLLED BACK: all % checks passed', checks;
end
$check$;
