-- Check for inviting friends to a shared plan (D-345,
-- 20261230400000_plan_invites.sql). Run it with:
--   supabase db query --remote --yes -f supabase/checks/plan_invites_rls.sql
-- ONE statement that always ends in an error, so Postgres rolls back
-- everything it wrote (L-285). Success is the error "ROLLED BACK: all N
-- checks passed".
--
-- A has the plan; B is A's friend; C is a stranger to A and B's friend.
do $check$
declare
  ua constant uuid := 'aaaaaaaa-0000-4000-8000-0000000005ea';
  ub constant uuid := 'bbbbbbbb-0000-4000-8000-0000000005eb';
  uc constant uuid := 'cccccccc-0000-4000-8000-0000000005ec';
  pa constant uuid := 'aaaaaaaa-1111-4000-8000-0000000005ea';
  pb constant uuid := 'bbbbbbbb-1111-4000-8000-0000000005eb';
  pc constant uuid := 'cccccccc-1111-4000-8000-0000000005ec';
  the_plan constant uuid := 'dddddddd-5e00-4000-8000-00000000000d';
  old_plan constant uuid := 'dddddddd-5e00-4000-8000-0000000000dd';
  as_a constant text :=
    json_build_object('sub', ua, 'role', 'authenticated')::text;
  as_b constant text :=
    json_build_object('sub', ub, 'role', 'authenticated')::text;
  as_c constant text :=
    json_build_object('sub', uc, 'role', 'authenticated')::text;
  plan public.shared_plans;
  code text;
  answer jsonb;
  invite uuid;
  one text;
  n integer;
  checks integer := 0;
