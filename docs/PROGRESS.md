# Progress & handoff

Updated at the end of every working session. Newest status first. Read it
together with `DECISIONS.md` and `LESSONS.md`. These docs are meant to be
enough on their own: you shouldn't need an earlier session's transcript.

---

## Status as of 2026-12-16 (session 21)

| Phase | State |
|---|---|
| 0a. Git repo + project docs | ✅ Done, pushed (commit `48de9c6`) |
| 0b. Flutter project, signing, app shell | ✅ Done, pushed (commit `3613868`) |
| 1a. Recipe library | ✅ Done, on the phone, merged into `main` (`429d204`, session 3). |
| 1b. Link import | ✅ **Merged into `main` as `dbb1931`** (session 5, at the owner's say-so). On the phone since `aae097a`. Includes recipes from shared or copied text (D-026) and no duplicate names (D-027). |
| 1b2. In-app browser (+ tag rename/delete, D-031) | ✅ **Merged into `main` as `6431c41`** (session 9; the owner: "both worked"). |
| 1c. Planner + calendar | ✅ **Merged into `main` as `b03fbb1`** (session 9). |
| 1d. Shopping list | ✅ **Merged into `main` as `1148d8c`** (session 9). On the phone since session 9, 20:11 (the build from `86efbbf`, same code as `main`). |
| 1c2. Shopping periods + calendar | ✅ **Merged into `main` as `1feeb09`** (session 17; the owner: "functioning without bugs from what I've done so far"). On the phone since session 17, 09:33:48 (the APK from `8c423be`, the same code as `main`; schema v4). 318 tests. |
| 1c4. Plan tab and settings, from the owner's try of 1c2 | **All four steps written and tested** on `phase-1c4-plan-tweaks` (pushed), in `b:\Personal\Meal-Plan_Repo` (D-052 to D-057). Step 1, the shopping list's refresh (`2856502`); step 2, Breakfast/Lunch/Dinner on every day (`3c61dbb`); step 3, ⋮ on each period in the list (`5fbccf1`); step 4, plan-wide settings, "Set each day on its own", total/prep/cook limits, Must include (`a52929a`, session 19, D-057). **Emulator check done (session 20):** everything passed but three things, fixed in `ba0b5e7` (D-058); **rechecked in session 21: passed**, plus one fix (`39070c1`: the dragged copy's "Move to …" line fits). 337 tests. **Next: the rest of 1f's emulator checklist** (the owner asked; about half done in session 21), then 1c4 on the phone, the owner's try, the merge ("Next steps" §1). |
| 1d2. Shop for recipes | Planned, **after 1c4, by the same session** (the owner's choice, D-054; D-052 item 2, D-053 item 1): a recipe's own shopping list on its page, "Add to shopping list"; "Shop for these" from the Library's selection; the Shopping tab shows a period's list or everything. Schema v5 (or v6: the first schema change to reach the phone takes v5, D-054). |
| 1f. Timers + cook mode switch | Planned, proposed earlier than before (D-053): D-010's timers, and a Cook mode switch on the recipe page. |
| 1c3, 1h | Planned (D-039, D-052): sides/desserts/drinks; nutrition and cost estimates, then the cost and nutrition settings and daily targets. |
| 1e, 1g, 2–5 | Not started. Proposed order (D-053, to confirm with the owner): 1c4 → 1d2 → 1f → 1c3 → 1h → 1e → 1g → Phase 2 → Phase 3 (with a month calendar and history, D-053) → … → Phase 5 (sharing). |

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

### Done in session 21 (the recheck of `ba0b5e7` passed; the copy's line fits, `39070c1`)
The owner said "continue app". `ListAgents`: every peer idle (1f, 1h, Reminders), so nobody was messaged before driving the emulator (L-024: message a *busy* session). PC memory 1.6 GB free of 15.4 GB; the emulator was alive (uptime advancing), no Gradle daemon running; each build took about 2 minutes and its daemon was stopped right after (`gradlew --stop`).
- **Recheck of `ba0b5e7` on the emulator** (APK from `8b6ec7d`, signer `fc952658…77de`, `install -r`, `firstInstallTime` 2026-12-14 22:45:42 kept; emulator date Wed 16 Dec, 14:11). **Passed:**
  - Honey garlic salmon (today's dinner, leftovers, locked) dragged over Thu 17's "Breakfast +" → the copy's line "Move to tomorrow's breakf…" (**cut off**, see below); over "Lunch +" → "Move to tomorrow's lunch"; back over its own meal → "Leftovers"; let go there → nothing changed.
  - **Edges with empty boxes:** held at the bottom edge the list scrolled to Mon 21 ("Move to Monday's dinner", meal outlined); onto Mon 21's "Lunch +" → "Moved to Monday's lunch" + Undo. Then the same gesture back (L-060) through the top edge: the list scrolled up past Fri 18 ("Move to Friday's lunch") to Mon 14 at the top (earlier days above today; over a past day "Move to lunch on Tue 15 Dec"). A drop aimed at today's "Dinner +" at y = 1870 px landed on Fri 18's lunch: the target was inside the 48 dp bottom edge zone, so the list kept scrolling until the finger lifted (a scripting mistake, the edge scroll doing its job). Dragged back from there onto today's "Dinner +" → "Moved to today's dinner"; the emulator's data is as before (the salmon was locked already).
  - Plan meals → Adjust → Total "Up to 30 min", Must include Easy pad thai → Generate: the warning "Easy pad thai is on the earliest meal it fits, dinner on Mon 21 Dec, but its green onions may not keep until then: about 3 days from the shop."; pad thai on Mon 21's dinner with "Freeze the shrimp when you shop" / "The green onions may not keep until then", its leftovers on Tue 22's lunch ("Every Tuesday: lunch from leftovers"); every planned meal ≤ 30 min. Backed out without saving. No Flutter errors in logcat.
- **Fixed, `39070c1`:** the dragged copy keeps no lock or ⋮ (`_MealRow(actions: false)`), so its line has ~66 dp more: "Move to tomorrow's breakfast" now shows whole on the emulator (rechecked with the APK from `39070c1`). The drag test checks the copy has no "Meal options"; mutation-checked (restored from a copy, L-058). 337 tests, analyze clean. D-058 and L-066 have a line each.
- **1f's emulator checklist, about half done** (the owner's request from session 20; 1f's code, not changed here). The owner asked "what is left" (answered: the timers check, 1c4 on the phone, their try, the merge, then 1d2), then "alarm still ringing btw" (the emulator's alarm was audible on the PC while the Recents check was set up), then "get to a good stopping point document progress lessons for handoff". Used 1f's APK as built (`B:/Personal/Meal-Plan_1f/build/app/outputs/flutter-apk/app-release.apk`, 11:06, from `fb11fe6`; `ed2e1cc` after it is docs only; signer `fc952658…77de`); `install -r` over 1c4, `firstInstallTime` kept; the manifest has POST_NOTIFICATIONS and USE_EXACT_ALARM granted. **Passed:**
  - More → "Timers – Kitchen timers, several at once". Beef tacos (Library search "tacos") shows step chips 8 min / 1 min / 5 min.
  - The "1 min" chip → the permission dialog (Allow) → snack "Started Beef tacos · step 2 · 1 min" + Undo; the bar "Beef tacos · step 2 0:59"; the chip turns into a live countdown.
  - The countdown notification ("Beef tacos · step 2 · 00:43", in Silent), expanded: the step's text, "+1 min" and "Cancel"; +1 min kept it up and moved 00:33 to 01:24. Alarm icon in the status bar.
  - At home it rang on time: channel `timer_alarm`, importance 5, `ONGOING_EVENT|INSISTENT`, category alarm, 2 actions; `USAGE_ALARM` playing; heads-up for ~6 s; it reads "Beef tacos · step 2 / Time's up / the step's text" with Stop and +1 min.
  - Stop from the notification with the app in the background → no notification; the app shows no timer, the chip back to "1 min".
  - Stop with the app **removed from Recents** (second 1-min timer; task and process gone, the alarm still ringing): Android started the app for the button's broadcast (`ActionBroadcastReceiver`), the notification went; opening the app → Plan tab, no timer bar.
  - **Known gap confirmed (D-070, 1f's):** opening the shade silences the alarm (the `USAGE_ALARM` player stops on expand), both times.
  - **To tell 1f:** the notification's large icon is Flutter's default logo (the app has no launcher icon of its own yet). And 1f's `PlanSettings.fromJson` ignores 1c4's new fields (int `maxMinutes`, `perDay`, `includedRecipeIds`) without crashing, but a 1f build saving a plan after 1c4 is on the phone would drop them: merge `main` (with 1c4) into 1f before 1f reaches the phone.
- **Not done:** the rest of 1f's list ("Next steps" §1 item 2); not yet reported to the owner in full or sent to the 1f session. **The emulator has 1f's build** (from `fb11fe6`) with no timer running; reinstall 1c4's before any 1c4 check. No plan saved this session: the data is as session 20 left it.

### Done in session 20 (1c4's emulator check; three fixes in `ba0b5e7`; D-058, L-066 to L-068)
The owner: "continue with app". Mid-session they asked "is there any way you can do timer on emulator too?" (1f's checklist; agreed for after 1c4's check, not started: "Next steps" §1 item 2), and approved restarting the frozen emulator. Then: "get to a good stopping point and document progress and lessons for handoff".
- **The emulator check** (APK from `23fbb41`, 63.4 MB, signer `fc952658…77de`, `install -r` over the 1c2 build, `firstInstallTime` 2026-12-14 22:45:42 kept; the emulator's date was Wed 16 Dec). Both peer sessions lent the emulator and asked not to be messaged when done. **Passed:**
  - Step 1: pull down on Shopping → "The list matches the plan"; ⋮ has Refresh list.
  - Step 2: today shows a full-width "Lunch +" between Breakfast and Dinner; Thu 17 shows "Breakfast +" and "Lunch +" side by side; a new period's day shows three boxes on one line. Honey garlic salmon dragged from dinner to the Lunch box and back to the Dinner box (snacks "Moved to today's lunch/dinner", L-060's undo by dragging back works); Shakshuka to Thu's Breakfast box, Undo; a tap on Thu's Lunch box → picker "For tomorrow's lunch" → "Added Cheese toast to tomorrow's lunch", Undo.
  - Step 3: ⋮ on a period row → Change dates (opens that period's sheet) / Delete period; deleting Mon 28 – Sun 3 while Mon 14 – Sun 27 is shown → "Deleted Mon 28 – Sun 3", the tab stays, Undo brings it back without switching.
  - Step 4: "Last used" read "Dinners · 1 person · leftovers for the next day's dinner · options by day", the switch on (old JSON). The Total menu opens at the left edge of its full-width row: reads fine, left as is. Total "Up to 30 min" shows in every day's summary; the switch off hides the days with its subtitle, on brings them back and Tue 22's sheet shows Total "Up to 30 min". Must include Easy pad thai → once in the plan, with its leftovers; every planned meal ≤ 30 min (checked against the samples' times, L-054); "Another suggestion" on it → Two-Egg Omelette. Not saved (repository tests cover "Last used" dropping Must include).
  - Dark mode (settings screen, Plan tab with empty boxes) fine; no Flutter errors in logcat.
- **Found and fixed (`ba0b5e7`, D-058):**
  1. The dragged copy (about 70 dp tall, nearly screen-wide) covered the 40 dp empty boxes and their outlines whole: nothing showed which of two side-by-side boxes would take the dish (L-066). Now the copy's second line says "Move to tomorrow's lunch" while over a spot that would take it (`_landing` notifier in `_PlanScreenState`). D-044/D-045 had rejected moving or shrinking the copy, so neither was done.
  2. The warning "…with food that keeps: Easy pad thai's green onions keeps about 3 days from the shop." (L-067) → "…with food that keeps. Easy pad thai's green onions may not keep until then: about 3 days from the shop."
  3. With Wed 16–Sun 20 kept, Must include put the pad thai on Fri 25, not Mon 21, though its green onions keep 3 days: the storage fallback picked at random (L-057 again). Now the earliest open meal it fits, with "Easy pad thai is on the earliest meal it fits, dinner on Mon 21 Dec, but its green onions may not keep until then: about 3 days from the shop."
  - Tests: the "every day shows Breakfast, Lunch and Dinner" drag test checks the copy's line (and that it's absent over its own meal and after the drop); a planner case in "Must include goes only on a meal it fits" (Mon and Tue kept, cod keeps a day → Wed 23 over 10 seeds, with the warning); the D-048 test's expected warning reworded. Both fixes mutation-checked from a copy (L-058). 337 tests, analyze clean, formatted.
- **The emulator froze** before the install (L-068): the guest clock kept returning to 10:51 and `adb install -r` hung over 10 minutes with 1.5 GB of 15.7 GB free on the PC. Stopped this build's Gradle daemon, then (the owner approved) `adb emu kill` and a cold boot with `-no-snapshot-load`; after a session restart it had exited and was cold-booted the same way. Free memory at the end: 2.2 GB, so check it before building (L-068).
- **Not done:** `ba0b5e7` hasn't been built or installed (the emulator has `23fbb41`'s build, with no plan saved this session: one period Mon 14 – Sun 27); a drag into empty boxes at the list's edges; 1f's checklist.

### Done in session 19 (1c4 step 4, the plan settings, `a52929a`; D-057, L-064, L-065)
The owner said "continue with app", then asked for a stopping point and a hand-off. Built step 4 as designed in session 18; every choice is in **D-057**.

| File | What changed |
|---|---|
| `domain/planner/plan_settings.dart` | `DayRule`: `maxPrepMinutes`, `maxCookMinutes`, `anyTime` (0), `limitsWith(plan)`, `effortWith(plan)`; its limits mean "as the plan" when null. New `TimeLimits(total, prep, cook)` (`allows`, `isNone`, `none`). `PlanSettings`: `maxMinutes`, `maxPrepMinutes`, `maxCookMinutes`, `maxEffort`, `perDay`, `includedRecipeIds`; `limits`, `limitsOn(day)`, `effortOn(day)`; `ruleFor` applies day rules only with `perDay`; `onlyOn` sets `perDay`; `forPreset` (was `withoutDates`) also drops the includes. `fromJson`: `perDay` missing → on if any day rule; old weekday maps under `maxMinutes`/`maxEffort` → no plan-wide limit (`_planMinutes`); a day's 0 is kept (`_dayMinutes`). |
| `domain/planner/planner.dart` | `PlannerRecipe`/`PlannerVariant`: `prepMinutes`, `cookMinutes`. `wayToCook(r, TimeLimits)`. `generatePlan`: a local `candidates(pool, key, …)` (the day's limits, effort, tags, prep-ahead); Must include reserves one meal per included id before the loop (`reserved`, typedef `_Choice`), the loop takes a reservation or the tiers' pick, then the shared tail; `others` = the library without the includes; next-day leftovers skip reserved meals; the "Nothing fits" warning lists total, prep, cook and effort. `_candidates(…, TimeLimits, …, included:)`. |
| `domain/planner/plan_editor.dart` | `suggestAnother` passes `perDay: true` and no includes (L-064); `setRecipe` uses `limitsOn`. |
| `data/repositories/plan_repository.dart` | `plannerRecipes` fills prep and cook (a variant's own, else the recipe's); `forPreset` for "Last used" and presets. |
| `features/plan/plan_format.dart` | `limitWords(TimeLimits)`; `describeDay` shows the limits in effect ("any time" / "any effort" when a day lifts the plan's); `describeSettings` adds the plan's limits and effort, and the weekday list and "options by day" only with `perDay`. |
| `features/plan/plan_settings_screen.dart` | Time (`_TimeRows`: Total/Prep/Cook rows, each a `PopupMenuButton<int>` with tooltip "Total time" etc.; 0 stands for Any time) and Effort chips; the switch "Set each day on its own" with the Days under it only while on; Must include (`_RecipeChips`, shared with Leave out; each "Recipe…" chip has a tooltip naming its list; `_include`/`_exclude` keep the two apart). `_DaySheet`: "Time" rows and Effort show the values in effect (`_setTime`, `_setEffort`: the plan's own value stores null, "Any" under a plan limit stores `anyTime` / `Effort.hard`). |

- **Tests (+15, 337 in all):** `planner_test.dart` (a new group: the switch off; JSON old and new; a day's limits looser or stricter; prep and cook limits on recipes and variants, unknown times fit; Must include exactly once over 20 seeds with its leftovers, only where it fits (meal type, a date's time limit, food that keeps; even if left out by name or not auto-planned), not again when kept, the warning, a missing include changes nothing, never on a day's leftovers meal). `plan_editor_test.dart` (`wayToCook` with three limits; "Another suggestion" with the switch off stays on the dinner; it never brings the include back; `setRecipe` under a prep limit). `plan_repository_test.dart` (prep and cook from `plannerRecipes`; Must include and dates kept with the plan, not in "Last used" or presets). `plan_week_test.dart` (a plan-wide 30-minute limit keeps the 60-minute Chili out; Must include Chili → exactly one cooked Chili, Leave out → Must include moves the chip; the switch off hides the days and their options stop applying, on again brings them back). Five older tests got `perDay: true`, three widget tests turn the switch on (`setEachDay`) and pick times from the menu (`pickTime`).
- **Checked:** plans with no Must include are identical to `HEAD`'s (a throwaway dump of 12 plans, 14 days, dinners and three meals a day, in a temporary `git worktree`, deleted afterwards). **Mutation-checked** (L-044, L-058): 20 mutations of the new code (the switch, old JSON, `anyTime`, a day's "any effort", prep limits, each part of Must include, both editor fixes, `setRecipe`, `plannerRecipes`, `forPreset`, three screen wirings), each failing a new test; restored from a copy in the scratchpad, `diff -r` clean. Format, analyze clean, full suite 337 in 1:25.
- **Not yet:** nothing of 1c4 has been on the emulator or the phone; the settings screen's look at 384 dp (the time menus' position, the switch with the Days under it) is unchecked.
- The 1f session asked for the emulator for an hour, then released it unused; nothing was installed on the emulator or the phone this session.

### Done in session 18 (1c4 steps 1 to 3; D-054 to D-056, L-061 to L-063)
The owner said "continue with app", answered the questions (D-054), and chose to run **three Claude sessions at once**. **This session's work is 1c4, then 1d2, in `b:\Personal\Meal-Plan_Repo`.** The other two are not this session's work: "Timer functionality" (1f, worktree `B:\Personal\Meal-Plan_1f`, branch `phase-1f-timers`) and "Proteins/carbs/fats/cost estimation" (1h, worktree `B:\Personal\Meal-Plan_1h`, branch `phase-1h-nutrition-cost`). D-054 has the rules they agreed: number blocks (this one: D-054–D-069, L-061–L-069), schema v5 to whoever reaches the phone first, and which files each leaves alone.
- **Step 1, `2856502`, the shopping list's refresh (D-054).** `shopping_screen.dart`: pull down on the list (`RefreshIndicator` around `_list`, which has `AlwaysScrollableScrollPhysics`) or ⋮ → **Refresh list**; `_refresh()` invalidates `periodsProvider`, `shoppingTripsProvider`, `shoppingSourcesProvider`, `shoppingItemsProvider` and `shoppingPrefsProvider`, waits for the shown trip's sources and items, then says "The list matches the plan". Two tests in `shopping_test.dart`: the list follows the plan **with no refresh** (a meal added, moved to another period, a period's dates changed); Refresh and a pull both re-read "today" after midnight (the clock moved to Mon 21 → "Shopping day: today"). L-063 came from the mutation check.
- **Step 2, `3c61dbb`, every day shows Breakfast, Lunch and Dinner (D-055, L-060).** `plan_screen.dart`: `_bySlot` always has the three (Snack only with a dish); `_runs` groups empty meals next to each other; `_EmptyMeals`/`_EmptyMeal` draw them side by side (40 dp outlined boxes, "Lunch +", a `MetaData(_DropSpot(day, slot))` each, a tap adds a recipe straight to that meal; nothing while selecting); `_DropHighlight(side:)`. "Nothing planned" is gone. `addMealInteractive(askWhen: false)` skips the meal chips (picker title "For Thursday's lunch"). A new test drags lunch to an empty Dinner and back; many Plan tests changed for taller days (L-061) and the edge test's one-frame lag (L-062).
- **Step 3, `5fbccf1`, ⋮ on each period in the list (D-056).** `period_sheets.dart`: `pickShownPeriod` returns a sealed `PeriodChoice` (`ShowPeriod`, `NewPeriod`, `ChangePeriodDates`, `DeletePeriod`); each row has a check if shown and a ⋮ (Change dates / Delete period). `plan_screen.dart`'s `_choosePeriod` acts after the sheet closes; `_deletePeriod(period, shown:)` (Undo shows it again only if it was shown). `PeriodRepository.mealDays(period)` counts the meals Change dates would delete. A new test in `plan_test.dart`.
- **Step 4 (settings) designed, nothing written** (the context ran out): the design is "Next steps" §1 below.
- **Checks:** analyze clean; **322 tests pass** (full suite at the hand-off). Nothing of 1c4 has been on the emulator or the phone yet.

### Done in session 17 (1c2 steps 5.6 to 5.8: L-056 and L-059 fixed, D-051; step 5's emulator check finished)
The owner said "continue with app". Every other Claude session was idle (`ListAgents`).
- **5.6, `57d9f96`, the parser (L-056).** `parseIngredientLine` ends the name at the first comma after a real word; a comma after describing words only (`_nameEnd`, `_onlyDescribing`, `_describingWords`, `_joiningWords` in `ingredient_line_parser.dart`) stays in the name. "1 lb boneless, skinless chicken thighs" → name "boneless, skinless chicken thighs" (the recipe page shows the line as written; the shopping row is "Boneless skinless chicken thighs" in Meat & fish, D-036 keeping "boneless"). The same bug gave "1 large, ripe avocado" and "1 cup fresh, chopped parsley" empty shopping keys. A throwaway dump of the 25 samples' 246 parsed lines (plus 19 real-world lines) before and after: the samples are identical. Tests: the parser (with near misses: "2 large eggs, beaten", "1 lb chicken, cut into pieces", "Salt, to taste") and the shopping row in `shopping_test.dart`; both fail without the fix.
- **5.7, `8c423be`, prep ahead (L-059, D-051).** `MealSlot.usualHour` (8, 12, 18, 15) and `timeOn(day)` in `plan_enums.dart`; `generatePlan(now:)` skips a recipe with a lead time on a meal whose usual time less the lead time is before `now` (in `_candidates`, no fallback tier); `PlanEditor(now: () => DateTime)` reads the clock at each `regenerate`/`suggestAnother`; `makePlan`/`generateInteractive` take `now:` (both callers pass `ref.read(clockProvider)`); `addRecipe` in `test/helpers.dart` takes `leadMinutes:`. Tests: `planner_test.dart` (12 h tonight vs tomorrow, 20 seeds; 2 h tonight; 8 h breakfast planned at 23:30, midnight, 00:30; no clock = as before), `plan_editor_test.dart` (regenerate and another suggestion; the clock moved to the night before brings it back), `plan_week_test.dart` (Plan meals at noon with only a 12 h recipe: "Nothing fits dinner on Tue 15 Dec.", tonight empty, Wednesday's dinner and Thursday's leftovers). Four mutations (the filter, each editor call, `makePlan`), each failing the right test; restored from a copy (L-058).
- **5.8:** format, analyze clean, **318 tests**, both commits pushed.
- **Step 5's emulator check, finished** (release APK from `8c423be`, 63.1 MB, signer `fc952658…77de`, `firstInstallTime` 2026-12-14 22:45:42 unchanged; the emulator's clock: Wed 16 Dec, 09:01). Plan meals → Generate (Wed 16 – Sun 27): tonight Garlic butter shrimp; 24 taps of "Another suggestion" on tonight's dinner went through all 16 recipes that fit and started again, **never Chicken tikka masala or Honey garlic salmon** (12 h), Beef bulgogi (2 h) included. The proposed rows' hints: Thu 24 Honey garlic salmon "Freeze the salmon fillets when you shop" (wraps to two lines, fine), Sat 26 Garlic butter shrimp "Freeze the shrimp when you shop"; its sheet "Freeze the salmon fillets when you shop; thaw in the fridge on Wed 23 Dec." No warnings this time. Backed out without saving. **Shopping tab:** Meat & fish rows "Boneless chicken thighs · Chicken tikka masala, Teriyaki chicken rice bowls · Freeze it", "Chicken breasts · … · Freeze it", "Roasting chicken · … · Freeze it", "Shrimp · … · Freeze it", Salmon fillets without (its meal was on the day it was planned); the item sheet "Sat 19 · Perfect Roast Chicken · ¼ · freeze it"; Share opens Android's sheet with the list as text (only its first lines preview; the "(freeze it)" wording is in a widget test). **Dark mode:** the Shopping tab, the tiles ("Frozen · thaw Fri 18"; "Frozen · thaw Sun 20" / "Heavy cream may not keep") and the meal sheet ("Keep the roasting chicken in the freezer; thaw in the fridge on Fri 18 Dec."); back to light mode afterwards. No Flutter errors in logcat.
- **On the phone** (the owner plugged it in; `ListAgents`: all idle): `adb -s R5GL40DL5CR install -r` of the APK from `8c423be` (signer `fc952658…77de`) at 09:33:48; `firstInstallTime` 2026-12-15 00:26:57 unchanged, so the owner's data is kept; the v3 → v4 upgrade runs when they open it. The owner was told what to try.
- **The owner's try of 1c2 on the phone:** "the changes you made though all seem to be functioning without bugs from what I've done so far", plus a list of improvements (D-052): empty meal rows to drag into (a dish dragged from lunch to dinner couldn't be dragged back, L-060), shop for chosen library recipes, delete a period from the list of periods (answered: past periods stay under "Earlier"), a plan-wide/per-day switch in the settings, more settings (cost, nutrition, prep/cook/total time, a dish to include), a refresh button on the shopping list. They asked for a hand-off.
- **1c2 merged into `main` as `1feeb09`** (message in "Merge messages" style; `git diff` branch vs `main` empty; pushed). The branch stays on `origin`.
- **More asks during the hand-off** (D-053): a recipe's own shopping list with "Add to shopping list"; a Cook mode switch that keeps the screen on (the recipe page already does since D-024, never checked on the phone: ask whether the screen goes dark); timers again (1f, proposed earlier); a month calendar with each day's meals as history (later, with Phase 3); sharing plans (Phase 5); food spoilage (built in 1c2, told so).
- **New:** D-052 and D-053 (the feedback, a design for each item, the proposed order, the questions to ask), L-060 (actions the owner looks for where they aren't; a drag the same drag can't undo). PLAN.md has 1c4 and 1d2.
- Seen, left alone: the item sheet's "¼" for a quarter of a roasting chicken (the recipe serves 8, the meal 2; the row itself rounds up to 1); the "+" covers a row's amount while scrolling (D-037 "Revisit if").

### Done in session 16 (1c2 steps 5.3 to 5.5: tests, the plans diff, the emulator; D-049, D-050, L-057 to L-059)
The owner said "continue with app", then asked for a stopping point and a hand-off.
- **5.3, `58a21d5`, widget tests for the storage notes.** `plan_test.dart` "food storage (D-048, D-050): …": periods Mon 14 – Sun 20 and Mon 21 – Sun 27; recipes Salmon ('2 salmon fillets') and Salad ('1 cucumber'); the helper `dinner(day, recipe, {plannedOn = 13})` adds the meal through `PlanRepository(db, now: () => DateTime(2026, 12, plannedOn, 18))`, so its `createdAt` is the day it was planned. It checks the tile and the sheet on Tue 15 (nothing), Wed 16 ("Thaw today"), Thu 17 planned on Tue 15 ("Freeze when you shop"), Fri 18 ("Frozen · thaw Thu 17"), Sat 19 ("Cucumber may not keep"), a meal marked Made (nothing), and Thu 24 in the next period. `plan_week_test.dart` "food storage (D-048): fish planned days after the shop…": a library of one salmon recipe, shopped Sun 13; the proposed rows, their sheet, and the calendar after Save plan. `plan_format_test.dart` (new) covers `storageSentences` and `storageNote`. Each test fails with its line of UI code taken out (4 mutations).
- **5.4, `efe52da`, the samples' plans before and after food storage.** A throwaway test (deleted) renamed the sample ids r00… by title so the plans could be diffed (L-057), then dumped dinners, and lunch plus dinner, over 7 and 14 days with seeds 1–5, on `c2befff` and on the branch. No meal with food that spoils. Short-lived recipes come early in a period; the late days use aglio e olio, lentil soup, quesadillas, and salmon, shrimp or pulled pork with the meat or fish frozen. **Found:** in 14-day lunch-and-dinner plans the same recipe came back 2–4 days later (aglio e olio at 4 of 6 meals in a row). **D-049:** when it must repeat, the planner repeats the recipe planned longest ago (closest repeat now 6 days). A planner test runs 20 seeds.
- **5.5, `45383c9`, the emulator** (`ListAgents`: all idle; release APKs from `efe52da`, then `45383c9`, 63.1 MB, signer `fc952658…77de`, `firstInstallTime` 2026-12-14 22:45:42 unchanged; the emulator's date is Wed 16 Dec; its period is Mon 14 – Sun 27, shopped Mon 14). **Found on `efe52da`:** (1) the tile notes wrapped mid-phrase ("2 servings · Frozen · thaw Sun" / "20"); (2) after the shop, the sheet still said "Freeze … when you shop"; (3) Tikka masala's tile didn't say its heavy cream may not keep (the sheet did); (4) Plan meals on Wed 16 put Beef tacos on tonight with "Freeze the ground beef when you shop". **All four fixed by D-050:** food for a meal planned after the shop counts from the day it was planned (`foodBoughtOn(shoppingDay, addedOn)` in `shelf_life.dart`, the later of the two; `addedOn` is `planned_meals.createdAt`; a new plan's editor counts from its first day); each storage note gets its own line on the tile ("Thaw today" / "Freeze when you shop" / "Frozen · thaw Thu 17", then "<Names> may not keep"); after the shop the sheet says "Keep the X in the freezer; thaw in the fridge on …". `PlanRepository` takes the app clock (`now:`), so `clockProvider` moved to `data/providers.dart`. **Rechecked on `45383c9`:** Sat 19 Perfect Roast Chicken "2 servings / Frozen · thaw Fri 18"; Mon 21 Chicken tikka masala "2 servings / Frozen · thaw Sun 20 / Heavy cream may not keep", and its sheet "Keep the chicken thighs in the freezer; thaw in the fridge on Sun 20 Dec." plus "The heavy cream may not keep until then: about 3 days from the shop."; Plan meals → Generate: tonight's dinner has no freeze note. Backed out without saving, so the emulator's data is unchanged. No Flutter errors in logcat.
- **Found, not fixed (L-059):** that same Generate, at 12:41, put Chicken tikka masala (marinate 12 h ahead) on tonight's dinner. Step 5.7.
- **L-058:** while mutation-checking (L-044), `git checkout <file>` wiped an hour of uncommitted edits; they were restored from a copy made beforehand. From now on, restore mutations from a copy.
- **Tests: 313** (303 + 10), analyze clean, all pushed. Not seen on the emulator yet: the proposed rows' hint lines and storage warnings in "Plan meals", the Shopping tab ("Freeze it" rows, the item sheet, the shared text), dark mode.

### Done in session 15 (L-054 rechecked; 1c2 step 5, food storage, written and tested; D-048, L-055, L-056)
The owner said "continue app", then asked for a stopping point and a hand-off.
- **The L-054 recheck on the emulator passed** (the build from `c2befff`): Plan meals → Adjust → Mon 21 "Up to 30 min" → Generate gave Spaghetti aglio e olio (5 + 15 min); four "Another suggestion"s gave Easy pad thai (25), Beef tacos (25), Garlic butter shrimp (13), Beef bulgogi (25); Chicken tikka masala (55) never came up. Backed out without saving, so the emulator's data is unchanged. No Flutter errors in logcat.
- **Step 5, `7830080`** (every choice is in D-048):

| File | What it is |
|---|---|
| `domain/storage/shelf_life.dart` (new) | `ShelfLife(days, freezes:)`, `shelfLifeFor(key, unitKeys:, name:)` (keep words, can/jar/bottle units, cured meats, "ground" + a meat word, fresh mozzarella by name, then `_rules` in order: mushroom before shellfish, bun phrases before meat, dry goods before eggs), `Perishable(name, life)`, `StorageLine`, `perishablesOf(lines)` (optional lines skipped; once per shown name, L-055), `Storage(freeze, spoils)` with `keeps`/`fresh`, `storageFor(perishables, daysAfterShopping)`, `perishableNames(items, the:)`. The sources are in the file's doc. |
| `domain/planner/planner.dart` | `PlannerRecipe.perishables`, `.fridgeDays`, `.leftoversKeep`; `defaultFridgeDays = 3`; `generatePlan(shoppingDay:)`; the fallback tiers `_tiers` (repeats → a day's leftovers → storage) with a warning each; `_candidates(keepFor:, daysAfterShop:)`; `recipeWeight(daysAfterShop:)` ×2 for food keeping ≤ 4 days while fresh; next-day leftovers need `leftoversKeep >= 1`. |
| `domain/planner/plan_editor.dart` | `shoppingDay` (passed to both `generatePlan` calls); `storageAt(key)`. |
| `data/repositories/plan_repository.dart` | `plannerRecipes()` fills `perishables` and `fridgeDays`; `watchPerishables()` (recipe id → perishables). |
| `features/plan/plan_providers.dart`, `plan_format.dart` | `perishablesProvider`; `storageHints`, `storageSentences`, `freezeNote`. |
| `features/plan/plan_week.dart`, `plan_result_screen.dart`, `plan_screen.dart`, `meal_sheet.dart` | `makePlan` passes the shopping day; the proposed row's hint lines and its sheet's sentences; the calendar tile's note (`_MealRow.note`, from `_DishActions.freezeNote`); the meal sheet's sentences (the period of the meal's day gives the shopping day). |
| `domain/shopping/shopping_list.dart`, `features/shopping/*` | `ShoppingLine.mustFreeze(source, shoppingDay)`, `freezeDays`; `ShoppingRow.freezeText` ("Freeze it" / "Freeze what's for …") in the row's detail; the item sheet's "· freeze it"; the share text's "(freeze it)" / "(freeze some)". |

- **Tests (+14, 303 in all):** `test/domain/shelf_life_test.dart` (new, 8), `planner_test.dart` (+4: the storage filter by day and shopping day; repeats before storage, and the storage warning; leftovers only from a dish that keeps; the weight boost), `plan_editor_test.dart` (+1, `storageAt`), `plan_repository_test.dart` (+1, `plannerRecipes` and `watchPerishables`); `shopping_test.dart` now expects "Chili · Freeze it" and "(freeze it)" in the shared text. Analyze clean.
- **What it does to the samples** (a dump of every sample's perishables, then deleted): bell pepper (4 days) keeps chili, sheet-pan chicken, Greek salad and shakshuka to the first 5 days of a period (shop day + 4); late in a 7-day period the dinners that keep are aglio e olio, lentil soup, quesadillas, tuna melt, and the salmon, shrimp and pulled pork meals with their meat or fish frozen.
- **Found, not fixed (L-056):** "1 lb boneless, skinless chicken thighs" parses as an ingredient named "boneless". Step 5.6 below.
- Government food-safety sites (foodsafety.gov, fsis.usda.gov, okstate.edu) answered 403 to the fetcher; per L-027 they weren't retried. The FoodSafety.gov chart was read from the PDF copy at vdh.virginia.gov.

### Done in session 14 (1c2 step 4b, the screens; 4c, the emulator check; D-047, L-054)
The owner said "continue with app", then asked for a stopping point and a hand-off.
- **4b, `12f66b8`** (every choice is in D-047): the FAB is **"Plan meals"** and plans the shown period from today (`plan_week.dart`: `daysToPlan`, `NewPlan`, `makePlan`, `generateInteractive`, `PlanFab`, `planMealsInteractive`, `_PlanSheet`, `PlanSettingsArgs`; `PlanWeek` and `day.dart`'s `nextShoppingDay`/`currentPeriod`/`nextPeriod` are gone). The sheet's date row opens Change dates (moved to `period_sheets.dart`: `changeDatesInteractive`, `undoPeriodEdit`). The settings screen (`plan_settings_screen.dart`): Meals, People, Leftovers, **Days** (one row per date; text from `describeDay` in `plan_format.dart`), Leave out, Variety with "Custom…" (1–60 days), and `_DaySheet` (Meals, Leftovers, Ready in, Effort, Leave out, the "Every Monday" switch). `describeSettings` says "options by day". `test/features/plan_week_test.dart` rewritten (8 tests).
- **4c, the emulator** (build from `12f66b8`): every D-047 screen at 384 dp, light and dark; Change dates from the sheet; Mon 21 set to "up to 30 min · no oven", Tue 22 to "Lunch from leftovers" with "Every Tuesday" on → the result screen ("13 days from today") had Tue 22's lunch as leftovers of Mon 21's dinner, and today's (a Tuesday) warning "No meal before lunch on Tue 15 Dec …"; saved ("Plan saved: Tue 15 – Sun 27"); Plan meals again → "Last used" says "options by day" (the Tuesday rule) and the settings show no Mon 21 options (dates aren't kept, D-047). Logcat: no errors.
- **Found L-054:** Mon 21's dinner was Chicken tikka masala (prep 20 + cook 35) despite "up to 30 min". The planner read the raw `totalMinutes` column, empty for recipes that give only prep and cook. Fixed in **`c2befff`**: `wayTotalMinutes` in `domain/recipes/recipe_draft.dart`, used by `plannerRecipes` and the recipe page; 2 new tests (289 pass, analyze clean). The fixed build is installed on the emulator, but the recheck there wasn't run (step 4.3 below).
- Also in `c2befff`: the Plan meals sheet's date row lost its leading calendar icon (two calendar icons side by side looked doubled; D-047 notes it).

### Done in session 13, part 2 (1c2 step 4a: day rules in the planner; D-046, L-053)
Still "continue app"; near the end the owner asked for a stopping point and a hand-off.
- **`DayRule` and the new `PlanSettings`** (D-046): `days` (by weekday, kept in presets) and `dates` (by date, kept only with the plan) replace `weekdays`/`maxMinutes`/`maxEffort`; `ruleFor(day)` (the date's rule wins, whole), `mealsOn(day)`, `onlyOn({weekdays})` (the others `DayRule.off`; tests use it where they used `weekdays:`), `withoutDates`. Old JSON is converted (tested with the odd legacy case). `day.dart` gained `shortDate(day)` ("Mon 21 Dec").
- **`generatePlan`**: each day's meals, limits and left-out tags come from its rule; a meal a day asks to be leftovers comes from the latest open lunch or dinner up to `leftoverDays = 3` days before (else cooked fresh, with a warning); the plan-wide leftovers never take such a meal or its source; warnings name the date. `PlanEditor` (`slots`, "Suggest another", `setRecipe`) follows the rules.
- **Repository**: presets and "Last used" are saved `withoutDates`; the plan's own JSON keeps its dates.
- **Screens only adapted** so the app still works: the settings screen's weekday chips and "Busy days" write `days`; `describeSettings` reads `days`/`dates`. The new screens are step 4b.
- **Tests**: 3 new planner tests (a date's rule beats its weekday's; leftovers asked for by a date, with and without a meal before it, 3 vs 4 days; the plan's own leftovers leave such meals alone; the last one fails without its guard, checked). 283 pass, analyze clean. Committed as `d0c682f`, pushed.
- **L-053**: a backup `.dart` copy in `scratch/` made `flutter analyze` fail; `analysis_options.yaml` now excludes `scratch/**`.

### Done in session 13 (1c2 step 3 finished: the edge test, the emulator check, D-045, L-052)
The owner said "continue app".
- **Step 3.5, the edge-scrolling widget test** (`plan_test.dart`, "held near an edge…"; period Sun 13 – Mon 28, Chili on today's dinner; helpers in the test: `hold(frames)`, `dayAt(finger)` (the day section whose `MetaData` rect holds the finger), `outlined(day)` (the first `DecoratedBox` of the day's highlight `Stack` has a border)): lift → list top + 10 dp, 30 frames → the list at its min extent, "Sun 13 Dec" on screen and outlined, up → "Moved to dinner on Sun 13 Dec", Undo; lift → list bottom − 10 dp, 8 frames → scrolled > 100 dp but not to the end, the day under the finger differs from the one at the first frame and is outlined, up → moved to it. **On `e0277c0`'s `DragTarget` code it fails** (the list scrolled 30 dp and stopped, as on the emulator). Committed as `622a3d7`, 280 tests.
- **Step 3.7, emulator** (`ListAgents`: all idle; release APK from `622a3d7`, then `16a4264`, 63.0 MB, signer `fc952658…77de`, `firstInstallTime` unchanged; the period changed to Mon 14 – Sun 27 with Change dates → 2 weeks so the list is long). Fine: held at the bottom edge the list keeps scrolling while the finger stays still; the top edge scrolls up into Mon 14; "Plan a week" hides while dragging; a drop right after scrolling lands on the day under the finger (snack + Undo); the day outline shows on both sides of the copy, in light and dark mode; press and let go → "1 selected" bar at 384 dp (✕, Select all, Delete; the day's circle; "+" and ⋮ greyed); **back on the device ends selecting** and the app stays open. No Flutter errors in logcat.
- **Found (L-052), fixed in `16a4264` (D-045):** (1) held until the list ended, the finger was over the 96 dp left for the button, and letting go did nothing: that room is now a drop spot for the last day; (2) a meal group's card border was hidden under the dragged copy (and faded in and out, `Material` animates shapes): meal groups now get the day's tint and outline 8 dp outside the card; (3) found while writing its test: the snack of the move just made sits over the bottom edge while dragging and hid the day from the window-wide hit test: `_spotAt` now hit-tests the list's render box only. The edge test gained a third part (hold to the end with the snack up → lands on Mon 28; fails without either fix, checked one at a time); the drag test checks the meal group's outline. 280 tests. Rechecked on the emulator: a meal group lights up outside its card while scrolling past; held at the end, Sun 27 is outlined and the dish lands there.

### Done in session 12 (1c2 step 3 tested; the emulator found the drag broken at the edges; D-044, L-051)
The owner said "continue app", then asked to stop at a good point and hand off.
- **Step 3.1, repository test** (`plan_repository_test.dart`, after "deleting a cooked meal…"): Mon 21 → Thu 24 moves the leftovers Tue 22 → Fri 25, both locked, `putBack` restores days and locks; → Sun 27 leaves the leftovers on Tue 22 (Mon 28 is in no period; 1 spot); Mon dinner → Mon lunch leaves them. Fails with the leftovers code switched off (checked).
- **Step 3.2, widget tests** (`plan_test.dart`; helpers `dayColumn`, `inDay`, `lift(tester, dish)`, `liveMeals(db)`):
  - "drag a dish onto another day…": Chili Tue 15 (leftovers Wed 16) dragged onto the heading "Thu 17 Dec" → "Moved to Thursday's dinner, with its leftovers", db Thu 17 + Fri 18 locked; Undo; dragged onto Thursday's Oats (breakfast) → the "Breakfast" label turns primary while hovered, then "Moved to Thursday's breakfast, with its leftovers"; dropped on its own meal → nothing.
  - "press and let go selects…": long press → "1 selected" (no recipe page, "Plan a week" hidden, every ⋮ disabled, `reported.last` true); tap Soup → 2; "Select Wednesday's meals" → 3, "Unselect …" → 1; tap "Thu 17 Dec" → 2; long press Pie → 1; Select all → 4; back → selection gone, still "Meal plan", `reported.last` false; Delete → "Deleted 4 meals" → Undo; ✕; Next period clears it. Fails if `HomeShell` ignores the selection for back (checked).
  - Full suite **279**, steady over 3 runs; committed as `e0277c0` and pushed.
- **Step 3.4, emulator** (release APK from `e0277c0`, 63.0 MB, signer `fc952658…77de`, installed over `19ae8c5`, `firstInstallTime` unchanged): the lift fades the tile and an elevated copy follows the finger; a drop on Thursday's heading moved Shakshuka there with its leftovers (Wed 16 → Fri 18), snack + Undo. **Found (L-051):** (1) the day highlight is only a faint band, the dragged copy hides the rest; (2) held at the bottom edge, the list scrolled 20 dp and stopped; (3) letting go there did **nothing** (no move, no snack, no error).
- **Fix, D-044** (committed as WIP, see the table): `_DropSpot` in a `MetaData` on each day section and meal group instead of `DragTarget`s; `_PlanScreenState` (now `with SingleTickerProviderStateMixin`) hit-tests the finger (`_spotAt`) on moves, every frame (`_tick`, which also scrolls with `jumpTo` near the edges) and at the end (`_dragEnded(view)`, which drops, selects or does nothing); `_hover` lights the spot up (`_DishActions.hover`); `_DropHighlight` draws a tint and an outline 8 dp outside the cards; `planDraggingProvider` hides the "Plan a week" button in `HomeShell` while dragging. Analyze clean; **all 279 tests pass with it**, the two drag tests unchanged (hit-testing `MetaData` works in widget tests). The first run failed every Plan-tab test: the ticker was a lazy `late final` first touched in `dispose()` (now made in `initState`; added to L-020's rule). Not yet: a test that drags to an edge (step 3.5) and a look on the emulator (3.7).

### Done in session 11, part 2 (1c2 step 3 written, work in progress; D-043, L-050)
The owner asked to stop at a good point and hand off. Committed as `393214c` (WIP) and pushed; `flutter analyze` clean; **the 276 existing tests pass** (one changed: the meal-sheet test opens the sheet with ⋮, since a press now selects). **No tests of step 3's own yet, and not seen on a device.**

| File | What changed |
|---|---|
| `data/repositories/plan_repository.dart` | `MealSpot` (where a meal was: id, day, slot, position, locked). `moveMeal` now returns `List<MealSpot>` and moves a cooked meal's leftovers by as many days (locked; only to days inside a live shopping period, else they stay). `putBack(spots)` undoes it. |
| `features/plan/meal_sheet.dart` | `moveMealInteractive(messenger, repo:, meal:, day:, slot:, today:)`: moves, then "Moved to Thursday's dinner(, with its leftovers)" + Undo. The sheet's Move uses it. |
| `features/plan/plan_providers.dart` | `planSelectionProvider` (`PlanSelection`: `toggle`, `toggleAll` (all of a day, or none if all were picked), `selectAll`, `clear`). |
| `features/plan/plan_screen.dart` | State: `_dragStarted`/`_dragEnded` (a drag let go less than `kTouchSlop` from where it was pressed, and not dropped, toggles the dish into the selection), `_pointerMoved` (a `Listener` around the `CustomScrollView` measures the distance and feeds `EdgeDraggingAutoScroller` a 80 dp-tall rect around the finger, L-050), `_drop` → `moveMealInteractive`, `_deleteSelected` (Undo), `_selectionBar` (✕ "Cancel selection", "N selected", "Select all", "Delete"; keeps the period bar). `ref.listen` on the shown period's id clears the selection. Widgets: `_DishActions` (selection + callbacks), `_DaySection` (a `DragTarget<MealView>` that keeps the dish's meal; heading tap / circle button "Select Wednesday's meals" while selecting; "+" and 🛒 off while selecting), `_MealGroup` (a `DragTarget` for that meal; label and card border turn primary while hovered), `_DropHighlight`, `_MealTile` (`LongPressDraggable`, `maxSimultaneousDrags: 0` while selecting; feedback = `_MealRow` in an elevated `Material` 32 dp narrower than the screen), `_MealRow` (the old tile's look; `selected` tint, `_SelectMark` on the photo while selecting, ⋮ off while selecting). |
| `app/home_shell.dart` | `planSelecting` (Plan tab + a selection): back clears it; `leaves = onHomeTab && !planSelecting` is `PopScope.canPop` and what the `NavigationNotification` listener passes through unchanged (otherwise "handled", L-014); `PlanFab` hidden while selecting. |
| `test/features/plan_test.dart` | The meal-sheet test taps ⋮ "Meal options" instead of long-pressing. |

### Done in session 11 (1c2 step 2 finished and checked on the emulator; L-049)
The owner said "continue app work".
- **Step 2.2:** `shopping_test.dart`'s two badge tests now step to later periods first (`tapBadge(…, periodsAhead:)` taps "Next period"; the first test needed a `pumpAndSettle` after adding periods, since the Plan tab hadn't rebuilt). Full suite **275**, analyze clean. Committed as `35802f1`.
- **Emulator check** (release APK, 62.9 MB, signer `fc952658…77de`, installed over the session-9 build; `firstInstallTime` unchanged, no Flutter errors in logcat):
  - **The v3 → v4 upgrade kept everything:** the saved plan became the period Tue 15 – Sun 20; the shopping list is the same (25 to buy, Tue 15 – Sun 20, "Shopping day: today"). No other period was made (every hand-added meal was inside the plan's days).
  - Fine at 384 dp, light and dark: the period bar (‹ › greyed at the ends); dishes grouped under "Dinner"/"Breakfast"; the list sheet ("Now · 6 days · shopping today", New shopping period; clears the 3-button bar); the new-period sheet (Mon 21 – Sun 27 by default; both date pickers, the last day's picker greys days before the first; the overlap message disables Create; a custom 6 days unselects every chip); Create shows the new period with its intro card and 🛒 on its first day; "+" on a day lists days grouped by period plus "New shopping period…"; ⋮ (Clear all meals greyed with no meals; Delete period → "Deleted Mon 21 – Sat 26" + Undo, the tab falls back to the period under way).
  - **Changed:** Change dates kept the length when the first day moved, so moving a period's start earlier would also have moved its end and deleted the meals there. Now Change dates keeps the last day (`pickPeriodDates(keepLastDay: true)`; D-042, L-049). A widget test drives the real date picker; it fails without the fix. **276 tests.** Committed as `19ae8c5`.
  - Rechecked with the fix: Tue 15 – Sun 20 → first day Mon 14 → "7 days: Mon 14 – Sun 20", nothing deleted, "Now Mon 14 – Sun 20" + Undo; the list still opens on today, Mon 14 sits above it (muted heading, 🛒 moved there).

### Done in session 10, part 3 (step 2's calendar tests pass)
The owner said "continue", then asked to wrap up again. `plan_test.dart` (all 8, incl. the 4 new ones: no period → new period; the list, arrows and today first; ⋮ change dates / clear / delete with Undo and the overlap message; Add to plan with no period) and `plan_week_test.dart` pass. Not yet run since the WIP commit: `shopping_test.dart` (two badge tests known to fail, step 2.2) and the full suite. Lesson L-048.

### Done in session 10, part 2 (1c2 step 2 written, not yet tested; D-042)
- **The owner confirmed D-040's four choices** (AskUserQuestion, all the recommended options; two had to be asked again with a concrete example, L-046). Recorded in D-040.
- **Step 2 code, committed as work in progress** (analyze clean; the tests below were written but **not run**: the owner stopped the session during the test run):

| File | What it is |
|---|---|
| `features/plan/period_sheets.dart` (new) | `pickPeriodDates(title, action, initial, others, today, mealDays)` → `_PeriodSheet` (First day / Last day rows with `showDatePicker`, chips 3 days / 1 week / 2 weeks, "N days: range", the overlap message disables the button, "N meals on the days left out will be deleted"); `newPeriodInteractive(context, repo:, today:)`; `overlapMessage(other)`; `pickShownPeriod` (the period list; returns an id or `newPeriodChoice`). |
| `features/plan/plan_providers.dart` | `pickedPeriodProvider` (`PickedPeriod.pick(id)`), `shownPeriodProvider` (picked, else `periodShown`). |
| `features/plan/plan_screen.dart` | One period: `_PeriodBar` in `AppBar.bottom` (‹ tooltip "Previous period", the range opens the list, › "Next period"); ⋮ "Period options": Change dates, Clear all meals, Delete period (each with Undo; `_undo` shows "Couldn't undo. Overlaps…" if needed); `_days`: a `CustomScrollView` with `center` at today, earlier days in a sliver above (reverse growth), keyed by period id; `_NoPeriods` ("Plan by shopping period" + New shopping period); `_PastPeriod` ("This shopping period is over." + New period); `_DaySection` groups dishes under meal labels (`_bySlot`); `_MealTile`'s subtitle no longer names the meal. |
| `features/plan/plan_pickers.dart` | `_MealTimeSheet` (now a `ConsumerStatefulWidget`): the days of periods from today on, grouped by period (a label when there are several), plus the day it started on; "New shopping period…" (selects the new period's first day, or today); with no period, a message and a disabled button. `pickMealTime`'s `day` is no longer moved to today. |
| `test/features/plan_test.dart` | Helpers `addPeriod(db, from, to)`, `choiceChip`, `inList`. New tests: no period → New shopping period (3 days) → its days and badge; the list, New, arrows, today first with earlier days above; ⋮ Change dates (overlap refused, a meal deleted, Undo), Clear all meals, Delete period (Undo); Add to plan with no period → "New shopping period…". Existing ones now add a period first and expect "Made", "2 servings", "Leftovers" and the "Dinner" group labels. |
| `test/features/plan_week_test.dart` | "back saves nothing" now expects "Plan by shopping period" and no period rows. |

### Done in session 10 (1c2 step 1: schema v4, periods, the list follows them; D-041)
The owner said "continue app work". Branch `phase-1c2-shopping-periods` made from `main` `42be156`.

| File | What it is |
|---|---|
| `domain/planner/periods.dart` | `ShoppingPeriod(id, start, end)` (`shoppingDay` = start, `range` as a `PlanPeriod`, `days`, `length`, `contains`); `maxPeriodDays` (28); `overlapping(periods, start, end, {exceptId})`; `defaultNewPeriod(periods, today)`; `periodsAround(periods, today)` → `(current, next)`; `periodShown`; `gapsIn(periods, range)`; `periodsFromHistory(plans:, days:, shoppingWeekday:)`. |
| `data/db/tables.dart`, `database.dart` | Schema **v4**: `ShoppingPeriods` (`@DataClassName('ShoppingPeriodRow')`, `startDay`, `endDay`). `_periodsFromHistory()` in the upgrade (plain SQL reads; also the trip ends of shopping items). Snapshot `drift_schemas/drift_schema_v4.json`, `test/generated_migrations/schema_v4.dart`. |
| `data/repositories/period_repository.dart` | `PeriodRepository(db, plans)`: `watchPeriods()`, `periods()`, `addPeriod`, `changeDates` / `deletePeriod` → `PeriodEdit(before, mealIds)`, `undo(edit)`; `PeriodOverlap(other)`. Provider `periodRepositoryProvider`. |
| `data/repositories/plan_repository.dart` | `deleteMeals(ids)` (`deleteMeal` calls it); `savePlan` adds periods for its days' gaps. |
| `features/plan/plan_providers.dart` | `periodsProvider` (every period). `plansProvider` stays until step 4 (the "Plan a week" sheet uses it). |
| `features/plan/plan_screen.dart` | 🛒 only on periods' first days. |
| `features/shopping/shopping_providers.dart`, `shopping_screen.dart` | Trips are `ShoppingPeriod`s: `shoppingTripsProvider` (`periodsAround`), `tripChoicesProvider` (current, next, a picked other), `shownTripProvider`; `_NoPeriods` ("No shopping period yet", Go to the plan). `ShoppingRepository.watchPlanTrips` and `domain/shopping/trips.dart` removed. |

- **Tests: 272** (new: `test/domain/periods_test.dart` 9, `test/data/period_repository_test.dart` 7, a v3 → v4 case in `migration_test.dart` on emulator-shaped data with a Saturday preset; the `tripsAround` tests went; `shopping_test.dart` rewritten around two periods Mon 14 – Sun 20 and Mon 21 – Sun 27, plus "no shopping period"). The new data tests passed 3 runs in a row. `flutter analyze` clean.

### Done in session 9, part 2 (on the phone; merges; the owner's feedback, D-039, D-040)
- **Installed on the phone** (20:11:42): the APK from `86efbbf`, signer `fc952658…77de`, `firstInstallTime` unchanged (00:26:57). The owner tried it: "Both worked" (the browser and the shopping list).
- **Merged into `main`** in order: 1b2 → `6431c41`, 1c → `b03fbb1`, 1d → `1148d8c`; `git diff phase-1d-shopping-list main` was empty; pushed. The three branches stay on `origin` (nothing to delete).
- **Lesson:** L-045 (the shopping weekday was a default taken as a rule; ask how a habit varies before building on it).
- **Stopped here at the owner's request** ("get to a good stopping point"): the 1c2 branch isn't made yet; nothing of 1c2 is written. Start at "Next steps" §1, step 1.
- **The owner's feedback after using the planner** (14 points) and their answers to four questions: **D-039** (with the order of the next sub-phases). Their main ask, shopping periods, is designed in **D-040**, which supersedes parts of D-030, D-033, D-034 and D-036 (each marked). PLAN.md has the new sub-phases 1c2, 1c3 and 1h.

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
- **Careful:** always rebuild from the branch you mean to install; the APK in `build/` is whatever was built last (at the end of session 9: `86efbbf`, the same code as `main`, which is what the phone has). Once 1c2's schema v4 is in, don't put a 1c2 build on the phone before it's ready: there's no way back to v3.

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

**Emulator state in session 6** (later sessions changed it; the current state is under "How to check screens"): the 1c build from `81fa598` (not the fixes), light mode, with a saved plan for Tue 15 – Sun 20 (Shakshuka, Chicken fried rice marked made, Perfect Roast Chicken), Cheese toast for Saturday's lunch and the omelette for Wednesday's breakfast. The Reminders session is done with the emulator; Reminders is installed there with sample data: leave it alone. A new Reminders session will ask before using the emulator or the phone.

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

### 1. Next: finish 1f's emulator checklist; then 1c4 on the phone, the merge
**Whose work this is.** This is the work of the session in `b:\Personal\Meal-Plan_Repo`: **1c4, then 1d2**. Two other Claude sessions run at the same time and are **not** this session's work: "Timer functionality" (1f, worktree `B:\Personal\Meal-Plan_1f`, branch `phase-1f-timers`) and "Proteins/carbs/fats/cost estimation" (1h, worktree `B:\Personal\Meal-Plan_1h`, branch `phase-1h-nutrition-cost`). Don't build or fix their parts here. The rules they agreed are in D-054:
- **Numbers:** this session uses D-054–D-069 and L-061–L-069 (next: **D-059**; lessons: L-069, the block's last, went in session 21, so the next is **L-090** from L-090–L-099: tell the other two sessions before writing it, so nobody else does). 1f has D-070–D-079 and L-070–L-079; 1h has D-080–D-089 and L-080–L-089.
- **Files:** stay out of `recipe_screen.dart`, `recipe_parts.dart`, `router.dart` and `main.dart` (1f's); touch `home_shell.dart` only if needed, and tell 1f. 1h leaves `plan_settings.dart`, `planner.dart`, `PlanRepository.plannerRecipes`, `plan_settings_screen.dart` and `plan_screen.dart`'s day sections alone until 1c4 is merged: **message the 1h session when 1c4 merges** (its settings go on D-057's screen: plan-wide, or per day with the switch).
- **Schema:** 1c4 changes none. For 1d2's v5, see D-054 (the first to reach the phone takes v5; tell the others first).
- **Emulator and phone:** run `ListAgents` and ask the other two before driving either. Their addresses change between sessions; find them by name in `ListAgents` (`SendMessage` to the name). The owner finds long reservations excessive: ask for, and give, the emulator for the time a check really takes.
- Each session keeps its own "Done in" section and Status row here; whoever merges second resolves conflicts.

**Where things stand:** branch `phase-1c4-plan-tweaks` (pushed); all four steps are written and tested ("Done in session 18" and "Done in session 19"; D-054 to D-057). The owner's answers are in D-054. **After 1c4: 1d2** (§2).

**Then:**
1. ✅ **Recheck `ba0b5e7` (D-058) on the emulator**: passed in session 21, plus the copy's-line fix `39070c1` ("Done in session 21").
2. **Finish 1f's emulator checklist, at the owner's request** (session 20: "is there any way you can do timer on emulator too?"). Not this session's code (D-054): don't change 1f's code or docs. Its list is in `B:\Personal\Meal-Plan_1f\docs\PROGRESS.md`, "Next steps → 1f" step 5; what passed in session 21 is in "Done in session 21". **The emulator already has 1f's build** (it was shut down after session 21: start it in the background with `"$LOCALAPPDATA/Android/Sdk/emulator/emulator.exe" -avd Medium_Phone_API_36.1 -no-snapshot-load` and wait for `getprop sys.boot_completed` = 1, about 40 s, L-068; the build is from `fb11fe6`; if `B:\Personal\Meal-Plan_1f` has new commits in `lib/`, `android/` or `pubspec.*`, rebuild there first: start every Bash command with `cd "B:/Personal/Meal-Plan_1f" && …`, L-070; check the signer; `install -r`). `ListAgents` and ask the busy ones first; about 20 minutes. Start every adb command with `export MSYS_NO_PATHCONV=1;` (L-069). Never `am force-stop` (it cancels alarms). **Left to check:**
   - Cancel on the countdown notification removes the timer.
   - On a ringing alarm: +1 min (rings again a minute later); a tap on it → the Timers screen.
   - With the app in front when a timer ends: the card turns red and it rings; Stop in the app stops the sound.
   - `logcat | grep -iE "flutter|notif"` for errors ("Engine is already initialised" is harmless).
   - Notifications refused (`pm revoke com.personal.meal_planner android.permission.POST_NOTIFICATIONS`): the snack and the banner; Turn on opens the settings. Grant it back afterwards (`pm grant …`).
   - The bar at 384 dp on each tab, at the recipe page's foot (nothing hidden under it), in cook mode (bar and Back/Next clear the 3-button bar; the "Started …" snack sits above them); dark mode (`cmd uimode night yes`, then `no`).
   - A notification tap while Timers is open: still one Timers screen (back once leaves it).
   - Step chips on the imported recipes (BEST Hummus, Perfect Roast Chicken, Two-Egg Omelette).
   - Last, only if the emulator is healthy (L-068): `adb reboot` with a timer running; it still rings.

   Then tell the owner what was found, in plain words, and `SendMessage` it to the 1f session (by name from `ListAgents`: "Timer functionality" or "Meal-Plan timers work 1f"), including the two notes under "To tell 1f" in "Done in session 21". Then reinstall 1c4's APK on the emulator (`flutter build apk --release` here; check free memory first, L-068).

3. **The phone:**
   - Ask the owner to plug it in with Auto Blocker off (L-013), and ask the other sessions first.
   - Check the signer is `fc952658…77de`.
   - `adb -s R5GL40DL5CR install -r`.
   - `firstInstallTime` must still be 2026-12-15 00:26:57.
   - 1c4 has no schema change, so it's safe on v4.
4. Tell the owner what to try, in plain words:
   - pull down on the shopping list;
   - empty Breakfast/Lunch/Dinner boxes: drag a dish there and back, or tap one to add;
   - ⋮ on a period in the list of periods;
   - Plan meals → Adjust: Time (total, prep, cook) and Effort for the whole plan; "Set each day on its own" for a day's own options; Must include a recipe (planned once).
5. Once the owner says it works:
   - Finish the merge message below and write it to `scratch/merge_msg.txt`.
   - `git checkout main && git pull --ff-only && git merge --no-ff phase-1c4-plan-tweaks -F scratch/merge_msg.txt && git push origin main` (L-003).
   - **Message the 1h session that 1c4 is merged.**
   - The docs hand-off on `main`, then 1d2 (§2).

**1c4's first emulator check (done in session 20, kept for reference):** at 384 dp in light and dark:
   - try each step-1–4 change, then undo it with the same gesture (L-060);
   - drag between empty meal boxes, including at the edges; tap an empty box ("For Thursday's lunch");
   - ⋮ on a period in the list, including one that's over; pull to refresh the shopping list;
   - **the settings screen** (Plan meals → Adjust): the Time rows and where their menus open (they're full-width rows, so the menu may open at the left edge; fine if it reads well), Effort, the switch and the Days under it, Must include and Leave out with their "Recipe…" chips, the day sheet's Time rows showing the plan's values; the emulator's "Last used" has "Every Tuesday: lunch from leftovers", so the switch should start **on** there (old JSON, D-057);
   - Plan meals with Total "Up to 30 min": check a planned meal against the recipe page's times (L-054's rule); Must include a recipe and see it once in the proposed plan; "Another suggestion" on it gives something else; Save, then "Last used" has no Must include.

### 1c2's steps (done; merged as `1feeb09`; kept for reference)
The design is **D-040** (the owner's ask in D-039: "plan tab should show shopping periods … defined by start and end days … the planner should account for food storage"). Make the branch from an up-to-date `main`. Build it in five steps; each one ends with `dart format lib test`, `flutter analyze` clean, `flutter test` passing, and a commit pushed to the branch. Record choices made along the way as new D-entries (or additions to D-040) and update this section after each step.

1. ✅ **Schema v4 and the period rules** (session 10, D-041; what was built is in "Done in session 10" above). Kept for reference:
   - `lib/domain/planner/periods.dart` (pure Dart, unit-tested): `ShoppingPeriod(id, start, end)` (`days`, `contains(day)`, `length`); `overlapping(periods, start, end, {exceptId})`; `defaultNewPeriod(periods, today)` (the day after the last period's end, or today if that's past or there are none; 7 days); `periodShown(periods, today)` (the one containing today, else the next, else the last); `periodsFromHistory(plans, mealDays, shoppingWeekday)` for the upgrade: each saved plan's start–end, overlapping ones merged; then each meal day no period covers gets D-036's weekly trip around it, clipped so it doesn't overlap a plan's period.
   - `tables.dart`: `ShoppingPeriods` with `SyncedRow`, `startDay`, `endDay` (ISO text, D-020). Bump `schemaVersion` to 4; the `onUpgrade` step creates the table and fills it with `periodsFromHistory` (the shopping weekday from the default preset's settings, else Sunday, as D-036 did). Then `build_runner --force-jit`, `drift_dev schema dump` / `schema generate`, and a v3 → v4 case in `test/data/migration_test.dart` (a plan plus a hand-added meal outside it, both with periods afterwards; ticks keep their `tripEnd`).
   - `PeriodRepository` (+ provider in `data/providers.dart`): `watchPeriods()`, `addPeriod(start, end)` (refuses an overlap with a typed error naming the other period), `changeDates(id, start, end)` (soft-deletes the meals left outside, returns their ids for Undo), `deletePeriod(id)` (soft-deletes it and its meals; Undo restores both).
   - The shopping list's trips come from the periods: `ShoppingTrip(shoppingDay: start, period: start..end)`; current = the one containing today, next = the next one; the third chip (D-038) for a later period opened from its badge. `tripsAround`/`tripAfter` go once nothing uses them.
2. ✅ **The Plan tab shows one period** (sessions 10–11, D-042; built: "Done in session 10, part 2"; tests and the emulator check: "Done in session 11"). Original plan, for reference: a period bar under the app bar: ‹ "Sun 20 – Sat 26" › (arrows switch; tapping the dates opens a sheet listing the periods plus "New shopping period"). The days of that period only, each day's dishes **grouped by meal**. The new-period sheet: Start and End (date pickers) with chips 3 days / 1 week / 2 weeks, the overlap message, Create. With no periods: the intro offers "New shopping period". "+" on a day stays; `pickMealTime` (Add to plan, Move) offers the days of periods from today on, plus "New shopping period…". Widget tests at 384×832 (L-012).
3. ✅ **Drag, select, delete** (sessions 11–13; what was built: "Done in session 11, part 2", "Done in session 12", "Done in session 13"; the choices: D-043, D-044, D-045). Kept for reference:
   1. ✅ **Repository test** in `test/data/plan_repository_test.dart` (after "deleting a cooked meal takes its leftovers too"): `planWeek(settings: PlanSettings(weekdays: {1, 2}))` gives a cooked dinner Mon 21 and its leftovers Tue 22 (and `savePlan` makes the period Mon 21 – Sun 27). `moveMeal(cooked, Thu 24, dinner)` → 2 spots, cooked on Thu 24 and leftovers on Fri 25, both locked; `putBack` → Mon 21 / Tue 22, unlocked again. `moveMeal(cooked, Sun 27, dinner)` → the leftovers' Mon 28 is in no period, so they stay on Tue 22 (1 spot). A same-day move (Mon lunch) leaves the leftovers alone. Check it fails without the leftovers code (L-044's habit).
   2. ✅ **Widget tests** in `test/features/plan_test.dart` (clock Tue 15; `addPeriod(db, 14, 20)`): (a) drag Chili from today onto the heading "Thu 17 Dec" → "Moved to Thursday's dinner, with its leftovers", the db has it on Thu 17 and its leftovers (insert a `PlannedMealsCompanion.insert(…, mode: MealMode.leftovers, leftoverOfId: Value(id))` row on Wed 16) on Fri 18, both locked; Undo puts both back. (b) drag a dish onto another day's "Breakfast" card → "Moved to Thursday's breakfast". (c) `tester.longPress` on a dish → "1 selected", no "Plan a week" button, no recipe page; tap another dish → 2; "Select Wednesday's meals" → adds Wednesday's; again ("Unselect …") drops them; Select all; with `recordBackHandling` (L-014) `reported.last` is true while selecting, `pressBack` ends selecting and stays on Plan, then `reported.last` is false; select again → Delete → "Deleted 3 meals" → Undo brings them back; "Next period" clears the selection. A drag in a widget test: `final g = await tester.startGesture(tester.getCenter(find.text('Chili'))); await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50)); await g.moveBy(const Offset(0, 30)); await tester.pump(); await g.moveTo(tester.getCenter(target)); await tester.pump(); await g.up(); await tester.pumpAndSettle();` (move at least once after the lift, or no target is entered). Scope finders to the list (`inList`, L-047) and assert on rows while they're on screen (L-048).
   3. ✅ Full suite, `dart format lib test`, `flutter analyze`, a new commit "1c2 step 3: drag a dish, select and delete several", push (`e0277c0`).
   4. ✅ (found L-051, see "Done in session 12"; what wasn't reached is in 3.7) **Emulator** (`ListAgents` first, L-024): the lift (buzz, the faded tile, the floating copy's width), the day and card highlights, a drop on a heading vs a card, the snack + Undo; **auto-scroll** at the bottom edge and at the top (into the earlier days above today, which grow upwards); a drop right after auto-scrolling without moving the finger (the drag only re-checks the target under the finger when it moves, so it may drop on the day that was under it before the scroll: if so, note it, and consider re-checking from `onScrollViewScrolled`); the selection bar at 384 dp; back on the real device ends selecting (L-014); dark mode. Watch for the FAB covering the drop area near the bottom right.
   5. ✅ (session 13, `622a3d7`) A widget test for edge scrolling in `plan_test.dart`: `addPeriod(db, 13, 28)` (16 days, so the list can scroll both ways; Sun 13 and Mon 14 sit above today), Chili on today's dinner. `lift(tester, inDay('Today · Tue 15 Dec', 'Chili'))`, `g.moveTo(Offset(100, <list bottom − 10 dp>))` (the list ends above the bottom bar: screen 832 dp − 48 dp nav bar − 80 dp NavigationBar ≈ 704 dp; check with `tester.getBottomLeft(find.byType(CustomScrollView))`), then hold: `for (var i = 0; i < 20; i++) await tester.pump(const Duration(milliseconds: 50));` (the ticker needs frames). Before `g.up()`, work out the day under the finger from the headings on screen ("Fri 18 Dec" … "Mon 28 Dec": the one with the greatest top above the finger), then `up`, `pumpAndSettle`, and expect the snack "Moved to …" and the db day to be that day (later than Thu 17). Then the top edge: lift a dish, `moveTo(Offset(100, <list top + 10 dp>))` (the list starts under the period bar, ≈ 128 dp; check with `getTopLeft`), hold, and expect "Sun 13 Dec" to come on screen. The test should fail on `e0277c0`'s code (the old `DragTarget` version): check by `git stash`ing `lib/` once.
   6. ✅ Full suite, format, analyze, commit, push (`622a3d7`).
   7. ✅ (session 13; found L-052, fixed in `16a4264`, D-045) **Emulator again** (`ListAgents` first; build from the new commit): hold at the bottom edge → the list keeps scrolling, faster nearer the edge, the outline follows the day under the finger; let go → it lands there (snack, Undo). The top edge into the earlier days (Mon 14 above today). The outline visible on both sides of the dragged copy. "Plan a week" hides during the drag and comes back. Then what 3.4 didn't get to: a drop on a meal card (the card's border), the selection bar at 384 dp, back on the device ends selecting (L-014), dark mode. Script a drag with `input motionevent DOWN x y; sleep 0.9; input motionevent MOVE …; sleep …; screencap …; input motionevent UP …` in one `adb shell "…"` (L-051).
4. **"Plan meals" fills the shown period, and per-day options by date** (D-040, D-046).
   1. ✅ **4a, the planner** (session 13, part 2, `d0c682f`; what was built: "Done in session 13, part 2"). The settings screen was only adapted (its weekday chips and "Busy days" write `days`).
   2. ✅ **4b, the screens** (session 14, `12f66b8`; the choices: D-047; what was built: "Done in session 14").
   3. ✅ **4c, emulator** (session 14; found L-054, fixed in `c2befff`; rechecked and passed in session 15).
5. **Food storage** (D-040's last bullet; the owner's ask: "account for food storage and potentially expiring before the meal is made"). The choices are **D-048**; what was built is in "Done in session 15".
   1. ✅ **The table**, `lib/domain/storage/shelf_life.dart` (session 15, `7830080`).
   2. ✅ **The planner** (session 15, `7830080`).
   3. ✅ **Where it shows** (session 16: the widget tests in `58a21d5`; the wording of the tile and the sheet changed in `45383c9`, D-050; what was tested is in "Done in session 16"). The original plan, for reference:
      - `test/features/plan_test.dart` (clock Tue 15 Dec 12:00): `addPeriod(db, 14, 20)` (shopped Mon 14); a recipe with `ingredients: '2 salmon fillets'` (`addRecipe` in `test/helpers.dart`) on **Fri 18**'s dinner (4 days after the shop: salmon keeps 1 day and freezes). The tile shows "Frozen · thaw Thu 17" (`freezeNote`: today is after the shop; the thaw day is the day before, `dayChip` format). Its meal sheet (⋮ "Meal options") shows "Freeze the salmon fillets when you shop; thaw in the fridge on Thu 17 Dec." (check the name `perishablesOf` gives). A second salmon meal on **Wed 16** (2 days after the shop; its thaw day is today, Tue 15) shows "Thaw today". A recipe with only a cucumber on Sat 19 (5 days after) shows nothing on the tile, but its sheet says "The cucumber may not keep until then: about 4 days from the shop."
      - `test/features/plan_week_test.dart`: a library with one fish recipe only, a plan of several days → the proposed row for a day ≥ 2 after the shop shows "Freeze the salmon fillets when you shop".
      - Check each test fails with its line of UI code taken out (L-044's habit).
   4. ✅ (session 16, `efe52da`; found L-057, fixed by D-049) **Diff the plans for the samples and the imported recipes** before and after (L-040, L-042): generate a 7-day plan from the samples with a few seeds on `c2befff` and on `7830080` (a throwaway test in `test/` that prints `lines`, deleted afterwards, like session 15's perishables dump), and read which recipes moved and why. Expect bell-pepper and greens recipes early in the period and fish/meat later with "freeze" notes. Anything odd → a rule in the table or a D-048 note.
   5. ✅ (session 16: found 4 things, fixed by D-050 in `45383c9` and rechecked; found L-059, step 7 below; the rest checked in session 17, see "Done in session 17"). What was still to look at then, with the build that has steps 6 and 7 (the emulator now has `45383c9`, nothing saved since): the proposed rows' hint lines and any storage warnings in "Plan meals", the Shopping tab ("Freeze it" rows, the item sheet, the shared text), dark mode (`cmd uimode night yes`, then `no`). On the calendar, a tap on a dish opens its recipe; its ⋮ opens the meal sheet. The original plan: **Emulator** (`ListAgents` first, L-024): build from the branch's head, install on `emulator-5554` (the period there is Mon 14 – Sun 27, 2 weeks, shopped Mon 14, so meals late in it are 7–13 days after the shop and will show freeze notes). Look at: the calendar tiles' notes at 384 dp (do they fit on one line with the other details?), the meal sheet's sentences, "Plan meals" → the proposed rows' hint lines and any storage warnings at the top, the shopping list's "Freeze it" rows and the item sheet, the shared text, in light and dark. Save a plan only if needed.
   6. ✅ (session 17, `57d9f96`; L-056's Fix) **Fix L-056** (the parser): in `parseIngredientLine`, don't split at a comma when every word before it is a describing word (boneless, skinless, bone-in, skin-on, fresh, large, small, medium, ripe, raw, lean, extra-virgin…): "1 lb boneless, skinless chicken thighs" → name "boneless skinless chicken thighs" (or "chicken thighs" with the rest as a note: decide by what the shopping row should show, probably "Chicken thighs"). Tests in `test/domain/ingredient_line_parser_test.dart`; diff the samples' parsed lines and the shopping list before and after (L-040). For the L-044 mutation checks, copy the files first and restore from the copy, never with `git checkout` (L-058).
   7. ✅ (session 17; D-051) **No prep-ahead recipe on a meal whose prep should already have started (L-059).** Built as planned below, except that `PlanEditor` takes the clock as a function (`now: () => DateTime`), read at each call, and `MealSlot.usualHour`/`timeOn(day)` replace the planned map. On the emulator at 12:41 on Wed 16, "Plan meals" put Chicken tikka masala (`leadTimeMinutes` 720: marinate overnight) on tonight's dinner. The samples with a lead time: Overnight oats 480 (breakfast), Chicken tikka masala 720, Honey garlic salmon 720, Beef bulgogi 120. The proposed rule (it fixes an impossible plan and goes against no decision; record it as **D-051** when it's built):
      - Default meal times in `lib/domain/planner/` (a `const` map by `MealSlot`: breakfast 8:00, lunch 12:00, snack 15:00, dinner 18:00). PLAN.md's prep reminders (1e) want per-slot default times too, so 1e should reuse them (and may let the owner change them).
      - `generatePlan(now:)` (`DateTime?`; null means no check), passed through `PlanEditor(now:)` to both of its `generatePlan` calls (`regenerate` and `suggestAnother`). `makePlan` (`features/plan/plan_week.dart`) gets the time from `clockProvider` (now in `data/providers.dart`); see how `generateInteractive`'s callers reach `ref`.
      - In `_candidates` (`planner.dart`), next to the `allowAdvancePrep` check: skip a recipe with `leadTimeMinutes > 0` when the meal's day at its slot's time, minus the lead time, is before `now`. It's a hard filter like the time limit, with no fallback tier: if nothing fits, the existing "Nothing fits dinner on …" warning shows.
      - Not affected: the Plan tab's "Another recipe" (`meal_sheet.dart`) and "Add to plan" are the owner's own picks (`pickRecipe`); 1e's reminders will cover them.
      - Tests: in `planner_test.dart`, `now` Tue 15 at 12:00: a 720-minute recipe is never on Tue 15's dinner (over seeds) but can be on Wed 16's; a 120-minute recipe can be on Tue 15's dinner; a 480-minute breakfast recipe (like Overnight oats) can be on Wed 16's breakfast when `now` is Tue 15 at 23:30 (prep starts at midnight) but not on Wed 16 at 00:30; `now: null` changes nothing. In `plan_editor_test.dart`, `suggestAnother` for today's dinner skips it. A widget test in `plan_week_test.dart` (clock Tue 15 12:00) where the only dinner recipe needs 12 h: today's dinner shows the "Nothing fits" warning, tomorrow's has the recipe. Mutation-check each (L-044, L-058).
   8. ✅ (session 17) Format, analyze, full suite, commit, push; then the rest of step 5's emulator check.

**What was left of 1c2** (all done in session 17):
1. ✅ (session 17, 09:33:48, from `8c423be`) **The phone.** Ask the owner (AskUserQuestion, L-046 style) to plug the phone in with **Auto Blocker off** (L-013). This build has **schema v4**: once it's on the phone there's no going back to v3, so say so. Then: `ListAgents` (a Reminders session may be using the phone, L-024); rebuild from the branch's head if anything changed since `8c423be` (`flutter build apk --release`; the APK in `build/` is from `8c423be` now); check the signer (`fc952658…77de`, L-015); `"$LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe" -s R5GL40DL5CR install -r build/app/outputs/flutter-apk/app-release.apk`; `dumpsys package com.personal.meal_planner | grep firstInstallTime` must still be the original (00:26:57 on the first install day). Don't screenshot the phone unless Meal Planner is in front (L-031).
2. ✅ told in session 17; **waiting for the owner's answer.** **What the owner should try** (tell them in plain words): their plan is now one shopping period (check the dates via the range at the top; ⋮ → Change dates if wrong); "+" / New shopping period; press and hold a dish, then drag it to another day; press and let go to select several, then Delete (Undo); Plan meals → Generate, then Adjust → a date in "Days" for that day's own options; the freeze and thaw notes on the calendar and the shopping list's "Freeze it". Ask, as D-039 item 9 said, whether the leftover options are enough for planning.
3. **Once the owner says it works:** write the message below to `scratch/merge_msg.txt`, `git checkout main && git pull --ff-only && git merge --no-ff phase-1c2-shopping-periods -F scratch/merge_msg.txt && git push origin main` (L-003). Then the docs hand-off on `main` and the next branch (1c3, §2) from it.
4. Anything the owner reports goes on the branch first (a fix, tests, emulator, phone again).

**The owner confirmed D-040's choices** (session 10): shopping on a period's first day; meals only inside periods; press-and-hold-then-drag moves a dish, letting go without moving selects; per-day options are for that date unless "Every Monday" is on.

### 2. After 1c4: 1d2, this session's next (D-054)
**1f and 1h are not this session's:** they are being built at the same time by the other two sessions ("Timer functionality" in `B:\Personal\Meal-Plan_1f`, "Proteins/carbs/fats/cost estimation" in `B:\Personal\Meal-Plan_1h`, D-054). Their notes below are kept for reference only. After 1d2, ask the owner what's next (1c3, 1e, 1g, or whatever the others haven't finished).
- **1d2. Shop for recipes** (D-052 item 2, D-053 item 1): a **Shopping list** button on the recipe page (that recipe's list at the servings shown, by aisle, through `buildShoppingLines`) with **Add to shopping list**; **Shop for these** in the Library's selection; the Shopping tab shows a period's list or everything. Ask the owner D-052's and D-053's scenes first (which list the recipes join; ticked items go or stay). Schema v5 or v6 (CLAUDE.md's migration steps, D-041's plain-SQL rule): **1h committed a schema v5 on its branch** (`a1b6829`, `phase-1h-nutrition-cost`, 14:26 on 2026-12-16, D-085), so ask the 1h session before picking 1d2's number; the first to reach the phone takes v5 (D-054), and the other renumbers. **The recipe page (`recipe_screen.dart`, `recipe_parts.dart`) is 1f's file** (D-054): message the 1f session before touching it, or do the recipe page's button after 1f is merged.
- **1f. Timers** (D-010, D-024, D-053; another session's, D-054): no Cook mode switch, the screen stays on with a recipe open (the owner, D-054). See "Timers (1f)" below.
- **1c3. Sides, desserts and drinks:** an option when planning (entrées only stays the default). Each recipe can name the library sides, or the kinds of sides, that go with it; otherwise sides are picked at random among side-dish recipes. D-035 already keeps side dishes, sauces and desserts from being planned as a meal of their own.
- **1h. Nutrition and cost estimates, then daily targets** (another session's, D-054): calories/protein/fat/carbs and cost per serving for every recipe, worked out from the ingredients (USDA FoodData Central subset and portion weights, D-016; US national average prices bundled), using an imported recipe's JSON-LD `nutrition` when it has one; the owner can override each. Then rough targets per weekday (cost, time, protein, fat, carbs) that the planner aims for.
- **1e. Prep reminders** (push notifications; also the thaw reminders from 1c2 step 5; the notification service 1f builds), **1g. backup**.
- **Later:** a month calendar on the Plan tab where a tap on a day shows its meals, past days included, as a history (D-053 item 4; with Phase 3); sharing and planning together (Phase 5).
- **Leftovers tab** (Phase 3) unless the owner asks for it sooner. The leftover options are "enough for now" (the owner, D-054; D-039 item 9 closed).
- **1h's settings** (D-052 item 5; the 1h session's, after 1c4 is merged): cost per meal and per week, protein/fat/carbs, on the settings screen, plan-wide or per day by 1c4's switch.

**Not built yet from 1c/1d (later, if the owner wants them):** a month view and a day view (D-033, D-039 item 1); past days on the calendar; adding "eat out" or "skip" by hand (the data model has the modes); cuisine weights on the settings screen (kept in the JSON); recipe photos on the proposed plan; shopping amounts rounded to what shops sell (packs, cans); merging a hand-added item with a planned one of the same name.

**Timers (1f):** D-010 has the full spec: several named timers at once; each stores its **end time**; pause, resume, +1 min, reset, cancel; a timer bar above the bottom nav (and in cook mode) showing the next to finish; a live countdown notification, and an alarm-style one with sound, vibration, Stop and +1 min when it ends; ask once for the exact-alarm permission ("Alarms & reminders"). The owner's entry points (D-024): a **Timer** button on the recipe page where Cook was, and tapping a step's "⏱ 9 min" label (`TimerLabel` in `recipe_parts.dart`) to start that step's timer. Per CLAUDE.md, only a notification service schedules notifications, never a screen; 1e's prep reminders use the same service, so design it for both. The timer math goes in `lib/domain/` with unit tests. Notification packages have native Android parts: build the APK in the same session (L-008), and check the manifest permissions (notifications, exact alarms) and Samsung's battery settings on the phone. Timers could also suggest a step's time from its text ("bake for 25 minutes"), for imported recipes.

### Unverified spots to watch
- Imported photos aren't resized (sizes weren't measured; the cap is 15 MB, and the photo choice prefers about 1000 px when a site offers sizes). Worth a look before backup (1g) zips them.
- A photo downloaded by an import that's still loading when Android kills the app stays behind (the same gap as photos picked mid-edit).
- Pages that need JavaScript to show their recipe data won't import (none seen among the sites tried).
- `image_picker`: Android can kill the app while the camera is open (`retrieveLostData` isn't handled). Fine for now; note it if it happens on the phone.
- `formatCents` uses `NumberFormat.simpleCurrency()` with the default locale (en_US → "$").
- Photos left behind if the app is killed mid-edit aren't cleaned up. A sweep could come with backup (1g).
- Dragging a step while its box has focus: each tile now owns a `FocusNode`, and the drag proxy is a separate tile with its own. Check on the phone that dragging keeps the text and the keyboard behaves.

### Merge message for `phase-1c4-plan-tweaks` (draft: add what the emulator and phone checks found)
```
Phase 1c4: the Plan tab and settings, from the owner's try of 1c2

- The shopping list follows the plan by itself (tested); pull down
  or ⋮ Refresh list re-reads it, today's date included (D-054).
- Every day shows Breakfast, Lunch and Dinner: empty ones are small
  boxes side by side to drag a dish into, or tap to add a recipe to
  that meal, so a drag can be undone by dragging back (D-055, L-060).
- Each period in the list of periods has ⋮: Change dates, Delete
  period, with Undo (D-056).
- Plan settings (D-057): time (total, prep and cook) and effort for
  the whole plan; "Set each day on its own" (off: every day as the
  plan, day options kept for later; a day can be looser or stricter
  than the plan); Must include (a recipe planned once in the period,
  on a meal it fits; for that plan only). "Another suggestion" stays
  on its meal with the switch off (L-064).
- From the emulator check (D-058): a dragged dish says where it would
  land ("Move to tomorrow's lunch"); storage warnings say what "may not
  keep until then"; a Must include whose fresh food can't keep until
  any free meal goes on the earliest one, with a warning.

Tests: 337 (318 at 1c2). Checked on the emulator and on the phone.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
```

### Merge message for `phase-1c2-shopping-periods` (merged as `1feeb09`; kept as the style to follow)
```
Phase 1c2: shopping periods and the calendar

- Shopping periods (D-040, D-041): the owner makes them (1 to 28
  days; 3 days / 1 week / 2 weeks), shopping on the first day; they
  never overlap. Schema v4: the upgrade turns saved plans, and the
  weeks around meals no plan covered, into periods, keeping every
  meal and tick. The shopping list's trips are the periods.
- The Plan tab shows one period at a time (D-042): < > and a list of
  periods; today first, earlier days above; dishes grouped by meal;
  ⋮ Change dates (keeps the last day when the first moves), Clear all
  meals, Delete period, each with Undo.
- Press and hold a dish, then drag it to another day or meal: its
  leftovers follow, Undo; the list scrolls near its edges and the day
  under the finger is outlined (D-043 to D-045). Press and let go to
  select several dishes, then Delete with Undo.
- "Plan meals" fills the shown period from today on (D-047), with
  options per day, by weekday (kept in presets) or by date (kept with
  the plan): meals, time and effort, tags to leave out, meals made
  from leftovers of an earlier one (D-046). Variety takes any number.
- Food storage (D-048 to D-050): a meal goes only on a day its fresh
  food still keeps after the shop, food that spoils soon is planned
  first, leftovers only from a dish that keeps; meat, fish and bread
  to freeze are marked on the calendar ("Freeze when you shop",
  "Frozen · thaw Thu 17", "Thaw today", "Cucumber may not keep"), the
  proposed plan, the meal sheet and the shopping list ("Freeze it").
  Food for a meal planned after the shop counts from that day. A
  repeat is the recipe planned longest ago (D-049).
- No recipe that needs prep ahead on a meal whose prep should already
  have started (D-051).
- The planner keeps to time limits for recipes that give only prep
  and cook times (L-054); "boneless, skinless chicken thighs" reads as
  chicken thighs (L-056).

Tests: 318 (260 at 1d). Checked on the emulator (incl. the v3 → v4
upgrade) and on the phone.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
```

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
| `data/db/database.dart` | `AppDatabase([QueryExecutor?])`: the default is the file `meal_planner`; tests pass an in-memory one. `schemaVersion` 4 (v2: D-032, v3: D-036, v4: D-041), seeding, foreign keys. |
| `data/db/database.g.dart` | Generated (committed). Row classes `Recipe`, `Tag`, `RecipeStep` (text in `body`), `RecipeIngredient`, `RecipeVariant`, `RecipeTool`, `Comment`, `Like`, `Profile`, `Ingredient`. |
| `data/seed/tags.dart` | `seedTags`: kind → names. |
| `data/repositories/recipe_models.dart` | `LibraryFilter`, `RecipeCard`, `RecipeDetail` (`totalMinutes`, `tagsOf`, `stepsFor(variantId)`, `toDraft()`). |
| `data/repositories/recipe_repository.dart` | `watchLibrary`, `watchCount`, `watchRecipe`, `loadRecipe`, `saveRecipe`, `setFavorite`, `setRating`, `delete`/`restore`, comments, samples, `meId`. |
| `data/repositories/tag_repository.dart` | `watchTags()`, `addTag(kind, name)` (reuses an existing tag in any case). |
| `data/photos/photo_store.dart` | `PhotoStore(root)`: `import(path) → 'photos/<uuid>.jpg'`, `file(rel)`, `delete(rel)`. |
| `data/providers.dart` | `databaseProvider`, `documentsDirProvider` (must be overridden), `photoStoreProvider`, `recipeRepositoryProvider`, `tagRepositoryProvider`, `tagsProvider`, `libraryFilterProvider` (Notifier: `set`, `clear`), `libraryProvider`, `recipeCountProvider`, `recipeProvider(id)` (autoDispose family). |
| `domain/recipes/*` | `recipe_enums.dart`, `recipe_draft.dart` (`RecipeDraft` etc., `effectiveTotalMinutes`, `wayTotalMinutes`: L-054), `ingredient_text.dart` (`ingredientDraftsFromText`, `ingredientTextFromDrafts`, `stepTextsFromPaste`). |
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
6. Screenshot: `adb exec-out screencap -p > scratch/shot.png` (`scratch/` is git-ignored). To take two in one device-side command (a choice, then its snack's Undo, L-041): `adb shell "input tap X Y; sleep 1.2; screencap -p /sdcard/d1.png; …"`, then `adb pull`. **In Git Bash, start the command with `export MSYS_NO_PATHCONV=1;`** (L-069): otherwise every unquoted `/sdcard/d1.png` (`adb pull`, `adb shell rm`, `adb shell screencap -p /sdcard/…`) is rewritten to `C:/Program Files/Git/sdcard/d1.png` (paths inside a quoted `adb shell "…"` string are left alone).
7. Drive it:
   - `adb shell input tap X Y` (pixels on the 1080×2340 screen; dp × 2.8125 = px). The bottom-nav labels sit at y ≈ 2090; tab x centers are about 108, 324, 540, 756 and 972.
   - `input text "word%sword"` (`%s` is a space);
   - dark mode: `adb shell "cmd uimode night yes"`.
   - On the Plan tab, a tap on a dish opens its recipe page; its ⋮ (x ≈ 955) opens the meal sheet. "Plan meals" sits at about (840, 1856); its sheet's Generate at about (838, 2092). Swipe the list with `input swipe 300 1600 300 500 600` (wait a second or two after launching first, or the swipe is lost).
8. Share a link to the app, as Chrome does (works whether it's open or closed): `adb shell "am start -a android.intent.action.SEND -t text/plain --es android.intent.extra.TEXT 'https://www.loveandlemons.com/hummus-recipe/' -n com.personal.meal_planner/.MainActivity"`. Check it's a share target: `adb shell cmd package query-activities --brief -a android.intent.action.SEND -t text/plain`.
   - Shared **text** works the same way: put the multi-line text in a bash variable and pass `--es android.intent.extra.TEXT '$TEXT'` (add `--es android.intent.extra.SUBJECT '…'` for a subject). Don't escape `$` or newlines: inside single quotes the device shell keeps them as they are (escaping `$` put stray backslashes into the text in session 4). Avoid `'` in the text.
   - The selection menu's "Add recipe": `-a android.intent.action.PROCESS_TEXT --es android.intent.extra.PROCESS_TEXT '…'`.
9. Which app is in front: `adb shell dumpsys activity activities | grep -m1 topResumedActivity`.
10. When the phone and the emulator are both connected, pass `-s R5GL40DL5CR` (phone) or `-s emulator-5554` to adb, and `-d` with the same ID to `flutter run`.

**As of session 21 the emulator has 1f's timers build** (from `fb11fe6`, schema v4, no timer running; POST_NOTIFICATIONS granted), installed over 1c4's (`39070c1`), which went over 1c2's. Sessions 18 to 21 saved no plan and undid or dragged back every move, so the data below still holds. Earlier: the emulator had the 1c2 build from `8c423be` (session 17: everything of 1c2; **schema v4**; sessions 15 to 17 only generated plans and backed out, so the data is as session 14 left it), light mode, with the samples, "Cheese toast", an imported "BEST Hummus", "Perfect Roast Chicken" (Food Network), "Two-Egg Omelette" from text, and **one shopping period, Mon 14 – Sun 27** (made from the old plan by the upgrade; its first day moved to Mon 14 in session 11; 2 weeks long since session 13). Session 14 saved a plan from "Plan meals" for **Tue 15 – Sun 27**: the locked or hand-added meals stayed (Two-Egg Omelette locked on Wed 16's breakfast; Sat 19/Sun 20's meals), the rest was planned again. **"Last used"** now has an "Every Tuesday: lunch from leftovers, dinner" rule. The shopping list there has no ticks, no hand-added items and the default staples. The Reminders app is installed there too (with sample data), and its sessions use the emulator as well: don't uninstall it or clear its data, and ask a busy session before driving the emulator. Tap coordinates on a sheet: take a screenshot first (L-038). The Plan tab's "Plan meals" button is at about (840, 1856); the Shopping tab's share button at (877, 147).

## Environment notes
- Windows 11. Flutter 3.38.7 at `B:\MoreApps\Flutter\flutter` (on PATH), Dart 3.10.7, Java 17 (Eclipse Adoptium), Android SDK at `%LOCALAPPDATA%\Android\Sdk` (platforms 34 and 36, build-tools 36.1.0). **Shared with Reminders: don't `flutter upgrade`.** The app targets SDK 36 (Android 16), so predictive back applies (L-014).
- **Code generation:** `dart run build_runner build --force-jit` (L-016).
- **Tests with the database** use `NativeDatabase.memory()`. On Windows, sqlite3 2.9.4 falls back to the system's `winsqlite3.dll` when there's no `sqlite3.dll`, so no setup is needed.
- adb isn't on PATH: `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`. To check an APK's signer, use `build-tools/36.1.0/apksigner.bat verify --print-certs <apk>` (L-015).
- Phone: Galaxy S25 FE, model `SM-S731U1`, adb serial `R5GL40DL5CR`, Android 16 / One UI 8. 1080×2340 px at density 450 = **384×832 dp**, **3-button navigation**. USB debugging is already on (set up for Reminders); Auto Blocker must be off to install (L-013).
- Emulator: `Medium_Phone_API_36.1` (x86_64 Google Play image), set up to match the phone.
- `flutter doctor` warns about cmdline-tools and licenses. That's harmless (L-001). Gradle cache trouble: L-002. Git commits: Bash with a heredoc (L-003).
- Python 3.10 is installed (handy for one-off data prep, e.g. trimming the USDA datasets in Phases 2 and 4). Node and the `gh` CLI aren't installed.
