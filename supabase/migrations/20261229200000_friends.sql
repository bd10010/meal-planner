-- 5d (D-301, D-302, docs/PLAN_5d.md): friends, likes, and looking through
-- other people's recipes.
--
-- Browsing goes ONLY through the RPCs below. The read policies on
-- `recipes` and `profiles` stay as they were: phones pull every row those
-- let them read, so opening them would copy everyone's recipes to every
-- phone (older builds too).
--
-- Who sees a recipe: its `visibility` ('private' = Only me, 'friends',
-- 'public' = Everyone), and never more than friends when its owner's
-- account is private.

-- ---------------------------------------------------------------------
-- Tables and columns
-- ---------------------------------------------------------------------

-- Accounts start public (the owner's choice, D-301).
alter table public.profiles
  add column is_private boolean not null default false;

alter table public.recipes
  add constraint recipes_visibility_known
  check (visibility in ('private', 'friends', 'public'));

-- The bucket paths a recipe names, for the photos' read rule.
alter table public.recipes
  add column photos jsonb generated always as (
    jsonb_path_query_array(data, '$.recipe.coverPhoto')
    || jsonb_path_query_array(data, '$.recipe.steps[*].photo')
  ) stored;
create index recipes_photos on public.recipes using gin (photos);

-- One row per pair of people: a request until `accepted_at` is set, then
-- friends. Declining, cancelling and unfriending delete the row.
create table public.friend_links (
  id uuid primary key default gen_random_uuid(),
  from_id uuid not null references public.profiles (id) on delete cascade,
  to_id uuid not null references public.profiles (id) on delete cascade,
  accepted_at timestamptz,
  created_at timestamptz not null default now(),
  check (from_id <> to_id)
);
create unique index friend_links_pair on public.friend_links
  (least(from_id, to_id), greatest(from_id, to_id));
create index friend_links_from on public.friend_links (from_id);
create index friend_links_to on public.friend_links (to_id);

-- Not a column of `profiles`: the people you share a plan with read that
-- table, and a code makes you friends at once.
create table public.friend_codes (
  profile_id uuid primary key references public.profiles (id)
    on delete cascade,
  code text not null unique
);

create table public.recipe_likes (
  recipe_id uuid not null references public.recipes (id) on delete cascade,
  profile_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (recipe_id, profile_id)
);
create index recipe_likes_profile on public.recipe_likes (profile_id);

-- Reached only through the RPCs: row-level security on, no policies, no
-- grants.
alter table public.friend_links enable row level security;
alter table public.friend_codes enable row level security;
alter table public.recipe_likes enable row level security;
revoke all on public.friend_links, public.friend_codes, public.recipe_likes
  from anon, authenticated;

-- ---------------------------------------------------------------------
-- Helpers, in `private` (L-285)
-- ---------------------------------------------------------------------

-- The caller's profile, or the error 'no_profile'.
create function private.me_or_fail()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.my_profile_id();
begin
  if me is null then
    raise exception 'no_profile';
  end if;
  return me;
end;
$$;

create function private.are_friends(a uuid, b uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.friend_links f
    where f.accepted_at is not null
      and least(f.from_id, f.to_id) = least(a, b)
      and greatest(f.from_id, f.to_id) = greatest(a, b)
  )
$$;

-- What `other` is to `me`: me, friend, sent (I asked), received (they
-- asked), none.
create function private.friend_status(me uuid, other uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case when me = other then 'me' else coalesce((
    select case
      when f.accepted_at is not null then 'friend'
      when f.from_id = me then 'sent'
      else 'received'
    end
    from public.friend_links f
    where least(f.from_id, f.to_id) = least(me, other)
      and greatest(f.from_id, f.to_id) = greatest(me, other)
  ), 'none') end
$$;

-- Whether the caller may look at `recipe`: the one rule for browsing,
-- searching, opening and liking. Your own count as others see them.
create function private.can_browse(recipe uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.recipes r
    join public.profiles o on o.id = r.owner_id and o.deleted_at is null
    cross join (select private.my_profile_id() as id) me
    where r.id = recipe
      and r.deleted_at is null
      and me.id is not null
      and r.visibility in ('friends', 'public')
      and (
        r.owner_id = me.id
        or (r.visibility = 'public' and not o.is_private)
        or private.are_friends(r.owner_id, me.id)
      )
  )
$$;

-- Reading a recipe because a shared plan uses it (5c-1), now only when
-- its owner is, or was, on that plan. Browsing shows people recipe ids,
-- and without this, putting such an id on a plan of your own would keep
-- the recipe readable after its owner hid it.
create or replace function private.can_read_recipe(recipe uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.planned_meals pm
    join public.plan_members m on m.plan_id = pm.plan_id
    join public.recipes r on r.id = pm.recipe_id
    join public.plan_members o
      on o.plan_id = pm.plan_id and o.profile_id = r.owner_id
    where pm.recipe_id = recipe
      and m.user_id = (select auth.uid())
      and m.deleted_at is null
  )
$$;

-- A photo is seen by whoever may see a recipe that names it, and only in
-- that recipe's owner's folder: naming someone else's photo in a recipe
-- of your own shows you nothing.
create function private.can_see_photo(path text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.recipes r
    join public.profiles o on o.id = r.owner_id
    where r.photos ? path
      and split_part(path, '/', 1) = o.user_id::text
      and (private.can_browse(r.id) or private.can_read_recipe(r.id))
  )
$$;

-- A recipe as a tile, with what the phone needs to sort by taste.
create function private.recipe_card(recipe uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', r.id,
    'owner_id', r.owner_id,
    'owner_name', o.display_name,
    'friend', private.are_friends(r.owner_id, me),
    'title', r.title,
    'cover', r.data #> '{recipe,coverPhoto}',
    'total_minutes', r.data #> '{recipe,totalMinutes}',
    'prep_minutes', r.data #> '{recipe,prepMinutes}',
    'cook_minutes', r.data #> '{recipe,cookMinutes}',
    'tags', coalesce(r.data #> '{recipe,tags}', '[]'::jsonb),
    'ingredients',
      jsonb_path_query_array(r.data, '$.recipe.ingredients[*].name'),
    'created_at', r.created_at,
    'likes',
      (select count(*) from public.recipe_likes l where l.recipe_id = r.id),
    'liked', exists (
      select 1 from public.recipe_likes l
      where l.recipe_id = r.id and l.profile_id = me
    )
  )
  from public.recipes r
  join public.profiles o on o.id = r.owner_id
  where r.id = recipe
$$;

create function private.person_card(person uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', p.id,
    'name', p.display_name,
    'is_private', p.is_private,
    'status', private.friend_status(me, p.id)
  )
  from public.profiles p
  where p.id = person
$$;

-- An `ilike` pattern for text someone typed: % and _ mean themselves.
create function private.like_pattern(typed text)
returns text
language sql
immutable
set search_path = ''
as $$
  select '%' || regexp_replace(
    left(btrim(typed), 60), '([\\%_])', '\\\1', 'g'
  ) || '%'
$$;

create function private.likes_of(recipe uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'likes', count(*),
    'liked', coalesce(bool_or(l.profile_id = me), false)
  )
  from public.recipe_likes l
  where l.recipe_id = recipe
$$;

-- ---------------------------------------------------------------------
-- RPCs: recipes. Errors are a bare key: no_profile, no_recipe,
-- own_recipe, no_person, no_friend_code, own_code.
-- ---------------------------------------------------------------------

-- Other people's recipes for Home (or, with p_friends, your friends'
-- alone): the newest, and the most liked. The phone sorts them.
create function public.browse_recipes(
  p_friends boolean default false,
  p_limit integer default 200
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  most integer := least(greatest(p_limit, 1), 300);
begin
  return (
    with seen as (
      select r.id, r.created_at,
        (select count(*) from public.recipe_likes l where l.recipe_id = r.id)
          as likes
      from public.recipes r
      where r.owner_id <> me
        and (not p_friends or private.are_friends(r.owner_id, me))
        and private.can_browse(r.id)
    ), ranked as (
      select s.id, s.created_at,
        row_number() over (order by s.created_at desc, s.id) as newest,
        row_number() over (order by s.likes desc, s.created_at desc, s.id)
          as liked
      from seen s
    )
    select coalesce(
      jsonb_agg(private.recipe_card(k.id, me) order by k.created_at desc, k.id),
      '[]'::jsonb
    )
    from ranked k
    where k.newest <= most or k.liked <= most / 2
  );
end;
$$;

-- By name or ingredient: names first, then friends', then most liked.
create function public.search_recipes(
  p_query text,
  p_limit integer default 60
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  pattern text := private.like_pattern(p_query);
begin
  if char_length(btrim(p_query)) < 2 then
    return '[]'::jsonb;
  end if;
  return (
    with found as (
      select r.id, r.created_at,
        r.title ilike pattern as by_name,
        private.are_friends(r.owner_id, me) as friend,
        (select count(*) from public.recipe_likes l where l.recipe_id = r.id)
          as likes
      from public.recipes r
      where r.owner_id <> me
        and (
          r.title ilike pattern
          or exists (
            select 1 from jsonb_array_elements_text(
              jsonb_path_query_array(r.data, '$.recipe.ingredients[*].name')
            ) i(name)
            where i.name ilike pattern
          )
        )
        and private.can_browse(r.id)
      order by by_name desc, friend desc, likes desc, r.created_at desc, r.id
      limit least(greatest(p_limit, 1), 100)
    )
    select coalesce(
      jsonb_agg(
        private.recipe_card(f.id, me)
        order by f.by_name desc, f.friend desc, f.likes desc,
          f.created_at desc, f.id
      ),
      '[]'::jsonb
    )
    from found f
  );
end;
$$;

-- Someone's page: who they are to you, and the recipes you may see (your
-- own page: what others see).
create function public.person_page(p_profile uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  if not exists (
    select 1 from public.profiles p
    where p.id = p_profile and p.deleted_at is null
  ) then
    raise exception 'no_person';
  end if;
  return private.person_card(p_profile, me) || jsonb_build_object(
    'recipes', (
      select coalesce(
        jsonb_agg(
          private.recipe_card(r.id, me) order by r.created_at desc, r.id
        ),
        '[]'::jsonb
      )
      from public.recipes r
      where r.owner_id = p_profile and private.can_browse(r.id)
    )
  );
end;
$$;

-- One recipe in full, as a sync row, with its owner's name.
create function public.open_recipe(p_recipe uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  if not private.can_browse(p_recipe) then
    raise exception 'no_recipe';
  end if;
  return (
    select jsonb_build_object(
      'recipe', to_jsonb(r) - 'photos',
      'owner_name', o.display_name
    )
    from public.recipes r
    join public.profiles o on o.id = r.owner_id
    where r.id = p_recipe
  );
end;
$$;

-- A recipe's likes: how many, and whether one is yours. Never who.
create function public.recipe_likes_of(p_recipe uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  if not private.can_browse(p_recipe) then
    raise exception 'no_recipe';
  end if;
  return private.likes_of(p_recipe, me);
end;
$$;

create function public.like_recipe(p_recipe uuid, p_on boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  if not private.can_browse(p_recipe) then
    raise exception 'no_recipe';
  end if;
  if exists (
    select 1 from public.recipes r
    where r.id = p_recipe and r.owner_id = me
  ) then
    raise exception 'own_recipe';
  end if;
  if p_on then
    insert into public.recipe_likes (recipe_id, profile_id)
    values (p_recipe, me)
    on conflict do nothing;
  else
    delete from public.recipe_likes
    where recipe_id = p_recipe and profile_id = me;
  end if;
  return private.likes_of(p_recipe, me);
end;
$$;

-- ---------------------------------------------------------------------
-- RPCs: people
-- ---------------------------------------------------------------------

create function private.new_code(me uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  -- 32 letters and digits without 0 O 1 I: a byte mod 32 is unbiased.
  alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  made text;
  bytes bytea;
begin
  loop
    bytes := extensions.gen_random_bytes(8);
    made := '';
    for i in 0..7 loop
      made := made || substr(alphabet, get_byte(bytes, i) % 32 + 1, 1);
    end loop;
    exit when not exists (
      select 1 from public.friend_codes c where c.code = made
    );
  end loop;
  insert into public.friend_codes (profile_id, code)
  values (me, made)
  on conflict (profile_id) do update set code = excluded.code;
  return made;
end;
$$;

-- Everything the Friends panel shows: your code (made the first time),
-- whether your account is private, and everyone you're friends with or
-- have a request with.
create function public.my_friends()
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

-- The old code stops working; friends stay friends.
create function public.new_friend_code()
returns text
language sql
security definer
set search_path = ''
as $$
  select private.new_code(private.me_or_fail())
$$;

-- By name, private accounts too: they can be asked. Never an email.
create function public.search_people(p_query text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  pattern text := private.like_pattern(p_query);
begin
  if char_length(btrim(p_query)) < 2 then
    return '[]'::jsonb;
  end if;
  return (
    with found as (
      select p.id, p.display_name
      from public.profiles p
      where p.id <> me and p.deleted_at is null
        and p.display_name ilike pattern
      order by lower(p.display_name), p.id
      limit 30
    )
    select coalesce(
      jsonb_agg(
        private.person_card(f.id, me) order by lower(f.display_name), f.id
      ),
      '[]'::jsonb
    )
    from found f
  );
end;
$$;

-- Giving someone the code is one yes, typing it the other: friends at
-- once (D-301), also when either had asked before.
create function public.add_friend_by_code(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  other uuid;
begin
  select c.profile_id into other
  from public.friend_codes c
  join public.profiles p on p.id = c.profile_id and p.deleted_at is null
  where c.code = upper(regexp_replace(p_code, '[^A-Za-z0-9]', '', 'g'));
  if other is null then
    raise exception 'no_friend_code';
  end if;
  if other = me then
    raise exception 'own_code';
  end if;
  insert into public.friend_links as f (from_id, to_id, accepted_at)
  values (me, other, now())
  on conflict (least(from_id, to_id), greatest(from_id, to_id)) do update
    set accepted_at = coalesce(f.accepted_at, now());
  return private.person_card(other, me);
end;
$$;

-- Asks `p_profile` to be friends; if they had asked you, that's a yes.
create function public.request_friend(p_profile uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  if p_profile = me or not exists (
    select 1 from public.profiles p
    where p.id = p_profile and p.deleted_at is null
  ) then
    raise exception 'no_person';
  end if;
  insert into public.friend_links as f (from_id, to_id)
  values (me, p_profile)
  on conflict (least(from_id, to_id), greatest(from_id, to_id)) do update
    set accepted_at = now()
    where f.accepted_at is null and f.to_id = me;
  return private.person_card(p_profile, me);
end;
$$;

-- Yes to their request. Gone meanwhile (they took it back): 'none' in
-- the card says so.
create function public.accept_friend(p_profile uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  update public.friend_links
    set accepted_at = now()
    where from_id = p_profile and to_id = me and accepted_at is null;
  return private.person_card(p_profile, me);
end;
$$;

-- Not friends (any more): unfriend, decline, or take a request back.
create function public.remove_friend(p_profile uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  delete from public.friend_links f
  where least(f.from_id, f.to_id) = least(me, p_profile)
    and greatest(f.from_id, f.to_id) = greatest(me, p_profile);
  return private.person_card(p_profile, me);
end;
$$;

create function public.set_account_private(p_private boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.profiles
    set is_private = p_private, updated_at = now()
    where id = private.me_or_fail();
end;
$$;

-- ---------------------------------------------------------------------
-- Photos: seen with the recipe they belong to. Before, any account could
-- read (and list) every photo in the bucket.
-- ---------------------------------------------------------------------

drop policy "Photos: signed-in accounts read" on storage.objects;
create policy "Photos: yours, or in a recipe you may see, read"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'photos'
    and (
      (storage.foldername(name))[1] = (select auth.uid()::text)
      or private.can_see_photo(name)
    )
  );

-- ---------------------------------------------------------------------
-- Who may call what
-- ---------------------------------------------------------------------

revoke all on function
  private.me_or_fail(),
  private.are_friends(uuid, uuid),
  private.friend_status(uuid, uuid),
  private.can_browse(uuid),
  private.can_see_photo(text),
  private.recipe_card(uuid, uuid),
  private.person_card(uuid, uuid),
  private.like_pattern(text),
  private.likes_of(uuid, uuid),
  private.new_code(uuid),
  public.browse_recipes(boolean, integer),
  public.search_recipes(text, integer),
  public.person_page(uuid),
  public.open_recipe(uuid),
  public.recipe_likes_of(uuid),
  public.like_recipe(uuid, boolean),
  public.my_friends(),
  public.new_friend_code(),
  public.search_people(text),
  public.add_friend_by_code(text),
  public.request_friend(uuid),
  public.accept_friend(uuid),
  public.remove_friend(uuid),
  public.set_account_private(boolean)
  from public, anon, authenticated;
-- The photos' policy runs as the caller, so it needs that one helper.
grant execute on function
  private.can_see_photo(text),
  public.browse_recipes(boolean, integer),
  public.search_recipes(text, integer),
  public.person_page(uuid),
  public.open_recipe(uuid),
  public.recipe_likes_of(uuid),
  public.like_recipe(uuid, boolean),
  public.my_friends(),
  public.new_friend_code(),
  public.search_people(text),
  public.add_friend_by_code(text),
  public.request_friend(uuid),
  public.accept_friend(uuid),
  public.remove_friend(uuid),
  public.set_account_private(boolean)
  to authenticated;
