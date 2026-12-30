-- 5e part B (docs/PLAN_5e.md): "I made this" posts, their likes and
-- comments, and people you may know.
--
-- Posts are for the author's friends only (D-312), whatever the recipe's
-- own setting is. As in 5d and part A, the tables are reached only through
-- the RPCs here. The comment functions made again answer builds from
-- before this just as they did.

-- ---------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------

create table public.posts (
  -- Made by the phone, so sending one again after a lost answer doesn't
  -- post it twice.
  id uuid primary key,
  author_id uuid not null references public.profiles (id) on delete cascade,
  -- What was made: the author's own recipe, or the one theirs is a copy
  -- of. Null when the server doesn't have it; the name is there anyway.
  recipe_id uuid references public.recipes (id) on delete set null,
  recipe_title text not null
    check (char_length(recipe_title) between 1 and 200),
  -- The app's rule too: `maxCommentLength` in lib/domain/sharing/social.dart.
  body text check (char_length(body) between 1 and 1000),
  -- In the `photos` bucket, in the author's folder.
  photo text,
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index posts_author on public.posts (author_id, created_at desc);
create index posts_recipe on public.posts (recipe_id)
  where recipe_id is not null;
create index posts_photo on public.posts (photo) where photo is not null;

create table public.post_likes (
  post_id uuid not null references public.posts (id) on delete cascade,
  profile_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, profile_id)
);
create index post_likes_profile on public.post_likes (profile_id);

-- A comment is on a recipe or on a post, never both.
alter table public.social_comments
  alter column recipe_id drop not null,
  add column post_id uuid references public.posts (id) on delete cascade,
  add constraint social_comments_one_place
    check (num_nonnulls(recipe_id, post_id) = 1);
create index social_comments_post
  on public.social_comments (post_id, created_at)
  where deleted_at is null and post_id is not null;

alter table public.posts enable row level security;
alter table public.post_likes enable row level security;
revoke all on public.posts, public.post_likes from anon, authenticated;

-- ---------------------------------------------------------------------
-- Who sees a post: its author and their friends
-- ---------------------------------------------------------------------

create function private.can_see_post(post uuid, me uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.posts t
    join public.profiles o on o.id = t.author_id and o.deleted_at is null
    where t.id = post and t.deleted_at is null and me is not null
      and (t.author_id = me or private.are_friends(t.author_id, me))
  )
$$;

-- Where a comment is, or would be: something `me` may see.
create function private.can_see_place(recipe uuid, post uuid, me uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when num_nonnulls(recipe, post) <> 1 then false
    when recipe is not null then private.can_browse(recipe)
    else private.can_see_post(post, me)
  end
$$;

-- As before, and a post's photo for whoever sees the post.
create or replace function private.can_see_photo(path text)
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
  ) or exists (
    select 1
    from public.posts t
    join public.profiles o on o.id = t.author_id
    where t.photo = path
      and split_part(path, '/', 1) = o.user_id::text
      and private.can_see_post(t.id, private.my_profile_id())
  )
$$;

-- ---------------------------------------------------------------------
-- A post as the phone shows it
-- ---------------------------------------------------------------------

-- As `likes_of`: how many, whether one is yours, and up to three friends.
create function private.post_likes_of(post uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'likes', count(*),
    'liked', coalesce(bool_or(l.profile_id = me), false),
    'liked_by', (
      select coalesce(
        jsonb_agg(
          jsonb_build_object('id', f.id, 'name', f.display_name)
          order by f.created_at desc, f.id
        ),
        '[]'::jsonb
      )
      from (
        select p.id, p.display_name, k.created_at
        from public.post_likes k
        join public.profiles p on p.id = k.profile_id and p.deleted_at is null
        where k.post_id = post and k.profile_id <> me
          and private.are_friends(k.profile_id, me)
        order by k.created_at desc, p.id
        limit 3
      ) f
    )
  )
  from public.post_likes l
  where l.post_id = post
$$;

-- `recipe` is null when `me` can't open it: they get its name alone.
create function private.post_card(post uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', t.id,
    'author_id', t.author_id,
    'author_name', o.display_name,
    'mine', t.author_id = me,
    'recipe_title', t.recipe_title,
    -- Your own Only me recipe too: your phone can open it.
    'recipe_id', case when private.can_browse(t.recipe_id)
      or t.author_id = me then t.recipe_id end,
    'recipe', case when private.can_browse(t.recipe_id)
      then private.recipe_card(t.recipe_id, me) end,
    'text', t.body,
    'photo', t.photo,
    'created_at', t.created_at,
    'comments', (
      select count(*) from public.social_comments c
      where c.post_id = t.id and c.deleted_at is null
    )
  ) || private.post_likes_of(t.id, me)
  from public.posts t
  join public.profiles o on o.id = t.author_id
  where t.id = post
