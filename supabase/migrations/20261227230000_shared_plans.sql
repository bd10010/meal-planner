-- 5c-1 (D-278 to D-281, docs/PLAN_5c1.md): shared plans with claiming.
--
-- Phones are local-first (D-271): each keeps its own Drift database and a
-- sync service copies shared rows up (an outbox filled by SQLite triggers)
-- and down ("rows newer than my cursor", by `server_updated_at`).
-- Plans and members are written only through the RPCs below; dishes,
-- who's eating and recipes are upserted by phones under row-level security.
-- Nothing is ever hard-deleted: `deleted_at` (D-005).

-- The server's clock for every write. clock_timestamp(), not now(): now()
-- is the transaction's start, so a long transaction could stamp a row
-- earlier than rows other phones have already pulled past. Pulls still
-- overlap by 5 s, as commit order doesn't follow these stamps (D-281).
create or replace function public.set_server_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.server_updated_at := clock_timestamp();
  return new;
end;
$$;

-- `authenticated` got truncate, references, trigger and maintain on
-- profiles through Supabase's default privileges: keep only what the app
-- uses.
revoke all on public.profiles from anon, authenticated;
grant select, insert, update on public.profiles to authenticated;

-- ---------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------

create table public.shared_plans (
  id uuid primary key,
  name text not null check (char_length(name) between 1 and 80),
  start_day date not null,
  end_day date not null,
  owner_id uuid not null references public.profiles (id),
  -- 8 characters without look-alikes (no 0 O 1 I), shown as K7QM-4X2P.
  invite_code text not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now(),
  check (end_day >= start_day)
);

create table public.plan_members (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.shared_plans (id),
  profile_id uuid not null references public.profiles (id),
  -- The member's account, so row-level security needs no profile lookup.
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- Set when the member leaves; cleared if they join again.
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now(),
  unique (plan_id, profile_id)
);

create index plan_members_user on public.plan_members (user_id);

-- A dish on a shared plan: only the columns every member shares. Each
-- phone keeps its own portion, and works out people and servings from
-- who's eating, guests and extra servings (D-281).
create table public.planned_meals (
  id uuid primary key,
  plan_id uuid not null references public.shared_plans (id),
  day date not null,
  slot text not null,
  position integer not null default 0,
  mode text not null,
  -- No foreign keys on these three: a phone that sends a dish before the
  -- row it points at must not get stuck. Readers skip what they lack.
  recipe_id uuid,
  variant_id text,
  leftover_of_id uuid,
  title text,
  status text not null default 'planned',
  note text,
  -- Whoever tapped "I'll make it": the dish is on their shopping list.
  claimed_by uuid references public.profiles (id),
  -- People eating who aren't in the app.
  guests integer not null default 0 check (guests between 0 and 99),
  -- Servings the cook adds on top of the worked-out ones.
  extra_servings integer not null default 0
    check (extra_servings between -99 and 99),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now()
);

create index planned_meals_plan on public.planned_meals (plan_id);
create index planned_meals_recipe on public.planned_meals (recipe_id);

-- Who's eating a dish. No row = eating; a row says yes or no. The id is a
-- UUIDv5 of the dish and the person, so every phone makes the same one.
create table public.meal_eaters (
  id uuid primary key,
  meal_id uuid not null references public.planned_meals (id)
    deferrable initially deferred,
  profile_id uuid not null references public.profiles (id),
  eating boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now(),
  unique (meal_id, profile_id)
);

create index meal_eaters_meal on public.meal_eaters (meal_id);

-- A recipe used on a shared plan, as one row: `data` is 5a's
-- `recipe.json` encoding (lib/domain/recipes/recipe_file.dart), D-018.
create table public.recipes (
  id uuid primary key,
  owner_id uuid not null references public.profiles (id),
  title text not null,
  data jsonb not null,
  visibility text not null default 'private',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now()
);

create index recipes_owner on public.recipes (owner_id);

create trigger shared_plans_server_updated_at
  before insert or update on public.shared_plans
  for each row execute function public.set_server_updated_at();
create trigger plan_members_server_updated_at
  before insert or update on public.plan_members
  for each row execute function public.set_server_updated_at();
create trigger planned_meals_server_updated_at
  before insert or update on public.planned_meals
  for each row execute function public.set_server_updated_at();
create trigger meal_eaters_server_updated_at
  before insert or update on public.meal_eaters
  for each row execute function public.set_server_updated_at();
create trigger recipes_server_updated_at
  before insert or update on public.recipes
  for each row execute function public.set_server_updated_at();

-- Pulls ask for "newer than my cursor".
create index shared_plans_sua on public.shared_plans (server_updated_at);
create index plan_members_sua on public.plan_members (server_updated_at);
create index planned_meals_sua on public.planned_meals (server_updated_at);
create index meal_eaters_sua on public.meal_eaters (server_updated_at);
create index recipes_sua on public.recipes (server_updated_at);
create index profiles_sua on public.profiles (server_updated_at);

-- ---------------------------------------------------------------------
-- Helpers for row-level security. Security definer, so a policy on
-- plan_members can ask about plan_members without looping.
-- ---------------------------------------------------------------------

