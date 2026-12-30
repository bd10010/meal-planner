# 5e: Home as a feed, and an Explore tab

What was asked, decided and built. Decisions: D-310 to D-313, D-360, D-395. Lessons: L-320 to L-322.

## The owner (2026-12-29)
- Home like Facebook's: recommended posts as you scroll, with likes and comments, and "people you may know" in between. A separate Explore tab to search everyone's recipes, with likes, comments and views, sorted and filtered like Mine.
- Then: "For you" as a sideways row in Home whose See more opens a whole page.
- Answers: posts are new recipes **plus "I made this"**; likes show **friends' names**, everyone else counted; new comments are told **when the app is opened** (a bell with a number, no phone notifications).

## Two parts
| | Branch | Server migration | Check | Phone |
|---|---|---|---|---|
| A: Explore, comments, views, names on likes, the bell | `phase-5e-explore` | `20261230000000_explore.sql` | `explore_rls.sql` (59) | v24 |
| B: Home as a feed, posts, people you may know | `phase-5e-feed`, on A | `20261230100000_feed.sql` | `feed_rls.sql` (87) | **v25** (`recipes.copied_from`) |

B's migration needs A's. Both only add; builds from before keep working (`comments_of` and `add_comment` are made again with one more optional parameter).

## Server rules
- Everything goes through security-definer RPCs. New tables have row-level security on, no policies and no grants. **The read policies on `recipes` and `profiles` are untouched** (phones copy every row they allow).
- Seeing a recipe: `private.can_browse`, as in 5d. Seeing a post: `private.can_see_post`, its author and their friends, whatever the recipe's own setting. A comment is on exactly one of the two (`private.can_see_place`).
- A post about a recipe the viewer can't open shows the name its author gave it, never the recipe, its owner or its id.
- `private.can_see_photo` also allows a post's photos to whoever sees the post. (Boards, 5f, replaces this function too: whoever goes second starts from the version live on the server.)
- The bell (`private.activity_of`) is worked out from the tables each time: nothing to keep in step. B renames A's to `recipe_activity_of` and adds posts on top.
- Comments taken away go for good an hour later, the next time that person takes one away. A removed post stays an hour for Undo; at the next start the author's phone deletes its photo from the bucket (SQL can't) and then the post (`removed_posts`, `forget_posts`).

- **Several photos (D-360):** `20261230300000_post_photos.sql` moves `posts.photo` into `posts.photos` (text array, up to ten, the order shown) and drops the old column. `add_post` has one more optional parameter, `p_photos`; `p_photo` still works, and the answers still have `photo`, the first one. Checked in `feed_rls.sql` (92 with it). An app with D-360 needs it: without it, posting fails.
- **Someone's posts (D-395):** `person_posts` (`20261230600000_person_posts.sql`), for the Posts tab on a friend's page (`person_screen.dart`, `personPostsProvider`). The same rule and cards as Home's. Without it that tab says "Couldn't load this"; everything else works.

## On the phone
- `lib/domain/sharing/explore.dart` sorts Explore; `feed.dart` (`buildFeed`) puts Home together. Both pure, on the phone, so ratings and cooking never leave it.
- `browsedProvider` is everyone's recipes, fetched once for Home and Explore. `postsProvider`, `peopleYouMayKnowProvider` are Home's others. All asked again after ten minutes away, or by pulling down.
- `likeChangesProvider` and `commentCountsProvider` hold what changed since, by recipe or post id.
- Screens in `lib/features/library/`: `home_view.dart`, `feed_parts.dart`, `explore_view.dart`, `comments_sheet.dart`, `activity_screen.dart`, `post_screen.dart`, `for_you_screen.dart`, `people_screen.dart`, `share_made_sheet.dart`.
- A post's photos go straight to the bucket, side by side, and are **not** in `sync_state`: `SyncService._dropUnusedPhotos` deletes the recorded photos no recipe has.
- `PostDraft` keeps the post's id and the photos that went up, so Post again after a lost answer never posts twice, and closing the sheet takes the photos away again.

## Since then
- Mine is called My recipes, and "+" on Home starts a post (D-365).

## Left out
Cost filter and sorting under Mine, replies under a comment, blocking and reporting, phone notifications, editing a post.
