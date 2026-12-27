-- Row-level security check for 5c-1's shared plans (docs/PLAN_5c1.md,
-- "Server"). Run it with:
--   supabase db query --remote --yes -f supabase/checks/shared_plans_rls.sql
-- It is ONE statement that always ends in an error, so Postgres rolls
-- back everything it wrote: the made-up users, profiles and plan never
-- stay. Success is the error "ROLLED BACK: all N checks passed". Any
-- other error names the check that failed.
--
-- Three made-up accounts: A creates "Game night", B joins with the code,
-- C is a stranger. Each acts as `authenticated` with its own JWT `sub`.
do $check$
declare
  ua constant uuid := 'aaaaaaaa-0000-4000-8000-00000000000a';
  ub constant uuid := 'bbbbbbbb-0000-4000-8000-00000000000b';
  uc constant uuid := 'cccccccc-0000-4000-8000-00000000000c';
  pa constant uuid := 'aaaaaaaa-1111-4000-8000-00000000000a';
  pb constant uuid := 'bbbbbbbb-1111-4000-8000-00000000000b';
  pc constant uuid := 'cccccccc-1111-4000-8000-00000000000c';
  the_plan constant uuid := 'dddddddd-2222-4000-8000-00000000000d';
  meal constant uuid := 'eeeeeeee-3333-4000-8000-00000000000e';
  recipe_a constant uuid := 'ffffffff-4444-4000-8000-00000000000f';
  recipe_x constant uuid := 'ffffffff-4444-4000-8000-0000000000ff';
  eater constant uuid := '99999999-5555-4000-8000-000000000009';
  plan public.shared_plans;
  code text;
  n integer;
  checks integer := 0;
  failed boolean;
