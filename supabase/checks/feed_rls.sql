-- Privacy check for 5e part B: posts, their photos, likes and comments,
-- and people you may know (docs/PLAN_5e.md, 20261230100000_feed.sql,
-- 20261230300000_post_photos.sql), and someone's posts on their page
-- (20261230600000_person_posts.sql). Run:
--   supabase db query --remote --yes -f supabase/checks/feed_rls.sql
-- Like friends_rls.sql it is ONE statement that always ends in an error,
-- so Postgres rolls back everything it wrote (L-285). Success is the error
-- "ROLLED BACK: all N checks passed".
--
-- A has recipes. B is A's friend and posts; D is a friend of B's alone; C
-- is a stranger who also tries to cheat. What a call changes is looked at
-- in the next statement, never the same one (L-307).
do $check$
declare
  ua constant uuid := 'aaaaaaaa-0000-4000-8000-0000000005ea';
  ub constant uuid := 'bbbbbbbb-0000-4000-8000-0000000005eb';
  uc constant uuid := 'cccccccc-0000-4000-8000-0000000005ec';
  ud constant uuid := 'dddddddd-0000-4000-8000-0000000005ed';
  pa constant uuid := 'aaaaaaaa-1111-4000-8000-0000000005ea';
  pb constant uuid := 'bbbbbbbb-1111-4000-8000-0000000005eb';
  pc constant uuid := 'cccccccc-1111-4000-8000-0000000005ec';
  pd constant uuid := 'dddddddd-1111-4000-8000-0000000005ed';
  r_all constant uuid := 'ffffffff-5e01-4000-8000-000000000001';
  r_friends constant uuid := 'ffffffff-5e01-4000-8000-000000000002';
  r_secret constant uuid := 'ffffffff-5e01-4000-8000-000000000003';
  r_copy constant uuid := 'ffffffff-5e01-4000-8000-000000000004';
  t_friends constant uuid := 'dddddddd-5e01-4000-8000-000000000001';
  t_copy constant uuid := 'dddddddd-5e01-4000-8000-000000000002';
  t_c constant uuid := 'dddddddd-5e01-4000-8000-000000000003';
  t_x constant uuid := 'dddddddd-5e01-4000-8000-00000000000f';
  c_a constant uuid := 'eeeeeeee-5e01-4000-8000-00000000000a';
  c_d constant uuid := 'eeeeeeee-5e01-4000-8000-00000000000d';
  c_r constant uuid := 'eeeeeeee-5e01-4000-8000-00000000000e';
  c_x constant uuid := 'eeeeeeee-5e01-4000-8000-00000000000f';
  photo constant text := ub || '/12345678-5e01-4000-8000-000000000001.jpg';
  photo_2 constant text := ub || '/12345678-5e01-4000-8000-000000000003.png';
  photo_a constant text := ua || '/12345678-5e01-4000-8000-000000000002.jpg';
  as_a constant text :=
    json_build_object('sub', ua, 'role', 'authenticated')::text;
  as_b constant text :=
    json_build_object('sub', ub, 'role', 'authenticated')::text;
  as_c constant text :=
    json_build_object('sub', uc, 'role', 'authenticated')::text;
  as_d constant text :=
    json_build_object('sub', ud, 'role', 'authenticated')::text;
  user_ids constant text := '(example\.invalid|0000-4000-8000-0000000005e)';
  answer jsonb;
  one text;
  n integer;
  checks integer := 0;
