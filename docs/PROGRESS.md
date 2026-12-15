# Progress & handoff

Updated at the end of every working session. Newest status first. Read it
together with `DECISIONS.md` and `LESSONS.md`. These docs are meant to be
enough on their own: you shouldn't need an earlier session's transcript.

---

## Status as of 2026-12-14 (end of session 1)

| Phase | State |
|---|---|
| 0a. Git repo + project docs | ✅ Done, pushed to GitHub (commit `48de9c6`) |
| 0b. Flutter project, signing, app shell | ✅ **Done and committed on `main`. Checked on the emulator. Not yet installed on the owner's phone** (the phone wasn't plugged in; owner to-dos below). |
| 1a–1g. Recipes → plan → shopping list | Not started. **Next: Phase 1a** (steps below) |
| 2–5 | Not started |

**Health:**
- `flutter analyze` is clean.
- `flutter test` passes 4 smoke tests (`test/app_smoke_test.dart`), run at the phone's real size (384×832 dp).
- Release APK: ✅ `flutter build apk --release` succeeds (44.4 MB). It's signed with the personal key: `apksigner` shows `CN=Meal Planner, O=Personal` (L-015).
- **Emulator:** installed and checked. All tabs open; back on Shopping goes to Plan; back on Plan leaves the app. The emulator was already set up to match the phone.

### Done in session 1: planning, repo, docs, Phase 0b
- **Planning with the owner.** The approved plan is `docs/PLAN.md`. The owner's answers:
  - Flutter (D-001);
  - offline first, AI pluggable later (D-004);
  - Claude writes the code, the owner tests and steers;
  - recipes → plan → shopping list first (D-007).
- **Added by the owner after the first draft:**
  - saved plan presets and exclusions (D-009);
  - several cooking timers at once (D-010);
  - a GitHub repo and docs for tracking (D-011 to D-013).
- **Repo and docs (0a):** `.gitignore`, `README.md`, `CLAUDE.md` and the four `docs/` files. LESSONS L-001 to L-013 were carried over from Reminders. The owner created the private repo `bd10010/meal-planner` and pushed.
- **Flutter project (0b):**
  - `flutter create --project-name meal_planner --org com.personal --platforms android .`. App ID `com.personal.meal_planner`, app label "Meal Planner".
  - **Signing (D-003):**
    - The key is `B:/Personal/MealPlanner_Keys/meal-planner-release.jks` (PKCS12, alias `meal_planner`, random 32-character password). A `README.txt` and a backup `key.properties` sit next to it.
    - `android/key.properties` (git-ignored) points the build at the key.
    - `android/app/build.gradle.kts` signs **debug and release** with it, copied from Reminders' setup.
  - **Packages:** `flutter_riverpod` 3.3.2, `go_router` 17.5.0, `dynamic_color` 1.8.1 (pinned, L-008), `intl`, `uuid`.
  - **App shell:** go_router `StatefulShellRoute.indexedStack` with 5 tabs (Plan · Library · Shopping · Pantry · More), each with a placeholder screen. Back on a non-Plan tab goes to Plan (D-017).
  - **Bug found and fixed on the emulator:** back on another tab closed the app on Android 16, even though the widget test passed (L-014). A new test checks what the app reports to Android, and it fails without the fix.

### File map (`lib/`)
| File | What it is |
|---|---|
| `main.dart` | `ProviderScope` → `MealPlannerApp`. |
| `app/app.dart` | `MealPlannerApp(dynamicColor:)`: one `GoRouter` per app instance, `MaterialApp.router`, wallpaper primary color as the seed (fallback green `0xFF3B7A57`), `buildTheme()`. Widget tests pass `dynamicColor: false` (L-006). |
| `app/router.dart` | `Paths` (`/plan`, `/library`, `/shopping`, `/pantry`, `/more`) and `buildRouter()`. Each tab is a `StatefulShellBranch` with its own navigator. |
| `app/home_shell.dart` | `HomeShell`: `NavigationBar` with 5 destinations; tapping the current tab again returns to its first page. `PopScope` + a `NavigationNotification` listener make back on other tabs go to Plan on Android 16 (D-017, L-014). **Keep the listener if the shell changes.** |
| `features/common/coming_soon.dart` | `ComingSoon(icon, message, phase)`: placeholder body for unbuilt tabs. |
| `features/{plan,library,shopping,pantry,more}/*_screen.dart` | One placeholder screen per tab: Scaffold + AppBar title + `ComingSoon`. |
| `domain/`, `data/`, `importers/` | Empty (`.gitkeep`), filled from Phase 1a. |

Tests: `test/app_smoke_test.dart`. Its `pumpApp` sets 1080×2340 px at 2.8125 (384×832 dp). `navTab(label)` finds a bottom-nav item; `visibleTitle(title)` finds the visible tab's AppBar title (`.hitTestable()`, because IndexedStack keeps hidden tabs in the tree). The tests cover:
- opens on Plan;
- every tab opens;
- tells Android it handles back on every tab but Plan (L-014);
- back returns to Plan.

---

## Next steps

