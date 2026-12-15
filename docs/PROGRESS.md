# Progress & handoff

Updated at the end of every working session. Newest status first. Read it
together with `DECISIONS.md` and `LESSONS.md`. These docs are meant to be
enough on their own: you shouldn't need an earlier session's transcript.

---

## Status as of 2026-12-14 (end of session 2)

| Phase | State |
|---|---|
| 0a. Git repo + project docs | ✅ Done, pushed (commit `48de9c6`) |
| 0b. Flutter project, signing, app shell | ✅ Done on `main` (commit `3613868`). **Not pushed yet, not on the phone yet.** |
| 1a. Recipe library | 🟡 **All the code is written; it isn't verified yet.** Part 1 (commit `2842c72`): database, repositories, parsing. Part 2 (session 2, the "Phase 1a part 2" commit): every screen, plus the sample recipes. `flutter analyze` is clean. **Still to do:** widget tests, the APK build, the emulator check, the PR (see "Next steps"). |
| 1b–1g, 2–5 | Not started |

**Git state:**
- Local `main` = `3613868`, 1 commit ahead of `origin/main`: the owner hasn't pushed Phase 0b.
- Branch `phase-1a-recipe-library` (current) tracks `origin/phase-1a-recipe-library`, so the owner has published it at some point. Session 2's commits are local only.
- Claude never pushes (D-011). **Push `main` before opening the PR**, or the PR will also show Phase 0b.

**Health (on the branch, end of session 2):**
- `flutter analyze`: clean.
- `flutter test test/app_smoke_test.dart`: **1 passed, 3 failed, in 10 minutes.** These are the first tests to run drift inside widget tests. The domain and repository tests (52) didn't change. Only the last 30 lines of output were kept (L-019). They show the last test failing in `pumpApp` (`tester.view.physicalSize = …`): `KeyboardFocusGuard.didChangeMetrics` of an **earlier test's app, already torn down**, calls `View.maybeOf(context)` on a deactivated element. Since the run took 10 minutes, one test probably hung until flutter_test's 10-minute limit, and its app was never cleaned up, so later tests tripped over it. Step 2a below starts here.
- The new widget tests (library, editor, samples) are **not written yet**.
- No APK built since part 1, and nothing checked on the emulator yet.

---

### Done in session 2 (Phase 1a part 2: screens)
All code is formatted and analyze-clean. Decisions made along the way: **D-021** (sample recipes) and **D-022** (UI choices). New lesson: **L-018** (snackbar vs "+" button).

