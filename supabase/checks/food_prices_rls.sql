-- Check for prices from receipts (D-410, 20261231000000_food_prices.sql).
-- Run it with:
--   supabase db query --remote --yes -f supabase/checks/food_prices_rls.sql
-- Like boards_rls.sql it is ONE statement that always ends in an error, so
-- Postgres rolls back everything it wrote (L-285). Success is the error
-- "ROLLED BACK: all N checks passed".
--
-- A, B, C and D scan receipts. The foods are made up ("rls410 …"), so what
-- real people sent doesn't change the answers.
do $check$
declare
  ua constant uuid := 'aaaaaaaa-0000-4000-8000-00000000410a';
  ub constant uuid := 'bbbbbbbb-0000-4000-8000-00000000410b';
  uc constant uuid := 'cccccccc-0000-4000-8000-00000000410c';
  ud constant uuid := 'dddddddd-0000-4000-8000-00000000410d';
  un constant uuid := 'eeeeeeee-0000-4000-8000-00000000410e';
  pa constant uuid := 'aaaaaaaa-1111-4000-8000-00000000410a';
  pb constant uuid := 'bbbbbbbb-1111-4000-8000-00000000410b';
  pc constant uuid := 'cccccccc-1111-4000-8000-00000000410c';
  pd constant uuid := 'dddddddd-1111-4000-8000-00000000410d';
  as_a constant text :=
    json_build_object('sub', ua, 'role', 'authenticated')::text;
  as_b constant text :=
    json_build_object('sub', ub, 'role', 'authenticated')::text;
  as_c constant text :=
    json_build_object('sub', uc, 'role', 'authenticated')::text;
  as_d constant text :=
    json_build_object('sub', ud, 'role', 'authenticated')::text;
  -- Signed in, with no profile yet.
  as_n constant text :=
    json_build_object('sub', un, 'role', 'authenticated')::text;
  m0 constant date := date_trunc('month', now() at time zone 'utc')::date;
  m1 constant date := (m0 - interval '1 month')::date;
  m5 constant date := (m0 - interval '5 months')::date;
  m6 constant date := (m0 - interval '6 months')::date;
  m7 constant date := (m0 - interval '7 months')::date;
  answer jsonb;
  one text;
  n integer;
  checks integer := 0;
