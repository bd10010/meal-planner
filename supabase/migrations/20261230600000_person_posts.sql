-- Someone's "I made this" posts, for the Posts tab on their page (D-395).
-- Needs 20261230100000_feed.sql. `friend_posts` is Home's: the latest 60
-- of all your friends', so one person's older posts aren't in it.

-- Theirs that you may see, the latest 100, newest first: yours and a
-- friend's; from anyone else none, as if there were none.
create function public.person_posts(p_profile uuid)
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
      where t.author_id = p_profile and private.can_see_post(t.id, me)
      order by t.created_at desc, t.id
      limit 100
    ) s
  );
end;
$$;

revoke all on function public.person_posts(uuid)
  from public, anon, authenticated;
grant execute on function public.person_posts(uuid) to authenticated;