begin
  insert into auth.users (id, aud, role, email)
  values (ua, 'authenticated', 'authenticated', 'rls-5e-a@example.invalid'),
         (ub, 'authenticated', 'authenticated', 'rls-5e-b@example.invalid'),
         (uc, 'authenticated', 'authenticated', 'rls-5e-c@example.invalid'),
         (ud, 'authenticated', 'authenticated', 'rls-5e-d@example.invalid');
  insert into public.profiles (id, user_id, display_name)
  values (pa, ua, 'RLS5E Anna'), (pb, ub, 'RLS5E Bert'),
         (pc, uc, 'RLS5E Cora'), (pd, ud, 'RLS5E Dora');
  insert into public.friend_links (from_id, to_id, created_at, accepted_at)
  values (pa, pb, now() - interval '1 day', now()),
         (pb, pd, now() - interval '1 day', now());
  insert into public.recipes (id, owner_id, title, visibility, data) values
    (r_all, pa, 'Rls5e chili', 'public', '{"recipe": {}}'),
    (r_friends, pa, 'Rls5e stew', 'friends', '{"recipe": {}}'),
    (r_secret, pa, 'Rls5e secret', 'private', '{"recipe": {}}'),
    (r_copy, pb, 'Rls5e copy', 'private', '{"recipe": {}}');
  -- A bucket row as an upload leaves it.
  insert into storage.objects (bucket_id, name) values ('photos', photo), ('photos', photo_2);

  -- Signed out: nothing.
  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  foreach one in array array[
    'select public.friend_posts()',
    format('select public.person_posts(%L)', pb),
    format('select public.open_post(%L)', t_x),
    format('select public.add_post(%L, ''Chili'')', t_x),
    format('select public.remove_post(%L)', t_x),
    format('select public.restore_post(%L)', t_x),
    'select public.removed_posts()',
    format('select public.forget_posts(array[%L]::uuid[])', t_x),
    format('select public.like_post(%L, true)', t_x),
    format('select public.comments_of(p_post => %L)', t_x),
    format('select public.add_comment(%L, p_body => ''hi'', p_post => %L)',
      c_x, t_x),
    'select public.people_you_may_know()',
    'select count(*) from public.posts',
    'select count(*) from public.post_likes'
  ] loop
    begin
      execute one;
      raise exception 'FAIL anon ran: %', one;
    exception when insufficient_privilege then checks := checks + 1;
    end;
  end loop;

  -- C, signed in: the tables and helpers stay shut.
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', as_c, true);
  foreach one in array array[
    'select count(*) from public.posts',
    'select count(*) from public.post_likes',
    format('insert into public.posts (id, author_id, recipe_title) '
      'values (%L, %L, ''as B'')', t_x, pb),
    format('insert into public.post_likes values (%L, %L)', t_x, pb),
    format('select private.can_see_post(%L, %L)', t_x, pb),
    format('select private.can_see_place(null, %L, %L)', t_x, pb),
    format('select private.post_card(%L, %L)', t_x, pb),
    format('select private.post_likes_of(%L, %L)', t_x, pb),
    format('select private.post_line(%L, %L)', t_x, pb),
    format('select private.activity_of(%L)', pb),
    format('select private.recipe_activity_of(%L)', pb)
  ] loop
    begin
      execute one;
      raise exception 'FAIL C ran: %', one;
    exception when insufficient_privilege then checks := checks + 1;
    end;
  end loop;

  -- B made A's friends-only stew, with a photo; sent twice, posted once, as
  -- the second time had it.
  perform set_config('request.jwt.claims', as_b, true);
  answer := public.add_post(t_friends, '  Rls5e stew ', r_copy, r_friends,
    E' so good \n', photo);
  if answer ->> 'recipe_title' <> 'Rls5e stew' or answer ->> 'text' <> 'so good'
    or answer ->> 'recipe_id' <> r_friends::text
    or answer #>> '{recipe,title}' <> 'Rls5e stew'
    or not (answer ->> 'mine')::boolean then
    raise exception 'FAIL B''s post: %', answer;
  end if;
  perform public.add_post(t_friends, 'Rls5e stew', r_copy, r_friends,
    'so nice', photo);
  answer := public.open_post(t_friends);
  if answer ->> 'text' <> 'so nice'
    -- As a build from before several photos sends and reads it.
    or answer ->> 'photo' <> photo
    or answer -> 'photos' <> jsonb_build_array(photo) then
    raise exception 'FAIL sending it again: %', answer;
  end if;
  -- Two photos, in B's order.
  perform public.add_post(t_friends, 'Rls5e stew', r_copy, r_friends,
    'so nice', p_photos => array[photo_2, photo]);
  answer := public.open_post(t_friends);
  if answer -> 'photos' <> jsonb_build_array(photo_2, photo)
    or answer ->> 'photo' <> photo_2 then
    raise exception 'FAIL two photos: %', answer;
  end if;
  -- And their own Only me recipe, the original gone from B's sight.
  answer := public.add_post(t_copy, 'Rls5e copy', r_copy, r_secret);
  if answer ->> 'recipe_id' <> r_copy::text
    or answer -> 'recipe' <> 'null'::jsonb
    or answer -> 'text' <> 'null'::jsonb
    or answer -> 'photos' <> '[]'::jsonb
    or answer -> 'photo' <> 'null'::jsonb then
    raise exception 'FAIL B''s post of their own: %', answer;
  end if;
  answer := public.friend_posts();
  if jsonb_array_length(answer) <> 2 then
    raise exception 'FAIL B''s posts: %', answer;
  end if;
  if public.person_posts(pb) <> answer then
    raise exception 'FAIL B''s own page: %', public.person_posts(pb);
  end if;
  checks := checks + 6;

  -- What a post may not be.
  foreach one in array array[
    format('select public.add_post(%L, ''  '')', t_x),
    format('select public.add_post(%L, null)', t_x),
    format('select public.add_post(%L, repeat(''x'', 201))', t_x),
    format('select public.add_post(%L, ''x'', p_text => repeat(''x'', 1001))',
      t_x),
    format('select public.add_post(%L, ''x'', p_photo => %L)', t_x, photo_a),
    format('select public.add_post(%L, ''x'', p_photo => %L)', t_x,
      ub || '/../' || photo_a),
    format('select public.add_post(%L, ''x'', p_photo => ''x.jpg'')', t_x),
    -- One bad photo among good ones, and more than ten.
    format('select public.add_post(%L, ''x'', p_photos => array[%L, %L])',
      t_x, photo, photo_a),
    format('select public.add_post(%L, ''x'', p_photos => array[%L, null])',
      t_x, photo),
    format('select public.add_post(%L, ''x'', p_photos => array[array[%L]])',
      t_x, photo),
    format('select public.add_post(%L, ''x'', '
      'p_photos => array_fill(%L::text, array[11]))', t_x, photo)
  ] loop
    begin
      execute one;
      raise exception 'FAIL B ran: %', one;
    exception when raise_exception then
      if sqlerrm <> 'bad_post' then raise; end if;
      checks := checks + 1;
    end;
  end loop;

  -- A, a friend: both posts, the stew with its recipe, the Only me one by
  -- name alone. The photo opens.
  perform set_config('request.jwt.claims', as_a, true);
  answer := public.friend_posts();
  if jsonb_array_length(answer) <> 2
    or answer::text ~ user_ids and answer::text !~ ub::text
    or answer::text ~ 'example\.invalid' then
    raise exception 'FAIL A''s feed: %', answer;
  end if;
  -- B's page has the same two, the newest first; A's own page none.
  if public.person_posts(pb) <> answer
    or public.person_posts(pa) <> '[]'::jsonb then
    raise exception 'FAIL A on B''s page: %', public.person_posts(pb);
  end if;
  checks := checks + 1;
  answer := public.open_post(t_copy);
  if answer -> 'recipe' <> 'null'::jsonb
    or answer -> 'recipe_id' <> 'null'::jsonb
    or answer ->> 'recipe_title' <> 'Rls5e copy' then
    raise exception 'FAIL A''s view of B''s Only me recipe: %', answer;
  end if;
  select count(*) into n from storage.objects where name in (photo, photo_2);
  if n <> 2 then raise exception 'FAIL A can''t see the photos'; end if;
  checks := checks + 3;

  -- D, B's friend and not A's: the post, not A's friends-only recipe, nor
  -- whose it is.
  perform set_config('request.jwt.claims', as_d, true);
  answer := public.open_post(t_friends);
  if answer -> 'recipe' <> 'null'::jsonb
    or answer -> 'recipe_id' <> 'null'::jsonb
    or answer ->> 'text' <> 'so nice' or answer::text ~ 'Anna'
    or answer::text ~ pa::text then
    raise exception 'FAIL D''s view of the stew: %', answer;
  end if;
  select count(*) into n from storage.objects where name in (photo, photo_2);
  if n <> 2 then raise exception 'FAIL D can''t see the photos'; end if;
  checks := checks + 2;

  -- C, a stranger: nothing at all, though B's account is open.
  perform set_config('request.jwt.claims', as_c, true);
  answer := public.friend_posts();
  if answer <> '[]'::jsonb then raise exception 'FAIL C''s feed: %', answer;
  end if;
  answer := public.person_posts(pb);
  if answer <> '[]'::jsonb then
    raise exception 'FAIL C on B''s page: %', answer;
  end if;
  checks := checks + 1;
  select count(*) into n from storage.objects where name in (photo, photo_2);
  if n <> 0 then raise exception 'FAIL C sees the photos'; end if;
  checks := checks + 2;
  foreach one in array array[
    format('select public.open_post(%L)', t_friends),
    format('select public.like_post(%L, true)', t_friends),
    format('select public.comments_of(p_post => %L)', t_friends),
    format('select public.add_comment(%L, p_body => ''hi'', p_post => %L)',
      c_x, t_friends),
    format('select public.remove_post(%L)', t_friends),
    format('select public.restore_post(%L)', t_friends),
    -- B's id, used by C.
    format('select public.add_post(%L, ''mine now'')', t_friends),
    -- Both places at once: a way round one of the two rules.
    format('select public.comments_of(%L, %L)', r_all, t_friends),
    format('select public.add_comment(%L, %L, ''hi'', %L)', c_x, r_all,
      t_friends)
  ] loop
    begin
      execute one;
      raise exception 'FAIL C ran: %', one;
    exception when raise_exception then
      if sqlerrm <> 'no_post' then raise; end if;
      checks := checks + 1;
    end;
  end loop;
  begin
    perform public.comments_of();
    raise exception 'FAIL comments of nothing';
  exception when raise_exception then
    if sqlerrm <> 'no_recipe' then raise; end if;
    checks := checks + 1;
  end;
  -- C posts about A's Only me and friends-only recipes: names C typed, no
  -- sign that the recipes are there.
  answer := public.add_post(t_c, 'guess', r_secret, r_friends);
  if answer -> 'recipe_id' <> 'null'::jsonb
    or answer -> 'recipe' <> 'null'::jsonb then
    raise exception 'FAIL C''s guess: %', answer;
  end if;
  checks := checks + 1;

  -- Likes: a friend's name, everyone else counted, never your own post.
  perform set_config('request.jwt.claims', as_d, true);
  perform public.like_post(t_friends, true);
  answer := public.like_post(t_friends, true);
  if answer <> '{"likes": 1, "liked": true, "liked_by": []}'::jsonb then
    raise exception 'FAIL D''s like: %', answer;
  end if;
  perform set_config('request.jwt.claims', as_a, true);
  answer := public.open_post(t_friends);
  if answer ->> 'likes' <> '1' or answer -> 'liked_by' <> '[]'::jsonb then
    raise exception 'FAIL A sees who D is: %', answer;
  end if;
  perform set_config('request.jwt.claims', as_b, true);
  answer := public.open_post(t_friends);
  if answer #>> '{liked_by,0,name}' <> 'RLS5E Dora' then
    raise exception 'FAIL B''s view of the likes: %', answer;
  end if;
  begin
    perform public.like_post(t_friends, true);
    raise exception 'FAIL B liked their own';
  exception when raise_exception then
    if sqlerrm <> 'own_post' then raise; end if;
  end;
  checks := checks + 4;

  -- Comments. On a recipe as builds from before this ask, by name.
  perform set_config('request.jwt.claims', as_a, true);
  perform public.add_comment(c_a, p_body => 'yum', p_post => t_friends);
  perform public.add_comment(p_id => c_r, p_recipe => r_all, p_body => 'mine');
  answer := public.comments_of(p_recipe => r_all);
  if jsonb_array_length(answer) <> 1 or answer #>> '{0,body}' <> 'mine' then
    raise exception 'FAIL a recipe''s comments: %', answer;
  end if;
  perform set_config('request.jwt.claims', as_d, true);
  perform public.add_comment(c_d, p_body => 'me too', p_post => t_friends);
  -- The same id somewhere else isn't said twice.
  begin
    perform public.add_comment(c_d, r_all, 'me too');
    raise exception 'FAIL D moved a comment';
  exception when raise_exception then
    if sqlerrm <> 'no_comment' then raise; end if;
  end;
  answer := public.comments_of(p_post => t_friends);
  if jsonb_array_length(answer) <> 2
    or (select string_agg(x ->> 'can_delete', ',' order by x ->> 'body')
        from jsonb_array_elements(answer) x) <> 'true,false' then
    raise exception 'FAIL D''s view of the comments: %', answer;
  end if;
  begin
    perform public.remove_comment(c_a);
    raise exception 'FAIL D removed A''s comment';
  exception when raise_exception then
    if sqlerrm <> 'no_comment' then raise; end if;
  end;
  checks := checks + 4;
  -- B may delete any on their post, and only B brings that one back.
  perform set_config('request.jwt.claims', as_b, true);
  perform public.remove_comment(c_d);
  answer := public.open_post(t_friends);
  if answer ->> 'comments' <> '1' then
    raise exception 'FAIL B''s delete: %', answer;
  end if;
  perform set_config('request.jwt.claims', as_d, true);
  begin
    perform public.restore_comment(c_d);
    raise exception 'FAIL D brought back what B removed';
  exception when raise_exception then
    if sqlerrm <> 'no_comment' then raise; end if;
  end;
  perform set_config('request.jwt.claims', as_b, true);
  perform public.restore_comment(c_d);
  answer := public.comments_of(p_post => t_friends);
  if jsonb_array_length(answer) <> 2 then
    raise exception 'FAIL B''s undo: %', answer;
  end if;
  checks := checks + 3;

  -- Bells. B: two comments and one line of likes on the post.
  answer := public.my_activity();
  if (select string_agg(x ->> 'kind', ',' order by x ->> 'kind')
      from jsonb_array_elements(answer) x where x ? 'post')
      <> 'comment,comment,likes'
    or (select bool_and((x #>> '{post,mine}')::boolean)
      from jsonb_array_elements(answer) x where x ? 'post') is not true
    or public.activity_count() <> jsonb_array_length(answer) then
    raise exception 'FAIL B''s bell: %', answer;
  end if;
  -- A: B made the stew (not the copy), and D's comment came at the same
  -- moment as A's, so it isn't after it.
  perform set_config('request.jwt.claims', as_a, true);
  answer := public.my_activity();
  if (select string_agg(x ->> 'kind', ',') from jsonb_array_elements(answer) x
      where x ? 'post') is distinct from 'made'
    or answer::text !~ 'Rls5e stew' or answer::text ~ 'Rls5e copy' then
    raise exception 'FAIL A''s bell: %', answer;
  end if;
  perform set_config('role', 'postgres', true);
  update public.social_comments
    set created_at = now() + interval '1 minute' where id = c_d;
  perform set_config('role', 'authenticated', true);
  answer := public.my_activity();
  if (select x #>> '{person,name}' from jsonb_array_elements(answer) x
      where x ->> 'kind' = 'comment' and x ? 'post')
      is distinct from 'RLS5E Dora' then
    raise exception 'FAIL A isn''t told of the next comment: %', answer;
  end if;
  -- C's post about a recipe of A's that C can't see never rings for A.
  if answer::text ~ 'Cora' or answer::text ~ 'guess' then
    raise exception 'FAIL A hears of C: %', answer;
  end if;
  checks := checks + 4;

  -- People you may know. A: D, through B, then C, whose account is open.
  answer := public.people_you_may_know();
  if (select string_agg(x ->> 'name', ',' order by at)
      from jsonb_array_elements(answer) with ordinality q(x, at)
      where x ->> 'name' like 'RLS5E%') <> 'RLS5E Dora,RLS5E Cora'
    or answer #>> '{0,friends_in_common}' <> '1'
    or answer::text ~ 'Bert' or answer::text ~ user_ids then
    raise exception 'FAIL people A may know: %', answer;
  end if;
  checks := checks + 1;
  -- Both private: C, a stranger, is gone; D is there still.
  perform set_config('role', 'postgres', true);
  update public.profiles set is_private = true where id in (pc, pd);
  perform set_config('role', 'authenticated', true);
  answer := public.people_you_may_know();
  if (select string_agg(x ->> 'name', ',')
      from jsonb_array_elements(answer) x
      where x ->> 'name' like 'RLS5E%') <> 'RLS5E Dora' then
    raise exception 'FAIL private people A may know: %', answer;
  end if;
  -- Asked: not there any more, for either.
  perform public.request_friend(pd);
  answer := public.people_you_may_know();
  if answer::text ~ 'RLS5E' then
    raise exception 'FAIL A asked D already: %', answer;
  end if;
  perform set_config('request.jwt.claims', as_d, true);
  answer := public.people_you_may_know();
  if answer::text ~ 'Anna' or answer::text ~ 'Dora' then
    raise exception 'FAIL D was asked by A already: %', answer;
  end if;
  checks := checks + 3;

  -- Taken away: gone for everyone, its photo and lines in the bells too.
  perform set_config('request.jwt.claims', as_a, true);
  begin
    perform public.remove_post(t_friends);
    raise exception 'FAIL A removed B''s post';
  exception when raise_exception then
    if sqlerrm <> 'no_post' then raise; end if;
  end;
  perform set_config('request.jwt.claims', as_b, true);
  perform public.remove_post(t_friends);
  begin
    perform public.add_post(t_friends, 'Rls5e stew');
    raise exception 'FAIL a removed post came back by sending it again';
  exception when raise_exception then
    if sqlerrm <> 'no_post' then raise; end if;
  end;
  perform set_config('request.jwt.claims', as_a, true);
  answer := public.friend_posts();
  if jsonb_array_length(answer) <> 1 then
    raise exception 'FAIL a removed post is still there: %', answer;
  end if;
  if public.person_posts(pb) <> answer then
    raise exception 'FAIL a removed post is on B''s page';
  end if;
  checks := checks + 1;
  answer := public.my_activity();
  if exists (select 1 from jsonb_array_elements(answer) x where x ? 'post')
  then
    raise exception 'FAIL a removed post is in A''s bell: %', answer;
  end if;
  select count(*) into n from storage.objects where name in (photo, photo_2);
  if n <> 0 then raise exception 'FAIL A sees a removed post''s photos'; end if;
  checks := checks + 5;
  -- Undo, then away for good: not within the hour, and only by B.
  perform set_config('request.jwt.claims', as_b, true);
  perform public.restore_post(t_friends);
  answer := public.friend_posts();
  if jsonb_array_length(answer) <> 2 then
    raise exception 'FAIL B''s undo of a post: %', answer;
  end if;
  perform public.remove_post(t_friends);
  answer := public.removed_posts();
  perform public.forget_posts(array[t_friends]);
  if answer <> '[]'::jsonb then
    raise exception 'FAIL still within Undo: %', answer;
  end if;
  perform set_config('role', 'postgres', true);
  select count(*) into n from public.posts where id = t_friends;
  if n <> 1 then raise exception 'FAIL forgotten too soon'; end if;
  update public.posts set deleted_at = now() - interval '2 hours'
    where id = t_friends;
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', as_c, true);
  perform public.forget_posts(array[t_friends, t_copy]);
  answer := public.removed_posts();
  if answer <> '[]'::jsonb then
    raise exception 'FAIL C is told of B''s removed posts: %', answer;
  end if;
  perform set_config('request.jwt.claims', as_b, true);
  answer := public.removed_posts();
  if answer <> jsonb_build_array(
      jsonb_build_object('id', t_friends, 'photo', photo_2,
        'photos', jsonb_build_array(photo_2, photo))) then
    raise exception 'FAIL what B can clear away: %', answer;
  end if;
  perform public.forget_posts(array[t_friends, t_copy]);
  perform set_config('role', 'postgres', true);
  select count(*) into n from public.posts where author_id = pb;
  if n <> 1 then raise exception 'FAIL % of B''s posts left', n; end if;
  select count(*) into n from public.social_comments where post_id = t_friends;
  if n <> 0 then raise exception 'FAIL % comments left behind', n; end if;
  perform set_config('role', 'authenticated', true);
  checks := checks + 6;

  -- Not friends any more: B's posts leave A's Home.
  answer := public.remove_friend(pa);
  perform set_config('request.jwt.claims', as_a, true);
  answer := public.friend_posts();
  if answer <> '[]'::jsonb then
    raise exception 'FAIL an ex-friend''s posts: %', answer;
  end if;
  answer := public.person_posts(pb);
  if answer <> '[]'::jsonb then
    raise exception 'FAIL an ex-friend''s page: %', answer;
  end if;
  checks := checks + 1;
  begin
    perform public.open_post(t_copy);
    raise exception 'FAIL A opened an ex-friend''s post';
  exception when raise_exception then
    if sqlerrm <> 'no_post' then raise; end if;
  end;
  checks := checks + 2;

  -- Phones still pull nothing of a stranger's.
  perform set_config('request.jwt.claims', as_c, true);
  select count(*) into n from public.recipes where owner_id in (pa, pb);
  if n <> 0 then raise exception 'FAIL C can pull % recipes', n; end if;
  select count(*) into n from public.profiles where id <> pc;
  if n <> 0 then raise exception 'FAIL C can pull % profiles', n; end if;
  checks := checks + 2;

  raise exception 'ROLLED BACK: all % checks passed', checks;
end
$check$;
