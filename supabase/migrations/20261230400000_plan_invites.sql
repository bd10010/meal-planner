-- 5h (D-345): inviting a friend to a shared plan from the friends list.
-- The code (5c-1) stays, for people who aren't friends.
--
-- An invite is a row until it's answered, taken back, or its person joins
-- (with the code too); then it's deleted. Reached only through the RPCs.

create table public.plan_invites (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.shared_plans (id) on delete cascade,
  from_id uuid not null references public.profiles (id) on delete cascade,
  to_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (plan_id, to_id),
  check (from_id <> to_id)
);
create index plan_invites_to on public.plan_invites (to_id);
create index plan_invites_from on public.plan_invites (from_id);

alter table public.plan_invites enable row level security;
revoke all on public.plan_invites from anon, authenticated;

-- Joining answers the invite, however it's done. Without this, leaving
-- the plan later would bring the old invite back.
create function private.joined_so_no_invite()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.plan_invites i
  where i.plan_id = new.plan_id and i.to_id = new.profile_id;
  return null;
end;
$$;

create trigger plan_members_answer_invite
  after insert or update of deleted_at on public.plan_members
  for each row when (new.deleted_at is null)
  execute function private.joined_so_no_invite();

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------

create function private.on_plan(plan uuid, person uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.plan_members m
    where m.plan_id = plan and m.profile_id = person and m.deleted_at is null
  )
$$;

-- The invites `me` can answer: the one rule for the list, the bell and
-- Join. Not for a deleted plan or one that's over (a day's grace: the
-- phone's day may be behind the server's), nor from someone who has left
-- the plan or isn't a friend any more.
create function private.open_invites(me uuid)
returns setof public.plan_invites
language sql
stable
security definer
set search_path = ''
as $$
  select i.*
  from public.plan_invites i
  join public.shared_plans s on s.id = i.plan_id and s.deleted_at is null
  join public.profiles p on p.id = i.from_id and p.deleted_at is null
  where i.to_id = me
    and s.end_day >= current_date - 1
    and private.on_plan(i.plan_id, i.from_id)
    and private.are_friends(i.from_id, me)
$$;

create function private.invite_line(invite public.plan_invites)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', invite.id,
    'person', jsonb_build_object('id', p.id, 'name', p.display_name),
    'plan', jsonb_build_object(
      'id', s.id, 'name', s.name,
      'start_day', s.start_day, 'end_day', s.end_day
    )
  )
  from public.shared_plans s, public.profiles p
  where s.id = invite.plan_id and p.id = invite.from_id
$$;

-- ---------------------------------------------------------------------
-- RPCs. Errors are a bare key: no_profile, not_member, plan_deleted,
-- not_friends, no_invite.
-- ---------------------------------------------------------------------

-- Who is invited to a plan of yours and hasn't answered: profile ids.
create function public.plan_invited(p_plan uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  if not private.on_plan(p_plan, me) then
    raise exception 'not_member';
  end if;
  return (
    select coalesce(jsonb_agg(i.to_id order by i.created_at, i.id), '[]')
    from public.plan_invites i
    where i.plan_id = p_plan
  );
end;
$$;

-- Asks a friend. Someone on the plan already stays as they are. Asked
-- before by someone else: it's your invite now, as theirs may not count
-- any more (they left, or aren't friends).
create function public.invite_to_plan(p_plan uuid, p_profile uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  if not private.on_plan(p_plan, me) then
    raise exception 'not_member';
  end if;
  if not exists (
    select 1 from public.shared_plans s
    where s.id = p_plan and s.deleted_at is null
  ) then
    raise exception 'plan_deleted';
  end if;
  if not private.are_friends(me, p_profile) then
    raise exception 'not_friends';
  end if;
  if private.on_plan(p_plan, p_profile) then
    return;
  end if;
  insert into public.plan_invites as i (plan_id, from_id, to_id)
  values (p_plan, me, p_profile)
  on conflict (plan_id, to_id) do update
    set from_id = me, created_at = now()
    where i.from_id <> me;
end;
$$;

-- Takes an invite back: anyone on the plan can, as anyone can invite.
create function public.uninvite_from_plan(p_plan uuid, p_profile uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not private.on_plan(p_plan, private.me_or_fail()) then
    raise exception 'not_member';
  end if;
  delete from public.plan_invites i
  where i.plan_id = p_plan and i.to_id = p_profile;
end;
$$;

-- Yours to answer, newest first.
create function public.my_plan_invites()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  return (
    select coalesce(
      jsonb_agg(private.invite_line(i) order by i.created_at desc, i.id),
      '[]'::jsonb
    )
    from private.open_invites(me) i
  );
end;
$$;

-- Yes: you're on the plan, which is returned as join_shared_plan does.
-- No: the invite is gone, and null comes back; nobody is told.
create function public.answer_plan_invite(p_invite uuid, p_yes boolean)
returns public.shared_plans
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  the_plan uuid;
  plan public.shared_plans;
begin
  if not p_yes then
    delete from public.plan_invites i where i.id = p_invite and i.to_id = me;
    return null;
  end if;
  select i.plan_id into the_plan
  from private.open_invites(me) i where i.id = p_invite;
  if the_plan is null then
    raise exception 'no_invite';
  end if;
  insert into public.plan_members (plan_id, profile_id, user_id)
  values (the_plan, me, (select auth.uid()))
  on conflict (plan_id, profile_id) do update
    set deleted_at = null,
        user_id = excluded.user_id,
        updated_at = now()
    where public.plan_members.deleted_at is not null;
  select * into plan from public.shared_plans s where s.id = the_plan;
  return plan;
end;
$$;

-- ---------------------------------------------------------------------
-- The bell: invites too, until they're answered.
-- ---------------------------------------------------------------------

alter function private.activity_of(uuid) rename to social_activity_of;
create function private.activity_of(me uuid)
returns table (at timestamptz, event jsonb)
language sql
stable
security definer
set search_path = ''
as $$
  select a.at, a.event from private.social_activity_of(me) a
  union all
  select i.created_at,
    jsonb_build_object('kind', 'invite') || private.invite_line(i)
  from private.open_invites(me) i
$$;

-- ---------------------------------------------------------------------
-- Who may call what
-- ---------------------------------------------------------------------

revoke all on function
  private.joined_so_no_invite(),
  private.on_plan(uuid, uuid),
  private.open_invites(uuid),
  private.invite_line(public.plan_invites),
  private.activity_of(uuid),
  public.plan_invited(uuid),
  public.invite_to_plan(uuid, uuid),
  public.uninvite_from_plan(uuid, uuid),
  public.my_plan_invites(),
  public.answer_plan_invite(uuid, boolean)
  from public, anon, authenticated;
grant execute on function
  public.plan_invited(uuid),
  public.invite_to_plan(uuid, uuid),
  public.uninvite_from_plan(uuid, uuid),
  public.my_plan_invites(),
  public.answer_plan_invite(uuid, boolean)
  to authenticated;
