-- 5f (D-320, D-322, docs/PLAN_5f.md): discussion boards. Everyone who is
-- signed in reads every post; people make their own boards.
--
-- Only additions. As with 5d, everything goes through the RPCs below: no
-- table here is read or written directly, and none is synced.

-- ---------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------

-- May take down anything on any board. Rows are added by hand.
create table public.app_admins (
  profile_id uuid primary key references public.profiles (id)
    on delete cascade
);

create table public.boards (
  id uuid primary key,
  name text not null check (char_length(name) between 2 and 30),
  -- "Air Fryer" and "airfryer" are the same name.
  name_key text not null generated always as (
    lower(regexp_replace(name, '\s', '', 'g'))
  ) stored,
  about text not null default '' check (char_length(about) <= 200),
  -- Null: one that came with the app, or its maker's account is gone.
  maker_id uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  deleted_at timestamptz,
  deleted_by uuid references public.profiles (id) on delete set null
);
create unique index boards_name on public.boards (name_key)
  where deleted_at is null;
create index boards_maker on public.boards (maker_id);
create index boards_deleted_by on public.boards (deleted_by);

create table public.board_posts (
  -- Made on the phone, so sending it again can't post it twice.
  id uuid primary key,
  board_id uuid not null references public.boards (id) on delete cascade,
  author_id uuid references public.profiles (id) on delete set null,
  title text not null check (char_length(title) between 1 and 200),
  body text not null default '' check (char_length(body) <= 5000),
  -- No foreign key: the recipe may not have gone up yet. Who sees it is
  -- decided when it's shown (private.can_browse).
  recipe_id uuid,
  created_at timestamptz not null default now(),
  edited_at timestamptz,
  deleted_at timestamptz,
  deleted_by uuid references public.profiles (id) on delete set null
);
create index board_posts_board on public.board_posts (board_id, created_at);
create index board_posts_author on public.board_posts (author_id);
create index board_posts_deleted_by on public.board_posts (deleted_by);

create table public.board_replies (
  id uuid primary key,
  post_id uuid not null references public.board_posts (id) on delete cascade,
  -- The reply it answers; null: it answers the post.
  parent_id uuid references public.board_replies (id) on delete cascade,
  author_id uuid references public.profiles (id) on delete set null,
  body text not null check (char_length(body) between 1 and 5000),
  created_at timestamptz not null default now(),
  edited_at timestamptz,
  deleted_at timestamptz,
  deleted_by uuid references public.profiles (id) on delete set null
);
create index board_replies_post on public.board_replies (post_id, created_at);
create index board_replies_parent on public.board_replies (parent_id);
create index board_replies_author on public.board_replies (author_id);
create index board_replies_deleted_by on public.board_replies (deleted_by);

-- One vote a person on each post or reply.
create table public.board_votes (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles (id) on delete cascade,
  post_id uuid references public.board_posts (id) on delete cascade,
  reply_id uuid references public.board_replies (id) on delete cascade,
  value smallint not null check (value in (-1, 1)),
  check (num_nonnulls(post_id, reply_id) = 1),
  unique (post_id, profile_id),
  unique (reply_id, profile_id)
);
create index board_votes_profile on public.board_votes (profile_id);

-- Boards someone doesn't want among "All".
create table public.board_hides (
  profile_id uuid not null references public.profiles (id) on delete cascade,
  board_id uuid not null references public.boards (id) on delete cascade,
  primary key (profile_id, board_id)
);
create index board_hides_board on public.board_hides (board_id);

alter table public.app_admins enable row level security;
alter table public.boards enable row level security;
alter table public.board_posts enable row level security;
alter table public.board_replies enable row level security;
alter table public.board_votes enable row level security;
alter table public.board_hides enable row level security;
revoke all on public.app_admins, public.boards, public.board_posts,
  public.board_replies, public.board_votes, public.board_hides
  from anon, authenticated;

insert into public.boards (id, name, about, created_at) values
  ('5f000000-0000-4000-8000-000000000001', 'Questions',
   'Ask anything about cooking', now() - interval '1 second'),
  ('5f000000-0000-4000-8000-000000000002', 'General',
   'Everything else about food', now());

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------

-- Whether `me` looks after `board`: its maker, or an admin.
create function private.keeps_board(board uuid, me uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.app_admins a where a.profile_id = me)
    or exists (
      select 1 from public.boards b where b.id = board and b.maker_id = me
    )
