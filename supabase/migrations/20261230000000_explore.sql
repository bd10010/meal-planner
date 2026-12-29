-- 5e part A (docs/PLAN_5e.md): comments, views, friends' names on likes,
-- and the bell.
--
-- Only additions: the functions made again below keep every key they
-- answered with, so builds from before this keep working.
--
-- As in 5d, everything goes through RPCs and `private.can_browse`. The
-- read policies on `recipes` and `profiles` stay as they are: phones copy
-- every row those let them read.

-- ---------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------

-- Who opened a recipe, once per person, so a view is a person. Only the
-- number is ever told.
create table public.recipe_views (
  recipe_id uuid not null references public.recipes (id) on delete cascade,
  profile_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (recipe_id, profile_id)
);
create index recipe_views_profile on public.recipe_views (profile_id);

-- Comments other people can see. The phone's own `comments` table is
-- something else: private notes, never sent.
create table public.social_comments (
  -- Made by the phone, so sending one again after a lost answer doesn't
  -- say it twice.
  id uuid primary key,
  recipe_id uuid not null references public.recipes (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  -- The app's rule too: `maxCommentLength` in lib/domain/sharing/social.dart.
  body text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now(),
  -- Whoever took it away can put it back (Undo).
  deleted_at timestamptz,
  deleted_by uuid references public.profiles (id) on delete set null
);
create index social_comments_recipe
  on public.social_comments (recipe_id, created_at)
  where deleted_at is null;
create index social_comments_author on public.social_comments (author_id);
create index social_comments_deleted_by
  on public.social_comments (deleted_by) where deleted_by is not null;

-- Up to when someone has looked at their bell.
create table public.activity_seen (
  profile_id uuid primary key references public.profiles (id)
    on delete cascade,
  seen_at timestamptz not null
);

-- Reached only through the RPCs: row-level security on, no policies, no
-- grants.
alter table public.recipe_views enable row level security;
alter table public.social_comments enable row level security;
alter table public.activity_seen enable row level security;
revoke all on
  public.recipe_views, public.social_comments, public.activity_seen
  from anon, authenticated;

-- ---------------------------------------------------------------------
-- Likes: how many, whether one is yours, and which friends (D-310). Never
-- the name of someone who isn't your friend.
-- ---------------------------------------------------------------------

-- The latest three friends of `me` who like it.
create function private.friends_who_like(recipe uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    jsonb_agg(
      jsonb_build_object('id', f.id, 'name', f.display_name)
      order by f.created_at desc, f.id
    ),
    '[]'::jsonb
  )
  from (
    select p.id, p.display_name, l.created_at
    from public.recipe_likes l
    join public.profiles p on p.id = l.profile_id and p.deleted_at is null
    where l.recipe_id = recipe and l.profile_id <> me
      and private.are_friends(l.profile_id, me)
    order by l.created_at desc, p.id
    limit 3
  ) f
$$;

create or replace function private.likes_of(recipe uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'likes', count(*),
    'liked', coalesce(bool_or(l.profile_id = me), false),
    'liked_by', private.friends_who_like(recipe, me)
  )
  from public.recipe_likes l
  where l.recipe_id = recipe
$$;

-- ---------------------------------------------------------------------
-- A recipe as a tile: now with comments, views, this week's likes, and
-- what the phone needs to work out its cost as on the recipe's own page.
-- ---------------------------------------------------------------------

create or replace function private.recipe_card(recipe uuid, me uuid)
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
    'servings', r.data #> '{recipe,servings}',
    'cost_cents', r.data #> '{recipe,costPerServingCents}',
    'lines', (
      select coalesce(
        jsonb_agg(
          jsonb_strip_nulls(jsonb_build_object(
            'name', i.line -> 'name',
            'quantity', i.line -> 'quantity',
            'quantityMax', i.line -> 'quantityMax',
            'unit', i.line -> 'unit',
            'note', i.line -> 'note',
            'optional', i.line -> 'optional'
          )) order by i.at
        ),
        '[]'::jsonb
      )
      from jsonb_array_elements(
        jsonb_path_query_array(r.data, '$.recipe.ingredients[*]')
      ) with ordinality i(line, at)
    ),
    'created_at', r.created_at,
    'comments', (
      select count(*) from public.social_comments c
      where c.recipe_id = r.id and c.deleted_at is null
    ),
    'views',
      (select count(*) from public.recipe_views v where v.recipe_id = r.id),
    'week_likes', (
      select count(*) from public.recipe_likes l
      where l.recipe_id = r.id and l.created_at > now() - interval '7 days'
    )
  ) || private.likes_of(r.id, me)
  from public.recipes r
  join public.profiles o on o.id = r.owner_id
  where r.id = recipe
