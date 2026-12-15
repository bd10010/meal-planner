# Progress & handoff

Updated at the end of every working session. Newest status first. Read it
together with `DECISIONS.md` and `LESSONS.md`. These docs are meant to be
enough on their own: you shouldn't need an earlier session's transcript.

---

## Status as of 2026-12-15 (end of session 3)

| Phase | State |
|---|---|
| 0a. Git repo + project docs | ✅ Done, pushed (commit `48de9c6`) |
| 0b. Flutter project, signing, app shell | ✅ Done, pushed (commit `3613868`) |
| 1a. Recipe library | ✅ **Done on branch `phase-1a-recipe-library` (pushed), installed on the phone.** The owner tried it and asked for changes (D-024: no Cook button, screen stays on, "Less than" time filter with a custom value, multi-select delete). Those are done, 80 tests pass, and the update is on the phone (00:42). **Waiting for the owner's OK**, then Claude merges it into `main` (D-023). |
| 1b–1g, 2–5 | Not started |

**Git state:**
- `main` = `3613868` (Phase 0b), pushed by Claude in session 3.
- Branch `phase-1a-recipe-library` (current), pushed. Nothing is waiting to be pushed after the session-3 hand-off commit.
- Claude pushes and merges; there are no pull requests (D-023, which replaces D-011/D-012's owner steps).
- Other Claude sessions sometimes run at the same time (one committed `7fb46e5` in this repo during session 3, and the Reminders sessions share the emulator and the phone). Run `git log` right before committing, and message a busy session over SendMessage before using the emulator or the phone.

**Health (end of session 3):**
- `flutter analyze`: clean.
- `flutter test`: **80 pass** in about 15 s.
- `flutter build apk --release`: √ Built (57 MB), from `8962b69`. Installed on the phone (first install there) and, an older build, on the emulator. Signer `CN=Meal Planner, O=Personal`, SHA-256 `fc952658719ebd17f32a3de89b599feff05f29653f793a3e654e90bef71577de`. Every later build must show this same digest (D-003).

---

### Done in session 3 (Phase 1a: tests, emulator check, fixes)
**Bugs found and fixed:**
- The Library crashed when it closed with an empty library: a lazy `late final` field read `ref` for the first time in `dispose()` (**L-020**). This is also what made the smoke tests hang at the end of session 2. `KeyboardFocusGuard.didChangeMetrics` now returns early once unmounted.
- Found on the emulator: the keyboard's "next" in the last step added a step but left the cursor in the old one, and "Add step" did the same while a box had focus. `autofocus` does nothing while another box has focus (**L-022**). `StepTile` is now stateful with its own `FocusNode`, and the editor passes `focusRequest: <number>` to move the cursor.
- Test infrastructure: a test failing inside the editor stalled `flutter test` for minutes, because flutter_test leaves the app mounted after a failure. `pumpApp`'s teardown now unmounts the app before closing the database (**L-021**).

**New tests** (all through `pumpApp` at 384×832 dp):
| File | Covers |
|---|---|
| `test/data/sample_recipes_test.dart` | Loads 25, a second load adds 0, listed order, meal tags, `sourceType` sample, every ingredient line parses, each variant has its own steps and method tag, remove plus undo keeps the owner's recipes. |
| `test/features/library_test.dart` | Empty state → Load samples; ⋮ load/remove samples with Undo; servings stepper rescaling ("1½ cups flour") and "Back to 2"; search (debounced, matches ingredients), Favorites, Meal sheet tag filter, results line, no-matches state, Clear filters; delete from the recipe page with Undo, and the Undo bar not covering the "+" (L-018); back from a recipe to the Library tab, with `setFrameworkHandlesBack` true. |
| `test/features/editor_test.dart` | New recipe with the "Read as" preview → saved → recipe page → library tile; name required; back with no changes closes; back with changes asks (Keep editing / Discard, also via ✕); editing keeps the parts; the keyboard's "next" moves to the next or a new step, and "Add step" focuses the new step. |
| `test/features/cook_mode_test.dart` | Ingredients at the chosen servings, Start/Next/Back/Done, servings kept afterwards; the chosen cooking method's steps only. Runs without the wakelock plugin. |
| `test/helpers.dart` | New: `tagId(db, name)`, `openLibrary`, `scrollTo(tester, finder)` (scrolls the page's main list), `richText(text)` (finds text inside `Text.rich`). |

Test tips learned along the way:
- In tests every letter is 1 em wide, so rows of chips are far wider than on the phone, and items scrolled out of a list aren't found. Use `find.widgetWithText(…, skipOffstage: false)` with `tester.ensureVisible`, or `scrollTo`.
- `fieldWithHint('What to do')` matches every step box. Pick one with `find.descendant(of: find.byType(StepTile).at(i), matching: find.byType(TextField))`.
- The app's snackbars float (`snackBarTheme`), so the Scaffold lifts the bar above the "+" rather than moving the "+".

**Checked on the phone-matched emulator** (1080×2340, density 450, 3-button nav), light and dark: the empty library; loading the samples (the bar floats above the "+"); the grid; the filter chip row (it scrolls sideways); the Meal sheet (clears the nav bar); search plus filter with "1 recipe · Clear filters" and "Meal · 1"; the recipe page without a photo (title moves into the bar when scrolled; bold amounts with ½ and ¼); advance prep card and cooking-method chips (Honey garlic salmon); cook mode (buttons clear the nav bar); the "+" sheet; the editor (name box focused on open, the "Read as" preview, Gboard shows "next" on step boxes, an empty extra step is dropped on save); save opens the new recipe; back returns to the Library.

**Not checked on the emulator** (do these on the phone): picking a photo (camera, gallery), the recipe page with a photo (white icons over it), dragging steps, the keyboard staying closed after a sheet closes (L-010), the screen staying on in cook mode, and the step "next" fix (covered by a widget test).

**Seen but left alone:**
- **On the phone, only Favorites, Time and Cuisine fit; Method and Meal need a sideways swipe.** Question for the owner: move Meal next to Time? (D-022 lists the current order, so don't change it without asking.)
- While a page scrolls, text shows faintly through the 3-button bar. That's Android 15+'s standard edge-to-edge scrim; the pages have bottom padding, so their last line clears the bar.
- Sample step text says "1/2 cup" while ingredients show "½". Cosmetic.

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

### 1. Owner: try the D-024 changes on the phone
First install 2026-12-15 00:26. The owner tried it and gave feedback (D-024); the changes were installed at 00:42. Nothing to do on GitHub (D-023). Waiting for them to say it's fine (or more feedback). Auto Blocker can go back on.

Open question for the owner: the timer button they suggested for where Cook was. Timers are Phase 1f (D-010); ask whether to build them **next, before 1b** (link import), or keep the order.

### 2. Claude: when the owner has tried it
- Fix anything they report, on `phase-1a-recipe-library`. Push, then reinstall on the phone (Auto Blocker off, L-013): `adb -s R5GL40DL5CR install -r build/app/outputs/flutter-apk/app-release.apk`.
- When they say it works: check `git log` for surprises, then `git checkout main && git merge --no-ff phase-1a-recipe-library` with the merge message below (Bash heredoc, L-003), and `git push origin main` (D-023).
- Then start **Phase 1b (URL import)**: `git checkout -b phase-1b-url-import` from the updated `main`. Scope: PLAN.md 1b and D-015 (paste a link or Chrome's Share → Meal Planner; fetch the page; parse its JSON-LD `Recipe` into a `RecipeDraft` behind the `RecipeParser` interface in `lib/importers/`; open the editor pre-filled for review, D-004; download the image through `PhotoStore`). The "From a link" item in `LibraryFab`'s sheet is the entry point (disabled now).
- New packages (an HTTP client, an HTML parser, `receive_sharing_intent` or similar for Share) have native or Android parts: build the APK in the same session (L-008).

### Unverified spots to watch
- `image_picker`: Android can kill the app while the camera is open (`retrieveLostData` isn't handled). Fine for now; note it if it happens on the phone.
- `formatCents` uses `NumberFormat.simpleCurrency()` with the default locale (en_US → "$").
- Photos left behind if the app is killed mid-edit aren't cleaned up. A sweep could come with backup (1g).
- Dragging a step while its box has focus: each tile now owns a `FocusNode`, and the drag proxy is a separate tile with its own. Check on the phone that dragging keeps the text and the keyboard behaves.

### Merge message for Phase 1a
No pull request (D-023). Use this as the message of the `--no-ff` merge into `main`. Its first line is the title.

```
Phase 1a: recipe library (database, library grid, recipe page, editor)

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
  timers, paste-in steps; the keyboard's "next" moves through the steps
- After the first try on the phone (D-024): no Cook button (the recipe
  page keeps the screen on; cook mode is in the menu), a "Less than"
  time filter with a custom value, and long-press multi-select to delete
  several recipes at once
- 25 sample recipes to try it out, removable in one go
- 80 tests; checked on an emulator set up like the phone

Test on the phone:
- Library → Load sample recipes; open a few; change servings; the screen
  should stay on while a recipe is open
- Add a recipe of your own with a photo from the camera and one from the
  gallery; type steps using the keyboard's "next" key; drag a step
- Open a filter sheet with the keyboard open: it shouldn't pop back up
  after the sheet closes
- Search and filter, including a custom time; long-press to select a
  few recipes, delete them, then Undo
- Back from any tab returns to Plan; back on Plan leaves the app

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
```

---

## Owner to-dos
- Try the changes on the phone (installed 00:42) and tell Claude if it's good to merge.
- Back up `B:\Personal\MealPlanner_Keys\`.
- Decide: build timers (1f) next, before link import (1b)?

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

The emulator has the Phase 1a build from session 3, from just before the step-focus fix (`de646bf`), with the samples loaded plus a "Cheese toast" recipe. The Reminders app is installed there too, and its sessions use the emulator as well: don't uninstall it or clear its data, and ask a busy session before driving the emulator.

## Environment notes
- Windows 11. Flutter 3.38.7 at `B:\MoreApps\Flutter\flutter` (on PATH), Dart 3.10.7, Java 17 (Eclipse Adoptium), Android SDK at `%LOCALAPPDATA%\Android\Sdk` (platforms 34 and 36, build-tools 36.1.0). **Shared with Reminders: don't `flutter upgrade`.** The app targets SDK 36 (Android 16), so predictive back applies (L-014).
- **Code generation:** `dart run build_runner build --force-jit` (L-016).
- **Tests with the database** use `NativeDatabase.memory()`. On Windows, sqlite3 2.9.4 falls back to the system's `winsqlite3.dll` when there's no `sqlite3.dll`, so no setup is needed.
- adb isn't on PATH: `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`. To check an APK's signer, use `build-tools/36.1.0/apksigner.bat verify --print-certs <apk>` (L-015).
- Phone: Galaxy S25 FE, model `SM-S731U1`, adb serial `R5GL40DL5CR`, Android 16 / One UI 8. 1080×2340 px at density 450 = **384×832 dp**, **3-button navigation**. USB debugging is already on (set up for Reminders); Auto Blocker must be off to install (L-013).
- Emulator: `Medium_Phone_API_36.1` (x86_64 Google Play image), set up to match the phone.
- `flutter doctor` warns about cmdline-tools and licenses. That's harmless (L-001). Gradle cache trouble: L-002. Git commits: Bash with a heredoc (L-003).
- Python 3.10 is installed (handy for one-off data prep, e.g. trimming the USDA datasets in Phases 2 and 4). Node and the `gh` CLI aren't installed.
