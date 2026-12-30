-- Check for usernames (D-305, 20261229230000_usernames.sql). Run it with:
--   supabase db query --remote --yes -f supabase/checks/usernames_rls.sql
-- Like friends_rls.sql it is ONE statement that always ends in an error,
-- so Postgres rolls back everything it wrote (L-285). Success is the error
-- "ROLLED BACK: all N checks passed".
--
-- Made-up accounts with the same name: A and B are both "Rls5u Sam".
do $check$
declare
  ua constant uuid := 'aaaaaaaa-0000-4000-8000-0000000005ea';
  ub constant uuid := 'bbbbbbbb-0000-4000-8000-0000000005eb';
  pa constant uuid := 'aaaaaaaa-1111-4000-8000-0000000005ea';
  pb constant uuid := 'bbbbbbbb-1111-4000-8000-0000000005eb';
  as_a constant text :=
    json_build_object('sub', ua, 'role', 'authenticated')::text;
  as_b constant text :=
    json_build_object('sub', ub, 'role', 'authenticated')::text;
  answer jsonb;
  pair text[];
  one text;
  n integer;
  checks integer := 0;
begin
  -- Everyone there was before has one.
  select count(*) into n from public.profiles p
  where not exists (
    select 1 from public.usernames u where u.profile_id = p.id
  );
  if n <> 0 then raise exception 'FAIL % profiles have none', n; end if;
  checks := checks + 1;

  -- What names turn into.
  foreach pair slice 1 in array array[
    ['Sam Lee', 'samlee'], ['José Núñez', 'josenunez'],
    ['Łukasz Groß', 'lukaszgross'], ['Me', 'cook'], ['', 'cook'],
    ['山田', 'cook'], ['Jo', 'jo_cook'], ['42 Bob', 'bob'],
    ['Bartholomew Montgomery-Smith', 'bartholomewmontgomer']
  ] loop
    if private.username_base(pair[1]) <> pair[2] then
      raise exception 'FAIL % became %', pair[1],
        private.username_base(pair[1]);
    end if;
    checks := checks + 1;
  end loop;

  insert into auth.users (id, aud, role, email)
  values (ua, 'authenticated', 'authenticated', 'rls-5u-a@example.invalid'),
         (ub, 'authenticated', 'authenticated', 'rls-5u-b@example.invalid');

  -- Anonymous: nothing.
  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  foreach one in array array[
    'select public.set_username(''rls5u_x'')',
    'select count(*) from public.usernames'
  ] loop
    begin
      execute one;
      raise exception 'FAIL anon ran: %', one;
    exception when insufficient_privilege then checks := checks + 1;
    end;
  end loop;

  -- Signing in the first time, as the app does it (an upsert by the
  -- account itself): each gets one, the second Sam the next number.
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', as_a, true);
  insert into public.profiles (id, user_id, display_name)
  values (pa, ua, 'Rls5u Sam')
  on conflict (id) do update set display_name = excluded.display_name;
  perform set_config('request.jwt.claims', as_b, true);
  insert into public.profiles (id, user_id, display_name)
  values (pb, ub, 'Rls5u Sam')
  on conflict (id) do update set display_name = excluded.display_name;
  if public.my_friends() ->> 'username' <> 'rls5usam2' then
    raise exception 'FAIL B got %', public.my_friends() ->> 'username';
  end if;
  -- Signing in again keeps it.
  insert into public.profiles (id, user_id, display_name)
  values (pb, ub, 'Rls5u Samuel')
  on conflict (id) do update set display_name = excluded.display_name;
  if public.my_friends() ->> 'username' <> 'rls5usam2' then
    raise exception 'FAIL signing in again changed it';
  end if;
  checks := checks + 2;

  -- The table and helpers stay shut.
  foreach one in array array[
    'select count(*) from public.usernames',
    format('update public.usernames set username = %L', 'rls5u_x'),
    format('select private.make_username(%L, %L)', pb, 'x'),
    'select private.username_base(''x'')'
  ] loop
    begin
      execute one;
      raise exception 'FAIL B ran: %', one;
    exception when insufficient_privilege then checks := checks + 1;
    end;
  end loop;

  -- Search: by username, typed any way, never an email.
  answer := public.search_people('@RLS5USAM');
  if jsonb_array_length(answer) <> 1
    or answer #>> '{0,id}' <> pa::text
    or answer #>> '{0,username}' <> 'rls5usam'
    or answer::text ~ 'example\.invalid' then
    raise exception 'FAIL by username: %', answer;
  end if;
  if jsonb_array_length(public.search_people('rls5usam')) <> 1
    or jsonb_array_length(public.search_people('rls5u sam')) <> 1 then
    raise exception 'FAIL by name or username';
  end if;
  -- "@" means usernames alone, _ means itself, and "@s" is too short.
  if jsonb_array_length(public.search_people('@rls5u sam')) <> 0
    or jsonb_array_length(public.search_people('@rls5u_am')) <> 0
    or jsonb_array_length(public.search_people('@r')) <> 0 then
    raise exception 'FAIL found too much';
  end if;
  if public.person_page(pa) ->> 'username' <> 'rls5usam' then
    raise exception 'FAIL the page: %', public.person_page(pa);
  end if;
  checks := checks + 4;

  -- Changing it: not to a taken one in any capitals, nor a bad one.
  begin
    perform public.set_username(' @RLS5uSam ');
    raise exception 'FAIL B took A''s';
  exception when raise_exception then
    if sqlerrm <> 'username_taken' then raise; end if;
    checks := checks + 1;
  end;
  foreach one in array array[
    '', 'ab', '2sam', '_sam', 'sam lee', 'sam-lee', 'josé',
    'abcdefghijklmnopqrstu', E'sam\n'
  ] loop
    begin
      perform public.set_username(one);
      raise exception 'FAIL "%" was taken as a username', one;
    exception when raise_exception then
      if sqlerrm <> 'bad_username' then raise; end if;
      checks := checks + 1;
    end;
  end loop;
  begin
    perform public.set_username(null);
    raise exception 'FAIL no username was taken as one';
  exception when raise_exception then
    if sqlerrm <> 'bad_username' then raise; end if;
    checks := checks + 1;
  end;
  if public.set_username('@Rls5u_Bee') <> 'rls5u_bee' then
    raise exception 'FAIL changing it';
  end if;
  -- Your own again is fine.
  if public.set_username('rls5u_bee') <> 'rls5u_bee' then
    raise exception 'FAIL keeping it';
  end if;
  checks := checks + 2;

  -- Only B's changed, and B's old one is free for A.
  perform set_config('request.jwt.claims', as_a, true);
  if public.my_friends() ->> 'username' <> 'rls5usam' then
    raise exception 'FAIL A''s changed too';
  end if;
  answer := public.search_people('@rls5u_bee');
  if answer #>> '{0,id}' <> pb::text then
    raise exception 'FAIL finding B by the new one: %', answer;
  end if;
  if public.set_username('rls5usam2') <> 'rls5usam2' then
    raise exception 'FAIL taking the freed one';
  end if;
  checks := checks + 3;

  raise exception 'ROLLED BACK: all % checks passed', checks;
end
$check$;
