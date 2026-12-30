# 5f: Boards, a place to ask and talk about cooking

The owner's answers: D-320. Pantry inside Shopping: D-321. How it was built: D-322. Approved 2026-12-29.

## What it does
**Bottom bar:** Plan | Library | Shopping | Boards | More. **Shopping** has the tabs List | Pantry, remembered while the app runs.

**Boards:** a search box for boards and posts, chips (All, up to six boards, "N more", [+]; D-323), a sort (Active, New, Top), "All boards" with its own search, "+ Post". Press and hold a board, or ⋮ on a picked one: hide it from All, or change or delete it if it's yours to look after. A post's page: the post, then replies under replies, best first; the side line folds one; −4 or lower starts folded. Your own can be edited ("edited") or deleted, with Undo; whoever looks after a board can take others' down, with Undo. Recipe page → ⋮ → "Ask about this recipe".

## Part A, branch `phase-5f-boards` (built)
| Part | Where |
|---|---|
| Pantry into Shopping | `lib/features/shopping/shopping_tabs.dart`, `shopping_tab_bar.dart`, `shoppingTabProvider` |
| Server | `supabase/migrations/20261230200000_boards.sql`, check `supabase/checks/boards_rls.sql` |
| Rules | `lib/domain/boards/`: `boards.dart`, `reply_tree.dart` (order, nesting, folding), `post_text.dart` (links, @names) |
| Data | `lib/data/repositories/board_repository.dart`: online only, nothing kept on the phone, **no schema change** |
| Screens | `lib/features/boards/`: `boards_screen.dart`, `board_post_screen.dart`, `write_post_screen.dart`, `board_sheets.dart`, `board_picker.dart` (All boards, and a post's board), `board_parts.dart`, `board_providers.dart` |
| Tests | `test/domain/boards_test.dart`, `test/data/board_repository_test.dart`, `test/features/boards_test.dart`, `test/features/shopping_tabs_test.dart`; the fake server's boards in `test/fake_boards.dart` |

**Server:** tables `boards`, `board_posts`, `board_replies`, `board_votes`, `board_hides`, `app_admins`; row-level security on, no policies, no grants: reached only through RPCs (`board_list`, `board_feed`, `board_thread`, `add_board_post`, …). Whoever is in `app_admins` looks after every board. The owner's profile is put there by hand once, after the migration, and not in the repo.

**Going live:** together with 5e's two migrations (`20261230000000`, `20261230100000`), which have earlier dates. All three passed every check together in a rolled-back trial.

**Search for boards** (D-323): branch `phase-5f-board-search`; the rules are `chipBoards` and `findBoards` in `boards.dart`.

## Part B (photos built, on `phase-5f-board-photos`; the rest not started, needs 5e part A's bell)
1. **Bell:** replies to you, @names and "This helped" join `my_activity`; `board_activity_count` for a number on Boards; the bell in Boards' top bar.
2. **Photos (built, D-370):** `supabase/migrations/20261230500000_board_photos.sql` (after `20261230300000_post_photos.sql`), `BoardPhoto` in `board_repository.dart`, `lib/features/library/post_photos.dart` (shared with Home's posts), `lib/domain/photos/photo_details.dart` (L-370). Up to 4 per post, 1600 px, quality 85. Uploaded directly and **not** recorded in `sync_state`, or `SyncService._dropUnusedPhotos` would delete them. `private.can_see_photo` also allows a live post's photos. The writer's phone removes the files a day after the post is deleted.
3. **Polls** (2 to 6 choices, one vote each) and **"This helped"** (the asker marks a reply; it moves to the top).

## Before people the owner doesn't know can sign in
Reporting, blocking, and a limit on how much someone can post. Not in this plan.
