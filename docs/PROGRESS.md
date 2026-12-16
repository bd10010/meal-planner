# Progress & handoff

Updated at the end of every working session. Newest status first. Read it
together with `DECISIONS.md` and `LESSONS.md`. These docs are meant to be
enough on their own: you shouldn't need an earlier session's transcript.

---

## Status as of 2026-12-15 (session 9)

| Phase | State |
|---|---|
| 0a. Git repo + project docs | ✅ Done, pushed (commit `48de9c6`) |
| 0b. Flutter project, signing, app shell | ✅ Done, pushed (commit `3613868`) |
| 1a. Recipe library | ✅ Done, on the phone, merged into `main` (`429d204`, session 3). |
| 1b. Link import | ✅ **Merged into `main` as `dbb1931`** (session 5, at the owner's say-so). On the phone since `aae097a`. Includes recipes from shared or copied text (D-026) and no duplicate names (D-027). |
| 1b2. In-app browser (+ tag rename/delete, D-031) | 🟡 **On branch `phase-1b2-in-app-browser`, pushed. Installed on the phone** (session 5, 11:44, the APK built from `7ed1835`; data kept, first-install time unchanged). Checked on the emulator against Food Network. Since session 7 the phone has the 1c build, which contains 1b2 too. **Waiting for the owner to try it**, then merge ("Next steps" §1). |
| 1c. Planner + calendar | 🟡 **Built on branch `phase-1c-planner`** (pushed), stacked on `phase-1b2-in-app-browser` (start: `347c244`). Engine (`0a2c9a0`), schema v2 + `PlanRepository` (`1e831cd`), and in session 6 the plan editor (`41efa96`), the Plan tab calendar (`a2bdd67`) and "Plan a week" with the settings screen and presets (`81fa598`), D-034. **Checked on the emulator** (session 6, part 2: the v1 → v2 upgrade kept every recipe; all screens work in light and dark). The four fixes from that check (D-035) are committed as `7478886` (session 7), pushed, and checked on the emulator. **Installed on the phone** (session 7, 19:08, the APK from `7478886`; data kept, first-install time unchanged). **Waiting for the owner to try it** (with 1b2), then merge both ("Next steps" §2, step 3). |
| 1d. Shopping list | 🟡 **Built on branch `phase-1d-shopping-list`** (pushed), stacked on `phase-1c-planner` (start: `1b727a9`). D-036 (the owner's answers and the design), D-037 (the screen). Logic `6b89034`, schema v3 + `ShoppingRepository` `c9262c3`, share-out channel + providers `6bf2bee`; in session 8 the Shopping screen `fb116b2` and two rounds of fixes from the emulator check, `726e0ed` and `fc6de3d`. **Checked on the emulator** (session 8, the build from `726e0ed`, v2 → v3 upgrade with data kept). Session 9: the recheck of `fc6de3d` on the emulator (all fine), which found the badge bug fixed in `01bfe07` (D-038, L-044), checked on the emulator too. **Next:** the phone, then merge after 1b2 and 1c ("Next steps" §3). |
| 1e–1g, 2–5 | Not started. |

**The owner's answers at the start of session 5** (D-028): merge 1b; build the in-app browser next as its own step; then the planner (1c) before timers; keep "Add recipe" in the selection menu for now (they'll decide later); drop the long-name report (they don't remember the recipe). Still open from the first try, for when they happen again: the library looking "cut off" and "Paste a recipe" not working (ask for a screenshot and which message showed, L-031).

**Git state at the end of session 4** (kept for history; `main` is now `dbb1931` plus docs):
- `main` = `e776ac6` (unchanged in session 4).
- `phase-1b-url-import`: `e59fcdf` (link import), `8aa50a0` (docs), `05dfec9` (text import, D-026), `a421795` (docs), `aae097a` (duplicate names, D-027; paste messages), then a docs commit. Pushed to `origin`.
- No pull requests; Claude merges (D-023).
- Other Claude sessions run on this PC too (L-024). In session 4 they were idle; a "Continue with app (fork)" session existed but made no commits.

**Health (end of session 4, on `phase-1b-url-import`):**
- `flutter analyze`: clean.
- `flutter test`: **155 pass** (80 before + 46 for link import + 24 for text import + 5 for duplicate names and paste messages) in about 20 s.
- `flutter build apk --release`: √ Built (59.8 MB) from `aae097a`. Signer digest `fc952658…77de`, the same as before (D-003). The packaged manifest has INTERNET, `launchMode` singleTask, the SEND filter and the PROCESS_TEXT filter labelled "Add recipe" (checked with `aapt2 dump xmltree`).
- Installed on the **phone** (`aae097a`, over 1a, data kept) and on the **emulator** (`05dfec9`).

---

### Done in session 9 (1d: emulator recheck; the badge fix, D-038)
The owner said "continue with app"; still nothing new from them about 1b2/1c (§1/§2). Every other Claude session was idle; the phone wasn't plugged in.
- **Emulator recheck of `fc6de3d`** (release APK, 62.2 MB, signer `fc952658…77de`, `firstInstallTime` unchanged). All fine: Thyme "1 bunch", Fennel "1 bulb" and Carrots in Produce, no Other aisle; Garlic switched back off the staples; dark mode; the "+" dialog clear of the keyboard, the ✓ key adds, "Added paper towels" + Undo, the row under Other with "Added by you"; its sheet (clears the 3-button bar) → Delete → Undo; ⋮ Untick all → "Unticked 2 items" → Undo; the Mon 21 – Sun 27 chip with its empty state, Share greyed out, "Go to the plan" → the calendar.
- **Found:** today's 🛒 badge on the calendar opened next week's empty list, because the chip picked earlier stuck (L-044). Also, a carried-over hand-added item hid the empty state's "plan your meals" hint, and hand-added names showed in lower case ("paper towels").
- **Fixed in `01bfe07`** (D-038):

| File | What changed |
|---|---|
| `features/shopping/shopping_providers.dart` | `pickedTripProvider` is a `Notifier<Day?>` (the picked trip's shopping day). `tripChoicesProvider` adds a picked later trip as a chip (`tripsAround(day, …).next`, sorted by shopping day); `shownTripProvider` matches the pick by shopping day. `ShoppingRow.name` capitalises hand-added names; `ShoppingRow.planned`; `ShoppingRows.nothingPlanned`. |
| `features/shopping/shopping_screen.dart` | Chips pick `t.shoppingDay`; `_NoMeals` ("No meals planned for these days yet." + Go to the plan) above a list of hand-added items only. |
| `features/plan/plan_screen.dart` | `_DaySection.onShopping`: picks the day, then `goBranch(2)`. |
| `test/features/shopping_test.dart` | `tapBadge(tester, heading)`; the badge test also checks the trip; new: the emulator scenario (pick next week, today's badge → today's trip; Sun 20 → next week; Sun 27 → a third chip "Mon 28 – Sun 3", gone after picking another), and the hint with a lower-case item. |

- **Tests: 260**, `flutter analyze` clean. The new badge test fails without the fix (the `pick` call taken out for one run).
- **Checked on the emulator** (the build from `01bfe07`): today's badge → Tue 15 – Sun 20 after picking next week; the Sun 27 badge → three chips (the third on a second row), "Shopping day: Sun 27"; a hand item there → the hint and "Paper towels"; picking Tue 15 removes the third chip. No Flutter errors in logcat.
- **Emulator state now:** the build from `01bfe07`, light mode, the Tue 15 – Sun 20 list with 25 to buy, nothing ticked, no hand-added items, Garlic not a staple.
- **Lesson:** L-044. Tip added to "How to check screens": Git Bash rewrites device paths like `/sdcard/…`.

### Done in session 8 (1d: the Shopping screen, D-037)
The owner said "continue with app"; nothing new from them about 1b2/1c (still waiting, §1/§2). Every other Claude session was idle; the phone wasn't plugged in.

| File | What it is |
|---|---|
| `features/shopping/shopping_screen.dart` | `ShoppingScreen` (a `ConsumerStatefulWidget`; refreshes the trips on resume): app bar with Share (`_share`: `ShareReceiver.shareText`, else the clipboard) and ⋮ Untick all (`_untickAll`); `_Header` (trip chips or the range, "Shopping day: … · N to buy"); `_Empty` ("Nothing to buy yet", "Go to the plan"); `_AisleSection`; `_Staples` (an `ExpansionTile` with a `PageStorageKey`); `_ItemTile`; `_ItemSheet` returning a sealed `_Choice` (`_SetStaple`, `_MoveTo`, `_Delete`), acted on in `_openItem`; `ShoppingFab` + `_addItem`. |
| `features/shopping/shopping_providers.dart` | New: `tripChoicesProvider` (current + next, or next + `tripAfter` when they're the same), `shoppingRowsProvider(trip)` → `ShoppingRows` (`toBuy`, `staples`, `left`, `ticked`, `byAisle`, `shareText(period)`), `ShoppingRow` (`.planned(line)`/`.added(item)`; `key`, `name`, `detail`, `amount`, `guessedAisle`, `shareLine`, `id`). `shownTripProvider` honours a pick only while it's among the choices. |
| `data/repositories/shopping_repository.dart` | `setItemTicked(id, ticked, {tripEnd})`: moves a carried-over item to the trip it's ticked on. |
| `domain/shopping/trips.dart` | `tripAfter(trip, weekday, plans)`. |
| `domain/shopping/shopping_list.dart` | `unitFromName(source)`, applied first in `buildShoppingLines`. |
| `domain/shopping/shopping_key.dart` | `_clauseWords` (`cut`/`for`/`to`, not first) and `_danglingWords` in `cleanIngredientName`. |
| `domain/ingredients/units.dart`, `domain/shopping/aisles.dart` | New count unit `bulb`; more Produce words (fennel, chard, okra, parsnip, turnip, watercress, bok choy). |
| `app/home_shell.dart`, `features/plan/plan_screen.dart` | `2 => const ShoppingFab()`; `_Badge(onTap:)`, so the 🛒 Shopping badge calls `StatefulNavigationShell.of(context).goBranch(2)`. |

- **Tests: 258** (241 + 13 in the new `test/features/shopping_test.dart` + 4 domain). The widget tests cover: empty; this week only; next week only; a plan shopped today with both chips; tick/untick (db checked with `get()`); "+" with Undo and Delete with Undo; a carried-over item ticked; the staple switch both ways; aisle chips; Share (mocked channel, exact text); Share falling back to the clipboard; Untick all + Undo; the calendar badge. `shopping_test.dart` passed 3 runs in a row.
- **Emulator check** (release build from `726e0ed`, 62.2 MB, signer `fc952658…77de`, installed over the 1c build: `firstInstallTime` unchanged, the v2 → v3 upgrade kept everything, no Flutter errors in logcat). Checked in light mode: the list for the saved plan Tue 15 – Sun 20 (25 to buy over Produce, Meat & fish, Dairy & eggs, Bakery, Pantry, Baking & spices, Frozen, Other; "Garlic · 4 cloves + 1 head" over three recipes; staples folded with names); both trip chips; the item sheet (clears the 3-button bar; "Today · Shakshuka · 2 cloves" lines; switch; aisle chips in three rows); "I always have this" → snack; **Share opens Android's own sheet ("Sharing text", the list as text; Meal Planner not among the targets)**.
- **Found and fixed on the way** (`726e0ed`, `fc6de3d`):
  - The chips vanished on the plan's own shopping day, so next week was out of reach; now `tripAfter`.
  - The imported roast chicken showed "Bunch thyme", "Bulb of fennel" and "Carrots cut into 2-inch chunks" (L-042); now the D-037 key rules. The samples' whole list is unchanged (diffed).
- **Not yet checked on a device:** `fc6de3d` (Thyme/Fennel/Carrots in Produce, Other gone; the APK in `build/` is still the `726e0ed` one); dark mode; the "+" dialog with the keyboard; the empty state and the next-week chip; a hand-added item's sheet and Delete; Untick all; the badge on the calendar.
- **Emulator state now:** the build from `726e0ed`. **Garlic is marked "I always have this"** there (an Undo tap missed, L-041): long-press Garlic under "You probably have" and switch it off before checking again. Thyme was ticked by mistake and unticked again.
- **Lessons:** L-041 (snack taps on the emulator), L-042 (imported recipes, diff the samples), L-043 (mock every channel an action awaits).

### Done in session 7 (the D-035 fixes committed and checked)
- `dart format` (no changes), `flutter analyze` clean, `flutter test` **217 pass** in about 50 s. The cuisine `subqueryExpression` with `tags.name.min()` works in drift as written. `plan_repository_test.dart` and `plan_week_test.dart` passed 3 runs in a row (L-033). Committed as `7478886` and pushed with the session 6 docs commits.
- Release APK from `7478886` (61.6 MB, signer `fc952658…77de`), installed on the emulator over the `81fa598` build. Checked:
  - Calendar placeholder tiles now match the Library's (Shakshuka beige, the omelette green). Both use the alphabetically first cuisine (`_toCards` orders by tag name and keeps the first; the calendar uses `min()`).
  - "Add to plan" on Overnight oats opens with **Breakfast** chosen.
  - Plan a week → Generate (next week) → Easy pad thai, Red lentil soup, Sheet pan chicken, Beef tacos; New suggestions → Honey garlic salmon, Pulled pork, Chicken tikka masala, Two-Egg Omelette. No side dish as a dinner. (The omelette came from text import with no meal tag, and an untagged recipe can be lunch or dinner by design.)
  - The proposed plan's sheet: "Easy pad thai" / "Tue 22 Dec · Dinner · Leftovers", then Lock, Cook something else, Pick a recipe, Remove; clears the nav bar.
- Left without saving the generated plan, so the emulator's data is as session 6 left it.

### Done in session 7, part 2 (1c on the phone; 1d started)
- **1c installed on the phone** (19:08, `adb -s R5GL40DL5CR install -r` of the APK from `7478886`, signer `fc952658…77de`). `firstInstallTime` unchanged (00:26:57), so the owner's data is kept; the v1 → v2 upgrade runs when they open it. Nobody else was using the phone (`ListAgents`: all idle). **The owner was told what to try** (planner, the in-app browser, tag long-press) and hasn't answered yet.
- **The owner's answers for 1d** (asked with AskUserQuestion; all the recommended options): staples in a folded "You probably have" section; the list updates by itself; it covers the next shopping trip. Recorded with the design in **D-036**.
- **Branch `phase-1d-shopping-list`** from `phase-1c-planner` at `1b727a9`, pushed. Three commits:

| File | What it is |
|---|---|
| `domain/shopping/shopping_key.dart` | `cleanIngredientName` (lower case, no brackets, prep words dropped except "diced tomatoes"), `singularWord`, `shoppingKeys(name)` (synonyms; "salt and pepper" → salt + black pepper), `shoppingName(key, names)` (the most common cleaned name, capitalised; the key when only a synonym matched). |
| `domain/shopping/aisles.dart` | `Aisle` (store order, stored by name) and `aisleFor(key, unitKeys:)`. Rule order matters: frozen → can/jar/bottle → condiments → meat → fresh peppers → `ground `/`dried ` prefixes and spices/baking → dairy → bakery → produce → dry goods → other. Words are matched on singular keys ("flake", "green"). |
| `domain/shopping/shopping_list.dart` | `defaultStaples`, `ShoppingSource` (one ingredient line of one meal, with `factor`), `ShoppingPref` (staple, aisle), `Amount`, `ShoppingLine` (`amountText`, `recipeTitles`), `buildShoppingLines(sources, prefs:)`, `addUpAmounts` (rounding rules in D-036 and L-040). |
| `domain/shopping/trips.dart` | `ShoppingTrip(shoppingDay, period)`, `tripsAround(today, shoppingWeekday, plans)` → `(current, next)`. |
| `data/db/tables.dart`, `database.dart` | Schema **v3**: `ShoppingItems` (`tripEnd`, `itemKey`, `name` (null = a tick on a planned item), `checkedAt`; index `shopping_items_trip`) and `ShoppingPrefs` (row class `ShoppingPrefRow`, L-039: `itemKey`, `staple`, `aisle`). Snapshot `drift_schemas/drift_schema_v3.json`, `test/generated_migrations/schema_v3.dart`. |
| `data/repositories/shopping_repository.dart` | `watchSources(period)` (cook meals, planned or made, not skipped; recipe not deleted; factor = meal servings ÷ recipe servings), `watchPlanTrips(from)`, `watchItems(tripEnd)` (the trip's rows, plus unticked hand-added items of earlier trips), `setTicked(tripEnd, key, ticked)`, `addItem(tripEnd, text)` → id, `keyOfTyped`, `setItemTicked`, `deleteItem`/`restoreItem`, `untickAll(tripEnd)` → ids / `retick(ids)`, `watchPrefs()`, `setStaple(key, bool?)`, `setAisle(key, Aisle?)`. Provider: `shoppingRepositoryProvider` in `data/providers.dart`. |
| `android/.../MainActivity.kt`, `app/share_receiver.dart` | Channel method `shareText` (`{text, subject}`): `ACTION_SEND` in a chooser with `EXTRA_EXCLUDE_COMPONENTS` = Meal Planner. Dart: `ShareReceiver.shareText(text, subject:)` → false without an Android side (then copy to the clipboard instead). Compiles (release APK built from `6bf2bee`); **not tried on a device yet**. |
| `features/shopping/shopping_providers.dart` | `planTripsProvider`, `shoppingTripsProvider` (null while loading), `shoppingSourcesProvider(period)`, `shoppingItemsProvider(tripEnd)`, `shoppingPrefsProvider`, `pickedTripProvider` (`PickedTrip.pick`), `shownTripProvider` (D-036's choice). Nothing uses them yet. |

- **Tests: 241** (217 + 17 domain in `test/domain/shopping_test.dart`, 6 in `test/data/shopping_repository_test.dart`, 1 migration v2 → v3). The repository tests passed 3 runs in a row (L-033). `flutter analyze` clean.
- **Calibrated on the 25 samples** (L-040): every sample's ingredients through `buildShoppingLines`, read line by line. Merges and aisles look right (e.g. Garlic 39 cloves, Eggs 17, Cheddar "1¼ cups + 4 slices", Crushed tomatoes 3 cans in Pantry, Ground cumin in Baking & spices, Ground beef in Meat); staples: salt, black pepper, olive oil, vegetable oil, water.
- **Careful:** `build/app/outputs/flutter-apk/app-release.apk` is a 1d build (schema v3; since session 9 from `01bfe07`). Don't install it on the phone until 1d is ready; always rebuild from the branch you mean to install.

### Done in session 6, part 2 (1c on the emulator; fixes committed in session 7)
The emulator check of "Left to do (e)" step 1, with the release APK built from `81fa598` (61.6 MB, signer `fc952658…77de`):
- **The v1 → v2 upgrade keeps the data:** `adb install -r` over the 1b2 build; first-install time unchanged; the Library afterwards had every recipe, the imported hummus photo included. No Flutter errors in logcat.
- **Checked and fine** (1080×2340, 3-button bar, light and dark): the calendar with its intro card, people and shopping badges; the "+" sheet (day and meal chips) → recipe picker → "Added Cheese toast to Saturday's lunch" with Undo; "Add to plan" on a recipe page; the calendar's meal sheet (clears the nav bar; Made puts a tick on the tile); the Plan a week sheet (picks Next week once this week is planned); Generate → the proposed plan (Lock locks a meal with its leftovers; Another suggestion changes both; the row's two buttons fit next to "Black bean quesadillas"; Save plan clears the nav bar); the result screen's sheet; the recipe picker with the keyboard up (results stay above it); Pick a recipe replaces a meal and its leftovers and locks them; Save plan → calendar → "Plan saved: Tue 15 – Sun 20"; the settings screen at 384 dp (all chips wrap cleanly); a busy-day sheet (Friday "Up to 30 min" → the next plan respects it).
- **Found and fixed in code (D-035), in the working tree, uncommitted:**
  1. A side dish ("Crispy roast potatoes", tagged Dinner + Side) was planned as a whole dinner (L-037). `isSideOnly`/`sideCourses`/`PlannerRecipe.sideOnly` in `domain/planner/planner.dart`, filled in `PlanRepository.plannerRecipes()`, filtered in `_candidates`.
  2. The proposed plan's meal sheet had no heading. `_mealSheet` in `plan_result_screen.dart` is now a `SheetScaffold` titled with the recipe (or "Nothing planned") and a line "Tue 15 Dec · Dinner (· Leftovers)", like the calendar's sheet.
  3. Placeholder tiles on the calendar were tinted by title, in the Library by cuisine, so one recipe had two colours. `MealView.cuisine` (a `subqueryExpression` with `tags.name.min()` in `_watchViews`), passed as `colorKey` in `plan_screen.dart`.
  4. "Add to plan" on a breakfast recipe started on Dinner. `MealSlot.usual(tagged)` in `plan_enums.dart`; `addMealInteractive(slot:)`; `recipe_screen.dart` passes the recipe's meal tags.
- **Tests written for them, not yet run:** `planner_test.dart` (+2: sides and desserts; `MealSlot.usual`), `plan_repository_test.dart` (the first test now also checks `sideOnly` and `MealView.cuisine`), `plan_test.dart` ("Add to plan" starts on Breakfast for a breakfast recipe), `plan_week_test.dart` (the sheet's "Tue 15 Dec · Dinner" heading). `dart format lib test` ran; `flutter analyze` and `flutter test` were interrupted before they reported.
- Noticed, left as is: choosing a chip in a sheet re-wraps the chips (the check mark widens it), so the sheet's height jumps a little. Standard Material behaviour.

**Emulator state now:** the 1c build from `81fa598` (not the fixes), light mode, with a saved plan for Tue 15 – Sun 20 (Shakshuka, Chicken fried rice marked made, Perfect Roast Chicken), Cheese toast for Saturday's lunch and the omelette for Wednesday's breakfast. The Reminders session is done with the emulator; Reminders is installed there with sample data: leave it alone. A new Reminders session will ask before using the emulator or the phone.

**Lessons:** L-037 (look at a real generated plan before calling planner work done), L-038 (screenshot before each tap on a sheet that can change size).

### Done in session 6 (1c part 2: the Plan tab's screens, D-034)
The owner said "continue with app"; 1b2 still hasn't been tried on the phone (nothing new from the owner). Built in the order planned at the end of session 5, one commit per step:

| File | What it is |
|---|---|
| `domain/planner/plan_editor.dart` | `PlanEditor` (pure Dart): holds the proposed plan on the result screen. `regenerate(seed)` (locked meals go in as kept, removed slots as `skip`), `toggleLock` (a meal with its leftovers), `suggestAnother(key, seed)` (a 1-day `generatePlan` for that slot with the offered recipes excluded and the week's other meals as `recentMeals`; then the round starts again), `setRecipe` (the variant that fits the day's limit; locks), `remove` (cooked → leftovers go too and their slot opens; leftovers → the source is made for fewer), `slots`, `draftAt`, `state`/`restore` for Undo. |
| `domain/planner/planner.dart` | `MealKey = (Day, MealSlot)`, `PlannedMealDraft.key`/`copyWith`, `PlannerVariant.name`, `KeptMeal.title`, `wayToCook(recipe, limit)` (shared by the planner and the editor). |
| `data/repositories/plan_repository.dart` | `savePlan(locked:)`; `changeRecipe` on leftovers makes them a meal of their own and `_shareServings` takes the source's extra servings back; `deleteMeal`/`restoreMeals` do the same for leftovers alone; `setPeople` (servings move with people); `watchMeal(id)`; `startingSettings()` is a `get()` query (L-036) and `startingSettingsOf(presets)`/`presetOrder` are static for providers. |
| `features/plan/plan_providers.dart` | `clockProvider` (tests override it), `calendarProvider((from, to))`, `mealProvider(id)`, `plansProvider((from, to))`, `presetsProvider`, `startingSettingsProvider` (sync, from the presets), `recipeSearchProvider(query)`. |
| `features/plan/plan_format.dart` | `shortDay` ("Tue 15 Dec"), `dayHeading` ("Today · …"), `dayChip`, `mealName` ("Thursday's dinner"), `periodRange`, `plural`, `shortWeekday`, `describeSettings` (the summary line). |
| `features/plan/plan_screen.dart` | The calendar: `_Intro` card while nothing is planned, `_DaySection` (heading, `_Badge`s for people and shopping, "+"), `_MealTile`. Refreshes "today" on resume (`AppLifecycleListener`). |
| `features/plan/meal_sheet.dart` | `showMealSheet`: live via `mealProvider`; status segments, people/servings `_Counter`s, Lock; Open / Another recipe / Move / Delete close it and run with the outer context. |
| `features/plan/plan_pickers.dart` | `pickMealTime` (day chips for 14 days + meal chips → `MealKey`), `pickRecipe` (search sheet → `RecipeCard`). |
| `features/plan/add_meal.dart` | `addMealInteractive`: used by a day's "+" and "Add to plan" on the recipe page (`recipe_screen.dart`). |
| `features/plan/plan_week.dart` | `PlanWeek` (rest / next, `.period(today, shoppingDay)`), `NewPlan`, `makePlan`, `generateInteractive`, `PlanFab` (shown by `HomeShell` on tab 0), `planWeekInteractive` + `_PlanSheet`, `PlanSettingsArgs`, `editPresetInteractive`, `showNameTaken`. |
| `features/plan/plan_result_screen.dart` | `/plan-week` (`extra`: `NewPlan`): warnings, days with `_KeptRow` (dimmed), `_DraftRow` (Lock + Another suggestion buttons), empty rows ("Removed" / "Nothing planned", Suggest a meal); `_mealSheet` (Lock, Another, Pick a recipe, Remove); Save plan → `context.go(Paths.plan)`. |
| `features/plan/plan_settings_screen.dart` | `/plan-settings` (`extra`: `PlanSettingsArgs`): the wizard; `_DayLimitSheet` (time and effort per weekday), `_ExcludedRecipes`, `_TagKindChip` (opens `showTagPicker` to leave tags out), ⋮ Save as a new preset / Save to <preset>, Generate at the bottom. |
| `app/router.dart`, `app/home_shell.dart` | `Paths.planWeek`, `Paths.planSettings` (top-level routes); the Plan tab's FAB. |

**Tests (20 new, 215 in all):** `test/domain/plan_editor_test.dart` (9: fixed ids, so seeds are stable), 2 more in `test/data/plan_repository_test.dart` (leftovers and people; locks saved, kept titles), `test/features/plan_test.dart` (5: the calendar's days and shopping days; "+" on a day with Undo; "Add to plan"; the meal sheet end to end; a saved plan's leftovers), `test/features/plan_week_test.dart` (4: empty library; Generate → tweak → Save; back saves nothing; Adjust → preset → default). Widget tests override `clockProvider` with Tuesday 2026-12-15 12:00 and use one dinner recipe plus a breakfast-only one, so the plan doesn't depend on random ids (L-033).

**Lessons:** L-036 (a stream's `.first` in a widget test hangs; `.first` on a finder throws before the row is built).

### Done in session 5, part 2 (1b2 on the phone; 1c part 1)
- **1b2 installed on the phone** with `adb install -r` of the APK built from `7ed1835`. The signer digest was checked (`fc952658…77de`); data kept, and `firstInstallTime` is unchanged. The Reminders session lent the phone and was told when it was free. The owner hasn't tried it yet.
- **Planner engine** (`0a2c9a0`, `lib/domain/planner/`), with D-030 defaults, leftovers, kept meals, the no-repeat window, time and effort limits with variant choice, and warnings. 16 tests.
- **Schema v2 + `PlanRepository`** (`1e831cd`, D-032), with the migration test and schema snapshots. Planned meals store `people` for the owner's "people fed each day" note (D-033). 9 tests.
- **The owner's notes from their Reminders app** (the calendar question; sharing plans; people per day) are recorded in D-033 and PLAN.md Phase 5. The calendar proposal was agreed ("continue").
- Lessons L-033 (random UUIDs make a planner test flaky), L-034 (a missing ORDER BY hidden by an index) and L-035 (imports for the generated part file).
- **Health on `phase-1c-planner` (`eac3b9b` + docs):** `flutter analyze` clean; `flutter test` **195 pass** (170 + 16 planner + 1 migration + 8 repository) in about 20 s. No APK built from this branch yet: it has no new screens.
- **Git:** `phase-1c-planner` is pushed to `origin` and stacked on `phase-1b2-in-app-browser` (`347c244`). `main` is unchanged (`e99f36b`).

### Done in session 5 (1b2: the in-app browser, D-028, D-029)
Branch `phase-1b2-in-app-browser` from `main` `e99f36b`.

| File | What it is |
|---|---|
| `features/import/browser_page.dart` | `BrowserPage` interface (`view`, `open`, `html`, `address`, `back`); `WebBrowserPage` (a `WebViewController`: JavaScript on, its own User-Agent, only http/https navigation); `browserPageProvider` (a factory taking `BrowserEvents` = `(onProgress, onAddress)`; widget tests override it); `isWebAddress`; `javaScriptString` (Android returns `runJavaScriptReturningResult` strings JSON-quoted). |
| `features/import/recipe_browser.dart` | `RecipeBrowser(url, read)`: app bar with ✕ (tooltip "Close"), the site name and a loading bar; the page; a "Get recipe" bar at the bottom. `PopScope(canPop: false)`: back goes back in the page, then `context.pop()`. Snacks for "still loading" and "No recipe on this page…". |
| `features/import/import_screen.dart` | `_browsable` (from `ImportFailure.browsable`) shows "Open the page"; `_browsing` shows `RecipeBrowser`; `_readPage` → `importFromPage` → `_result` → the editor. The notice names the site of the draft's source link. |
| `data/import/recipe_importer.dart` | `ImportFailure.browsable`; `importFromPage(html, url, tags:)` (null without ingredients or steps); `_finish` (photo + tags) shared with `importFrom`. The refusal message now says "Open the page here instead, then tap Get recipe." |
| `pubspec.yaml` | `webview_flutter: ^4.14.1` (android 4.12.0). |

**Tests (11 new, 166 in all):** `test/features/browser_test.dart` (`FakeBrowserPage` with a history; refused link → Open the page → Get recipe → editor → Save, back goes to the Library; "still loading" and "No recipe" snacks, a followed link is what's read, back in the page then out, Discard; back on the first page and ✕ close; a 404 offers no browser; `javaScriptString`, `isWebAddress`) `samePage`; and 3 in `test/data/recipe_importer_test.dart` (`importFromPage`; which failures are browsable; a photo server that never answers), 1 in `small_parts_test.dart` (`withHttps`).

**Later commits:** `f94dd5a` http links open over https (`withHttps` in `importers/links.dart`, shared with the importer; only main-frame navigations are redirected). `ba1ecfe` photo downloads get 10 s to start answering (`photoAnswerTimeout`), then 30 s (L-032). `953f766` back on the first page leaves the browser even when the page added history entries (`samePage`; Food Network does).

**Build:** `flutter build apk --release` from `953f766`: 60.5 MB, signer digest `fc952658…77de` (unchanged).

**Checked on the emulator** (release build, Food Network's Ina Garten "Perfect Roast Chicken" shared as a link): the refusal screen with "Open the page" / Try again / Type it in instead; the page loads in the browser (site name in the bar, "Get recipe" clear of the 3-button bar); Get recipe → editor in under a second: name, description, 8 servings, prep 20 / cook 90 / total 130 min, Main + Gluten-free tags, all ingredients and steps; "The photo couldn't be downloaded" (Food Network's image server answers the app with 403, L-032); Save → the recipe page. Followed a link to the "Chicken Recipes" list → Get recipe → "No recipe on this page…" snack; back → the recipe page; back → closed. Selecting text in the browser shows "Add recipe" in the ⋮ of the selection menu, and it reaches the app (one word → "Share a recipe's link, or select its text first"); Android leaves that menu open afterwards (cosmetic).

**Tags (D-031), also on this branch** (`7ed1835`): the owner left a note in their Reminders app, relayed by a Reminders session: "I added a tag but now I can't delete it". `TagRepository.deleteTag`/`restoreTag`/`renameTag`/`recipeCount`; `addTag` brings back a deleted tag of the same name. `tag_picker.dart`: `TagChip` (a `FilterChip` in a `GestureDetector(onLongPress:)`), `TagHint`, `editTagInteractive` (dialog: count, Cancel / Rename / Delete). Used in `showTagPicker` and the editor's tag sections. Tests: 2 in `recipe_repository_test.dart`, 2 in `test/features/tags_test.dart`. Checked on the emulator: the dialog on the Cuisine sheet (all three buttons on one row). The tags table has `UNIQUE(kind, name)` (deleted rows too), so `renameTag` renames a deleted tag with the exact name out of the way first.

**Build:** from `7ed1835` (browser + tags), 60.6 MB.

**Not checked:** the phone; the browser in dark mode (the page is the site's own); a page that needs a sign-in or a cookie banner.

### Done in session 4 (Phase 1b: import a recipe from a link)
The owner picked link import over timers at the start. Decisions: **D-025**. Lessons: **L-027** (honest User-Agent), **L-028** (Riverpod 3 pauses unlistened StreamProviders).

| File | What it is |
|---|---|
| `importers/recipe_parser.dart` | `RecipeParser` interface (`parse(source, pageUrl:) → ImportedRecipe?`); `ImportedRecipe` = draft + `imageUrl` + cuisines/categories/keywords + `complete`. |
| `importers/web_recipe_parser.dart` | `WebRecipeParser(newId:)`: JSON-LD (collects every node, indexes `@id`s, follows references, takes the first `Recipe` with ingredients; repairs raw line breaks and trailing commas), then microdata (`_microdataItem` turns `itemprop`s into a JSON-LD-like map), else `og:title`/description/image (incomplete). `_PageMeta.sharedTitle` = og/twitter title only; `_withoutSiteName` drops " \| Site". |
| `importers/schema_recipe.dart` | `recipeFromSchema(map, pageUrl:, newId:, resolve:, fallbackTitle:, fallbackImage:)`. `_Reader` reads any field shape leniently: `str`, `text` (cleaned), `names` (comma lists), `servings` (dozens count), `steps` (strings, HowToStep, HowToSection → `groupName`, trailing ":" dropped), `image` (size from `-1200x800.jpg`, `w_1200`, `?w=`/`fit=`/`resize=`/`fill=`). `tidyIngredientLine` fixes WP Recipe Maker brackets. Times: ISO-8601 or "1 hr 5 mins"; a total equal to prep + cook isn't kept. |
| `importers/html_text.dart` | `cleanText` (tags → lines, entities decoded up to twice; entity names may contain digits, e.g. `&frac14;`), `blockText`, `tidyText`. |
| `importers/iso_duration.dart`, `links.dart`, `tag_matching.dart` | `isoDurationMinutes`; `firstWebLink` (finds the link in shared text, adds https to "site.com/x") and `siteName`; `matchTagIds` (existing tags only, synonyms, plurals). |
| `data/import/recipe_importer.dart` | `RecipeImporter(client:, photos:)`: `importFrom(url, tags:) → ImportResult(draft, complete, photoMissed)`, or throws `ImportFailure(message)`. Honest User-Agent; http → https; 20 s page and 30 s photo timeouts; UTF-8 unless the server names a charset (`decodeBody`); `imageExtension` sniffs JPEG/PNG/GIF/WebP; 15 MB photo cap. |
| `data/providers.dart` | `httpClientProvider` (tests override it with a `MockClient`), `recipeImporterProvider`. |
| `data/photos/photo_store.dart` | `saveBytes(bytes, ext)`; `saveBytes` and `delete` work synchronously inside (widget tests can't wait for real file I/O). |
| `domain/recipes/recipe_draft.dart` | `withPhotoAndTags(coverPhoto:, tagIds:)`. |
| `features/import/import_screen.dart` | `importFromLink(context)` (the "+" sheet: dialog pre-filled from the clipboard, "Get recipe"); `ImportScreen(url)` at `/recipe/import?url=`: spinner, then `RecipeEditorScreen(draft:, notice:)`; on failure the message, Try again, Type it in instead. Deletes the photo if closed while loading. |
| `features/recipe_edit/recipe_editor_screen.dart` | New `draft` and `notice` parameters. `_prefilled` (a draft with content) = counts as unsaved, its photo is deleted on discard, no autofocus on the name. |
| `app/router.dart` | `Paths.importRecipe(url)`; the route sits before `/recipe/:id`. |
| `app/share_receiver.dart`, `app/app.dart` | `ShareReceiver(onShared: (text, subject))` (channel `meal_planner/share`: Dart calls `takeShared`, which returns `{text, subject}` or null; Android calls `shareWaiting`). `MealPlannerApp` starts it and passes what arrives to `readSharedText` + `openShared` (see the text import part below), or shows a snack (via a `scaffoldMessengerKey`). |
| `android/.../MainActivity.kt`, `AndroidManifest.xml` | Keeps the shared text and subject until asked; `onNewIntent` for shares while running. Reads `EXTRA_TEXT` (SEND) or `EXTRA_PROCESS_TEXT` (PROCESS_TEXT) with `getCharSequenceExtra` (styled text too). INTERNET permission, SEND and PROCESS_TEXT ("Add recipe") text/plain filters, `launchMode="singleTask"`. |
| `features/library/library_screen.dart` | "From a link" enabled in `LibraryFab`'s sheet ("Paste one, or share it from Chrome"). |

**Tests (46 new):** `test/importers/small_parts_test.dart` (durations, links, cleanText, brackets, yields, times, steps, photo choice, tag matching), `test/importers/web_recipe_parser_test.dart` (synthetic pages shaped like real ones: Yoast @graph with references and sections, a top-level list, HTML instructions, broken JSON, several recipes, borrowed og title/photo, microdata, og-only, block pages, site-name removal), `test/data/recipe_importer_test.dart` (`MockClient`: photo saved and tags matched, charset, non-image photo, https upgrade, 403/404/no connection, nothing to import), `test/features/import_test.dart` (the "+" sheet with a faked clipboard through Save; back + Discard deletes the photo; refusal + Type it in instead; a share at start-up and while running, via a faked `meal_planner/share` channel; text without a link). `pumpApp` takes `overrides:`.

**Checked against real sites** (session 4, the app's own headers): imports fully from Allrecipes, Serious Eats, Simply Recipes, Budget Bytes, BBC Good Food, RecipeTin Eats, NYT Cooking, Love & Lemons, Bon Appétit, food.com, Tasty, Minimalist Baker, Cookie and Kate, Pinch of Yum, King Arthur, Sally's Baking Addiction. **Food Network refuses (403)** and gets the message. BBC only offers small photos (440 px).

**Checked on the emulator** (release build): a share while the app is open goes to the running app (Love & Lemons: photo, 8 servings, Snack + Appetizer, ingredients and steps), Save shows the recipe page with the photo; a share with the app closed opens straight into the import (BBC: Dinner + Main); back asks "Discard changes?"; Allrecipes imports (Italian + Dinner, 195 min total kept); Food Network shows the refusal screen; `cmd package query-activities -a android.intent.action.SEND -t text/plain` lists Meal Planner next to Chrome and Messages.

**Not checked:** Chrome's actual share sheet tapped by hand (Android lists the app as a target, and the SEND intent works); the "+" sheet's clipboard pre-fill on a device (Android 12+ shows a "pasted from your clipboard" toast); the phone itself.

### Done in session 4, part 3 (after the owner's first try on the phone)
- **D-027, no duplicate names:** `domain/recipes/recipe_names.dart` (`recipeNameKey`, `DuplicateRecipeName`); `RecipeRepository.sameNameAs` and the check in `saveRecipe`; the editor's message (`_titleError`, `_showTitleError` scrolls `_scroll` to the top, L-030; `_checkName` for imports); `loadSampleRecipes` skips taken names (`sampleTitles` removed).
- **Paste messages:** "Nothing's copied. Copy the recipe's text, or its link, first." / "The copied text isn't a recipe. Copy its ingredients and steps, or its link."
- Tests: 5 new (name key, repository rule, samples skip, editor refusal, import shows it at once) plus the paste message case.
- Lessons: L-029 (noise rules vs real lines), L-030 (lazy slivers and `ensureVisible`), L-031 (phone bugs leave no trace in release; screenshots and privacy).

### Done in session 4, part 2 (1b: recipes from shared or copied text)
After link import was built, the owner asked how to handle "every type of website" (they suggested saving pages as PDF, and asked whether AI would be needed). Agreed: text first, by rules; an in-app browser later if needed; screenshots, photos and PDFs with Phase 2's OCR; AI optional later. Decision: **D-026**.

| File | What it is |
|---|---|
| `importers/text_recipe_parser.dart` | `TextRecipeParser(newId:).parse(text, link:, subject:) → ImportedRecipe` (always; `complete` = 2+ ingredients, 2+ steps, or one of each, else all the text goes into `notes`). Not a `RecipeParser` (no page URL needed). Lines are split into sections by headings (`_headingOf`); `_Facts.read` takes labelled times/servings/cuisine/category/keywords anywhere (in ingredient and step sections only with a colon or "time", so "Cook 10 minutes." stays a step); `_isNoise` drops buttons, ratings, "1x 2x 3x", "Cook Mode", and (outside notes) sign-up/affiliate lines. `_ingredientTexts`: bullets, price notes, brackets, "For the X" and Title-Case group lines above quantities → "X:" headings. `_stepDrafts`: numbering lines skipped, "X:" and Title-Case lines → step groups. Steps right after ingredients without a heading switch sections (a numbered line, or two sentences in a row). Without an "Ingredients" heading, `_Loose` judges each line (quantity → ingredient, numbered/sentence → step, first short line → name, sentences before the first ingredient → description). Name fallback: subject (site name removed), then `titleFromLink`. |
| `importers/shared_text.dart` | `readShared(text, subject:, newId:) → SharedLink / SharedRecipe / SharedNothing` (rules in D-026). |
| `importers/links.dart` | `firstWebLink` now drops Chrome's `#:~:text=` fragment; `withoutLinks`; `withoutSiteName` (moved from the web parser); `titleFromLink`. |
| `importers/iso_duration.dart`, `schema_recipe.dart` | `durationMinutes` (ISO or "1 hour, 15 minutes", moved from the schema reader) and `servingsFrom` (public), shared by both parsers. |
| `features/import/import_screen.dart` | `pasteRecipe(context)` ("+" → Paste a recipe; snack "Copy a recipe first: its text or its link"), `readSharedText`, `openShared(router, shared)` (false = nothing to open), `_loadTags` (shared with `ImportScreen`), `PastedRecipeScreen(recipe)` at `/recipe/paste` (`extra` = the `ImportedRecipe`): matches tags, then the editor with "Filled in from the recipe's text on site.com. Check the ingredients and steps, then Save." or the Notes message. |
| `app/router.dart`, `features/library/library_screen.dart`, `recipe_editor_screen.dart` | `Paths.pasteRecipe` (before `/recipe/:id`); "Paste a recipe" in the "+" sheet; a draft with only notes counts as pre-filled (back asks first). |

**Tests (24 new):** `test/importers/text_recipe_parser_test.dart` (a WPRM-shaped card with buttons, prices, groups, a sign-up form, "Cook 10 minutes.", "2 star anise"; a Tasty-shaped card with description, numbered steps, equipment and nutrition; step groups; steps without a heading; text without headings; "5-Minute Mug Cake" and "Diet Coke Chicken" as names; Chrome quotes + highlight link; subject names; the Notes fallback; `readShared`; link helpers; `durationMinutes`), and 3 new widget tests in `test/features/import_test.dart` (a shared card through Save with link and Mexican tag; "Paste a recipe" empty then with text; no-recipe text in Notes, back asks). The share fake now answers `takeShared` with a map.

**Calibrated on real cards** (their text via `blockText`, close to what Chrome copies): Budget Bytes, Pinch of Yum, Sally's Baking Addiction, RecipeTin Eats all sort correctly (names, groups, prices removed, times, servings incl. "2 dozen" → 24, equipment, cuisine/category). Left alone: Budget Bytes' "See how we calculate recipe costs here." becomes a step if selected.

**Checked on the emulator** (release build `05dfec9`): a SEND of a copied card in quotes + highlight link with the app closed → editor with name, 4 servings, 10 + 20 min, American tagged, groups "Chicken Pasta"/"Cajun Seasoning", 2 steps, source link without the fragment; back asks, Discard; a SEND with a subject while running → name from the subject, prices removed; a PROCESS_TEXT of a headingless omelette → name, 1 serving, Save → recipe page; a link share still imports (Love & Lemons); "Paste a recipe" with an empty clipboard → the snack; the "+" sheet with four items clears the nav bar. `cmd package query-activities -a android.intent.action.PROCESS_TEXT -t text/plain` lists Meal Planner.

**Not checked:** Chrome's real selection menu and share sheet by hand (what exactly Chrome puts in the text and subject; the parser handles quotes and the highlight link either way); "Paste a recipe" with real copied text on a device (the emulator clipboard can't be set from adb; a widget test covers it).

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

**Later in session 3 (after the first phone install):**
- The owner asked not to do anything on GitHub: Claude now pushes and merges, without pull requests (**D-023**). Reading the saved GitHub sign-in to open a PR through the API was blocked (**L-026**).
- The owner's feedback from the phone (**D-024**): the big Cook button is gone (cook mode is in the ⋮ menu) and the recipe page keeps the screen on (`lib/features/common/screen_awake.dart`, counted); the Time filter reads "Less than …" with a "Custom…" minutes chip (`_TimeSheet` in `library_screen.dart`); long-press multi-select in the library with Select all and Delete plus Undo (`librarySelectionProvider`, read by `HomeShell` for back and the "+"; `RecipeRepository.deleteAll`).
- Found by the new custom-time test: `askText` disposed its controller while its dialog was still closing (**L-023**); the dialog now owns it (`_TextDialog` in `sheets.dart`).
- Tests: 80. New ones: the time filter, multi-select (delete plus Undo, select all, back and a new search end selecting), and the screen-on counter across the recipe page and cook mode.
- The owner tried the update and said it works, so Phase 1a was merged into `main` and pushed.
- Lessons about working alongside other Claude sessions and about test fonts: **L-024**, **L-025**.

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

## Next steps (start here in a new session)

### 1. The owner tries 1b2 on the phone, then merge (D-028, D-029)
Built, checked on the emulator, and **installed on the phone** (session 5; the build from `7ed1835`, whose later commits are docs only). Left to do:
1. (Done.) If it ever needs reinstalling: ask the owner to plug in the phone with **Auto Blocker off** (L-013), message a busy Reminders session first, `git checkout phase-1b2-in-app-browser`, `flutter build apk --release`, check the signer digest (`fc952658…77de`), `adb -s R5GL40DL5CR install -r build/app/outputs/flutter-apk/app-release.apk`.
2. (Done.)
3. The owner tries it (the phone now has the 1c build, which includes 1b2): share a Food Network recipe link to Meal Planner → "Open the page" → "Get recipe" → Save. The owner was asked in session 7; no answer yet.
4. When they say it works: write the message below to `scratch/merge_msg.txt`, then `git checkout main && git pull --ff-only origin main && git merge --no-ff phase-1b2-in-app-browser -F scratch/merge_msg.txt && git push origin main`.

```
Phase 1b2: in-app browser for sites that refuse apps

- When a link import fails in a way a browser might fix (the site
  refuses apps, like Food Network; the page had no recipe data; a
  timeout or server error), the failure screen offers "Open the page".
- The page opens inside the app (a WebView with its own User-Agent:
  the owner is the one viewing it, D-025, D-029). Scroll, close pop-ups,
  follow links; back goes back in the page, ✕ closes.
- "Get recipe" reads the page as it is and fills in the editor like any
  link import: name, photo, servings, times, ingredients, steps, tags.
  On a page without a recipe it says so and stays open.
- Photo servers get 10 s to answer (L-032). Food Network's refuses the
  app, so its recipes come without a photo.
- New dependency: webview_flutter 4.14.1.
- Tags can be renamed and deleted (D-031, the owner's report "I added
  a tag but now I can't delete it"): press and hold a tag in the editor
  or a Library filter sheet.

Tests: 170 (15 new). Checked on the emulator and on the phone.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
```

### 2. The meal planner and calendar (1c), on `phase-1c-planner`
The owner chose it (D-028); their defaults are D-030, their calendar notes D-033, and the screens' behaviour D-034. All four code steps are done and pushed (session 6). The branch is stacked on `phase-1b2-in-app-browser`: once 1b2 is merged, `phase-1c-planner` merges into `main` normally (no rebase needed).

**Left to do (e):**
0. (Done in session 7.) The D-035 fixes: analyzed, tested (217), committed as `7478886`, pushed.
1. (Done in sessions 6 and 7.) The emulator check, then the recheck of the four fixes.
2. (Done in session 7, 19:08.) Installed on the phone from `7478886`. To reinstall: `git checkout phase-1c-planner`, rebuild (the APK in `build/` is now 1d's), check the signer, `adb -s R5GL40DL5CR install -r …`.
3. The owner tries it: load the samples if the library is small, Plan a week → Generate → tweak → Save; mark a meal made; "Add to plan" from a recipe. **Asked in session 7; waiting for their answer.** If they report a problem, fix it on `phase-1c-planner`, then `git checkout phase-1d-shopping-list && git merge phase-1c-planner` to carry the fix up.
4. Merge in order once the owner says both work: 1b2 first (§1), then `git checkout main && git pull --ff-only origin main && git merge --no-ff phase-1c-planner -F scratch/merge_msg.txt && git push origin main` with this message:

```
Phase 1c: meal planner and calendar

- The Plan tab is a calendar: today through next week, each day's
  meals, how many people it feeds, and the shopping day (D-033).
- Tap a meal to open its recipe; press and hold for its sheet: made or
  skipped, people and servings, lock, another recipe, move, delete
  with Undo. "+" on a day, or "Add to plan" on any recipe, adds one.
- "Plan a week": the rest of this week or next week, from a preset,
  then Generate. The planner (D-008, D-030) picks recipes by meal tag,
  time and effort limits, exclusions and a no-repeat window, favoring
  favorites and shared ingredients, and cooks dinner twice as big for
  the next day's leftovers.
- The proposed plan can be tweaked before saving: lock, another
  suggestion, pick a recipe, remove, new suggestions (D-034).
- Side dishes, sauces and desserts aren't planned as a meal by
  themselves; "Add to plan" starts on the recipe's own meal (D-035).
- Plan settings: meals, days, people, shopping day, leftovers, busy
  days, recipes/tags/ingredients to leave out, variety; saved as
  presets (rename, default, delete).
- Schema v2: meal plans, planned meals, presets (D-032), with a tested
  migration.

Tests: 217 (47 new). Checked on the emulator (incl. the v1 → v2
upgrade) and on the phone.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
```

**Not built yet (later, if the owner wants them):** a month view (D-033); past days on the calendar; adding "eat out" or "skip" by hand (the data model has the modes); cuisine weights on the settings screen (kept in the JSON); recipe photos on the proposed plan.

**Timers (1f, after 1c or later; the owner had asked for them in session 3, D-024):** D-010 has the full spec: several named timers at once; each stores its **end time**; pause, resume, +1 min, reset, cancel; a timer bar above the bottom nav (and in cook mode) showing the next to finish; a live countdown notification, and an alarm-style one with sound, vibration, Stop and +1 min when it ends; ask once for the exact-alarm permission ("Alarms & reminders"). The owner's entry points: a **Timer** button on the recipe page where Cook was (next to the disabled "Add to plan"), and tapping a step's "⏱ 9 min" label (`TimerLabel` in `recipe_parts.dart`) to start that step's timer. Per CLAUDE.md, only a notification service schedules notifications, never a screen. 1e's prep reminders will use the same service, so design it for both. The timer math (time left, formatting) goes in `lib/domain/` with unit tests. Notification packages have native Android parts: build the APK in the same session (L-008), and check the manifest permissions (notifications, exact alarms) and Samsung's battery settings on the phone.
Timers could also suggest a step's time from its text ("bake for 25 minutes"), for imported recipes, which never come with step timers.

### 3. The shopping list (1d), on `phase-1d-shopping-list`
The owner's answers and the design are in **D-036**, the screen's choices in **D-037** and **D-038**, and what exists in "Done in session 7, part 2", "Done in session 8" and "Done in session 9". Everything is built, tested (260), checked on the emulator and pushed; the branch is stacked on `phase-1c-planner`, so merge 1b2, then 1c, then this one.

**Left to do:**
1. (Done in session 9.) The emulator recheck, and the badge fix (`01bfe07`) checked there too.
2. (Done in session 9, 20:11.) **Installed on the phone**: `adb -s R5GL40DL5CR install -r` of the APK rebuilt from `86efbbf` (code as `01bfe07`), signer `fc952658…77de`, `firstInstallTime` unchanged (00:26:57), so the owner's data is kept; the v2 → v3 upgrade runs when they open it. The phone now has 1b2 + 1c + 1d. **Waiting for the owner to try all three.** If they report a problem in 1d, fix it here; in 1b2/1c, fix it on that branch and merge it up (§2 step 3). For reinstalling later, the steps were:
   **The phone**, together with 1b2/1c or after the owner approves those (they're waiting on the owner, §1/§2). Ask the owner to plug it in with Auto Blocker off (L-013), check `ListAgents`, build from this branch, check the signer, `adb -s R5GL40DL5CR install -r …`, check that `firstInstallTime` is unchanged (the v2 → v3 upgrade runs when the app opens). Tell the owner what to try: open Shopping; tick things; press and hold an item ("I always have this", aisles); "+"; Share to Messages or Keep; the chips; the 🛒 on a calendar day.
3. **Merge** once the owner says it works, after 1b2 and 1c: write the message below to `scratch/merge_msg.txt`, then `git checkout main && git pull --ff-only origin main && git merge --no-ff phase-1d-shopping-list -F scratch/merge_msg.txt && git push origin main`. Fill in the phone line to match what actually happened.

```
Phase 1d: shopping list

- The Shopping tab lists everything the next shopping trip's meals
  need, worked out from the plan each time, so it never goes stale
  (D-036): one line per item, merged across recipes ("Garlic · 4
  cloves + 1 head"), scaled to each meal's servings, rounded up to
  what can be bought, by aisle in store order.
- Trips: the meals the next shopping day buys for; chips switch
  between this trip and the next (D-036, D-037).
- Tap ticks an item (struck through, to the end of its aisle). Press
  and hold: which meals need how much, "I always have this", the
  aisle. Staples are folded under "You probably have".
- "+" adds an item by hand; it carries over until ticked (a list of
  only those says no meals are planned yet). Share sends what's left
  through Android's share sheet. Untick all. Undo everywhere.
- A shopping day's 🛒 on the calendar opens what that day's shop buys
  (D-038).
- Reads units behind sizes ("1 large bunch thyme"), drops "cut into
  chunks"-style notes from names, knows "bulb" (D-037).
- Schema v3: shopping items and preferences, with a tested migration.

Tests: 260 (43 new). Checked on the emulator (incl. the v2 → v3
upgrade) and on the phone.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
```

**Later, if wanted:** amounts rounded to what shops sell (packs, cans); the pantry (Phase 2) subtracting what's at home; merging a hand-added item with a planned one of the same name; an "eat out"/"skip" button on the calendar (D-034) wouldn't affect the list (only cook meals count).

### Unverified spots to watch
- Imported photos aren't resized (sizes weren't measured; the cap is 15 MB, and the photo choice prefers about 1000 px when a site offers sizes). Worth a look before backup (1g) zips them.
- A photo downloaded by an import that's still loading when Android kills the app stays behind (the same gap as photos picked mid-edit).
- Pages that need JavaScript to show their recipe data won't import (none seen among the sites tried).
- `image_picker`: Android can kill the app while the camera is open (`retrieveLostData` isn't handled). Fine for now; note it if it happens on the phone.
- `formatCents` uses `NumberFormat.simpleCurrency()` with the default locale (en_US → "$").
- Photos left behind if the app is killed mid-edit aren't cleaned up. A sweep could come with backup (1g).
- Dragging a step while its box has focus: each tile now owns a `FocusNode`, and the drag proxy is a separate tile with its own. Check on the phone that dragging keeps the text and the keyboard behaves.

### Merge messages
Each sub-phase's merge into `main` carries what a PR description would have (D-023): a title line, what it adds, the test count, and what to try on the phone. Phase 1a's is `429d204` (`git log --merges -1 main`).

---

## Owner to-dos
- If the library looks "cut off" again, or "Paste a recipe" seems to do nothing: take a screenshot right then (power + volume down) and say which message showed (L-031).
- Back up `B:\Personal\MealPlanner_Keys\` (the signing key: without it, updates can't install over the app, and uninstalling wipes its recipes, D-003).

---

## File map from part 1 (`lib/`), still accurate
| File | What it is |
|---|---|
| `app/app.dart` | `MealPlannerApp(dynamicColor:)`, one `GoRouter` per instance, wallpaper seed color (fallback `0xFF3B7A57`), `buildTheme()`. |
| `features/common/coming_soon.dart` | Placeholder body (Pantry and More still use it). |
| `data/db/tables.dart` | All tables, the `SyncedRow`/`RecipeChild` mixins, `newId()` (UUID v4). |
| `data/db/database.dart` | `AppDatabase([QueryExecutor?])`: the default is the file `meal_planner`; tests pass an in-memory one. `schemaVersion` 3 (v2: D-032, v3: D-036), seeding, foreign keys. |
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
6. Screenshot: `adb exec-out screencap -p > scratch/shot.png` (`scratch/` is git-ignored). To take two in one device-side command (a choice, then its snack's Undo, L-041): `adb shell "input tap X Y; sleep 1.2; screencap -p /sdcard/d1.png; …"`, then `adb pull`. **In Git Bash, prefix `adb pull`/`adb shell rm` with `MSYS_NO_PATHCONV=1`**: otherwise `/sdcard/d1.png` is rewritten to `C:/Program Files/Git/sdcard/d1.png` (paths inside the quoted `adb shell "…"` string are left alone).
7. Drive it:
   - `adb shell input tap X Y` (pixels on the 1080×2340 screen; dp × 2.8125 = px). The bottom-nav labels sit at y ≈ 2090; tab x centers are about 108, 324, 540, 756 and 972.
   - `input text "word%sword"` (`%s` is a space);
   - dark mode: `adb shell "cmd uimode night yes"`.
8. Share a link to the app, as Chrome does (works whether it's open or closed): `adb shell "am start -a android.intent.action.SEND -t text/plain --es android.intent.extra.TEXT 'https://www.loveandlemons.com/hummus-recipe/' -n com.personal.meal_planner/.MainActivity"`. Check it's a share target: `adb shell cmd package query-activities --brief -a android.intent.action.SEND -t text/plain`.
   - Shared **text** works the same way: put the multi-line text in a bash variable and pass `--es android.intent.extra.TEXT '$TEXT'` (add `--es android.intent.extra.SUBJECT '…'` for a subject). Don't escape `$` or newlines: inside single quotes the device shell keeps them as they are (escaping `$` put stray backslashes into the text in session 4). Avoid `'` in the text.
   - The selection menu's "Add recipe": `-a android.intent.action.PROCESS_TEXT --es android.intent.extra.PROCESS_TEXT '…'`.
9. Which app is in front: `adb shell dumpsys activity activities | grep -m1 topResumedActivity`.
10. When the phone and the emulator are both connected, pass `-s R5GL40DL5CR` (phone) or `-s emulator-5554` to adb, and `-d` with the same ID to `flutter run`.

The emulator has the 1d build (`01bfe07`, session 9; schema v3), with the samples, "Cheese toast", an imported "BEST Hummus", "Perfect Roast Chicken" (Food Network), "Two-Egg Omelette" from text, and a saved plan for Tue 15 – Sun 20 Dec 2026 (shopped Tue 15). The shopping list there has no ticks, no hand-added items and the default staples. The Reminders app is installed there too (with sample data), and its sessions use the emulator as well: don't uninstall it or clear its data, and ask a busy session before driving the emulator. Tap coordinates on a sheet: take a screenshot first (L-038). The Plan tab's "Plan a week" button is at about (830, 1856); the Shopping tab's share button at (877, 147).

## Environment notes
- Windows 11. Flutter 3.38.7 at `B:\MoreApps\Flutter\flutter` (on PATH), Dart 3.10.7, Java 17 (Eclipse Adoptium), Android SDK at `%LOCALAPPDATA%\Android\Sdk` (platforms 34 and 36, build-tools 36.1.0). **Shared with Reminders: don't `flutter upgrade`.** The app targets SDK 36 (Android 16), so predictive back applies (L-014).
- **Code generation:** `dart run build_runner build --force-jit` (L-016).
- **Tests with the database** use `NativeDatabase.memory()`. On Windows, sqlite3 2.9.4 falls back to the system's `winsqlite3.dll` when there's no `sqlite3.dll`, so no setup is needed.
- adb isn't on PATH: `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`. To check an APK's signer, use `build-tools/36.1.0/apksigner.bat verify --print-certs <apk>` (L-015).
- Phone: Galaxy S25 FE, model `SM-S731U1`, adb serial `R5GL40DL5CR`, Android 16 / One UI 8. 1080×2340 px at density 450 = **384×832 dp**, **3-button navigation**. USB debugging is already on (set up for Reminders); Auto Blocker must be off to install (L-013).
- Emulator: `Medium_Phone_API_36.1` (x86_64 Google Play image), set up to match the phone.
- `flutter doctor` warns about cmdline-tools and licenses. That's harmless (L-001). Gradle cache trouble: L-002. Git commits: Bash with a heredoc (L-003).
- Python 3.10 is installed (handy for one-off data prep, e.g. trimming the USDA datasets in Phases 2 and 4). Node and the `gh` CLI aren't installed.
