-- 5c-3 (D-290, D-291, docs/PLAN_5c3.md): shared pantries.
--
-- The same shape as 5c-1's shared plans (20261227230000_shared_plans.sql):
-- phones upsert the food under row-level security; pantries and their
-- people change only through the RPCs below. A pantry has no owner:
-- everyone in it is equal, and the food stays when someone leaves.
-- Only additions: nothing existing is changed but the one read policy on
-- profiles, which also lets you read the people you share a pantry with.

-- ---------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------

create table public.shared_pantries (
  id uuid primary key,
  name text not null check (char_length(name) between 1 and 80),
  -- 8 characters without look-alikes, as a shared plan's.
  invite_code text not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now()
);

create table public.pantry_members (
  id uuid primary key default gen_random_uuid(),
  pantry_id uuid not null references public.shared_pantries (id),
  profile_id uuid not null references public.profiles (id),
  -- The member's account, so row-level security needs no profile lookup.
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- Set when the member leaves; cleared if they join again.
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now(),
  unique (pantry_id, profile_id)
);

create index pantry_members_user on public.pantry_members (user_id);
create index pantry_members_profile on public.pantry_members (profile_id);

create table public.pantry_items (
  id uuid primary key,
  pantry_id uuid not null references public.shared_pantries (id),
  name text not null,
  item_key text not null,
  quantity double precision,
  unit text,
  share_left double precision not null default 1
    check (share_left between 0 and 1),
  place text not null,
  added_on date not null,
  expires_on date,
  -- Used up or thrown out; the row stays, for Undo.
  gone_at timestamptz,
  gone_reason text,
  -- No foreign key: a phone must not get stuck on who added something.
  added_by uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now()
);

create index pantry_items_pantry on public.pantry_items (pantry_id);

create trigger shared_pantries_server_updated_at
  before insert or update on public.shared_pantries
  for each row execute function public.set_server_updated_at();
create trigger pantry_members_server_updated_at
  before insert or update on public.pantry_members
  for each row execute function public.set_server_updated_at();
create trigger pantry_items_server_updated_at
  before insert or update on public.pantry_items
  for each row execute function public.set_server_updated_at();

create index shared_pantries_sua on public.shared_pantries (server_updated_at);
create index pantry_members_sua on public.pantry_members (server_updated_at);
create index pantry_items_sua on public.pantry_items (server_updated_at);

-- ---------------------------------------------------------------------
-- Helpers for row-level security, in `private` (L-285).
-- ---------------------------------------------------------------------

create function private.is_pantry_member(pantry uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.pantry_members m
    where m.pantry_id = pantry
      and m.user_id = (select auth.uid())
      and m.deleted_at is null
  )
$$;

create function private.shares_pantry_with(profile uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.pantry_members mine
    join public.pantry_members theirs on theirs.pantry_id = mine.pantry_id
    where mine.user_id = (select auth.uid())
      and mine.deleted_at is null
      and theirs.profile_id = profile
  )
$$;

-- ---------------------------------------------------------------------
-- Row-level security
-- ---------------------------------------------------------------------

alter table public.shared_pantries enable row level security;
alter table public.pantry_members enable row level security;
alter table public.pantry_items enable row level security;

revoke all on public.shared_pantries, public.pantry_members,
  public.pantry_items from anon, authenticated;
grant select on public.shared_pantries, public.pantry_members
  to authenticated;
grant select, insert, update on public.pantry_items to authenticated;

create policy "Pantries: members read"
  on public.shared_pantries for select
  to authenticated
  using ((select private.is_pantry_member(id)));

-- You always read your own rows, so a phone learns that you left on
-- another phone.
create policy "Pantry members: members read"
  on public.pantry_members for select
  to authenticated
  using (
    user_id = (select auth.uid())
    or (select private.is_pantry_member(pantry_id))
  );

create policy "Pantry food: members read"
  on public.pantry_items for select
  to authenticated
  using ((select private.is_pantry_member(pantry_id)));

create policy "Pantry food: members insert"
  on public.pantry_items for insert
  to authenticated
  with check ((select private.is_pantry_member(pantry_id)));

create policy "Pantry food: members update"
  on public.pantry_items for update
  to authenticated
  using ((select private.is_pantry_member(pantry_id)))
  with check ((select private.is_pantry_member(pantry_id)));

alter policy "Profiles: own, or people you share a plan with, read"
  on public.profiles
  using (
    user_id = (select auth.uid())
    or (select private.shares_plan_with(id))
    or (select private.shares_pantry_with(id))
  );
alter policy "Profiles: own, or people you share a plan with, read"
  on public.profiles
  rename to "Profiles: own, or people you share with, read";

