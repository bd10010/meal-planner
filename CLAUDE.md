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
**Phases 1a to 1d and 1c2 are merged into `main`** (1c2 = `1feeb09`, session 17; the phone has that code, **schema v4**: never install an older build there). **Next: 1c4** (D-052, D-053: the owner's feedback after trying 1c2): ask the owner `docs/PROGRESS.md` → "Next steps" §1's questions first, then branch `phase-1c4-plan-tweaks` from `main`: the shopping list's refresh, empty Breakfast/Lunch/Dinner rows to drag into, ⋮ on each period in the list, plan-wide settings with a "Set each day on its own" switch, prep/cook/total limits, recipes to include. Then (proposed, D-053) 1d2 (shop for recipes: a recipe's own list, from the Library too; schema v5), 1f (timers, a Cook mode switch), 1c3 (sides, desserts, drinks), 1h (nutrition and cost, then those settings and targets), 1e, 1g; later a month calendar with history (Phase 3) and sharing (Phase 5).
- **1h (nutrition and cost estimates) is being built in parallel** in the worktree `B:\Personal\Meal-Plan_1h`, branch `phase-1h-nutrition-cost` (D-080 to D-083): to continue it, work there and start at `docs/PROGRESS.md` → "Phase 1h" (after 1h session 5: estimator calibrated on 27 pages, the recipe page shows it, schema v5 keeps a site's own numbers, D-085; protein and cost on Library tiles and the shopping list's total written as work in progress, D-086; next: their tests, "Next steps for 1h" 5). 1h session 1 has stopped for good; continue 1h only from its PROGRESS section. After a compaction or restart, `git status` and read files from disk before writing (L-088). The branch has **schema v5**: tell the other sessions before installing it on the phone (D-083), and write upgrade steps as `if (step(N))` (L-087). Run `git status` there first: a forked session may be working in the same folder (L-086). The food data's downloads live in `B:\Personal\MealPlanner_FoodData\` (never commit them).
- The importer identifies itself honestly and never works around a site that refuses (D-025, L-027).
- Riverpod 3 pauses a StreamProvider nobody listens to: never `await ref.read(x.future)` without a listener (L-028).
- Widget tests use `pumpApp` from `test/helpers.dart`: the real app with `dynamicColor: false` at 384×832 dp and an in-memory database (L-006, L-012, L-021). Test custom back behaviour by recording `setFrameworkHandlesBack`, not only with `handlePopRoute()` (L-014).
- Anything built from recipe text (shopping names, amounts, aisles) gets read on the imported recipes too, not only the samples; when changing such a rule, diff the samples' full output before and after (L-040, L-042).
- Run `flutter test` without `| tail`; if it hangs, run the first failing test alone with `--plain-name` (L-019, L-020).
- The phone is the owner's personal phone: take an adb screenshot only after checking Meal Planner is the app in front, and ask the owner for screenshots of glitches (L-031).
