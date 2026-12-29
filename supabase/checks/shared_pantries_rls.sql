-- Row-level security check for 5c-3's shared pantries (docs/PLAN_5c3.md).
-- Run it with:
--   supabase db query --remote --yes -f supabase/checks/shared_pantries_rls.sql
-- ONE statement that always ends in an error, so Postgres rolls back all
-- it wrote (L-285). Success is "ROLLED BACK: all N checks passed".
--
-- Three made-up accounts: A makes "Apartment", B joins, C is a stranger.
do $check$
declare
  ua constant uuid := 'aaaaaaaa-0000-4000-8000-00000000000a';
  ub constant uuid := 'bbbbbbbb-0000-4000-8000-00000000000b';
  uc constant uuid := 'cccccccc-0000-4000-8000-00000000000c';
  pa constant uuid := 'aaaaaaaa-1111-4000-8000-00000000000a';
  pb constant uuid := 'bbbbbbbb-1111-4000-8000-00000000000b';
  pc constant uuid := 'cccccccc-1111-4000-8000-00000000000c';
  flat constant uuid := 'dddddddd-2222-4000-8000-00000000000d';
  milk constant uuid := 'eeeeeeee-3333-4000-8000-00000000000e';
  as_a constant text := json_build_object('sub', ua, 'role', 'authenticated')::text;
  as_b constant text := json_build_object('sub', ub, 'role', 'authenticated')::text;
  as_c constant text := json_build_object('sub', uc, 'role', 'authenticated')::text;
  pantry public.shared_pantries;
  code text;
  n integer;
  checks integer := 0;
