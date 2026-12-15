# Progress & handoff

Updated at the end of every working session. Newest status first. Read it
together with `DECISIONS.md` and `LESSONS.md`. These docs are meant to be
enough on their own: you shouldn't need an earlier session's transcript.

---

## Status as of 2026-12-14 (end of session 1)

| Phase | State |
|---|---|
| 0a. Git repo + project docs | ✅ Done, pushed (commit `48de9c6`) |
| 0b. Flutter project, signing, app shell | ✅ Done on `main` (commit `3613868`). Checked on the emulator. **Not pushed yet, not on the phone yet.** |
| 1a. Recipe library | 🟡 **Halfway, on branch `phase-1a-recipe-library`.** Part 1 done (commit `2842c72`): database, repositories, providers, ingredient parsing, 52 tests. **Next: the screens** (steps c–e below). |
| 1b–1g, 2–5 | Not started |

**Git state:**
- Local `main` = `3613868`, which is 1 commit ahead of `origin/main`: the owner hasn't pushed Phase 0b yet.
- Branch `phase-1a-recipe-library` (current) = `main` + `2842c72` + this handoff commit. Not published.
- Claude never pushes (D-011).

**Health (on the branch):**
- `flutter analyze` is clean.
- `flutter test` passes **56 tests**:
  - 4 app smoke tests (`test/app_smoke_test.dart`);
  - 36 domain tests (`test/domain/`);
  - 16 repository tests on an in-memory SQLite (`test/data/`).
- `flutter build apk --release` succeeds (49.3 MB) with all the new native packages (L-008).
- The UI hasn't changed since Phase 0b: the 5 tabs are still placeholders. Nothing from part 1 is on screen yet.

---

### Done in session 1

**Planning and Phase 0** (details in DECISIONS D-001 to D-017):
- Approved plan: `docs/PLAN.md`. The owner added presets and exclusions (D-009), several timers (D-010), and GitHub plus docs tracking (D-011 to D-013).
- App ID `com.personal.meal_planner`. The signing key is in `B:/Personal/MealPlanner_Keys/` (D-003). A 5-tab go_router shell; back on a side tab goes to Plan (D-017). An Android 16 back-button bug was found on the emulator and fixed (L-014).

**Phase 1a, part 1** (commit `2842c72`):
- **Packages:** drift 2.31.0, drift_flutter 0.2.8, path_provider, image_picker 1.2.3, wakelock_plus 1.6.1, path; dev drift_dev and build_runner. Newer versions are held back by this SDK; that's fine. **Code generation needs `--force-jit`** (L-016).
- **Schema v1** (`lib/data/db/tables.dart`):
  - `SyncedRow` tables (UUID key, timestamps, soft delete): profiles, recipes, tags, ingredients (canonical names), comments, likes.
  - `RecipeChild` tables (replaced on save, D-018): recipe_variants, recipe_steps, recipe_ingredients, recipe_tools. `recipe_tags` uses a composite key.
  - `onCreate` seeds the "Me" profile and the starter tags (`lib/data/seed/tags.dart`: 35 cuisines, 12 methods, 4 meal types, 9 courses, 7 diets). `beforeOpen` turns foreign keys on. Conventions: D-020.
- **Repositories, providers, photos:** see the file map and "APIs for the screens" below. Search uses LIKE, not FTS5 (D-019).
- **Domain:**
  - the ingredient line parser (quantities, fractions, ranges, units, notes, optional, headings);
  - units with conversions;
  - scaling and amount formatting;
  - durations;
  - ingredient text ⇄ drafts;
  - pasted steps.