begin
  insert into auth.users (id, aud, role, email)
  values (ua, 'authenticated', 'authenticated', 'rls-5h-a@example.invalid'),
         (ub, 'authenticated', 'authenticated', 'rls-5h-b@example.invalid'),
         (uc, 'authenticated', 'authenticated', 'rls-5h-c@example.invalid');
  insert into public.profiles (id, user_id, display_name)
  values (pa, ua, 'RLS5H Anna'), (pb, ub, 'RLS5H Bert'), (pc, uc, 'RLS5H Cleo');
  insert into public.friend_links (from_id, to_id, accepted_at)
  values (pa, pb, now()), (pb, pc, now());

  -- Anonymous: nothing.
  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  foreach one in array array[
    'select public.my_plan_invites()',
    format('select public.plan_invited(%L)', the_plan),
    format('select public.invite_to_plan(%L, %L)', the_plan, pb),
    format('select public.uninvite_from_plan(%L, %L)', the_plan, pb),
    format('select public.answer_plan_invite(%L, true)', the_plan),
    'select count(*) from public.plan_invites'
  ] loop
    begin
      execute one;
      raise exception 'FAIL anon ran: %', one;
    exception when insufficient_privilege then checks := checks + 1;
    end;
  end loop;

  -- A makes the plan and asks B. Not C: they aren't friends.
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', as_a, true);
  plan := public.create_shared_plan(the_plan, 'Game night', current_date,
    current_date + 2);
  code := plan.invite_code;
  plan := public.create_shared_plan(old_plan, 'Long over', current_date - 9,
    current_date - 5);
  perform public.invite_to_plan(the_plan, pb);
  perform public.invite_to_plan(the_plan, pb); -- twice is fine
  perform public.invite_to_plan(old_plan, pb);
  if public.plan_invited(the_plan) <> jsonb_build_array(pb) then
    raise exception 'FAIL invited: %', public.plan_invited(the_plan);
  end if;
  checks := checks + 1;
  begin
    perform public.invite_to_plan(the_plan, pc);
    raise exception 'FAIL A invited a stranger';
  exception when raise_exception then
    if sqlerrm <> 'not_friends' then raise; end if;
    checks := checks + 1;
  end;
  -- The tables and helpers themselves are closed.
  foreach one in array array[
    'select count(*) from public.plan_invites',
    format('insert into public.plan_invites (plan_id, from_id, to_id) '
      'values (%L, %L, %L)', the_plan, pa, pc),
    format('select * from private.open_invites(%L)', pb),
    format('select * from private.activity_of(%L)', pb),
    format('select private.on_plan(%L, %L)', the_plan, pb)
  ] loop
    begin
      execute one;
      raise exception 'FAIL A ran: %', one;
    exception when insufficient_privilege then checks := checks + 1;
    end;
  end loop;

  -- B: one invite (not the plan that's over), in the bell too. Being asked
  -- shows nothing of the plan itself.
  perform set_config('request.jwt.claims', as_b, true);
  answer := public.my_plan_invites();
  if jsonb_array_length(answer) <> 1
    or answer #>> '{0,plan,name}' <> 'Game night'
    or answer #>> '{0,plan,start_day}' <> current_date::text
    or answer #>> '{0,person,name}' <> 'RLS5H Anna' then
    raise exception 'FAIL B''s invites: %', answer;
  end if;
  invite := (answer #>> '{0,id}')::uuid;
  if answer::text like '%' || code || '%' then
    raise exception 'FAIL the invite tells the code';
  end if;
  select count(*) into n
  from jsonb_array_elements(public.my_activity()) e
  where e ->> 'kind' = 'invite' and e #>> '{plan,name}' = 'Game night'
    and e ->> 'new' = 'true';
  if n <> 1 then raise exception 'FAIL % invites in the bell', n; end if;
  -- The older kinds are still in it: A and B are friends.
  if public.activity_count() < 1 then
    raise exception 'FAIL the bell''s number';
  end if;
  select count(*) into n from public.shared_plans;
  if n <> 0 then raise exception 'FAIL B reads % plans before Join', n; end if;
  checks := checks + 5;
  begin
    perform public.plan_invited(the_plan);
    raise exception 'FAIL B listed who is invited';
  exception when raise_exception then
    if sqlerrm <> 'not_member' then raise; end if;
    checks := checks + 1;
  end;
  begin
    perform public.invite_to_plan(the_plan, pc);
    raise exception 'FAIL B invited to a plan B is not on';
  exception when raise_exception then
    if sqlerrm <> 'not_member' then raise; end if;
    checks := checks + 1;
  end;
  begin
    perform public.uninvite_from_plan(the_plan, pb);
    raise exception 'FAIL B took an invite back';
  exception when raise_exception then
    if sqlerrm <> 'not_member' then raise; end if;
    checks := checks + 1;
  end;

  -- C can't answer B's invite, either way.
  perform set_config('request.jwt.claims', as_c, true);
  begin
    plan := public.answer_plan_invite(invite, true);
    raise exception 'FAIL C joined with B''s invite';
  exception when raise_exception then
    if sqlerrm <> 'no_invite' then raise; end if;
    checks := checks + 1;
  end;
  plan := public.answer_plan_invite(invite, false);
  perform set_config('request.jwt.claims', as_b, true);
  if jsonb_array_length(public.my_plan_invites()) <> 1 then
    raise exception 'FAIL C declined B''s invite';
  end if;
  checks := checks + 1;

  -- Not friends any more: it can't be used. Friends again: it can.
  perform set_config('role', 'postgres', true);
  update public.friend_links set accepted_at = null
    where from_id = pa and to_id = pb;
  perform set_config('role', 'authenticated', true);
  if public.my_plan_invites() <> '[]'::jsonb then
    raise exception 'FAIL an ex-friend''s invite is still there';
  end if;
  begin
    plan := public.answer_plan_invite(invite, true);
    raise exception 'FAIL B joined with an ex-friend''s invite';
  exception when raise_exception then
    if sqlerrm <> 'no_invite' then raise; end if;
  end;
  perform set_config('role', 'postgres', true);
  update public.friend_links set accepted_at = now()
    where from_id = pa and to_id = pb;
  perform set_config('role', 'authenticated', true);
  checks := checks + 2;

  -- A deleted plan's invite is hidden, and nobody new is asked.
  perform set_config('request.jwt.claims', as_a, true);
  perform public.delete_shared_plan(the_plan);
  begin
    perform public.invite_to_plan(the_plan, pb);
    raise exception 'FAIL A invited to a deleted plan';
  exception when raise_exception then
    if sqlerrm <> 'plan_deleted' then raise; end if;
  end;
  perform set_config('request.jwt.claims', as_b, true);
  if public.my_plan_invites() <> '[]'::jsonb then
    raise exception 'FAIL a deleted plan''s invite is still there';
  end if;
  perform set_config('request.jwt.claims', as_a, true);
  perform public.restore_shared_plan(the_plan);
  checks := checks + 2;

  -- Taken back, asked again, and B says no.
  perform public.uninvite_from_plan(the_plan, pb);
  perform set_config('request.jwt.claims', as_b, true);
  if public.my_plan_invites() <> '[]'::jsonb then
    raise exception 'FAIL taken back, but still there';
  end if;
  perform set_config('request.jwt.claims', as_a, true);
  perform public.invite_to_plan(the_plan, pb);
  perform set_config('request.jwt.claims', as_b, true);
  invite := (public.my_plan_invites() #>> '{0,id}')::uuid;
  plan := public.answer_plan_invite(invite, false);
  if plan.id is not null or public.my_plan_invites() <> '[]'::jsonb then
    raise exception 'FAIL No';
  end if;
  select count(*) into n from public.plan_members;
  if n <> 0 then raise exception 'FAIL No put B on the plan'; end if;
  checks := checks + 3;

  -- Asked again: Join. B is on the plan and the invite is gone.
  perform set_config('request.jwt.claims', as_a, true);
  perform public.invite_to_plan(the_plan, pb);
  perform set_config('request.jwt.claims', as_b, true);
  invite := (public.my_plan_invites() #>> '{0,id}')::uuid;
  plan := public.answer_plan_invite(invite, true);
  if plan.id <> the_plan then raise exception 'FAIL Join: %', plan; end if;
  select count(*) into n from public.shared_plans where id = the_plan;
  if n <> 1 then raise exception 'FAIL B cannot read the plan'; end if;
  if public.plan_invited(the_plan) <> '[]'::jsonb
    or public.my_plan_invites() <> '[]'::jsonb then
    raise exception 'FAIL the invite outlived Join';
  end if;
  checks := checks + 3;
  -- On the plan already: asking changes nothing.
  perform set_config('request.jwt.claims', as_a, true);
  perform public.invite_to_plan(the_plan, pb);
  if public.plan_invited(the_plan) <> '[]'::jsonb then
    raise exception 'FAIL invited someone who is on it';
  end if;
  checks := checks + 1;

  -- B asks C, who joins with the code: no invite left, and none comes
  -- back once C leaves.
  perform set_config('request.jwt.claims', as_b, true);
  perform public.invite_to_plan(the_plan, pc);
  perform set_config('request.jwt.claims', as_c, true);
  if public.my_plan_invites() #>> '{0,person,name}' <> 'RLS5H Bert' then
    raise exception 'FAIL C''s invites: %', public.my_plan_invites();
  end if;
  plan := public.join_shared_plan(code);
  perform public.leave_shared_plan(the_plan);
  if public.my_plan_invites() <> '[]'::jsonb then
    raise exception 'FAIL the invite came back after leaving';
  end if;
  checks := checks + 2;

  -- B asks C again and leaves: B's invite doesn't count any more.
  perform set_config('request.jwt.claims', as_b, true);
  perform public.invite_to_plan(the_plan, pc);
  perform public.leave_shared_plan(the_plan);
  perform set_config('request.jwt.claims', as_c, true);
  if public.my_plan_invites() <> '[]'::jsonb then
    raise exception 'FAIL an invite from someone who left';
  end if;
  checks := checks + 1;

  raise exception 'ROLLED BACK: all % checks passed', checks;
end
$check$;