$$;

-- As before, and counts the view (yours of your own never). No longer
-- `stable`: it writes.
create or replace function public.open_recipe(p_recipe uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  if not private.can_browse(p_recipe) then
    raise exception 'no_recipe';
  end if;
  insert into public.recipe_views (recipe_id, profile_id)
  select r.id, me from public.recipes r
  where r.id = p_recipe and r.owner_id <> me
  on conflict do nothing;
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

-- The numbers under a recipe's page: likes, comments, views.
create function public.recipe_social(p_recipe uuid)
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
  return private.likes_of(p_recipe, me) || jsonb_build_object(
    'comments', (
      select count(*) from public.social_comments c
      where c.recipe_id = p_recipe and c.deleted_at is null
    ),
    'views',
      (select count(*) from public.recipe_views v where v.recipe_id = p_recipe)
  );
end;
$$;

-- ---------------------------------------------------------------------
-- Comments. Errors: no_profile, no_recipe, no_comment, bad_comment.
-- ---------------------------------------------------------------------

create function private.comment_card(comment uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', c.id,
    'author_id', c.author_id,
    'author_name', p.display_name,
    'body', c.body,
    'created_at', c.created_at,
    'mine', c.author_id = me,
    'can_delete', c.author_id = me or r.owner_id = me
  )
  from public.social_comments c
  join public.profiles p on p.id = c.author_id
  join public.recipes r on r.id = c.recipe_id
  where c.id = comment
$$;

-- The latest 200, oldest first.
create function public.comments_of(p_recipe uuid)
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
    select coalesce(
      jsonb_agg(private.comment_card(c.id, me) order by c.created_at, c.id),
      '[]'::jsonb
    )
    from (
      select s.id, s.created_at from public.social_comments s
      join public.profiles p on p.id = s.author_id and p.deleted_at is null
      where s.recipe_id = p_recipe and s.deleted_at is null
      order by s.created_at desc, s.id desc
      limit 200
    ) c
  );
end;
$$;

