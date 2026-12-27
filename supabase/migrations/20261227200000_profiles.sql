-- 5b, part 1 (D-271, D-272, D-277): a person's profile, linked to their
-- Google account. The phone's own "me" profile (`profiles.is_me` in the
-- app's Drift database) has the same id.

-- Every shared table gets `server_updated_at`, set from the server's
-- clock on each write, so phones ask for "rows newer than X" without
-- trusting their own clocks (D-271).
create or replace function public.set_server_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.server_updated_at := now();
  return new;
end;
$$;

create table public.profiles (
  id uuid primary key,
  user_id uuid not null unique references auth.users (id) on delete cascade,
  display_name text not null,
  photo_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now()
);

create trigger profiles_server_updated_at
  before insert or update on public.profiles
  for each row execute function public.set_server_updated_at();

-- Row-level security: a profile is read and written only by its own
-- account for now. 5d adds friends (and "Everyone") reading it.
-- No delete: rows are soft-deleted (`deleted_at`, D-005).
alter table public.profiles enable row level security;

revoke all on public.profiles from anon;
grant select, insert, update on public.profiles to authenticated;

create policy "Own profile: read"
  on public.profiles for select
  to authenticated
  using (user_id = (select auth.uid()));

create policy "Own profile: insert"
  on public.profiles for insert
  to authenticated
  with check (user_id = (select auth.uid()));

create policy "Own profile: update"
  on public.profiles for update
  to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
