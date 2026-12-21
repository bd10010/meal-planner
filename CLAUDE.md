# Meal Planner app

A personal meal-planning app for one person, on one phone (Samsung Galaxy S25 FE, Android 16 / One UI 8). The owner is a student who just started cooking for themselves, so **speed and low effort matter most**: deciding what to eat and what to buy should take as little time and thought as possible. Removing things (thrown-out food, eaten leftovers) must be so easy that laziness never gets in the way.

The core loop: a recipe library → generate a weekly meal plan → calendar → shopping list. Later: pantry from scanned receipts, leftovers, nutrition. Much later: sharing recipes with other people (D-005 keeps the data model ready for that).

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
- Never commit straight to `main` after Phase 0, except that merge and docs-only hand-off notes.
- Other Claude sessions (the Reminders app) share this PC, the emulator and the phone. Check `git log` before committing, and message a busy session before driving the emulator or the phone.
- Make multi-line commits from **Bash with a heredoc**, not PowerShell (L-003). End commit messages with the Co-Authored-By line.

## Commands (Windows; `flutter` is on PATH)
- `flutter pub get`: fetch packages
- `flutter analyze`: static checks (must be clean)
- `flutter test`: unit and widget tests
- `dart format lib test`: format (D-014: all code is formatted, always)
- `dart run build_runner build --force-jit`: regenerate Drift code after changing `lib/data/db/tables.dart` or `database.dart`. **`--force-jit` is required** (L-016). Commit the generated `database.g.dart`.
- After a schema change (bump `schemaVersion`, add the `onUpgrade` step; a step that reads existing data uses plain SQL, `customSelect`, so later column changes can't break it, D-041): `dart run drift_dev schema dump lib/data/db/database.dart drift_schemas/`, then `dart run drift_dev schema generate drift_schemas/ test/generated_migrations/`, and add a case to `test/data/migration_test.dart` (D-032). Commit the snapshots and the generated test files.
- `flutter run --release`: build and install on the connected phone
- `flutter build apk --release`: build without a phone (`build/app/outputs/flutter-apk/app-release.apk`)
- adb isn't on PATH: `"$LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe"`. The phone's serial is `R5GL40DL5CR`.
- Emulator, set up to match the phone: see "How to check screens" in `docs/PROGRESS.md`.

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
- Never change the database schema without bumping the schema version, writing a migration and testing it.
- Don't run `flutter upgrade`: the Reminders project shares this Flutter SDK and has pinned packages.

## Current phase
**Phases 1a to 1d and 1c2 are merged into `main`** (1c2 = `1feeb09`). **One session again (D-059):** this folder (`b:\Personal\Meal-Plan_Repo`) owns 1c4, 1f (timers) and 1h (nutrition and cost), combined on the branch **`combined-1c4-1f-1h`** (pushed): `main` plus `7dd6edb` (1c4), `e40c5f2` (1f) and `b1fe738` (1h part 1), 482 tests. Session 23 checked all of it on the emulator, and everything passed. **The phone had this build from 2026-12-17 17:31 (schema v5); since 23:40:53 it has the pantry build (`1dcc907`, schema v6): never install a build without v6 there** (so no more builds of `combined-1c4-1f-1h` on its own). The owner tried it the same evening, and it works (D-060). Their notes are for later, not to fix yet: a timer only vibrates when the phone is on vibrate (a bug), produce costs are too low, and Adjust's layout should change. **Session 24 added the owner's first change on the branch: each day on the Plan tab is a block of its own (D-061, `7195bbc`, 483 tests), on the phone since 2026-12-17 18:10.** **Session 25 added the second: Plan meals → Adjust offers "All days at once" or "Each day on its own", and a day has its own People, Must include and Leave out (D-062, `a43da9d`, 491 tests). On the phone since 2026-12-17 21:42.** **Next:** the owner's reaction and any more changes they ask for; then the owner's OK, then fast-forward `main` to the branch and remove the worktrees `B:\Personal\Meal-Plan_1f` and `B:\Personal\Meal-Plan_1h`. The steps are in `docs/PROGRESS.md` → "Next steps" §1 (the owner asked what "lock in" means in session 27, was told, and hasn't said yes yet). **Sessions 27 and 28 built Phase 2a, the pantry, on the branch `phase-2a-pantry`** (on top of the combined branch; D-064, D-065; 2b, receipt scanning, comes next): schema **v6**, the shopping list's "You probably have", the Pantry tab, its "+", "Count meals as made"; last code commit `1dcc907`, 537 tests, checked on the emulator (session 28, six fixes). **On the phone since 2026-12-17 23:40:53** (schema v6). The owner: "good enough for now" (lessons L-094 to L-096 written). **Next: ask whether the pantry works for them and for the OK to merge: `main` fast-forwards to the combined build (§1), then `phase-2a-pantry` merges (PROGRESS §0, step 10).** **Sessions 29 and 30 built 2b, receipt scanning, on `phase-2b-receipts`** (on top of the pantry branch; D-066 to D-068): ML Kit's document scanner and text recognition, the rules, the review screen from the Pantry's "+", **schema v7**, saving into the pantry with Undo, and the text of every scan kept in a file on the phone for calibration. Last code commit `63df36d`, 582 tests, mutation-checked. **Checked on the emulator and on the phone since 2026-12-18 09:18 (session 31, schema v7); the app icon (D-087, `a762709`) since 09:23. Next: calibration on the owner's real receipts (PROGRESS §0b step 6).** **Session 32 (D-088, D-089, L-099):** calibrated on the owner's first real receipts (copied to `B:\Personal\MealPlanner_Receipts\`), and the Pantry got chips (place, food group), a search and one row for the same food; then the Library's filter pattern and old receipt names read again; then no brands left in names (horseradish, fries); 596 tests, `92f9e7b`, **on the phone since 2026-12-20 17:57:51** (not seen on the emulator) (PROGRESS "Status as of 2026-12-20"). **Session 33 (D-100, L-110): a finished timer rings on vibrate and silent now** (the app plays the alarm from `packages/timer_ring`, a local plugin; the notification is silent, channel `timer_done`); `65d61c8` on `phase-2b-receipts`, 598 tests, checked on the emulator on vibrate and silent; **on the phone since 2026-12-20 18:30:41 through the calendar session's build (`341c51a`, schema v8): never install a build without v8 on the phone now** (next: the owner tries the ring with the ringer on vibrate). **A second session builds Phase 3b in the worktree `B:\Personal\Meal-Plan_3b` (`phase-3b-month-calendar`) and takes schema v8** (since D-101, `80989da`, the calendar is the Plan tab's **Period | Month** switch, no longer in More; on the phone since 2026-12-20 19:03:59; weight and graphs, 3c, not built); 1d2 (shop for recipes) moves to v9. Doc numbers: that session D-090–D-099 and L-100–L-109, this one D-088/89, L-099, L-110 on. After 2b: ask about D-060's notes, 1h part 2 or 1d2. Later (ask the owner): 1c3 (sides, desserts, drinks), 1e (with meal times and "start cooking" reminders, D-063), 1g; Phase 3b/3c, a month calendar with a food log, weight and graphs (D-063, added in session 26, not built), and sharing (Phase 5).
- The importer identifies itself honestly and never works around a site that refuses (D-025, L-027).
- Riverpod 3 pauses a StreamProvider nobody listens to: never `await ref.read(x.future)` without a listener (L-028).
- Widget tests use `pumpApp` from `test/helpers.dart`: the real app with `dynamicColor: false` at 384×832 dp and an in-memory database (L-006, L-012, L-021). Test custom back behaviour by recording `setFrameworkHandlesBack`, not only with `handlePopRoute()` (L-014).
- Anything built from recipe text (shopping names, amounts, aisles) gets read on the imported recipes too, not only the samples; when changing such a rule, diff the samples' full output before and after (L-040, L-042).
- Run `flutter test` without `| tail`; if it hangs, run the first failing test alone with `--plain-name` (L-019, L-020).
- The phone is the owner's personal phone: take an adb screenshot only after checking Meal Planner is the app in front, and ask the owner for screenshots of glitches (L-031).
