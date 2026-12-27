-- 5c-1, after `db advisors` on 20261227230000_shared_plans.sql:
-- 1. The row-level security helpers move out of `public`, so the API
--    (PostgREST serves only `public`) can't call them as RPCs. Policies
--    point at functions by id, so they follow the move. The RPCs that
--    call them by name are recreated with the new names.
-- 2. `profiles` gets one read policy instead of two (each permissive
--    policy runs for every row).
-- The seven RPCs (create, join, leave, make owner, update, delete,
-- restore) stay callable by signed-in users on purpose: the advisor's
-- "SECURITY DEFINER function executable" warning for them is expected.

create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

alter function public.my_profile_id() set schema private;
alter function public.is_plan_member(uuid) set schema private;
alter function public.is_meal_member(uuid) set schema private;
alter function public.shares_plan_with(uuid) set schema private;
alter function public.can_read_recipe(uuid) set schema private;
alter function public.assert_plan_owner(uuid) set schema private;

-- The helpers' bodies only use schema-qualified tables, so they need no
-- change. The RPCs below called them as public.*.

create or replace function public.create_shared_plan(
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
  me uuid := private.my_profile_id();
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

create or replace function public.join_shared_plan(p_code text)
returns public.shared_plans
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.my_profile_id();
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

create or replace function public.leave_shared_plan(p_plan uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.my_profile_id();
begin
  if not private.is_plan_member(p_plan) then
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

create or replace function private.assert_plan_owner(p_plan uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.shared_plans s
    where s.id = p_plan and s.owner_id = private.my_profile_id()
  ) then
    raise exception 'not_owner';
  end if;
end;
$$;

create or replace function public.make_plan_owner(p_plan uuid, p_profile uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.assert_plan_owner(p_plan);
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

create or replace function public.update_shared_plan(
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
  perform private.assert_plan_owner(p_plan);
  update public.shared_plans
    set name = p_name, start_day = p_start_day, end_day = p_end_day,
        updated_at = now()
    where id = p_plan;
end;
$$;

create or replace function public.delete_shared_plan(p_plan uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.assert_plan_owner(p_plan);
  update public.shared_plans
    set deleted_at = now(), updated_at = now()
    where id = p_plan and deleted_at is null;
end;
$$;

create or replace function public.restore_shared_plan(p_plan uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.assert_plan_owner(p_plan);
  update public.shared_plans
    set deleted_at = null, updated_at = now()
    where id = p_plan and deleted_at is not null;
end;
$$;

-- One read policy on profiles.
drop policy "Own profile: read" on public.profiles;
drop policy "Profiles: people you share a plan with read" on public.profiles;
create policy "Profiles: own, or people you share a plan with, read"
  on public.profiles for select
  to authenticated
  using (
    user_id = (select auth.uid())
    or (select private.shares_plan_with(id))
  );
