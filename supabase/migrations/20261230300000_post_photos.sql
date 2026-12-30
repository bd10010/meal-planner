-- Several photos in an "I made this" post (D-360, docs/PLAN_5e.md).
--
-- `posts.photos` takes the place of `posts.photo`, in the order they're
-- shown. Builds from before this keep working: they send `p_photo`, and
-- read `photo`, which is the first one.

alter table public.posts
  add column photos text[] not null default '{}';
update public.posts set photos = array[photo] where photo is not null;
-- Its index goes with it.
alter table public.posts drop column photo;
create index posts_photos on public.posts using gin (photos);

-- As before, for any of a post's photos.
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
  )
$$;

create or replace function private.post_card(post uuid, me uuid)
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
    'photos', t.photos,
    -- The first, for builds from before this.
    'photo', t.photos[1],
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

create or replace function private.post_line(post uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', t.id, 'title', t.recipe_title, 'mine', t.author_id = me,
    'photo', t.photos[1]
  )
  from public.posts t where t.id = post
$$;

create or replace function public.removed_posts()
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
      jsonb_agg(jsonb_build_object(
        'id', t.id, 'photos', t.photos, 'photo', t.photos[1]
      )),
      '[]'::jsonb
    )
    from public.posts t
    where t.author_id = me and t.deleted_at < now() - interval '1 hour'
  );
end;
$$;

-- One more parameter, so it's a new function; a call without it works as
-- before. `p_photos` wins over `p_photo`.
drop function public.add_post(uuid, text, uuid, uuid, text, text);
create function public.add_post(
  p_id uuid,
  p_title text,
  p_recipe uuid default null,
  p_original uuid default null,
  p_text text default null,
  p_photo text default null,
  p_photos text[] default null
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
  sent constant text[] := coalesce(
    p_photos, array_remove(array[p_photo], null)
  );
  about uuid;
begin
  if char_length(named) not between 1 and 200
    or char_length(typed) > 1000
    -- The app's rule too: `maxPostPhotos` in lib/domain/sharing/social.dart.
    or cardinality(sent) > 10
    or array_ndims(sent) > 1
    -- Your own folder, and a name the app makes: never someone else's
    -- photo, which a post would show to your friends.
    or exists (
      select 1 from unnest(sent) as s(path)
      where s.path is null
        or s.path !~ ('^' || auth.uid()::text || '/[0-9a-f-]{36}\.(jpg|jpeg|png|webp|gif)$')
    )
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
  insert into public.posts (id, author_id, recipe_id, recipe_title, body, photos)
  values (p_id, me, about, named, typed, sent)
  -- Sent before, the answer lost: as it is now.
  on conflict (id) do update
    set recipe_id = excluded.recipe_id, recipe_title = excluded.recipe_title,
      body = excluded.body, photos = excluded.photos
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

revoke all on function
  public.add_post(uuid, text, uuid, uuid, text, text, text[])
  from public, anon, authenticated;
grant execute on function
  public.add_post(uuid, text, uuid, uuid, text, text, text[])
  to authenticated;