begin
  -- Setup, as the CLI's own role.
  insert into auth.users (id, aud, role, email)
  values (ua, 'authenticated', 'authenticated', 'rls-a@example.invalid'),
         (ub, 'authenticated', 'authenticated', 'rls-b@example.invalid'),
         (uc, 'authenticated', 'authenticated', 'rls-c@example.invalid');
  insert into public.profiles (id, user_id, display_name)
  values (pa, ua, 'RLS A'), (pb, ub, 'RLS B'), (pc, uc, 'RLS C');

  -- Anonymous: nothing at all.
  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  begin
    perform count(*) from public.shared_plans;
    raise exception 'FAIL anon read shared_plans';
  exception when insufficient_privilege then checks := checks + 1;
  end;
  begin
    perform public.join_shared_plan('XXXXXXXX');
    raise exception 'FAIL anon called join_shared_plan';
  exception when insufficient_privilege then checks := checks + 1;
  end;

  -- A creates the plan, a recipe and a dish.
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  plan := public.create_shared_plan(the_plan, 'Game night', '2027-01-09',
    '2027-01-09');
  if plan.owner_id <> pa or plan.invite_code !~ '^[2-9A-HJ-NP-Z]{8}$' then
    raise exception 'FAIL create: owner % code %', plan.owner_id,
      plan.invite_code;
  end if;
  checks := checks + 1;
  code := plan.invite_code;
  insert into public.recipes (id, owner_id, title, data)
  values (recipe_a, pa, 'Tacos', '{}');
  insert into public.planned_meals (id, plan_id, day, slot, mode, recipe_id)
  values (meal, the_plan, '2027-01-09', 'dinner', 'cook', recipe_a);
  checks := checks + 1;
  begin
    insert into public.recipes (id, owner_id, title, data)
    values (recipe_x, pb, 'Not mine', '{}');
    raise exception 'FAIL A wrote a recipe owned by B';
  exception when insufficient_privilege then checks := checks + 1;
  end;
  begin
    delete from public.planned_meals where id = meal;
    raise exception 'FAIL A hard-deleted a dish';
  exception when insufficient_privilege then checks := checks + 1;
  end;
  begin
    insert into public.plan_members (plan_id, profile_id, user_id)
    values (the_plan, pc, uc);
    raise exception 'FAIL A added a member without the RPC';
  exception when insufficient_privilege then checks := checks + 1;
  end;
  begin
    perform private.is_plan_member(the_plan);
    checks := checks + 1; -- usable by policies, so callable here
  end;

  -- B, before joining: sees nothing of A's.
  perform set_config('request.jwt.claims',
    json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  select count(*) into n from public.shared_plans;
  if n <> 0 then raise exception 'FAIL B saw % plans before joining', n; end if;
  select count(*) into n from public.planned_meals;
  if n <> 0 then raise exception 'FAIL B saw % dishes before joining', n; end if;
  select count(*) into n from public.recipes;
  if n <> 0 then raise exception 'FAIL B saw % recipes before joining', n; end if;
  select count(*) into n from public.profiles;
  if n <> 1 then raise exception 'FAIL B saw % profiles before joining', n; end if;
  checks := checks + 4;
  begin
    insert into public.planned_meals (id, plan_id, day, slot, mode)
    values (gen_random_uuid(), the_plan, '2027-01-09', 'lunch', 'cook');
    raise exception 'FAIL B added a dish to a plan B is not in';
  exception when insufficient_privilege then checks := checks + 1;
  end;

  -- B joins, typing the code in lower case with a dash.
  plan := public.join_shared_plan(
    lower(substr(code, 1, 4) || '-' || substr(code, 5)));
  if plan.id <> the_plan then raise exception 'FAIL join gave another plan'; end if;
  plan := public.join_shared_plan(code); -- twice is fine
  checks := checks + 2;
  select count(*) into n from public.plan_members where deleted_at is null;
  if n <> 2 then raise exception 'FAIL B sees % members', n; end if;
  select count(*) into n from public.recipes where id = recipe_a;
  if n <> 1 then raise exception 'FAIL B cannot read the plan''s recipe'; end if;
  select count(*) into n from public.profiles where id = pa;
  if n <> 1 then raise exception 'FAIL B cannot read A''s profile'; end if;
  checks := checks + 3;
  update public.planned_meals set claimed_by = pb where id = meal;
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'FAIL B could not claim the dish'; end if;
  insert into public.meal_eaters (id, meal_id, profile_id, eating)
  values (eater, meal, pb, false);
  checks := checks + 2;
  update public.recipes set title = 'Hijacked' where id = recipe_a;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL B edited A''s recipe'; end if;
  checks := checks + 1;
  begin
    perform public.delete_shared_plan(the_plan);
    raise exception 'FAIL B deleted A''s plan';
  exception when raise_exception then
    if sqlerrm <> 'not_owner' then raise; end if;
    checks := checks + 1;
  end;

  -- C, a stranger: nothing, and a wrong code says so.
  perform set_config('request.jwt.claims',
    json_build_object('sub', uc, 'role', 'authenticated')::text, true);
  select count(*) into n from public.meal_eaters;
  if n <> 0 then raise exception 'FAIL C saw % eaters', n; end if;
  select count(*) into n from public.profiles;
  if n <> 1 then raise exception 'FAIL C saw % profiles', n; end if;
  checks := checks + 2;
  begin
    perform public.join_shared_plan('ZZZZ-ZZZZ');
    raise exception 'FAIL a wrong code joined something';
  exception when raise_exception then
    if sqlerrm <> 'no_plan' then raise; end if;
    checks := checks + 1;
  end;

  -- B leaves: the claim and who's-eating row go; B no longer sees dishes.
  perform set_config('request.jwt.claims',
    json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  perform public.leave_shared_plan(the_plan);
  select count(*) into n from public.planned_meals;
  if n <> 0 then raise exception 'FAIL B still sees dishes after leaving'; end if;
  select count(*) into n from public.plan_members
  where profile_id = pb and deleted_at is not null;
  if n <> 1 then raise exception 'FAIL B cannot see its own left row'; end if;
  checks := checks + 2;

  -- A: B's claim and eater row are cleared; the owner can't leave.
  perform set_config('request.jwt.claims',
    json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  select count(*) into n from public.planned_meals
  where id = meal and claimed_by is null;
  if n <> 1 then raise exception 'FAIL leaving kept B''s claim'; end if;
  select count(*) into n from public.meal_eaters
  where id = eater and deleted_at is not null;
  if n <> 1 then raise exception 'FAIL leaving kept B''s eater row'; end if;
  checks := checks + 2;
  begin
    perform public.leave_shared_plan(the_plan);
    raise exception 'FAIL the owner left';
  exception when raise_exception then
    if sqlerrm <> 'owner_cannot_leave' then raise; end if;
    checks := checks + 1;
  end;
  begin
    perform public.make_plan_owner(the_plan, pb);
    raise exception 'FAIL made someone who left the owner';
  exception when raise_exception then
    if sqlerrm <> 'not_member' then raise; end if;
    checks := checks + 1;
  end;

  -- B joins again, A hands over; then B deletes and restores.
  perform set_config('request.jwt.claims',
    json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  plan := public.join_shared_plan(code);
  perform set_config('request.jwt.claims',
    json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  perform public.make_plan_owner(the_plan, pb);
  failed := false;
  begin
    perform public.update_shared_plan(the_plan, 'Mine now', '2027-01-09',
      '2027-01-10');
    failed := true;
  exception when raise_exception then
    if sqlerrm <> 'not_owner' then raise; end if;
  end;
  if failed then raise exception 'FAIL the old owner renamed the plan'; end if;
  checks := checks + 2;
  perform set_config('request.jwt.claims',
    json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  perform public.delete_shared_plan(the_plan);
  perform set_config('request.jwt.claims',
    json_build_object('sub', ua, 'role', 'authenticated')::text, true);
  select count(*) into n from public.shared_plans
  where id = the_plan and deleted_at is not null;
  if n <> 1 then raise exception 'FAIL A cannot see the plan was deleted'; end if;
  checks := checks + 1;
  perform set_config('request.jwt.claims',
    json_build_object('sub', uc, 'role', 'authenticated')::text, true);
  begin
    perform public.join_shared_plan(code);
    raise exception 'FAIL joined a deleted plan';
  exception when raise_exception then
    if sqlerrm <> 'no_plan' then raise; end if;
    checks := checks + 1;
  end;
  perform set_config('request.jwt.claims',
    json_build_object('sub', ub, 'role', 'authenticated')::text, true);
  perform public.restore_shared_plan(the_plan);
  select count(*) into n from public.shared_plans
  where id = the_plan and deleted_at is null;
  if n <> 1 then raise exception 'FAIL restore'; end if;
  checks := checks + 1;

  raise exception 'ROLLED BACK: all % checks passed', checks;
end
$check$;
