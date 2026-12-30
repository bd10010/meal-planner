-- Photos in board posts (5f part B, D-370, docs/PLAN_5f.md).
--
-- Builds from before this keep working: they don't send `p_photos`, which
-- means none for a new post, and "leave them" when one is edited.

alter table public.board_posts
  add column photos text[] not null default '{}';
create index board_posts_photos on public.board_posts using gin (photos);

-- As in 20261230300000_post_photos.sql, and a board post's photos for
-- everyone with an account, for as long as the post and its board are up.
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
    where t.photos @> array[path]
      and split_part(path, '/', 1) = o.user_id::text
      and private.can_see_post(t.id, private.my_profile_id())
  ) or exists (
    select 1
    from public.board_posts p
    join public.boards b on b.id = p.board_id and b.deleted_at is null
    join public.profiles o on o.id = p.author_id
    where p.photos @> array[path]
      and p.deleted_at is null
      and split_part(path, '/', 1) = o.user_id::text
      and private.my_profile_id() is not null
  )
$$;

-- As before, and its photos. The list gets them too: it shows the first.
create or replace function private.board_post_card(
  post uuid, me uuid, whole boolean
)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', p.id,
    'board_id', p.board_id,
    'board_name', b.name,
    'author', private.board_author(p.author_id),
    'title', p.title,
    'body', case when whole then p.body else left(p.body, 280) end,
    'photos', p.photos,
    'recipe', private.board_recipe(p.recipe_id, me),
    'created_at', p.created_at,
    'edited', p.edited_at is not null,
    'replies', (
      select count(*) from public.board_replies r
      where r.post_id = p.id and r.deleted_at is null
    ),
    'mine', coalesce(p.author_id = me, false),
    'can_remove',
      coalesce(p.author_id = me, false) or private.keeps_board(b.id, me)
  )
  || private.board_votes_of(p.id, null, me)
  -- For editing: which recipe it was, also when it's hidden now.
  || case when p.author_id = me
    then jsonb_build_object('recipe_id', p.recipe_id) else '{}'::jsonb end
  from public.board_posts p
  join public.boards b on b.id = p.board_id
  where p.id = post
$$;

-- Fails unless a board post may have these: a few, each in the caller's
-- own folder under a name the app makes. Never someone else's photo, which
-- the post would show to everyone.
create function private.check_board_photos(photos text[])
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  -- The app's rule too: `maxBoardPhotos` in lib/domain/boards/boards.dart.
  if cardinality(photos) > 4
    or array_ndims(photos) > 1
    or exists (
      select 1 from unnest(photos) as s(path)
      where s.path is null
        or s.path !~ ('^' || auth.uid()::text || '/[0-9a-f-]{36}\.(jpg|jpeg|png|webp|gif)$')
    )
  then
    raise exception 'bad_post';
  end if;
end;
$$;

-- One more parameter makes a new function; a call without it still fits.
drop function public.add_board_post(uuid, uuid, text, text, uuid);
create function public.add_board_post(
  p_id uuid,
  p_board uuid,
  p_title text,
  p_body text default '',
  p_recipe uuid default null,
  p_photos text[] default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  new_title constant text := private.one_line(p_title);
  new_body constant text := private.trimmed(p_body);
begin
  if not exists (
    select 1 from public.boards b
    where b.id = p_board and b.deleted_at is null
  ) then
    raise exception 'no_board';
  end if;
  if char_length(new_title) not between 1 and 200
    or char_length(new_body) > 5000 then
    raise exception 'bad_post';
  end if;
  perform private.check_board_photos(p_photos);
  insert into public.board_posts
    (id, board_id, author_id, title, body, recipe_id, photos)
  values (p_id, p_board, me, new_title, new_body, p_recipe,
    coalesce(p_photos, '{}'))
  on conflict (id) do nothing;
  if not exists (
    select 1 from private.live_post(p_id) p where p.author_id = me
  ) then
    raise exception 'bad_post';
  end if;
  return private.board_post_card(p_id, me, true);
end;
$$;

drop function public.edit_board_post(uuid, text, text, uuid);
create function public.edit_board_post(
  p_id uuid,
  p_title text,
  p_body text,
  p_recipe uuid,
  -- Null, from a build that doesn't know them: as they are.
  p_photos text[] default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  new_title constant text := private.one_line(p_title);
  new_body constant text := private.trimmed(p_body);
  writer uuid;
begin
  select p.author_id into writer from private.live_post(p_id) p;
  if not found then
    raise exception 'no_post';
  end if;
  if writer is distinct from me then
    raise exception 'not_yours';
  end if;
  if char_length(new_title) not between 1 and 200
    or char_length(new_body) > 5000 then
    raise exception 'bad_post';
  end if;
  perform private.check_board_photos(p_photos);
  update public.board_posts p
    set title = new_title, body = new_body, recipe_id = p_recipe,
      photos = coalesce(p_photos, p.photos), edited_at = now()
    where p.id = p_id
      and (p.title, p.body, p.recipe_id, p.photos)
        is distinct from
        (new_title, new_body, p_recipe, coalesce(p_photos, p.photos));
  return private.board_post_card(p_id, me, true);
end;
$$;

-- SQL can't take files out of the bucket, so the writer's phone does, a
-- day after the post or its board went (Undo is long past). First these,
-- then it deletes the files, then `forget_board_photos`.
create function public.removed_board_photos()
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
      jsonb_agg(jsonb_build_object('id', p.id, 'photos', p.photos)),
      '[]'::jsonb
    )
    from public.board_posts p
    join public.boards b on b.id = p.board_id
    where p.author_id = me and p.photos <> '{}'
      and (p.deleted_at < now() - interval '1 day'
        or b.deleted_at < now() - interval '1 day')
  );
end;
$$;

create function public.forget_board_photos(p_ids uuid[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  update public.board_posts p set photos = '{}'
  from public.boards b
  where b.id = p.board_id
    and p.id = any(p_ids) and p.author_id = me
    and (p.deleted_at < now() - interval '1 day'
      or b.deleted_at < now() - interval '1 day');
end;
$$;

revoke all on function
  private.check_board_photos(text[]),
  public.add_board_post(uuid, uuid, text, text, uuid, text[]),
  public.edit_board_post(uuid, text, text, uuid, text[]),
  public.removed_board_photos(),
  public.forget_board_photos(uuid[])
  from public, anon, authenticated;
grant execute on function
  public.add_board_post(uuid, uuid, text, text, uuid, text[]),
  public.edit_board_post(uuid, text, text, uuid, text[]),
  public.removed_board_photos(),
  public.forget_board_photos(uuid[])
  to authenticated;