begin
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
    perform count(*) from public.pantry_items;
    raise exception 'FAIL anon read pantry_items';
  exception when insufficient_privilege then checks := checks + 1;
  end;
  begin
    perform public.join_shared_pantry('XXXXXXXX');
    raise exception 'FAIL anon called join_shared_pantry';
  exception when insufficient_privilege then checks := checks + 1;
  end;

  -- A makes the pantry and puts milk in it.
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', as_a, true);
  pantry := public.create_shared_pantry(flat, 'Apartment');
  if pantry.invite_code !~ '^[2-9A-HJ-NP-Z]{8}$' then
    raise exception 'FAIL create: code %', pantry.invite_code;
  end if;
  code := pantry.invite_code;
  insert into public.pantry_items (id, pantry_id, name, item_key, place, added_on, added_by)
  values (milk, flat, 'milk', 'milk', 'fridge', '2027-01-04', pa);
  checks := checks + 2;
  begin
    delete from public.pantry_items where id = milk;
    raise exception 'FAIL A hard-deleted food';
  exception when insufficient_privilege then checks := checks + 1;
  end;
  begin
    insert into public.pantry_members (pantry_id, profile_id, user_id)
    values (flat, pc, uc);
    raise exception 'FAIL A added a member without the RPC';
  exception when insufficient_privilege then checks := checks + 1;
  end;
  begin
    update public.shared_pantries set name = 'x' where id = flat;
    raise exception 'FAIL A wrote a pantry without the RPC';
  exception when insufficient_privilege then checks := checks + 1;
  end;
  begin
    perform private.others_in_pantry(flat);
    raise exception 'FAIL A called an internal function';
  exception when insufficient_privilege then checks := checks + 1;
  end;
  begin
    perform public.leave_shared_pantry(flat);
    raise exception 'FAIL the last person left';
  exception when raise_exception then
    if sqlerrm <> 'last_member' then raise; end if;
    checks := checks + 1;
  end;

  -- C, a stranger, sees nothing and changes nothing.
  perform set_config('request.jwt.claims', as_c, true);
  select (select count(*) from public.shared_pantries)
       + (select count(*) from public.pantry_members)
       + (select count(*) from public.pantry_items) into n;
  if n <> 0 then raise exception 'FAIL C saw % rows', n; end if;
  select count(*) into n from public.profiles;
  if n <> 1 then raise exception 'FAIL C saw % profiles', n; end if;
  update public.pantry_items set share_left = 0 where id = milk;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL C changed the milk'; end if;
  checks := checks + 3;
  begin
    insert into public.pantry_items (id, pantry_id, name, item_key, place, added_on)
    values (gen_random_uuid(), flat, 'x', 'x', 'fridge', '2027-01-04');
    raise exception 'FAIL C added food';
  exception when insufficient_privilege then checks := checks + 1;
  end;
  begin
    perform public.join_shared_pantry('ZZZZ-ZZZZ');
    raise exception 'FAIL a wrong code joined something';
  exception when raise_exception then
    if sqlerrm <> 'no_pantry' then raise; end if;
    checks := checks + 1;
  end;
  begin
    perform public.rename_shared_pantry(flat, 'Hijacked');
    raise exception 'FAIL C renamed it';
  exception when raise_exception then
    if sqlerrm <> 'not_member' then raise; end if;
    checks := checks + 1;
  end;
  begin
    perform public.delete_shared_pantry(flat);
    raise exception 'FAIL C deleted it';
  exception when raise_exception then
    if sqlerrm <> 'not_member' then raise; end if;
    checks := checks + 1;
  end;
  begin
    perform public.restore_shared_pantry(flat);
    raise exception 'FAIL C restored it';
  exception when raise_exception then
    if sqlerrm <> 'not_member' then raise; end if;
    checks := checks + 1;
  end;

  -- B joins with a dash and small letters, twice, and uses the milk.
  perform set_config('request.jwt.claims', as_b, true);
  pantry := public.join_shared_pantry(
    lower(substr(code, 1, 4) || '-' || substr(code, 5)));
  pantry := public.join_shared_pantry(code);
  if pantry.id <> flat then raise exception 'FAIL join gave another'; end if;
  select count(*) into n from public.pantry_members where deleted_at is null;
  if n <> 2 then raise exception 'FAIL B sees % members', n; end if;
  select count(*) into n from public.profiles where id = pa;
  if n <> 1 then raise exception 'FAIL B cannot read A''s profile'; end if;
  update public.pantry_items set share_left = 0.5 where id = milk;
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'FAIL B could not use the milk'; end if;
  perform public.rename_shared_pantry(flat, 'Flat 4');
  checks := checks + 5;
  begin
    perform public.delete_shared_pantry(flat);
    raise exception 'FAIL deleted with A still in it';
  exception when raise_exception then
    if sqlerrm <> 'not_alone' then raise; end if;
    checks := checks + 1;
  end;

  -- A, who made it, leaves: the milk stays for B, and A sees none of it.
  perform set_config('request.jwt.claims', as_a, true);
  perform public.leave_shared_pantry(flat);
  select count(*) into n from public.pantry_items;
  if n <> 0 then raise exception 'FAIL A still sees the food'; end if;
  select count(*) into n from public.pantry_members
  where profile_id = pa and deleted_at is not null;
  if n <> 1 then raise exception 'FAIL A cannot see its own left row'; end if;
  update public.pantry_items set share_left = 0 where id = milk;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL A changed the milk after leaving'; end if;
  perform set_config('request.jwt.claims', as_b, true);
  select count(*) into n from public.pantry_items
  where id = milk and share_left = 0.5 and deleted_at is null;
  if n <> 1 then raise exception 'FAIL the milk went with A'; end if;
  checks := checks + 4;

  -- B, alone, stops sharing it, and undoes that.
  perform public.delete_shared_pantry(flat);
  perform set_config('request.jwt.claims', as_c, true);
  begin
    perform public.join_shared_pantry(code);
    raise exception 'FAIL joined a deleted pantry';
  exception when raise_exception then
    if sqlerrm <> 'no_pantry' then raise; end if;
    checks := checks + 1;
  end;
  perform set_config('request.jwt.claims', as_b, true);
  perform public.restore_shared_pantry(flat);
  select count(*) into n from public.shared_pantries
  where id = flat and deleted_at is null and name = 'Flat 4';
  if n <> 1 then raise exception 'FAIL restore'; end if;
  checks := checks + 1;

  raise exception 'ROLLED BACK: all % checks passed', checks;
end
$check$;