$$;

-- The author of a live post (its board live too), or no row.
create function private.live_post(post uuid)
returns table (author_id uuid, board_id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  select p.author_id, p.board_id
  from public.board_posts p
  join public.boards b on b.id = p.board_id and b.deleted_at is null
  where p.id = post and p.deleted_at is null
$$;

create function private.live_reply(reply uuid)
returns table (author_id uuid, board_id uuid, post_id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  select r.author_id, p.board_id, r.post_id
  from public.board_replies r
  cross join lateral private.live_post(r.post_id) p
  where r.id = reply and r.deleted_at is null
$$;

-- Ups minus downs, and the caller's own vote (1, -1 or 0).
create function private.board_votes_of(post uuid, reply uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'score', coalesce(sum(v.value), 0),
    'my_vote', coalesce(sum(v.value) filter (where v.profile_id = me), 0)
  )
  from public.board_votes v
  where v.post_id = post or v.reply_id = reply
$$;

-- An author, without who they are to you; null when the account is gone.
create function private.board_author(person uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', p.id, 'name', p.display_name, 'username', u.username
  )
  from public.profiles p
  left join public.usernames u on u.profile_id = p.id
  where p.id = person and p.deleted_at is null
$$;

create function private.board_card(board uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', b.id,
    'name', b.name,
    'about', b.about,
    'posts', (
      select count(*) from public.board_posts p
      where p.board_id = b.id and p.deleted_at is null
    ),
    'keeper', private.keeps_board(b.id, me),
    'hidden', exists (
      select 1 from public.board_hides h
      where h.board_id = b.id and h.profile_id = me
    )
  )
  from public.boards b
  where b.id = board
$$;

-- What of a post's recipe `me` may see: a tile, or only that there is
-- one. Never its name, or whose it is, to someone who can't open it.
create function private.board_recipe(recipe uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when recipe is null then null
    when private.can_browse(recipe) then private.recipe_card(recipe, me)
    else jsonb_build_object('hidden', true)
  end
$$;

-- `whole`: all of the text, else its start, for the list.
create function private.board_post_card(post uuid, me uuid, whole boolean)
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

-- A deleted one says nothing but where it was.
create function private.board_reply_card(reply uuid, me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case when r.deleted_at is not null then jsonb_build_object(
    'id', r.id,
    'parent_id', r.parent_id,
    'created_at', r.created_at,
    'deleted', true
  ) else jsonb_build_object(
    'id', r.id,
    'parent_id', r.parent_id,
    'author', private.board_author(r.author_id),
    'body', r.body,
    'created_at', r.created_at,
    'edited', r.edited_at is not null,
    'mine', coalesce(r.author_id = me, false),
    'can_remove', coalesce(r.author_id = me, false)
      or private.keeps_board(p.board_id, me)
  ) || private.board_votes_of(null, r.id, me) end
  from public.board_replies r
  join public.board_posts p on p.id = r.post_id
  where r.id = reply
$$;

-- "  Air   fryer " -> "Air fryer".
create function private.one_line(typed text)
returns text
language sql
immutable
set search_path = ''
as $$
  select btrim(regexp_replace(coalesce(typed, ''), '\s+', ' ', 'g'))
$$;

-- Text as it's kept: no spaces or empty lines around it.
create function private.trimmed(typed text)
returns text
language sql
immutable
set search_path = ''
as $$
  select btrim(coalesce(typed, ''), E' \t\r\n')
$$;

-- ---------------------------------------------------------------------
-- RPCs: boards. Errors are a bare key: no_profile, no_board, bad_board,
-- board_taken, no_post, bad_post, no_reply, bad_reply, bad_vote,
-- own_vote, not_yours.
-- ---------------------------------------------------------------------

-- Every board, the app's own first, then by their latest post.
create function public.board_list()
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
      jsonb_agg(
        private.board_card(b.id, me)
        order by b.id::text not like '5f000000-0000-4000-8000-%',
          case when b.id::text like '5f000000-0000-4000-8000-%'
            then b.id::text end,
          greatest(b.created_at, (
            select max(p.created_at) from public.board_posts p
            where p.board_id = b.id and p.deleted_at is null
          )) desc,
          b.id
      ),
      '[]'::jsonb
    )
    from public.boards b
    where b.deleted_at is null
  );
end;
$$;

create function public.create_board(p_id uuid, p_name text, p_about text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  new_name constant text := private.one_line(p_name);
  new_about constant text := private.one_line(p_about);
begin
  if char_length(new_name) not between 2 and 30
    or char_length(new_about) > 200 then
    raise exception 'bad_board';
  end if;
  insert into public.boards (id, name, about, maker_id)
  values (p_id, new_name, new_about, me)
  on conflict (id) do nothing;
  if not exists (
    select 1 from public.boards b
    where b.id = p_id and b.maker_id = me and b.deleted_at is null
  ) then
    raise exception 'bad_board';
  end if;
  return private.board_card(p_id, me);
exception when unique_violation then
  raise exception 'board_taken';
end;
$$;

create function public.update_board(p_id uuid, p_name text, p_about text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  new_name constant text := private.one_line(p_name);
  new_about constant text := private.one_line(p_about);
begin
  if not exists (
    select 1 from public.boards b where b.id = p_id and b.deleted_at is null
  ) then
    raise exception 'no_board';
  end if;
  if not private.keeps_board(p_id, me) then
    raise exception 'not_yours';
  end if;
  if char_length(new_name) not between 2 and 30
    or char_length(new_about) > 200 then
    raise exception 'bad_board';
  end if;
  update public.boards set name = new_name, about = new_about
    where id = p_id;
  return private.board_card(p_id, me);
exception when unique_violation then
  raise exception 'board_taken';
end;
$$;

-- Its posts go with it, and come back with it.
create function public.delete_board(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  if not exists (
    select 1 from public.boards b where b.id = p_id and b.deleted_at is null
  ) then
    raise exception 'no_board';
  end if;
  if not private.keeps_board(p_id, me) then
    raise exception 'not_yours';
  end if;
  update public.boards set deleted_at = now(), deleted_by = me
    where id = p_id;
end;
$$;

-- Undo, for whoever deleted it.
create function public.restore_board(p_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  update public.boards set deleted_at = null, deleted_by = null
    where id = p_id and deleted_by = me;
  if not found then
    raise exception 'no_board';
  end if;
  return private.board_card(p_id, me);
exception when unique_violation then
  raise exception 'board_taken';
end;
$$;

create function public.hide_board(p_board uuid, p_on boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  if not exists (select 1 from public.boards b where b.id = p_board) then
    raise exception 'no_board';
  end if;
  if p_on then
    insert into public.board_hides (profile_id, board_id)
    values (me, p_board)
    on conflict do nothing;
  else
    delete from public.board_hides
    where profile_id = me and board_id = p_board;
  end if;
end;
$$;

-- ---------------------------------------------------------------------
-- RPCs: reading
-- ---------------------------------------------------------------------

-- 30 posts from `p_offset` on: of one board, or of all but the hidden
-- ones. `p_sort`: active (latest post or reply), new, top. `p_query`:
-- words in the title, the text or a reply.
create function public.board_feed(
  p_board uuid default null,
  p_sort text default 'active',
  p_query text default '',
  p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  page_size constant integer := 30;
  skipped constant integer := greatest(coalesce(p_offset, 0), 0);
  searching constant boolean := private.trimmed(p_query) <> '';
  pattern constant text := private.like_pattern(coalesce(p_query, ''));
begin
  if p_board is not null and not exists (
    select 1 from public.boards b
    where b.id = p_board and b.deleted_at is null
  ) then
    raise exception 'no_board';
  end if;
  return (
    with live as (
      select p.id, p.created_at,
        greatest(p.created_at, (
          select max(r.created_at) from public.board_replies r
          where r.post_id = p.id and r.deleted_at is null
        )) as active_at,
        (select coalesce(sum(v.value), 0) from public.board_votes v
          where v.post_id = p.id) as score
      from public.board_posts p
      join public.boards b on b.id = p.board_id and b.deleted_at is null
      where p.deleted_at is null
        and (p.board_id = p_board or (p_board is null and not exists (
          select 1 from public.board_hides h
          where h.board_id = p.board_id and h.profile_id = me
        )))
        and (not searching
          or p.title ilike pattern
          or p.body ilike pattern
          or exists (
            select 1 from public.board_replies r
            where r.post_id = p.id and r.deleted_at is null
              and r.body ilike pattern
          ))
    ), ranked as (
      select l.id, row_number() over (
        order by
          case when p_sort = 'top' then l.score end desc nulls last,
          case when p_sort = 'new' then l.created_at else l.active_at end
            desc,
          l.id
      ) as place
      from live l
    )
    select jsonb_build_object(
      'posts', coalesce(
        jsonb_agg(private.board_post_card(k.id, me, false) order by k.place)
          filter (where k.place <= skipped + page_size),
        '[]'::jsonb
      ),
      'more', coalesce(bool_or(k.place > skipped + page_size), false)
    )
    from ranked k
    where k.place > skipped and k.place <= skipped + page_size + 1
  );
end;
$$;

-- A post and its replies, oldest first; the phone puts them in order. A
-- deleted reply comes along only while something under it is still there.
create function public.board_thread(p_post uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  if not exists (select 1 from private.live_post(p_post)) then
    raise exception 'no_post';
  end if;
  return jsonb_build_object(
    'post', private.board_post_card(p_post, me, true),
    'replies', (
      with recursive kept as (
        select r.id, r.parent_id from public.board_replies r
        where r.post_id = p_post and r.deleted_at is null
        union
        select r.id, r.parent_id from public.board_replies r
        join kept k on k.parent_id = r.id
      )
      select coalesce(
        jsonb_agg(
          private.board_reply_card(r.id, me) order by r.created_at, r.id
        ),
        '[]'::jsonb
      )
      from public.board_replies r
      where r.id in (select k.id from kept k)
    )
  );
end;
$$;

-- ---------------------------------------------------------------------
-- RPCs: writing
-- ---------------------------------------------------------------------

create function public.add_board_post(
  p_id uuid,
  p_board uuid,
  p_title text,
  p_body text default '',
  p_recipe uuid default null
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
  insert into public.board_posts
    (id, board_id, author_id, title, body, recipe_id)
  values (p_id, p_board, me, new_title, new_body, p_recipe)
  on conflict (id) do nothing;
  if not exists (
    select 1 from private.live_post(p_id) p where p.author_id = me
  ) then
    raise exception 'bad_post';
  end if;
  return private.board_post_card(p_id, me, true);
end;
$$;

create function public.edit_board_post(
  p_id uuid,
  p_title text,
  p_body text,
  p_recipe uuid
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
  update public.board_posts p
    set title = new_title, body = new_body, recipe_id = p_recipe,
      edited_at = now()
    where p.id = p_id
      and (p.title, p.body, p.recipe_id)
        is distinct from (new_title, new_body, p_recipe);
  return private.board_post_card(p_id, me, true);
end;
$$;

-- Its writer's, or whoever looks after the board.
create function public.remove_board_post(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  writer uuid;
  board uuid;
begin
  select p.author_id, p.board_id into writer, board
  from private.live_post(p_id) p;
  if not found then
    raise exception 'no_post';
  end if;
  if writer is distinct from me and not private.keeps_board(board, me) then
    raise exception 'not_yours';
  end if;
  update public.board_posts set deleted_at = now(), deleted_by = me
    where id = p_id;
end;
$$;

-- Undo, for whoever took it down: a writer can't put back what the
-- board's keeper removed.
create function public.restore_board_post(p_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  update public.board_posts set deleted_at = null, deleted_by = null
    where id = p_id and deleted_by = me;
  if not found then
    raise exception 'no_post';
  end if;
  return private.board_post_card(p_id, me, true);
end;
$$;

create function public.add_board_reply(
  p_id uuid,
  p_post uuid,
  p_parent uuid,
  p_body text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  new_body constant text := private.trimmed(p_body);
begin
  if not exists (select 1 from private.live_post(p_post)) then
    raise exception 'no_post';
  end if;
  if p_parent is not null and not exists (
    select 1 from private.live_reply(p_parent) r where r.post_id = p_post
  ) then
    raise exception 'no_reply';
  end if;
  if char_length(new_body) not between 1 and 5000 then
    raise exception 'bad_reply';
  end if;
  insert into public.board_replies (id, post_id, parent_id, author_id, body)
  values (p_id, p_post, p_parent, me, new_body)
  on conflict (id) do nothing;
  if not exists (
    select 1 from private.live_reply(p_id) r where r.author_id = me
  ) then
    raise exception 'bad_reply';
  end if;
  return private.board_reply_card(p_id, me);
end;
$$;

create function public.edit_board_reply(p_id uuid, p_body text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  new_body constant text := private.trimmed(p_body);
  writer uuid;
begin
  select r.author_id into writer from private.live_reply(p_id) r;
  if not found then
    raise exception 'no_reply';
  end if;
  if writer is distinct from me then
    raise exception 'not_yours';
  end if;
  if char_length(new_body) not between 1 and 5000 then
    raise exception 'bad_reply';
  end if;
  update public.board_replies set body = new_body, edited_at = now()
    where id = p_id and body <> new_body;
  return private.board_reply_card(p_id, me);
end;
$$;

create function public.remove_board_reply(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  writer uuid;
  board uuid;
begin
  select r.author_id, r.board_id into writer, board
  from private.live_reply(p_id) r;
  if not found then
    raise exception 'no_reply';
  end if;
  if writer is distinct from me and not private.keeps_board(board, me) then
    raise exception 'not_yours';
  end if;
  update public.board_replies set deleted_at = now(), deleted_by = me
    where id = p_id;
end;
$$;

create function public.restore_board_reply(p_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
begin
  update public.board_replies set deleted_at = null, deleted_by = null
    where id = p_id and deleted_by = me;
  if not found then
    raise exception 'no_reply';
  end if;
  return private.board_reply_card(p_id, me);
end;
$$;

-- Up (1), down (-1) or taken back (0), on a post or on a reply.
create function public.board_vote(p_post uuid, p_reply uuid, p_value integer)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  writer uuid;
begin
  if num_nonnulls(p_post, p_reply) <> 1
    or p_value is null or p_value not between -1 and 1 then
    raise exception 'bad_vote';
  end if;
  if p_post is not null then
    select p.author_id into writer from private.live_post(p_post) p;
    if not found then raise exception 'no_post'; end if;
  else
    select r.author_id into writer from private.live_reply(p_reply) r;
    if not found then raise exception 'no_reply'; end if;
  end if;
  if writer = me then
    raise exception 'own_vote';
  end if;
  if p_value = 0 then
    delete from public.board_votes v
    where v.profile_id = me and (v.post_id = p_post or v.reply_id = p_reply);
  elsif p_post is not null then
    insert into public.board_votes (profile_id, post_id, value)
    values (me, p_post, p_value)
    on conflict (post_id, profile_id) do update set value = excluded.value;
  else
    insert into public.board_votes (profile_id, reply_id, value)
    values (me, p_reply, p_value)
    on conflict (reply_id, profile_id) do update set value = excluded.value;
  end if;
  return private.board_votes_of(p_post, p_reply, me);
end;
$$;

-- ---------------------------------------------------------------------
-- Who may call what
-- ---------------------------------------------------------------------

revoke all on function
  private.keeps_board(uuid, uuid),
  private.live_post(uuid),
  private.live_reply(uuid),
  private.board_votes_of(uuid, uuid, uuid),
  private.board_author(uuid),
  private.board_card(uuid, uuid),
  private.board_recipe(uuid, uuid),
  private.board_post_card(uuid, uuid, boolean),
  private.board_reply_card(uuid, uuid),
  private.one_line(text),
  private.trimmed(text),
  public.board_list(),
  public.create_board(uuid, text, text),
  public.update_board(uuid, text, text),
  public.delete_board(uuid),
  public.restore_board(uuid),
  public.hide_board(uuid, boolean),
  public.board_feed(uuid, text, text, integer),
  public.board_thread(uuid),
  public.add_board_post(uuid, uuid, text, text, uuid),
  public.edit_board_post(uuid, text, text, uuid),
  public.remove_board_post(uuid),
  public.restore_board_post(uuid),
  public.add_board_reply(uuid, uuid, uuid, text),
  public.edit_board_reply(uuid, text),
  public.remove_board_reply(uuid),
  public.restore_board_reply(uuid),
  public.board_vote(uuid, uuid, integer)
  from public, anon, authenticated;
grant execute on function
  public.board_list(),
  public.create_board(uuid, text, text),
  public.update_board(uuid, text, text),
  public.delete_board(uuid),
  public.restore_board(uuid),
  public.hide_board(uuid, boolean),
  public.board_feed(uuid, text, text, integer),
  public.board_thread(uuid),
  public.add_board_post(uuid, uuid, text, text, uuid),
  public.edit_board_post(uuid, text, text, uuid),
  public.remove_board_post(uuid),
  public.restore_board_post(uuid),
  public.add_board_reply(uuid, uuid, uuid, text),
  public.edit_board_reply(uuid, text),
  public.remove_board_reply(uuid),
  public.restore_board_reply(uuid),
  public.board_vote(uuid, uuid, integer)
  to authenticated;
