# Meal Planner app

A personal meal-planning app for one person, on one phone (Samsung Galaxy S25 FE, Android 16 / One UI 8). The owner is a student who just started cooking for themselves, so **speed and low effort matter most**: deciding what to eat and what to buy should take as little time and thought as possible. Removing things (thrown-out food, eaten leftovers) must be so easy that laziness never gets in the way.

The core loop: a recipe library → generate a weekly meal plan → calendar → shopping list. Later: pantry from scanned receipts, leftovers, nutrition. Much later: sharing recipes with other people (D-005 keeps the data model ready for that).

## A note from the owner (2026-12-27)
"I know my answers can be a little short sometimes, but I appreciate your help, I value you, and I'm thankful for you."
Short replies are just how the owner types. They don't mean impatience or unhappiness with the work.

## Before you start any work
1. Read `docs/PROGRESS.md`: where things stand and the exact next steps.
2. Read `docs/DECISIONS.md`: every product and architecture decision, and why. Where it differs from PLAN.md, DECISIONS.md wins.
3. Read `docs/LESSONS.md`: past mistakes (many carried over from the owner's Reminders app) and the rules that prevent them.
4. Read `docs/PLAN.md` for the overall roadmap and phases.

## While you work
- **A decision gets made** (by the owner or agreed with them): add a `D-0NN` entry to `docs/DECISIONS.md`. Reversing one means a new entry plus marking the old one "Superseded by".
- **A bug's root cause is found**, or something cost real time to figure out: add an `L-0NN` entry to `docs/LESSONS.md` with the **Rule** that prevents a repeat.
- Don't contradict a recorded decision without asking the owner first.
- **At the end of a session or sub-phase** (or when the owner asks for a handoff): update `docs/PROGRESS.md` (status, what's done, exact next steps, the merge message for the current branch), make sure decisions and lessons are logged, update "Current phase" below, then commit.
- The docs are written mainly for Claude; the owner only glances at them. They must be enough on their own: a new session should never need an old transcript. If you had to look something up that isn't written down, write it into the docs.

## Git and GitHub (D-011, D-012, D-023)
- Private repo `bd10010/meal-planner`, remote `origin`, over HTTPS. **Claude commits, pushes and merges; the owner does nothing on GitHub** (D-023). `git push` uses the GitHub sign-in already saved in Git Credential Manager. There's no SSH key and no `gh` CLI, and reading the saved sign-in to call GitHub's API is blocked, so there are no pull requests.
- **Every sub-phase gets its own branch** (`phase-1a-recipe-library`, `phase-1b-url-import`, …), created from an up-to-date `main`. When it's done: push the branch, install on the phone, and let the owner try it. Once the owner says it works, `git checkout main && git merge --no-ff <branch> -F scratch/merge_msg.txt` with the would-be PR description in that file (`-F -` doesn't work for merges, L-003), then `git push origin main`.
- **When several sessions build at once (D-330):** each finishes on its own branch with tests, **no emulator**, and tells the combining session. That one merges them one at a time into a combined branch, tests it all once on the emulator, fixes what's broken, then merges into `main`. Only it applies server migrations, with the owner's OK.
- Never commit straight to `main` after Phase 0, except that merge and docs-only hand-off notes.
- Other Claude sessions (the Reminders app) share this PC, the emulator and the phone. Check `git log` before committing, and message a busy session before driving the emulator or the phone.
- Make multi-line commits from **Bash with a heredoc**, not PowerShell (L-003). End commit messages with the Co-Authored-By line.

## Commands (Windows; `flutter` is on PATH)
- `flutter pub get`: fetch packages
- `flutter analyze`: static checks (must be clean)
- `python tool/run_tests.py`: the whole test suite, in three parallel parts split by file, 4 to 5 minutes (L-314; not `--total-shards`). One session at a time. `flutter test <files>` for the ones a change touches.
- `dart format lib test`: format (D-014: all code is formatted, always)
- `dart run build_runner build --force-jit`: regenerate Drift code after changing `lib/data/db/tables.dart` or `database.dart`. **`--force-jit` is required** (L-016). Commit the generated `database.g.dart`.
- After a schema change (bump `schemaVersion`, add the `onUpgrade` step; a step that reads existing data uses plain SQL, `customSelect`, so later column changes can't break it, D-041): `dart run drift_dev schema dump lib/data/db/database.dart drift_schemas/`, then `dart run drift_dev schema generate drift_schemas/ test/generated_migrations/`, and add a case to `test/data/migration_test.dart` (D-032). Commit the snapshots and the generated test files.
- **Phone builds (L-284):** `flutter build apk --release --split-per-abi`, then `adb -s R5GL40DL5CR install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`. The phone has version code 2001 (arm64 split), so the universal APK (`flutter build apk --release`, `flutter run --release`, code 1) is refused as a downgrade. Never uninstall to get round it (D-003).
- `flutter build apk --release`: the universal APK (`app-release.apk`), only for the emulator while it still has a universal build
- The Supabase CLI isn't on PATH (no Node here): `/b/Personal/MealPlanner_Tools/supabase/supabase.exe` (v3.8.0; Phase 5, D-271).
- adb isn't on PATH: `"$LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe"`. The phone's serial is `R5GL40DL5CR`.
- Emulator, set up to match the phone: see "How to check screens" in `docs/PROGRESS.md`.

- **iPhone (D-470):** `git push origin HEAD:ios-build` builds it on GitHub's Mac and walks through it (costs free minutes, so rarely), `git fetch origin ios-results` has the pictures. The family's Mac installs with `tool/ios/install.command`. iPhone builds use Flutter 3.50.4 (a copy for checks: `B:/Personal/MealPlanner_Tools/flutter_ios/bin`), Android stays on the PATH's. Never change the iPhone app id or its Apple account.

## Architecture rules
- Layers: `lib/features/*` (screens) → Riverpod providers → `lib/data/repositories/` → Drift database. Screens never touch the DB directly.
- `lib/domain/` is pure Dart with no Flutter imports, and fully unit-tested: the planner, ingredient-line parsing, units and scaling, shopping-list aggregation, timer math.
- Importers (`lib/importers/`) turn HTML or text into a `RecipeDraft` behind the `RecipeParser` interface. They never save anything; the user always reviews the draft first (D-004).
- Notifications (prep reminders and timers) are scheduled **only** by a notification service, never from screens.
- Tables that are things of their own (recipes, tags, ingredients, comments, likes, profiles) use the `SyncedRow` mixin: UUID key, `createdAt`/`updatedAt`, soft delete (`deletedAt`). Queries must filter `deletedAt.isNull()`. Recipes also have `ownerId` and `visibility` (D-005).
- A recipe's parts (steps, ingredients, variants, tools, tag links) use `RecipeChild` and are replaced on every save (D-018). Save through `RecipeRepository.saveRecipe(RecipeDraft)`; never write part rows directly.
- Database conventions (ISO-text dates, enums by name, permanent unit keys, photos as relative paths): D-020.
- Open every bottom sheet through one helper that adds `SafeArea(top: false)` (L-012). Design for the phone's real size: 384×832 dp, 3-button navigation.
- Navigation is go_router (`lib/app/router.dart`). Each tab is a `StatefulShellBranch`. `HomeShell`'s `NavigationNotification` listener is what makes back go to Plan on Android 16; keep it (D-017, L-014).

## Hazards: never do these
- Never change `applicationId` (`com.personal.meal_planner`) or the signing key. Either one makes Android treat it as a different app, and the owner's data is lost (D-003).
- Never commit `android/key.properties`, `*.jks` or `*.keystore`. The key lives in `B:/Personal/MealPlanner_Keys/`.
- Never commit Supabase's service-role key or database password (Phase 5, D-271). They live in `B:/Personal/MealPlanner_Keys/` too. Only the project URL and publishable key go in the app.
- Never change the database schema without bumping the schema version, writing a migration and testing it.
- Don't run `flutter upgrade`: the Reminders project shares this Flutter SDK and has pinned packages.

## Current phase
**Everything built so far is merged into `main`** (`65cbb1b`, 2026-12-29): Phases 1a to 1ab, 1d2 (shop for chosen recipes, D-300), 2a, 2b, 3b, 3c, 5a, 5b part 1 (More → Account, Continue with Google), 5c-1 (shared plans with claiming, D-280 to D-283), "Send some items" (D-284) and **5c-3 (shared pantries**, D-290, D-291, `docs/PLAN_5c3.md`), **schema v23**, 1129 tests. Tried with two accounts on the phone and the emulator, on the real server. **The phone has all of `main`** (`8ca2753`, **v25**, since 2026-12-29 21:00; arm64 split APK, versionCode 2001: phone builds are split only, L-284). A new branch starts from `main`; anything installed on the phone must contain `main`.
**Merged into `main` too (2026-12-29), but not yet confirmed by the owner ("will confirm better working later"): 5d, friends and browsing** (D-301 to D-303, `docs/PLAN_5d.md`), **schema v24**, 1177 tests, server applied, on the phone. Next steps and the merge message: PROGRESS, the section of the session "Friends and recipe browsing". Never widen the read policies on `recipes` or `profiles` (sync copies every row they allow): browsing goes through RPCs only.
Google sign-in is in Testing: each friend's Gmail must be added as a test user first (D-276). Small follow-up: ask the owner to turn Supabase's Email provider off (PROGRESS, "Accounts and sync setup", part 2). **The emulator has v27, as an x86_64 split build (code 4001); the phone has v27 too. Only split builds go on either one, never an older schema than it has.**
Not built, ask the owner when it fits: whatever is left of 1e (meal times and reminders exist, D-091; check PLAN.md), 1g (backup zip), 1h part 2, D-060's notes (produce costs too low, Adjust's layout).
**Merged with it, also to be confirmed: 1ac, a day's nutrition in columns on Plan → List** (D-304; no schema change), worktree `B:\Personal\Meal-Plan_totals`. On the phone.
**In `main` and on the phone since 2026-12-29 night, not tried by the owner:** Friends as a list of people (D-306), **usernames** (D-305, server applied), and **5e**: Home as a feed, Explore, comments, "I made this" posts (D-310 to D-313, `docs/PLAN_5e.md`). **`main` is schema v25**, 1298 tests with 5f. Its two server migrations are applied. Next steps: PROGRESS, first section.
**In `main` and on the phone too: 5f part A, Boards** in the bottom bar and Pantry inside Shopping (D-320 to D-322, `docs/PLAN_5f.md`; branch `phase-5f-boards`, `B:\Personal\Meal-Plan_boards`, no schema change of its own). Its server migration is applied, and the owner's profile is in `app_admins`. Next steps: PROGRESS, first section.
**In `main` and on the phone since 2026-12-30: round 1 of the combined build** (D-330): board search, recipes from photos (2c), the Friends menu, counts on recipe tiles, no cook mode, Shopping's "+" without a period, one Foods page, un-saving, Home's "+" and "My recipes" in place of Mine. **Round 2 is in `main` too** (`affb8e6`, **schema v26**, 1411 tests, tried on the emulator): post photos, plan invites, leftovers, board photos, person posts, recipe menu; its four server migrations are applied. **On the phone since 2026-12-30 10:29**. **Round 3 is in `main`** (`7523b6d`, still v26, 1457 tests, tried on the emulator): clearer names (Library = **Recipes**, My foods = **Ingredients**; D-405), prices from receipts (D-410), no help cards (D-425), themes (More → Theme, `lib/app/looks.dart`, D-430). **Round 4 is in `main`** (`70574e6`, **schema v27**, 1534 tests, tried on the emulator): meal formulas (More → Meal formulas, D-415), plans use the pantry and leftovers (D-420). **Both on the phone since 2026-12-30 18:41**, not tried by the owner yet; every server migration is applied. PROGRESS, first section.
**In `main` since 2026-12-30 night, and on the phone since 20:14 (not tried by the owner yet):** Save's arrow with "Save as a version of…" (D-440) and **round 5**: leaving a shared plan you own (D-435), Plan's List | Month switch as two icons (D-450), made meals leave the shopping list (D-455); then Plan's "+" finds any food (D-445). 1561 tests, still v27, tried on the emulator. PROGRESS, first section.
**In `main` too, and on the phone since 2026-12-30 20:57 (not tried by the owner yet):** a button below the shopping list that adds the ticked items to the pantry (D-460). 1571 tests, still v27, tried on the emulator.
**Clearer names across the app, in `main`** (D-405, D-406): the Library tab is **Recipes**, My foods is **Ingredients**, Restaurant & store is **Takeout & ready-made**, single items are **simple foods**, "Goes with" is **Suggested sides**, Mine is **My plan**. The code and older docs keep the old words. New screens: one short line at most, the rest behind ⓘ (`InfoLine`, `EmptyPage`, `SectionHeading` in `settings_parts.dart`).
**Doc numbers (D-0NN, L-0NN):** the next free ones are in `docs/PROGRESS.md` on `main`, first section, the line "Next free doc numbers". Read it there (`git fetch`, then `git show origin/main:docs/PROGRESS.md`), not in your branch's copy, which may be old. Take a block of five, and tell the combining session (D-330), which keeps that line up to date; if there is none, update the line on `main` yourself.
**Old worktrees** (`B:\Personal\Meal-Plan_3b`, `_amount`, `_bought`, `_c1z`, `_drinks`, `_foods`, `_include`, `_items`, `_labels`, `_meals`, `_scan`, `_share`, `_sides`, `_sides2`, `_sidesearch`, `_split`, `_targets`, `_versions`, `_pantry`, `_shop`): every branch in them is merged. Remove one (`git worktree remove`) when no session is using it; `_share` (`phase-5a-send-recipe`) holds the Pixel 3a emulator's notes in PROGRESS.

## Rules from past lessons
- The importer identifies itself honestly and never works around a site that refuses (D-025, L-027).
- Riverpod 3 pauses a StreamProvider nobody listens to: never `await ref.read(x.future)` without a listener (L-028).
- Widget tests use `pumpApp` from `test/helpers.dart`: the real app with `dynamicColor: false` at 384×832 dp and an in-memory database (L-006, L-012, L-021). Test custom back behaviour by recording `setFrameworkHandlesBack`, not only with `handlePopRoute()` (L-014).
- Anything built from recipe text (shopping names, amounts, aisles) gets read on the imported recipes too, not only the samples; when changing such a rule, diff the samples' full output before and after (L-040, L-042).
- Run `flutter test` without `| tail`; if it hangs, run the first failing test alone with `--plain-name` (L-019, L-020).
- The phone is the owner's personal phone: take an adb screenshot only after checking Meal Planner is the app in front, and ask the owner for screenshots of glitches (L-031).
