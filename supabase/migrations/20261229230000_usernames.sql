-- Usernames (D-305): "@samlee" tells two people called Sam Lee apart, and
-- search finds people by it.
--
-- Only additions: the functions made again below answer with one more key,
-- which builds from before this ignore.

-- ---------------------------------------------------------------------
-- Table
-- ---------------------------------------------------------------------

-- Not a column of `profiles`: people write their own row there straight
-- from the phone, and a username changes only through `set_username`.
create table public.usernames (
  profile_id uuid primary key references public.profiles (id)
    on delete cascade,
  -- The app's rule too: `usernameProblem` in lib/domain/sharing/social.dart.
  username text not null unique
    constraint usernames_rule check (username ~ '^[a-z][a-z0-9_]{2,19}$')
);

-- Reached only through the RPCs: row-level security on, no policies, no
-- grants.
alter table public.usernames enable row level security;
revoke all on public.usernames from anon, authenticated;

-- ---------------------------------------------------------------------
-- Everyone gets one, made from their name (never from their email)
-- ---------------------------------------------------------------------

-- "José Núñez" -> "josenunez". A name with nothing to use ("Me", the
-- phone's own word for no name, or one in another alphabet) -> "cook".
create function private.username_base(person_name text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  base text;
begin
  -- Letters lose their accents (split off by NFD, then dropped); these
  -- few don't split.
  base := translate(
    lower(coalesce(person_name, '')), 'łøđðı', 'loddi'
  );
  base := replace(replace(replace(base, 'ß', 'ss'), 'æ', 'ae'), 'œ', 'oe');
  base := regexp_replace(normalize(base, NFD), '[^a-z0-9]', '', 'g');
  base := left(regexp_replace(base, '^[0-9]+', ''), 20);
  return case
    when base in ('', 'me') then 'cook'
    when length(base) < 3 then base || '_cook'
    else base
  end;
end;
$$;

-- The first free one: samlee, samlee2, samlee3. Two people signing in at
-- the same moment can't get the same: the second waits, then moves on.
create function private.make_username(person uuid, person_name text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  base constant text := private.username_base(person_name);
  made text := base;
  n integer := 1;
begin
  loop
    insert into public.usernames (profile_id, username)
    values (person, made)
    on conflict (username) do nothing;
    exit when found;
    n := n + 1;
    made := left(base, 20 - length(n::text)) || n;
  end loop;
  return made;
end;
$$;

create function private.new_profile_username()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.make_username(new.id, new.display_name);
  return null;
end;
$$;

create trigger profiles_username
  after insert on public.profiles
  for each row execute function private.new_profile_username();

-- The accounts there are already, oldest first.
do $$
declare
  p record;
begin
  for p in
    select id, display_name from public.profiles order by created_at, id
  loop
    perform private.make_username(p.id, p.display_name);
  end loop;
end;
$$;

-- ---------------------------------------------------------------------
-- Shown with a person, and found
-- ---------------------------------------------------------------------

create or replace function private.person_card(person uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', p.id,
    'name', p.display_name,
    'username', u.username,
    'is_private', p.is_private,
    'status', private.friend_status(me, p.id)
  )
  from public.profiles p
  left join public.usernames u on u.profile_id = p.id
  where p.id = person
$$;

-- As before, plus your own username.
create or replace function public.my_friends()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  mine text;
begin
  select c.code into mine from public.friend_codes c where c.profile_id = me;
  if mine is null then
    mine := private.new_code(me);
  end if;
  return jsonb_build_object(
    'code', mine,
    'username',
      (select u.username from public.usernames u where u.profile_id = me),
    'is_private',
      (select p.is_private from public.profiles p where p.id = me),
    'people', (
      select coalesce(
        jsonb_agg(
          private.person_card(p.id, me) order by lower(p.display_name), p.id
        ),
        '[]'::jsonb
      )
      from public.friend_links f
      join public.profiles p
        on p.id = case when f.from_id = me then f.to_id else f.from_id end
        and p.deleted_at is null
      where me in (f.from_id, f.to_id)
    )
  );
end;
$$;

-- By name or username ("@sam": usernames alone); private accounts too:
-- they can be asked. Whoever has exactly that username comes first.
-- Never an email.
create or replace function public.search_people(p_query text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  typed constant text := btrim(p_query);
  by_username constant boolean := left(typed, 1) = '@';
  words constant text := btrim(ltrim(typed, '@'));
  pattern constant text := private.like_pattern(words);
begin
  if char_length(words) < 2 then
    return '[]'::jsonb;
  end if;
  return (
    with found as (
      select p.id, p.display_name,
        coalesce(u.username = lower(words), false) as exact
      from public.profiles p
      left join public.usernames u on u.profile_id = p.id
      where p.id <> me and p.deleted_at is null
        and (
          u.username ilike pattern
          or (not by_username and p.display_name ilike pattern)
        )
      order by exact desc, lower(p.display_name), p.id
      limit 30
    )
    select coalesce(
      jsonb_agg(
        private.person_card(f.id, me)
        order by f.exact desc, lower(f.display_name), f.id
      ),
      '[]'::jsonb
    )
    from found f
  );
end;
$$;

-- ---------------------------------------------------------------------
-- Changing yours
-- ---------------------------------------------------------------------

-- Returns it as stored. Errors: no_profile, bad_username, username_taken.
-- The old one is free for anyone at once.
create function public.set_username(p_username text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  wanted constant text :=
    lower(ltrim(btrim(coalesce(p_username, '')), '@'));
begin
  if wanted !~ '^[a-z][a-z0-9_]{2,19}$' then
    raise exception 'bad_username';
  end if;
  insert into public.usernames as u (profile_id, username)
  values (me, wanted)
  on conflict (profile_id) do update set username = excluded.username;
  return wanted;
exception when unique_violation then
  raise exception 'username_taken';
end;
$$;

-- ---------------------------------------------------------------------
-- Who may call what (the functions made again keep their grants)
-- ---------------------------------------------------------------------

revoke all on function
  private.username_base(text),
  private.make_username(uuid, text),
  private.new_profile_username(),
  public.set_username(text)
  from public, anon, authenticated;
grant execute on function public.set_username(text) to authenticated;