### 1. Owner (before Phase 1a)
- **Push** the Phase 0b commit (VS Code: Sync Changes).
- **Install on the phone:** plug it in with **Auto Blocker off** (L-013) and tell Claude, who runs `flutter run --release -d R5GL40DL5CR` (or `adb -s R5GL40DL5CR install -r build/app/outputs/flutter-apk/app-release.apk`). On the phone, check the 5 tabs and that back on a side tab goes to Plan.
- **Back up `B:\Personal\MealPlanner_Keys\`** (Google Drive or USB). Losing it means app updates need an uninstall, which deletes all data.

### 2. Claude: Phase 1a, the recipe library, on branch `phase-1a-recipe-library`
First check that local `main` matches `origin/main` (the owner has pushed). Then `git switch -c phase-1a-recipe-library`. Commit in steps a–e; each step ends with analyze clean and tests passing.

**a. Packages, schema, repositories**
- **Packages:** `drift`, `drift_flutter`, `path_provider`, `image_picker`, `wakelock_plus`; dev `drift_dev`, `build_runner`. A dry run resolved drift 2.31.0, drift_flutter 0.2.8, image_picker 1.2.3 and wakelock_plus 1.6.1; newer ones are held back by this SDK, and that's fine. Check their APIs in the pub cache, not from memory (L-007). Build a release APK in the same step (L-008).
- **Drift schema v1** in `lib/data/db/`, following D-005. Every table has UUID text keys plus `createdAt`, `updatedAt` and `deletedAt`.
  - **profiles:** one local "me" row.
  - **recipes:** the fields in PLAN.md's "Data model", including `effort`, `leadTimeHours` and `advancePrepNotes`, `fridgeDays`/`freezerDays`, freezing and reheating instructions, `costPerServingCents`, `rating`, `isFavorite`, `autoPlan` (D-009 "don't auto-plan"), `timesCooked`, `lastCookedAt`, `sourceType`/`sourceUrl`, `ownerId`, `visibility`, `coverPhoto`, `notes`.
  - **tags** (kind + name) and **recipe_tags**.
  - **recipe_variants**, **recipe_steps** (with `variantId`, `photo`, `timerSeconds`), **ingredients**, **recipe_ingredients** (`group`, `quantity`, `unit`, `rawText`, `note`, `optional`, `position`), **recipe_tools**, **comments**, **likes**.
  - **FTS5 search** over recipe titles and ingredient names. Drift supports FTS5 in a `.drift` file; check how in the drift docs or source.
  - Plan, preset, shopping and timer tables come with their own sub-phases as migrations (schema v2+). Once the owner has real recipes, every schema change needs a migration and a migration test.
- **`lib/data/repositories/recipe_repository.dart`:**
  - `watchLibrary(filter)`: search text, tags, max total minutes, favorites only;
  - `watchRecipe(id)` returns the full aggregate;
  - `saveRecipe(aggregate)` in one transaction;
  - `toggleFavorite`, `setRating`, `softDelete`, `addComment`, `deleteComment`.
  - Also `tag_repository.dart`. Riverpod providers sit next to them.
- **`lib/data/seed/tags.dart`:** seeded on first run, using the lists in PLAN.md: cuisines, methods, meal types (breakfast/lunch/dinner/snack/dessert/side), diets (vegetarian, vegan, gluten-free, dairy-free, high-protein, low-carb).
- **Tests:** an in-memory database (`NativeDatabase.memory()`) for the repositories.

**b. Domain (pure Dart, unit-tested)**
- **`lib/domain/ingredients/ingredient_line_parser.dart`:** turns a typed line into quantity, unit, name, note and optional.
  - Quantities: "1 1/2", "1½", "½", "2-3" (a range; keep both ends, use the max for shopping), "0.5".
  - Units with aliases: tsp/teaspoon, tbsp/T, cup, ml, l, g, kg, oz, lb, pinch, clove, can, package, ….
  - Notes: ", sifted" and "(optional)".
  - Lines with no quantity: "salt to taste".
- **`units.dart`:** units by dimension (mass, volume, count) and conversions within a dimension.
- **`scaler.dart`:** scales a recipe to a new number of servings and prints friendly fractions (0.333 → "⅓", 1.5 → "1 ½").

**c. Library and recipe page**
- **Routes:** the recipe page `/recipe/:id`, the editor `/recipe/:id/edit` and `/recipe/new` sit on the **root** navigator, so they cover the tabs and can be opened from any tab (Plan uses them in 1c).
- **Library tab:**
  - search field;
  - filter chips: Favorites, cuisine, method, meal type, max time;
  - a 2-column grid: square photo, title, total time and a heart; a placeholder tile when there's no photo (cuisine color + first letter). The owner reviews this on the phone and can ask for 3 columns;
  - an empty state with a "Load sample recipes" button (see e);
  - a FAB "+": New recipe; "From a link" disabled with "Phase 1b"; "From a photo" disabled with "Phase 2".
- **Recipe page:**
  - cover photo, title, tag chips, times row (prep/cook/total);
  - servings stepper that rescales the ingredients;
  - variant toggle (wrapping chips, L-012);
  - ingredients grouped, steps with photos and timer labels, advance prep, freezing/storage, notes, comments (add/delete);
  - app bar: favorite, rating stars, menu (Edit, Delete with Undo SnackBar `persist: false`, L-005);
  - "Add to plan", disabled until 1c;
  - cook mode: big step text with the screen kept on (`wakelock_plus`).

**d. Recipe editor**
- **Quick fields:** title, photo (camera or gallery via image_picker with `maxWidth: 1600`, `imageQuality: 85`, copied into `<app documents>/photos/<uuid>.jpg`; only the relative path is stored), servings, times, effort, tags (chips per kind, plus "add your own").
- **Ingredients:** one multi-line box, one line per ingredient, parsed live with a preview of what was understood. Lines starting with "For the sauce:" make a group.
- **Steps:** rows with text, an optional photo, an optional timer and a variant. "Paste steps" splits pasted text into rows.
- **Optional sections, collapsed by default:** variants (name, method tag, own times), advance prep (lead time + notes), storage/freezing, cost per serving, tools, notes, "Don't auto-plan".
- **Before the first text-entry screen:** add `KeyboardFocusGuard` (L-010) and a `showAppSheet` helper (L-012) in `lib/features/common/`, and the `showSnack` helper (L-005).

**e. Sample data, check, hand off**
- **`lib/data/seed/sample_recipes.dart`:** about 25 varied, realistic recipes (several cuisines and methods, quick and slow, some with variants such as oven/air fryer, some with advance prep), loaded from the Library's empty state. Phase 1c's planner needs them too.
- **Checks:** widget tests for library → recipe page → editor at the phone's size; `dart format`; analyze; test; release APK; check every new screen on the phone-matched emulator in light and dark mode.
- **Hand off:** update the docs, write the PR text below, commit, and ask the owner to publish the branch, open the PR, test on the phone and merge.

---

## Owner to-dos
- Push (VS Code Sync).
- Plug in the phone with Auto Blocker off so Claude can install the app.
- Back up `B:\Personal\MealPlanner_Keys\`.

---

## How to check screens without the phone
1. Start the emulator in the background: `"$LOCALAPPDATA/Android/Sdk/emulator/emulator.exe" -avd Medium_Phone_API_36.1`.
2. Wait until `adb shell getprop sys.boot_completed` prints 1.
3. **Make it match the phone** (L-012). As of session 1 these were already set (`wm size` and `wm density` show the overrides). Re-run them if a screenshot isn't 1080×2340 or shows the gesture bar:
   - `adb shell wm size 1080x2340`
   - `adb shell wm density 450`
   - `adb shell cmd overlay enable com.android.internal.systemui.navbar.threebutton`
   - `adb shell settings put secure stylus_handwriting_enabled 0` (L-011)
4. Build and install: `flutter build apk --release`, then `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-release.apk`.
5. Launch: `adb shell monkey -p com.personal.meal_planner -c android.intent.category.LAUNCHER 1`.
6. Screenshot: `adb exec-out screencap -p > scratch/shot.png` (`scratch/` is git-ignored).
7. Drive it:
   - `adb shell input tap X Y` (pixels on the 1080×2340 screen; dp × 2.8125 = px). The bottom-nav labels sit at y ≈ 2090; tab x centers are about 108, 324, 540, 756 and 972.
   - `input text "word%sword"` (`%s` is a space);
   - dark mode: `adb shell "cmd uimode night yes"`.
8. Which app is in front: `adb shell dumpsys activity activities | grep -m1 topResumedActivity`.
9. When the phone and the emulator are both connected, pass `-s R5GL40DL5CR` (phone) or `-s emulator-5554` to adb, and `-d` with the same ID to `flutter run`.

## Environment notes
- Windows 11. Flutter 3.38.7 at `B:\MoreApps\Flutter\flutter` (on PATH), Dart 3.10.7, Java 17 (Eclipse Adoptium), Android SDK at `%LOCALAPPDATA%\Android\Sdk` (platforms 34 and 36, build-tools 36.1.0). **Shared with Reminders: don't `flutter upgrade`.** The app targets SDK 36 (Android 16), so predictive back applies (L-014).
- adb isn't on PATH: `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`. To check an APK's signer, use `build-tools/36.1.0/apksigner.bat verify --print-certs <apk>` (L-015).
- Phone: Galaxy S25 FE, model `SM-S731U1`, adb serial `R5GL40DL5CR`, Android 16 / One UI 8. 1080×2340 px at density 450 = **384×832 dp**, **3-button navigation**. USB debugging is already on (set up for Reminders); Auto Blocker must be off to install (L-013).
- Emulator: `Medium_Phone_API_36.1` (x86_64 Google Play image), set up to match the phone. The Reminders app is installed on it too, so leaving this app shows Reminders.
- `flutter doctor` warns about cmdline-tools and licenses. That's harmless (L-001). Gradle cache trouble: L-002. Git commits: Bash with a heredoc (L-003).
- Python 3.10 is installed (handy for one-off data prep, e.g. trimming the USDA datasets in Phases 2 and 4). Node and the `gh` CLI aren't installed.