| File | What it is |
|---|---|
| `main.dart` | Resolves `getApplicationDocumentsDirectory()` and overrides `documentsDirProvider`. |
| `app/app.dart` | `MaterialApp.router(builder:)` wraps every route in `KeyboardFocusGuard`. |
| `app/keyboard_focus_guard.dart` | Copied from Reminders (L-010). |
| `app/router.dart` | `Paths.newRecipe`, `Paths.recipe(id)`, `Paths.editRecipe(id)`, `Paths.cook(id, variantId:, servings:)` (query params). The recipe routes are **top-level** GoRoutes, so they open on the root navigator above the tabs (D-022). `/recipe/new` is listed before `/recipe/:id`. |
| `app/home_shell.dart` | Now also shows the Library's "+" (`LibraryFab`) when tab 1 is open (L-018). |
| `features/common/sheets.dart` | `unfocus()`; `showAppSheet` (unfocuses first, root navigator, drag handle, `SafeArea(top: false)`); `SheetScaffold` (title row plus scrolling content, at most ¾ of the screen high); `askText` (a one-line text dialog). |
| `features/common/snack.dart` | `showSnack(context, …)` and `showSnackOn(messenger, …)`, for use after a pop. Always `persist: false` (L-005). |
| `features/common/recipe_photo.dart` | `RecipePhoto(path, title, colorKey)`: `Image.file` decoded at 2× the box width, or a placeholder tinted by a hash of the cuisine, showing the title's first letter. |
| `features/common/tag_picker.dart` | `showTagPicker(kind, isSelected, onToggle, canAdd)` (a sheet of FilterChips, live) and `addTagInteractive`. Used by both the library filters and the editor. |
| `features/library/library_screen.dart` | Search (250 ms debounce), the chip row (Favorites, Time sheet, Cuisine/Method/Meal tag sheets), a results line with "Clear filters", a 2-column grid (`mainAxisExtent` computed from the width and text scale), empty states (first recipe or samples; no matches), the ⋮ menu (load or remove samples, with Undo), and `LibraryFab` with a sheet: New recipe; From a link (disabled, 1b); From a photo (disabled, Phase 2). |
| `features/recipe/recipe_screen.dart` | The recipe page. A `SliverAppBar`, 280 dp tall when there's a photo, with white icons over a top gradient until collapsed; the title shows in the bar once scrolled. Then title, description, stars, tag chips, facts (prep/cook/total/effort/cost), the advance-prep card, variant ChoiceChips, Cook and a disabled "Add to plan" (1c), ingredients with a servings stepper and "Back to N", steps, folded storage/tools/notes/source (tap the source to copy it), and comments. The ⋮ menu: Edit, Cook mode, Delete (pops, then deletes, with Undo). `formatDays`, `formatCents`. |
| `features/recipe/recipe_parts.dart` | `MutedText`, `RatingStars`, `FactsRow`, `AdvancePrepCard`, `ServingsStepper`, `IngredientList` (`large:` for cook mode), `StepList`, `TimerLabel`, `InfoSection`, `CommentsSection`. |
| `features/recipe/cook_mode_screen.dart` | A PageView: an ingredients page (scaled), then one step per page in headlineSmall, a progress bar, Back/Next/Done. Wakelock is on while open (best effort; errors are ignored). |
| `features/recipe_edit/recipe_editor_screen.dart` | The editor. Form ⇄ `RecipeDraft` (`_fill`, `_draft`); unsaved changes = the JSON `_snapshot()` differs from the one taken at load or save. `PopScope(canPop: false)` asks "Discard changes?". Save: a new recipe goes to `pushReplacement(Paths.recipe(id))`, an edit pops. Photos are copied in as they're picked (`_newPhotos`): those no longer used are deleted on save, and new ones on discard. A `SliverReorderableList` of steps (drag handle, ⋮ menu: photo, timer, cooking method, delete with Undo), "Paste steps" (a dialog prefilled from the clipboard), and folded sections: cooking methods (variants), advance prep (chips: none/1 h/4 h/8 h/overnight/1 day/2 days), storage, description/notes/source, cost/tools/auto-plan. |
| `features/recipe_edit/editor_parts.dart` | `StepEdit`, `VariantEdit` (controllers), `SectionHeader`, `NumberField`, `CoverPhotoBox` (96 dp square next to the name), `PhotoChoiceSheet`, `IngredientsField` (with the live "Read as" preview), `StepTile`, `StepMenuSheet`, `PasteStepsDialog`, `VariantCard`, `FoldSection`. |
| `data/seed/sample_recipes.dart` | 25 recipes and `loadSampleRecipes(recipes, tags) → count added` (skips titles already there, D-021). 5 have variants (sheet-pan chicken, salmon, potatoes: Oven/Air fryer; chili: Stovetop/Slow cooker; pulled pork: Slow cooker/Instant Pot). 4 have advance prep (overnight oats, tikka masala, salmon thawing, bulgogi). |
| `data/repositories/recipe_repository.dart` | New: `restoreComment`, `sampleTitles`, `deleteSamples → ids`, `restoreAll(ids)`. |
| `domain/recipes/recipe_enums.dart` | `RecipeSource.sample` added (stored by name, no migration). |
| `test/helpers.dart` | `testDatabase()` (in-memory, **`closeStreamsSynchronously: true`**, so drift streams leave no timers in widget tests), `pumpApp(tester, {db})` (384×832 dp, status bar plus a 48 dp nav bar, in-memory DB, temp documents folder; returns the DB), `addRecipe(db, title, ingredients:, steps:, servings:, tagIds:)`, `navTab`, `visibleTitle`, `fieldWithHint`, `fieldLabelled`, `recordBackHandling` (L-014), `pressBack`. |
| `test/app_smoke_test.dart` | The 4 old tests, now using `helpers.dart`. |

---

## Next steps