begin
  insert into auth.users (id, aud, role, email)
  values (ua, 'authenticated', 'authenticated', 'rls-410-a@example.invalid'),
         (ub, 'authenticated', 'authenticated', 'rls-410-b@example.invalid'),
         (uc, 'authenticated', 'authenticated', 'rls-410-c@example.invalid'),
         (ud, 'authenticated', 'authenticated', 'rls-410-d@example.invalid'),
         (un, 'authenticated', 'authenticated', 'rls-410-n@example.invalid');
  insert into public.profiles (id, user_id, display_name)
  values (pa, ua, 'Rls410 Anna'), (pb, ub, 'Rls410 Bert'),
         (pc, uc, 'Rls410 Cleo'), (pd, ud, 'Rls410 Dora');

  -- Anonymous: nothing.
  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  foreach one in array array[
    'select public.food_prices()',
    'select public.share_prices(''[]'')',
    'select count(*) from public.price_reports'
  ] loop
    begin
      execute one;
      raise exception 'FAIL anon ran: %', one;
    exception when insufficient_privilege then checks := checks + 1;
    end;
  end loop;

  -- Signed in: the table stays shut, for your own rows too.
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', as_a, true);
  foreach one in array array[
    'select count(*) from public.price_reports',
    format('insert into public.price_reports values '
      '(%L, ''rls410 x'', '''', %L, 100)', pb, m0),
    'update public.price_reports set cents_per_kg = 1',
    'delete from public.price_reports'
  ] loop
    begin
      execute one;
      raise exception 'FAIL A ran: %', one;
    exception when insufficient_privilege then checks := checks + 1;
    end;
  end loop;

  -- No profile, or not a list.
  perform set_config('request.jwt.claims', as_n, true);
  foreach one in array array[
    'select public.food_prices()',
    'select public.share_prices(''[]'')'
  ] loop
    begin
      execute one;
      raise exception 'FAIL without a profile: %', one;
    exception when raise_exception then
      if sqlerrm <> 'no_profile' then raise; end if;
      checks := checks + 1;
    end;
  end loop;
  perform set_config('request.jwt.claims', as_a, true);
  foreach one in array array[
    'select public.share_prices(null)',
    'select public.share_prices(''{"food": "x"}'')',
    'select public.share_prices((select jsonb_agg(i) '
      'from generate_series(1, 3001) i))'
  ] loop
    begin
      execute one;
      raise exception 'FAIL took: %', one;
    exception when raise_exception then
      if sqlerrm <> 'bad_prices' then raise; end if;
      checks := checks + 1;
    end;
  end loop;

  -- A sends good rows and ones that are left out.
  perform public.share_prices(jsonb_build_array(
    jsonb_build_object(
      'food', 'rls410 nuts', 'store', 'Kroger', 'month', m0, 'cents', 1000),
    jsonb_build_object(
      'food', 'rls410 nuts', 'store', 'Aldi', 'month', m1, 'cents', 9000),
    jsonb_build_object(
      'food', 'rls410 milk', 'store', null, 'month', m5, 'cents', 100.04),
    -- Too old, too far ahead, no price, too dear, no name, too long.
    jsonb_build_object('food', 'rls410 a', 'month', m7, 'cents', 100),
    jsonb_build_object('food', 'rls410 b',
      'month', (m0 + interval '3 months')::date, 'cents', 100),
    jsonb_build_object('food', 'rls410 c', 'month', m0, 'cents', 0),
    jsonb_build_object('food', 'rls410 d', 'month', m0, 'cents', 500001),
    jsonb_build_object('food', '', 'month', m0, 'cents', 100),
    jsonb_build_object('food', repeat('x', 61), 'month', m0, 'cents', 100),
    jsonb_build_object('food', 'rls410 e', 'store', repeat('x', 31),
      'month', m0, 'cents', 100),
    jsonb_build_object('month', m0, 'cents', 100),
    -- The same food, store and month twice: the first.
    jsonb_build_object(
      'food', 'rls410 nuts', 'store', 'Kroger', 'month', m0, 'cents', 5)
  ));
  perform set_config('role', 'postgres', true);
  select count(*) into n from public.price_reports where profile_id = pa;
  if n <> 3 then raise exception 'FAIL A has % rows', n; end if;
  checks := checks + 1;

  -- Your own aren't told back; one other person's never are.
  perform set_config('role', 'authenticated', true);
  answer := public.food_prices();
  if answer ? 'rls410 nuts' then raise exception 'FAIL A told of A'; end if;
  perform set_config('request.jwt.claims', as_b, true);
  answer := public.food_prices();
  if answer ? 'rls410 nuts' or answer ? 'rls410 milk' then
    raise exception 'FAIL B told of A alone: %', answer;
  end if;
  checks := checks + 2;

  -- B too: A knows of one other, B of one other, C of two.
  perform public.share_prices(jsonb_build_array(jsonb_build_object(
    'food', 'rls410 nuts', 'store', 'Kroger', 'month', m1, 'cents', 4000)));
  if public.food_prices() ? 'rls410 nuts' then
    raise exception 'FAIL B can work out A''s price';
  end if;
  perform set_config('request.jwt.claims', as_a, true);
  if public.food_prices() ? 'rls410 nuts' then
    raise exception 'FAIL A can work out B''s price';
  end if;
  perform set_config('request.jwt.claims', as_c, true);
  answer := public.food_prices();
  -- A's newest month only (1000, not 9000), and halfway to B's 4000 by
  -- factors: 2000.
  if answer -> 'rls410 nuts' <> '[2000, 2]'::jsonb then
    raise exception 'FAIL two people: %', answer -> 'rls410 nuts';
  end if;
  if answer ? 'rls410 milk' then
    raise exception 'FAIL C told of one person''s milk';
  end if;
  checks := checks + 4;

  -- One odd price doesn't move the middle of three.
  perform public.share_prices(jsonb_build_array(jsonb_build_object(
    'food', 'rls410 nuts', 'store', '', 'month', m0, 'cents', 500000)));
  perform set_config('request.jwt.claims', as_d, true);
  answer := public.food_prices();
  if answer -> 'rls410 nuts' <> '[4000, 3]'::jsonb then
    raise exception 'FAIL three people: %', answer -> 'rls410 nuts';
  end if;
  checks := checks + 1;

  -- Sending again takes the place of what was there; [] removes it.
  perform set_config('request.jwt.claims', as_c, true);
  perform public.share_prices('[]'::jsonb);
  perform set_config('request.jwt.claims', as_d, true);
  answer := public.food_prices();
  if answer -> 'rls410 nuts' <> '[2000, 2]'::jsonb then
    raise exception 'FAIL C''s are still there: %', answer -> 'rls410 nuts';
  end if;
  checks := checks + 1;

  -- Six months back is stored but no longer counts; a year back goes.
  perform set_config('role', 'postgres', true);
  update public.price_reports set month = m6 where profile_id = pb;
  insert into public.price_reports values
    (pb, 'rls410 old', '', (m0 - interval '13 months')::date, 100);
  perform set_config('role', 'authenticated', true);
  if public.food_prices() ? 'rls410 nuts' then
    raise exception 'FAIL an old price counts';
  end if;
  perform public.share_prices('[]'::jsonb);
  perform set_config('role', 'postgres', true);
  select count(*) into n from public.price_reports where profile_id = pb;
  if n <> 1 then raise exception 'FAIL B has % rows', n; end if;
  checks := checks + 2;

  -- An account that goes takes its prices along.
  delete from public.profiles where id = pa;
  select count(*) into n from public.price_reports where profile_id = pa;
  if n <> 0 then raise exception 'FAIL A''s prices outlive A'; end if;
  checks := checks + 1;

  raise exception 'ROLLED BACK: all % checks passed', checks;
end
$check$;