create function public.my_profile_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select p.id from public.profiles p
  where p.user_id = (select auth.uid()) and p.deleted_at is null
  limit 1
$$;

create function public.is_plan_member(plan uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.plan_members m
    where m.plan_id = plan
      and m.user_id = (select auth.uid())
      and m.deleted_at is null
  )
$$;

create function public.is_meal_member(meal uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.planned_meals pm
    join public.plan_members m on m.plan_id = pm.plan_id
    where pm.id = meal
      and m.user_id = (select auth.uid())
      and m.deleted_at is null
  )
$$;

create function public.shares_plan_with(profile uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.plan_members mine
    join public.plan_members theirs on theirs.plan_id = mine.plan_id
    where mine.user_id = (select auth.uid())
      and mine.deleted_at is null
      and theirs.profile_id = profile
  )
$$;

create function public.can_read_recipe(recipe uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.planned_meals pm
    join public.plan_members m on m.plan_id = pm.plan_id
    where pm.recipe_id = recipe
      and m.user_id = (select auth.uid())
      and m.deleted_at is null
  )
$$;

-- ---------------------------------------------------------------------
-- Row-level security
-- ---------------------------------------------------------------------

alter table public.shared_plans enable row level security;
alter table public.plan_members enable row level security;
alter table public.planned_meals enable row level security;
alter table public.meal_eaters enable row level security;
alter table public.recipes enable row level security;

revoke all on public.shared_plans, public.plan_members, public.planned_meals,
  public.meal_eaters, public.recipes from anon, authenticated;
grant select on public.shared_plans, public.plan_members to authenticated;
grant select, insert, update on public.planned_meals, public.meal_eaters,
  public.recipes to authenticated;

-- Plans: members read them (a deleted plan too, so phones learn of it).
create policy "Plans: members read"
  on public.shared_plans for select
  to authenticated
  using ((select public.is_plan_member(id)));

-- Members: the plan's members read each other; you always read your own
-- rows, so a phone learns that you left on another phone.
create policy "Members: members read"
  on public.plan_members for select
  to authenticated
  using (
    user_id = (select auth.uid())
    or (select public.is_plan_member(plan_id))
  );

create policy "Dishes: members read"
  on public.planned_meals for select
  to authenticated
  using ((select public.is_plan_member(plan_id)));

create policy "Dishes: members insert"
  on public.planned_meals for insert
  to authenticated
  with check ((select public.is_plan_member(plan_id)));

create policy "Dishes: members update"
  on public.planned_meals for update
  to authenticated
  using ((select public.is_plan_member(plan_id)))
  with check ((select public.is_plan_member(plan_id)));

create policy "Who's eating: members read"
  on public.meal_eaters for select
  to authenticated
  using ((select public.is_meal_member(meal_id)));

create policy "Who's eating: members insert"
  on public.meal_eaters for insert
  to authenticated
  with check ((select public.is_meal_member(meal_id)));

create policy "Who's eating: members update"
  on public.meal_eaters for update
  to authenticated
  using ((select public.is_meal_member(meal_id)))
  with check ((select public.is_meal_member(meal_id)));

-- Recipes: read by the owner, or by anyone in a plan that uses one;
-- written only by the owner. 5d adds "Who can see it" (D-270).
create policy "Recipes: owner or plan members read"
  on public.recipes for select
  to authenticated
  using (
    owner_id = (select public.my_profile_id())
    or (select public.can_read_recipe(id))
  );

create policy "Recipes: owner inserts"
  on public.recipes for insert
  to authenticated
  with check (owner_id = (select public.my_profile_id()));

create policy "Recipes: owner updates"
  on public.recipes for update
  to authenticated
  using (owner_id = (select public.my_profile_id()))
  with check (owner_id = (select public.my_profile_id()));

-- Profiles: also read the people you share a plan with.
create policy "Profiles: people you share a plan with read"
  on public.profiles for select
  to authenticated
  using ((select public.shares_plan_with(id)));

-- ---------------------------------------------------------------------
-- RPCs: the only way to write plans and members. Errors are raised with
-- a short key as the message ('no_plan', 'not_owner', …) for the app.
-- ---------------------------------------------------------------------

create function public.create_shared_plan(
  p_id uuid,
  p_name text,
  p_start_day date,
  p_end_day date
)
returns public.shared_plans
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := public.my_profile_id();
  -- 32 letters and digits without 0 O 1 I: a byte mod 32 is unbiased.
  alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  code text;
  bytes bytea;
  plan public.shared_plans;
begin
  if me is null then
    raise exception 'no_profile';
  end if;
  loop
    bytes := extensions.gen_random_bytes(8);
    code := '';
    for i in 0..7 loop
      code := code || substr(alphabet, get_byte(bytes, i) % 32 + 1, 1);
    end loop;
    exit when not exists (
      select 1 from public.shared_plans s where s.invite_code = code
    );
  end loop;
  insert into public.shared_plans (id, name, start_day, end_day, owner_id,
    invite_code)
  values (p_id, p_name, p_start_day, p_end_day, me, code)
  returning * into plan;
  insert into public.plan_members (plan_id, profile_id, user_id)
  values (plan.id, me, (select auth.uid()));
  return plan;