### 1. Owner (whenever convenient; doesn't block Claude)
- **Push `main`:** in VS Code's terminal, `git push origin main`. Do this before opening the Phase 1a PR, so it only shows Phase 1a.
- **Install on the phone:** plug it in with **Auto Blocker off** (L-013) and tell Claude.
- **Back up `B:\Personal\MealPlanner_Keys\`**.

### 2. Claude: finish Phase 1a on branch `phase-1a-recipe-library`
After each step: `dart format lib test`, analyze clean, tests pass, commit.

**a. Get the existing tests green.** Run the 4 smoke tests **one at a time and without `| tail`** (L-019), e.g. `flutter test test/app_smoke_test.dart --plain-name "opens on the Plan tab"`, to see which one hangs and why. Also make `KeyboardFocusGuard.didChangeMetrics` start with `if (!mounted) return;` (a guard must never touch a dead context), but that only hides the fallout, not the hang. Session 2 ended right after rewriting `test/app_smoke_test.dart` to use `pumpApp` with a real (in-memory) database, so drift now runs inside widget tests for the first time. If something hangs or fails, the suspects, most likely first:
- drift futures not completing under the test's fake async. Try `await tester.runAsync(...)` around the DB work, or see drift's testing docs in `%LOCALAPPDATA%/Pub/Cache/hosted/pub.dev/drift-2.31.0/`;
- `addTearDown(database.close)` in `pumpApp` running while the widget tree still listens. Try `await tester.pumpWidget(const SizedBox())` before closing;
- Riverpod 3 retrying a failed provider on a timer ("A Timer is still pending"). Find the provider's error first.
Write down whatever turns out to be needed as a lesson (L-019).

**b. Write the widget tests** (all through `pumpApp`, at the phone's size):
- `test/data/sample_recipes_test.dart` (plain `test`, in-memory DB): loads 25; a second load adds 0; every sample has a meal-type tag; every ingredient line has a name, and lines starting with a digit have a quantity; every recipe with variants has steps for each; `deleteSamples` then `restoreAll` round-trips.
- `test/features/library_test.dart`:
  - empty library → "Add your first recipe" → **Load sample recipes** → tiles appear, plus the snackbar "Added 25 sample recipes";
  - `addRecipe(db, 'Test', ingredients: '1 cup flour\n2 eggs', servings: 2)` → open it → tap "More servings" → `find.text('2 cups flour', findRichText: true)`;
  - search "tomato" (then `pump(300 ms)` for the debounce) narrows the grid; the Favorites chip; a Meal sheet → Breakfast; "Clear filters";
  - delete from the recipe page's ⋮ menu → back on the library → "Undo" restores it;
  - back from the recipe page returns to the Library tab, and `recordBackHandling` reports `true` while the recipe page is open.
- `test/features/editor_test.dart`:
  - "+" → New recipe → type a name (`fieldLabelled('Recipe name')`), ingredients (`fieldWithHint('One per line')`; the "Read as" preview appears) and a step (`fieldWithHint('What to do')`) → Save → the recipe page shows them → back → the tile is in the grid;
  - Save with no name shows "Give the recipe a name";
  - back with changes → "Discard changes?" → Keep editing / Discard; back with no changes closes at once;
  - edit an existing recipe's name → Save → the page shows the new name.

**c. Release APK and emulator check.** `flutter build apk --release` (judge it by "√ Built", L-008). On the phone-matched emulator ("How to check screens" below), in light and dark mode, check:
- the library grid, chip sheets and empty states;
- the recipe page with and without a photo (the white icons over the photo, the title appearing once collapsed);
- the editor: the keyboard, Enter in a step going to the next step, dragging steps, sheets clearing the 3-button bar, and the keyboard not popping back up after a sheet closes (L-010);
- cook mode;
- the Undo snackbar pushing the "+" up (L-018).
Camera and gallery picking can only really be tested on the phone.

**d. Docs and hand-off.** Update PROGRESS (fill in `<N>` tests in the PR text below), CLAUDE.md "Current phase", and any new lessons. Commit, then give the owner the PR text and ask them to push `main`, sync the branch, open the PR, test on the phone and merge.

### Unverified spots to watch (written without running the UI)
- `SliverReorderableList` with TextFields inside: the steps deliberately have no FocusNodes (the drag proxy rebuilds the tile). A new step is focused through `autofocus`, which a post-frame callback clears.
- Step boxes use `keyboardType: text` with `maxLines: null` and `textInputAction: next`, so they wrap but Enter moves on. Check that Gboard really shows "next".
- `image_picker`: Android can kill the app while the camera is open (`retrieveLostData` isn't handled). Fine for now; note it if it happens on the phone.
- `formatCents` uses `NumberFormat.simpleCurrency()` with the default locale (en_US → "$").
- Photos left behind if the app is killed mid-edit aren't cleaned up. A sweep could come with backup (1g).

### Draft PR text for Phase 1a (finish when 1a is done)
**Title:** Phase 1a: recipe library (database, library grid, recipe page, editor)

**Description:**
```
Adds the recipe library: the first part of the core loop.