### File map (`lib/`)
| File | What it is |
|---|---|
| `main.dart` | `ProviderScope` → `MealPlannerApp`. **Doesn't override `documentsDirProvider` yet** (step c1). |
| `app/app.dart` | `MealPlannerApp(dynamicColor:)`, one `GoRouter` per instance, wallpaper seed color (fallback `0xFF3B7A57`), `buildTheme()`. |
| `app/router.dart` | `Paths` + `buildRouter()`: `StatefulShellRoute.indexedStack`, one branch per tab. |
| `app/home_shell.dart` | Bottom `NavigationBar`. `PopScope` + a `NavigationNotification` listener: back on a side tab → Plan (D-017, L-014). Keep the listener. |
| `features/common/coming_soon.dart` | Placeholder body. |
| `features/<tab>/<tab>_screen.dart` | Placeholder screens for plan, library, shopping, pantry and more. |
| `data/db/tables.dart` | All tables, the `SyncedRow`/`RecipeChild` mixins, `newId()` (UUID v4). |
| `data/db/database.dart` | `AppDatabase([QueryExecutor?])`: the default is the file `meal_planner` via `driftDatabase`; tests pass `NativeDatabase.memory()`. `schemaVersion` 1, seeding, foreign keys. Re-exports `newId`. |
| `data/db/database.g.dart` | Generated (committed, D-020). Row classes `Recipe`, `Tag`, `RecipeStep` (text is in `body`), `RecipeIngredient`, `RecipeVariant`, `RecipeTool`, `Comment`, `Like`, `Profile`, `Ingredient`, plus `…Companion`s. |
| `data/seed/tags.dart` | `seedTags`: kind → names. |
| `data/repositories/recipe_models.dart` | `LibraryFilter` (`search`, `tags` by kind, `maxMinutes`, `favoritesOnly`, `toggleTag`, `hasTag`, `isEmpty`, `copyWith`), `RecipeCard`, `RecipeDetail` (`totalMinutes`, `tagsOf(kind)`, `stepsFor(variantId)`, `toDraft()`). |
| `data/repositories/recipe_repository.dart` | `RecipeRepository`: `watchLibrary(filter)`, `watchCount()`, `watchRecipe(id)` (live, including comments; null once deleted), `loadRecipe`, `saveRecipe(RecipeDraft) → id`, `setFavorite`, `setRating`, `delete`/`restore` (soft), `addComment`/`deleteComment`, `meId()`. |
| `data/repositories/tag_repository.dart` | `TagRepository`: `watchTags()` (by kind, then name), `addTag(kind, name)` (reuses an existing tag with the same name in any case). |
| `data/photos/photo_store.dart` | `PhotoStore(root)`: `import(sourcePath) → 'photos/<uuid>.jpg'`, `file(rel)`, `delete(rel)`. |
| `data/providers.dart` | All Riverpod providers (below). Re-exports the database and repositories. |
| `domain/recipes/recipe_enums.dart` | `RecipeVisibility`, `Effort` (`.label`), `RecipeSource`, `TagKind` (`.label`; order: cuisine, method, mealType, course, diet, custom). |
| `domain/recipes/recipe_draft.dart` | `RecipeDraft`, `VariantDraft`, `StepDraft`, `IngredientDraft`; `effectiveTotalMinutes(total, prep, cook)`. |
| `domain/recipes/ingredient_text.dart` | `ingredientDraftsFromText(text, newId:, keepIds:)`, `ingredientTextFromDrafts(list)`, `stepTextsFromPaste(text)`. |
| `domain/ingredients/ingredient_line_parser.dart` | `parseIngredientLine(s)` → `HeadingLine` / `IngredientLine` (`quantity`, `quantityMax`, `unit` key, `name`, `note`, `optional`, `raw`). Capital `T` = tbsp, small `t` = tsp. |
| `domain/ingredients/units.dart` | `units`, `unitByKey`, `unitFromWord`, `convert` (within mass or volume; count units only convert to themselves). Keys are permanent (D-020). |
| `domain/ingredients/scaler.dart` | `scaleFactor(base, target)`, `formatQuantity` (fractions; decimals for metric), `formatAmount`, `formatIngredient` ("1½ cups flour"). |
| `domain/format/durations.dart` | `formatMinutes` ("1 h 15 min"), `formatSeconds`. |

**Providers** (`lib/data/providers.dart`):
- `databaseProvider`: override in tests with `AppDatabase(NativeDatabase.memory())`.
- `documentsDirProvider`: **must** be overridden, in `main()` and in tests.
- `photoStoreProvider`, `recipeRepositoryProvider`, `tagRepositoryProvider`.
- `tagsProvider` (stream).
- `libraryFilterProvider`, a `NotifierProvider` with `set(filter)` and `clear()`.
- `libraryProvider` (stream of `RecipeCard`s for the current filter).
- `recipeCountProvider`.
- `recipeProvider(id)`: `StreamProvider.autoDispose.family`.

**Riverpod 3 notes:** `StateProvider` only exists in `legacy.dart`, so use `Notifier`. Failed providers retry automatically.

---

## Next steps