-- ---------------------------------------------------------------------
-- RPCs. Errors are a bare key, as for shared plans: no_profile,
-- no_pantry, not_member, last_member, not_alone. Joining, leaving and
-- deleting lock the pantry's row, so two at once can't leave a pantry
-- with nobody in it, or delete it as someone joins.
-- ---------------------------------------------------------------------

create function public.create_shared_pantry(p_id uuid, p_name text)
returns public.shared_pantries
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
  pantry public.shared_pantries;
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
      select 1 from public.shared_pantries s where s.invite_code = code
    );
  end loop;
  insert into public.shared_pantries (id, name, invite_code)
  values (p_id, p_name, code)
  returning * into pantry;
  insert into public.pantry_members (pantry_id, profile_id, user_id)
  values (pantry.id, me, (select auth.uid()));
  return pantry;
end;
$$;

create function public.join_shared_pantry(p_code text)
returns public.shared_pantries
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.my_profile_id();
  pantry public.shared_pantries;
begin
  if me is null then
    raise exception 'no_profile';
  end if;
  select * into pantry from public.shared_pantries s
  where s.invite_code = upper(regexp_replace(p_code, '[^A-Za-z0-9]', '', 'g'))
    and s.deleted_at is null
  for update;
  if not found then
    raise exception 'no_pantry';
  end if;
  insert into public.pantry_members (pantry_id, profile_id, user_id)
  values (pantry.id, me, (select auth.uid()))
  on conflict (pantry_id, profile_id) do update
    set deleted_at = null,
        user_id = excluded.user_id,
        updated_at = now()
    where public.pantry_members.deleted_at is not null;
  return pantry;
end;
$$;

-- How many people other than the caller are in it, with its row locked.
create function private.others_in_pantry(p_pantry uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  others integer;
begin
  perform 1 from public.shared_pantries s where s.id = p_pantry for update;
  if not private.is_pantry_member(p_pantry) then
    raise exception 'not_member';
  end if;
  select count(*) into others from public.pantry_members m
  where m.pantry_id = p_pantry
    and m.user_id <> (select auth.uid())
    and m.deleted_at is null;
  return others;
end;
$$;

-- The food stays for the others (D-290). The last one in it deletes it
-- instead (their phone keeps the food).
create function public.leave_shared_pantry(p_pantry uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if private.others_in_pantry(p_pantry) = 0 then
    raise exception 'last_member';
  end if;
  update public.pantry_members
    set deleted_at = now(), updated_at = now()
    where pantry_id = p_pantry
      and user_id = (select auth.uid())
      and deleted_at is null;
end;
$$;

create function public.rename_shared_pantry(p_pantry uuid, p_name text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not private.is_pantry_member(p_pantry) then
    raise exception 'not_member';
  end if;
  update public.shared_pantries
    set name = p_name, updated_at = now()
    where id = p_pantry;
end;
$$;

-- "Stop sharing": only when nobody else is in it. Soft, for Undo.
create function public.delete_shared_pantry(p_pantry uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if private.others_in_pantry(p_pantry) > 0 then
    raise exception 'not_alone';
  end if;
  update public.shared_pantries
    set deleted_at = now(), updated_at = now()
    where id = p_pantry and deleted_at is null;
end;
$$;

create function public.restore_shared_pantry(p_pantry uuid)
returns public.shared_pantries
language plpgsql
security definer
set search_path = ''
as $$
declare
  pantry public.shared_pantries;
begin
  if not private.is_pantry_member(p_pantry) then
    raise exception 'not_member';
  end if;
  update public.shared_pantries
    set deleted_at = null, updated_at = now()
    where id = p_pantry and deleted_at is not null;
  select * into pantry from public.shared_pantries s where s.id = p_pantry;
  return pantry;
end;
$$;

revoke all on function
  private.is_pantry_member(uuid),
  private.shares_pantry_with(uuid),
  private.others_in_pantry(uuid),
  public.create_shared_pantry(uuid, text),
  public.join_shared_pantry(text),
  public.leave_shared_pantry(uuid),
  public.rename_shared_pantry(uuid, text),
  public.delete_shared_pantry(uuid),
  public.restore_shared_pantry(uuid)
  from public, anon;
-- Policies run as the caller, so they need the first two.
grant execute on function
  private.is_pantry_member(uuid),
  private.shares_pantry_with(uuid),
  public.create_shared_pantry(uuid, text),
  public.join_shared_pantry(text),
  public.leave_shared_pantry(uuid),
  public.rename_shared_pantry(uuid, text),
  public.delete_shared_pantry(uuid),
  public.restore_shared_pantry(uuid)
  to authenticated;

alter publication supabase_realtime add table
  public.shared_pantries,
  public.pantry_members,
  public.pantry_items;