- Local database (Drift, schema v1) ready for sharing later: recipes, tags,
  cooking-method variants, steps, ingredients, tools, comments
- Ingredient lines are understood as typed ("1½ cups flour, sifted"), with a
  live preview in the editor, and rescale with the servings stepper
- Library: photo grid, search over titles and ingredients, filters
  (favorites, max time, cuisine, method, meal)
- Recipe page: servings scaling, cooking-method variants, advance prep,
  storage, comments, rating, favorite, cook mode (screen stays on)
- Recipe editor with photos (camera or gallery), reorderable steps with
  timers, paste-in steps
- 25 sample recipes to try it out, removable in one go
- <N> tests

Test on the phone: load the sample recipes, open a few, change servings,
try cook mode, add a recipe of your own with a photo, search and filter,
delete one and undo.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
```

---

## Owner to-dos
- `git push origin main` (Phase 0b isn't on GitHub yet).
- Plug in the phone with Auto Blocker off so Claude can install the app.
- Back up `B:\Personal\MealPlanner_Keys\`.

---

## File map from part 1 (`lib/`), still accurate
| File | What it is |
|---|---|
| `app/app.dart` | `MealPlannerApp(dynamicColor:)`, one `GoRouter` per instance, wallpaper seed color (fallback `0xFF3B7A57`), `buildTheme()`. |
| `features/common/coming_soon.dart` | Placeholder body (Plan, Shopping, Pantry, More still use it). |
| `data/db/tables.dart` | All tables, the `SyncedRow`/`RecipeChild` mixins, `newId()` (UUID v4). |
| `data/db/database.dart` | `AppDatabase([QueryExecutor?])`: the default is the file `meal_planner`; tests pass an in-memory one. `schemaVersion` 1, seeding, foreign keys. |
| `data/db/database.g.dart` | Generated (committed). Row classes `Recipe`, `Tag`, `RecipeStep` (text in `body`), `RecipeIngredient`, `RecipeVariant`, `RecipeTool`, `Comment`, `Like`, `Profile`, `Ingredient`. |
| `data/seed/tags.dart` | `seedTags`: kind → names. |
| `data/repositories/recipe_models.dart` | `LibraryFilter`, `RecipeCard`, `RecipeDetail` (`totalMinutes`, `tagsOf`, `stepsFor(variantId)`, `toDraft()`). |
| `data/repositories/recipe_repository.dart` | `watchLibrary`, `watchCount`, `watchRecipe`, `loadRecipe`, `saveRecipe`, `setFavorite`, `setRating`, `delete`/`restore`, comments, samples, `meId`. |
| `data/repositories/tag_repository.dart` | `watchTags()`, `addTag(kind, name)` (reuses an existing tag in any case). |
| `data/photos/photo_store.dart` | `PhotoStore(root)`: `import(path) → 'photos/<uuid>.jpg'`, `file(rel)`, `delete(rel)`. |
| `data/providers.dart` | `databaseProvider`, `documentsDirProvider` (must be overridden), `photoStoreProvider`, `recipeRepositoryProvider`, `tagRepositoryProvider`, `tagsProvider`, `libraryFilterProvider` (Notifier: `set`, `clear`), `libraryProvider`, `recipeCountProvider`, `recipeProvider(id)` (autoDispose family). |
| `domain/recipes/*` | `recipe_enums.dart`, `recipe_draft.dart` (`RecipeDraft` etc., `effectiveTotalMinutes`), `ingredient_text.dart` (`ingredientDraftsFromText`, `ingredientTextFromDrafts`, `stepTextsFromPaste`). |
| `domain/ingredients/*` | `ingredient_line_parser.dart` (`parseIngredientLine(s)` → `HeadingLine`/`IngredientLine`), `units.dart`, `scaler.dart` (`scaleFactor`, `formatQuantity`, `formatAmount`, `formatIngredient`). |
| `domain/format/durations.dart` | `formatMinutes`, `formatSeconds`. |

**Riverpod 3 notes:** `StateProvider` only exists in `legacy.dart`, so use `Notifier`. Failed providers retry automatically. `AsyncValue.value` is the nullable value (no `valueOrNull`). Screens use `switch (async) { AsyncData(value: final d?) => … }`.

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