### 1. Owner (whenever convenient; doesn't block Claude)
- **Push `main`:** in VS Code's terminal, `git push origin main`. The Sync button pushes the *current* branch, which is the Phase 1a branch. Push `main` before publishing the Phase 1a branch, so its PR only shows Phase 1a.
- **Install on the phone:** plug it in with **Auto Blocker off** (L-013) and tell Claude.
- **Back up `B:\Personal\MealPlanner_Keys\`** (Google Drive or USB).

### 2. Claude: finish Phase 1a on branch `phase-1a-recipe-library`
Stay on this branch (`git switch phase-1a-recipe-library` if needed). After each step: `dart format lib test`, analyze clean, tests pass, commit.

**c. App wiring, library and recipe page**
1. **`main()`:** `WidgetsFlutterBinding.ensureInitialized()`, then `final docs = await getApplicationDocumentsDirectory()`, then `ProviderScope(overrides: [documentsDirProvider.overrideWithValue(docs)], …)`. Update `test/app_smoke_test.dart`'s `pumpApp`: override `databaseProvider` with an in-memory DB and `documentsDirProvider` with a temp folder.
   - **Watch out (unverified):** drift streams in widget tests can leave "A Timer is still pending" after the test. If that happens, pump an empty widget at the end and close the DB, then check drift's testing docs in the pub cache.
2. **Common helpers in `lib/features/common/`:**
   - `showSnack` (always `persist: false` when it has an action, L-005);
   - `showAppSheet` (`SafeArea(top: false)`, L-012);
   - `KeyboardFocusGuard` in `MaterialApp.router(builder: …)` (L-010; Reminders' `lib/app/keyboard_focus_guard.dart` is the working model);
   - `RecipePhoto`: shows `photoStore.file(rel)` with `cacheWidth`, or a placeholder tile colored by cuisine with the title's first letter.
3. **Routes:**
   - `/recipe/new`, `/recipe/:id` and `/recipe/:id/edit` go on the **root** navigator, so they cover the tabs and Plan can open them in 1c. Give `GoRouter` a root `navigatorKey` and the routes `parentNavigatorKey: rootKey`.
   - Check that back from the recipe page returns to the tab, and that back on Plan still exits (L-014 test pattern).
4. **Library tab:**
   - **Top:** a search field (debounced about 250 ms → `libraryFilterProvider`), and a chip row: Favorites, Max time (15/30/45/60 min), Cuisine…, Method…, Meal…. Each "…" chip opens a sheet with FilterChips from `tagsProvider`. A "Clear" chip shows when the filter isn't empty.
   - **Grid:** 2 columns: square `RecipePhoto`, title (2 lines), total time and a heart. Tap opens `/recipe/:id`; tapping the heart toggles the favorite.
   - **Empty states:** with no recipes at all, "Add your first recipe" plus **Load sample recipes** (step e). With no matches, "No recipes match" plus Clear filters.
   - **FAB "+":** a sheet with New recipe → `/recipe/new`; From a link (disabled, "Phase 1b"); From a photo (disabled, "Phase 2").
5. **Recipe page (`/recipe/:id`, watches `recipeProvider(id)`):**
   - **Header:** cover photo (or placeholder), title, description, tag chips; a times row with prep, cook, total and effort.
   - **Servings stepper:** a local state that defaults to `recipe.servings`. Ingredients show `formatIngredient(…, factor: scaleFactor(base, chosen))`, grouped by `groupName`, with notes in grey.
   - **Variants:** wrapping ChoiceChips when the recipe has some. They pick the `stepsFor(id)` list and that variant's times.
   - **Steps:** numbered, with a photo and the timer length (timers come in 1f).
   - **Collapsible sections:** advance prep (`formatMinutes(leadTimeMinutes)` ahead), storage/freezing (fridge/freezer days, instructions), tools, notes, source link.
   - **Comments:** a list plus an add field; delete with Undo.
   - **App bar:** a favorite toggle; rating stars (tap the same star to clear); a menu with Edit, Cook mode and Delete. Delete pops the page and shows "Deleted" with Undo → `restore`.
   - "Add to plan": a disabled button, "Phase 1c".
6. **Cook mode:** a full-screen route with one step per page in large text (PageView), the variant chosen on the recipe page, and `WakelockPlus.enable()` on open / `disable()` on close.

**d. Recipe editor (`/recipe/new`, `/recipe/:id/edit`)**
- **Form state:** a `RecipeDraft` → controllers. Save calls `saveRecipe`, then routes to `/recipe/:id`, replacing the editor. When nothing changed, back just closes; with unsaved changes it asks first.
- **Top section, always open:**
  - title (required);
  - cover photo: camera or gallery via `ImagePicker().pickImage(source:, maxWidth: 1600, imageQuality: 85)`, then `photoStore.import(path)`. Removing it clears the field; the file is deleted on save;
  - servings stepper; prep, cook and optional total minutes; effort (chips);
  - tag pickers by kind (FilterChips from `tagsProvider`, plus "Add…" → `TagRepository.addTag`).
- **Ingredients:** one multi-line text field (`ingredientTextFromDrafts` when editing). Under it, a live preview of `ingredientDraftsFromText(...)`, each line as "amount · name · note" so mistakes show. Pass `keepIds` (raw text → old id).
- **Steps:**
  - reorderable rows, each with text, an optional photo, an optional timer (minutes) and a variant dropdown;
  - "Paste steps" (`stepTextsFromPaste`) appends rows.
- **Collapsed "More" sections:**
  - variants (name, method tag, own times);
  - advance prep (lead time + notes);
  - storage (fridge days, freezer days, freezing and reheating instructions);
  - cost per serving;
  - tools (comma separated);
  - notes and description;
  - "Don't auto-plan" (sets `autoPlan: false`, D-009).

**e. Sample recipes, checks, hand off**
- **`lib/data/seed/sample_recipes.dart`:** about 25 realistic recipes, each with title, tags by name, servings, times, effort, an ingredient text block and steps. Include: several cuisines and methods; quick (≤ 20 min) and slow ones; 2–3 with Oven/Air fryer variants; 2–3 with advance prep (marinate overnight, thaw); breakfast, lunch, dinner and snack. `loadSampleRecipes(repo, tags)` maps tag names → ids (`addTag` creates missing ones) and saves each through `saveRecipe`. The Library's empty state calls it. Phase 1c's planner needs these recipes too.
- **Widget tests at the phone's size:**
  - library with samples → open a recipe → change servings → amounts change;
  - editor: type a recipe, save, see it in the grid;
  - search and filter;
  - delete + Undo.
- **Release APK.** On the phone-matched emulator, check every new screen in light and dark mode, including the sheets above the 3-button bar and the keyboard (L-010).
- **Docs:** PROGRESS (fill in the PR text below), new decisions and lessons, CLAUDE.md "Current phase". Commit, then ask the owner to push `main` (if not yet), publish the branch, open the PR, test on the phone and merge.

### Draft PR text for Phase 1a (finish when 1a is done)
**Title:** Phase 1a: recipe library (database, library grid, recipe page, editor)

**Description:**
```
Adds the recipe library: the first part of the core loop.