create function public.add_comment(p_id uuid, p_recipe uuid, p_body text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  typed constant text := btrim(coalesce(p_body, ''), E' \t\r\n');
begin
  if not private.can_browse(p_recipe) then
    raise exception 'no_recipe';
  end if;
  if char_length(typed) not between 1 and 1000 then
    raise exception 'bad_comment';
  end if;
  insert into public.social_comments (id, recipe_id, author_id, body)
  values (p_id, p_recipe, me, typed)
  on conflict (id) do nothing;
  -- Sent before: yours, here, or it's an id that isn't yours to use.
  if not exists (
    select 1 from public.social_comments c
    where c.id = p_id and c.author_id = me and c.recipe_id = p_recipe
  ) then
    raise exception 'no_comment';
  end if;
  return private.comment_card(p_id, me);
end;
$$;

-- Your own, or any on a recipe of yours.
create function public.remove_comment(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  update public.social_comments c
    set deleted_at = now(), deleted_by = me
    from public.recipes r
    where c.id = p_id and r.id = c.recipe_id and c.deleted_at is null
      and me in (c.author_id, r.owner_id);
  if not found then
    raise exception 'no_comment';
  end if;
end;
$$;

-- Undo, for whoever took it away: its writer can't bring back what the
-- recipe's owner removed.
create function public.restore_comment(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  update public.social_comments c
    set deleted_at = null, deleted_by = null
    where c.id = p_id and c.deleted_at is not null and c.deleted_by = me;
  if not found then
    raise exception 'no_comment';
  end if;
end;
$$;

-- ---------------------------------------------------------------------
-- The bell: worked out from what's there, so nothing has to be kept in
-- step, and a comment taken away is gone from it too.
-- ---------------------------------------------------------------------

create function private.activity_of(me uuid)
returns table (at timestamptz, event jsonb)
language sql
stable
security definer
set search_path = ''
as $$
  with mine as (
    select r.id, r.title, r.data #> '{recipe,coverPhoto}' as cover
    from public.recipes r
    where r.owner_id = me and private.can_browse(r.id)
  )
  -- Comments on your recipes, and after yours on someone else's.
  select c.created_at, jsonb_build_object(
    'kind', 'comment',
    'id', c.id,
    'person', jsonb_build_object('id', p.id, 'name', p.display_name),
    'recipe', jsonb_build_object(
      'id', r.id, 'title', r.title, 'mine', r.owner_id = me,
      'cover', r.data #> '{recipe,coverPhoto}'
    ),
    'text', left(c.body, 200)
  )
  from public.social_comments c
  join public.profiles p on p.id = c.author_id and p.deleted_at is null
  join public.recipes r on r.id = c.recipe_id
  where c.deleted_at is null and c.author_id <> me
    and c.created_at > now() - interval '60 days'
    and (
      r.owner_id = me
      or exists (
        select 1 from public.social_comments before
        where before.recipe_id = c.recipe_id and before.author_id = me
          and before.deleted_at is null and before.created_at < c.created_at
      )
    )
    and private.can_browse(r.id)
  union all
  -- Likes, one line a recipe.
  select max(l.created_at), jsonb_build_object(
    'kind', 'likes',
    'id', m.id,
    'recipe', jsonb_build_object(
      'id', m.id, 'title', m.title, 'mine', true, 'cover', m.cover
    ),
    'likes', private.likes_of(m.id, me)
  )
  from mine m
  join public.recipe_likes l on l.recipe_id = m.id
  group by m.id, m.title, m.cover
  having max(l.created_at) > now() - interval '60 days'
  union all
  -- Someone asks to be friends.
  select f.created_at, jsonb_build_object(
    'kind', 'request',
    'id', f.id,
    'person', jsonb_build_object('id', p.id, 'name', p.display_name)
  )
  from public.friend_links f
  join public.profiles p on p.id = f.from_id and p.deleted_at is null
  where f.to_id = me and f.accepted_at is null
  union all
  -- They said yes, or typed your code (accepted the moment it was made).
  select f.accepted_at, jsonb_build_object(
    'kind', 'friends',
    'id', f.id,
    'person', jsonb_build_object('id', p.id, 'name', p.display_name)
  )
  from public.friend_links f
  join public.profiles p
    on p.id = case when f.from_id = me then f.to_id else f.from_id end
    and p.deleted_at is null
  where f.accepted_at > now() - interval '60 days'
    and (
      (f.from_id = me and f.accepted_at > f.created_at)
      or (f.to_id = me and f.accepted_at = f.created_at)
    )
$$;

create function private.activity_seen_at(me uuid)
returns timestamptz
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select s.seen_at from public.activity_seen s where s.profile_id = me),
    '-infinity'::timestamptz
  )
$$;

-- The latest 60, newest first; `new`: not looked at yet.
create function public.my_activity()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  seen constant timestamptz := private.activity_seen_at(me);
begin
  return (
    select coalesce(
      jsonb_agg(
        a.event || jsonb_build_object('at', a.at, 'new', a.at > seen)
        order by a.at desc, a.event ->> 'id'
      ),
      '[]'::jsonb
    )
    from (
      select * from private.activity_of(me) x
      order by x.at desc, x.event ->> 'id'
      limit 60
    ) a
  );
end;
$$;

-- The number on the bell.
create function public.activity_count()
returns integer
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  seen constant timestamptz := private.activity_seen_at(me);
begin
  return (
    select count(*) from private.activity_of(me) x where x.at > seen
  );
end;
$$;

-- Looked at, up to the newest one shown: what came in meanwhile stays new.
create function public.mark_activity_seen(p_until timestamptz)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.activity_seen as s (profile_id, seen_at)
  values (private.me_or_fail(), least(p_until, now()))
  on conflict (profile_id) do update
    set seen_at = greatest(s.seen_at, excluded.seen_at);
end;
$$;

-- ---------------------------------------------------------------------
-- Who may call what (the functions made again keep their grants)
-- ---------------------------------------------------------------------

revoke all on function
  private.friends_who_like(uuid, uuid),
  private.comment_card(uuid, uuid),
  private.activity_of(uuid),
  private.activity_seen_at(uuid),
  public.recipe_social(uuid),
  public.comments_of(uuid),
  public.add_comment(uuid, uuid, text),
  public.remove_comment(uuid),
  public.restore_comment(uuid),
  public.my_activity(),
  public.activity_count(),
  public.mark_activity_seen(timestamptz)
  from public, anon, authenticated;
grant execute on function
  public.recipe_social(uuid),
  public.comments_of(uuid),
  public.add_comment(uuid, uuid, text),
  public.remove_comment(uuid),
  public.restore_comment(uuid),
  public.my_activity(),
  public.activity_count(),
  public.mark_activity_seen(timestamptz)
  to authenticated;