$$;

-- ---------------------------------------------------------------------
-- RPCs: posts. Errors: no_profile, no_post, bad_post, own_post.
-- ---------------------------------------------------------------------

-- Yours and your friends', the latest 60, newest first.
create function public.friend_posts()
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
      jsonb_agg(private.post_card(s.id, me) order by s.created_at desc, s.id),
      '[]'::jsonb
    )
    from (
      select t.id, t.created_at from public.posts t
      where private.can_see_post(t.id, me)
      order by t.created_at desc, t.id
      limit 60
    ) s
  );
end;
$$;

create function public.open_post(p_post uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  if not private.can_see_post(p_post, me) then
    raise exception 'no_post';
  end if;
  return private.post_card(p_post, me);
end;
$$;

-- `p_original`: the recipe yours is a copy of; the post is about that one
-- while you can open it. Either may be one the server doesn't have.
create function public.add_post(
  p_id uuid,
  p_title text,
  p_recipe uuid default null,
  p_original uuid default null,
  p_text text default null,
  p_photo text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  named constant text := btrim(coalesce(p_title, ''), E' \t\r\n');
  typed constant text := nullif(btrim(coalesce(p_text, ''), E' \t\r\n'), '');
  about uuid;
begin
  if char_length(named) not between 1 and 200
    or char_length(typed) > 1000
    -- Your own folder, and a name the app makes: never someone else's
    -- photo, which a post would show to your friends.
    or p_photo !~ ('^' || auth.uid()::text || '/[0-9a-f-]{36}\.(jpg|jpeg|png|webp|gif)$')
  then
    raise exception 'bad_post';
  end if;
  if private.can_browse(p_original) then
    about := p_original;
  else
    select r.id into about from public.recipes r
    where r.id = p_recipe
      and (r.owner_id = me or private.can_browse(r.id));
  end if;
  insert into public.posts (id, author_id, recipe_id, recipe_title, body, photo)
  values (p_id, me, about, named, typed, p_photo)
  -- Sent before, the answer lost: as it is now.
  on conflict (id) do update
    set recipe_id = excluded.recipe_id, recipe_title = excluded.recipe_title,
      body = excluded.body, photo = excluded.photo
    where posts.author_id = me and posts.deleted_at is null;
  -- Removed since, or an id that isn't yours.
  if not exists (
    select 1 from public.posts t
    where t.id = p_id and t.author_id = me and t.deleted_at is null
  ) then
    raise exception 'no_post';
  end if;
  return private.post_card(p_id, me);
end;
$$;

create function public.remove_post(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  update public.posts set deleted_at = now()
    where id = p_id and author_id = me and deleted_at is null;
  if not found then
    raise exception 'no_post';
  end if;
end;
$$;

-- Undo.
create function public.restore_post(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  update public.posts set deleted_at = null
    where id = p_id and author_id = me and deleted_at is not null;
  if not found then
    raise exception 'no_post';
  end if;
end;
$$;

-- Posts of yours taken away over an hour ago, long past Undo: the phone
-- deletes their photos (SQL can't reach the bucket's files), then says so
-- with `forget_posts`.
create function public.removed_posts()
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
      jsonb_agg(jsonb_build_object('id', t.id, 'photo', t.photo)),
      '[]'::jsonb
    )
    from public.posts t
    where t.author_id = me and t.deleted_at < now() - interval '1 hour'
  );
end;
$$;

create function public.forget_posts(p_ids uuid[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  delete from public.posts
    where id = any (p_ids) and author_id = me
      and deleted_at < now() - interval '1 hour';
end;
$$;

create function public.like_post(p_post uuid, p_on boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  if not private.can_see_post(p_post, me) then
    raise exception 'no_post';
  end if;
  if exists (
    select 1 from public.posts t where t.id = p_post and t.author_id = me
  ) then
    raise exception 'own_post';
  end if;
  if p_on then
    insert into public.post_likes (post_id, profile_id)
    values (p_post, me)
    on conflict do nothing;
  else
    delete from public.post_likes
    where post_id = p_post and profile_id = me;
  end if;
  return private.post_likes_of(p_post, me);
end;
$$;

-- ---------------------------------------------------------------------
-- Comments, on a recipe or a post
-- ---------------------------------------------------------------------

create or replace function private.comment_card(comment uuid, me uuid)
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
    -- One of the two owners is always null.
    'can_delete',
      coalesce(me in (c.author_id, r.owner_id, t.author_id), false)
  )
  from public.social_comments c
  join public.profiles p on p.id = c.author_id
  left join public.recipes r on r.id = c.recipe_id
  left join public.posts t on t.id = c.post_id
  where c.id = comment
$$;

-- One more parameter each, so they're new functions; a call without it
-- works as before.
drop function public.comments_of(uuid);
create function public.comments_of(
  p_recipe uuid default null,
  p_post uuid default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  if not private.can_see_place(p_recipe, p_post, me) then
    raise exception '%', case when p_post is null
      then 'no_recipe' else 'no_post' end;
  end if;
  return (
    select coalesce(
      jsonb_agg(private.comment_card(c.id, me) order by c.created_at, c.id),
      '[]'::jsonb
    )
    from (
      select s.id, s.created_at from public.social_comments s
      join public.profiles p on p.id = s.author_id and p.deleted_at is null
      where (s.recipe_id = p_recipe or s.post_id = p_post)
        and s.deleted_at is null
      order by s.created_at desc, s.id desc
      limit 200
    ) c
  );
end;
$$;

drop function public.add_comment(uuid, uuid, text);
create function public.add_comment(
  p_id uuid,
  p_recipe uuid default null,
  p_body text default null,
  p_post uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  typed constant text := btrim(coalesce(p_body, ''), E' \t\r\n');
begin
  if not private.can_see_place(p_recipe, p_post, me) then
    raise exception '%', case when p_post is null
      then 'no_recipe' else 'no_post' end;
  end if;
  if char_length(typed) not between 1 and 1000 then
    raise exception 'bad_comment';
  end if;
  insert into public.social_comments (id, recipe_id, post_id, author_id, body)
  values (p_id, p_recipe, p_post, me, typed)
  on conflict (id) do nothing;
  -- Sent before: yours, here, or it's an id that isn't yours to use.
  if not exists (
    select 1 from public.social_comments c
    where c.id = p_id and c.author_id = me
      and c.recipe_id is not distinct from p_recipe
      and c.post_id is not distinct from p_post
  ) then
    raise exception 'no_comment';
  end if;
  return private.comment_card(p_id, me);
end;
$$;

-- Your own, or any on a recipe or post of yours.
create or replace function public.remove_comment(p_id uuid)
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
    where c.id = p_id and c.deleted_at is null
      and (
        c.author_id = me
        or exists (
          select 1 from public.recipes r
          where r.id = c.recipe_id and r.owner_id = me
        )
        or exists (
          select 1 from public.posts t
          where t.id = c.post_id and t.author_id = me
        )
      );
  if not found then
    raise exception 'no_comment';
  end if;
  -- Earlier ones, long past Undo, go for good.
  delete from public.social_comments c
    where c.deleted_by = me and c.deleted_at < now() - interval '1 hour';
end;
$$;

-- ---------------------------------------------------------------------
-- The bell: posts too. An event about a post has `post`, not `recipe`.
-- ---------------------------------------------------------------------

-- A post in a line of the bell.
create function private.post_line(post uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', t.id, 'title', t.recipe_title, 'mine', t.author_id = me,
    'photo', t.photo
  )
  from public.posts t where t.id = post
$$;

alter function private.activity_of(uuid) rename to recipe_activity_of;
create function private.activity_of(me uuid)
returns table (at timestamptz, event jsonb)
language sql
stable
security definer
set search_path = ''
as $$
  select a.at, a.event from private.recipe_activity_of(me) a
  union all
  -- Comments on your posts, and after yours on a friend's.
  select c.created_at, jsonb_build_object(
    'kind', 'comment',
    'id', c.id,
    'person', jsonb_build_object('id', p.id, 'name', p.display_name),
    'post', private.post_line(t.id, me),
    'text', left(c.body, 200)
  )
  from public.social_comments c
  join public.profiles p on p.id = c.author_id and p.deleted_at is null
  join public.posts t on t.id = c.post_id
  where c.deleted_at is null and c.author_id <> me
    and c.created_at > now() - interval '60 days'
    and (
      t.author_id = me
      or exists (
        select 1 from public.social_comments before
        where before.post_id = c.post_id and before.author_id = me
          and before.deleted_at is null and before.created_at < c.created_at
      )
    )
    and private.can_see_post(t.id, me)
  union all
  -- Likes, one line a post.
  select max(l.created_at), jsonb_build_object(
    'kind', 'likes',
    'id', t.id,
    'post', private.post_line(t.id, me),
    'likes', private.post_likes_of(t.id, me)
  )
  from public.posts t
  join public.post_likes l on l.post_id = t.id
  where t.author_id = me and private.can_see_post(t.id, me)
  group by t.id
  having max(l.created_at) > now() - interval '60 days'
  union all
  -- A friend made a recipe of yours.
  select t.created_at, jsonb_build_object(
    'kind', 'made',
    'id', t.id,
    'person', jsonb_build_object('id', p.id, 'name', p.display_name),
    'post', private.post_line(t.id, me)
  )
  from public.recipes r
  join public.posts t on t.recipe_id = r.id and t.author_id <> me
  join public.profiles p on p.id = t.author_id
  where r.owner_id = me and private.can_browse(r.id)
    and t.created_at > now() - interval '60 days'
    and private.can_see_post(t.id, me)
$$;

-- ---------------------------------------------------------------------
-- People you may know: friends of your friends first, by how many you
-- share; then open accounts, by how many recipes they show. A private
-- account only with a friend in common. Never who the friends are.
-- ---------------------------------------------------------------------

create function public.people_you_may_know()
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
    with mine as (
      select case when f.from_id = me then f.to_id else f.from_id end as id
      from public.friend_links f
      where me in (f.from_id, f.to_id) and f.accepted_at is not null
    ), shared as (
      select o.id, count(*) as friends
      from mine m
      join public.friend_links f
        on m.id in (f.from_id, f.to_id) and f.accepted_at is not null
      cross join lateral (
        select case when f.from_id = m.id then f.to_id else f.from_id end as id
      ) o
      join public.profiles via on via.id = m.id and via.deleted_at is null
      group by o.id
    ), people as (
      select p.id, p.display_name, coalesce(s.friends, 0) as friends,
        (
          select count(*) from public.recipes r
          where r.owner_id = p.id and private.can_browse(r.id)
        ) as recipes
      from public.profiles p
      left join shared s on s.id = p.id
      where p.id <> me and p.deleted_at is null
        and (s.friends > 0 or not p.is_private)
        -- Friends already, or asked either way: they're on Friends.
        and not exists (
          select 1 from public.friend_links f
          where (f.from_id = me and f.to_id = p.id)
            or (f.to_id = me and f.from_id = p.id)
        )
      order by friends desc, recipes desc, lower(p.display_name), p.id
      limit 30
    )
    select coalesce(
      jsonb_agg(
        private.person_card(k.id, me) || jsonb_build_object(
          'friends_in_common', k.friends, 'recipes', k.recipes
        )
        order by k.friends desc, k.recipes desc, lower(k.display_name), k.id
      ),
      '[]'::jsonb
    )
    from people k
  );
end;
$$;

-- ---------------------------------------------------------------------
-- Who may call what (the functions made again keep their grants)
-- ---------------------------------------------------------------------

revoke all on function
  private.can_see_post(uuid, uuid),
  private.can_see_place(uuid, uuid, uuid),
  private.post_likes_of(uuid, uuid),
  private.post_card(uuid, uuid),
  private.post_line(uuid, uuid),
  private.activity_of(uuid),
  public.friend_posts(),
  public.open_post(uuid),
  public.add_post(uuid, text, uuid, uuid, text, text),
  public.remove_post(uuid),
  public.restore_post(uuid),
  public.removed_posts(),
  public.forget_posts(uuid[]),
  public.like_post(uuid, boolean),
  public.comments_of(uuid, uuid),
  public.add_comment(uuid, uuid, text, uuid),
  public.people_you_may_know()
  from public, anon, authenticated;
grant execute on function
  public.friend_posts(),
  public.open_post(uuid),
  public.add_post(uuid, text, uuid, uuid, text, text),
  public.remove_post(uuid),
  public.restore_post(uuid),
  public.removed_posts(),
  public.forget_posts(uuid[]),
  public.like_post(uuid, boolean),
  public.comments_of(uuid, uuid),
  public.add_comment(uuid, uuid, text, uuid),
  public.people_you_may_know()
  to authenticated;