- Local database (Drift, schema v1) ready for sharing later: recipes, tags,
  cooking-method variants, steps, ingredients, tools, comments
- Ingredient lines are understood as typed ("1½ cups flour, sifted") and
  rescale with the servings stepper
- Library: photo grid, search over titles and ingredients, filters
  (favorites, max time, cuisine, method, meal)
- Recipe page: servings scaling, variants, advance prep, storage, comments,
  rating, favorite, cook mode (screen stays on)
- Recipe editor with photos (camera or gallery)
- ~25 sample recipes to try it out
- <N> tests

Test on the phone: load the sample recipes, open a few, change servings,
add a recipe of your own with a photo, search and filter.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
```

---

## Owner to-dos
- `git push origin main` (Phase 0b isn't on GitHub yet).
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

The emulator currently has the Phase 0b build (the Reminders app is installed there too, so leaving this app shows Reminders).

## Environment notes
- Windows 11. Flutter 3.38.7 at `B:\MoreApps\Flutter\flutter` (on PATH), Dart 3.10.7, Java 17 (Eclipse Adoptium), Android SDK at `%LOCALAPPDATA%\Android\Sdk` (platforms 34 and 36, build-tools 36.1.0). **Shared with Reminders: don't `flutter upgrade`.** The app targets SDK 36 (Android 16), so predictive back applies (L-014).
- **Code generation:** `dart run build_runner build --force-jit` (L-016).
- **Tests with the database** use `NativeDatabase.memory()`. On Windows, sqlite3 2.9.4 falls back to the system's `winsqlite3.dll` when there's no `sqlite3.dll`, so no setup is needed.
- adb isn't on PATH: `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`. To check an APK's signer, use `build-tools/36.1.0/apksigner.bat verify --print-certs <apk>` (L-015).
- Phone: Galaxy S25 FE, model `SM-S731U1`, adb serial `R5GL40DL5CR`, Android 16 / One UI 8. 1080×2340 px at density 450 = **384×832 dp**, **3-button navigation**. USB debugging is already on (set up for Reminders); Auto Blocker must be off to install (L-013).
- Emulator: `Medium_Phone_API_36.1` (x86_64 Google Play image), set up to match the phone.
- `flutter doctor` warns about cmdline-tools and licenses. That's harmless (L-001). Gradle cache trouble: L-002. Git commits: Bash with a heredoc (L-003).
- Python 3.10 is installed (handy for one-off data prep, e.g. trimming the USDA datasets in Phases 2 and 4). Node and the `gh` CLI aren't installed.
