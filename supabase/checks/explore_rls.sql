-- Privacy check for 5e part A: comments, views, names on likes, the bell
-- (docs/PLAN_5e.md, 20261230000000_explore.sql). Run it with:
--   supabase db query --remote --yes -f supabase/checks/explore_rls.sql
-- Like friends_rls.sql it is ONE statement that always ends in an error,
-- so Postgres rolls back everything it wrote (L-285). Success is the error
-- "ROLLED BACK: all N checks passed".
--
-- A has a recipe of each kind. B is A's friend, C a stranger who also
-- tries to cheat, D a friend of B's alone. What a call changes is looked
-- at in the next statement, never the same one (L-307).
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
  r_all constant uuid := 'ffffffff-5e00-4000-8000-000000000001';
  r_friends constant uuid := 'ffffffff-5e00-4000-8000-000000000002';
  r_me constant uuid := 'ffffffff-5e00-4000-8000-000000000003';
  c_b constant uuid := 'eeeeeeee-5e00-4000-8000-00000000000b';
  c_c constant uuid := 'eeeeeeee-5e00-4000-8000-00000000000c';
  c_a constant uuid := 'eeeeeeee-5e00-4000-8000-00000000000a';
  c_x constant uuid := 'eeeeeeee-5e00-4000-8000-00000000000f';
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
    (r_all, pa, 'Rls5e chili', 'public', jsonb_build_object('recipe',
      jsonb_build_object('servings', 4, 'costPerServingCents', 210,
        'ingredients', jsonb_build_array(
          jsonb_build_object('id', 'x', 'rawText', '2 cups bean',
            'name', 'bean', 'quantity', 2, 'unit', 'cup', 'note', null),
          jsonb_build_object('id', 'y', 'rawText', 'salt',
            'name', 'salt'))))),
    (r_friends, pa, 'Rls5e stew', 'friends', '{"recipe": {}}'),
    (r_me, pa, 'Rls5e secret', 'private', '{"recipe": {}}');

  -- Signed out: nothing.
  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  foreach one in array array[
    format('select public.recipe_social(%L)', r_all),
    format('select public.comments_of(%L)', r_all),
    format('select public.add_comment(%L, %L, ''hi'')', c_x, r_all),
    format('select public.remove_comment(%L)', c_x),
    format('select public.restore_comment(%L)', c_x),
    'select public.my_activity()',
    'select public.activity_count()',
    'select public.mark_activity_seen(now())',
    'select count(*) from public.social_comments',
    'select count(*) from public.recipe_views',
    'select count(*) from public.activity_seen'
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
    'select count(*) from public.social_comments',
    'select count(*) from public.recipe_views',
    'select count(*) from public.activity_seen',
    format('insert into public.social_comments (id, recipe_id, author_id, '
      'body) values (%L, %L, %L, ''as B'')', c_x, r_all, pb),
    format('insert into public.recipe_views values (%L, %L)', r_all, pb),
    format('select private.friends_who_like(%L, %L)', r_all, pa),
    format('select private.comment_card(%L, %L)', c_x, pa),
    format('select private.activity_of(%L)', pa)
  ] loop
    begin
      execute one;
      raise exception 'FAIL C ran: %', one;
    exception when insufficient_privilege then checks := checks + 1;
    end;
  end loop;

  -- C can't comment on, count or read what they may not see.
  foreach one in array array[
    format('select public.recipe_social(%L)', r_friends),
    format('select public.recipe_social(%L)', r_me),
    format('select public.comments_of(%L)', r_friends),
    format('select public.comments_of(%L)', r_me),
    format('select public.add_comment(%L, %L, ''hi'')', c_x, r_friends),
    format('select public.add_comment(%L, %L, ''hi'')', c_x, r_me)
  ] loop
    begin
      execute one;
      raise exception 'FAIL C ran: %', one;
    exception when raise_exception then
      if sqlerrm <> 'no_recipe' then raise; end if;
      checks := checks + 1;
    end;
  end loop;

  -- Views: a person counts once, the owner never.
  perform public.open_recipe(r_all);
  perform public.open_recipe(r_all);
  perform set_config('request.jwt.claims', as_b, true);
  perform public.open_recipe(r_all);
  perform set_config('request.jwt.claims', as_a, true);
  perform public.open_recipe(r_all);
  answer := public.recipe_social(r_all);
  if answer ->> 'views' <> '2' then
    raise exception 'FAIL views: %', answer;
  end if;
  checks := checks + 1;

  -- B and C like A's recipe. A sees B's name (a friend) and counts C.
  perform set_config('request.jwt.claims', as_b, true);
  perform public.like_recipe(r_all, true);
  perform set_config('request.jwt.claims', as_c, true);
  answer := public.like_recipe(r_all, true);
  if answer <> '{"likes": 2, "liked": true, "liked_by": []}'::jsonb then
    raise exception 'FAIL C''s view of the likes: %', answer;
  end if;
  perform set_config('request.jwt.claims', as_a, true);
  answer := public.recipe_likes_of(r_all);
  if answer <> jsonb_build_object('likes', 2, 'liked', false, 'liked_by',
      jsonb_build_array(jsonb_build_object('id', pb, 'name', 'RLS5E Bert')))
  then
    raise exception 'FAIL A''s view of the likes: %', answer;
  end if;
  -- B sees no friend among the others, and isn't named to themselves.
  perform set_config('request.jwt.claims', as_b, true);
  answer := public.recipe_likes_of(r_all);
  if answer <> '{"likes": 2, "liked": true, "liked_by": []}'::jsonb then
    raise exception 'FAIL B''s view of the likes: %', answer;
  end if;
  -- D, B's friend and not A's: B's name.
  perform set_config('request.jwt.claims', as_d, true);
  answer := public.recipe_likes_of(r_all);
  if answer #>> '{liked_by,0,name}' <> 'RLS5E Bert'
    or jsonb_array_length(answer -> 'liked_by') <> 1 then
    raise exception 'FAIL D''s view of the likes: %', answer;
  end if;
  checks := checks + 4;

  -- Comments: by whoever may see it, said once, trimmed.
  perform set_config('request.jwt.claims', as_b, true);
  answer := public.add_comment(c_b, r_all, E'  so good \n');
  if answer ->> 'body' <> 'so good' or answer ->> 'author_name' <> 'RLS5E Bert'
    or not (answer ->> 'mine')::boolean then
    raise exception 'FAIL B''s comment: %', answer;
  end if;
  perform public.add_comment(c_b, r_all, 'so good');
  perform set_config('request.jwt.claims', as_c, true);
  perform public.add_comment(c_c, r_all, 'more salt');
  foreach one in array array[
    format('select public.add_comment(%L, %L, ''  '')', c_x, r_all),
    format('select public.add_comment(%L, %L, null)', c_x, r_all),
    format('select public.add_comment(%L, %L, repeat(''x'', 1001))', c_x,
      r_all)
  ] loop
    begin
      execute one;
      raise exception 'FAIL C ran: %', one;
    exception when raise_exception then
      if sqlerrm <> 'bad_comment' then raise; end if;
      checks := checks + 1;
    end;
  end loop;
  -- C reuses the id of B's comment, and tries to delete or bring back B's.
  foreach one in array array[
    format('select public.add_comment(%L, %L, ''mine now'')', c_b, r_all),
    format('select public.remove_comment(%L)', c_b),
    format('select public.restore_comment(%L)', c_b)
  ] loop
    begin
      execute one;
      raise exception 'FAIL C ran: %', one;
    exception when raise_exception then
      if sqlerrm <> 'no_comment' then raise; end if;
      checks := checks + 1;
    end;
  end loop;
  answer := public.comments_of(r_all);
  if jsonb_array_length(answer) <> 2
    or (select string_agg(x ->> 'can_delete', ',' order by x ->> 'body')
        from jsonb_array_elements(answer) x) <> 'true,false'
    or answer::text ~ '(example\.invalid|0000-4000-8000-0000000005e)' then
    raise exception 'FAIL C''s view of the comments: %', answer;
  end if;
  checks := checks + 2;

  -- A may delete any on their recipe, and only A brings that one back.
  perform set_config('request.jwt.claims', as_a, true);
  answer := public.comments_of(r_all);
  if (select bool_and((x ->> 'can_delete')::boolean)
      from jsonb_array_elements(answer) x) is not true then
    raise exception 'FAIL A can''t delete on their own recipe: %', answer;
  end if;
  perform public.remove_comment(c_c);
  answer := public.comments_of(r_all);
  if jsonb_array_length(answer) <> 1 then
    raise exception 'FAIL A''s delete: %', answer;
  end if;
  perform set_config('request.jwt.claims', as_c, true);
  begin
    perform public.restore_comment(c_c);
    raise exception 'FAIL C brought back what A removed';
  exception when raise_exception then
    if sqlerrm <> 'no_comment' then raise; end if;
  end;
  perform set_config('request.jwt.claims', as_a, true);
  perform public.restore_comment(c_c);
  answer := public.recipe_social(r_all);
  if answer ->> 'comments' <> '2' then
    raise exception 'FAIL A''s undo: %', answer;
  end if;
  checks := checks + 4;

  -- The tile has the numbers, and what the cost needs.
  perform set_config('request.jwt.claims', as_c, true);
  select x into answer from jsonb_array_elements(public.browse_recipes()) x
  where x ->> 'id' = r_all::text;
  if answer ->> 'likes' <> '2' or answer ->> 'comments' <> '2'
    or answer ->> 'views' <> '2' or answer ->> 'week_likes' <> '2'
    or answer ->> 'cost_cents' <> '210' or answer ->> 'servings' <> '4'
    or answer -> 'ingredients' <> '["bean", "salt"]'::jsonb
    or answer -> 'lines' <> '[{"name": "bean", "quantity": 2,
      "unit": "cup"}, {"name": "salt"}]'::jsonb then
    raise exception 'FAIL the tile: %', answer;
  end if;
  checks := checks + 1;

  -- A's bell: two comments, one line of likes, no request; B's own likes
  -- and comments never ring for B. C's comment came after B's: B hears.
  perform set_config('request.jwt.claims', as_a, true);
  answer := public.my_activity();
  if (select string_agg(x ->> 'kind', ',' order by x ->> 'kind')
      from jsonb_array_elements(answer) x)
      <> 'comment,comment,friends,likes'
    or public.activity_count() <> 4 then
    raise exception 'FAIL A''s bell: % %', public.activity_count(), answer;
  end if;
  if (select x #>> '{likes,likes}' from jsonb_array_elements(answer) x
      where x ->> 'kind' = 'likes') <> '2'
    or answer::text ~ '(example\.invalid|0000-4000-8000-0000000005e)'
    or (select x::text from jsonb_array_elements(answer) x
      where x ->> 'kind' = 'likes') ~ 'Cora' then
    raise exception 'FAIL A''s bell says too much: %', answer;
  end if;
  checks := checks + 2;

  -- Looked at: quiet, until something new. (Everything here happens at one
  -- `now()`, so the new one is moved ahead by hand.)
  perform public.mark_activity_seen(now() + interval '1 day');
  n := public.activity_count();
  if n <> 0 then raise exception 'FAIL still % new', n; end if;
  perform public.mark_activity_seen(now() - interval '1 day');
  n := public.activity_count();
  if n <> 0 then raise exception 'FAIL an older look made % new', n; end if;
  perform set_config('role', 'postgres', true);
  update public.social_comments
    set created_at = now() + interval '1 minute' where id = c_c;
  perform set_config('role', 'authenticated', true);
  n := public.activity_count();
  if n <> 1 then raise exception 'FAIL % new after a comment', n; end if;
  checks := checks + 3;
  perform set_config('request.jwt.claims', as_b, true);
  answer := public.my_activity();
  if (select count(*) from jsonb_array_elements(answer) x
      where x ->> 'kind' = 'comment') <> 1
    or (select x #>> '{recipe,mine}' from jsonb_array_elements(answer) x
      where x ->> 'kind' = 'comment') <> 'false'
    or answer::text ~ 'so good' then
    raise exception 'FAIL B''s bell: %', answer;
  end if;
  -- D wrote nothing, so hears nothing of it.
  perform set_config('request.jwt.claims', as_d, true);
  answer := public.my_activity();
  if exists (select 1 from jsonb_array_elements(answer) x
      where x ->> 'kind' <> 'friends') then
    raise exception 'FAIL D''s bell: %', answer;
  end if;
  checks := checks + 2;

  -- A request rings, for the one asked.
  perform public.request_friend(pa);
  perform set_config('request.jwt.claims', as_a, true);
  answer := public.my_activity();
  if (select x #>> '{person,name}' from jsonb_array_elements(answer) x
      where x ->> 'kind' = 'request') is distinct from 'RLS5E Dora' then
    raise exception 'FAIL A''s request: %', answer;
  end if;
  checks := checks + 1;

  -- Not friends any more: B's name goes from the likes.
  answer := public.remove_friend(pb);
  answer := public.recipe_likes_of(r_all);
  if answer <> '{"likes": 2, "liked": false, "liked_by": []}'::jsonb then
    raise exception 'FAIL an ex-friend is still named: %', answer;
  end if;
  checks := checks + 1;

  -- Only me again: its comments and numbers are gone for everyone, and it
  -- leaves the bells, B's too.
  update public.recipes set visibility = 'private' where id = r_all;
  perform set_config('request.jwt.claims', as_b, true);
  foreach one in array array[
    format('select public.comments_of(%L)', r_all),
    format('select public.recipe_social(%L)', r_all),
    format('select public.add_comment(%L, %L, ''hi'')', c_x, r_all)
  ] loop
    begin
      execute one;
      raise exception 'FAIL B ran on a hidden recipe: %', one;
    exception when raise_exception then
      if sqlerrm <> 'no_recipe' then raise; end if;
      checks := checks + 1;
    end;
  end loop;
  answer := public.my_activity();
  if answer::text ~ 'Rls5e chili' then
    raise exception 'FAIL a hidden recipe is in B''s bell: %', answer;
  end if;
  -- B can still take their own comment off it.
  perform public.remove_comment(c_b);
  checks := checks + 2;

  -- Phones still pull nothing of a stranger's.
  perform set_config('request.jwt.claims', as_c, true);
  select count(*) into n from public.recipes where owner_id = pa;
  if n <> 0 then raise exception 'FAIL C can pull % of A''s recipes', n; end if;
  select count(*) into n from public.profiles where id <> pc;
  if n <> 0 then raise exception 'FAIL C can pull % profiles', n; end if;
  checks := checks + 2;

  raise exception 'ROLLED BACK: all % checks passed', checks;
end
$check$;