end;
$$;

create function public.join_shared_plan(p_code text)
returns public.shared_plans
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := public.my_profile_id();
  plan public.shared_plans;
begin
  if me is null then
    raise exception 'no_profile';
  end if;
  select * into plan from public.shared_plans s
  where s.invite_code = upper(regexp_replace(p_code, '[^A-Za-z0-9]', '', 'g'))
    and s.deleted_at is null;
  if not found then
    raise exception 'no_plan';
  end if;
  insert into public.plan_members (plan_id, profile_id, user_id)
  values (plan.id, me, (select auth.uid()))
  on conflict (plan_id, profile_id) do update
    set deleted_at = null,
        user_id = excluded.user_id,
        updated_at = now()
    where public.plan_members.deleted_at is not null;
  return plan;
end;
$$;

-- Leaving clears your claims and who's-eating rows. The phone has already
-- copied the dishes you were eating into your own plan (D-273, D-280).
create function public.leave_shared_plan(p_plan uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := public.my_profile_id();
begin
  if not public.is_plan_member(p_plan) then
    raise exception 'not_member';
  end if;
  if exists (
    select 1 from public.shared_plans s
    where s.id = p_plan and s.owner_id = me and s.deleted_at is null
  ) then
    raise exception 'owner_cannot_leave';
  end if;
  update public.plan_members
    set deleted_at = now(), updated_at = now()
    where plan_id = p_plan and profile_id = me and deleted_at is null;
  update public.planned_meals
    set claimed_by = null, updated_at = now()
    where plan_id = p_plan and claimed_by = me;
  update public.meal_eaters e
    set deleted_at = now(), updated_at = now()
    from public.planned_meals pm
    where pm.id = e.meal_id and pm.plan_id = p_plan
      and e.profile_id = me and e.deleted_at is null;
end;
$$;

-- Owner only, for the rest: a short guard.
create function public.assert_plan_owner(p_plan uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.shared_plans s
    where s.id = p_plan and s.owner_id = public.my_profile_id()
  ) then
    raise exception 'not_owner';
  end if;
end;
$$;

create function public.make_plan_owner(p_plan uuid, p_profile uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.assert_plan_owner(p_plan);
  if not exists (
    select 1 from public.plan_members m
    where m.plan_id = p_plan and m.profile_id = p_profile
      and m.deleted_at is null
  ) then
    raise exception 'not_member';
  end if;
  update public.shared_plans
    set owner_id = p_profile, updated_at = now()
    where id = p_plan;
end;
$$;

create function public.update_shared_plan(
  p_plan uuid,
  p_name text,
  p_start_day date,
  p_end_day date
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.assert_plan_owner(p_plan);
  update public.shared_plans
    set name = p_name, start_day = p_start_day, end_day = p_end_day,
        updated_at = now()
    where id = p_plan;
end;
$$;

-- Deleting keeps the rows (soft delete), so Undo can bring it back. Phones
-- drop a deleted plan's dishes (D-280).
create function public.delete_shared_plan(p_plan uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.assert_plan_owner(p_plan);
  update public.shared_plans
    set deleted_at = now(), updated_at = now()
    where id = p_plan and deleted_at is null;
end;
$$;

create function public.restore_shared_plan(p_plan uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.assert_plan_owner(p_plan);
  update public.shared_plans
    set deleted_at = null, updated_at = now()
    where id = p_plan and deleted_at is not null;
end;
$$;

-- Functions aren't executable by default here (the default privileges
-- leave out PUBLIC); signed-in users get exactly these.
revoke all on function
  public.my_profile_id(),
  public.is_plan_member(uuid),
  public.is_meal_member(uuid),
  public.shares_plan_with(uuid),
  public.can_read_recipe(uuid),
  public.create_shared_plan(uuid, text, date, date),
  public.join_shared_plan(text),
  public.leave_shared_plan(uuid),
  public.assert_plan_owner(uuid),
  public.make_plan_owner(uuid, uuid),
  public.update_shared_plan(uuid, text, date, date),
  public.delete_shared_plan(uuid),
  public.restore_shared_plan(uuid)
  from public, anon;
grant execute on function
  public.my_profile_id(),
  public.is_plan_member(uuid),
  public.is_meal_member(uuid),
  public.shares_plan_with(uuid),
  public.can_read_recipe(uuid),
  public.create_shared_plan(uuid, text, date, date),
  public.join_shared_plan(text),
  public.leave_shared_plan(uuid),
  public.make_plan_owner(uuid, uuid),
  public.update_shared_plan(uuid, text, date, date),
  public.delete_shared_plan(uuid),
  public.restore_shared_plan(uuid)
  to authenticated;

-- ---------------------------------------------------------------------
-- Realtime: a change nudges members' phones to pull (row-level security
-- decides who hears about which row).
-- ---------------------------------------------------------------------

alter publication supabase_realtime add table
  public.profiles,
  public.shared_plans,
  public.plan_members,
  public.planned_meals,
  public.meal_eaters,
  public.recipes;
