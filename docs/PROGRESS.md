# Progress & handoff

Updated at the end of every working session. Newest status first. Read it
together with `DECISIONS.md` and `LESSONS.md`. These docs are meant to be
enough on their own: you shouldn't need an earlier session's transcript.

---

## Status as of 2026-12-31 (session "App Store release requirements": an iPhone version for the owner's family; D-470)
- **The owner:** wants the app on their family's iPhones soon, free, from the family's Mac, with the whole app working before they start. The app stores wait.
- **Where:** branch **`phase-6a-iphone`**, worktree **`B:\Personal\Meal-Plan_iphone`**, from `main` at `c9c923f`. No schema or server change. Not merged. Doc numbers D-470 to D-474, L-470 to L-474 (only D-470 used).
- **Built:** `ios/` (from Flutter 3.50.4's template), the icon (`tool/ios/make_icon.py`), start-up without Android, ordinary iPhone notifications for timers, meals and weigh-ins, the picture walk (`integration_test/walk.dart`), `.github/workflows/ios.yml`, `tool/ios/install.command`.
- **Tests:** all 1579 passed on Flutter 3.38.7 (357 s) and on 3.50.4 (425 s, in a scratch copy, with `B:/Personal/MealPlanner_Tools/flutter_ios/bin` first on PATH). `test/iphone_walk_test.dart` walks 18 screens at three iPhone sizes.
- **Never compiled for iOS yet**, and never on a simulated or real iPhone. `install.command` has only had its syntax checked.
- **Waiting on the owner:** whether GitHub has a card on file, and their OK for the first run on GitHub's Mac; the Mac's model and macOS, and the iPhones' iOS versions.
- **Next steps, in order:**
  1. With that OK: `git push origin HEAD:ios-build` (never with force), then `git fetch origin ios-results` for the pictures, `log.txt` and `project-changes.patch` (commit what the first `pod install` changed in `ios/`).
  2. A real iPhone early, with a small try of AlarmKit and a Safari share extension on the free account.
  3. Google's iPhone client: `googleIosClientId` in `backend_config.dart`, its URL scheme in `Info.plist`, its id in Supabase; a nonce in code first.
  4. The scanner (Apple's own, behind `ReceiptScanner`), sharing in and out (`ShareReceiver`), the ringing timer.
  5. A Done key over the number keyboard (16 boxes), "share it from Chrome", the white launch screen in dark mode.
- **Before merging:** the emulator, to see that Android is unchanged.

## Status as of 2026-12-30, 20:56 (session "Merging pending changes", the combining session: ticked items to the pantry is in `main` and on the phone; D-330)
- **In `main` now: `phase-2e-ticked-to-pantry`** (D-460; built and tested as `189f8dd` on `combined-2026-12-30f`). Still **schema v27**, no server change.
- **Tests:** all **1571** passed (335 s); format clean; analyze clean in pieces (one piece crashed, clean when halved, L-310).
- **Tried on the emulator:** three items ticked and a hand-added "Paper towels": "Add 3 ticked items to the pantry", the message ("left out Paper towels"), Undo, adding again; the pantry has them, "Freeze it" chicken in the freezer; one more tick offers 1, also seen in dark mode. No errors in the log.
- **Not tried on a device:** a shared pantry, a list with chosen recipes, large text.
- **The emulator has this build** (x86_64, code 4001, SHA-1 `47318565…57dd`). Left there by the test: Apple juice, Garlic and Chicken breasts in its pantry, four ticks and Paper towels on its list.
- **On the phone since 2026-12-30 20:57, with the owner's OK:** all of `main`'s code (arm64 split, code 2001, SHA-1 `1aecf06f…188e`, data kept). Not opened there by us, not tried by the owner yet.
- **Nothing else is waiting to be merged.**

## Status as of 2026-12-30, night (session "Shopping list to pantry button": the shopping list's ticked items go in the pantry with one button; D-460)
- **The owner:** "can we make a button to add all checked items from shopping list to pantry (say someone lost their receipt)".
- **Where:** branch **`phase-2e-ticked-to-pantry`**, worktree **`B:\Personal\Meal-Plan_ticked`**, from `main` at `d4e77c2`. **No schema or server change** (v27). Doc numbers D-460 to D-464 and L-460 to L-464 (only D-460 used). Not merged, not on a device.
- **What:** D-460. Code: `lib/features/shopping/ticked_to_pantry.dart`.
- **Tests:** all 1571 passed (`python tool/run_tests.py`, 336 s). Analyze (in pieces, L-310) and format clean.
- **Seen as pictures from a widget test:** Matcha light, dark, and at text sizes 1.5 and 2. **Not on the emulator or the phone.**
- **To look at on the emulator:** Shopping: tick a few items and a hand-added "Paper towels", scroll down, tap the button: the message, then Undo. Again, then tick one more: it offers 1. Shopping → Pantry has them with their dates.
- **Next steps:** the merge into `main`, the phone with the owner's OK (split build, v27), the owner's try.
- **Merge message:**
  ```
  Merge phase-2e-ticked-to-pantry: ticked items go in the pantry

  A button below the shopping list adds everything ticked to the pantry,
  with Undo, for when there's no receipt to scan. Nothing goes in twice,
  and what isn't food stays out. No schema change. D-460.
  ```

## Status as of 2026-12-30, 20:20 (session "Merging pending changes", the combining session: "add any food" is in `main`; on the phone; D-330)
- **In `main` now: `phase-1am-add-any-food`** (D-445, tested as `1f4b1be`, the same files as `5057fd4` on `combined-2026-12-30e`), on top of round 5 (next section). Still **schema v27**, no server change.
- **On the phone since 2026-12-30 20:14, with the owner's OK:** `main` as of `d4e77c2` (round 5, Save's arrow D-440, D-445), arm64 split, code 2001, SHA-1 `ebd64dce…783a`. **Not opened there by us** (the owner was using the phone), and not tried by the owner yet.
- **The emulator has the same code** (x86_64, code 4001, SHA-1 `a77e536f…3e18`). Left there by tests, in Wed 30's breakfast: two hard-boiled eggs, a made bagel, Butter (2 tbsp) and "zorblax"; the last two are simple foods too.
- **Tests:** all 1561 passed in the feature session's run. In the combining session's run one of the three parts hung at its start (`PathExistsException` on `build/test_cache/…cache.dill.track.dill`: two parts wrote it at once, as in L-308, though they start 12 s apart). Its 45 files were run again on their own; 4 tests there failed in their clean-up only, because their temp folders (`meal_planner_test_*`) were gone, cause not known. Those 4 files passed when run again (62 tests).
- **Tried on the emulator** (light, keyboard up): "butter", "rice" (White rice's ⅓ is drawn right), a made-up food with "Add … as a new food"; "as already eaten"; 1 tbsp to 2 tbsp of butter; no errors in the log.
- **Not tried on a device:** Undo and "Not yet" for these foods, "Show N more", dark mode, large text; and the list in the next section.
- **Nothing is waiting to be merged.** Next: the owner's try; then the "2 milk" name on the shopping list (next section).

## Status as of 2026-12-30, night (session "Adding missing simple foods to meal plan": Plan's "+" finds any food; D-445, L-445)
- **The owner:** "i dont see certain things from simple foods, like butter... i want ability to add everything i ate".
- **Where:** branch **`phase-1am-add-any-food`**, worktree **`B:\Personal\Meal-Plan_anyfood`**, from `main` at `0a89e8e`, with round 5 (`fe3928a`) merged in. **No schema or server change** (v27). It goes in next; the combining session merges it (D-330).
- **What:** D-445. Code: `lib/features/plan/dish_picker.dart`, `lib/domain/nutrition/usual_serving.dart`, `OwnFoodRepository.addBuiltIn`, `Food.boughtAs` (used in `useOwnFoods`).
- **Tests:** all **1561** passed with round 5 merged in (`python tool/run_tests.py`, 337 s). Format clean; analyze clean on `lib/features/plan`, `lib/domain`, `lib/data` and `test` (the whole of `lib/features` at once crashed again, L-310).
- **Seen as pictures from a widget test:** the picker empty, with "butter", "rice" and a name that is nowhere, and the plan after, in Matcha light, dark and at text size 1.5. (⅓ is an empty box there: the test has no fallback font. Look at White rice on the emulator.) **Not on the emulator or the phone.**
- **To look at on the emulator:** Plan → a meal's "+" → type "butter", tap it, Done: "1 tbsp (14 g) · 100 kcal" on the plan; tap it there, change the amount. Undo, then More → Foods: Butter isn't under the simple foods. "eggs", "rice", "milk". A made-up name → "Add … as a new food" → Save. The search with the keyboard up.
- **Next steps:** the merge, the phone with the owner's OK, the owner's try.
- **Merge message:**
  ```
  Merge phase-1am-add-any-food: Plan's "+" finds any food

  Searching in a meal's "+" also finds the 625 foods built into the app,
  each added at a usual serving with one tap, and drinks. A food that
  isn't there can be typed in on the spot. An own food without a price
  goes by the built-in food of the same name. No schema change. D-445.
  ```

## Status as of 2026-12-30, 19:55 (session "Merging pending changes", the combining session: round 5 is in `main`; D-330)
- **Round 5 is in `main`** (built and tested as `4f446cf` on `combined-2026-12-30d`; still **schema v27**, no server change): the owner can leave a shared plan (D-435), Plan's List | Month switch as two icons (D-450), made meals leave the shopping list (D-455). Save's arrow (D-440) was in `main` already.
- **Tests:** all **1552** passed (`python tool/run_tests.py`, 305 s); format clean; analyze clean in pieces (`dart analyze lib/features` as a whole crashed again, L-310: four pieces of it are clean).
- **One conflict in code:** the Shared tab's app bar in `plan_screen.dart` now has `_actions(menu: SharedPlanMenu(…))`, the new switch with the new menu in it.
- **Tried on the emulator** (light, Matcha): List and Month and back with taps on the same spot; ▾ on Shared, a plan's ⋮, Leave plan's question (cancelled); an egg added to today's breakfast in the evening ("as already eaten", not on the list), another with Not yet (on the list, 1); a bagel marked Made (5 to buy became 4); New recipe → Save ▾ shows "Save as a version of…". No errors in the log.
- **Not tried on a device:** really leaving a plan (Test Plan 1 is shared with the owner's own account), "Who takes over?" with three people, picking a dish under Save ▾, dark mode and large text.
- **The emulator has this build** (x86_64, code 4001, SHA-1 `78b39b5e…f801`). Left there by the test: two hard-boiled eggs and a made bagel in Wed 30's breakfast.
- **The phone** has this round since 20:14 (section above).
- **Seen, not fixed (older than this round):** the shopping list calls 2% milk "2 milk" (the % is lost from the name).
- **Not in this round:** `phase-1am-add-any-food` (D-445); it went in right after (section above).
- The unmerged branches of Dec 21 and 22 (`phase-1n`, `1p`, `1u`, `1w`, `1x`, `1y`, `1aa`, `1ab`) differ from `main` only by old notes in the docs: nothing to merge.

## Status as of 2026-12-30, night (session "List/month toggle on plan screen": the switch is two icons at the right; D-450)
- **Where:** branch **`phase-1an-plan-view`**, worktree **`B:\Personal\Meal-Plan_planview`**, from `main` at `0a89e8e`. **No schema or server change** (v27). Doc numbers D-450 to D-454 and L-450 to L-454 (only D-450 used). 445 to 449 were left for `phase-1am-add-any-food`.
- **What:** D-450. Code: `PlanViewSwitch` and `_actions` in `lib/features/plan/plan_screen.dart`.
- **Tests:** all 1537 passed (`python tool/run_tests.py`, 484 s with another session testing too). Analyze and format clean on the changed files.
- **Seen as pictures from a widget test:** Matcha light, dark and at text size 1.5; Original light and dark. **Not on the emulator or the phone.**
- **When merging:** tests that tapped `SegmentedButton<PlanView>` or `find.text('List')` on Plan now use `planView('List')` from `test/helpers.dart`.
- **To look at on the emulator:** Plan: tap the calendar icon, then the same spot again. Month → › → Today. Shared, both views. Hold a dish: the selection bar covers the switch, as before.
- **Next steps:** the merge into `main`, the phone with the owner's OK (split build, v27), the owner's try.
- **Merge message:**
  ```
  Merge phase-1an-plan-view: Plan's List | Month switch at the right

  The switch beside the title is now two icons in a light pill at the
  right of the bar, before the menu. Tapping the same spot goes back and
  forth. No schema change. D-450.
  ```

## Status as of 2026-12-30, night (session "Eggs logged in plan auto-added to shopping list": made meals leave the shopping list; D-455)
- **The owner** ate two eggs, added them to today's plan, and the list wanted to buy them. They said yes to both parts of D-455; they haven't tried them.
- **Where:** branch **`phase-1ao-eaten-meals`**, worktree **`B:\Personal\Meal-Plan_eaten`**, from `main` at `25e36f4`. **No schema or server change** (v27). Doc numbers D-455 to D-459 and L-455 to L-459 (only D-455 used). Not merged, not on a device.
- **What:** D-455. Code: `shoppingRowsProvider`, `ShoppingRow._shownOf` and `ShoppingRows.allMade` (`shopping_providers.dart`), `_markEaten` and `_sayEaten` (`add_meal.dart`), `mealIsOver` (`meal_reminders.dart`), `MealTimeRepository.isOver`, `PantryRepository.takeAgainFor` and `restoredFor`, `PlanRepository` (`changeRecipe`, `setServings`, `setPortion`, `deleteMeal`, `restoreMeals`).
- **Tests:** all 1546 passed (`python tool/run_tests.py`, 342 s). Analyze (in pieces, L-310) and format clean. Two older breakfast tests in `plan_test.dart` now run at 8 am (`pumpPlanEarly`): at noon, what's added to breakfast is already eaten.
- **When merging:** `phase-1am-add-any-food` changes `add_meal.dart` too: it adds the same `flutter_riverpod` import and a `ProviderScope.containerOf` read (keep one container, read both providers), and its Undo also deletes the foods it saved (`madeFoodId`). Keep that in the Undo branch; "Not yet" keeps the dishes, so it keeps those foods.
- **To look at on the emulator:** after 9 am, Plan → today's breakfast "+" → a simple food → Done: "… as already eaten", the dish says Made, and Shopping doesn't have it. "Not yet": it's planned, and on the list. Then on a meal still to come: Made takes its items off the list, ticked ones stay. The message's length at text size 1.5.
- **Next steps:** the merge, the emulator, the phone with the owner's OK, the owner's try.
- **Merge message:**
  ```
  Merge phase-1ao-eaten-meals: made meals leave the shopping list

  The list no longer buys for meals marked Made. A dish added to a meal
  that's over is marked Made at once, with "Not yet" to plan it instead.
  Changing or deleting a made dish keeps the pantry right. No schema
  change. D-455.
  ```

## Status as of 2026-12-30, night (session "Save button dropdown for recipe versions": Save has an arrow with "Save as a version of…"; D-440)
- **In `main`** (`d1af65d`, 2026-12-30, the owner said to merge). **Not on the phone or the emulator yet.** Branch `phase-1al-save-menu`, worktree **`B:\Personal\Meal-Plan_savemenu`**, from `main` at `e455f46`. **No schema or server change** (v27). Doc numbers D-440 to D-444 and L-440 to L-444 (only D-440 used).
- **What:** D-440. Code: `SaveButton` in `lib/features/recipe_edit/editor_parts.dart`, `_saveAsVersionOf` in `recipe_editor_screen.dart`.
- **Tests:** all 1537 passed (`python tool/run_tests.py`, 360 s). After that only the menu moved 8 dp down; the 7 test files that open the editor passed again (58 tests). Analyze and format clean on the changed files.
- **Seen as pictures from a widget test:** Matcha light and dark, Original, text size 1.5 (the title "New recipe" is cut short there). **Not on the emulator or the phone.**
- **To look at on the emulator:** Recipes → + → New recipe, type a name: Save ▾ → Save as a version of… → a dish → its page with the new version chosen. The same after importing a link. The arrow with the keyboard up.
- **Next steps:** the phone with the owner's OK (split build, v27), the owner's try.
- **Merge message:**
  ```
  Merge phase-1al-save-menu: Save as a version of… in the Save button

  A new recipe's Save button has an arrow with "Save as a version of…",
  in place of the text button under the name. Picking the dish saves the
  recipe as its next version. No schema change. D-440.
  ```

## Status as of 2026-12-30, night (session "Leaving a shared plan": the owner can leave, a ⋮ on every shared plan; D-435)
- **Where:** branch **`phase-5l-leave-own-plan`** (pushed), worktree **`B:\Personal\Meal-Plan_leave`**, from `main` at `e455f46`. **No schema or server change.**
- **What:** Leave plan for a plan's owner, who hands it over on the way out; Plan → Shared → ▾ has a ⋮ on each plan. All of it in D-435.
- **Code:** `SharedPlanMenu`, `runSharedPlanAction` and `leavePlanInteractive` in `lib/features/plan/shared/shared_sheets.dart`; `SharedPlanRepository.leave(newOwner:)`.
- **Tests:** the full suite passed (1540, 6 of them new), analyze is clean (in pieces, L-310), and the list, its menu and both questions were looked at as pictures from widget tests. **Not on the emulator or the phone.**
- **To look at on a device:** ▾ on Shared, a ⋮ on a plan that isn't the one shown; leaving your own plan with one other person and with two (needs the real server and a second account).
- **Next steps:** the combined build (D-330; `phase-1al-save-menu`, which only touches the recipe editor, is being built at the same time), `main`, the phone with the owner's OK.
- **Doc numbers:** D-435 is used; D-436 to D-439 and L-435 to L-439 are this branch's and free. `phase-1al-save-menu` has 440 to 444 of both. **The next free ones are D-445 and L-445.**
- **Merge message:**
  ```
  Merge phase-5l-leave-own-plan: the owner can leave a shared plan

  Leave plan hands the plan to someone else on the way out. Each plan
  in the list of shared plans has a menu with its options. No schema or
  server change. D-435.
  ```

## Status as of 2026-12-30, 18:30 (session "Resume merging and building changes", the combining session: rounds 3 and 4 are in `main` and on the phone; D-330)
- **Round 4 is in `main`** (`70574e6`, **schema v27**, **1534 tests**, all passed on `601fc2d`, the same code): meal formulas (D-415) and plans that use the food at home (D-420). Round 3 (`7523b6d`, v26, 1457 tests) was before it: clear names, no help cards, receipt prices, the new look. The sections below that call these "waiting" are out of date; their names for screens are the new ones (D-405).
- **Fixed while combining round 4:** Swap's suggested formula looks at the food at home too (`_suggestFormula` in `plan_editor.dart`), and leftovers are never planned into a meal whose main dish is formulas only (`takesLeftovers` in `planner.dart`). `test/domain/formulas_home_food_test.dart` covers both.
- **Tried on the emulator, round 4** (light, some of it dark): v26 to v27 on real data; making, editing, swiping away a formula and Undo; Generate with formulas, with recipes and with "As much as possible"; "your onion and carrots"; "Leftovers you have" on two dinners; Swap all dishes and Undo; Save plan, the shopping list, "Planned for tomorrow's dinner" on the Leftovers tab. No errors in the log. **Round 3:** all five themes, the new names, Foods, Account, Plan settings, eggs priced "from your receipts", text size 1.5.
- **Not tried on a device:** scanning a new receipt and undoing it, the note on a receipt's review, a formula with fixed recipes or on a shared plan.
- **How it works, worth knowing:** a meal whose Leftovers is "Cook extra" doesn't take a leftover you already have (`takesLeftovers`); if no other meal can, the plan lists it under "Won't keep and not in this plan". With Default it is planned.
- **On the phone since 2026-12-30 18:41, with the owner's OK:** rounds 3 and 4 (the build of `601fc2d`, SHA-1 `03c84745…fe37`, v27). It opens on the owner's data without errors. Only builds with v27 or later can go on now. The owner hasn't tried it yet.
- **The emulator has the same build** (x86_64, code 4001, v27), with a test plan for Wed 30 to Sun 3, a leftover pad thai, and Plan settings changed by the test (Food you have: As much as possible).
- **Server: everything is applied, `20261231000000_food_prices.sql` too** (2026-12-30, with the owner's OK, sharing on by default). Trial rolled back first (24 checks), then live: all 10 files in `supabase/checks/` pass (514 checks), `db advisors` shows only the usual kind of warning. Tried from the emulator: its test receipt's 6 prices arrived, and turning off Account → Share my food prices took them away again. It's left off there, so test prices don't count. Not seen yet: other people's prices in the app (needs two other people who bought the same food).
- **Next free doc numbers: D-475 and L-475** (470 to 474: the iPhone version, `phase-6a-iphone`; 465 to 469: "Today" in Plan's list, `phase-1ap-today-button`; 435 to 439: leaving a shared plan, `phase-5l-leave-own-plan`; 440 to 444: Save's arrow; 445 to 449: adding any food, `phase-1am-add-any-food`; 450 to 454: Plan's List | Month switch, `phase-1an-plan-view`; 455 to 459: made meals and the shopping list, `phase-1ao-eaten-meals`; 460 to 464: ticked items to the pantry, `phase-2e-ticked-to-pantry`). CLAUDE.md points here. Taken: everything up to D-306 and L-314 (L-311 is free), D-307 and L-315 to L-319 (tile counts), D-310 to D-319 and L-320 to L-329 (5e), D-320 to D-329 and L-330 to L-339 (Boards), D-330, and 340 to 434 for both, in the blocks in the table above and: clear names 405 to 409 (`phase-1ah-clear-names`, being built), receipt prices 410 to 414 (`phase-5k-receipt-prices`, being built), meal formulas 415 to 419 (`phase-1ai-meal-formulas`, being built), planning around food at home 420 to 424 (`phase-2d-plan-home-food`, being built), no help cards 425 to 429 (`phase-1aj-no-help-cards`, being built), new look 430 to 434 (`phase-1ak-new-look`, being built), friends menu 340 to 344, plan invites 345 to 349, leftovers 350 to 354, recipes from photos 355 to 359, post photos 360 to 364.

## Status as of 2026-12-30, evening (session "Meal formulas": meals built from parts, which plans fill in; D-415, L-415)
- **The owner:** "implement meal formulas" (D-105's plan, not built until now).
- **Where:** branch **`phase-1ai-meal-formulas`**, worktree **`B:\Personal\Meal-Plan_formulas`**, from `main` at `e6aff3e`. It contains round 3, `combined-2026-12-30b` (`d83d65a`): **merge it after that one,** in round 4. The combining session merges it (D-330), then `phase-2d-plan-home-food`.
- **Phone schema v27** (table `meal_formulas`). **No server change.** Once it's installed, no v26 build can go back on.
- **What:** More → Meal formulas; the planner mixes them in; Plan settings → a meal → Main dish → Meal formulas; swaps on the proposed plan stay within a part. All of it in D-415.
- **Code:** `lib/domain/planner/formulas.dart`, `chooseFormula` and the formula block in `planner.dart`, `mixAgain` in `plan_editor.dart`, `formula_repository.dart`, `lib/features/formulas/`.
- **Tests:** 1494, with round 3 in. The full run on `9e423a1` passed 1492; the other two (`look_test`, `pantry_test`) tapped rows on More that the new row had pushed below the fold. They scroll now, and every test file that opens More passes (174 tests). Since the full run only those two tests and one subtitle on More changed.
- **Seen as pictures from widget tests** at 384×832 dp: in the new look (Matcha): light, dark, and text size 1.5 and 2. **Not on the emulator or the phone.**
- **Conflicts to expect:** `phase-2d-plan-home-food` changes `generatePlan` too. It wraps `fit:` inside `pickMain` and `pickExtras`; a formula's dishes go through those two, so they're covered. It adds a parameter next to `formulas:` in `PlanEditor` and `makePlan`, and has no schema step (v27 is this one).
- **To look at on the emulator:** v26 → v27 on its data. More → Meal formulas → New meal formula: Main dish → Any Sandwich, Add a dish → 3 × Any side, Lunch, Save. Plan meals → Settings → Lunch → Main dish → Meal formulas → Generate: a sandwich and 3 different sides every lunch. ⇄ on a side; tap the sandwich → Swap all dishes → Undo; Save plan; the shopping list has it all. Swipe the formula away, Undo. The search in the dish sheet with the keyboard up. Light and dark.
- **Next steps:** the combined build, `main`, the phone with the owner's OK. **Ask the owner** after their try: are formulas planned often enough, and should Swap on a saved plan stay within the part (needs a server migration)?
- **Merge message:**
  ```
  Merge phase-1ai-meal-formulas: meals built from parts

  A meal formula is a meal with parts to fill in, like any sandwich and
  3 sides. Plans mix them in with recipes, or use only formulas for a
  meal. Swaps stay within a part, and a whole meal can be picked again.
  Schema v27, no server change. D-415, L-415.
  ```

## Status as of 2026-12-30, evening (session "Meal planning from existing food": plans use the pantry and the leftovers; D-420)
- **The owner:** "implement planning around food that we already have". They haven't seen or tried it.
- **Where:** branch **`phase-2d-plan-home-food`** (pushed), worktree **`B:\Personal\Meal-Plan_homefood`**, from `main` at `1837131`, with round 3 merged in (`combined-2026-12-30b`, `d83d65a`: clear names, no help cards, receipt prices, the new look). **No schema or server change.** Not on a device; the combining session merges it (D-330).
- **What:** Plan settings → **Food you have** (Off · Prefer · As much as possible; Prefer unless changed). Recipes that use the pantry come up more, food close to its date most; dishes on the leftovers list go on the plan first; the proposed plan says what it uses and what won't keep. All of it, and what's not in it: D-420.
- **Code:** `lib/domain/planner/home_food.dart` (`HomeFood`: what each recipe would use, worked out once; `HomePool`: what's left as the plan grows; `homeWeight`), `generatePlan(home:)` with `homeFit` around every pick's `fit`, and the block after Must include that fills `eatUp`; `PlannedMealDraft.madeMealId`; `PlanRepository.homeFood(period)`; `PlanEditor.homeUse()`; `lib/features/plan/home_food_parts.dart` (all the new screen parts).
- **When merging:** it goes in after `phase-1ai-meal-formulas` (round 4).
  - `phase-1ai-meal-formulas` changes `planner.dart` as well. Its picks (`pickFormula`) call `_pick` with a `fit:`: make that `fit: homeFit(key, …)`, or formulas ignore the pantry. If a formula meal takes a branch of its own in the main loop, its dishes must go through `add()`, which takes their food from what's at home.
- **Tests:** 37 new ones. Before round 3 was merged in: every test file of the plan, pantry, shopping, leftovers and shared plan code passed (732 tests). With round 3 in: the planner, plan, leftovers and new test files passed (214), analyze is clean on the whole project (in parts, L-310). **The full suite hasn't been run on this branch.**
- **Speed:** 500 recipes that all use something at home, two weeks of lunches and dinners: about half a second to get ready and half a second a plan, on the PC in debug mode with other sessions running. Not measured on the phone.
- **Seen only as pictures from a widget test** (light and dark), before the new look (D-430). Not on the emulator or the phone.
- **To look at on the emulator:**
  1. Shopping → Pantry → "+": spinach, chicken thighs, milk, with dates in the next days. Plan meals → Generate: "Uses … you have", "Uses your …" on the dishes, the "Won't keep" line; Regenerate, Swap (⇄) and Remove change them.
  2. Mark a dinner with extra servings Made. Plan meals: it's the first dinner (or lunch, with lunches planned), "Leftovers you have". Save. Shopping → Leftovers says "Planned for …". Mark that meal Made: the servings come off.
  3. Plan settings → Food you have: the ⓘ, the three choices, Off changes the plan back; dark mode.
- **The owner's try (scene):** put what's in the fridge in Shopping → Pantry with its dates, then Plan meals → Generate and see whether the first days use what goes off first. If the plan feels samey, Off; if food still goes to waste, As much as possible.
- **Next steps:** the merge, the full test run, the emulator, the phone with the owner's OK.
- **Merge message:**
  ```
  Merge phase-2d-plan-home-food: plans use the food at home

  Plan settings has "Food you have": recipes that use the pantry come up
  more often, what goes off first most of all, and dishes on the
  leftovers list go on the plan before anything is cooked. The proposed
  plan says what it uses and what won't keep. No schema change. D-420.

## Status as of 2026-12-30, evening (session "UI styling and color scheme refresh": a new look in four colors, with the old one a tap away; D-430)
- **The owner:** "make the ui slightly more stylish and trendy in the way it looks and color scheme ... make sure it can be undone in case i dont like".
- **Where:** branch **`phase-1ak-new-look`**, worktree **`B:\Personal\Meal-Plan_look`**, from `main` at `c7f5dc9`. No schema or server change, no new package; two fonts in `assets/fonts/` (0.5 MB). For the combined build (D-330). Not on a device.
- **What:** More → **Theme**: Matcha (standard), Raspberry, Blueberry, Tangerine, and Original, the app exactly as it was. All of it, and why: D-430. Code: `lib/app/looks.dart`, `lib/features/more/look_screen.dart`.
- **Tests:** **all 1428 passed** (`python tool/run_tests.py`, 290 s) at `60d84d9`, which has `combined-2026-12-30b` (`ea56be8`: clear names and no help cards) in it, so this run counts for those two as well. 16 are new. Analyze (in pieces: the whole of `lib/features` at once crashed again, L-310) and format clean.
- **Seen as pictures from a widget test** (`scratch/pics.sh` in the worktree): 29 screens in Matcha, light; the same in Blueberry, dark; the main ones in the rest. After the merge the main screens again, in all five, and at 1.5 times the text size in Matcha and Original: both cut off the same few things (filter chips, a day's heading), so the new fonts make nothing worse.
- **When merging:**
  - The app's theme is no longer `buildTheme` in `app.dart` but `themeFor` in `looks.dart`. `_originalTheme` there must stay as it is.
  - A new search box on another branch (filled, round, `BorderSide.none`) needs `.borderless` after its `InputDecoration(...)`, or it gets a line around it. A text box with `InputBorder.none` needs that as `enabledBorder` and `focusedBorder` too.
  - Likely conflicts, all small: the imports of `library_screen.dart`, `social_parts.dart`, `dish_picker.dart`, `plan_pickers.dart`, `pantry_screen.dart` (one line each); `more_screen.dart` with `phase-1ah-clear-names` (Theme sits after Timers).
- **On the emulator:** the app opens in Matcha; More → Theme, tap each one: the whole app changes at once. Close the app and open it again: no flash of another look. Original: compare with a picture from before (wallpaper color, Android's font). Dark mode. The largest font size on Plan and Shopping. A photo recipe's page and Home with real photos.
- **To ask the owner:** which one they like, and whether they miss their wallpaper's color.
- **Merge message:**
  ```
  Merge phase-1ak-new-look: a new look in four colors, the old one kept

  New fonts, white cards on a pale page, pill-shaped chips and a full
  accent color. More -> Theme picks Matcha, Raspberry, Blueberry or
  Tangerine, or Original, which is the app exactly as it was. No schema
  change. D-430, L-430, L-431.

## Status as of 2026-12-30, evening (session "Clearer labels": new names and shorter texts across the app; D-405, D-406, L-405)
- **The owner:** "library should say recipes instead … my foods implies i own all them … go through the app and see where labels can be made more [intuitive] … long descriptive text, consider either shortening or maybe better putting in a help button", and "if there are any visual elements that might be made more intuitive, feel free to do that as well".
- **Where:** branch **`phase-1ah-clear-names`**, worktree **`B:\Personal\Meal-Plan_names`**, from `main` at `f243738`. **No schema or server change (v26).** Not on the emulator or the phone. The combining session merges it (D-330), **before** `phase-1ai-meal-formulas` and `phase-5k-receipt-prices`. `phase-1aj-no-help-cards` (from `main`) can go before or after it: where they conflict (`_Intro`, `_SharedIntro` in `plan_screen.dart`), take its deletion.
- **What:** the table of old and new names is in D-405; ⓘ, the Regenerate button and the new icons in D-406. The older sections below still use the old names: Library = Recipes, My foods = Ingredients, Restaurant & store = Takeout & ready-made, single item = simple food, Goes with = Suggested sides, Mine = My plan, Not claimed = Needs a cook.
- **Tests:** 1412 passed in the full run on `bd4ad78` (1411 and one new; only docs changed since); analyze clean, formatted.
- **Seen as pictures from widget tests** (87 screens at 384×832 dp): light, dark, and text size 1.5 and 2. Two labels were cut off at large text and are fixed (L-405).
- **Conflicts to expect:** texts in `plan_settings_screen.dart`, `plan_result_screen.dart` (Regenerate moved from the app bar to the bottom row), `foods_tab_bar.dart`, `own_foods_screen.dart`, `bought_foods_screen.dart`, `meal_sheet.dart`. A branch that adds texts takes the new names.
- **To look at on the emulator:** the bottom bar and More; Foods, both tabs and ⋮ (Remove simple foods, Undo); a recipe's Suggested sides → Pick sides; Plan meals → Settings (ⓘ at the top, Dishes) → Generate → Regenerate, ⇄ on a dish, Save plan; a shared dish that Needs a cook; Meal times & reminders → ⓘ; the pantry and shopping list when empty; Account → ⓘ. Light and dark.
- **Next steps:** the combined build, `main`, the phone with the owner's OK. Then ask the owner whether any new name reads wrong to them; "shopping period" was left alone as their own word.
- **Merge message:**
  ```
  Merge phase-1ah-clear-names: clearer names, shorter texts

  Library is now Recipes, My foods is Ingredients, Restaurant & store is
  Takeout & ready-made, single items are simple foods, Goes with is
  Suggested sides. Long explanations are behind an info button.
  Regenerate is a labelled button beside Save plan. The add recipe sheet
  scrolls at large text sizes. No schema change. D-405, D-406.
  ```

## Status as of 2026-12-30, evening (session "Crowd-updated food nutrition and prices": receipts set food prices, and share them; D-410; server NOT applied; waiting for the combined build)
- **The owner:** when a receipt is scanned, update the default price by itself, for everyone. What and why: D-410.
- **Where:** branch **`phase-5k-receipt-prices`**, worktree **`B:\Personal\Meal-Plan_prices`**. **No schema change.** Numbers: D-410, L-410, L-411.
- **Code:** `lib/domain/nutrition/receipt_prices.dart` (the rules), `lib/data/repositories/price_repository.dart`, `usePrices` in `food_match.dart`, `lib/features/account/share_prices.dart` (the switch and the note), `_startOwnFoods` in `app.dart`.
- **Server: applied since (first section).** `supabase/migrations/20261231000000_food_prices.sql` with `supabase/checks/food_prices_rls.sql`: tried on the real server and rolled back (L-312), all 24 checks passed, nothing left behind. The app works without it: only your own receipts count then.
- **Also fixed:** the "Goes with" sheet and a recipe page could share one stream (L-410).
- **Tests:** all **1440** pass at `654bb65` (29 new; `python tool/run_tests.py`, 396 s); after it only docs and a SQL comment changed. Analyze clean on the changed folders, format clean. No mutation check.
- **Not on the emulator or the phone.** To look at there:
  1. Scan (or type in by a test receipt) "BELL PEPPER 1.29". Open a recipe with a bell pepper: its cost goes up. More → Foods → search "bell": "from your receipts". Undo the receipt: both go back.
  2. More → Account → "Share my food prices", light and dark; the note on a receipt's review, gone with the switch off.
  3. A recipe open, edit it, save: the page shows the new numbers (L-410).
  4. More → Foods → Banana keeps a typed price after a receipt with bananas.
  5. With the server part: **no shared price shows with today's two accounts, and that's not a bug.** It takes three: two who bought the food, seen by a third. What can be seen with two is that `price_reports` gets the phone's rows, and loses them with the switch off. The third person is a test in `test/features/receipt_prices_test.dart`.
- **Conflicts to expect:** `phase-1ah-clear-names` changes wording in `receipt_screen.dart` and `own_foods_screen.dart`; here they got one line and one tile.
- **Next steps:** the combining session merges it, asks the owner about the server part and applies it. Then the owner's try: scan the next grocery receipt, and look at a recipe that uses something from it.
- **Merge message:**
  ```
  Merge phase-5k-receipt-prices: receipts set what food costs

  A scanned receipt's prices replace the built-in ones in recipes, plans
  and the shopping list, by themselves. While signed in they also help set
  everyone's default, without a name, once two other people bought the
  food. A switch on Account turns that off. Needs the server's
  20261231000000_food_prices.sql for the shared part; still schema v26.
  D-410, L-410, L-411.
  ```

## Status as of 2026-12-30, 10:30 (session "Resume merging and building changes": rounds 1 and 2 of the combined build are in `main` and on the phone; D-330)
- **This is the combining session.** **The sections below that call these branches "waiting" or their server part "not applied" are out of date.**
- **Round 2 is in `main`** (`affb8e6`; **schema v26**, **1411 tests**, all passed on `ba3e67b`, the same code): post photos, plan invites, leftovers, board photos, person posts, recipe menu.
- **Tried on the emulator** (real server): v25 to v26 on its data; a post with several photos (add, take out, swipe, delete); a board post with photos (full screen, double-tap zoom, list picture, edit, delete); Posts on My page and on a friend's page; New shared plan, Invite, Invited taken back, delete; the recipe clock with the timer bar and Undo; Copy this recipe; leftovers by hand and from a meal marked Made. Dark mode for the recipe, timers, share sheet, plan and leftovers. Test posts, plan, meal and leftovers deleted again.
- **Found and fixed there:** with photos added, the keyboard covered Post on "Share what you made" (`SheetScaffold` has a `footer` that stays in view). In the full run: a crash on leaving someone's page (L-395).
- **Tried between the phone and the emulator, 2026-12-30 17:00** (both on `ba3e67b`; the owner: "you are welcome to do round 2 testing right now"): plan invites both ways (the 1 on Shared, Library and the bell, Answer, Join, No, asking again after a No), and a post with a camera photo seen on the phone. On the emulator: Freezer to Fridge in Leftovers, the clock hiding with the keyboard. No errors in either log. My test plan, post and leftover are deleted. The owner's "Test Plan 1" stays, with the emulator's account in it (it joined by their invite).
- **Not tried on a device:** pinching with two fingers, the phone's own camera. From round 1: "+" on Shopping without a period, Send my code's share sheet, Make a new code, Add a version from a photo, a real camera on a real page.
- **The phone has round 2 since 2026-12-30 10:29:22** (the owner: "install"): code of `ba3e67b`, **v26**, SHA-1 `ad89f095…4f11`, the same on the phone, `firstInstallTime` kept. Not opened there by Claude. No v25 build can go back on. The emulator has the same code (x86_64).
- **Server: all four new migrations are applied** (with the owner's yes): 20261230300000, 400000, 500000, 600000. All 490 checks passed on the live server.
- **To ask the owner some time:** Home's "+" lies over a post's Comment button at some scroll positions; the Timer button next to Add to plan, now that the clock is there (D-385); recipe photos losing their place too (L-370); eaten leftovers in the day's calories (D-350).
- **Next steps:** the owner's try, by the scenes in the sections below.

## Status as of 2026-12-30, 17:20 (session "Help bubble placeholder text": three help cards gone; D-425)
- **Where:** branch **`phase-1aj-no-help-cards`**, worktree **`B:\Personal\Meal-Plan_nohelp`**, from `main` at `1837131`. No schema or server change. **Not on the emulator or the phone.** The combining session merges it (D-330).
- **What:** "Nothing planned yet" on Plan and Plan → Shared, and the empty day's card on Plan → Month, are removed.
- **Tests:** plan, plan_week, shared_plans, calendar and app_smoke pass (65); `lib/features/plan` and `lib/features/calendar` analyze clean. **Full run still to do**, in the combined build.
- **Conflict to expect:** `phase-1ah-clear-names` reworded `_Intro` and `_SharedIntro` in `plan_screen.dart`: take the deletion. It changes the same test files too.
- **On the emulator:** a new shopping period with no meals: the first day is at the top, no card. Plan → Month, an empty day: its heading, Weight, then the meals. Light and dark.
- **Merge message:**
  ```
  Merge phase-1aj-no-help-cards: no "Nothing planned yet" cards

  The help cards on an empty plan, an empty shared plan and an empty day
  in Month are gone; the "+" on each meal is enough. No schema change.
  D-425.
  ```

## Status as of 2026-12-29, late (session "Recipe timer button": the recipe page's clock button, menu names, copying a recipe as a version; D-385 to D-387)
- **Where:** branch **`phase-1ag-recipe-menu`**, worktree **`B:\Personal\Meal-Plan_timercorner`**, from `main` at `3905417`. No schema or server change. **Not on the emulator or the phone.** The combining session merges it (D-330).
- **What:** a clock button at the bottom right of an open recipe (D-385); ⋮ says Share, Make a post, Visibility (D-386); Add a version → Copy this recipe (D-387).
- **Tests:** in the combined build's full run (1411 passed, 2026-12-30).
- **Conflicts to expect:** `phase-1af-no-cook-mode` takes Cook mode out of `recipe_screen.dart`, `router.dart` and `timers_test.dart` (keep the corner clock test, drop the cook mode one). `phase-2c-photo-recipes` adds a line to the Add a version sheet (`versions_parts.dart`), which is a scrolling `SheetScaffold` now: its line goes in the list with `contentPadding: EdgeInsets.zero`.
- **On the emulator:** open a recipe with a photo and scroll down: the clock stays at the bottom right, clear of the 3-button bar. Start 1 min from it: the button moves up above the timer bar, and Undo isn't covered. Tap "Add a note": the clock hides while the keyboard is up. ⋮ → Add a version → Copy this recipe: change an ingredient, Save → B opens with the photo, and A is as it was. The new names in ⋮, light and dark.
- **Next steps:** the full test run (the combining session gives the turn), then its merge. Ask the owner whether the old Timer button next to Add to plan should go.
- **Merge message:**
  ```
  Merge phase-1ag-recipe-menu: a clock button on recipes, copy as a version

  A clock button at the bottom right of an open recipe starts a timer.
  The recipe menu says Share, Make a post and Visibility. Add a version
  can copy the recipe to change it. No schema change. D-385 to D-387.
  ```

## Status as of 2026-12-29, late (session "Image attachments in board posts": photos in board posts; server NOT applied; waiting for the combined build; D-370)
- **The owner:** "i want ability to include pictures in posts on boards". What and why: D-370. **Phone schema unchanged: v25.**
- **Where:** branch **`phase-5f-board-photos`**, worktree **`B:\Personal\Meal-Plan_boardphotos`**. It contains `phase-5f-board-search` (`3d1c5ba`) and `phase-5e-post-photos` (`ebdd8e8`): **merge it after those two.** Home's photo row and swiping moved from `share_made_sheet.dart` and `feed_parts.dart` into `lib/features/library/post_photos.dart`.
- **Server: not applied.** `supabase/migrations/20261230500000_board_photos.sql`, **after** `20261230300000_post_photos.sql` (it replaces `private.can_see_photo` starting from that one). Both together tried on the real server and rolled back (L-312) with every file in `supabase/checks/`: 447 passed (boards 122, feed 92, explore 59, friends 64, photos 7, pantries 29, plans 36, usernames 38). The build on the phone keeps working with it: it shows no photos, and editing a post from it leaves them. **A build with this needs the migration first:** without it, posting on Boards fails.
- **Tests:** in the combined build's full run (1411 passed, 2026-12-30).
- **Seen only as pictures from a widget test** (light and dark). **Not on the emulator or the phone;** pinching and the real camera and gallery haven't been tried.
- **To look at on the emulator:** Boards → + Post → a title, three photos at once, × one, Post; swipe, tap one, pinch and double tap, close with × and with back; the list's small photo; the second account sees them; Edit → take one off, add one from the camera, Save; delete the post, Undo. Home's "Share what you made" row as before.
- **Next steps:** the combined build (D-330), the owner's OK for the server, `main`, the phone. The owner's try (scene): Boards → + Post "Is this done?" in Questions, take a photo of dinner, Post, tap it. **Ask the owner** whether recipe photos should lose their place too (L-370).
- **Merge message:**
  ```
  Merge phase-5f-board-photos: photos in board posts

  A board post can have up to four photos: swipe through them, tap one to
  see it whole, and the list shows the first. Photos in posts, on Home
  too, no longer say where they were taken. Needs the server's
  20261230500000_board_photos.sql; still schema v25. D-370, L-370.
  ```

## Status as of 2026-12-29, late (session "Recipes from photos": 2c built; not on a device; D-355)
- **The owner:** "do recipes from a photo". Built as D-355: Library → "+" → From a photo, and Add a version → From a photo.
- **Where:** branch **`phase-2c-photo-recipes`**, worktree **`B:\Personal\Meal-Plan_photo`**, from `main` at `99d591c`. **No schema or server change, no new package.** Numbers: D-355, L-355, L-356.
- **Code:** `lib/importers/recipe_page_text.dart` (reading order), `photo_recipe_parser.dart`, `lib/features/import/photo_recipe_screen.dart`; small changes in `text_recipe_parser.dart` (`RecipeSection`, `recipeSectionOf`, `photo:`), `router.dart`, `library_screen.dart` (the "+" sheet), `versions_parts.dart`, `import_screen.dart`, `receipt_providers.dart`.
- **Tests:** all **1317** pass at `19fa106`, with `main` at `3905417` in it (`python tool/run_tests.py`); 19 are new (14 for the reader, 5 for the screens). Analyze (in pieces, L-310) and format clean. No mutation check.
- **Read so far:** five drawn layouts, through Windows' text recognition. **Not through ML Kit, and no real cookbook page.** Not seen on a device.
- **Next steps:**
  1. The combining session (D-330) merges it. `library_screen.dart` also changes on `phase-5g-friends-menu`.
  2. On the emulator: put the test pages in its gallery (`B:\Personal\Meal-Plan_photo\scratch\pages\*.jpg`; `python tool/recipe_photos/draw_pages.py` after `mkdir -p scratch/pages` draws them again), then "+" → From a photo → the gallery. What should come out is in `test/importers/photo_recipe_parser_test.dart`, "whole pages". ragu1 and ragu2 are two pages of one recipe.
  3. Pull what ML Kit read (`/sdcard/Android/data/com.personal.meal_planner/files/recipes/`), put it next to the fixtures as `<name>_mlkit.json`, and fix the rules on it.
  4. The owner's try: a page from a cookbook of theirs, and a screenshot of a recipe. If one comes out wrong, that file (with their OK) is what to fix it on.
- **Merge message:**
  ```
  Merge phase-2c-photo-recipes: recipes from a photo

  "+" -> From a photo scans a cookbook page, a card or a screenshot (up to
  5 pages), reads it on the phone and fills in the editor to check. Takes
  columns apart and joins wrapped lines. Also under Add a version. No
  schema change. D-355.
  ```

## Status as of 2026-12-29, night (session "Remove cook mode option": cook mode is gone, D-380; waits for the combined build)
- **The owner:** "can we get rid of/hide cook mode option. not a fan". Branch **`phase-1af-no-cook-mode`**, worktree **`B:\Personal\Meal-Plan_nocook`**, from `main` at `3905417`. No schema or server change.
- **Tests:** analyze clean; `recipe_cooking_test.dart` (was `cook_mode_test.dart`), `timers_test.dart` and `editor_test.dart` pass (22). **Full run still to do**, by turns. Not on a device.
- **On the emulator:** a recipe's ⋮ has Edit, then Send, no Cook mode. Start a timer from a step: the snack sits above the timer bar.
- **Conflicts:** `phase-1ag-recipe-menu` (the timer button) changes `recipe_screen.dart` and `timers_test.dart` next to what's removed here: keep its corner-clock test, drop the "cook mode" one.
- **Merge message:**
  ```
  Merge phase-1af-no-cook-mode: cook mode is removed

  The recipe page is the only page to cook from (D-380). It still keeps
  the screen on and has the step timers.
  ```

## Status as of 2026-12-29, late (session "Shopping plus button": "+" works without a shopping period; D-390, L-390)
- **The owner:** "hitting the plus button in shopping does nothing right now".
- **Branch `phase-1ad-add-without-period`**, worktree `B:\Personal\Meal-Plan_additem`, from `main` at `3b180b7`. No schema or server change. Not on a device (D-330), not merged. The 48 tests in the three shopping files pass; **the full suite has not run on it**.
- **Likely conflict:** `shopping_providers.dart` with `phase-3a-leftovers`.
- **Look at on the emulator:** no period from today on: Shopping → "+" → "paper towels" → it's on "Your list"; tick it; Undo. Then make a period: it takes over what isn't ticked.
- **Merge message:**
  ```
  Merge phase-1ad-add-without-period: "+" on the shopping list always works

  Without a shopping period "+" was switched off without looking it. It now
  starts "Your list", which also shows what was never bought from the last
  period. The next period takes over. D-390, L-390.
  ```

## Status as of 2026-12-29, 23:55 (session "Recipe unbookmark from friends view": a second tap on a bookmark takes the recipe back; D-400)
- **Branch `phase-5j-unsave`,** worktree `B:\Personal\Meal-Plan_unsave`, from `main` at `53c46cc`. No schema or server change. For the combined build (D-330).
- **Tests:** `social_test`, `boards_test`, `explore_test`, `feed_test`, `shared_plans_test` and `recipe_repository_test` pass; analyze and format clean. **Full run still to do** (by turns).
- **When merging:** `unsaveOther` in `social_parts.dart` is called by `_OtherTile` (tile counts changes the lines around it), `_SaveButton` in `feed_parts.dart` (post photos), the recipe page and `PostRecipeCard` in `board_parts.dart` (board photos). None of these buttons may go back to `saved ? null`.
- **On the emulator:** Library → Friends → a person → tap a recipe's bookmark, tap it again: "Removed from your recipes", and it's gone from Mine; Undo brings it back. The same on Home's Saved, on the recipe's page and on a board post with a recipe. A recipe of your own with the same name stays.
- **Merge message:**
  ```
  Merge phase-5j-unsave: a second tap on a bookmark takes the recipe back

  A filled bookmark on someone else's recipe removes the copy you saved,
  with Undo. A recipe of your own that only has the same name is never
  removed. Board posts' bookmarks fill in too. D-400.
  ```

## Status as of 2026-12-29, late (session "Plus button recipe tab behavior": "+" is each Library tab's own, Mine is My recipes; D-365)
- **Where:** branch **`phase-5i-home-plus`**, worktree **`B:\Personal\Meal-Plan_plus`**, from `main` at `3b180b7`. No schema or server change. For the combined build (D-330); not on a device.
- **What:** Library → My recipes (was Mine): "+" adds a recipe. Home: "+" starts a post (`HomeFab`, `home_view.dart`); none while signed out. Explore and Friends: none.
- **Tests:** the seven files it touches or that tap "+" pass (`feed`, `social`, `explore`, `boards`, `editor`, `import`, `versions`: 94), analyze on `lib/app` and `lib/features/library` and format clean. **The full run hasn't passed yet.** The first (2026-12-30, `b79b09b`): 814 passed and 1 failed, `shared_pantry_test.dart` still tapping 'Mine' (fixed since); part 1 collided at its start (L-365), so 35 files never ran, among them `plan`, `shopping` and `migration`. It needs a new turn from the combining session. No mutation check was done.
- **When merging:** the Library's 'Mine' became 'My recipes' in the tab itself, Home's note about being seen, and the tests that tap it: `boards_test.dart` (1), `explore_test.dart` (3), `feed_test.dart` (1), `social_test.dart` (2), `shared_pantry_test.dart` (1). A test another branch adds needs `libraryTab(tester, 'My recipes')` too. **Stays 'Mine':** the Plan tab's Mine | Shared (`plan_screen.dart`, `shared_plans_test.dart`), a made-up board name (`board_repository_test.dart`), and `LibraryTab.mine` in code.
- **Look at on the emulator:** the four tab names side by side, light and dark; Home, scroll down, "+" → pick a recipe → the post sheet (close it unsent); My recipes, "+" → the add-a-recipe sheet; the button changing when you go from Home to My recipes.
- **Still open:** Home's "+" can lie over a post's Save button, as before.
- **Merge message:**
  ```
  Merge phase-5i-home-plus: "+" is each Library tab's own

  On Home "+" starts a post; adding a recipe is on My recipes only, the
  new name of the tab Mine. D-365.
  ```

## Status as of 2026-12-29, night (session "Leftovers list": 3a's list built, schema v26; for the combined emulator test; D-350)
- **The owner:** "do leftovers list". They haven't seen or tried it.
- **Where:** branch **`phase-3a-leftovers`** (pushed), worktree **`B:\Personal\Meal-Plan_leftovers`**, from `main` at `3b180b7`. **Schema v26** (two new tables, starts empty). **No server change.**
- **What:** Shopping → **Leftovers**, a third tab. Marking a meal Made puts the servings nobody ate there; "Ate 1", swipes, a sheet and "+". A made meal's sheet has "Servings left over". All of it, and why: D-350.
- **Code:** `lib/domain/leftovers/`, `lib/features/leftovers/`, `LeftoverRepository` (its `mealChanged` is called by `PlanRepository` in the same transaction as the change), `PlanRepository.eatLeftover`/`undoEat`. The pantry's section and swipe backgrounds moved to `lib/features/pantry/stored_parts.dart` so both tabs share them.
- **Changed on the way:** `PlanRepository._shareServings` leaves a meal that's Made alone (deleting a planned leftovers lunch no longer lowers the servings of a dinner already cooked).
- **Tests:** the 28 new ones (4 domain, 18 repository, 1 migration, 5 widget) and the plan, pantry, period and shared-plan files passed, except one plan test that was then changed with the made meal's sheet (not run again yet). **No full run yet: waiting for its turn (D-330).** Seen as pictures from a widget test, light and dark; not on a device.
- **What to look at on the emulator:**
  1. The upgrade v25 → v26 on the emulator's real data; Plan and Pantry as before.
  2. Plan → ⋮ on tonight's dinner → Made → "Servings left over", + once → Shopping → Leftovers shows it with its date.
  3. "Ate 1", Undo; swipe right, Undo; swipe left, Undo. The swipe must not fight with switching tabs.
  4. Its sheet: Freezer, then back to Fridge (a new date).
  5. A plan with leftovers: the dish says "Planned for tomorrow's lunch"; mark that lunch Made and the servings go.
  6. "+" with the keyboard up; light and dark.
- **Next steps:** the combining session merges it (D-330). Then the owner's try (scene): cook the chili, tap Made, open Shopping → Leftovers; tomorrow tap "Ate 1". Ask then: should food eaten from the list that wasn't planned count in the day's calories? After that, the rest of 3a (PLAN.md).
- **Merge message:**
  ```
  Merge phase-3a-leftovers: the leftovers list

  Shopping -> Leftovers lists cooked dishes nobody has eaten yet, with how
  long they keep. Marking a meal Made fills it; "Ate 1", a swipe or a
  planned leftovers meal empties it. Schema v26, no server change. D-350.
  ```

## Status as of 2026-12-29, late (session "Single shared emulator for testing sessions": one combined emulator test instead of one per session, D-330)
- **The owner** agreed to D-330. This session is the combining one. The sessions below were messaged: no emulator, say when ready to merge.
- **Waiting for** (nothing merged yet; all from `main` at `99d591c` or just before it):

| Branch | Worktree | Changes the schema or server? |
|---|---|---|
| `phase-5e-tile-counts` (`71bcde2`, D-307) | `_counts` | no |
| `phase-5f-board-search` (`3d1c5ba`, D-323) | `_boardsearch` | no |
| `phase-5g-friends-menu` | `_friendsmenu` | none so far |
| `phase-2c-photo-recipes` | `_photo` | none so far |
| `phase-5e-post-photos` | `_postphotos` | server: `20261230300000_post_photos.sql` |
| `phase-5h-plan-invites` | `_invites` | server: `20261230400000_plan_invites.sql` |
| `phase-3a-leftovers` | `_leftovers` | schema v26 |
| `phase-5f-board-photos` (D-370 to D-374), after board search and post photos | `_boardphotos` | server: `20261230500000_board_photos.sql`, after the two above |
| `phase-5i-home-plus` (D-365 to D-369) | `_plus` | no |
| `phase-5e-person-posts` (D-395 to D-399) | `_personposts` | server: `20261230600000_person_posts.sql`, last |
| `phase-5j-unsave` (D-400 to D-404) | `_unsave` | no |
| `phase-1ae-food-tabs` (D-375 to D-379) | `_foodtabs` | none so far |
| `phase-1af-no-cook-mode` (D-380 to D-384) | `_nocook` | none so far |
| `phase-1ag-recipe-menu` (D-385 to D-389) | `_timercorner` | none so far |
| `phase-1ad-add-without-period` (D-390 to D-394; it started with D-365, taken) | `_additem` | none so far |

- **The combined branch is `combined-2026-12-29`,** worktree `B:\Personal\Meal-Plan_combined`, pushed. **Merged there so far: board search** (`1c2a5eb`; all 1307 passed on its own branch; `fa2336c`) **and recipes from photos** (`14f64ce`; all 1317 passed on its own branch).
- **Where the others are:** **Friends menu** is finished at `00dd9ff` (D-340), full run still to do. **Home plus** is coded, full run still to do. **Tile counts** passed all 1300 at `71bcde2`, then went on hold: the owner asked for the numbers on their own recipes too, so it needs another full run.
- **Friends menu, on the emulator:** Friends with a friend shows only people, ⋮ at the top right. In it: Send my code opens Android's share sheet (the text says "Library → Friends → ⋮ → Type a code"); Type a code opens the box with the keyboard; Make a new code asks first (Cancel is enough); My page opens and back returns to Friends. The ⋮ on Mine still has the sample recipes; Home and Explore have none.
- **Post photos** is finished at `ebdd8e8` (D-360), full run still to do. Its migration was read by the combining session: it copies `posts.photo` into `posts.photos`, then drops the old column; the app on `main` uses only the RPCs, which still take and give `photo`. That build hasn't been run against it. **Apply it before any build with this branch goes on a device,** or posting fails.
- **Post photos, on the emulator:** Library → Home → "What did you make?": pick 3 from the gallery at once (never tried for real), add one with the camera, x one out, Post. Swipe through them on Home; the second account sees them all. Posts with one photo and with none look as before. Delete the post.
- **Recipes from photos** is built at `19fa106` (D-355, L-355, L-356), full run still to do, second in line.
- **Recipes from photos, on the emulator:** Library → + → From a photo: back out of the scanner (nothing should happen), then pick a test page from the gallery: "Reading the recipe…", then the editor filled in with a notice. A recipe → ⋮ → Add a version: five rows, the sheet scrolls, and From a photo makes version B. Test pages in `B:\Personal\Meal-Plan_photo\scratch\pages\`, with what should come out (exact texts: `test/importers/photo_recipe_parser_test.dart`, "whole pages"):
  - `cookbook.jpg`: Smoky Chickpea Stew, serves 4, prep 15, cook 40, 11 ingredients, 4 steps.
  - `magazine.jpg`: Lemon Ricotta Pancakes, 12 servings, total 25, 10 ingredients, 4 steps, a tip in Notes.
  - `card.jpg`: Grandma's Banana Bread, 8 ingredients, 2 steps.
  - `screenshot.jpg`: One-Pan Garlic Butter Chicken Thighs, serves 4, prep 10, cook 30, 7 ingredients, 4 steps.
  - `ragu1.jpg` + `ragu2.jpg`, two pages of one scan: Weeknight Beef Ragù, serves 6, 11 ingredients (the last 2 under Topping), 5 steps.
  - Never read with ML Kit yet, only with Windows' text recognition, so expect differences. Pull `/sdcard/Android/data/com.personal.meal_planner/files/recipes/*.json` and tell the session "Recipes from photos" where they are; it fixes the rules on them.
- **Plan invites** is finished at `c2e63a7` (D-345), full run still to do. **Its SQL has never been run, not even rolled back:** try it with `supabase/checks/plan_invites_rls.sql` and roll back (L-312) before it's applied; that session is asking the owner about the trial. It renames `private.activity_of` to `social_activity_of` and wraps it: any later migration that changes `activity_of` has to know. Likely conflicts: `test/fake_sync_server.dart`, `social.dart`, `activity_screen.dart`.
- **Plan invites, on the emulator** (two accounts that are friends, both on this build): a shared plan → Invite → Invite next to the name. The other account: Plan → Shared shows a number and a card with No and Join; the bell has a line that leads there. Also No, tapping Invited to take one back, Shared → Month with an invite waiting, and Send a code.
- **Home plus** is finished at `38859df`, **at the end of the line for a second full run:** the first (at `b79b09b`) had one failure, `shared_pantry_test.dart` still tapping 'Mine' (fixed), and one of its three parts hung at the start, so 35 files never ran (`PathExistsException`, L-365 on its branch: look at `scratch/tests/part*.txt` a minute into a run); what to look at is in PROGRESS on its branch.
- **Tile counts** is finished at `16a4ac9` (own recipes on Mine too, "Only me" with a lock), full run still to do on that commit. **When merging:** the line `if (tab == LibraryTab.mine) askMySocialAgain(ref);` in `library_screen.dart`'s TabBar must survive home plus's rename, and `explore_test.dart` taps the tab as 'Mine'.
- **Tile counts, on the emulator:** eye, heart and bubble with a number, also at 0, under every tile on Explore, someone's page, For you, Home's sideways rows and Mine, light and dark; the lock on a private one; Mine's search box. The other account opens and likes a recipe, tap Mine again: the numbers go up.
- **No cook mode** is finished at `07676bc` (D-380), full run still to do. **When merging with recipe menu** (`phase-1ag-recipe-menu`): keep that branch's corner-clock test, drop the "cook mode: a step's time starts a timer" test; `_cook` in `recipe_screen.dart` and `Paths.cook` with its route in `router.dart` go, and there's no Cook mode in the ⋮ menu.
- **No cook mode, on the emulator:** a recipe's ⋮ goes Edit, then Send, with no Cook mode. Start a timer from a step: the "Started…" message sits above the timer bar.
- **Add without a period** (`phase-1ad-add-without-period`) is finished at `d10d6ed` (now D-390, L-390), full run still to do. **When merging:** `ShoppingTrip.chosen` / `isChosen` became `ShoppingTrip.own` / `isOwn`; a new use of the old names in another branch breaks without a git conflict, so search for them after each merge. Likely conflict: `shopping_providers.dart` with leftovers.
- **Add without a period, on the emulator** (no period from today on, no chosen recipes, no shared plan list): Shopping → "+" → "paper towels" → it's on "Your list". Undo brings back "No shopping period yet". Add two, tick one: it stays, struck through. Make a period: the unticked one moves to its list.
- **Food tabs** (`phase-1ae-food-tabs`) is finished at `c994e76` (D-375), full run still to do. **When merging:** `Paths.ownFoods` and `Paths.boughtFoods` are now `Paths.foods`; a branch that still uses them, or a test that taps 'My foods' in More, has to go through 'Foods'.
- **Food tabs, on the emulator:** More → Foods opens on My foods; tap Restaurant & store and back; "+" and the menu belong to the tab shown; swipe a food away and Undo in both tabs; back goes to More; Foods opens again on the last tab used.
- **Written, short tests held until board search's full run is over:** person posts (D-395, has post photos `ebdd8e8` merged in; needs `posts_test`, `social_test`, `feed_test`, analyze) and recipe menu (D-385 to D-387; needs `timers_test`, `versions_test`, analyze). Neither is pushed as finished. **When merging recipe menu with recipes from photos:** both make the Add a version sheet in `versions_parts.dart` scroll; recipe menu's row goes in the list with `contentPadding: EdgeInsets.zero`.
- **Leftovers** is pushed at `2c29e5e` (D-350, L-350, schema v26, no server change), **not ready:** 105 of 106 tests in its files passed, the failure led to a fix not run yet; it needs analyze and the full run. Likely conflicts: `shopping_providers.dart` (the `ShoppingTab` enum), `home_shell.dart` (the "+" switch, with home plus). What to look at is in PROGRESS on its branch.
- **Board photos** is written, short tests and full run still to do. It contains post photos (`ebdd8e8`) and board search (`3d1c5ba`). Its session reports that both photo migrations together passed all 8 check files on the server, rolled back (447 checks).
- **Unsave** (`phase-5j-unsave`) is finished at `7a4c6a0` (D-400), full run still to do: tapping a filled bookmark removes the saved copy, with Undo. **When merging:** none of the bookmark buttons may go back to `saved ? null`: `_OtherTile` in `social_parts.dart` (tile counts), `_SaveButton` in `feed_parts.dart` (post photos), `PostRecipeCard` in `board_parts.dart` (board photos), "In your recipes" in `recipe_screen.dart`.
- **Unsave, on the emulator:** Library → Friends → a person → bookmark a recipe, tap again → "Removed from your recipes", Undo brings it back. The same on Home's Saved, the recipe's page and a board post's recipe. A recipe of your own with the same name must stay.
- **The Medium Phone emulator was closed** at about midnight with the owner's OK, to free memory; start it again for the combined test. The Reminders app and its data on it must stay (no uninstall, no `pm clear`).
- **Full test runs go by turns** given out by this session (the PC had 0.9 GB of memory free at 23:22): board search, recipes from photos, home plus, friends menu, post photos, plan invites, tile counts, no cook mode, add without a period, food tabs, leftovers, board photos, recipe menu, person posts, unsave, home plus again. Board search's passed (333 s); recipes from photos' too (283 s). **Since 23:56 the sessions pass the turn on themselves** in this order from home plus on, and message the combining session with the result; a failure goes to the end of the line.
- **Likely conflicts:** `library_screen.dart` (friends menu, recipes from photos, tile counts, home plus, which renames the Library's Mine to "My recipes"), `recipe_screen.dart` and `router.dart` (food tabs, no cook mode, recipe menu) and `feed_parts.dart` (tile counts, post photos).
- **Next steps:** when 3 to 5 are ready, make a combined branch from `main` in a worktree of its own, merge them one at a time, run the whole suite, then the server migrations in date order (the owner's OK first), one x86_64 split build on the emulator, fixes, `main`, and the phone with the owner's OK.

## Status as of 2026-12-29, late (session "Board search": search for boards; not merged, not on a device; D-323)
- **The owner:** Boards needs a search, as there will be many boards and the tabs on top won't do.
- **What:** a search box in the title's place that finds boards and posts, six chips at most with "N more", a search box in All boards, and the same list for a new post's board. Why and how: D-323.
- **Where:** branch **`phase-5f-board-search`** (pushed), worktree **`B:\Personal\Meal-Plan_boardsearch`**, from `main` at `99d591c`. **Still v25, no server change.**
- **Tests:** all **1307** pass at `3d1c5ba` (9 new; `python tool/run_tests.py`, 333 s). Analyze clean on the changed folders, format clean. No mutation check was done.
- **Seen only as pictures from a widget test** (light and dark, 11 boards). **Not on the emulator or the phone.**
- **Next steps:**
  1. The session "Single shared emulator for testing sessions" merges this branch into the combined branch and tests that on the emulator (D-330). Don't merge it into `main` or install it on its own.
     **To look at there:** the search box in light and dark, also with the keyboard up; a board found by it; All boards → search a name that isn't there → Make; + Post → Board; with more than six boards, "N more" and the picked chip coming into sight (remove the test boards after).
  2. The owner's try, once the combined build is on the phone (scene): Boards → tap the search box, type "gen" → General. The list icon → type "air fryer" → Make “air fryer”. + Post → Board → pick another.
- **Merge message:**
  ```
  Merge phase-5f-board-search: find a board

  Boards has a search box in its title's place that finds boards and
  posts. At most six boards have a chip: those opened last, then the
  busiest. All boards has a search box, and a new post's board is picked
  from the same list. No server or schema change. D-323.
  ```

## Status as of 2026-12-29, 23:25 (session "Recipe tile engagement counts": views, likes and comments on every recipe tile, your own too; on its branch, waiting for the combined build; D-307)
- **The owner:** "when looking at other peoples recipes, it should show number of views, likes, and comments under tile". The numbers were there but left out at 0; now always all three, on a line of their own. Then: the same on Mine, and Mine's search box a little lower.
- **Where:** branch **`phase-5e-tile-counts`** (pushed), worktree `B:\Personal\Meal-Plan_counts`, from `main` at `99d591c`. Code: `RecipeTileCounts`, `SocialCounts` (`social_parts.dart`), `viewCountsProvider`; `_SmallTile` in `feed_parts.dart` uses it. Mine: `MyTileCounts`, `mySocialProvider`, `SocialRepository.mySocial`, `RecipeCard.visibility`, and in `library_screen.dart` `_RecipeGrid`, `_RecipeTile`, `_SearchField` and `onTap`. **No schema or server change.**
- **Checked:** all **1300** tests pass on `71bcde2` (`python tool/run_tests.py`); analyze (the folders touched, and `lib/app`, `lib/data`) and format clean; five breaks on purpose, all caught. Seen as test pictures with real fonts: Explore in light mode. **Not on the emulator or the phone, and no APK:** the build was stopped for D-330.
- **Next steps:**
  1. The combining session merges it (D-330). On the emulator: Library -> Explore, someone's page and Home's sideways rows, light and dark: eye, heart and bubble with numbers under each tile; open a recipe never opened before, go back: its views went up by one. Mine: the same line, "Only me" on a private one; have the other account open and like one, tap Mine again: the numbers went up.
  2. The owner's try, with the combined build on the phone.
- **Merge message:**
  ```
  Merge phase-5e-tile-counts: views, likes and comments on every tile

  Every tile of someone's recipe shows all three numbers, also at 0, on a
  line of its own. Opening a recipe counts on its tile at once. Mine has
  them too, and its search box is as far down as Explore's. D-307.
  ```

## Status as of 2026-12-29, night (session "Combined foods menu under More": built, waiting for its full test run and the combined build; D-375)
- **What:** More → Foods, one row with the tabs My foods | Restaurant & store, in place of two rows. No schema or server change.
- **Where:** branch **`phase-1ae-food-tabs`**, worktree **`B:\Personal\Meal-Plan_foodtabs`**, from `main` at `c777dd2`.
- **Tests:** bought food, label scan, own ingredients, plan week and sides pass (43). Analyze is clean on the folders changed, and format. **No full run yet:** the combining session gives the turn (D-330).
- **Seen only as pictures from a widget test** (light; dark with text at 1.5, where "Restaurant & store" is cut off at the end; at normal size it fits). Not on a device.
- **On the emulator:** More → Foods opens on My foods; tap Restaurant & store and back; + and ⋮ belong to the tab shown; swipe a food away and Undo in both; back goes to More; Foods opens again on the last tab.
- **Next steps:** the full run, the combined build, then the owner's try (scene): More → Foods → Restaurant & store → search "whopper".
- **Merge message:**
  ```
  Merge phase-1ae-food-tabs: one Foods page in More

  More -> Foods has the tabs My foods and Restaurant & store, in place
  of two rows. No schema change. D-375.
  ```

## Status as of 2026-12-29, late (session "Multiple photos in posts": several photos in an "I made this" post; server NOT applied; waiting for the combined build; D-360)
- **What:** the owner wants several photos in a post. Library -> Home -> "What did you make?" takes up to ten; the post swipes through them. Details: D-360 and `docs/PLAN_5e.md`. Board posts have no photos here: `phase-5f-board-photos` adds them, on top of this branch.
- **Where:** branch **`phase-5e-post-photos`** (pushed), worktree `B:\Personal\Meal-Plan_postphotos`, from `main` at `99d591c`. **Phone schema unchanged: v25.**
- **Server: not applied.** `supabase/migrations/20261230300000_post_photos.sql`. Tried on the real server and rolled back (L-312): 92 checks, and existing posts keep their photo. The combining session applies it, with the owner's OK (D-330), **before** `20261230400000_plan_invites.sql`, `20261230500000_board_photos.sql` and any phone build with this. The build on the phone now (v25) keeps posting and showing one photo with it; from a post with several it shows the first, and clearing away such a post from that build would leave its other photos in the bucket.
- **Tests:** the post and feed tests pass (3 new), analyze (in pieces, L-310) and format clean. **The full suite hasn't run on this branch** (one run at a time on this PC).
- **Seen only as pictures from a widget test** (light and dark). Not on the emulator or the phone; the real gallery picking several hasn't been tried.
- **To look at on the emulator:** pick 3 from the gallery at once, take one more with the camera, × one out, Post; swipe through it on Home; the second account sees all of them; a post with one photo and one with none look as before; delete the post.
- **Next steps:** the full suite and the emulator in the combined build (D-330), the owner's OK for the server, then `main` and the phone. The owner's try (scene): cook something, Made -> Share what you made -> three photos -> Post.
- **Merge message:**
  ```
  Merge phase-5e-post-photos: several photos in an "I made this" post

  Pick up to ten photos at once, take any out again, and swipe through
  them in the post. Needs the server's 20261230300000_post_photos.sql;
  still schema v25. D-360.
  ```

## Status as of 2026-12-29, late night (session "Shared plan invites from friends list": 5h built; server NOT applied, its SQL never run yet; D-345)
- **What:** Invite on a shared plan opens your friends list; the friend answers on Plan → Shared (No, Join), with a number on that tab and a line in the bell. All of it: D-345.
- **Where:** branch **`phase-5h-plan-invites`** (pushed), worktree **`B:\Personal\Meal-Plan_invites`**, from `main` at `99d591c`. **No schema change** (v25). Not merged: the combining session does that (D-330).
- **Server: not applied, and the SQL has not been run at all,** not even as a rolled-back trial (L-312): the CLI wants the owner's word for a writable query. `supabase/migrations/20261230400000_plan_invites.sql` and its check `supabase/checks/plan_invites_rls.sql`. It wraps `private.activity_of` (renames the one there to `social_activity_of`). It goes in after `20261230300000_post_photos.sql`. **Without it** Invite's sheet says something went wrong (Send a code still works), and no invites show.
- **Code:** `invitePeople` and `_InviteSheet` (`shared_sheets.dart`), `PlanInvitesAbove` (`shared_view.dart`), `planInvitesProvider`, `askPlanInvitesAgain` (`shared_providers.dart`), `SharedPlanRepository.invite` and the rest, `PlanInvite` and `ActivityKind.invite` (`social.dart`). `app.dart` listens to `sharedPlanRepositoryProvider` (L-320).
- **Tests:** 6 in `test/data/plan_invites_test.dart`, 9 in `test/features/plan_invites_test.dart`; with the shared plan, social, explore and account tests, all pass. Analyze (the folders touched) and format clean. **The full suite has not been run** (turns, D-330). No mutation check.
- **Seen only as pictures from a widget test** (light and dark: bell, card, joined, sheet). Not on the emulator or the phone.
- **Next steps:**
  1. The owner's OK for the server: the trial with the check (L-312), then `db push` in date order, every file in `supabase/checks/`, `db advisors`.
  2. The full suite, then the combined build (D-330).
  3. On the emulator with two accounts that are friends: phone → a shared plan → Invite → Invite next to the name; emulator → Plan → Shared: the number, the card, Join; the bell's line; then No, and Invited tapped to take one back. Both phones need this build. Remove the test plan after.
  4. Ask the owner whether shared pantries should have the same.
- **Merge message:**
  ```
  Merge phase-5h-plan-invites: invite friends to a shared plan

  Invite lists your friends, with Send a code under them. The friend
  answers on Plan -> Shared (No, Join): a number on the tab, a card, and
  a line in the bell. Needs 20261230400000_plan_invites.sql on the
  server. No schema change. D-345.
  ```

## Status as of 2026-12-29, 21:00 (session "Phone install and Supabase update": the server is up to date and `main` is on the phone; waiting for the owner's try)
- **The owner:** "install phone and update supabase". Both done. **This replaces every "server NOT applied" and "not on the phone" in the sections below** for usernames, Friends as a list, 1ac, 5e and 5f.
- **Server: all three applied** (`db push --remote`): `20261230000000_explore.sql`, `20261230100000_feed.sql`, `20261230200000_boards.sql`. Every file in `supabase/checks/` as it is: 415 passed (boards 95, explore 59, feed 87, friends 64, photos 7, pantries 29, plans 36, usernames 38), no made-up rows left. `db advisors`: only the app's own functions and the known password note.
- **`app_admins`** holds the owner's profile: the phone's account (the first one made, 8 recipes), not the emulator's.
- **On the phone since 21:00:27:** `main` at `8ca2753`, **v25**, arm64 split (2001), SHA-1 `6091d4c0…3d68` (the same on the phone), `firstInstallTime` kept. **Not opened there by Claude**, so v24 to v25 on the phone's own data hasn't been watched. No v24 build can go back on once it has been opened.
- **On the emulator:** the same code, x86_64 split, SHA-1 `0c62769a…cff1`. v24 to v25 on its real data was fine; Plan with 1ac, Home, Explore, Mine, Friends with usernames, Boards, Shopping and Pantry all load from the real server, light mode, no errors in logcat (the expired sign-in line at the start is L-298's).
- **Not tried on any device:** writing anything: a post with a photo, comments, likes, the bell, a board post, replies, votes, taking a post down, making a board. Dark mode for the new screens.
- **Next steps:**
  1. The owner's try: the scenes in the sections below (Boards step 5, 5e step 4, usernames step 2, people list step 2, 1ac step 2). Fix on a new branch from `main`.
  2. If they want it, Claude does the two-account tries first (phone + emulator; ask before driving the phone, remove the test data after).
  3. Then ask what's next: 5f part B (bell, photos, polls, "This helped") or something else in PLAN.md.

## Status as of 2026-12-29, night (session "Next steps": everything is merged into `main`; the server's three migrations wait for the owner's OK)
- **The owner:** "make sure everything is merged to main first". Merged and pushed: `phase-5d-people-list` (with `phase-5d-usernames`), `phase-5e-feed` (with `phase-5e-explore`) and `phase-5f-boards`. **1298 tests** passed on exactly this code (`91af925`). Merged on the owner's word: they haven't tried 5d, 1ac, usernames, Friends as a list, 5e or 5f.
- **`main` is schema v25 and needs three server migrations that aren't applied:** `20261230000000_explore.sql`, `20261230100000_feed.sql`, `20261230200000_boards.sql`. **No build of `main` goes on the phone before they are:** Library -> Home and Boards would only show errors. The phone has v24 (5d, `3e10946`).
- **The owner was asked in this session** whether to apply all three; no answer yet when this was written. The boards and feed sessions leave `db push` to this one.
- **Older branches git calls unmerged** (`phase-1aa`, `1ab`, `1n`, `1p`, `1u`, `1w`, `1x`, `1y`) hold only old hand-off notes; their code is in `main`.
- **Next steps:**
  1. The owner's OK, then `db push --dry-run` (it must list just those three), then for real; every file in `supabase/checks/` as it is, and `db advisors`. Then the owner's profile in `app_admins` (the Boards section below, step 2).
  2. One x86_64 split build of `main` on the emulator with the second account: the tries in the Boards and 5e sections below. Message the other sessions first; remove the test data after.
  3. With the owner's OK, the arm64 split build on the phone (L-284). After v25 no v24 build can go back on.
  4. The owner's try: the scenes in the sections below.

## Status as of 2026-12-29, night (session "Boards": 5f part A built; server NOT applied; not on a device; D-320 to D-322)
- **What:** Boards in the bottom bar in Pantry's place (posts, nested replies, up and down votes, boards people make), and Pantry as a tab inside Shopping. All of it: `docs/PLAN_5f.md`.
- **Merged into `main`** (the section above). Branch **`phase-5f-boards`**, worktree **`B:\Personal\Meal-Plan_boards`**, from `phase-5d-people-list` at `466ab76`, with `main` at `dc4ef42` merged in (`bf7112c`). No schema change of its own: v25, from 5e.
- **Server: not applied.** `supabase/migrations/20261230200000_boards.sql`; tried on the real server **together with 5e's two**, with every file in `supabase/checks/`, and rolled back (L-312): 95 for boards, 415 in all. The owner has been asked (the section above). **Without it the Boards tab only shows an error**, and Pantry has already moved: no phone build with 5f before it's applied.
- **Tests:** all **1298** pass on the merged code at `91af925` (5e and all of `main` at `dc4ef42` in it; `python tool/run_tests.py`). The run before it had one failure, a 5e test that failed half the time on `main` too (L-332, fixed here). Analyze (in pieces, L-310) and format clean. 14 rules broken on purpose, all caught.
- **Seen only as pictures from a widget test** (real fonts, light and dark): Shopping's tabs, the list, one board, its menu, a post, deep replies, the reply sheet, writing, All boards. **Not on the emulator or the phone.** Links have only been opened in a test.
- **Next to 5e:** both had `/post/:id` and a `PostScreen`; Boards uses `/board-post/:id` and `BoardPostScreen` (L-331). The two migrations define none of the same functions.
- **Next steps:**
  1. The owner's OK for the server, then `db push --dry-run`, then for real (5e's two migrations have earlier dates: apply them first or together), then every file in `supabase/checks/` and `db advisors`.
  2. Put the owner's profile in `app_admins`, by one command, not in the repo: then they can take down any post.
  3. The emulator with the second account, light and dark (x86_64 split build; message the other sessions first). Remove the test posts after.
  4. With the owner's OK, the phone (arm64 split, L-284).
  5. The owner's try (scene): Shopping → Pantry → swipe the milk away. Boards → + Post "Why is my rice always mushy?" in Questions. Answer from the emulator, vote on the answer, reply to it. Make a board "Air fryer", post in it from the emulator, and take that post down.
  6. Then part B: bell, photos, polls, "This helped".
- **Merge message:**
  ```
  Merge phase-5f-boards: Boards, and Pantry inside Shopping

  Boards is a tab of its own: posts from every board or one, sorted by
  Active, New or Top, with search, nested replies, up and down votes, an
  attached recipe, links and @names. People make their own boards.
  Shopping has the tabs List and Pantry. Online only, no schema change.
  D-320 to D-322.
  ```

## Status as of 2026-12-29, night (session "Home tab and Explore feed design": 5e built, both parts; server NOT applied; waiting for the owner's OK; D-310 to D-313)
- **What:** Library is Home | Explore | Mine | Friends. Home is a feed, Explore searches everyone's recipes, plus comments, views, friends' names on likes, a bell and "I made this" posts. All of it: `docs/PLAN_5e.md`.
- **Where:** worktree **`B:\Personal\Meal-Plan_feed`**. **`phase-5e-explore`** (part A, v24) and on top of it **`phase-5e-feed`** (part B, **schema v25**), both pushed. They contain `phase-5d-people-list` at `466ab76` (Friends as a list, usernames, 5d, 1ac). `phase-5e-feed` is the one to build.
- **Server: neither migration is applied.** `20261230000000_explore.sql`, then `20261230100000_feed.sql`. Tried on the real server and rolled back, both together with each check: explore 59, feed 87, friends 64, usernames 38, plans 36, pantries 29, photos 7. A read-only look afterwards: nothing stayed. **A build of 5e needs them:** without them Home says something went wrong.
- **Tests:** 1224 on part A, **1248** on part B (`python tool/run_tests.py`). Analyze (in pieces) and format clean. Eight rules broken on purpose, all caught.
- **Seen only as pictures from a widget test** (light and dark; no recipe photos in them). **Not on the emulator or the phone; no photo has gone up from a real phone.**
- **Next steps:**
  1. The owner's OK, then `supabase db push --dry-run`, then for real; then every file in `supabase/checks/` as it is (no trial wrapper) and `db advisors`.
  2. The emulator with the second account (x86_64 split build; message the other sessions first): a post with a photo, like, comment, the bell, Undo, Explore's filters; light and dark. Remove the test data after.
  3. With the owner's OK, the phone (arm64 split, L-284). **After v25 no v24 build can go back on**, so builds of other branches must contain this one.
  4. The owner's try (scene): Sam comments on your chili → the number on Library → the bell → answer; cook the chili → Made → Share what you made.
  5. ✅ Merged into `main` (the first section).
- **Other sessions:** Boards (5f, D-320 on, L-330 on) also changes `private.can_see_photo` and `activity_of`, `home_shell.dart` and `router.dart`; it knows ours.
- **Small thing to ask about:** Home's "+" (add a recipe) can lie over a post's Save button.
- **Merge message:**
  ```
  Merge phase-5e-feed: Home is a feed, and Explore

  Library is Home | Explore | Mine | Friends. Home shows friends' new
  recipes and "I made this" posts, recipes for you, people you may know
  and what's popular. Explore searches, filters and sorts everyone's
  recipes. Comments, views, friends' names on likes, and a bell with a
  number. Private notes are "My notes". Schema v25. D-310 to D-313.
  ```

## Status as of 2026-12-29, evening (session "Recipes friends view redesign": Friends is a list of people; the one build with everything; waiting for the owner's OK to install; D-306)
- **The owner**, after opening 5d on the phone: Friends should be a search bar with the list of people under it; a tap opens their recipes (if not private), to sift through like your own.
- **Where:** branch **`phase-5d-people-list`** (pushed), worktree **`B:\Personal\Meal-Plan_people`**. It contains `phase-5d-usernames` and `main` at `47023e7` (5d, 1ac). **Schema v24, no server change.**
- **Code:** `friends_view.dart` (the panel is gone, its parts are the tab), `person_screen.dart` (search, chips, `_AlwaysOnScreen`), `filter_parts.dart` (the filter controls Mine and people's pages share), `lib/domain/sharing/browse_filter.dart`. Gone: `friendRecipesProvider`, `SocialRepository.fromFriends` (the server's `browse_recipes(p_friends)` stays, unused).
- **Tests:** **1198** pass on the merged code (`python tool/run_tests.py`, L-314), analyze and format clean. No mutation check was done.
- **Seen only as pictures from a widget test** (light and dark: nobody yet, the people, searching, a person's page, the Cuisine sheet, filtered, scrolled). **Not on the emulator or the phone.**
- **The phone build:** ready, in the worktree: `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (2026-12-29 18:38, code of `d7e08c3`, only docs after it; SHA-1 `dbb0a554…9ea`, versionCode 2001, the phone's signer `fc952658…77de`). **Not installed:** the phone wasn't plugged in, and the owner hasn't been asked yet when this was written.
- **Next steps:**
  1. The owner's OK, the phone plugged in, then `adb -s R5GL40DL5CR install -r` of that file (L-284). It brings D-306, usernames and 1ac at once.
  2. The owner's try (scene): Library → Friends → tap Ben → type an ingredient, tap Time; then More → Account → Username; Plan → List for 1ac.
  3. When they say it works: merge **this** branch into `main` (usernames come with it) and push. Use both merge messages, this one and the next section's. Tell the 5e session.
- **Merge message:**
  ```
  Merge phase-5d-people-list: Friends is a list of people

  Library -> Friends has a search box and the people under it, in place of
  a side panel and a mixed grid of recipes. Someone's page has the search
  and filters Mine has, with Liked in place of Favorites. D-306.
  tool/run_tests.py runs the full suite split by file (L-314).
  Still schema v24.
  ```

## Status as of 2026-12-29, evening (session "Username uniqueness": usernames built, server applied; not on the phone; D-305)
- **Where:** branch **`phase-5d-usernames`** (pushed), worktree **`B:\Personal\Meal-Plan_usernames`**. It contains `main` at `47023e7` (5d and 1ac). **Still schema v24**: nothing about usernames is in the phone's database.
- **The owner:** "add usernames, but do not stop the other sessions work". So: its own worktree, and neither the emulator nor the phone was touched.
- **Code:** `Person.username` / `matches`, `typedUsername`, `usernameProblem` (`lib/domain/sharing/social.dart`); `SocialRepository.setUsername`; `_under` (`friends_view.dart`), `_Header` (`person_screen.dart`), `_UsernameTile` and `_UsernameSheet` (`account_screen.dart`).
- **Server: applied** with the owner's OK (it was part of the proposal they said yes to): `supabase/migrations/20261229230000_usernames.sql`. Only additions, so the build on the phone keeps working. Checks, all rolled back: the new `usernames_rls.sql` 38, `friends_rls.sql` 64 (a person's keys now include `username`), photos 7, plans 36, pantries 29. Both accounts have a username, none is the fallback "cook"; no made-up rows left. `db advisors`: `set_username` is the one new line, meant to be callable.
- **Tests:** a full run passed with all of this branch's code (`943cd56`) on `phase-5d-people-list` at `ad0075a`: **1192**, no failures. That was without 1ac, and with that branch's own `friends_view.dart`, `person_screen.dart` and `social_test.dart`. On this branch with `main` merged in: the friends, username, plan and day-totals tests (82) pass; **no full run of its own** (two hit their time limit next to other sessions' runs, L-288). Format is clean; analyze too, in pieces (`lib/features` as a whole crashed twice as in L-310, its folders in two groups are clean). No mutation check was done. **The code with everything in it still needs its full run on `phase-5d-people-list`, before `main` or the phone.**
- **Screens seen only as pictures from a widget test** (light mode: search, a private person's page, Account, the sheet with a taken name). Not on a device, and never changed through the app on the real server.
- **Another session** redesigns Library → Friends on top of this: branch `phase-5d-people-list`, worktree `B:\Personal\Meal-Plan_people`, from `943cd56`. Usernames stay; where they're shown moves. Leave `friends_view.dart`, `person_screen.dart` and `social_test.dart` to it.
- **Next steps:**
  0. **One phone build with everything:** `phase-5d-people-list` has this branch's code; it takes this branch in again (for `main` with 1ac, and these docs), runs the full suite, and is the one to install.
  1. Ask the owner, then build from there (`flutter build apk --release --split-per-abi --target-platform android-arm64`) and install (`install -r`, L-284). It replaces the 5d build, with everything that one has, and brings 1ac.
  2. The owner's try (scene): More → Account → Username; then Library → Friends, search "@" and the start of the other account's username.
  3. When they say it works, merge into `main` and push.
- **Merge message:**
  ```
  Merge phase-5d-usernames: unique usernames

  Everyone has a unique username made from their name (@samlee, @samlee2),
  shown in search, requests, the friends list and people's pages. Search
  finds names and usernames. More -> Account changes yours. Server only,
  still schema v24. D-305.
  ```

## Status as of 2026-12-29, evening (session "List plan view nutrition information": 1ac, a day's numbers in columns; D-304; merged with 5d, neither confirmed by the owner yet)
- **Merged into `main` with 5d** (`phase-5d-friends`, then this branch) and pushed, 2026-12-29. The owner, asked how Friends looks: "merge both. will confirm better working later". **So the owner's tries below and in 5d's section are still open**: ask how both work, and fix on a new branch from `main`.
- **Where:** branch **`phase-1ac-day-totals-look`** (pushed), worktree `B:\Personal\Meal-Plan_totals`, from `phase-5d-friends` at `907740f`, **not from `main`**: the phone has 5d (v24). No schema change.
- **Built (D-304):** `lib/features/plan/day_totals.dart` (`DayTotalsRow`, `dayNumbers`, the sheet `showDayTotals`), in `_DaySection` in place of the wrapped line. `dayTotalsText` stays as what TalkBack reads.
- **Checked:** **1177 tests** (6 new) pass; analyze (in pieces, L-310) and format clean. Rendered with real fonts at 384×832 dp, light and dark, and the sheet; at font size 2× nothing overflows. **Not seen on the emulator or the phone** (another session had the emulator; the phone wasn't plugged in).
- **Next steps:**
  1. The owner's OK (asked 2026-12-29), then the phone, once plugged in. The build is ready in the worktree (18:17, code of `d2c724f`, SHA-1 `64ac1fb9…8e5f56`, the phone's signer): `adb -s R5GL40DL5CR install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (v24, as the phone has).
  2. The owner's try: Plan → List; tap a day's numbers. Then offer the same look for the result screen after Generate (`dayTargetText`).
  3. ✅ Merged (above). **`phase-5d-usernames` and `phase-5d-people-list` don't have this:** they take `main` in before a phone build, or it drops this change. `docs/DECISIONS.md`, PROGRESS and CLAUDE.md conflict: keep both sides.
- **Merge message:**
  ```
  Merge phase-1ac-day-totals-look: a day's nutrition in columns (1ac)

  Plan > List shows each day's calories, protein, fat, carbs and cost side
  by side with thin target bars, instead of a wrapped sentence. A tap
  shows the targets and the food not counted. No schema change. D-304.
  ```

## Status as of 2026-12-29 (session "Friends and recipe browsing": 5d built, server applied, tried on two devices; waiting for the owner's try; D-301 to D-303)
- **Where:** branch **`phase-5d-friends`** (pushed), in the main folder, from `main` at `4426576`. **Schema v24.** What it does and how: `docs/PLAN_5d.md`.
- **Code:** `lib/features/library/` (`home_view.dart`, `friends_view.dart`, `person_screen.dart`, `who_can_see.dart`, `social_parts.dart`, `social_providers.dart`), `lib/domain/sharing/social.dart` and `recommend.dart`, `lib/data/repositories/social_repository.dart`, `lib/data/photos/remote_photos.dart`, `SyncService._dropUnusedPhotos`.
- **Server: applied** to the owner's Supabase with their OK: `supabase/migrations/20261229200000_friends.sql`. Checks, all rolled back: `friends_rls.sql` 64, `photos_rls.sql` 7 (rewritten: a photo needs a recipe you may see), `shared_plans_rls.sql` 36, `shared_pantries_rls.sql` 29. No made-up rows left. `db advisors`: only the app's own functions and the known password note.
- **Tests:** **1171** pass, analyze and format clean. 12 mutations: 11 caught (3 only after new tests; one of those showed that no test covered a hidden recipe's photo leaving the server). The 12th, the heart filling before the server answers, can't be told apart with a fake server that answers at once.
- **Emulator (12:15 to 12:21, real server, the owner's second account):** v23 to v24 on real data; its 29 recipes went up for everyone; Home's empty state and card; Friends, the panel, searching people, a person's page, My page; Only me (the server's row emptied) and back to Everyone; the Account switch; dark mode. No errors in logcat. Shut down since.
- **Tried by Claude with two accounts, phone + emulator, real server (17:07 to 17:11, the owner's OK), on the 13:36 build:** v23 to v24 on the phone's real data (8 recipes, the plan there); its 8 recipes went up for everyone; Ben's recipes on Home; finding Ben by name (no email), Add, the request with its badge, Accept, both sides see each other's recipes with photos; opening one, liking and taking it back, saving (Only me, not on the server) and deleting the copy; live updates reconnected after an expired sign-in. **The two accounts are friends now**, left so; no likes or copies left. Home's information card on the phone was left for the owner.
- **Found and fixed after it (D-303, L-309), seen only in tests:** new requests showed only after pulling down; the Accept tick was dark on dark; "Search" opened the panel without the keyboard; "Pick sides" and "Save to my recipes" (after saving) on someone else's recipe.
- **Not tried on a device:** adding by code, Send my code's share sheet, Friends / Only me seen from the other side.
- **The emulator has v24 now** (x86_64 split, SHA-1 `4825ff09…4760`): no older build can go on it.
- **On the phone since 2026-12-29 13:36:17** (the owner: "yes install"; `install -r` over `1af6fd8`, `firstInstallTime` kept): `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (SHA-1 `d7b422dc…0db5`, the same on the phone), v24. Opened at 17:07, so no v23 build (`main` until the merge) can go back on.
- **On the phone since 2026-12-29 17:31:04: the build with the fixes** (the owner: "yes install it"; code of `3e10946`, `firstInstallTime` kept): the same path, SHA-1 `ae7eca87…b43a`. It starts without errors; the fixes themselves weren't looked at there. The emulator still has the build without them (the new one: x86_64 `fd3e3c33…e173`).
- **Next steps:**
  1. ✅ Installed, with the fixes (above).
  2. The owner's try: Library → Home, Friends → the panel → Send my code; hold recipes under Mine → the eye. The emulator can be the friend.
  3. ✅ Merged into `main` (the section above), before the owner confirmed it works: they'll say later.
  4. Then ask what's next: 5d-2 (friends see your week) or something else in PLAN.md.
- **Another session** builds unique usernames on `phase-5d-usernames` (worktree `B:\Personal\Meal-Plan_usernames`, from this branch); it takes D-305 and L-312 on.
- **For real friends:** each one's Gmail must be a Google test user first (D-276).
- **Merge message:**
  ```
  Merge phase-5d-friends: friends and looking through recipes (5d)

  The Library has Home (other people's recipes, sorted by your taste, with
  search), Mine, and Friends with a side panel: friend codes, requests,
  searching people. Recipes can be liked and saved. Each recipe is for
  Everyone, Friends or Only me, and an account can be private. Browsing is
  online only, through server functions. Schema v24. D-301 to D-303.
  ```

## Status as of 2026-12-29 (session "Shared pantries", part 3: tried on two devices; live updates fixed, L-298)
- **On the phone since 2026-12-29 10:56:35:** `combined-5c3-1d2` at `1af6fd8` (only docs after it), v23, SHA-1 `f6b24bc2…7375`, `firstInstallTime` kept. The emulator has the same code (x86_64). **1129 tests** pass, analyze clean.
- **Tried by Claude at the owner's request, phone + emulator (their second account), real server, all passed:** make "Test flat", join with the code, "You and Ben", food added and used up both ways (about 3 s), "added by Ben", Invite's share sheet, leaving (the food stays), Stop sharing; two of the owner's recipes through the cart with no shopping period, ticking, Send some items up to the share sheet (nothing was sent). Test data removed; the owner's own "Test Plan 1" left alone.
- **Found and fixed:** live updates were dead after opening the app with an expired sign-in, for shared plans too (L-298). Checked on the emulator with a sign-in 98 s past its end: the error, then connected 2 s later; away: disconnected, no retries; back: connected. On the phone the final build is installed, but its live connection wasn't checked there (the phone was locked).
- **Not tried on a device:** two phones offline at once; "Add to shopping list" on a recipe's page; a shared plan with its own pantry.
- **Merged into `main`** with the owner's OK ("merge"): `65cbb1b`, pushed; the same code as the tested branch. The three `phase-*` branches are in it too. `main` is checked out in `b:\Personal\Meal-Plan_Repo`; run `flutter pub get` there first if it complains.
- **Next:** ask the owner what's next (PLAN.md; 5d follows 5c).

## Status as of 2026-12-29 (session "Shared pantries", part 2: one build with 5c-3, 1d2 and D-284; see part 3)
- **The owner** wants one install with everything ("are all merged so when i install it installs all?"), and said "go" to: combine, build, check on the emulator, then install on the phone once it's plugged in.
- **Branch `combined-5c3-1d2`** (pushed), worktree `B:\Personal\Meal-Plan_pantry`: `phase-5c-shared-pantries` (`6011e40`) with `phase-1d2-shop-recipes` (`658671f`, which has `phase-5c-send-items`) merged in (`96346cc`). It contains `main` (`7eec10c`). **Schema v23.** This replaces the three branches' own install and merge steps below.
- **Two bugs from the merge, fixed with a test** (L-297): the recipe page's Shopping list sheet counted every pantry; the pantry picker was named after the chosen recipes' list.
- **1122 tests** pass, analyze and format clean.
- **Emulator (2026-12-29 09:32, over 1d2's v23 build):** the omelette chosen with the cart; 6 to buy with My pantry, 8 with an empty shared pantry; the ⋮ menu with both new entries; picking an item to send (not sent); Stop sharing. No errors in logcat. Test picks and pantry removed (one more soft-deleted pantry on the server). It's shut down.
- **On the phone since 2026-12-29 09:43:25** (the owner: "plugged in, install it"; `install -r` over `3fab54e`, SHA-1 matches the build, `firstInstallTime` kept), **schema v23**: `B:\Personal\Meal-Plan_pantry\build\app\outputs\flutter-apk\app-arm64-v8a-release.apk` (2026-12-29 09:31, SHA-1 `3646d72e…e29c`, code of `96346cc`). Never install a build without v23 there now (`main` is v21 until the merge).
- **Next steps:**
  1. ✅ Installed (above).
  2. The owner's try: Library → hold a recipe → the cart; Shopping → ⋮ → Send some items; Pantry → ⋮ → New shared pantry, then a second person joins with the code (the emulator, signed in to the owner's second account, can be that person). **Never tried on real devices:** two people in one pantry, Invite's share sheet.
  3. When they say it works, merge `combined-5c3-1d2` into `main` and push. Then the three `phase-*` branches are merged too.
- **Merge message:**
  ```
  Merge combined-5c3-1d2: shared pantries, shopping for recipes, sending items

  - Shared pantries (5c-3, D-290, D-291): the Pantry tab switches between
    My pantry and the ones you share; your meals and each shared plan pick
    the pantry their shopping list checks.
  - Shop for chosen recipes without planning them (1d2, D-300).
  - Send some of the shopping list's items as text (D-284).
  Schema v23. 1122 tests.
  ```

## Status as of 2026-12-28, night (session "Shared pantries": 5c-3 built, waiting for the owner's try; D-290, D-291)
- **Where:** branch **`phase-5c-shared-pantries`** (pushed), worktree **`B:\Personal\Meal-Plan_pantry`**, from `main` at `7eec10c`. **Schema v22.** Plan and build order: `docs/PLAN_5c3.md`, all steps done except the owner's try.
- **Code:** `lib/features/pantry/shared_pantry.dart` (title switch, strip, sheets, `pickPantryFor`), `pantry_providers.dart` (`shownPantryProvider`), `lib/domain/pantry/pantry_choice.dart`, `shared_pantry_repository.dart`, `PantryRepository.move/pick/takeFor`, `sync_service.dart`.
- **Server: applied** to the owner's Supabase with their OK: `supabase/migrations/20261228220000_shared_pantries.sql`. `supabase/checks/shared_pantries_rls.sql`: "all 29 checks passed" (rolled back); the plans check still passes its 36. `db advisors`: only the app's own functions, and the known password note. The builds from `main` don't use the new tables and aren't affected.
- **Tests: 1093** pass, analyze and format clean. 8 mutations of the screens: 6 caught at first, 2 more after new tests (L-296).
- **Emulator, real server, the owner's second account:** v21 → v22 on real data; New shared pantry with its 8 items; the switch; an item's sheet; "Pantry it checks" (chickpeas in the shared pantry: 5 to buy with it, 6 with My pantry); dark mode; Stop sharing. Left behind: one soft-deleted "Test pantry" on the server, and Chickpeas in the emulator's pantry.
- **Not checked on a device:** everything with two people (join, live updates, leaving), and Invite's share sheet. Only the tests with two fake phones cover those.
- **The emulator has v23 since then** (1d2's build). A build without step 23 can't go on it.
- **The phone is unchanged** (v21, `3fab54e`). Its build of this branch is ready: `B:\Personal\Meal-Plan_pantry\build\app\outputs\flutter-apk\app-arm64-v8a-release.apk` (SHA-1 `ce12301c…6867`; code of this branch, only a test and docs after it). **Once v22 is on the phone, no v21 build (`main`, `phase-5c-send-items`) can go on it**; a 1d2 build (v23) can. If 1d2's build goes on first, this branch needs step 23 merged in before it can be installed.
- **Next steps:**
  1. Ask the owner, then install on the phone (`install -r`, L-284).
  2. The owner's try: Pantry → ⋮ → New shared pantry "Apartment"; then a second person joins with the code. (The emulator can be that person after a build with v23.)
  3. Merge into `main` once they say it works. `phase-5c-send-items` conflicts with this branch in one place, `shopping_screen.dart`'s ⋮ menu: keep both entries. 1d2 is built on this branch's schema commit `9675a57`, not on its screens.
- **Merge message:**
  ```
  Merge phase-5c-shared-pantries: shared pantries (5c-3)

  A pantry can be shared with the people you live with: the Pantry tab's
  title switches between it and My pantry, and everyone in it sees and
  changes the same food. Your own meals and each shared plan pick the
  pantry their shopping list checks. Schema v22. D-290, D-291.
  ```

## Status as of 2026-12-28, night (session "Shop for chosen recipes": 1d2 built, D-300; seen on the emulator, not on the phone)
- **Branch `phase-1d2-shop-recipes`** (pushed), in the worktree `B:\Personal\Meal-Plan_shop`. It contains `main` (`7eec10c`), the shared pantries' schema commit `9675a57` (v22, nothing in the app uses it) and `phase-5c-send-items` (D-284). **Schema v23** (`chosen_recipes`).
- **Built (D-300):**
  - `ChosenRecipes` (`tables.dart`), `lib/data/repositories/chosen_recipe_repository.dart` (`choose`, `undoChoose`, `setServings`, `remove`, `restore`, `setBought`, `clearBought`), `ShoppingRepository.tick`.
  - `ShoppingSource.chosenId`, `ShoppingLine.only`, `ShoppingTrip.chosen`; `shoppingRowsProvider` mixes them in; `ShoppingRow.whole` / `line` (all of it / what's still missing).
  - `lib/features/shopping/chosen_recipes.dart`: the chips, a chosen recipe's sheet, the recipe page's "Shopping list" sheet, `shopForRecipes`. The Library's cart button, the recipe page's button.
- **Checked:** analyze clean, **1097 tests** pass (26 new with D-284's 3), 6 of 6 mutations caught (one only after a test was added).
- **Checked on the emulator 2026-12-28, 20:05-20:12:** `install -r` of the x86_64 split (SHA-1 `55516493…2f3a`) over the pantry session's v22 build: v22 → v23 on real data, nothing lost, `firstInstallTime` kept. Seen working, light and dark: the Library's cart and its "Added 2 recipes" message, the chips, garlic added up from a planned and a chosen recipe, an item's sheet, the servings sheet, the recipe page's "Shopping list" sheet ("On your shopping list" once it's there), ticking Butter crossing out only the omelette, × and Undo (what was bought stays bought). No app errors in logcat. **Only in widget tests, not seen on a device:** a list of its own with no period, a chip with a long title, tapping "Add to shopping list" on the recipe page.
- **The emulator now has v23** (its test picks are removed, light mode): a build installed there needs this branch's step 23.
- **Next steps:**
  1. The owner's OK, then the phone: `flutter build apk --release --split-per-abi --target-platform android-arm64` and `adb -s R5GL40DL5CR install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`. It has D-284 too, so both can be tried at once. **After that, never install a build without v23.**
  2. The owner's try (scene): Library → hold Chili, tap Pancakes → the cart → Shopping shows both. Tick everything Chili needs: it's crossed out and stays until its ×.
  3. When they say it works: merge with the message below.
- **Merge message** (merge `phase-5c-send-items` first, once the owner has tried it; `main` then also gets v22's tables):
  ```
  Merge phase-1d2-shop-recipes: shop for recipes without planning them (1d2)

  Library: select recipes, tap the cart. They join the list Shopping opens
  on, amounts added up; with no period they get a list of their own. A
  recipe's page has "Shopping list" with "Add to shopping list". Each
  chosen recipe stays, struck through once bought, until its x is tapped,
  and keeps what was bought for it itself (D-300).
  Schema v23: chosen_recipes (v22: shared pantries, not used yet).
  1097 tests.
  ```
- **Doc numbers:** D-300, L-305 used here. "Shared pantries" has D-290 on and L-295 on. Next free: D-301, L-306.

## Status as of 2026-12-28, night (session "Shopping list texting": send some list items, D-284; waiting for the owner's try)
- **Branch `phase-5c-send-items`** (pushed), from `main` at `7eec10c`, in `b:\Personal\Meal-Plan_Repo`. Code `866b258`. No schema change (v21).
- **Built:** Shopping → ⋮ → Send some items (D-284): `shoppingPickProvider`, `ShoppingRows.picked` / `sendText`, `ShoppingRow.sendLine` (`shopping_providers.dart`); `_pickBar`, `_sendPicked` (`shopping_screen.dart`); back and the "+" (`home_shell.dart`).
- **Checked:** analyze clean, **1071 tests** (3 new), 3 of 3 mutations caught. On the emulator: picked two items, Send opened the share sheet with just those two, back returned to the list with nothing ticked. No message was actually sent. **Not on the phone** (it wasn't plugged in).
- **Next steps:**
  1. Phone plugged in: `adb -s R5GL40DL5CR install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (built 19:22, SHA-1 `dc99a8dc…`, signer `fc952658…`). It has all of `main`, so it replaces the merged build that was waiting (below).
  2. The owner's try: Shopping → ⋮ → Send some items, tap a few, Send, pick Messages.
  3. When they say it works, merge with the message below.
- **Merge message:**
  ```
  Merge phase-5c-send-items: send some of the shopping list as text

  Shopping > menu > Send some items: tap what someone should get, then
  Send opens the share sheet with just those, in store order (D-284).
  The share button still sends the whole list. Nothing is ticked off.
  1071 tests; no schema change.
  ```
- **Other sessions running:** "Shared pantries" (5c-3; worktree `B:\Personal\Meal-Plan_pantry`, `phase-5c-shared-pantries`, D-290 on, L-295 on) and "Shopping list for chosen recipes" (1d2; worktree `B:\Personal\Meal-Plan_shop`, `phase-1d2-shop-recipes`, D-300 on, L-305 on). **Both claimed schema v22**; told to settle it between them. Both touch the Shopping files.

## Status as of 2026-12-28, evening (session "Phone and emulator install testing", part 2: 5c-1 tried by two people and merged; D-283)
- **Both findings of part 1 (below) are fixed** (`3fab54e`): D-283 (claimed dishes on Shopping without a period), and the plan bar shows the dates on a second line. **1068 tests** (5 new) pass; 3 of 3 mutations caught. Then a wording fix ("For tomorrow").
- **Installed** `3fab54e` on the phone (18:56:58) and the emulator. The emulator is signed in with the owner's second Google account (a test user).
- **Checked on the emulator, real server:** a new "Test plan" (Mon 28 Dec - Sun 3 Jan), BEST Hummus for Tue 29's dinner, claimed: Shopping lists its 6 items under "Test plan", and no period was made.
- **The two-person try passed** (phone = the owner's account, emulator = their second one, Claude over adb with the owner's OK): join with the code; the other person's dish, recipe page and photo arrive; the other device updates by itself in 1-2 s; tapping someone off drops the servings; "I'll make it" on someone else's dish moves its food from their Shopping to yours; Make owner; Leave (a copy stays on the leaver's Mine); rejoin; Delete and its Undo on both devices. No errors in either logcat.
- **D-283's hand-over tried on the emulator:** cheddar ticked on the shared plan's list, then New period Mon 28 - Sun 3: the dish is on the period's list, cheddar still ticked.
- All test plans are deleted (3 soft-deleted plans on the server, with their dishes, recipes and photos). The emulator keeps a hummus copy on Tue 29 and the period Mon 28 - Sun 3. It's shut down.
- **Not tried on a device:** Invite's share sheet, two phones offline at once.
- **Merged** into `main` with the owner's OK (`fefc5f1`, pushed). On the merged code: analyze clean, 1068 tests pass.
- **The phone still has `3fab54e`** (the same app but for the "For tomorrow" wording): it was unplugged when the merged build was ready. That build is `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (19:06, SHA-1 `bd59275a…5ea4`); the owner said yes to installing it. Any later build from `main` does as well.
- **Next:** install that when the phone is plugged in. Then ask the owner what's next: 5c-3 (shared pantries), "send selected list items", or 1d2 (schema v22). Asked at the end of this session, not answered yet.
- **Waiting on the owner:** plugging the phone in; that choice; turning Supabase's Email provider off (part 2 of "Accounts and sync setup"). Before a friend can use it: their Gmail as a test user (D-276), and the app sent to them (the arm64 split APK).

## Status as of 2026-12-28 (session "Phone and emulator install testing", part 1: 5c-1 on the phone, one-person try passed; everything open here is closed in part 2 above)
- **Installed** `phase-5c-shared-plans` (code as at `98d5e36`; only docs after it), split APKs:
  - Phone: `lastUpdateTime` 2026-12-28 17:44:35, code 2001, SHA-1 `13eb0823…082e` (matches the build), signer `fc952658…77de`, `firstInstallTime` 2026-12-15 00:26:57 kept. **Schema v21 now: never install a build without it.** The v20 -> v21 upgrade kept the owner's plan, and they're still signed in.
  - Emulator `emulator-5554`: code 4001, signed out, no Google account on it. Cold-booted and left running for a sign-in.
- **Tried on the phone, signed in, against the real server** (Claude over adb; each step also read on the server with `--read-only`): new shared plan "Test plan" (Mon 28 Dec - Sun 3 Jan), a dish from a recipe with a photo (dish, recipe and photo went up), claim, one guest (servings 1 -> 2), Shared -> List and Month, Mine -> Month (the shared dish is there), delete. No error in logcat. The test plan is soft-deleted; its dish, recipe and photo (47 kB) rows stay on the server.
- **Found:**
  1. **"You're making it · on your list" isn't true when no shopping period covers the day.** `ShoppingRepository.watchSources` only reads a period's days. The owner's last period ended Sun 27, so the claimed dish on Tue 29 was on no list (Shopping: "No shopping period yet"). The snack after "I'll make these" (`plan_screen.dart`) says the same. Asked the owner what should happen; not fixed.
  2. The plan bar cuts off a title whose dates cross a month: "Test plan · Mon 28 Dec – Sun 3 J…" (`planTitle`, `shared_view.dart`). Not fixed.
- **Not checked on a device:** a claimed dish inside a shopping period reaching the list, Invite's share sheet, Undo of a delete, and everything with two people (join, live updates, who's eating, leaving, the other person's recipe and photo).
- **Next steps:** the owner's answer on finding 1, then fix 1 and 2 with tests; the two-person try (a second Google account on the emulator, added as a test user first, D-276; the owner signs in themselves); then the merge (steps and message in the entry below).

## Status as of 2026-12-27 (session "Shared plans build": 5c-1 built on `phase-5c-shared-plans`; merged 2026-12-28, see above)
- **Branch `phase-5c-shared-plans`** from `main` at `cef77f2`, in `b:\Personal\Meal-Plan_Repo`. `docs/PLAN_5c1.md`'s build order; step 1 (docs) was done before.
- **Step 2, the server: done and applied** (`db push --remote`, L-283):
  - `supabase/migrations/20261227230000_shared_plans.sql`: `shared_plans`, `plan_members`, `planned_meals` (shared columns only, plus `claimed_by`, `guests`, `extra_servings`; no foreign keys on `recipe_id`, `variant_id`, `leftover_of_id`, so a phone can't get stuck pushing), `meal_eaters` (no row = eating), `recipes` (`data` jsonb = 5a's encoding). `server_updated_at` now from `clock_timestamp()`. Row-level security, the seven RPCs, Realtime on all six tables (profiles too). `profiles` lost the truncate/trigger rights Supabase's defaults had given `authenticated`.
  - `20261227233000_private_helpers.sql`: the helpers moved to schema `private` after `db advisors` (L-285); one read policy on `profiles`.
  - **RPCs** (all `security definer`; errors are a bare key in the message): `create_shared_plan(p_id, p_name, p_start_day, p_end_day)` → the plan row with `invite_code` (8 of `23456789ABCDEFGHJKLMNPQRSTUVWXYZ`); `join_shared_plan(p_code)` (ignores case, dashes, spaces; joining twice is fine; rejoining after leaving undeletes the member row) → the plan row; `leave_shared_plan(p_plan)` (clears your claims, soft-deletes your eater rows); `make_plan_owner(p_plan, p_profile)`; `update_shared_plan(p_plan, p_name, p_start_day, p_end_day)`; `delete_shared_plan` / `restore_shared_plan(p_plan)`. Keys: `no_profile`, `no_plan`, `not_member`, `not_owner`, `owner_cannot_leave`.
  - `db advisors`: only the seven RPCs (meant to be callable) and the old password note.
  - **Row-level security checked:** `supabase/checks/shared_plans_rls.sql` (A creates, B joins, C is a stranger, anon), run with `db query --remote --yes -f …`: "ROLLED BACK: all 36 checks passed". Afterwards the server still has only the owner's account and profile, and no plans.
- **For step 4 (sync), found while writing the server:**
  - Row-level security hides rows until you're in the plan, so cursors alone miss old rows: **after joining (or on seeing a new plan), pull that plan's members, dishes and eaters in full** (by `plan_id`, no cursor).
  - A recipe becomes readable only once a dish uses it, and a member's profile only once they share a plan, both with an old `server_updated_at`: **after applying dishes and members, fetch by id any recipe or profile the phone lacks.**
  - Creating a plan needs the server (it makes the code): offline, "Share" says so; nothing is queued.
- **Step 3, schema v21: done** (not on any device yet).
  - Tables (`tables.dart`): `SharedPlans` (`SharedPlanRow`), `PlanMembers`, `MealEaters` (unique dish + person), `SyncOutbox` (`row_table`, `row_id`, `version`, `queued_at`; a column named `table_name` broke the generated migration helpers, which made a getter `tableName` that clashes with drift's own), `SyncState` (`server_table`, `cursor`), `SyncApplying` (a row while applying). `planned_meals` gets `shared_plan_id` (FK), `claimed_by`, `guests`, `extra_servings`. `ownerId`/`profileId` have no foreign keys: other people's profiles arrive separately.
  - **Triggers in `lib/data/db/sync.drift`** (`include:` in `@DriftDatabase`): a shared dish's insert, a change to one of its shared columns (compared old vs new, so drift writing a whole row doesn't queue it), its recipe when it's yours (on insert and when the recipe or plan changes), `meal_eaters` insert and change, and your recipe's update while a live shared dish uses it. `ON CONFLICT … SET version = version + 1`. None fires while `sync_applying` has a row. **Never set a shared dish's `shared_plan_id` back to null** (the server's column is NOT NULL): soft-delete and copy instead.
  - Step 21 in `database.dart`: plain SQL; the triggers as a frozen copy (`_syncTriggersV21`).
  - Tests: `test/data/sync_trigger_checks.dart` (`checkSyncTriggers`, `outbox`), run on a new database (`sync_triggers_test.dart`) and after v20 → v21 (`migration_test.dart`). The v14 → v15 and v19 → v20 cases now read with plain SQL (L-125). **1025 tests**, analyze clean.
- **Step 4, the sync engine: done** (tests only; nothing has talked to the real server from the app yet).
  - `lib/data/sync/sync_backend.dart` (`SyncBackend`, `NoSyncBackend`, `SyncOffline`, `SyncRejected(key)`, `syncedTables` in foreign-key order), `supabase_sync_backend.dart` (PostgREST + one Realtime channel `sync` for all six tables; P0001 → the RPC's key, 42501 → `permission`, network/timeout/auth → offline).
  - `sync_service.dart` (`SyncService`): push the outbox in order recipes → dishes → eaters, batches of 100; a refused batch is retried row by row and refused rows are dropped; entries removed only at the version read. Pull per table from its cursor − 5 s, pages of 500, applied in one transaction with `sync_applying` set; pending rows skipped. Gaps filled: `_fetchNeeds` fetches missing plans, recipes and profiles by id (stand-ins: a profile with an empty name, asked for again each pull; a recipe titled "Recipe" owned by `unknownProfileId`); a new or restored plan is backfilled in full. A deleted plan (or your membership gone) soft-deletes its dishes **on this phone only**; a restore's backfill brings them back. Your own recipes and profile are never overwritten by a pull. Runs: at start, 0.5 s after an outbox change, on Realtime nudges, on resume (`app.dart`), and `syncNow()` (pull-down, later). Status: idle / sending / upToDate / offline / failed. `pullOnly()` is for tests.
  - `lib/domain/sharing/shared_servings.dart` (`sharedServings`) and `lib/data/sharing/shared_meals.dart` (`refreshSharedServings(db, planIds)`): people = members not tapped off + guests (≥ 1); servings = that + its leftovers' people + extra (≥ 1). Run after every pull that touches a plan.
  - 5a's code reused: `recipeToJson` / `recipeFromJson` (`recipe_file.dart`), `RecipeFiles.sentRecipe(id)` and `remoteDraft(sent)` (keeps ids; tags and sides matched by name), `RecipeRepository.applyRemote(draft, id:, ownerId:, deletedAt:)`. Photos aren't synced yet (step 7).
  - `lib/data/repositories/shared_plan_repository.dart` (first part): `create` (optionally bringing your dishes in those days, unclaimed), `join`, `leave` (copies the dishes you were eating: new ids, your portion, 1 person), `delete`/`restore`, `makeOwner`, `update`; RPC errors in words (`SharedPlanException`). `eaterId(meal, profile)` = UUIDv5.
  - Providers: `syncBackendProvider` (real one from `main()`, via `SupabaseAccountBackend.client`), `syncServiceProvider` (null unless signed in **and** the me profile's `userId` is that account, so it never syncs under the pre-link id), `sharedPlanRepositoryProvider` (null signed out), `syncStatusProvider`. `app.dart` keeps the service alive (`listenManual`).
  - Tests: `test/fake_sync_server.dart` (the migration's tables, row-level security and RPCs in memory; codes come out in order), `test/data/sync_service_test.dart` (10 two-phone tests), `sync_provider_test.dart`, `test/domain/shared_servings_test.dart`. **1039 tests.** Mutation spot-check: 3 of 3 caught (pending skip, backfill, tap-off).
  - Known limit: last write wins per **row**, so two phones changing different columns of one dish at once keep only the later phone's row (D-271's rule).
- **Step 5, `SharedPlanRepository` and the "mine" filters: done** (tests only).
  - `SharedPlanRepository` adds: `watchPlans()`, `watchPeople(planId)` (`PlanPerson`: you first, then by name; empty name until the server shows their profile), `watchOff(planId)` (dish → who's tapped off), `addDish(...)` (unclaimed, after the slot's other dishes), `setEating`, `setGuests` (≥ 0), `setExtraServings` (−99..99), `claim(ids)` / `unclaim(id)` (only your own claim), `justMe` / `undoJustMe` (dish leaves the plan, you keep a copy), `putOn` / `undoPutOn` (your dish moves onto a plan as a new row, unclaimed), `deleteDishes` / `restoreDishes` (for everyone, leftovers too). Servings are refreshed after each.
  - **Filters, all in `lib/data/sharing/shared_meals.dart`:** `meQuery`, `ownedByMeSql`, `myPlansQuery` (live plans you're a live member of), `eatenByMe` (own dishes, or shared on your plans and not tapped off), `onMyList` (own, or shared and claimed by you), `setEatingOf`.
  - Where they apply: `PlanRepository.watchDays`, `_liveIn` (planner inputs), food log, `ShoppingRepository.watchSources` (`onMyList`), `PantryRepository.takeFor` (a shared dish takes from your pantry only if you claimed it), `PeriodRepository` (period operations leave shared dishes alone), `markPastMealsMade` (not shared ones). Library, recipe count, side and drink choices, planner recipes and side-recipe matching use your own recipes only.
  - `PlanRepository` on a shared dish: delete on Mine = "not eating" (Undo = eating again); `setPortion` writes only the local portion; `moveMeal` keeps it (and its leftovers) inside the plan's days; `savePlan` keeps shared dishes. New `watchSharedDays(planId)`, `watchShared(from, to)` for step 6.
  - Tests: `test/sync_phone.dart` (`Phone`, `gameNight`, `sat9`, shared by both test files), `test/data/shared_plan_repository_test.dart` (7 two-phone tests). **1046 tests**, analyze clean. Mutation spot-check: 3 of 3 caught (claim by anyone, tap-off ignored, every recipe "mine").
- **Step 6, the screens: done** (widget tests only; not on any device yet). New folder `lib/features/plan/shared/`:
  - `shared_providers.dart`: `planTabProvider` (Mine | Shared, kept while the app runs), `sharedPlansProvider`, `pickedSharedPlanProvider` / `shownSharedPlanProvider` (picked, else the first not over, else the last), `sharedDaysProvider(plan)`, `sharedRangeProvider((from, to))`, `sharedPeopleProvider`, `sharedOffProvider`, `profileNamesProvider` (`AccountRepository.watchNames()`), `meIdProvider`.
  - `shared_format.dart` (unit-tested in `test/features/shared_format_test.dart`): `codeText` ("K7QM-4X2P"), `typedCode` (the code box), `planDates` (= `SharedPlanRepository.datesName`, now public), `planTitle`, `inviteText`, `peopleText`, `ownerText`, `syncText`, `claimText`, `sharedLine` ("Game night · for 5 · 2 days · Not claimed"), `firstName`, `initialOf`, `avatarColor` (an FNV hash of the profile id, so the same on every phone).
  - `shared_parts.dart` (`PersonAvatar`, `AvatarRow`), `shared_sheets.dart` (plan list, New shared plan / Share these days with "Bring my N meals", Change name and dates, Join with a code with Paste, `invitePeople` (share sheet; clipboard in tests), Leave, Delete with confirm and Undo, People with Make owner), `shared_meal_sheet.dart` (claim card, who's eating chips, guests, servings to cook (± changes `extra_servings`), how much you eat if you're eating, status, open / swap / move (only the plan's days: `pickMealTime(days:)`) / just me / Delete for everyone (Shared) or Not eating it (Mine)), `shared_view.dart` (`SharedStart` card: signed out → Continue with Google; no plans → New / Join; `SharedPlanBar`; `PeopleStrip` with owner and sync status; `SharedMonthView`, a dot per shared dish, the picked day's dishes).
  - `plan_screen.dart`: a 40 dp `TabBar` under the title on all four views (tap only, 150 ms fade via `AnimatedSwitcher`); Mine as before plus the group badge and shared line on shared dishes, period ⋮ "Share these days…" (signed in), "Clear all meals" and Change dates count only your own dishes; a shared dish drags only inside its plan's days (`_fits`). Shared → List: plan bar, people strip, pull down to sync, the plan's days with `_DaySection` (no totals or shopping day), "+" adds a recipe to the plan, selection offers "I'll make these" and Delete for everyone. The day list itself is now `_dayScroll` (shared by both). The "Plan meals" button hides on Shared (`home_shell.dart`).
  - `meal_sheet.dart`: a shared dish opens the shared sheet; your own dish gets "Put on Game night" when a shared plan covers its day. `MealCounter` and `mealAmountTile` are public now.
  - Someone else's recipe (`recipe_screen.dart`): "Ben's recipe" and **Save to my recipes** (`RecipeFiles.saveAsMine`: new ids, its own copy of the photo, refused like any duplicate name); no favourite, rating, versions, Add to plan, or ⋮ menu.
  - More → Account's text now mentions Plan → Shared.
  - Tests: `test/features/shared_plans_test.dart` (7: signed out → sign in → new plan; join with a code, claim, tap someone off; Mine's badge, Not eating it, someone else's recipe and Save; selection claim and delete for everyone; Share these days; Shared → Month; People and Leave). Four older plan tests needed `ensureVisible` (the tab row takes 40 dp; L-286). **1057 tests**, analyze clean. Mutation spot-check: 2 of 2 caught (button on Shared, dead claim button).
  - Known: Mine → List shows only shopping-period days, so a shared dish on a day no period covers is only on Mine → Month (and Shared). Fine for now; mention it to the owner if they notice.
- **Step 7, photos through Storage: done and applied.**
  - `supabase/migrations/20261228000000_photos_bucket.sql` (pushed after a dry run): private bucket `photos`, 10 MB, JPEG/PNG/WebP/GIF; signed-in accounts read; each writes, replaces and deletes only its own folder `<auth.uid()>/…`. `db advisors`: unchanged (the seven RPCs, the password note). `supabase/checks/photos_rls.sql`: "ROLLED BACK: all 6 checks passed" (a SQL delete can't be tried: `storage.protect_delete()` refuses all of them). Afterwards: 1 user, 0 files.
  - `SyncBackend.uploadPhoto(path, bytes, contentType:)` / `downloadPhoto(path)` (Supabase: `storage.from('photos')`, upsert; 400/404 on download = not there). The fake server has `photos` and `photoUploads`, and refuses another account's folder.
  - Push: a recipe's cover and step photos go up to `<user id>/<uuid>.jpg` before the recipe row, once each (remembered in `sync_state` as `photo:<path>`; a changed photo has a new UUID). Over 10 MB, or refused: the recipe goes without it. `data` names the bucket paths.
  - Pull: someone else's recipe's photos are fetched once into `photos/<uuid>.jpg` (`PhotoStore.writeAt`); only a plain file name is accepted, so no row can write outside the photos folder (the mutation check proved it would). No shrinking (D-271 said ~1600 px): the editor's picker already gives 1600 px, imports aren't resized, and the bucket refuses over 10 MB.
  - **Bug found and fixed:** a recipe row the phone can't read made the whole pull fail (its dish then broke a foreign key). It now gets a stand-in recipe, and the pull goes on.
  - `RecipeFiles.photos` getter. Tests: 3 more in `sync_service_test.dart` (photo up once and down under its name; own folder only and a doctored path refused; an unreadable recipe). **1060 tests**, analyze clean. Mutation spot-check: 2 of 2 caught.
- **Step 8, the finish check: done.** `dart format` (0 changed), `flutter analyze` clean, **1063 tests** pass. A wider mutation sweep over the "mine" rules found three with no test that caught a break (a shared dish moving outside its plan's days, past-meal marking touching shared dishes, the pantry rule for unclaimed dishes); 3 tests added to `shared_plan_repository_test.dart`, and all three mutations are caught now (each checked as applied, L-210). Period operations were already caught. Every step's own mutations are in its entry above.
- **Step 9, docs and hand-off: done.** D-282 ("5c-1 as built": what the plan left open), CLAUDE.md's "Current phase", this entry, the merge message below. Pushed.
- **Emulator check (signed out): passed.** `flutter build apk --release --split-per-abi` (at `98d5e36`), `app-x86_64-release.apk` installed on `emulator-5554` with `install -r` over the universal v20 build (code 1 → **4001**; the v20 → v21 upgrade ran on its real data; `firstInstallTime` 2026-12-14 kept). Screenshots at 1080×2340: Plan → Mine → List (the Mine | Shared tab row fits under the title; the day list as before), Shared → List (the "Plan together" card with Continue with Google; no Plan meals button), Shared → Month (calendar, "No shared plan that day."), Mine → Month (as before), Library and an own recipe with a photo (unchanged: favourite, stars, Add to plan). No error in logcat. Left on Plan → Mine → List.
  - The emulator's screen falls asleep within seconds between adb commands here: send `input keyevent KEYCODE_WAKEUP` in the same command as the tap, or the tap is lost and the screenshot is black.
  - **Not checked on a device:** anything signed in (a plan, joining, claiming, sync with the real server, photos through Storage). That needs a second Google account on the emulator, added as a test user (D-276), or a friend's phone. Only the tests cover it so far (1063).
- **Next steps:**
  1. Ask the owner whether to install on the phone: `flutter build apk --release --split-per-abi`, then `adb -s R5GL40DL5CR install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (versionCode 2001 → 2001 is fine with `-r`). The phone is signed in, so after installing, its first sync sends nothing (no shared plans) and pulls nothing; check the server still has 1 user and no plans.
  2. The owner's try (scene for them): Plan → Shared → New shared plan "Game night", Sat 9 – Sun 10 Jan, add Chili on Sat dinner, tap it → "I'll make it" → Shopping shows chili's items. Invite → the code. Then, to try it with someone: a friend's Gmail must be a test user first (D-276; Claude can't add it: the owner does it in Google Cloud console → OAuth consent screen → Test users), or a second Google account on the emulator.
  3. Once the owner says it works: `git checkout main && git merge --no-ff phase-5c-shared-plans -F scratch/merge_msg.txt` with the message below, `git push origin main`, and update CLAUDE.md's "Current phase".
  4. After that: 5c-3 (shared pantries), "send selected list items", or 1d2 (now v22). Ask the owner.
- **Still open:** ask the owner to turn Supabase's Email provider off (part 2).
- **Merge message for `phase-5c-shared-plans`** (put it in `scratch/merge_msg.txt`):
  ```
  Merge phase-5c-shared-plans: shared meal plans with claiming (5c-1)

  Plan → Mine | Shared. A shared plan is a few days that friends or
  housemates plan together: everyone sees the same dishes, taps who's
  eating, and claims what they'll make. Only what you claim goes on your
  shopping list; only what you eat shows on Mine (D-280, D-281, D-282).

  - Server: shared_plans, plan_members, planned_meals, meal_eaters and
    recipes tables with row-level security, seven RPCs (create, join by
    code, leave, make owner, update, delete, restore), Realtime, and a
    private photos bucket. Checks: 36 + 6 rolled-back RLS checks.
  - Schema v21: SharedPlans, PlanMembers, MealEaters, SyncOutbox,
    SyncState, SyncApplying; shared columns on planned_meals; SQLite
    triggers queue changes to shared rows.
  - Sync engine: outbox push, cursor pull, backfill on join, gap fill
    for recipes and profiles, photos once each, Realtime nudges.
  - SharedPlanRepository and the "mine" filters (plan, planner, food
    log, shopping, pantry, periods, library).
  - Screens: Shared tab (plan bar, people, list and month), shared meal
    sheet (claim, who's eating, guests, servings), plan sheets (new,
    share these days, join, invite, people, leave, delete), "Put on"
    and "Save to my recipes".
  - 1063 tests (two-phone sync tests against an in-memory fake server).
  ```
- **State:** `phase-5c-shared-plans` pushed. Phone: unchanged (`main` at `f3ef868`, v20, arm64 code 2001, signed in). Emulator `emulator-5554`: this branch at `98d5e36`, **v21, x86_64 split, code 4001**: from now on it takes only split builds (a universal APK, code 1, is refused as a downgrade there too), and never a build without v21.
- **Doc numbers used:** D-282, L-285, L-286. Next free: D-283, L-287.

## Status as of 2026-12-27 (session "Accounts and sync setup", part 4: 5c-1 planned, D-280, D-281, docs only)
- **The owner** chose 5c-1, then asked for a plan first (screens included, "concise, smooth, visually nice"), approved it, and asked for a hand-off before any code.
- **Their answers** (D-280): Mine shows only shared dishes you're eating; a shared dish is on nobody's list until claimed (even a shared week); a deleted plan's meals disappear (leaving keeps copies); Mine | Shared are **tabs under the title**, each with List | Month; Shared → List steps through one shared plan at a time.
- **The approved plan: `docs/PLAN_5c1.md`** (screens drawn out, server, schema v21, sync, the "mine" filters, build order, checks). D-281 records Claude's choices in it: claiming is part of 5c-1, invite codes not links, worked-out servings, others' recipes hidden.
- **Nothing built yet.** No branch (the next session makes `phase-5c-shared-plans` from `main`). No server change.
- **Next steps:** `docs/PLAN_5c1.md`, "Build order", from step 1's code part (D-280/D-281 and PLAN.md are done):
  1. Branch `phase-5c-shared-plans` from `main`.
  2. Server migration `supabase/migrations/20261227230000_shared_plans.sql` (or a later timestamp): `db push --remote --dry-run`, then `--yes` (L-283), advisors, the row-level security check.
  3. Schema v21 (tables, `lib/data/db/sync.drift` triggers, plain-SQL upgrade step, dumps, migration test).
  4. Sync engine with a fake server and two-phone tests. 5. `SharedPlanRepository` and the "mine" filters. 6. Screens. 7. Photos. 8. Format, analyze, test, mutation check. 9. Docs, push; emulator (x86_64 split, L-281/L-284); the owner's OK before the phone.
  - Commit and update this file after each step: it's more than one session of work.
- **Still open:** the Email provider follow-up (part 3, step 3). A second Google account for the emulator is asked only when the screens are ready (plan, "Verification").
- **State:** `main`, clean and pushed after this commit. Phone and emulator unchanged (v20; see part 3).

## Status as of 2026-12-27 (session "Accounts and sync setup", part 3: 5b part 1 merged; 5c designed by the owner, D-278, D-279)
- **Merged:** `main` ← `phase-5b-accounts` (`f3ef868`, pushed): the phone's build (arm64 split APK, v20). The owner signed in; the server has their profile.
- **5c asked** (D-273's four questions, then three follow-ups, as scenes). The answers and the design are in **D-278** and **D-279**, which replace D-273's "More → Plan together":
  - Sharing lives in the Plan tab, with an owner (transfer, delete) and leaving.
  - Mine | Shared views; "just me" meals; who's eating per meal; your portion of a shared meal.
  - Claiming dishes puts them on your own list.
  - Pantries are shared separately from plans, with a switch on the Pantry tab and a pantry picked for each plan.
  - Selected list items can be sent as text.
- **Next steps:**
  1. **5c-1** on a new branch from `main` (`phase-5c-shared-plans`), in D-279's order. Start with the server tables and row-level security for a shared plan and its members (`supabase/migrations/`, `db push --remote --dry-run` first, L-283), then the sync service and schema v21 (D-271), then the Plan tab. Ask D-279's open question as a scene when the Mine view is built.
  2. Any time: send selected list items (Shopping tab; no server).
  3. Follow-up: Supabase's Email provider off (part 2). Asked of the owner 2026-12-27; not confirmed done.
- **Not answered yet:** whether to start with 5c-1 or with "send selected list items" (asked at the end of the session; the owner asked for the hand-off instead). Ask in one line; if there's no preference, 5c-1.
- **How to continue (what a new session needs):**
  - **State:** `b:\Personal\Meal-Plan_Repo` on `main` at the hand-off commit, clean, pushed. Phone: `main`'s code at `f3ef868` (only docs after it), arm64 split APK, versionCode 2001, schema v20, signed in. Emulator `emulator-5554`: the universal APK (code 1), v20, left on More → Account.
  - **Code to build on:**
    - `lib/data/account/`: `BackendConfig` (URL, publishable key, Web client ID), `AccountBackend` (the interface), `SupabaseAccountBackend` (started in `main.dart`), `NoAccountBackend` (tests, and a failed start).
    - `lib/data/repositories/account_repository.dart`: linking the phone's profile on sign-in.
    - `accountUserProvider` and `meProfileProvider` in `lib/data/providers.dart`.
    - Tests: `test/fake_account_backend.dart` (override `accountBackendProvider` in `pumpApp`), `test/data/account_repository_test.dart`, `test/features/account_test.dart`.
  - **The server:** `supabase/migrations/` (so far only `20261227200000_profiles.sql`: the `set_server_updated_at()` trigger function to reuse, and the row-level security pattern). CLI commands, and what never to print: L-283. Read-only checks: `supabase db query --remote --read-only "…"`.
  - **Building for the phone:** split APKs only (L-284). Ask the owner before installing. A schema bump (v21) means only v21+ builds go on afterwards.
  - **The sync design:** D-271 (outbox triggers, `server_updated_at`, last write wins, Realtime), as amended by D-277 (built with 5c-1, schema v21) and D-278/D-279 (what 5c is).
  - **Ask product questions as scenes with real dates** (L-046, memory). The owner leaves process and bookkeeping to Claude.

## Status as of 2026-12-27 (session "Accounts and sync setup", part 2: 5b part 1 built, D-277, L-283, schema v20)
- **Setup finished:**
  - step 2's Web client ID is in `lib/data/account/backend_config.dart`;
  - step 3: the owner ran `supabase login`;
  - Claude ran `supabase init`, then `link --project-ref yrifijifsjenxmaswqyt` (project `meal-planner`, us-east-1, Postgres 17).
- **Branch `phase-5b-accounts`** (pushed), from `main` at `6999f6f`. Commit `7d472d6`; the details are in D-277.
  - More → Account (Continue with Google, who, Sign out); the More row.
  - `AccountBackend` / `SupabaseAccountBackend` / `NoAccountBackend` in `lib/data/account/`; `AccountRepository` (linking).
  - **Schema v20** (`profiles.user_id`). The server's `supabase/migrations/20261227200000_profiles.sql` is **applied** (`db push --remote`, L-283). An anonymous read gets HTTP 401, "permission denied".
  - Packages: `supabase_flutter` 2.18.6, `google_sign_in` 7.2.0. No existing package changed.
  - **1023 tests** (12 new). Mutation-checked: 4 of 4 caught.
- **Emulator** (15:40, `install -r` of the full release APK over 5a's v19 build): v19 → v20 ran on real data. More shows "Account · Not signed in". The Account page reads well, and its button is on (Supabase started).
  - **Continue with Google opened Google's own "Choose an account to continue to Meal Planner"**, with the app's icon. So the Android client (package + SHA-1) and the Web client match.
  - The emulator has no Google account, so the picker offered only "Add another account". Back → the page as before, no error.
  - **The emulator has v20 now: never install a build without v20 there.**
- **Not checked:** a real sign-in (needs the owner's Google account on their phone), the profile row on the server, and staying signed in after a restart.
- **Next steps:**
  1. ✅ **On the phone since 2026-12-27 15:58:23** (the owner plugged the phone in after being asked). The universal APK was refused as a downgrade (L-284), so it got `app-arm64-v8a-release.apk` (versionCode 2001, SHA-1 `0018091c…`, matching the installed `base.apk`; signer `fc952658…77de`; `firstInstallTime` 2026-12-15 00:26:57 kept). **The owner's try:** More → Account → Continue with Google → their account. The page should show their name and Gmail. Close the app fully, open it again: still signed in. Then Claude checks the server (`supabase` CLI, or the dashboard's Table Editor through the owner) for one `profiles` row whose id equals the phone's me profile.
     - If Google says "Access blocked", their Gmail isn't a test user (D-276).
     - If the picker closes at once with an error, check the SHA-1 against the APK's signer.
     - **Done:** the owner: "seems to have worked". The server (read-only `db query --remote --read-only`, L-283): 1 account in `auth.users`, last sign-in 21:02:31 UTC (16:02 local); 1 `profiles` row, created 21:02:32, live, with a name and `photo_url`. Not checkable from the PC: whether the phone's me profile has the same id (a release build, no `run-as`); the tests cover it.
     - `db advisors --remote`: only "Leaked password protection disabled", which is about email+password sign-ups. **Follow-up (ask the owner, 30 s):** Supabase → Authentication → Sign In / Providers → **Email → off**, since the app only uses Google. Don't do it with `supabase config push`: it pushes the whole auth config from `supabase/config.jsonc` and could overwrite the Google provider.
  2. ✅ Merged (below). Next, 5c: ask D-273's four questions as scenes first. The sync service (D-271) is built with it (D-277): schema v21.
- **Merge into `main`:** "5b part 1: More → Account, Continue with Google (D-272, D-276, D-277). Schema v20."

## Status as of 2026-12-27 (session "Accounts and sync setup": everything merged into `main`; 5b's setup started)
- **The owner** tried 5a on the phone: "looks good. ready for next steps".
- **Merged:** `main` (it had stopped at 1c2, `126f2b0`) ← `phase-5a-send-recipe` with `--no-ff` (`5184b75`, pushed). That branch contains every finished branch (the combined builds), so `main`'s files are now exactly the phone's build (`git diff` with the branch: empty). Schema v19, 1011 tests. The old per-branch "merge after X" steps in the statuses below are all done by this one merge; don't redo them.
- **Removed** the worktrees `B:\Personal\Meal-Plan_1f` and `_1h` (clean, merged; the old §1 step). The other worktrees are listed in CLAUDE.md's "Current phase"; all merged.
- **CLAUDE.md's "Current phase"** is rewritten short; its old per-branch warnings ("never install a build without vN") are replaced by one rule: anything for the phone contains `main`.
- **5b, the owner's one-time setup** (from "Collaborative app planning and database", next step 2), one step at a time:
  1. **Supabase project** (asked of the owner 2026-12-27): supabase.com → Start your project → Continue with GitHub (or email; Google sign-in there wasn't confirmed) → an organization (Personal, Free) → New project `meal-planner`, "Generate a password", copied into `B:\Personal\MealPlanner_Keys\supabase_db_password.txt`, region East US (North Virginia) (they shop at Kroger and Publix), Create. **Done** (the owner, 2026-12-27).
  2. **Done (2026-12-27).** Web client ID (not secret; the app's `serverClientId`): `765432745694-6s7jgji2859e4va2re3hop5npr4ppdov.apps.googleusercontent.com`. Its secret is in `MealPlanner_Keys\google_web_client.txt` and in Supabase's Google provider (never read it; Supabase has it). The owner's Gmail is a test user (D-276). The release key's SHA-1 (public; from `apksigner verify --print-certs` on the arm64 APK): `00:9E:9C:EA:20:26:6C:1E:11:14:CA:40:61:32:0F:9D:DD:F2:48:F2`. Google Auth Platform: Branding (External), Audience → **Test users** (Publish was refused for want of Branding pages: D-276; the owner adds their own Gmail, friends' later), and the clients. The owner sends back the Web client ID (not secret) and saves the secret in `MealPlanner_Keys\google_web_client.txt`. Google Cloud: a project "Meal Planner", the OAuth consent screen (External), an Android client (package `com.personal.meal_planner`, the release key's SHA-1 from `apksigner verify --print-certs` on a built APK: never read the keystore), a Web client whose ID and secret go into Supabase → Authentication → Providers → Google.
  3. **Asked of the owner 2026-12-27; waiting.** No Node on the PC, so the CLI is the release binary: **`B:\Personal\MealPlanner_Tools\supabase\supabase.exe`** (v3.8.0 from github.com/supabase/cli, SHA-256 checked against `checksums.txt`). The owner runs `& "B:\Personal\MealPlanner_Tools\supabase\supabase.exe" login` in a terminal (Enter → browser → verification code back into the terminal). The Supabase CLI: the owner runs `supabase login` once; Claude runs `supabase link` and `supabase db push`. The project URL and publishable key go in the app; the service-role key stays in `MealPlanner_Keys` (D-271).
- **Then 5b's code** on a new branch `phase-5b-accounts` from `main` (D-271, D-272): schema v20 (`sync_outbox`, `sync_state`, `profiles.user_id`, `space_id`), `lib/data/sync/`, More → Account → Continue with Google, `supabase/migrations/` with row-level security.

## Status as of 2026-12-27 (session "Recipe file sending", part 3: on the phone)
- **The owner:** "install" (part 2's next step 1).
- **On the phone since 2026-12-27 14:15:11:** `install -r` of `app-arm64-v8a-release.apk` (built at `d13c4cf`; only docs changed since `9d46b88`), over `dc38a73`'s build. The installed `base.apk` SHA-1 `03ebd4e1…` matches the file; signer `fc952658…77de`; `firstInstallTime` 2026-12-15 00:26:57 kept; `primaryCpuAbi=arm64-v8a`. So the split arm64 APK is now on a real arm64 phone (L-281). **Any later build for the phone must contain this branch** (schema still v19).
- Not opened on the phone by Claude (it's the owner's personal phone, L-031): the owner's first start is the first look.
- **Next steps:**
  1. **The owner's try:** a recipe → ⋮ → Send over WhatsApp or Messages, to themselves or a friend; open the file from the chat; Save. Ask for a screenshot if anything looks off. If the app misbehaves, `adb logcat` from the phone (only with Meal Planner in front).
  2. Then the owner's OK to merge (after `combined-1w-1y-1z`; merge message in part 1).
  3. Then 5b: the owner's one-time setup first (part "Collaborative app planning and database", next step 2), one click at a time.

## Status as of 2026-12-27 (session "Recipe file sending", part 2: the other-phone check, L-281, L-282)
- **What:** D-274's check before a friend gets the app (next step 2 of part 1 below). No code change; docs only. The branch is still `9d46b88`'s code.
- **Set up** (once; details in "How to check screens", item 11, and "Environment notes"):
  - Android's command-line tools in the SDK (`cmdline-tools/latest`, 24.0.0; they weren't installed before).
  - The Android 11 (API 30) Google Play image, x86_64.
  - A second emulator, **`Pixel_3a_API_30`**: 1080×2220 at 440 dpi = **393×807 dp** (shorter than the S25 FE's 832), 3-button navigation. Its files are in `B:\Personal\MealPlanner_AVD\` (C: is 95% full).
- **Built:** `flutter build apk --release --split-per-abi` in the worktree at `d13c4cf` (same code as `9d46b88`): `app-arm64-v8a-release.apk` 37 MB (against 104 MB for the full APK), `app-armeabi-v7a` 31 MB, `app-x86_64` 39 MB. Signer `fc952658…77de`, the phone's (D-003).
- **The arm64 APK can't be checked on an emulator** (L-281). It installed (`primaryCpuAbi=arm64-v8a`), but Android 11's ARM translation crashed it with SIGILL, a second after the first frame (`libndk_translation … DecodeSimdScalarTwoRegMisc`). That's the translator's limit, not the app's. **So the emulator got `app-x86_64-release.apk`**, a fresh install, and the arm64 file's first real check is a real phone (the owner's S25 FE is arm64).
- **Checked on the Pixel 3a, Android 11, fresh install (13:56–14:06), all fine:**
  - Starts in 3 s. With no wallpaper colours on Android 11, the app's own green.
  - Library: "Add your first recipe" → Load sample recipes → 25 added.
  - Plan: New shopping period (Sun 27 – Sat 2) → Plan meals → Generate → Save plan. Each day shows its kcal, macros and cost.
  - Shopping: 28 to buy, ≈ $65. Pantry: empty state, "+" sheet with chips from the list. More: every row.
  - **Timer ring:** a 1-minute timer from More → Timers, app in the background. The exact alarm was set (`dumpsys alarm`). At 14:01:17 the app's `MediaPlayer` played as `USAGE_ALARM`, with the `timer_done` notification at importance 5 ("1 min timer · Time's up", Stop and +1 min) and the ring service's "Timer ringing". Stop in the notification ended the sound and cleared both.
  - **Opening a `.mealplan`:** a file made with `writeRecipeFile` (cover photo, Dinner, the unknown tag "Dorm food", the sides "Chicken fried rice", which the samples have, and "Kimchi slaw", which they don't). Served from the PC and downloaded in the emulator's Chrome (L-282). Chrome's Open sent `VIEW content://media/external/downloads/18`, `application/octet-stream`, straight to Meal Planner. The editor filled in, with the card "…Not added, as you don't have them: the tag Dorm food; the side Kimchi slaw.", the photo, 2 servings, 5 + 10 min, Dinner. Save → the recipe page, with "Goes with" Chicken fried rice.
- **Not working on that emulator, and why:**
  - **The receipt scanner:** "The receipt scanner couldn't start (PlatformException(DocumentScanner, Failed to start document scanner, null, null))". Its Play services is the image's own, too old to download the scanner ("ModuleInstall.API is not available on this device"); updating it needs a Google sign-in in the Play Store. A phone in use has current Play services. The message is the app's own (L-031), so a friend would see why.
  - **Opening a file copied in with `adb push`:** Files showed it but wouldn't open or select it (L-282). Not the app.
- **Not checked:** the arm64 APK on a real phone; SEND from another app on Android 11; a messaging app; dark mode there.
- **Seen (as designed, no change):** on a fresh install the first plan puts a starter drink next to each dinner ("2% milk", "Soda"): the owner's "every meal get 1 drink by default" (D-210).
- **Left as found:** the Pixel 3a emulator is shut down (`emu kill`), with the x86_64 build, the samples, a plan for Sun 27 – Sat 2 and "Sam's Garlic Noodles" saved. Chrome is set up there (usage statistics off, no account). The S25 FE emulator (`emulator-5554`) wasn't touched.
- **Next steps:**
  1. **Ask the owner** to put this build on their phone (part 1's step 1, unchanged). For a friend, send `app-arm64-v8a-release.apk` (`B:\Personal\Meal-Plan_share\build\app\outputs\flutter-apk\`; rebuild with `--split-per-abi` if the code changes). Installing the same file on the owner's phone checks it on a real arm64 phone: `adb -s R5GL40DL5CR install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (data kept, same signer).
  2. Then 5b, as in part 1.
- **Merge into `main`:** unchanged (part 1).

## Status as of 2026-12-27 (session "Recipe file sending": 5a built, D-275, L-280)
- **The owner:** "start building step 1, sending a recipe as a file" (D-273's 5a).
- **Where:** worktree `B:\Personal\Meal-Plan_share`, branch `phase-5a-send-recipe` (pushed). The design session agreed by message that this session takes the worktree, D-275–D-279 and L-280–L-284; it keeps L-285–L-289.
- **Built** (`1d62e52`, then `9d46b88`). No schema change: still v19.
  - **Send:** recipe page ⋮ → Send (after Cook mode). The app makes `<Title>.mealplan` and opens Android's share sheet as `application/zip`, through a `FileProvider` for `cache/sent/` only. Meal Planner is left off the sheet.
  - **The file:** `lib/domain/recipes/recipe_file.dart`, a zip of `recipe.json` plus `photos/N.ext`. Tags, a variant's method and "Goes with" go by name. `readRecipeFile` is lenient about fields and strict about photo paths and size (40 MB).
  - **Open:** VIEW or SEND of zip or octet-stream, or a VIEW of any type whose path ends in `.mealplan` (`AndroidManifest.xml`). `MainActivity.readFile` reads the bytes off the main thread and hands them to `ShareReceiver.onFile`. That opens `/recipe/received` (`ReceivedRecipeScreen`): the editor filled in, with a card naming tags and sides this phone doesn't have.
  - **Matching** (`lib/data/sharing/recipe_files.dart`, `RecipeFiles`): this phone's tags by kind and name, and side recipes by name. New ids for every part. Photos go into the photo store; the editor deletes them on discard (its `_newPhotos` now covers step photos too). Its new `sideNames` parameter names the sides.
  - Package `archive` 3.6.1 (pure Dart, already in the pub cache).
- **Tests:** 1011 (22 new: `test/domain/recipe_file_test.dart`, `test/data/recipe_files_test.dart` with two in-memory "phones", `test/features/send_recipe_test.dart` through the real app with a fake Android channel). Analyze and format clean. Mutation-checked: 9 of 9 caught (L-210).
- **Emulator** (12:51–12:59, `install -r` over 1w-1y-1z's v19 build, data kept, signer `fc952658…77de`):
  - ⋮ → Send on BEST Hummus showed the share sheet with "BEST Hummus.mealplan" (Quick Share, Drive, Bluetooth, Gmail).
  - A file made with `writeRecipeFile` ("Sam's Garlic Noodles": photo, Italian, Dinner, the unknown tag "Dorm food", the sides "Best hummus" and "Kimchi slaw") was pushed to Download and opened from Files → Meal Planner → Just once.
  - **First try: "Page Not Found"** (L-280; fixed in `9d46b88` by turning Flutter's deep linking off).
  - Then, with the app closed: the editor filled in, with the card "…Not added, as you don't have them: the tag Dorm food; the side Kimchi slaw.", the photo, 2 servings, 5 + 10 min, Dinner and Italian ticked, "Goes with" BEST Hummus. Save → the recipe page with ingredients, steps and the 9 min timer.
  - With the app running: the same editor, plus "You already have Sam's Garlic Noodles. Add this as its version B?" (D-230). Discard went back to the saved page.
  - Then the test recipe was deleted in the app and the file removed from Download. The Reminders sessions' files there are theirs.
  - **The emulator has this build now** (v19).
  - A Reminders session borrowed the emulator afterwards (13:05) and removed its screen-lock PIN again: no lock (`locksettings get-disabled` → true), Meal Planner untouched and in front.
- **Not checked:** a real messaging app. The emulator has no Messages or WhatsApp, and Gmail wasn't signed in. Also not checked: the file arriving on another phone, Quick Share, or receiving by SEND (only covered in tests). The owner's phone is the first real check.
- **Next steps:**
  1. **Ask the owner** to install this build on their phone (the phone has `dc38a73`, v19, and this branch contains it). Then: send a recipe to themselves or a friend over WhatsApp or Messages, open it, and Save. Ask for a screenshot if it looks off (L-031).
  2. **Done in part 2 (above).** **Before a friend gets the app** (D-274): an emulator image other than the S25 FE's (a Pixel, an older Android version), `flutter build apk --release --split-per-abi`, and `app-arm64-v8a-release.apk` installed fresh. Look at each tab, the timer ring and the scanner, and open a `.mealplan` there.
  3. Then 5b (the owner's one-time setup first; the steps are in the status below).
- **Merge into `main`:** after `combined-1w-1y-1z`. Merge message: "5a: send a recipe as a file (D-273, D-275, L-280); Phase 5 designed (D-270 to D-274). No schema change."

## Status as of 2026-12-27 (session "Collaborative app planning and database": Phase 5 designed, D-270 to D-274, docs only)
- **The owner:** "lets start planning for how we are gonna make this app collaborative. right now, other people will download the app from a file i send them … i guess user data will have to be stored in some sort of database... this will probably be free".
- **Their answers:**
  - First: plan and shop together.
  - Sign-in: Continue with Google.
  - The order: Claude's pick.
  - They asked why anything has to be online. Their wish for "instagram style" browsing of friends' or public recipes and plans settled it: only what's shared goes online.
  - The answers and the design are in **D-270** (what goes online; Only me / Friends / Everyone; food log and weight never), **D-271** (Supabase free plan; Drift stays; the sync service), **D-272** (Google sign-in), **D-273** (order 5a → 5e, and the questions to ask before 5c) and **D-274** (the APK for friends, split-per-abi, Google's 2027 verification, no iPhone). **D-002 is marked superseded in part.** PLAN.md's Phase 5 is rewritten.
- **Where:** worktree **`B:\Personal\Meal-Plan_share`**, branch **`phase-5a-send-recipe`** (pushed), from `combined-1w-1y-1z` at `045e4ff` (the phone's build, schema v19).
  - A worktree, because the 1z session ("Period view macros and cost per day") may still have `b:\Personal\Meal-Plan_Repo` on `phase-1z-day-totals` (L-132).
  - Builds here need no copied files: the signing passwords are read from `B:/Personal/MealPlanner_Keys/key.properties` (D-131), and `flutter pub get` writes `android/local.properties`.
  - Docs only: no code, no build, nothing installed.
- **Doc numbers:** this session D-270–D-279 and **L-280–L-289** (L-270–L-279 belong to 1ab's session). Used: D-270 to D-274.
- **Schema:** v20 is 5b's; **1d2 moves to v21.**
- **Next steps:**
  1. **5a, send a recipe** (D-273), on this branch:
     - ⋮ → Send on the recipe page: write `recipe.json` (the `RecipeDraft`) and its photos into a `.mealplan` zip, then open the share sheet.
     - A VIEW/SEND intent filter for the file. `share_receiver.dart` hands it to the editor, filled in, for "Save to my recipes".
     - Match tags and ingredients by name; D-027's name check applies; sides by title.
     - Tests: a recipe written and read back gives the same draft, photos included (unit); opening a file lands on the filled-in editor (widget).
     - Emulator: Send → Files → open → Save.
     - Other phones (D-274): a Pixel image and an older Android version, with the arm64 APK (`--split-per-abi`) installed fresh.
     - Then the owner's OK to install on the phone, and a friend's phone.
  2. **The owner's one-time setup before 5b** (about 15 minutes; give it to them as clicks, one step at a time):
     1. supabase.com → sign in with Google → New project, free plan, the region nearest them. They save its database password in `B:\Personal\MealPlanner_Keys\` (never in the repo).
     2. console.cloud.google.com → a new project "Meal Planner" → the OAuth consent screen (External; app name; their email) → Clients:
        - an **Android** client: package `com.personal.meal_planner`, and the SHA-1 of the release key (get it with `apksigner verify --print-certs` on a built APK; never read the keystore);
        - a **Web** client, whose client ID and secret go into Supabase → Authentication → Providers → Google. The app needs that Web client ID too.
     3. The Supabase CLI (Claude installs it, or runs it with `npx supabase`). The owner runs `supabase login` once (a browser click), then Claude runs `supabase link` and `supabase db push`.
  3. **5b**, accounts and sync (D-271, D-272).
  4. **5c**, plan and shop together. Ask D-273's four questions first, as scenes.
  5. **5d**, friends and browsing.
- **Merge into `main`:** after `combined-1w-1y-1z` (this branch carries it). The merge message, once 5a is built, starts: "5a: send a recipe as a file (D-273); Phase 5 designed (D-270 to D-274)."

## Status as of 2026-12-22 (session "Period view macros and cost per day", part 3: every finished branch on the phone)
- **The owner** asked whether all changes were installed (no: 1w's last fix, 1x, 1ab and 1aa weren't), then said "yes" to combining them.
- **`combined-1w-1y-1z`** (pushed; the name stays, though it now holds more) at `dc38a73`: the build below, plus merges of `origin/phase-1w-drink-items` (`5390631`'s fix: "Another drink" works, a drink is a dish again; and D-210, L-220 and 1w's status, which 1y's merge had left out), `phase-1x-sides-search` (D-220), `phase-1ab-item-amount` (D-260; both sides' new tests kept in `plan_test.dart`) and `phase-1aa-more-foods` (D-250; one doc comment in `estimate.dart`). Only docs conflicted otherwise. **No schema change (v19). 989 tests**, analyze and format clean. Those sessions' later commits (each merging the earlier combined build into its own branch) add no code beyond this: checked by a trial merge.
- **Emulator** (11:05): `install -r` over the v19 build; opens on real data; the day line and 1ab's "1 Banana (118 g) · 110 kcal" rows.
- **On the phone since 2026-12-22 11:06:24** (`install -r` over `e9c0f1dc…`; installed `base.apk` SHA-1 `7364c24d…` matches the build of `dc38a73`; signer `fc952658…77de`; `firstInstallTime` 2026-12-15 00:26:57 kept). **Everything finished as of 11:00 is on the phone: 1u, 1v, 1w, 1x, 1y, 1z, 1aa and 1ab.** Any later build for the phone must be built on this branch.
- **Merge into `main`:** this branch brings all of them (after `combined-1u-1v`). Merge message: "1w, 1x, 1y, 1z, 1aa, 1ab: drinks (D-210), Goes with search (D-220), recipe versions (D-230), day totals and unknown food numbers (D-240, D-241), 625 built-in foods (D-250), how much of a dish (D-260). Schema v19."

## Status as of 2026-12-22 (session "Period view macros and cost per day", part 2: the combined build 1w + 1y + 1z)
- **Branch `combined-1w-1y-1z`** (pushed), worktree `B:\Personal\Meal-Plan_c1z`: `origin/phase-1y-recipe-versions` at `0aa88eb` (which has 1w's v17 merged in) with `phase-1z-day-totals` merged in (`fcc7c30`). **Schema v19**: steps 17 (1w), 18 (1y) and 19 (1z) in order; `drift_schema_v19.json` dumped again on the combined schema; `test/generated_migrations/` regenerated; the v17 rebuild test starts from the real v17 snapshot. Docs: both sides kept. **930 tests**, analyze and format clean. None of 1w's starter drinks has all four numbers at 0, so v19 turns none of them into "not known".
- **Emulator** (2026-12-22 10:35, APK SHA-1 `e9c0f1dc…`, `install -r` over 1y's v18 build): v18 → v19 ran on real data; the Plan tab's day line; My foods kept every typed number; a new food saved with blank boxes read "No calories yet per 1 cookie", and was then swiped away (not checked that the delete took). The Reminders session borrowed the emulator next. **Only v19 or later builds can go on it now.**
- **On the phone since 2026-12-22 10:54:19** (the owner: "install"; `install -r` over `combined-1u-1v`'s build (SHA-1 `f7df36ed…`); the installed `base.apk` SHA-1 `e9c0f1dc…` matches the build of `fcc7c30` checked on the emulator; signer `fc952658…77de`; `firstInstallTime` 2026-12-15 00:26:57 kept). **Schema v19 on the phone now: never install a build without v17, v18 and v19 there** (build from this branch or merge it in). `phase-1ab-item-amount` ("Meal item quantity editing", v16, from `6204645`) must merge this branch in before it's installed. The 1y session agreed to ask before installing 1y alone.
- **Merge into `main`:** this branch brings 1w, 1y and 1z. Merge message: "1w + 1y + 1z: single-item drinks (D-210), versions of a recipe (D-230), the Plan tab's day totals (D-240) and "not known" food numbers (D-241). Schema v19."

## Status as of 2026-12-22 (session "Period view macros and cost per day": 1z, D-240, D-241, L-250)
- **The owner:** "period view does not show macros/cost/etc for each planned day (should update every time an item is added to meal). also, have we accounted for meal items which dont have macros plugged in yet (… if not entered, go to zero...)".
- **Where:** `b:\Personal\Meal-Plan_Repo`, branch **`phase-1z-day-totals`** (pushed), from `combined-1u-1v` at `1421cd7` (the phone's build). Doc numbers: this session D-240–D-249, L-250–L-259 (used D-240, D-241, L-250). **Schema v19 is this branch's** (v17 is "Single-item drinks and sides"' `phase-1w-drink-items`, v18 "Multiple recipe variants"' `phase-1y-recipe-versions`; both sessions were told by message). 1d2 moves to v20 or later.
- **Part 1, `6204645` (no schema change, v16): D-240.** A line under each day's heading in the Period view with the day's calories, protein, fat, carbs and cost, from the Month view's `rangeLogProvider`, against `dayTargetsProvider`. It names food with no calories or no price. Code: `dayTotalsText` (`plan_format.dart`), `dayTargetsProvider` (`plan_week.dart`), `_DaySection.totals` (`plan_screen.dart`).
- **Part 2, `e4e1a7f` (schema v19): D-241.** Own foods' four numbers are nullable: blank = not known, 0 = 0; the v19 step rebuilds `own_foods` from its own CREATE statement (`AppDatabase._ownFoodNumbersNullable`) and turns all-zero rows into nulls, in their item recipes too. `Food.hasNumbers` and `withNumbersFrom`, `RecipeEstimate._withNumbers`, `useOwnFoods` (a table food of the same name lends its numbers), `typedFood`, `ownNumberParts` / `ownFoodSummary` ("No calories yet"), `boughtSummary`, the dish picker.
- **Tests: 872** (860 + 6 for part 1 + 6 for part 2: two v16 → v19 migration tests, two estimator tests, one sheet test, one Plan tab test), analyze and format clean. Mutation-checked: putting back "blank = 0" in the sheet and "isEmpty over every line" in the estimate each failed tests (checked that the mutation was in, L-210).
- **Emulator** (2026-12-22 9:35, about 5 minutes; APK from `6204645`, SHA-1 `40aa200a…`, `install -r` over a v16 build): the Plan tab on real data: "≈ 2,380 of 2,450 kcal · 116 of 95 g protein · 67 of 80 g fat · 308 of 340 g carbs · ≈ $10.00 · no price for Banana" on two lines under Today; Thu 24 with "no price for Banana and Granola bar" on three. Part 2 was **not** put on the emulator (v19 would block 1w's v17 there). The emulator was then handed to the drinks session, still running. **Since then the emulator has 1w's build (`5390631`, schema v17, SHA-1 `f93a90a6…`)**, so this branch's part 1 (v16) can't go back on it, and part 2 (v19) can't go on it until 1w (v17) and 1y (v18) are both merged into this branch: a v19 database without v18's step would block 1y's builds and never get the v18 columns.
- **Phone:** not connected (adb saw no device) this session, so **nothing installed**. Part 1 (`6204645`, v16) can go on the phone now: it carries 1u and 1v. **Part 2 (v19) can go on the phone only in a build that also has v17 and v18** (1w and 1y merged in first: their steps must run before v19 on the phone). When combining, regenerate `drift_schemas/drift_schema_v19.json` and `test/generated_migrations/` after the merge (`schema dump`, then `schema generate`): this branch's v19 snapshot lacks v17's and v18's columns.
- **Merge into `main`:** after `combined-1u-1v` (this branch carries it). Merge message: "1z: each day on the Plan tab shows its calories, protein, fat, carbs and cost, as the Month view counts them (D-240); a food's number left blank is 'not known', never 0 (D-241, schema v19)."
- **Next:** install part 1 on the phone when it's connected (owner's OK), then the owner's try: Plan → List → a day's line; add a dish with a meal's "+" and watch it change. After 1w and 1y: a combined build with v17–v19 for the phone; then My foods → a food with blank boxes shows "No calories yet", and is named on its day.
## Status as of 2026-12-22 (session "Multiple recipe variants with taste ranking": 1y, D-230, L-240, L-241, L-242)
- **The owner:** "i want the ability to have multiple recipes for the same thing … switch between the different collected ones … A, B, C … rank them against eachother in terms of taste … when planning meals … choose best tasting one, or least time consuming one". Asked as scenes (D-230): stars on each, a plan setting plus a switch on the Plan tab, all four ways of adding, one Library tile.
- **Branch `phase-1y-recipe-versions`** (pushed), worktree **`B:\Personal\Meal-Plan_versions`**, from `combined-1u-1v` at `1421cd7` (the phone's build). **Schema v18**: `recipes.dish_id`, `recipes.version_order` (D-230). 895 tests on its own (860 + 35 new). **`phase-1w-drink-items` (v17, `f19d921`) is merged in (`8b9757f`)**: `onUpgrade` steps 17 then 18, `drift_schema_v18.json` dumped again (with `own_foods.course`), `test/generated_migrations/` regenerated, the migration test is v17 → v18. **918 tests** now, analyze and format clean. **Checked on the emulator 2026-12-22** (see below); **not on the phone.**
- **Doc numbers:** this session D-230–D-239, L-240–L-249. Others the same day: "Single-item drinks and sides" (`phase-1w-drink-items`, in `b:\Personal\Meal-Plan_Repo`) **schema v17** (`own_foods.course`), D-210–D-219, L-220–L-229; "Goes with" search (`phase-1x-sides-search`, worktree `B:\Personal\Meal-Plan_sidesearch`) D-220–D-229, L-230–L-239, no schema change; "Period view macros and cost per day" (`phase-1z-day-totals`) **schema v19** (rebuilds `own_foods`), D-240–D-249, L-250–L-259. **1d2 moves to v20 or later.**
- **⚠ L-240 kept:** v17 is in this branch now, so it may be installed. **The emulator has v18 since 2026-12-22 (1y's build; final APK SHA-1 `e2e04bca…8b0b`, `lastUpdateTime` 10:06:06, `firstInstallTime` 2026-12-14 22:45:42 kept): never install a build without v18 there.** 1z (`phase-1z-day-totals`, v19) must merge this branch before it installs anywhere.
- **Emulator check (2026-12-22, ~09:40–10:10 by its clock):** Library tile with the "2 versions" pill and the best-tasting version's time; the page's Versions row (A, "B ★4"), the hint line, switching both ways; ⋮ Add a version → Type it in → "Version B of Two-Egg Omelette" → Save; the editor's offer for a typed "Two Egg Omelette" ("You already have Two-Egg Omelette. Add this as its version C?"); Add to plan → today's dinner reads "Two-Egg Omelette (B)"; its meal sheet's Version row and hint, switching to A (title "(A)", locked); Plan meals → Settings → "Recipes with versions" (Best tasting selected). **Fixed from it (L-242):** the selected chip looked disabled (null `onSelected`); after Add a version, back went to A's page (now the page switches in place and the editor pops; the widget test presses back and expects the Library). Test data deleted again (the test meal, version B). Not seen on the emulator: From a link, Paste a recipe, One I already have, Make a version of…, Make it its own recipe (all widget-tested).
- **What's built** (D-230 "As built" has the details): pure Dart `lib/domain/recipes/versions.dart` (`VersionChoice`, `versionLetter`, `compareTaste`/`compareQuick`/`pickVersion`, `dishNameKey`/`sameDish`); `RecipeRepository`: `versionsOf`/`watchVersions`, `joinDish`, `leaveDish`/`undoLeaveDish`, `sameDishAs`, `sameNameAs(versionOf:)`, `saveRecipe(versionOf:)`, the Library's one tile per dish (`_onePerDish`, `RecipeCard.versions`), `watchCount` counting a dish once, and top-level `versionLetters(db, dishes)`; the planner: `PlannerRecipe.dishId`/`versionOrder`/`dishKey`, `PlanSettings.versionChoice` (JSON `versionChoice`), `_oneVersionEach` at the end of `_candidates`, Mix's weight shared in `_pick`, repeats by dish (`use`, `used[dishKey]`), one dish per meal (`hasDish`), and includes keeping their dish out of `others`; screens: `lib/features/recipe/versions_parts.dart` (`VersionsRow`, `showAddVersionSheet`, `makeVersionOf`, `leaveVersions`, `versionHint`), the recipe page's row and ⋮ items, the editor's `_versionParts` and `_checkName`, routes `Paths.newVersion`, `importRecipe(versionOf:)`, `pasteVersion`, the Library's `_VersionsPill` and delete-all-versions, `pickRecipe(except:)`, the meal sheet's Version row, `MealView.versionLetter` ("Chili (B)"), and Adjust → Settings' "Recipes with versions".
- **Also fixed:** the Library tile's time row overflowed at "1 h 30 min" (L-241); now `Flexible` with an ellipsis.
- **Tests:** `test/domain/versions_test.dart` (11), `test/domain/planner_versions_test.dart` (9), `test/data/recipe_versions_test.dart` (7), `test/features/versions_test.dart` (7 widget tests), `migration_test.dart` v16 → v18, and the D-027 import test now expects the "Add as version B" offer first, then the error after Keep separate. A mutation check of the planner part wasn't done (the command was blocked because it would have reverted uncommitted work); worth doing next session: take `_oneVersionEach` out and the planner tests must fail.
- **Next steps:**
  1. ~~Merge `phase-1w-drink-items` (v17)~~ done (`8b9757f`). ~~Emulator check~~ done (2026-12-22).
  2. The owner's try on the phone: this branch carries the phone's build (1u + 1v, v16), 1w (v17) and 1y (v18), so `install -r` is safe; **ask the owner before installing**. If another branch has gone on the phone in the meantime, merge it in first.
  3. A mutation check of the planner part: take `_oneVersionEach` out (commit first, L-058; check the mutation is in, L-210) and `planner_versions_test.dart` must fail.
- **Merge into `main`:** after `combined-1u-1v` and `phase-1w-drink-items`, merge this branch. Merge message: "1y: versions of a recipe, Chili A, B, C: stars for taste, one Library tile, Add a version four ways, and plans that take the best tasting, the quickest or a mix (D-230). Schema v18."

## Status as of 2026-12-22 (session "Single-item drinks and sides": 1w, D-210, L-220, schema v17)
- **The owner:** "can we add drinks as single items as well? and add white rice, quinoa, toast, rolls, biscuits as single items as well"; asked, "every meal get 1 drink by default. have setting in adjust to change number of drinks and to select specific drink must have, like with recipe". All in **D-210**. Rolls and biscuits were already in the starter list (D-130's Dinner roll and Biscuit): tell the owner where they are if they ask again.
- **Where:** worktree **`B:\Personal\Meal-Plan_drinks`**, branch **`phase-1w-drink-items`** (pushed), from `combined-1u-1v` at `1421cd7` (the phone's build). Code `f19d921`, emulator fix `5390631`, then these docs. **Schema v17** (`own_foods.course`).
- **Code:** `own_food.dart` (`ItemCourse`, `OwnFood.course`/`isDrink`), `food.dart` (`withMeasuresFrom` borrows `cooked`), `tables.dart`/`database.dart` (v17 step), `own_food_repository.dart`, `plan_repository.dart` (drink items are course "drink", not sides), `recipe_repository.dart` (`watchSideChoices` leaves drinks out; `watchDrinkChoices`), `providers.dart` (`drinkChoicesProvider`), `plan_settings.dart` (`Dishes.drinks` 1 by default, `usualAt`, `usualSnack`, `"drinkCount"` and the old-save rule; `MealRule.drinkIds`, `MealAsk.drinkIds`; `planAskAt(slot)` replaces `planAsk`), `planner.dart` (`isDrinkItem`; drinks by ticks; a meal's own drinks first; the usual drink silent and shareless when none could fit; leftovers only to a meal with a main), `plan_format.dart` (`dishesText(d, slot)`, "… to drink"), `plan_settings_screen.dart` (`_DrinkChips`, `_DrinkPicker`, the Dishes ⓘ), `own_food_sheet.dart` ("It's a drink"), `starter_items.dart` (batch 2), `settings_repository.dart` (`starterItemsAdded(batch)`).
- **Tests: 884** (860 + 24: `test/domain/drinks_test.dart`, the v16 → v17 migration (v15 → v16's checks now plain SQL, L-125), batch 2 and rice/toast measures, drink items in the repositories, a widget test from My foods to a planned dinner drink). Analyze and format clean. **Mutation-checked:** 13 mutations, all caught (two only after new tests: a drink in "Goes with", a left-out usual drink warning).
- **Emulator** (2026-12-22 09:40 to 09:50, over the day-totals session's v16 build, so **v16 → v17 ran on real data**, `firstInstallTime` 2026-12-14 22:45:42 kept; the other sessions held off Gradle, memory was 1.4 GB free): batch 2 arrived on a database that had batch 1 (2% milk "A drink for breakfast, lunch and dinner", Apple juice); 2% milk's sheet with "It's a drink"; Plan settings: a dinner saved by an older build shows Drinks 1; "Drink…" lists the 7 drinks; Chocolate milk named → "Chocolate milk to drink"; Generate: "2% milk · Breakfast · Drink", "Chocolate milk · Dinner · Drink", Toast picked as a breakfast item. **Found and fixed:** "Another drink" said "No other drink fits today's breakfast" (L-220; `5390631`); seen working on the rebuilt APK (SHA-1 `f93a90a6…`). A plan was saved there (emulator data). The emulator is left running for the other sessions, with this v17 build. **Later 1y (`phase-1y-recipe-versions`, `0aa88eb`, with this branch merged in at `8b9757f`) put its v18 build on it: never install a build without v18 there now; to check this branch there again, merge `origin/phase-1y-recipe-versions` in first.**
- **On the phone since 2026-12-22 10:54:19 through `combined-1w-1y-1z`** (the owner said "install" to the day-totals session; this branch's code as of `c08147d`, with 1y and 1z, **schema v19**). **Never install a build without v19 and all three on the phone now; any later 1w change goes to the phone through `combined-1w-1y-1z`.**
- **Other sessions, the same morning** (all off `combined-1u-1v`): "Goes with search and deletion" (`phase-1x-sides-search`, `B:\Personal\Meal-Plan_sidesearch`, D-220–D-229, L-230–L-239, no schema change), "Multiple recipe variants" (`phase-1y-recipe-versions`, `B:\Personal\Meal-Plan_versions`, **v18**, D-230–D-239, L-240–L-249; merges this branch first), "Period view macros and cost per day" (`phase-1z-day-totals`, **v19**, D-240–D-249, L-250–L-259), "More built-in foods" (`phase-1aa-more-foods`, `B:\Personal\Meal-Plan_foods`, D-250–D-259, L-260–L-269, no schema change), "Nutrition label scanning" (1u, idle). **1d2 moves to v20 or later.**
- **Merge into `main`:** after `combined-1u-1v`. Merge message: "1w: drinks as single items, a drink with every meal but a snack, a meal's own drinks in Adjust (Drink…); white rice, quinoa, toast and seven drinks in the starter list (D-210). Schema v17 (own_foods.course)."
- **Next:** the owner's try: My foods → a food → It's a drink; Plan meals → Settings → a meal → Drinks / Drink…; Generate; the shuffle on a drink.

## Status as of 2026-12-22 (session "meal-plan-repo-01": 1x, D-220, L-230, no schema change)
- **The owner** (on the phone's 1u + 1v build): "when i add a side in the goes with menu, i cant search for specific ones there. and if i add one, i cant delete it from there". **D-220**: the sheet gets a "Picked" row (each side with an ×) and one "Search sides" box over side recipes, single items, kinds and any other recipe; the recipe page's side chips get an × too (with Undo).
- **Where:** worktree **`B:\Personal\Meal-Plan_sidesearch`**, branch **`phase-1x-sides-search`** (pushed), from `combined-1u-1v` at `1421cd7` (the phone's build). **No schema change (v16).** Only `lib/features/recipe/sides_parts.dart` and `test/features/sides_test.dart` changed. Doc numbers: D-220–D-229, L-230–L-239 (used D-220, L-230).
- **Other sessions at the same time** (all from `combined-1u-1v`): "Single-item drinks and sides" (1w, `phase-1w-drink-items`, worktree `B:\Personal\Meal-Plan_drinks`, **v17**, D-210–219, L-220–229; it filters drinks out of `watchSideChoices` and doesn't touch `sides_parts.dart`); "Multiple recipe variants" (1y, `phase-1y-recipe-versions`, `B:\Personal\Meal-Plan_versions`, **v18**, D-230–239, L-240–249); "Period view macros and cost per day" (1z, `phase-1z-day-totals` in `b:\Personal\Meal-Plan_Repo`, **v19**, D-240–249, L-250–259). 1d2 moves to v20 or later.
- **864 tests (860 + 4)**, analyze and format clean. New in `sides_test.dart`: one search over all kinds; the Picked × (and saved); the page's × with Undo and "Only these" off with the last one; `sideMatches`. Old tests: `Search sides` for `Another recipe`, `InputChip` for the page's chips, `ensureVisible` before taps that the taller sheet put below the fold.
- **Checked on the emulator 2026-12-22 09:14–09:22** (its clock; `install -r` over 1v's build, `firstInstallTime` 2026-12-14 22:45:42 kept): Perfect Roast Chicken → Pick sides: Picked "Nothing yet"; "app" → Single items Apple, Applesauce cup (other sections hidden); ticked Apple; "hum" → Other recipes BEST Hummus, Hummus with veggie sticks; added BEST Hummus; nonsense → "Nothing called …" + New single item; Picked showed Apple × and BEST Hummus ×; × on Apple unticked it; Done → the page "Plans add 1 side with it, mostly from these." with BEST Hummus ×; × → "Took BEST Hummus off the list" + Undo. **Fixed from it:** the box didn't move up while typing, so the matches were under the keyboard (L-230); seen right on the rebuilt APK (SHA-1 `92d25e15…`). Put back: the recipe's sides None again ("No sides yet."). Emulator shut down.
- **Not on the phone.** Installing needs the owner's OK; this branch carries v16 and everything on the phone (1u + 1v), so `install -r` is safe. If another branch from `combined-1u-1v` goes on the phone first, merge this one in before installing either again.
- **The emulator has v18 since 2026-12-22** (1w's v17 build, then 1y's `phase-1y-recipe-versions` at `0aa88eb`, which carries 1u + 1v and 1w). **Before installing this branch anywhere again, merge `origin/phase-1y-recipe-versions` into it** (and whatever is on the phone by then): never a build without v18 on the emulator.
- **Merge into `main`:** after `combined-1u-1v`. Merge message: "1x: the Goes with sheet searches every side (recipes, single items, kinds, any recipe), and picked sides come off with an ×, on the page too (D-220). No schema change (v16)."
- **Next:** the owner's OK to install; their try (Pick sides → search "ban" → tick → × in Picked; the page's × and Undo).

## Status as of 2026-12-22 (session "Meal item quantity editing": 1ab, D-260)
- **The owner:** a single item added to a meal "does not say how much ive added, and i dont have the ability to change the amount there (say i ate only a fraction of a serving…) … sometimes it might be beneficial to be able to input a weight". Answers (scenes, all recommended): a tap on an item opens How much; recipes get it from ⋮; the Month view uses the same sheet. All in **D-260**.
- **Where:** worktree **`B:\Personal\Meal-Plan_amount`**, branch **`phase-1ab-item-amount`** (pushed), from `6204645` (1z part 1, which carries `combined-1u-1v`, the phone's build). **No schema change (v16).** Doc numbers: this session D-260–D-269, L-270–L-279 (used D-260). Others at the same time: 1w (D-210, v17), 1x (D-220), 1y (D-230, v18), 1z (D-240/241, v19), 1aa "more built-in foods" (D-250–D-259, L-260–L-269, no schema change).
- **Built:** `lib/domain/log/amount.dart` (`ServingMeasure`: a serving's count, unit or word and weight, from the label, the unit or the table food of the same name, `tableFoodNamed` in `food_match.dart`; `amountText`, `countText`, `pluralWord`, `readAmount`, `boxText`); `lib/features/common/amount_parts.dart` (`AmountChooser`: chips ¼–3, How many and Weighed boxes, Save; `showAmountSheet`; `setAmount` with Undo); `PlanRepository.setPortion` (servings to cook follow in whole servings, leftovers' source too); `OwnFoodRepository.watchItemFoods` / `itemFoodsProvider`; the Plan tab's rows ("½ bag (14 g) · 80 kcal", `_amountLine`) and item tap; ⋮ → "How much you eat" (`meal_sheet.dart`, `entryOfMeal`, `showDishAmount`); the Month view's `EntrySheet` and `entryLine`.
- **881 tests** (866 + 12 domain in `test/domain/amount_test.dart`, 1 repository, 2 widget in `plan_test.dart`), analyze and format clean. Mutation-checked (committed first): the item tap back to the page, `setPortion` not changing servings, and no table weight each failed a test.
- **Emulator** (2026-12-22 10:21–10:27, its clock): it had 1y's v18, so a **scratch build** (this branch + `origin/phase-1y-recipe-versions` at `8b9757f`, merged in a throwaway worktree, since removed; not committed or pushed) was put on with `install -r`. Seen on real data: every item row with its amount ("2 slices (58 g) · 150 kcal", "1 bar · 190 kcal" for one with no weight); Banana's tap → How much; ½ → the row "½ Banana (59 g) · 50 kcal", the day 1,660 → 1,600 kcal; Weighed 90 g → count 0.76 → ✓ → "¾ Banana (90 g) · 80 kcal", the day 1,630; Month view the same amounts; Toast's sheet there in slices, "1 slice" + Undo snack; Chili's ⋮ → How much you eat → servings with no Weighed box. **Fixed from it:** "2 Banana" (now plural) and "Banana: ½ Banana" in the snack. The first two taps right after starting did nothing (the emulator took >11 s to start, L-068's low memory); later taps, and one right after a cold start, worked. Banana set back to 1 afterwards. Then "Period view macros" took the emulator for **v19** (`combined-1w-1y-1z`): only v19+ builds go there now.
- **Phone:** not connected this session; nothing installed. This branch (v16) carries everything on the phone (`combined-1u-1v` + 1z part 1), so `install -r` is safe **as long as the phone still has v16**. If `combined-1w-1y-1z` (v19) goes on the phone first, merge it into this branch (or this branch into it) before installing; only the docs should conflict (keep both sides).
- **Next:** (1) the owner's OK to install, then their try: Plan → tap a single item → ½, or Weighed; ⋮ on a recipe → How much you eat; (2) merge into `main` after 1z (`phase-1z-day-totals`, which this branch starts from): `git merge --no-ff phase-1ab-item-amount -F scratch/merge_msg.txt`.
- **Merge message:** "1ab: see and change how much of a dish you eat (D-260). A single item on the Plan tab shows its amount and calories (\"½ bag (14 g) · 80 kcal\"); a tap opens How much: chips ¼ to 3 in its own words, a count, or a weight in grams when its serving's weight is known; recipes get it from ⋮, the Month view uses the same sheet. It's the dish's portion, so the day's totals follow; servings to cook follow in whole servings. No schema change (v16)."

## Status as of 2026-12-22 (session "Comprehensive food nutrition list": 1aa, D-250, L-260, no schema change)
- **The owner** asked for a full list of foods with their nutrition, so a recipe typed from scratch needs no numbers typed in; they chose: into the app's built-in table, and listed in My foods (D-250).
- **Branch `phase-1aa-more-foods`** (pushed), worktree `B:\Personal\Meal-Plan_foods`, from `1421cd7` (= `combined-1u-1v` plus docs). **No schema change (v16).** **899 tests**, analyze and format clean.
- **Built:** `tool/food_data/foods.py` has **625 foods** (353 new) in 17 groups (`G(...)` markers; `foodTableGroups` in the generated `food_table.dart`); phrases moved to the closer new foods and canned links added (D-250 lists them); My foods: a search that stays at the top, **Yours**, then **Built into the app** in groups, tap one to make your own copy (`food_list.dart`, `own_foods_screen.dart`, `OwnFoodSheet(copyOf:)`). The Month view's "+" suggests 3 ingredients when a recipe is found too, so "chil" still shows the recipe Chili.
- **Matching checked (L-260):** the dump of every sample and imported recipe's lines before and after is in `B:\Personal\MealPlanner_FoodData\notes\d250_dump_before.txt` / `d250_dump_after.txt` (probes `d250_probes.txt`, the throwaway test `zz_dump_d250_tmp_test.dart.txt`): only 3 real lines changed, all for the better.
- **Screens checked with test screenshots** (real fonts, 384×832; the emulator holds v18 now, so a v16 build can't go there): the list, scrolled, a search ("tilapia" → White fish, "Also for “tilapia”"), and the copy sheet. Two fixes from them: the search stays pinned; "per 100 g" moved off each row into one line under the heading.
- **Not on the phone** (it has `combined-1u-1v`, v16; this branch is that plus 1aa, so `install -r` is safe; needs the owner's OK). It doesn't touch the database, so merging it with 1w (v17), 1y (v18) or 1z (v19) is only code: expected conflicts are `own_food_sheet.dart` (a `copyOf` field, `_copy`; 1z makes blank numbers unknown, so `_copy` writes 0 as "0") and the docs.
- **Merge into `main`:** after `combined-1u-1v`. Merge message: "1aa: 353 more built-in foods (625), listed in My foods by group with a search; tap one to make your own copy (D-250). No schema change (v16)."
- **Next:** the owner's OK to install, then their try: More → My foods → scroll, search "tilapia", tap White fish → Save; type a recipe from scratch and see the nutrition fill in.

## Status as of 2026-12-21 (session "Recipe library side dishes for meal planning", part 2: the combined build 1u + 1v)
- **The owner:** "install all". Branch **`combined-1u-1v`** (pushed), in worktree `B:\Personal\Meal-Plan_sides2`: `phase-1v-sides-in-editor` at `e933fcc` with `origin/phase-1u-label-scan` at `fbe79ea` merged in (`59dfaaf`). Only the docs conflicted (both sides kept). **No schema change (v16).** **860 tests** (846 + 1u's 14), analyze and format clean.
- **On the phone since 2026-12-21 22:50:26** (`install -r` over 1t's build of 21:34:43; installed `base.apk` SHA-1 `f7df36ed…4fb3` matches the build of `59dfaaf`; `firstInstallTime` 2026-12-15 00:26:57 kept). **From now on a build for the phone must carry both 1u and 1v** (this branch or later). The emulator has 1v's build alone (v16, harmless).
- **Merge into `main`:** after `phase-1t-bought-food`, merge this branch (it brings 1u and 1v; neither needs its own merge). Merge message: "1u + 1v: scan a nutrition label into a food (D-200); a recipe's sides in Edit too, and New single item in Pick sides (D-190). No schema change (v16)."
- **Next:** the owner's try: Edit → Goes with → Pick sides → New single item; a real can's label (Month → "+" → Scan label).

## Status as of 2026-12-21 (session "Recipe library side dishes for meal planning": 1v, D-190, L-200)
- **The owner** couldn't find where to add sides to a recipe ("which could be anything, be it store/fastfood, single meal items, or other recipes"). It was D-115's "Goes with" on the recipe page; once shown, they asked for it **in Edit too**, said **restaurant food needn't be a side**, and asked to **add a new single item straight from Pick sides**. All in **D-190**.
- **Where:** worktree **`B:\Personal\Meal-Plan_sides2`**, branch **`phase-1v-sides-in-editor`**, from `phase-1t-bought-food` at `e525b9f` (the phone's build). **No schema change (v16).** Doc numbers: this session D-190–D-199, L-200–L-209 (used D-190, L-200). **"Nutrition label scanning for packaged foods"** (1u, `phase-1u-label-scan`, worktree `B:\Personal\Meal-Plan_scan`, same base) took D-200–D-209, L-210–L-219; it changes `own_food_sheet.dart` (a Scan label button), which this branch only calls: no overlap.
- **Built:** the editor's "Goes with" fold (`_goesWithSection`, `_pickSides` in `recipe_editor_screen.dart`; saved with Save; hidden while only side courses are chosen); `editSides` and `SidesEdit` in `sides_parts.dart` shared by page and editor; "New single item" chip first under the sheet's Single items; `OwnFoodRepository.sideItemOf`.
- **846 tests (842 + 4)**, analyze and format clean. New: 3 widget tests in `test/features/sides_test.dart` (editor pick/remove/Save with a deleted side kept; hidden once only Side is left; New single item ticked and saved), 1 in `test/data/own_food_repository_test.dart` (`sideItemOf`).
- **Checked on the emulator 2026-12-21 22:15–22:27** (its clock; `install -r` over 1u's v16 build, `firstInstallTime` 2026-12-14 22:45:42 kept): Perfect Roast Chicken → ⋮ Edit → "Goes with" (first fold under the steps) → Pick sides → New single item → Pickles, 2 spears, 10 kcal → Save: back in the sheet with 1 side, Pickles ticked → Done → the editor's chip with × → Save → the page shows it. **Fixed from it:** the new item was far down the list (now first after "New single item"); seen again on the rebuilt APK (SHA-1 `3537c582…`) from the page's Pick sides (Olives). Cleaned up: both unticked (None again), both foods deleted in My foods. **The emulator's keyboard froze once** (PC ~1 GB free memory, L-068) and Android's "not responding" box closed the app; not the app's doing (the log: `InputMethod is not responding`). **The emulator has this build now** (v16).
- **Not on the phone.** Installing needs the owner's OK; this branch carries v16 and everything on the phone (`install -r` is safe). If 1u is installed first, combine the two branches before installing either again.
- **Next:** (1) the owner's OK to install; (2) merge after `phase-1t-bought-food`: `git merge --no-ff phase-1v-sides-in-editor -F scratch/merge_msg.txt`.
- **Merge message:** "1v: a recipe's sides ("Goes with") can be set in Edit as well as on its page, and Pick sides has "New single item" to make a food and tick it at once (D-190)."

## Status as of 2026-12-21 (session "Nutrition label scanning": 1u, D-200, L-210, no schema change)
- **The owner:** "for adding store bought foods, single meal items, fast food, etc, can we add functionality to scan like a nutrition label? … a can of potatoes and i want nutrition for that can. i want to take pic and scan nutrition label on can". Answers (a scene with a real label): **the whole can, with a "Whole can | 1 serving" switch**; the button **on the food's page and in the Month log** (scan, save, logged in one go). All in **D-200**.
- **Where:** worktree **`B:\Personal\Meal-Plan_scan`**, branch **`phase-1u-label-scan`** (pushed), from `phase-1t-bought-food` at `e525b9f` (so it carries everything on the phone). Code `6f8dad2`, then the real-scan test and these docs. **No schema change (v16).** Doc numbers: this session D-200–D-209, L-210–L-219 (used D-200, L-210). **"Recipe library side dishes"** (1v, worktree `B:\Personal\Meal-Plan_sides2`, `phase-1v-sides-in-editor`, also from `e525b9f`, v16) took D-190–D-199 and L-200–L-209; agreed: **whichever of 1u and 1v goes on the phone second merges the other in first**, so the phone never loses one. 1v doesn't touch `own_food_sheet.dart`.
- **Built:** `lib/domain/nutrition/nutrition_label.dart` (`readNutritionLabel`, `readNutritionLabelPage` on the receipts' `rowsOf`, `NutritionLabel` with `package(word)`, `whole()`, `missing`; `packageWord`); in `own_food_sheet.dart` "Scan its label" / "Scan again", the note, the switch, `_fill`, the package word following the name, `showOwnFoodSheet(scan: true)`; in `log_sheets.dart` "Scan label" beside "Add to …" (`_scanLabel`); `ReceiptScanner.scan({int? pages})`; `FileReceiptTextLog(folder:)` and `labelTextLogProvider` (`files/labels/`).
- **856 tests** (842 + 11 domain in `test/domain/nutrition_label_test.dart`, one of them on ML Kit's real reading kept in `test/fixtures/labels/potatoes_mlkit.json`, + 3 widget in `test/features/label_scan_test.dart`; `pumpCalendar` takes `overrides`). Analyze and format clean. **Mutation-checked:** no "Og" fix (2 fail), no "9 for g" fix (1 fails), the serving by default (2 fail); `lib/` was clean and committed first (L-058); the first try at the "Og" one didn't apply (L-210).
- **Checked on the emulator 2026-12-21 22:06–22:09** (its clock; `install -r` over 1t's v16 build, `firstInstallTime` 2026-12-14 22:45:42 kept; APK SHA-1 `4507cb0e…03fe`): Month → today's Lunch "+" → "Scan label" (fits beside "Add to Mon 21 Dec") → the food's page opened with Play services' scanner; its auto-capture took the virtual room's TV → "No nutrition label found in the photo…" in red; "Scan its label" → gallery → a made-up label (drawn by `scratch`'s `make_label.py`, a PIL script; not in the repo; pushed to `/sdcard/Pictures/`, deleted afterwards) → **"1 package (455 g)", 210 kcal, 7 g, 0 g, 45.5 g**, "Filled in from the label. Check the numbers.", "Whole package | 1 serving"; typed "Canned potatoes" → "Whole can", "1 can (455 g)"; 1 serving → ½ cup (130 g), 60 kcal, Package size "1 can (455 g)"; back; $1.29; Save → "Added Canned potatoes to today's lunch" + Undo, the day +210 kcal, +7 g protein, +46 g carbs, ≈ +$1.30; the entry "210 kcal · 7 g protein"; My foods "… per 1 can (455 g) · $1.29". `files/labels/` had both scans' text (the TV's empty). **Real recognition read "Total Fat Og" and the big "60" as a line of its own**; both handled. No Flutter errors in logcat. The test entry and food were deleted again. Not seen: a photo taken of a real can (the emulator's camera is a virtual room), dark mode.
- **Not on the phone** (it has 1t since 21:34:43, v16). This branch carries 1t, so `install -r` is safe; **it needs the owner's OK**, and if 1v is on the phone by then, merge `phase-1v-sides-in-editor` into this branch first.
- **Next:** (1) the owner's OK to install, then their try on a real can (calibrate on `files/labels/` with `adb pull`, as D-089 did for receipts); (2) merge after `phase-1t-bought-food`: `git merge --no-ff phase-1u-label-scan -F scratch/merge_msg.txt`.
- **Merge message:** "1u: scan a nutrition label (D-200). A food's page has \"Scan its label\": one photo, read on the phone, fills in the serving and calories, protein, fat and carbs, for the whole package (\"1 can (455 g)\") or, by a switch, one serving as printed; what wasn't read is named. The Month view's \"+\" has \"Scan label\": scan, check, Save, and the food is in My foods and logged for that meal. Each label's text is kept on the phone for calibrating. No schema change (v16)."

## Status as of 2026-12-21 (session "Store and restaurant food defaults": 1t, D-180, L-190, schema v16)
- **The owner:** "can we add store/restaurant bought food defaults to more in a similar way as single food items … a cheeseburger at mcdonalds for lunch … just select it without having to look up calories". Answers (scenes): a filled-in starter list; store food on the shopping list, restaurant food never; Plan meals may pick it for the meals ticked. All in **D-180**.
- **Where:** worktree **`B:\Personal\Meal-Plan_bought`**, branch **`phase-1t-bought-food`** (pushed), from `phase-1r-clear-labels` at `f900604` (so it carries 1r, 1s and the combined 1n–1q build). Code `3bfac9f`, then the emulator fixes and this hand-off. **Schema v16** (`own_foods.place`, `own_foods.bought`); **1d2 moves to v17**. Doc numbers: this session D-180–D-189, L-190–L-199 (used D-180, L-190).
- **Built:** More → **Restaurant & store food** (`bought_foods_screen.dart`, `/bought-food`); the own-food sheet's Restaurant | Store and Where; `starter_bought.dart` (60 foods: 53 from 10 chains, 7 store foods; none ticked; added once at first start); restaurant food's one-line recipe without an ingredient line and with its own cost, kept out of the matcher and "Pick sides"; `PlannerRecipe.eatenOut` (a main at the ticked meals, no sides, no leftovers, portion 1); place chips and search in the Plan tab's "+" and the Month view's "+"; no "Start cooking" reminder for single items or restaurant food.
- **842 tests** (827 + 15: the v15 → v16 migration, 4 repository, 4 planner, 3 starter list, 1 sort, 3 widget), analyze and format clean. The v13 → v14 migration test now reads its v14 checks with SQL and its item recipes on today's schema (L-125). Mutation check: the leftovers guard and `sidesWith` off each fail `eaten_out_test.dart`.
- **Checked on the emulator 2026-12-21 21:17–21:29** (its clock; `install -r` over 1r's v15 build, `firstInstallTime` 2026-12-14 22:45:42 kept, v15 → v16 ran on its data; final APK SHA-1 `35cd7195…77e6`): the starter list added at first start; Plan → today's Lunch "+" → place chips → McDonald's → Cheeseburger → "Added McDonald's Cheeseburger to today's lunch"; its page and Edit food sheet (fits at 384 dp); More → Restaurant & store food; Month → Lunch "+" → Chipotle → Chicken Burrito Bowl logged (660 kcal), then Undo. **Fixed from it:** the price wrapped onto a line starting with "·" (no-break before each dot); "12 Nuggets" sorted before "8 Nuggets" (`compareNames`); Restaurant first in the switch; with a place's name in the log's box, Add logged it as a food with no numbers (Add is off now). Test meal deleted afterwards. **The emulator has v16 now: never install a build without v16 there.**
- **On the phone since 2026-12-21 21:34:43** (the owner: "install"; `install -r` over the combined 1n–1q build of 19:55:13, so v15 → v16 ran on the owner's data; signer SHA-256 `fc952658…77de`; installed `base.apk` SHA-1 `35cd7195…77e6` matches the build of `c1ea78f`; `firstInstallTime` 2026-12-15 00:26:57 kept). It brought 1r's labels and 1s's "Split by meal" too. **Never install a build without v16 on the phone now.**
- **Small things seen, not changed:** a restaurant meal's sheet on the Plan tab still says "Servings to cook" (as single items do); the place chips take ~5 rows in the pickers with 11 places.
- **Next:** (1) the owner's try (log a McDonald's lunch from Month → Lunch "+"; tick one for Lunch and Generate); (2) merge after `phase-1r-clear-labels`: `git merge --no-ff phase-1t-bought-food -F scratch/merge_msg.txt`.
- **Merge message:** "1t: restaurant and store food (D-180, schema v16). More → Restaurant & store food holds food bought ready to eat, by place, with its numbers and price, and starts with 53 common chain items and 7 store foods; the Plan tab's and the Month view's "+" show the places as chips, so logging a McDonald's cheeseburger is three taps. Store food is a single item (shopping list included); restaurant food never goes on the shopping list, and Plan meals uses it as a main only at the meals it's ticked for, with nothing added to it."

## Status as of 2026-12-21 (session "Meal plan labels and toggles": 1r, D-150, D-151, L-160, L-161)
- **The owner** asked for clear labels in common words, no longer than needed ("adjust in mealplan -- what are we adjusting?? aim at these targets... huh?"), then, first, settings set apart from each other (headings smaller than the buttons under them; "maybe lines between sections"), and an info button for each setting instead of long help.
- **Where:** worktree `B:\Personal\Meal-Plan_labels`, branch **`phase-1r-clear-labels`**, from `combined-1n-1o-1p-1q` at `a26124e`. Commits: `3e467c1` (the wording pass, D-150), the merge of **`phase-1s-day-split`** (D-160, the other session's "Split by meal"; so **1s reaches `main` through this branch and needs no merge of its own**), then the sections and ⓘ (D-151) and this hand-off. **No schema change (v15).** Doc numbers: this session D-150–D-159 and L-160–L-169 (used D-150, D-151, L-160, L-161); 1s took D-160–D-169, L-170–L-179.
- **Built:** the renames in D-150 (about 20 screens; behaviour unchanged); `lib/features/common/settings_parts.dart` (`SectionHeading`, `SubHeading`, `InfoButton`, `showInfo`) used in Plan settings and its day and meal sheets, the plan's Nutrition targets sheet, the Plan meals sheet's Presets, Progress and its targets sheet, a food's sheet, a recipe's Goes with sheet. Long grey help moved into ⓘ dialogs; More's "Auto-mark" and Progress's reminder subtitles shortened.
- **827 tests**, analyze and format clean. New test: "Plan settings (D-151)" in `plan_week_test.dart` (heading bigger than its chips, one line next to its ⓘ, the dialog opens and closes).
- **Checked on the emulator 2026-12-21 20:25–20:42** (its clock; `install -r` over the phone's combined v15 build, data kept): the Plan meals sheet (Presets ⓘ, Settings | Generate), Plan settings (Meals, All meals with People/Time/Effort/Must include/Leave out, Nutrition targets, Leftovers, Variety, lines between), the Variety ⓘ dialog, Every dinner's sheet, the plan's Nutrition targets sheet (with 1s's Split by meal), Progress and its targets sheet, Edit food, Goes with. **The emulator has this build** (v15).
- **Not on the phone** (it has the combined 1n–1q build since 19:55:13, v15). Installing needs the owner's OK; this branch carries v15 and everything on the phone, so `install -r` is safe.
- **Next:** (1) the owner's OK to install, then their notes on the words; (2) merge after the combined build: `git merge --no-ff phase-1r-clear-labels -F scratch/merge_msg.txt` (it brings 1s along).
- **Merge message:** "1r + 1s: labels in plain, short, common words; settings in sections with a line, a bigger heading and an ⓘ; Nutrition targets shows each meal's real part of the day (D-150, D-151, D-160)."

## Status as of 2026-12-21 (session "Skipped meal macro redistribution": 1s, D-160)
- **The owner** asked that a skipped meal's share of the targets go to the other meals, and what "Eaten anyway" means. The planner already did that (D-140's `Aim.goalShare`); the sheet hid it. Fixed in the sheet only (D-160): "Split by meal", "40% of your day" under a meal when skips change it, chips "If not planned:" [Still eaten] [Skipped], the "add up to X%" line gone.
- **Where:** worktree `B:\Personal\Meal-Plan_split`, branch **`phase-1s-day-split`** (pushed), from `combined-1n-1o-1p-1q` at `a26124e`. **No schema change (v15).** Only `lib/features/plan/plan_targets_sheet.dart`'s split section and one widget test ("Split by meal (D-160)" in `test/features/plan_week_test.dart`); 826 tests, analyze and format clean.
- **Another session, "Meal plan labels and toggles"** (1r, worktree `B:\Personal\Meal-Plan_labels`, `phase-1r-clear-labels`, D-150–D-159, L-160–L-169), changes the top of the same sheet (title, switch, Numbers, budget help) and renames "Weight and graphs" to "Progress". Agreed: no overlapping hunks. This session took D-160–D-169, L-170–L-179.
- **Next:** the owner tries it (install needs coordination with 1r, both v15); then merge after the combined build, with 1r: `git merge --no-ff phase-1s-day-split -F scratch/merge_msg.txt`.
- **Merge message:** "1s: Adjust → Targets shows each meal's real part of the day when meals are skipped; 'Still eaten' | 'Skipped' (D-160)."

## Status as of 2026-12-21 (session "Meal plan nutrition targets", part 2: the combined build 1n + 1o + 1p + 1q)
- **The owner** asked whether the other sessions' work would be on the phone too, and chose to **combine**. Branch **`combined-1n-1o-1p-1q`** (pushed), from `phase-1q-plan-targets` at `2c080fb`, with `origin/phase-1n-add-dishes` (`646420e`, D-121), `origin/phase-1o-starter-items` (`2ed76b8`, D-130, D-131) and `origin/phase-1p-include-every-meal` (`4d788d5`, D-120) merged in, in that order. Only the docs conflicted (both sides kept; CLAUDE.md's "Current phase" taken from 1q and the others named below); `planner.dart` merged on its own (1p's reserved mains run before planning, 1q's portions and sides after each day). **Schema v15** (1q's). **825 tests**, analyze and format clean.
- **Checked on the emulator 2026-12-21 19:51** (install -r over 1q's v15 build): the Plan tab's "+" picker with Sides and the 43 starter items, a plan with targets (each day within 15 %; today's kept breakfast holds Monday at +15 %). **On the phone since 2026-12-21 19:55:13** (the owner: "install build"; `install -r` over the 17:59:24 v14 build, so v14 → v15 ran on the owner's data; signer `fc952658…77de`; installed `base.apk` SHA-1 `1d567e77…6fb16` matches the build of `a3fb092`; `firstInstallTime` 2026-12-15 00:26:57 kept). **Never install a build without v15 on the phone now**; a build for the phone must carry all of 1n, 1o, 1p and 1q (or later).
- A dish added with 1n's "+" goes in at portion 1 (the DB default), whatever the meal's portion: left so, as something added by hand. A saved meal's portion can be changed only on the result screen, not from the Plan tab (ask if wanted).
- **Merge into `main`:** in order 1i, 1k (with 1l), 1m, then this branch, which carries 1n, 1o, 1p and 1q (the four branches need no separate merges). Merge message: "1n + 1o + 1p + 1q: more dishes per meal from the Plan tab, 43 common single items, Must include on every meal, and plans aiming at nutrition targets and a budget (D-121, D-130, D-131, D-120, D-140; schema v15)."

## Status as of 2026-12-21 (session "Meal plan nutrition targets": 1q, D-140, L-150, L-151, schema v15)
- **The owner:** "i want to be able to set nutrition targets when generating plan so i can hit like calorie/carb/fat/whatver daily goal... maybe adds sides … or maybe increases the amount to be eaten per person … or both?" Their answers (scenes, Wed 23 Dec, 2,450 kcal): both; a switch to aim or not; numbers from Weight and graphs or just for planning; each meal's share of the day, set in Adjust, and per meal whether it's eaten anyway when not planned; portions ½ to 2; extra sides only where the number of sides is left to the recipe; a weekly budget. All in **D-140**.
- **Where:** worktree `B:\Personal\Meal-Plan_targets`, branch **`phase-1q-plan-targets`** (pushed), from `phase-1m-single-items` at `d275c28` (v14). Commits `bdb5259` (1q, schema v15), `e76c759` (D-131's `build.gradle.kts` from phase-1o: the key's passwords from `B:/Personal/MealPlanner_Keys/key.properties`), `31b0cfb` (the emulator fixes, L-151); this hand-off after them. **Schema v15:** `planned_meals.portion` REAL NOT NULL DEFAULT 1.0 (step v2 now creates `planned_meals` with plain SQL, L-150). **1d2 moves to v16.** Doc numbers: this session D-140–D-144 and L-150–L-154 (used D-140, L-150, L-151).
- **Built:** `lib/domain/planner/aim.dart` (`Aim`, `PlanTargets`, `Nutrients`, `balancePortions`, `goalDistance`, `eaters`); in `planner.dart`, `finishDay` (portions, then extra sides while short), `balanceDay`, `settleServings`, the budget (`costFit`, `budgetFor`); `PlanEditor.setPortion`, `dayNutrition`, `dayGoal`, `eatenElsewhere`, `planCost`, re-balancing a day after each change; Adjust → **Targets** row and sheet (`plan_targets_sheet.dart`); the result screen's day line (four numbers against the day's goal, "leaves room for …"), budget line ("≈ $57 of $60 for this week"), "Your portion ½ 1 1½ 2" chips at the bottom of a dish's sheet (with Undo), "you eat ½" on the result and Plan tab rows; the food log starts a meal at its portion.
- **809 tests**, analyze and format clean. New: `test/domain/plan_targets_test.dart` (25), the v14 → v15 migration test, a repository test, a widget test in `plan_week_test.dart`. Mutation-checked (14 of 14 after two tests were strengthened; the three L-151 fixes each caught).
- **Checked on the emulator 2026-12-21 19:18–19:41** (its clock), `install -r` over 1o's 18:51 v14 build (first install 2026-12-14 kept), v14 → v15 ran with the data intact. Seen working: the Targets sheet at 384 dp (switch, Numbers switch, four numbers, budget box with "$ … a week", the day split with Eaten anyway/Skipped), the row's summary "… · $60 a week", Generate, each day's line, the budget line, the portion chips and Undo, Save, the Plan tab's "you eat ½". **Found and fixed (L-151):** days came out 13–26 % over the calories (over budget, portions couldn't shrink; fat weighed enough to buy calories; a protein-only shortfall added sides that the portions then halved). After the fix every day of the same week was within 8 % (a ½ step on a 1,000 kcal meal is too big to do better). **The emulator now has this v15 build** (19:41:36, from `31b0cfb`, SHA-1 `9a8a49f3…812f`): never install a build without v15 there; the 1n, 1o and 1p sessions were told.
- **Not on the phone** (it has v14 since 17:59:24). Installing needs the owner's OK; after that, never install a build without v15 there.
- **Small things seen, not changed:** "Last used" (and so the budget) is kept only when a plan is saved, as before; the portion chips are at the bottom of the dish sheet (below the Remove rows, so a scroll on long sheets).
- **Next:** (1) the owner's try and notes; (2) merge order: 1i, 1k (with 1l), 1m, then this branch (1n, 1o and 1p are siblings from 1m at v14: whichever merges after this one keeps v15 and its migration). `git merge --no-ff phase-1q-plan-targets -F scratch/merge_msg.txt`.
- **Merge message:**
  "1q: plans aim at nutrition targets and a budget (D-140). Adjust → Targets: aim or not, Weight and graphs' numbers or the plan's own (calories, protein, fat, carbs), each meal's share of the day and whether it's eaten when not planned, a weekly budget. The planner sets the owner's portion (½ to 2) and adds sides where a meal leaves them to the recipe, until each day is close; the result screen shows each day against its goal and the plan against the budget; a portion can be set by hand (schema v15)."

## Status as of 2026-12-21 (session "Period plan meal item addition": 1n, D-121, L-131)
- **The owner:** "when i go to period plan and hit plus sign to add item for breakfast for instance, it adds one item and no more. i want option to add like sides to, so i can see all items for meal there".
- **Where:** this folder, branch **`phase-1n-add-dishes`** (pushed), from `phase-1m-single-items` at `d275c28`. No schema change (still **v14**). Code: `b28b830` (the picker) and the next commit (the slim "+", docs).
- **Built (D-121):** every meal with dishes has a "+" on its label line; the dish picker (`lib/features/plan/dish_picker.dart`) stays open, adds each tapped recipe or single item at once (a second tap takes it out), lists Sides first once the meal has a dish, then Single items, then All recipes; one snack with Undo for all on closing. The day's "+" uses the same picker after its day-and-meal sheet.
- **784 tests** (two new in `test/features/plan_test.dart`; two old ones tap Done now; the drag test scrolls the list first, L-131). Analyze clean. Mutation check: Sides-first off and an Undo that takes only the first dish both fail a test.
- **Checked on the emulator 2026-12-21 18:34–18:38** (its clock), `install -r` over 1m's build `b5f4d212…6575` (`firstInstallTime` 2026-12-14 kept). APK SHA-1 **`5bfaee72…c8`**. Seen working: the slim "+" on Breakfast and Dinner (after the fix; first build had 48 dp-tall label lines, L-131); Dinner's "+" → Sides (Crispy roast potatoes), Single items, All recipes; Chips and Yogurt ticked → "Added Chips and Yogurt to today's dinner" and both under Dinner; Lunch's empty box → no Sides heading; Chips + Two-Egg Omelette → Done → Undo took both away. Test dishes removed (the first pair by ⋮ → Delete, as their snack had timed out); data as before. Not seen: dark mode (stock list tiles and icons only). Emulator shut down; then **"Single food items by meal" took it**: it now has `phase-1o-starter-items`' build (v14, SHA-1 `40ab8b2a…`, over this one, data kept) and 42 more own ingredients (its starter list); no plan saved, Adjust unchanged. Putting this branch's build back is harmless (they just show in My ingredients). **Later (19:41:36) "Meal plan nutrition targets" put `phase-1q-plan-targets` (`31b0cfb`) on it with schema v15 (`planned_meals.portion`): never install a v14 build there now** (this branch is v14; check it again only on a build that carries v15, or take the emulator back to v14 by a clean reinstall with the owner's OK). 1d2 moves to v16.
- **Not on the phone yet** (the phone has 1m, v14; this build is v14 too, so it may go on once the owner says so).
- **Other sessions in this folder's orbit (2026-12-21 evening):** "Bulk meal must-include across all days" (worktree `B:\Personal\Meal-Plan_include`, `phase-1p-include-every-meal`, D-120, L-132) had uncommitted files in this folder for a while; they moved out. "Single food items by meal" (worktree `B:\Personal\Meal-Plan_items`, `phase-1o-starter-items`, D-130–D-134, L-140–L-144). All three branch from `phase-1m-single-items` at `d275c28`: the phone can only have one of them unless they're merged together first.
- **Next:** (1) the owner tries it and says "install"; (2) the merges in order: `phase-1i-ingredient-picker`, `phase-1k-meal-settings`, `phase-1m-single-items`, then this branch.
- **Merge message** (this branch, after 1m's): "1n: add several dishes to a meal from the Plan tab (D-121). Each meal has a "+" for more dishes; the dish picker stays open, adds each recipe or single item at once (sides first once the meal has a dish), and one Undo takes them all away."
- Doc numbers: D-121 and L-131 used here; D-120/L-132 are "Bulk meal must-include"'s, D-130–D-134/L-140–L-144 "Single food items by meal"'s. Next free here: D-122, L-133.

## Status as of 2026-12-21 (session "Single food items by meal": D-130, starter items)
- **Where:** worktree **`B:\Personal\Meal-Plan_items`**, branch **`phase-1o-starter-items`** (pushed), from `phase-1m-single-items` at `d275c28`. **No schema change** (still v14). Made in a worktree because another session ("Period plan meal item addition", `phase-1n-add-dishes`) was working in `B:\Personal\Meal-Plan_Repo`; a third ("Must include on every meal") is in `B:\Personal\Meal-Plan_include` on `phase-1p-include-every-meal`. All three start from `d275c28`. Doc numbers: this session D-130–D-134, L-140–L-144 (used: D-130); the others D-120/L-132 and D-121/L-131.
- **Built (D-130):** 43 common single items (fruit and dried fruit for breakfast and lunch, nuts for lunch, canned goods, chips and breads for dinner, a few more) added to My ingredients once, at the first start of the build; My ingredients ⋮ → "Add common single items" / "Remove common single items" (Undo); own ingredients whose name is a table phrase borrow its cup/each/units (`Food.withMeasuresFrom`). Files: `lib/data/seed/starter_items.dart`, `own_food_repository.dart` (`addMissing`, `deleteAll`, `restoreAll`), `settings_repository.dart` (`starter_items_added`), `app.dart` (`_startOwnFoods`), `providers.dart` (`starterItemsAtStartProvider`, off in `pumpApp` unless `starterItems: true`), `own_foods_screen.dart` (the menu), `food.dart`, `food_match.dart`.
- **793 tests**, analyze clean. New: `test/data/starter_items_test.dart` (10: every item parses with a weight, price usable, macros agree with calories within 20 %, the owner's meals, the shopping lines, borrowing, add once, remove with Undo) and a widget test in `own_ingredients_test.dart`.
- **Checked on the emulator 2026-12-21 18:47–18:52** (its clock; the owner copied `android/key.properties` into this worktree; signer `fc952658…77de`): `install -r` over the 1n session's v14 build, `firstInstallTime` 2026-12-14 kept. Seen: the first start added the items (My ingredients lists them with "Planned for …"; the emulator's own Banana, Chips, Granola bar and Yogurt were kept as they were); Plan meals → Generate gave Mon 21 breakfast Banana, Granola bar, Bagel, Yogurt, Greek yogurt cup, English muffin ("Breakfast · Item"); ⋮ → "Remove common single items" → "Removed 42 common single items" + Undo (the emulator's 4 stayed); ⋮ → "Add common single items" → "Added 42 …". Backed out of the plan without saving; Adjust unchanged. **Fixed from it:** prices typed in ounces showed "$6.12 for 1 bag (453.6 g)": the list now writes package weights in whole grams ("1 bag (454 g)"), and a test checks every price reads back as written. Final APK SHA-1 `40ab8b2a…a596`. **Left on the emulator:** this build, the 42 items (added again by the menu after the fix), shut down.
- **For the owner (not changed, D-109's design):** with only Breakfast and Dinner ticked, breakfast's "fill to calories" aims at 25/(25+35) of the day (≈ 1,020 of 2,450 kcal), so a breakfast of single items reached 6 items. With few items before, it couldn't get that long. Ask whether a meal of single items should stop at its plain share (≈ 610 kcal) or at a smaller number of items.
- **Next:** (1) the owner's OK to install on the phone (it adds the 43 items on the first start; their own ingredients with the same name stay theirs); (2) merge order: this branch goes after `phase-1m-single-items` (it holds nothing else), and may need merging with `phase-1n-add-dishes` and `phase-1p-include-every-meal`, which start from the same commit; (3) **D-131 done** (the owner: "sure"): builds read `B:\Personal\MealPlanner_Keys\key.properties`, and no key stops the build; other sessions' branches get it by merging or cherry-picking this commit.
- **Merge message:** "1o: common single items to start with (D-130). The app's first start adds 43 single items to My ingredients (fruit and nuts for breakfast and lunch, canned goods, chips and breads for dinner) with USDA numbers and prices; My ingredients ⋮ adds them back or removes them; own ingredients named like a table food borrow its measures, so recipes still count cups of it."

## Status as of 2026-12-21 (session "Must include on every meal": D-120, L-132)
- **The owner:** with "All days at once", Lunch → Must include Turkey sandwich should put it on **every** lunch, not once. Asked about two recipes there: **both on every lunch** (D-120).
- **Where:** worktree **`B:\Personal\Meal-Plan_include`**, branch **`phase-1p-include-every-meal`** (from `phase-1m-single-items` at `d275c28`; pushed). The work started in `b:\Personal\Meal-Plan_Repo`, which another session ("Period plan meal item addition") switched to its `phase-1n-add-dishes` mid-way; moved here (L-132). **No schema change** (still v14).
- **Code:** `generatePlan` (`lib/domain/planner/planner.dart`): `reserved` is now `MealKey → List<_Reserved>`; an include naming a slot is reserved on every open meal of it (kept, 0-main, leftovers-only and leftovers-wanted meals skipped); the plan-wide/day-wide ones come after, preferring meals with nothing reserved; the mains loop takes all reserved first (`mainCount = max(dishes.mains, reserved.length)`); `warnStorage(onThisMeal:)` gives "… is on lunch on Wed 23 Dec as asked, but …". Doc comments in `plan_settings.dart`; the meal sheet's help "On every lunch." (`plan_settings_screen.dart`).
- **785 tests**, analyze clean. New in `test/domain/meal_rules_test.dart` → "Must include by meal": every dinner; two on 1 main and one on 2 mains; a kept lunch and the plan-wide include beside it; the warnings (fits none; food that may not keep). The old "on a dinner once" test now expects every dinner.
- **Built** (2026-12-21, `7d6c3f2`): APK SHA-1 `4f56212a…6e83`, signer `fc952658…77de`. **The shared emulator has v15 since 19:41:36** (1q, `phase-1q-plan-targets`, `planned_meals.portion`): never install this v14 build there; check this branch on the emulator only after merging v15 in. Before a phone install, check the phone's installed build is still v14 (L-031: ask; other sessions may have put v15 there).
- **Not yet:** the emulator and the phone. A phone build needs `android/key.properties` and `android/local.properties` copied into the worktree by the owner (L-120). Any phone build must have v14 (this branch has).
- **Next:** (1) the owner's OK to install (after copying the two files); (2) their try; (3) merge after `phase-1m-single-items` (or merge this branch into 1m's line first).
- **Merge message:** "Must include on a meal goes on every such meal (D-120). With "All days at once", a meal's Must include (Lunch: Turkey sandwich) is a main of every lunch, all of them even past the meal's number of mains; the plan's own Must include stays once, on one meal."
- Doc numbers: D-120 and L-132 here; D-121/L-131 are "Period plan meal item addition"'s, D-130–D-134/L-140–L-144 "Single food items by meal"'s.

## Status as of 2026-12-21 (session "Single items as sides", part 2: 1m built, D-108, D-109, schema v14)
- **Where:** this folder, branch **`phase-1m-single-items`** (pushed), made from `phase-1k-meal-settings` at `f3308fd` (which carries `phase-1l-sides`, v13) with `phase-1i-ingredient-picker` merged in (`f9fd17c`, the D-108/D-109 docs). Code commit **`685a585`**; this hand-off after it. **Schema v14:** `own_foods.meals`, `recipes.own_food_id` (plain SQL; the v10 step now creates `own_foods` as it was at v10, L-130). **1d2 moves to v15 or later.**
- **Built:** D-108 (single items: My ingredients → "Plan it as a single item" per meal; a hidden one-line recipe per own ingredient, kept in step on every save; items as sides and in "Pick sides"; Adjust → a meal → "Main dish from: A recipe | Either | Single items", fill to calories or 1–6; the item's page) and D-109 (with targets, every pick is weighted toward the day's calories and protein; the result screen shows "≈ 1,640 of 2,450 kcal · 42 of 95 g protein" per day). The "As built" notes under D-108 and D-109 hold the numbers.
- **782 tests**, analyze clean. New: `test/domain/single_items_test.dart` (19), a group in `test/data/own_food_repository_test.dart`, the v13 → v14 migration test (v12 → v13, v9 → v10 and v10 → v11 now read with plain SQL), two widget tests in `plan_week_test.dart`, two in `sides_test.dart`. Mutation check: 10 of 11 caught (the miss, the editor's `items: 1` for "Another item", changes nothing visible).
- **Checked on the emulator 2026-12-21 17:00–17:19** (its clock): `install -r` over the 1k v13 build (`firstInstallTime` 2026-12-14 kept), v13 → v14 ran with the saved plan intact. APK SHA-1 `b5f4d212…6575`. Seen working: the ingredient sheet's meal chips fit at 384 dp; Library search "chips" finds no recipe; Adjust → Breakfast → Single items, fill to calories ("Single items to calories" on the row); Generate gave Mon 21 breakfast Granola bar + Yogurt + Banana ("Breakfast · Item"), the day line "≈ 1,640 of 2,450 kcal · 42 of 95 g protein", "Another item" → "No other item fits today's breakfast" (all three breakfast items were in use); Save; the Plan tab; the item's page; the shopping list ("Bananas 8: Banana, Banana bread"); Beef tacos → Pick sides → Single items → Chips shown in "Goes with" (then unpicked again). Not seen: dark mode (stock chips and text only). **Left on the emulator:** own ingredients Chips (1 bag, 150 kcal, lunch and snack), Banana (breakfast), Yogurt (1 cup, breakfast), Granola bar (1 bar, breakfast), and the saved plan Mon 21 – Sun 27 from that Generate (it replaced the earlier one); Adjust's breakfast set to Single items. Light mode; shut down.
- **On the phone since 2026-12-21 17:59:24** (the owner: "install"; `install -r` over the 1k v13 build, so v13 → v14 ran on the owner's data; signer SHA-256 `fc952658…77de`; installed `base.apk` SHA-1 `b5f4d212…6575` matches; `firstInstallTime` 2026-12-15 00:26:57 kept). **Never install a build without v14 on the phone now.**
- **Small things seen, not changed (ask if they matter):** with "Single items" the Mains stepper still shows (it does nothing then); My ingredients' empty text doesn't mention single items; the chips could read "A recipe | Single items | Either".
- **Next:** (1) the owner's try and notes; (2) the merges in order: `phase-1i-ingredient-picker`, then `phase-1k-meal-settings` (carries 1l), then this branch, each with its message (`git merge --no-ff … -F scratch/merge_msg.txt`).
- **Merge message** (this branch, after 1k's):
  "1m: single items as sides and meals; plans aim at the targets (D-108, D-109). Own ingredients can be planned as single items for chosen meals, as sides or (per meal in Adjust) as the whole meal, filled to the meal's share of the day's calories or a set number; every plan pick leans toward the day's calorie and protein targets, shown per day on the result screen (schema v14)."
- Doc numbers: D-108/D-109 and L-130 used here; the next free are D-120 and L-131 (check every branch with `grep "^## [DL]-1" docs/*.md`).

## Status as of 2026-12-21 (session "Single items as sides": D-108, D-109, docs only)
- **No code.** The owner asked for single items (chips, a banana, yogurt) as sides and as meals. Recorded as plans, **not built**: **D-108** (they live in More → My ingredients, each with the meals it goes with; planned as sides and in "Pick sides"; Adjust per meal: the main dish from recipes only, or single items too; a meal of single items fills to its share of the day's calorie target unless a number of items is set) and **D-109** (when targets are set, "Plan meals" aims to get close to them for every meal, not exactly).
- **Order:** both build on 1c3 part 1 (`phase-1l-sides`, worktree `B:\Personal\Meal-Plan_sides`) and "Per-meal planning options" (`phase-1k-meal-settings`, worktree `B:\Personal\Meal-Plan_meals`); start them once those are merged. This branch's numbers D-104–D-109 are now all used; the next free ones after the other sessions' ranges are D-120 and L-130 (check `grep "^## D-1" docs/DECISIONS.md` on every branch first).
## Status as of 2026-12-21 (session "Per-meal planning options": 1k, D-110)
- **Where:** worktree `B:\Personal\Meal-Plan_meals`, branch **`phase-1k-meal-settings`** (from `phase-1i-ingredient-picker` at `9d083fd`, the v12 removal), with **`phase-1l-sides` merged in** (`8f90b8a`, D-115, schema **v13**; the sides session's worktree is `B:\Personal\Meal-Plan_sides`). No schema change of its own: meal settings are JSON in `PlanSettings`. Commits: `cafb086` (1k), `1fac7ac` (merge), `46886e4` (sides through `pickSides`).
- **Built (D-110):** settings for each meal on every day (`PlanSettings.mealRules`) and for one day's meal (`DayRule.mealRules`): dishes (mains, sides, desserts, drinks), people, time, effort, Must include, Leave out, leftovers (cook extra for a meal 1–3 days later, eat leftovers here from up to 1–3 days before, never). **Brunch** (`MealSlot.brunch`, 11:00, off by default; Plan tab and the calendar's day show it only when it has food). Several dishes per meal in the planner, the editor (per dish: Another suggestion / Another side, Pick, Remove this dish; per meal: lock, remove) and saving (`planned_meals.position`). Adjust: meals are rows with a tick and a sheet each; "Every meal" below them; a day's sheet lists its meals and keeps only Must include and "Every Monday". Sides: each main's own number or the meal's, `pickSides` (the sides session's) chooses; "Another side" re-plans the meal's main with one side so "Only these sides" holds.
- **756 tests**, analyze clean (sides tip `8f6c1a4` merged as `778773b`). New: `test/domain/meal_rules_test.dart` (26). The old day-wide tests use `DayRule.everyMeal` (how old JSON reads), so they still check the same behaviour; five widget tests in `plan_week_test.dart` drive the new rows and sheets (`tickMeal`, `openMeal`, `closeSheet`).
- **Checked on the emulator 2026-12-21 15:48–16:00** (its clock), over the sides session's v13 build, data kept (first install 2026-12-14). The owner copied `android/key.properties` into the worktree (L-120); the signer is `fc952658…77de`. Final build SHA-1 `f76981686bb0…`. Seen working: the old settings read in (Tue 22 "lunch from leftovers, every Tuesday"); Adjust's meal rows and Dinner's sheet at 384 dp (dishes, Sides chips, Leftovers with For/when, time); Generate with Dinner = 1 main + 1 side + 1 dessert, cook extra for the next day's lunch; "Another side" ("No other side fits": the samples have one Side), "Remove this dish" (the next day's leftovers lose it too), the sheet scrolls to "Remove the whole meal"; Save and the Plan tab; Each day on its own → Tue 22 → Dinner 3 people (4 servings with the lunch's), Brunch ticked on that day (Tuna melt).
- **Fixed after the check (D-110's note, L-121):** "Cook extra for" a meal that isn't ticked made no meal: now the planner plans it, from the leftovers only (`onlyLeftovers` in `generatePlan`; `PlanEditor.slots` lists it); the storage warning for a side, dessert or drink named the whole meal ("Nothing fits dinner…"): now "No dessert that keeps fits dinner on Fri 25 Dec. …"; the result screen has a thin line between one meal and the next in a day; a ticked meal with nothing of its own says "Planned"; summaries start with a capital.
- **On the phone since 2026-12-21 16:20:56** (the owner said "install"; over the 14:36:51 v12 build, so v12 → v13 ran on the owner's data; first install 2026-12-15 kept). Build SHA-1 `f76981686bb0…`, from `fb4fb97`. **Never install a build without v13 (D-115) on the phone now.**
- **Next:** (1) the owner tries it; (2) their notes (one known: the Sides chips wrap "3" onto a line of its own); (3) merge both branches with the message below once they say it works (`phase-1i-ingredient-picker` first, as the base; see the sides session's block for its own merge message, or use this one for both).
- **Merge message** (for when the owner says it works; this branch carries 1l too):
  "1k + 1l: settings for each meal and sides with their main (D-110, D-115). Each meal (on every day, or one day's) sets its dishes (mains, sides, desserts, drinks), people, time, effort, Must include, Leave out and leftovers; Brunch is a meal; the planner, editor and result screen handle several dishes per meal; recipes list the sides that go with them (schema v13)."

---

## Status as of 2026-12-21 (session "Recipe side pairing suggestions": 1c3 part 1, D-115, schema v13)
- **The owner:** "in the library when clicking on a recipe, i want there to be an option to list what sides/other recipes can potentially go with the meal so when the plan is picking a meal and selects that entree … it knows what sides ought to go with it", plus an "Only these sides" tick. Their answers (scenes): a suggested number of sides on each recipe (default none) that Adjust can override; the list holds recipes and tags; not ticked = mostly the list, now and then another side; the tick wins over Adjust's "purely random". All in **D-115**.
- **Where:** worktree `B:\Personal\Meal-Plan_sides`, branch **`phase-1l-sides`** from `phase-1i-ingredient-picker` at `9d083fd` (D-107's v12). `android/key.properties` and `local.properties` were copied in (git-ignored). **Schema v13**: `recipes.side_count`, `recipes.only_listed_sides`, table `recipe_sides`. Numbers: this session D-115–D-119 and L-125–L-129 (used up to D-115, L-127); "Per-meal planning options" D-110–D-114, L-120–L-124; **1d2 takes the next free schema number (v14 or later).**
- **Code:** `lib/domain/planner/sides.dart` (`pickSides`, `goesWith`, `listShare`), `planner.dart` (`PlannerRecipe.isSide`/`sideCount`/`onlyListedSides`/`goesWithRecipeIds`/`goesWithTagIds`, `isSideCourse`), `recipe_draft.dart` (`SideDraft`, `withSides`, `maxSides`), `tables.dart`/`database.dart` (v13), `recipe_repository.dart` (`setSides`, `watchSideChoices`, `_goesWith`; save and `_deleteParts` handle `recipe_sides`), `recipe_models.dart` (`RecipeDetail.sides`/`goesWith`, `GoesWithItem`, `SideChoices`), `plan_repository.dart` (`plannerRecipes` fills the side fields), `providers.dart` (`sideChoicesProvider`), `lib/features/recipe/sides_parts.dart` (`GoesWithSection`, `showSidesSheet`), `recipe_screen.dart` (the section under Add to plan / Timer), `recipe_editor_screen.dart` (keeps sides as loaded), `common/sheets.dart` (`SheetScaffold.avoidKeyboard`).
- **Not done here, by agreement:** wiring `pickSides` into `generatePlan`, Adjust's switches (use each recipe's number or a custom one; from the list or purely random) and showing sides in a planned meal: **"Per-meal planning options"** does those (worktree `B:\Personal\Meal-Plan_meals`, branch `phase-1k-meal-settings`), merging this branch first. It was sent `pickSides`' signature.
- **Tests: 730** (708 + v12 → v13 migration, 10 domain, 5 recipe-repository, 1 plan-repository, 5 widget; the v11 → v12 test now reads with plain SQL, L-125). Analyze and format clean. **Mutation-checked:** 16 mutations (the tick, `listShare`, `alreadyUsed`, the main as its own side, non-sides in random, the editor keeping sides, the sheet keeping deleted sides, the bump to 1, saving untouched, deleted tags to the planner, de-duplication, `_deleteParts`, Goes with on sides, the keyboard padding twice); 15 caught; the scroll to the search results isn't (the result is in view without it in the test; seen working on the emulator).
- **Checked on the emulator** (2026-12-21 14:58 to 15:14 by its clock; over "Mealparts tab removal"'s v12 build `bea9976c…c701`, so **v12 → v13 ran on real data**, the plan intact, `firstInstallTime` 2026-12-14 22:45:42 kept): Chicken tikka masala's page shows "Goes with · No sides yet."; Pick sides: Crispy roast potatoes picked (None → 1), Done → "Plans add 1 side with it, mostly from these."; search "spag" above the keyboard → Spaghetti aglio e olio added; "Only these sides" → "…only from these."; dark mode; a side's chip opens it, and its page has no Goes with; Back closes and saves. **Fixed from it** (D-115's "After the emulator check", L-127): kinds of side only from course and own tags; the keyboard closing at once. Final build SHA-1 `68238c9e…4d03` is on the emulator; the test sides were cleared; light mode; shut down.
- **Not on the phone** (it has v11; v12 waits for the owner's OK to "Mealparts tab removal"). A v13 build may go there only with the owner's OK, and it includes v12.
- **Next:** (1) the owner's OK to install (v12 + v13 together, from this branch); (2) "Per-meal planning options" wires the sides into planning; (3) the rest of 1c3 (desserts and drinks) only if the owner asks.
- **Merge message** (for `scratch/merge_msg.txt` when this branch merges): "1c3 part 1: sides that go with a recipe (D-115, schema v13). Each recipe has a suggested number of sides, a "Goes with" list of side recipes and tags, and "Only these sides", set from the recipe page's "Pick sides"; pickSides chooses a main's sides for the planner (only the list when ticked, mostly the list otherwise, any side for random). 730 tests."

## Status as of 2026-12-21 (session "Mealparts tab removal": D-107, schema v12)
- **The owner changed their mind about meal parts** ("making a recipe for a sandwich is no different than any other recipe. have mealparts tab is redundant"). **D-107:** schema **v12 drops `recipes.kind`** (L-119); the Library, editor, recipe page, router, providers and planner are back to their pre-1j files (`git checkout de119c0 -- …`), plus `RecipeCard.kcal` kept; the calendar's "+" keeps D-106's layout, without the meal-parts list, and **"Save as a recipe"** in place of "Save as a meal part". D-106 and D-105 are marked as changed by D-107.
- **708 tests** (the v10 → v11 test reads `kind` with plain SQL now; a new v11 → v12 test: a meal part with an ingredient and a log entry becomes a recipe in the Library and `watchCount`; the calendar test saves "as a recipe", finds it under Recent, and its entry says "Open recipe"). Analyze and format clean.
- **Checked on the emulator** (14:29 to 14:32 by its clock): it had the phone's v11 build (SHA-1 `a58a9474…cbb3`); a meal part "Test PBJ" (Lunch) was made there first, then this APK (`bea9976c…c701`) went on with `install -r` (`firstInstallTime` 2026-12-14 22:45:42 kept): **v11 → v12 ran**, the Library is "Recipes" with no switch and shows Test PBJ, its page has Add to plan, Timer and Steps; Plan → Month → Lunch "+" has no meal-parts list; two typed foods → "Save as a recipe" → "Saved “Test PB toast” as a recipe:", the recipe has both ingredients and its nutrition; its entry says "Open recipe". Test data deleted (both recipes, the entries); the emulator is shut down, light mode.
- **On the phone since 2026-12-21 14:36:51** (the owner: "build phone"; `install -r` over the v11 build `a58a9474…cbb3`, signer `fc952658…77de`, the installed `base.apk` SHA-1 `bea9976c…c701` matches, `firstInstallTime` 2026-12-15 00:26:57 kept). **Schema v12 on the phone now: never install a build without v12.** Next: the owner's try (the Library has no Meal parts tab; meal parts they made are recipes; the calendar's "+" → "Save as a recipe"), then meal formulas (D-105). The sides session ("Recipe side pairing suggestions", 1c3) takes **schema v13** and branches from this branch's tip in a worktree; "Per-meal planning options" takes D-110–D-114 and L-120–L-124, the sides session D-115–D-119 and L-125–L-129; **1d2 takes the next free schema number after those.**

## Status as of 2026-12-21 (session "Meal parts" 2: 1j's emulator check)
- **Checked on the emulator** (12:41 to 13:06 by the emulator's clock; APK over the v10 build from 1i, so **v10 → v11 ran on real data**, `firstInstallTime` 2026-12-14 22:45:42 kept): Library's Recipes | Meal parts switch, the empty state, New meal part (Lunch tag, three lines typed, the list with kcal, Save → the page with nutrition and cost, no plan/timer/steps), the Meal parts view's tile ("330 kcal · 23 g protein"); Plan → Month → "+": one tap on a part adds and closes with the snack; Undo works (it must be tapped within the snack's few seconds: two earlier taps came too late and hit what's under it); typed "1 cup milk" with its numbers; Add another; Enter; Save as a meal part ("Cereal and milk", the page says "Not counted: cheerios"); swipe-close shows the snack; ✕ on a chip takes it out; dark mode.
- **Fixed from it** (D-106's "After the emulator check", L-118): no keyboard on opening (it hid the meal parts); the Amount box's width; focus kept after Add another and Enter; Save as a meal part on its own line; "≈ $0.30" held together (`holdUnits`); hints that looked filled in; "Open meal part". Seen again on the rebuilt APK (SHA-1 `a58a9474…cbb3`), light and dark. **707 tests** (the meal-part test extended: no focus at first, focus never drops, the entry's button; the typed test: no-break spaces), analyze and format clean; each fix put back one at a time makes a test fail.
- Test data deleted (both meal parts and their log entries); the emulator is shut down, light mode, the Library on Recipes.
- **On the phone since 2026-12-21 13:22:52** (the owner: "install"; `install -r` over 1i's build, signer `fc952658…77de`, the installed `base.apk` SHA-1 `a58a9474…cbb3` matches, `firstInstallTime` 2026-12-15 00:26:57 kept). **Schema v11 on the phone now: never install a build without v11.** **Next:** the owner's try (Library → Meal parts → New meal part; Plan → Month → a meal's "+": a part in one tap, or type foods with Add another, then Save as a meal part); then meal formulas and the planner (D-105).

## Status as of 2026-12-21 (session "Meal parts", 1j, on `phase-1i-ingredient-picker`)
- **Built (D-106):** schema **v11** (`recipes.kind`, so 1d2 moves to **v12**), the Library's Recipes | Meal parts switch and view, the meal-part editor and page, and the calendar "+" redone like the ingredient pop-up, with Add another and "Save as a meal part". 707 tests pass, analyze clean. Commits on top of `de119c0`: `ce9b670`, `d6ba8d9`, and the session's last commit (the UI and these docs).
- **Not checked on the emulator, not on the phone** (the phone has v10). Before installing: check the Library switch, a new meal part, the calendar "+" (one tap on a part; Add another; Save as a meal part; swipe-close still shows the snack) on the emulator (see "How to check screens"), then ask the owner before installing.
- **Next:** the emulator check above; then the owner's try; then meal formulas and the planner (D-105). Ideas not built: tag a part saved from the calendar with its meal (Lunch), an "Add to today" on a part's page.
- `.claude/settings.local.json` (gitignored) holds the owner's permission rules: they asked that routine commands stop prompting.

## Status as of 2026-12-21 (session "Recipe ingredient entry with nutrition autofill", 1i)

**D-104, D-105, L-115 on `phase-1i-ingredient-picker` (from `phase-3c-weight-graphs` at `06ebf7f`, in `b:\Personal\Meal-Plan_Repo`): the editor's "+ Add ingredient" pop-up, and the owner's own ingredients (schema v10).** The owner: "when adding ingredients to recipe by hand, i want to hit plus button to add ingredient ... can select ingredient from list of previous ingredients and will autofill nutrition ... or if your ingredient is not in that list, you can add it, along with nutrition informtion at a given amount". Asked (scenes): a list with "+" (the old box behind "Type or paste several"), and an optional price. Mid-build they asked for the calendar's "+" to work the same way, for "combinations" (milk and cereal, PB&J) and for meals built from random parts ("a sandwich + 3 different lunch sides"): **D-105** records their answers (Meal parts, a Library view of their own; choices from Library tags; "Meal formula"; the planner mixes formulas in) and the order; **not built yet**. The two other sessions ("Line graphs …", "Sharing meal plans with groups") were told this branch takes **schema v10 (1d2 moves to v11), D-104–D-109, L-115–L-119**; both are idle and committed nothing.
- **Code:** `lib/domain/nutrition/own_food.dart` (`FoodAmount`, `parseFoodAmount`, `OwnFood.toFood`, `priceGrams`, `priceProblem`), `ingredient_suggestions.dart` (`suggestIngredients`, `ingredientLineText`), `food_match.dart` (`useOwnFoods`, `ownFoods`; `_longest` checks own phrases first at each length; `foodById` sees them), `food.dart` (`priced`), `shopping_cost.dart` (`buyingCents` null when not priced); `lib/data/db/tables.dart` (`OwnFoods`, rows `OwnFoodRow`), `database.dart` (v10 step), `own_food_repository.dart` (`publish()` hands them to the matcher and marks the recipe, food-log and shopping tables changed; called at start in `app.dart` and after each change), `recipe_repository.dart` (`ingredientNames()`), `providers.dart` (`ownFoodRepositoryProvider`, `ownFoodsProvider`, `ingredientNamesProvider`); `lib/features/ingredients/` (`ingredient_list.dart`: `IngredientRows`, the editor's list; `ingredient_sheet.dart`: the pop-up, `lineNutrition`, `measuredText`; `own_food_sheet.dart`: "Add its nutrition" and More's form; `own_foods_screen.dart`: More → My ingredients, route `/my-ingredients`). `recipe_editor_screen.dart` only swaps `IngredientsField` for `IngredientRows` (the box stays as its `typed` child).
- **Tests: 705** (683 + the v9 → v10 migration, 16 domain, 3 repository, 2 widget), analyze and format clean. Old editor tests open the box first with `ingredientBox()` (`test/helpers.dart`); `pumpApp` resets the matcher's own foods on tear-down. **Mutation-checked:** 18 mutations; one equivalent (an unpriced food's price per kg is 0 anyway), one missed and fixed ("Add another" clearing the boxes, now asserted); `lib/` copied first and compared afterwards (L-058).
- **Emulator** (2026-12-21 10:35 to 10:45; APK from `fae9e88` over the phone-like build `ed30710`, so **v9 → v10 ran on real data**, `firstInstallTime` 2026-12-14 22:45:42 kept): Perfect Roast Chicken's editor shows the list with each row's kcal; the pop-up's suggestions for "chick" (recipe names first, "Counted as chicken breast"); chickpeas, 1 cup → "≈ 210 kcal · 11 g protein · 4 g fat · 34 g carbs · ≈ $0.60"; "1" chickpea → "can't be weighed"; "kroger protein bar" → "No nutrition … yet" → Add its nutrition (1 bar, 190/20/7/22, $5.99 for 6 bars) → back in the pop-up with its numbers and ≈ $1.00; Add → the row with 190 kcal; swipe → "Removed kroger protein bar" with Undo; closing the editor left the recipe as it was; More → My ingredients in dark mode. **Fixed from it** (D-104's "After the emulator check"): price boxes that looked filled in, "≈" wrapping away from "$0.60", "Your ingredient", the nutrition line's background, More's icon; seen again on the rebuilt APK (SHA-1 `fd1525de…8804`): the form's labels. The test ingredient was deleted; light mode; the emulator is shut down.
- **On the phone since 2026-12-21 10:49:26** (the owner: "build"; `install -r` over `ed30710`'s build, signer `fc952658…77de`, the installed `base.apk` SHA-1 `fd1525de…8804` matches, `firstInstallTime` 2026-12-15 00:26:57 kept). **Schema v10 on the phone now: never install a build without v10** (any build of `phase-3c-weight-graphs` alone can't go on; build from this branch or merge it in).
- **Next:** "Next steps" §0e.

## Status as of 2026-12-21 (session "Line graphs for macros, calories, weight", 3c)

**D-103, L-114 on `phase-3c-weight-graphs`: line graphs for weight, calories, protein, fat and carbs under one Week | Month | 3 mo | Year switch; fat and carb targets.** The owner: "i want the graphs to be line graphs, not bar graphs, and there needs to be some for all macros … so i guess that means setting targets for these as well"; asked, they chose one switch for all charts.
- **Code:** `lib/domain/body/series.dart` (new: `GraphRange`, `weekStart` (moved from the screen), `SeriesPoint`, `seriesPoints`, `averageOver`); `targets.dart` (`Targets.fat`/`carbs`, `BodyProfile.ownFat`/`ownCarbs`/`withoutOwn`, `fatShare`); `charts.dart` (`DayBarChart` → `DayLineChart`, shared axis helpers); `weight_screen.dart` (the switch at the top, `_FoodLineCard` ×4, `_picked` shared by the food charts; `_WeekBar` and `WeightRange` gone); `targets_sheet.dart` (Fat and Carbs boxes, no-break spaces in `targetsText`, L-114). No schema change (still v9; the profile JSON just gains two optional keys).
- **Commits:** `e7e6cac` (the change, 683 tests), then the emulator fixes and these docs.
- **Tests: 683** (678 + 4 domain + 1 widget), analyze and format clean. **Mutation-checked:** 17 mutations (series gaps, weekly middle and average, range edges, the carbs floor, the fat share, the JSON, `hasOwn`, the sheet's fat box, `targetsText`, the shared pick, the switch resetting it, weekly on/off, the fat chart's value, the weight chart's range), all caught; `lib/` copied first and compared afterwards (L-058).
- **Emulator** (2026-12-21 00:30 to 00:38, over `1bea827`, `firstInstallTime` 2026-12-14 22:45:42 kept): the switch at 384 dp; Month: the weight chart, the four lines with their targets (2,450 kcal · 95 g · 80 g fat · 340 g carbs, worked out from the emulator's profile); a tap on fat's peak picked Sun 20 Dec on all four; Week; 3 mo (weekly points, "13–19 Dec · ≈ 750 kcal a day"); the targets sheet with own numbers on (four boxes fit; closed without saving); dark mode. **Fixed from it:** the picked day's line crossed the "Target" label (now painted last); the 3-month line with 2 weekly points was a stub with no dots (dots now while ≤ 31 points); "340 / g carbs" wrapped (L-114). All three seen again on the final build (SHA-1 `b4e5f952…`, signer `fc952658…77de`). Emulator shut down, light mode.
- **On the phone since 2026-12-21 00:40:39** (the owner: "yes, install on phone"; `install -r` over `1bea827`, the installed `base.apk` SHA-1 `b4e5f952…` matches, `firstInstallTime` 2026-12-15 00:26:57 kept; schema v9 as before).
- **Next:** §0d step 3, the owner's try (the try list below is updated), then the merge.

## Status as of 2026-12-20 (session "Graphs and weights", 3c)

**Phase 3c, weight, its daily reminder and graphs (D-102, L-112), built on `phase-3c-weight-graphs` (from `phase-3b-month-calendar` at `3734945`, plus a docs-only merge of `phase-2b-receipts`), in `b:\Personal\Meal-Plan_Repo`; schema v9.** The owner: "do graphs and weight now". Their answers (D-102): the unit is theirs to pick (lb or kg, default lb), the reminder at 7:30 am, the graphs on a page in More, targets worked out by the app. The two calendar sessions were told by message: this branch takes **schema v9** (1d2 moves to v10), **D-102 on** and **L-112 on**.
- **Where things are:** `lib/domain/body/` (`weight.dart`: units, `parseWeight`, `weighInTimes`, ids; `trend.dart`: `weightTrend`, `weeklyChange`; `targets.dart`: `BodyProfile`, `targetsFor`), `lib/data/repositories/weight_repository.dart` (one live row a day, `WeightChange` for Undo) and `settings_repository.dart` (`weight_unit`, `weigh_in_at`, `body_profile`), `lib/services/weigh_in_alerts.dart` (the only scheduler of weigh-in notifications), `weigh_in_buttons.dart` (the answer typed in the notification, in the plugin's engine) and `notification_buttons.dart` (every button's entry point now: weigh-in or timer), `lib/features/weight/` (`weight_screen.dart`, `weight_sheet.dart`, `targets_sheet.dart`, `charts.dart`, `weight_providers.dart`). The Month view's day: `DayWeight` and `DayTotals(targets:)` in `calendar_screen.dart`; `rangeLogProvider` (any days) in `calendar_providers.dart`, which `monthLogProvider` now uses.
- **Tests: 678** (652 + the v8 → v9 migration, 12 domain, 7 repository and typed-answer, 5 widget), analyze and format clean. **Mutation-checked:** 26 mutations over the domain, the repository, the typed answer, the providers, the page, the sheet, the Month view and `app.dart`; 24 caught at first, the 2 others (an answer before today's reminder time; the sheet's lb/kg switch saving the setting) got tests and were caught on the rerun. `lib/` was copied first and compared afterwards (L-058).
- **Emulator** (2026-12-20 23:40 to 2026-12-21 00:06; APK from `3c32552` over the phone's `80989da`, so v8 → v9 ran on real data, `firstInstallTime` 2026-12-14 22:45:42 kept; then the fixed build, SHA-1 `52a5813e…68f3`): the More row; the empty page; the weight sheet above the number keyboard, Save, Undo, Delete; the reminder time (12-hour picker, typed in); **the reminder for real, twice:** it rang on the minute, with the app swiped from Recents (11:50 pm) and with it in the background (12:04 am); "Enter weight" → "abc" / "17x" gave "Couldn't read "…". Type a number, like 172.4."; 171.8 and 171.4 were saved, the open page showed them at once; no reminder is set for a day already weighed, the next 14 days are; the targets sheet (2004, 5 ft 10 in, male, on your feet some → ≈ 2,450 kcal · 95 g, checked by hand), its dashed "Target" lines on both bar charts and "Target ≈ …" under a day's calories on Plan → Month; Month's "Weight" row (5 past days typed there, "Saved 172.3 lb for yesterday" with Undo); the chart with 6 dots, the trend line and a tapped dot's readout; dark mode. **Fixed from it** (the commit after `3c32552`): the answered reminder stayed in the shade (L-113; "Saved"/"Couldn't read" now replace it); "3 months" wrapped onto two lines ("3 mo"); the sheet now selects the number already there; the targets sheet's inches box had no label ("Feet", "Inches") and the year took 7 digits (4 at most). All seen again on the fixed build. The emulator's keyboard showed letters, not digits, in the second half (also in Flutter's own time picker), the keyboard app's doing, not the code's. The reminder time was set back to 7:30 am and the emulator shut down.
- **For the owner, not changed (D-102):** the trend lags a falling weight in the first days (6 days from 173.5 to 171.4 lb: trend 173.0), as the 10 %-a-day smoothing does; and on "Month" a week of weigh-ins sits at the right edge of the 30 days.
- **On the phone since 2026-12-21 00:10:44** (the owner: "build phone"; `1bea827`, `install -r` over `80989da`, the installed `base.apk` SHA-1 `52a5813e…68f3` matches, signer `fc952658…77de`, `firstInstallTime` 2026-12-15 00:26:57 kept). **Schema v9 on the phone now: never install a build without v9** (the calendar session's v8 builds can't go on; merge this branch into theirs first, or build from here).
- **Next:** "Next steps" §0d step 3: the owner's try, then their OK and the merge.

## Status as of 2026-12-20 (session "Calendar view in plan", D-101)

**The calendar is now the Plan tab's Month view (D-101, L-111), `80989da` on `phase-3b-month-calendar`, 652 tests, analyze clean; checked on the emulator; on the phone since 2026-12-20 19:03:59** (the owner: "install"; `install -r`, the installed `base.apk` SHA-1 `bd654231…3082` matches, `firstInstallTime` 2026-12-15 00:26:57 kept; schema v8 as before). The owner, from a session started in `b:\Personal\Meal-Plan_Repo`: "add calendar as selectable view in plan. also, have we done weight stuff or graph stuff yet?" (answered: no, that's 3c, next after 3b; D-063, D-090). The 3b session was told and kept off the worktree meanwhile.
- **What changed:** Plan's app bar reads "Meal plan [Period | Month]" (`_PlanTitle`, a `SegmentedButton<PlanView>`; `planViewProvider` in `plan_providers.dart`, kept while the app runs, starts on Period). Month shows `CalendarView` (the old `CalendarScreen`'s body; `CalendarTodayButton` in the bar). "Plan meals" is hidden in Month (`home_shell.dart`, `planMonth`): it covered the "+" buttons. More → Calendar and the `/calendar` route are gone; More keeps Meal times.
- **Tests:** the calendar and meal-times tests open it with `openMonth` (`test/helpers.dart`); a new test walks the switch (Period → Month → next month → Today → Shopping and back → More has no Calendar → Period); the padding test now checks the list ends above the `NavigationBar` (24 dp in a tab). Mutation: putting "Plan meals" back in Month fails the new test.
- **Emulator** (2026-12-20 18:44, APK from `80989da`, SHA-1 `bd654231…3082`, signer `fc952658…77de`, `install -r` over `341c51a`, `firstInstallTime` 2026-12-14 22:45:42 kept): "Meal plan", the switch and ⋮ fit at 1080×2340 with room left; Month with "Today" in the bar too; Today brings back December; the last meal (Snack +) clears the tab bar; dark mode fine; back to light mode. The emulator was shut down afterwards.
- **Next:** the owner's try (told: Plan tab → "Month" at the top, "Period" to go back; Calendar left More. Then §0c steps 3 and 4 (the try list and merge message below are updated).

## Status as of 2026-12-20 (3b session 1, worktree `B:\Personal\Meal-Plan_3b`)

**Phase 3b, the month calendar and food log (D-090), and meal times with reminders (D-091), are built on `phase-3b-month-calendar` (schema v8); checked on the emulator; `341c51a` (with the timer fix), 651 tests; on the phone since 2026-12-20 18:30:41.** Called "3b session 1" so its numbers don't clash with the receipts session's (session 32 ran at the same time in `b:\Personal\Meal-Plan_Repo`).
- **What the owner asked:** "there should also be a monthly calendar view that has all the tracking stuff, like meals eaten, macros for the day" (answers in D-090: the plan counts as eaten; off-plan snacks, dining hall, packaged food and unplanned cooking; meals first, weight later (3c); a page of its own under More for now). Then reminders to start cooking, prep ahead, thaw and preheat, from usual meal times they can change (D-091).
- **Commits:** `a93514d` domain and schema v8 (`food_log`); `be2790c` the repository; `e7595b6` the Calendar screen; `c5c4bc4` D-090/D-091; `478f803` meal times and reminders (`meal_times` table, `LocalMealAlerts`); `ec5b51a` and `a7f0bf7` merges of `phase-2b-receipts` (up to `2264bf9`); `794974c` fixes from the emulator check (L-100 to L-102).
- **Where things are:** `lib/domain/log/` (day logs, typed food), `lib/domain/reminders/meal_reminders.dart`, `lib/data/repositories/food_log_repository.dart` and `meal_time_repository.dart`, `lib/features/calendar/` (screens, sheets, providers), `lib/services/meal_alerts.dart` (wired in `main.dart`; `local_timer_alerts.dart` got `onOtherTap`/`openedFrom` so a meal reminder's tap opens its recipe). Past planned meals get a `food_log` row when the app starts (`keepPastMeals`), so later recipe edits don't change history.
- **Checked on the emulator** (release build over the session-31 receipts build, so v7 → v8 ran on real data): More → Calendar and Meal times; the month with past days' calories, planned days in italics and the shopping cart; typing "2 eggs" (140 kcal estimated), ½ serving, Skipped and back; the time sheet; Meal times' "Coming up" (thaw 8 pm, prep ahead 9 pm, start 10 min ahead); **a real start reminder fired at 6:15 pm and tapping it opened the recipe.** Fixed from it: the pages ran under the navigation buttons (L-100); "Start cooking at" fell back to 30 min once the reminder had passed (L-101); leftovers looked like a dish to cook (the line now says "Leftovers"); the numbers form showed 12.56 g. **Not seen:** dark mode, and the fixes themselves (tests only; the emulator still has `ec5b51a`).
- **Emulator test data changed:** today's (Sun 20) lunch got Spaghetti aglio e olio with a start time of 6:25 pm, breakfast got "2 eggs".
- **Then:** merged the timer fix (`65d61c8`, D-100, L-110; `packages/timer_ring`, run `flutter pub get`) as `341c51a`, 651 tests. **APK built from `341c51a`** (96.8 MB, SHA-1 `d0c7a6eb…5722`, signer `fc952658…77de`), installed on the emulator (`firstInstallTime` 2026-12-14 22:45:42 kept): the Calendar now ends above the navigation buttons and today's chicken reads "Leftovers · 1 serving · 520 kcal". The owner said "install": **on the phone since 2026-12-20 18:30:41** (`install -r`; the installed `base.apk` SHA-1 matches; `firstInstallTime` 2026-12-15 00:26:57 kept). **The phone has schema v8 now: never install a build without it there** (the receipts and timer sessions were told). Next: §0c step 3, the owner's try.
- **Next:** see "Next steps" §0c (step 1 is done up to `341c51a`).

## Status as of 2026-12-20 (session 33)

**Session 33: the timer's ring on vibrate (D-060's bug) fixed, on `phase-2b-receipts`, as `65d61c8` (D-100, L-110); 598 tests, analyze clean.** The owner: "can we fix the timer vibrates no ring issue". A finished timer's sound was its notification's own, which the phone's One UI mutes on vibrate. Now the local plugin `packages/timer_ring` (Java) sets an exact alarm next to each timer's "Time's up" notification, and at that moment a foreground service plays the alarm sound (`USAGE_ALARM`) and vibrates for as long as that notification shows; the notification is silent, on the new channel `timer_done`. Code: `packages/timer_ring/android/src/main/java/com/personal/timer_ring/` (`Rings`: the alarms and their SharedPreferences; `TimerRingReceiver`; `TimerRingService`; `TimerRingPlugin`), `lib/services/local_timer_alerts.dart` (`_ring`, `_noRing`, `ringChannel`). The release APK builds; its manifest has the service (`systemExempted|mediaPlayback`) and FOREGROUND_SERVICE, FOREGROUND_SERVICE_SYSTEM_EXEMPTED and FOREGROUND_SERVICE_MEDIA_PLAYBACK.
- **The emulator has the calendar session's schema v8 build**, so this branch's v7 APK can't go there (a downgrade). For the emulator check, a throwaway build (`phase-3b-month-calendar` at `ec5b51a` + the fix cherry-picked, in a detached worktree in the session's scratch folder, pruned afterwards; signer `fc952658…77de`; `install -r`, `firstInstallTime` kept) was used instead, then the calendar session's own APK put back. **All passed** (2026-12-20, about 18:19 to 18:24). The ringer was set with `adb shell cmd audio set-ringer-mode VIBRATE` (or `SILENT`, `NORMAL`; back on NORMAL at the end).
  - **On vibrate**, a 1-min timer with the app in the background: the ring's exact alarm was set for the timer's end (`dumpsys alarm`: `*walarm*:com.personal.timer_ring.RING`, an alarm clock). At the end a `MediaPlayer` with `USAGE_ALARM` played (`dumpsys audio`), `TimerRingService` ran in the foreground with type `0x400` (systemExempted), and "Time's up" was on channel `timer_done` with no sound. "Timer ringing" sat in the shade's Silent section. The first ring started 3.4 s after the end (probably the service's cold start); the second was on the second.
  - Opening the shade (quick settings, then the notification list): **it kept ringing**.
  - **+1 min on the notification:** the ring stopped and the service ended at once; the button's engine set the next ring (so the plugin works there), which rang a minute later.
  - **Stop in the app:** the ring, the service and both notifications were gone.
  - **✕ on a running 3-min timer:** its ring alarm was cancelled at the same moment (`dumpsys alarm`'s history: `alarm_cancelled`).
  - **On silent:** it rang on time with alarm usage; **Stop on the notification** ended it all.
  - Reading `dumpsys alarm`: `grep -c 'timer_ring.RING'` also counts the history of fired and cancelled alarms; read the `origWhen` lines for what's waiting.
- **On the phone since 2026-12-20 18:30:41, through the calendar build:** the calendar session installed `phase-3b-month-calendar` at `341c51a` (which merges `65d61c8`; schema **v8**, the owner agreed). **The phone is on schema v8 now: never install a build of `phase-2b-receipts` alone (v7) there;** to try anything on the phone, build from `phase-3b-month-calendar` or merge into it first. The calendar session ("Calendar functionality requirements recap", worktree `B:\Personal\Meal-Plan_3b`) was told the fix is on `phase-2b-receipts` and will merge it before its v8 install on the phone.
- **Next:** the owner tries it on the phone (already installed) with the ringer on vibrate, and on silent (it should ring at alarm volume until Stop; opening the shade no longer stops it). If it still only vibrates: `adb logcat -s TimerRing` and `dumpsys activity services com.personal.meal_planner` while it should ring (D-100's "Revisit if").

**Session 32: the owner's first real receipts, and the Pantry's chips, search and one row per food (D-088, D-089, L-099), on `phase-2b-receipts`; committed and pushed as `c4cdc54`; on the phone since 2026-12-20 17:36:03, not seen on the emulator.** The owner asked for the pantry to be "searchable by category" (place and food group) and why a Kroger receipt's "KROGER 2% RF MILK" became "rf milk", and what happens to brands ("multiple entries, even though it is essentially the same milk"). They answered (AskUserQuestion): the same food bought twice is **one row**, and **yes, copy the receipts' text** (pulled over USB to `B:\Personal\MealPlanner_Receipts\receipts\`: a Lowe's hardware receipt, 10 Oct, and a Kroger one, 18 items, 18 Dec; the owner then unplugged the phone).
- **Receipts (D-088, L-099):** the real Kroger receipt had lost 3 of 18 items (the tax letter B read as 8), both weights (Kroger's "0.56 (0.57) lb @ 0.99 /1b") and most names. Now all 18 items and their weights are read, and the names come out as 2% milk, mozzarella cheese, shredded cheese, 80/20 beef patties, spreadable butter, yellow onion, chives, asparagus, eggs, potatoes, white hamburger buns. Brands the lists don't know are dropped from the front when the rest is a known food. Lowe's and Home Depot lines start as Not food. Still asked about: the two horseradishes and "fries".
- **Pantry (D-089):** chips for Fridge, Freezer and Cupboard and for the food groups present (the shopping aisles; "Cans, jars & dry", "Spices & baking"); a search button in the title bar; "Nothing like that at home" / Show everything; the same name in the same place is one row ("2 gallons", "Keeps until about Sat 19 · first of 2"); a swipe takes the first, a tap lists each. No schema change.
- **Tests: 593** (582 + the real receipt and its rules 4, pantry groups 5, widget tests 2), analyze and format clean. **No mutation check this time** and **not seen on the emulator.** **On the phone since 2026-12-20 17:36:03** (the owner: "phone plugged in"; APK SHA-1 `ae7a84ac…9c7c`, the installed `base.apk` matches; signer `fc952658…77de`; `install -r`, `firstInstallTime` 2026-12-15 00:26:57 kept; still schema v7).
- **Another session** ("Calendar functionality requirements recap") started Phase 3b in the worktree `B:\Personal\Meal-Plan_3b` (branch `phase-3b-month-calendar`, from `f812c34`). Agreed by message: **it takes schema v8** (1d2 moves to v9), D-090 to D-099 and L-100 to L-109; this folder keeps D-088, D-089, L-099 and L-110 on. It merges `phase-2b-receipts` in before any phone install, and both ask before driving the emulator or the phone.
- **Then (same session):** the owner said the old names hadn't changed and the chips looked cluttered ("similar in filtering to library tab"). Added: names from earlier receipts read again once at start (D-088 amended; the app's guesses were remembered as answers, so this also fixes the next receipt), and the Library's filter pattern on the Pantry (D-089 amended). Then "i dont think brand names should be included...": horseradish and fries known, the re-read takes any reading without shorthand (D-088 amended again, `receiptReadingVersion` 3, **596 tests**, `92f9e7b`, **on the phone since 2026-12-20 17:57:51**, SHA-1 `4e256497…ffca` matches). The 3b session merged `phase-2b-receipts` up to `86234ba` into its branch and was told to merge `92f9e7b` too before installing. Before that: **595 tests, `ec1e7ca`, pushed; the APK is built (SHA-1 `5a57ec6e…8b`, signer checked) and **on the phone since 2026-12-20 17:49:50** (the owner: "phone in"; installed `base.apk` SHA-1 matches; `firstInstallTime` 2026-12-15 00:26:57 kept).**
- **Next:** (1) the owner's reaction on the phone (ask for a screenshot of anything that looks off, L-031); the emulator check of the chips at 384 dp, the search, a grouped row and dark mode was skipped; (2) tell the owner, as scenes: filter by Fridge or Dairy, search "chee", two milks as one row; that new receipts read cleaner names; that items saved before keep their old names ("rf milk") until used up, since the sheet can't rename (offered; not answered yet); (3) more receipts → pull and compare again (§0b step 6).

## Status as of 2026-12-18 (session 30)

**Sessions 29 and 30: receipt scanning (2b), built on `phase-2b-receipts` (from `phase-2a-pantry`); not on the phone yet.** Session 29 (the owner: "start working on receipt scanning", 2026-12-17 23:45) committed part 1 (`95ecd5e`: ML Kit, rows, the rules, 22 tests) and wrote part 2, then hit the usage limit at 00:04 with nothing documented and two compile errors (L-098). Session 30 (the owner: "continue with receipt scanning", then "you can also check previous session. i dont remember if it updated progress") checked session 29's transcript (no owner decisions in it), finished part 2 and wrote D-066, D-067, L-097 and L-098. Part 2 adds: **schema v7** (receipts, their lines as the price history, remembered answers per store), the review screen, "Scan a receipt" in the Pantry's "+", saving into the pantry with Undo, and the text of every scan kept in a file for calibrating (D-068). **Committed and pushed as `63df36d`; 582 tests, analyze clean, 58 mutations all caught.** The owner then asked for a stopping point and a hand-off, so **nothing of part 2 has been built, run on the emulator or installed**: the phone still has the pantry build (schema v6), and the emulator too (session 28's). **Next: "Next steps" §0b step 4 (the emulator), then step 5 (the phone, schema v7: ask first).** Still open from before: the owner's try of the pantry and their OK for `main` (§1, §0 step 10). A second session named "Receipt scanning" was open and idle all through session 30 (started by the owner, never messaged, made no commits): if two are open again, ask the owner which one works here (L-086).

## Status as of 2026-12-17 (session 28)

**Session 28: the pantry (2a) is built and checked on the emulator; next is the phone.** Branch **`phase-2a-pantry`** (pushed), last code commit **`1dcc907`**, **537 tests**, analyze clean, every new branch mutation-checked. On screen now: the shopping list leaves out what the pantry has ("You probably have"), the Pantry tab (sections, swipes, the item's sheet), its "+" (typing, and chips from the shopping list), the More tab's "Count meals as made", and Made taking food off the pantry. The emulator check (§0 step 8) found six things, all fixed and rechecked (D-065's "After the emulator check"): chips carrying a recipe's spoonfuls, dates in January without their month, "8" eggs next to "6 at home", the snack's wording, and chips moving under the finger (twice). **On the phone since 2026-12-17 23:40:53** (the owner: "plugged in. update", after being told about v6; signer `fc952658…77de`, `install -r`, `firstInstallTime` 2026-12-15 00:26:57 kept, the installed `base.apk`'s SHA-1 is `80a36f05…8337`, the same as the APK). **The phone is on schema v6 now: never install a build without it** (no more builds of `combined-1c4-1f-1h` alone). The owner: "good enough for now. document lessons" (lessons L-094 to L-096). Next: ask whether the pantry works for them and whether `main` can take the combined build and then the pantry (§1, then §0 step 10); then 2b, receipt scanning, on their receipts.

### Status as of session 27

**Session 27: Phase 2 started, the pantry first (2a; D-064, D-065, L-091, L-092).** The owner asked how quickly receipt scanning could be built, non-food items ignored. They have no receipts yet (Kroger and Publix most often, "but literally anywhere"; they'll collect some) and left the order to Claude: **the pantry first (2a), receipt scanning next (2b)**, on the owner's real receipts. Their answers (as scenes): they add pantry items themselves (ticking the list doesn't); food comes off when a meal is marked Made, plus a setting to count meals as made automatically; what the pantry has moves to "You probably have" on the list, only if it keeps until the meal. **Branch `phase-2a-pantry`** (from `combined-1c4-1f-1h` at `4a6abad`), **`51ebdcf`**: schema **v6**, the domain, the repository and their tests (part 1). **Nothing on screen yet**, nothing built or installed: the phone still has the combined build (v5). Another session ("Meal and health tracking calendar", D-063) shares this folder: it's done here and takes D-090+/L-100+ if it writes more. **Asked the owner whether the combined build can become `main` ("lock in"); they asked what that means, were told, and haven't answered yet.** Next: "Next steps" §0.

**Session 26: an idea added to the plan, nothing built (D-063).** The owner asked to add "a way for people to track eating and health" to the plan, "but not implement yet". They named: a calendar of past meals with macros per meal and day, a weight graph with a daily reminder, adding food eaten off the plan, shopping days on the calendar, and a start or finish time for a meal with a notification. Since they said they don't know what such tracking should include, Claude proposed the rest (D-063). In PLAN.md: meal times and "start cooking" reminders go in **1e**; Phase 3 is now **3a** (leftovers, as before), **3b** (the month calendar and a food log where the plan counts as eaten) and **3c** (weight, its reminder and graphs). D-063 lists six questions to ask the owner before building it. The code, the branch's build and the phone are unchanged, and "Next steps" §1 still stands: the owner's reaction to D-062, then their OK and the fast-forward.

**Session 25: the owner's second change, the Adjust screen (D-062).** "next, i want you to change set each day as its own, so either set all at once or individually"; asked which settings stay shared, they answered "meals, people, time, effort, must include, leave out, should all be day specific only when that option checked, and the rest still apply to whole week". Built on `combined-1c4-1f-1h` as **`a43da9d`**: Adjust starts with **"All days at once" | "Each day on its own"** and shows one or the other; a day's sheet gained People, Must include and Leave out; Leftovers, Variety and the two switches stay for the whole plan. **491 tests**, analyze clean, 17 mutations caught, checked on the emulator. **On the phone since 2026-12-17 21:42:29** (the owner plugged it in; signer `fc952658…77de`, `install -r`, `firstInstallTime` 2026-12-15 00:26:57 kept, the installed `base.apk`'s SHA-1 is `2782fdca…`). Next: the owner's reaction ("Next steps" §1, item 3).

**Session 24: the owner's first change to the combined build (D-061).** "for the meal plan tab, days of the period need to be better/more obviously separated from eachother -- maybe each day gets its own colored section. maybe also each day is a little bigger/darker font?" (their words; "first thing", so more changes may follow). Built on `combined-1c4-1f-1h` as **`7195bbc`**: each day is a rounded tinted block with a gap between days, today's in the theme colour, bigger and heavier headings, dish cards lighter than their block. **483 tests**, analyze clean, checked on the emulator in light and dark mode and with a drag. **On the phone since 2026-12-17 18:10:01** (the owner: "install on phone"; APK SHA-1 `478e7f81…`, the installed `base.apk` matches; `firstInstallTime` 2026-12-15 00:26:57 kept). Next: the owner's reaction to the day blocks, and any further changes ("Next steps" §1, item 3).

**Before that, session 23: one session again (D-059).** The owner: "i am only gonna run one session for a bit. i want to get things on my phone soon, so finish running your necessary checks … and get ready to build on my phone". This session (in `b:\Personal\Meal-Plan_Repo`) now owns 1c4, 1f and 1h. They're combined on the branch **`combined-1c4-1f-1h`** (pushed): `main` (`126f2b0`) plus three `--no-ff` merges, `7dd6edb` (1c4), `e40c5f2` (1f) and `b1fe738` (1h part 1). **482 tests pass**, and `flutter analyze` is clean. Everything was checked on the emulator in session 23 and passed. **On the phone since 2026-12-17 17:31:46** (the APK from `b1fe738`, SHA-1 `a617f192…`, signer `fc952658…77de`; `install -r`, `firstInstallTime` 2026-12-15 00:26:57 kept; **the phone is on schema v5 now**; USE_EXACT_ALARM granted, POST_NOTIFICATIONS not yet: the first timer asks). **The owner tried it the same evening** (D-060): everything they tried works. Their notes are for later, not to fix yet: a timer only vibrated on a phone set to vibrate (a bug), produce costs look too low, and the settings screen's layout should change. The screen staying on isn't tested yet. **Next: the owner's OK to make it `main`** (asked at the end of session 23), then the fast-forward ("Next steps" §1, item 4).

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
| 1c4. Plan tab and settings, from the owner's try of 1c2 | **Merged into `combined-1c4-1f-1h` as `7dd6edb`** (D-052 to D-058; branch `phase-1c4-plan-tweaks`, sessions 18 to 21). Checked on the emulator in sessions 20 and 21, and again on the combined build in session 23. 337 tests on its own. On the phone since 2026-12-17; the owner's try went well (D-060). **Session 24:** the day blocks on the Plan tab (D-061, `7195bbc` on the combined branch, 483 tests), on the phone since 18:10. **Session 25:** Adjust's "All days at once" or "Each day on its own" (D-062, `a43da9d`, 491 tests), checked on the emulator, on the phone since 21:42. Waiting for the OK to fast-forward. |
| 1f. Timers | **Merged into `combined-1c4-1f-1h` as `e40c5f2`** (D-070 to D-072; branch `phase-1f-timers`, worktree `B:\Personal\Meal-Plan_1f`). Its whole emulator checklist passed (half in session 21 on its own build, the rest in session 23 on the combined build, including `adb reboot` with a timer running). 360 tests on its own. On the phone since 2026-12-17; timers work for the owner, but on vibrate a finished timer only vibrated (D-060, to fix later). No Cook mode switch (D-072). No schema change. |
| 1h. Nutrition and cost estimates | **Part 1 merged into `combined-1c4-1f-1h` as `b1fe738`** (D-080 to D-086; branch `phase-1h-nutrition-cost`, worktree `B:\Personal\Meal-Plan_1h`): the estimator and food table, the recipe page, a recipe's own numbers (**schema v5**), protein and cost on Library tiles, the shopping list's total. Step 5's tests were written in session 23 (`b56db4a`, 421 tests on its own). First seen on a device in session 23 (emulator): all fine. On the phone since 2026-12-17: the owner finds produce costs too low (D-060, later). **Part 2** (the Plan tab's day totals, targets in the settings, the planner aiming for them) comes after the fast-forward, on its own branch ("Phase 1h" below, item 6). |
| 2a. Pantry | **Built and checked on the emulator, on `phase-2a-pantry`** (D-064, D-065; sessions 27 and 28). Schema v6 (`51ebdcf`), the shopping list's "You probably have" (`9bfd953`), the Pantry tab, its "+" and the More tab's switch (`cc8dacc`), real-data and mutation checks (`8554634`), the emulator's fixes (`750227a`, `d70b7ce`, `1dcc907`). 537 tests. **On the phone since 2026-12-17 23:40:53** (schema v6). Next: the owner's try, then the merge (§0 step 10). |
| 2b. Receipt scanning | **Built on `phase-2b-receipts`, not yet on a device** (D-066 to D-068; sessions 29 and 30). Part 1 `95ecd5e` (ML Kit, rows, rules), part 2 `63df36d` (schema v7, the review, saving, the text log). 582 tests. Next: the emulator, the phone, then calibration on the owner's receipts (§0b). |
| 3c. Weight and graphs | **Built on `phase-3c-weight-graphs`** (D-102; from `phase-3b-month-calendar`): schema v9 (`weight_log`), More → Weight and graphs, the 7:30 am reminder answered in the notification, targets, the Month view's weight. 678 tests. Next: §0d. |
| 1d2. Shop for recipes | Planned, next after 1h part 2 or before it (ask the owner): a recipe's own shopping list, "Shop for these" from the Library's selection, the Shopping tab showing a period's list or everything (D-052 item 2, D-053 item 1). **Schema v10** (v5 is 1h's, v6 the pantry's, v7 the receipts', v8 the calendar's, v9 weight's), with the `step(N)` pattern (L-087). |
| 1c3 | Planned (D-039, D-052): sides/desserts/drinks. |
| 1e, 1g, 2c–5 | Not started. Proposed order (D-053, to confirm with the owner): 1d2 → 1c3 → 1e → 1g → Phase 2 → Phase 3 (with a month calendar and history, D-053) → … → Phase 5 (sharing). |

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

### Done in sessions 29 and 30 (2b, receipt scanning: parts 1 and 2; D-066, D-067, L-097, L-098)
Session 29 (2026-12-17 23:45 to 00:04, transcript `a68dc69f-….jsonl`): the owner said only "start working on receipt scanning". `ListAgents`: every other session idle. Branch `phase-2b-receipts` from `phase-2a-pantry` (receipts save into the pantry, which isn't merged yet).
- **`95ecd5e`, part 1** (pushed): the packages (D-066), R8's `-dontwarn` lines (L-097; the release APK built, 94.8 MB, signer `fc952658…77de`, no camera permission), and `lib/domain/receipts/`: `receipt_ocr.dart` (`OcrLine`, `OcrPage`, JSON), `receipt_rows.dart` (`rowsOf`, `rowsOfPages`, `ReceiptRow`), `receipt_parser.dart` (`ReceiptItem`, `ReceiptDraft`, `ReceiptParser`, `RuleReceiptParser`, `receiptStores`, `storeIn`, `dateIn`), `receipt_words.dart` (abbreviations, brands, selling words, `receiptNotFood`), `receipt_match.dart` (`ReceiptKind`, `ReceiptGuess`, `ReceiptAnswer`, `receiptTextKey`, `readReceiptText`, `guessItem`). `test/domain/receipts_test.dart`: 22 tests on made-up Kroger-like and Publix-like receipts (said so in the file), with near misses for every rule that drops a line. The web had no real receipt layouts to read (only receipt-generator sites).
- **Part 2, written, uncommitted when the usage limit hit:** schema v7 (`tables.dart`, `database.dart` step 7, the snapshot `drift_schemas/drift_schema_v7.json`, `test/generated_migrations/schema_v7.dart`, the test "v6 → v7 adds receipts, and keeps the pantry and settings"), `lib/domain/receipts/receipt_review.dart` (`ReviewedLine`, `ReviewedReceipt`, `unreadCents`), `lib/data/repositories/receipt_repository.dart` (`answers(store)`, `save`, `undo`, `SavedReceipt`; `receiptRepositoryProvider`), `PantryRepository.addItem(addedOn:)` and `typedItem`, `test/data/receipt_repository_test.dart` (5), `lib/services/receipt_scanner.dart`, `lib/features/receipts/receipt_providers.dart` (`receiptScannerProvider`, `scanReceiptInteractive`) and `receipt_screen.dart` (two compile errors: `Paths.receipt` and `GoRouterHelper`).

Session 30 (2026-12-18): read session 29's transcript (its own messages, and the owner's: only the one above), checked that the generated `database.g.dart` and the v7 snapshot match the tables (regenerated: identical), then:
- **Finished part 2:** the route `Paths.receipt` (`/receipt`, the photos as `extra`); "Scan a receipt" at the top of the Pantry's "+" sheet (`_scan`: takes the scanner, router and messenger, closes the sheet, then scans); the empty Pantry says "Tap + to add what you have at home, or to scan a receipt."; the review's ✕ and Back ask "Leave without saving?" only after a change (`_changed`, `_onBack`, as the recipe editor); a line's field starts selected; `receiptAmount` shows a scale's weight as printed ("2.31 lb", not "2⅓ lb", which opening the line would have saved as 2.333).
- **Tests:** `test/features/receipts_test.dart` (6, with `FakeScanner`, which lays rows out as ML Kit does: the names as one column, the prices as another): the whole path from the "+" with Undo; answers remembered on the next receipt; food / not food / skip and the shopping list's chips; leaving, the store sheet; lines missing; backing out, "No prices found" → Scan again, a scanner that fails. Two unit tests for the review (`unreadCents`'s $1 and 5%, `answered`). 571 tests at that point.
- **The text log (D-068):** `lib/services/receipt_text_log.dart` (`ReceiptTextLog`, `FileReceiptTextLog`: `getExternalStorageDirectory()/receipts/<yyyyMMdd-HHmmss>.json`), `receiptTextLogProvider` in `receipt_providers.dart`; `_read()` keeps the text right after reading, before the parse (so "No prices found" ones too). `_read()` now takes the scanner, the log, the repository and the time before its first wait, and checks `mounted` after each: backing out during "Reading the receipt…" used `ref` after dispose. Tests: `FakeScanner` also records what's kept; a 7th widget test leaves while it reads (`hold`). **Not yet seen on a device:** that the file appears and `adb pull` can read `/sdcard/Android/data/…` on Android 16.
- **Mutation check** (L-044; `lib/` copied to the scratchpad first and compared afterwards, L-058; the script is gone with the scratchpad, L-083, but it's the same kind as session 19's): 58 mutations over the screen, the "+" sheet, the repository, the review and part 1's rules. The first run caught 46; the 9 misses were all part 1's rules with no test (the store read from an item row, "3 @ 2/5.00", a weight in a name read as a price, a stray mark as a name, the longest shopping list name, a food bought by the piece, the food table, the aisle fallback, store brands of several words) and one mutation of mine didn't compile. 8 tests added (`receipts_test.dart`'s groups "more rules" and "more of what each line is"); the second run caught all 12 (the 9, the redone one, and two for the text log and the `mounted` guard).
- Seen on the way, not fixed (1h's matching, not 2b's): "tortilla chips" matches 1h's food "flour tortilla" (`matchFood`), so its cost and macros are a tortilla's.
- **`63df36d`**, pushed: everything above plus D-066 to D-068 and L-097, L-098. **582 tests**, analyze clean, format clean. No APK built from part 2 (part 1's built in session 29). The made-up receipt for the emulator is `scratch/receipt_kroger_like.jpg` (drawn by `scratch/make_receipt.py`: a white strip turned 2° on a dark background, Courier; its lines add up to its subtotal, $31.71).

### Done in session 28 (Phase 2a, the pantry, parts 2 and 3: the shopping list, the Pantry tab, its "+", the switch; the emulator; the phone; D-065 amended, L-092 to L-096, L-041 and L-058 extended)
The owner: "continue pantry i think (continuation of last session at least)", then "progress?" (told where things stand) and "sounds good". `ListAgents`: every other session idle.
- **`eccbbe5`, L-092 fixed:** `RecipeRepository.watchLibrary` orders by `createdAt`, then `r.rowId` (drift's `RowIdExtension`), both descending. Proven: the two files passed 5 runs of 5; without the tie-breaker 4 of 5 failed.
- **`9bfd953`, the shopping list uses the pantry (§0 step 2):**
  - `shoppingRowsProvider` watches `pantryItemsProvider` and, when the period starts after today, `shoppingSourcesProvider(PlanPeriod(today, start − 1))` as `before`; `pantryCover` over the planned lines that aren't staples.
  - `ShoppingRow.cover` (a `PantryCover`), `atHome` (planned, not a staple, `CoverKind.full`), `probablyHave` (staple or at home). `ShoppingRows.staples` = "You probably have" = `probablyHave` rows, so they leave the count, the cost and the shared text. An at-home row's `freezeDays` is empty. `detail`: at home → `atHomeText` ("In the cupboard · 2"); a part → "Chili · Freeze it · You have ½ lb".
  - The item sheet (`shopping_screen.dart`): "At home" (each item: "Onions · 2 · in the cupboard · Added today") and "I'm out of it" (`_OutOfIt` → `markGone(ids, used)`; snack "Onion is back on the list" or, for a part, "Ground beef is out of the pantry"; Undo → `restoreGone`). `onResume` also invalidates `shoppingRowsProvider`.
  - Order ties (L-092): `PantryRepository._live`, comments and `ShoppingRepository.watchItems` got the rowid tie-breaker (the pantry's flaked once this session).
- **`cc8dacc`, the Pantry tab, the "+" and the switch (§0 steps 3 to 5):**
  - `lib/features/pantry/pantry_screen.dart`: `PantryScreen` (a `ConsumerStatefulWidget`; refreshes on resume; `_dismissed` hides a swiped row until the stream drops it, cleared by `ref.listen`, and on Undo), `pantrySections` (`@visibleForTesting`), `_Empty`, `_Section`, `_ItemRow` (a `Dismissible`: start to end = used, end to start = thrown out; `_SwipeBack`), the sheet `_ItemSheet` with the sealed `_Choice` (`_SetLeft`, `_SetPlace`, `_SetDate`, `_Gone`, `_Delete`), `leftChoices`, `nearestLeftChoice`. Undo of a sheet choice: `PantryRepository.revert(item)` (new).
  - `lib/features/pantry/pantry_add.dart`: `PantryFab` (in `HomeShell`'s switch, index 3), `pantryChipsProvider` (null while loading, L-093), `PantryAddSheet` (controller and focus node in its `State`, L-023; `onEditingComplete: () {}` keeps the keyboard up; Done unfocuses, L-010). `PantryRepository.addItem(place:)` (new parameter).
  - `lib/features/more/more_screen.dart`: the `SwitchListTile` "Count meals as made". `lib/app/app.dart`: `_countPastMeals()` (`markPastMealsMade`, errors only printed) in `initState` and on resume.
  - Choices made while building: D-065's "Amended" part.
- **Tests:** `test/features/pantry_test.dart`, 12 (the list: covered, past its date, a part, "I'm out of it" both ways, the next period's `before` with a meal made; the tab's sections and colours; swipes with Undo; the sheet; the "+" typing and chips; the switch; the sweep at start and on resume). **531 tests**, analyze clean.
- **`8554634`, steps 6 and 7:** the mutation check (33 mutations; the two misses got tests, one by removing a redundant `requestFocus`), and the real-data dump (246 shopping keys): herbs and greens to the fridge with no date, bananas to the cupboard, bread in the cupboard 3 days (D-065's amendment, with sources). The dump was deleted.
- **Step 8, the emulator** (`emulator-5554`, cold boot, every other session idle; the emulator's clock said Thu 17 Dec, about 23:00; `install -r` kept `firstInstallTime` 2026-12-14 22:45:42 and the plan, v5 → v6 fine). Checked: the empty tab; the "+" (chips, the keyboard waits; typed lines; Done); both swipes with their snacks and Undo; the item's sheet (½ → "Eggs: 6"); the list's "You probably have" with Eggs, its sheet's "At home" and "I'm out of it" (back on the list); a chip for a "Freeze it" item went to the freezer; marking Shakshuka Made took 4 of 8 eggs, back to Planned put them back; the More switch; dark mode (the tab, the sheet, the chips). Found and fixed:
  - **`750227a`:** chips carried a recipe's amount ("Ginger · ⅔ tbsp"): now only a weight, a number or a pack (`boughtAmount`, else "some"). "Keeps until about Thu 7" for 7 Jan: dates in another month say it (`_when` in `pantry_format.dart`). Eggs showed "8" next to "In the fridge · 6" (2 of the 8 went into a meal already made): a row the pantry has some of now gives what the meals not made yet need; the sheet keeps "8 in all" and marks made meals "· made". The snack says "Eggs: 6 left" (`leftChangedText`). New `test/features/pantry_format_test.dart`; 21 mutations, all caught after one more test case.
  - **`d70b7ce`:** adding from a chip put "Just added" above the chips and pushed them down a row; the next tap hit nothing. Chips are now taken once when the sheet opens, a tapped one stays (selected) and a second tap takes it back out; "Just added" is for typed lines.
  - **`1dcc907`:** Material's checkmark widened a selected chip and wrapped the next one: each chip now has a "+" or ✓ in the same place. The test taps the first chip and compares every chip's place.
  - Not a bug: an Undo tapped after a slow `uiautomator dump` missed its snack (4 s); widget tests cover it.
  - Not watched on a device: "Count meals as made" doing its sweep after a day ends (widget tests cover it; the owner asked why Claude was waiting for midnight to see it, so it was left to the tests and the phone).
- **The APK** from `1dcc907`: SHA-1 `80a36f05…8337`, signer `fc952658…77de`, the same package and permissions (INTERNET, USE_EXACT_ALARM, RECEIVE_BOOT_COMPLETED, VIBRATE, POST_NOTIFICATIONS).
- **L-058** got a line: a file `diff -r` flags whole may only have new line endings (Python on Windows writes CRLF); use `newline=''`.
- **On the phone** at 23:40:53 (the owner: "plugged in. update"). Then the owner: "good enough for now. document lessons". Not taken as the OK to merge: ask again after they've used it, together with §1's fast-forward.
- **Lessons:** L-094 (taps that move the other targets; test every target's rect after tapping the first), L-095 (recipe amounts aren't what's bought; two amounts on a row count the same meals), L-096 (a date format made for this month), plus lines in L-041 (nothing slow before an Undo tap), L-058 (`grep` can't see CR in Git Bash) and L-093 (the field it named is now `_chips`).
- **Tests:** 537, analyze clean.

### Done in session 27 (Phase 2a, the pantry, part 1: data, domain, repository; D-064, D-065, L-091, L-092)
The owner: "how quickly could you implement the receipt scanning function? note that some things other than food might be purchased and would have to be ignored...", then "lets start in the meantime. what makes most sesnse for you? A first? B first? or both concurrently??", then, mid-session, "get to a good stopping point document progress and lessons for handoff".
- **Order and answers:** D-064 (the pantry first, receipts next; one session; non-food on receipts in three layers). The pantry's design: D-065.
- **Built on `phase-2a-pantry`, `51ebdcf`** (pushed with the docs):
  - **Schema v6** (`lib/data/db/tables.dart`, `database.dart` step 6): `pantry_items` (rows `PantryItemRow`; the share left is the column `share_left`, because `left` is an SQL word), `pantry_uses` (`PantryUseRow`, index `pantry_uses_meal`), `app_settings` (`AppSettingRow`: `name`, `value`). Snapshot `drift_schemas/drift_schema_v6.json`, `test/generated_migrations/schema_v6.dart`, and the test "v5 → v6 adds the pantry and settings, and keeps the meals".
  - **`lib/domain/pantry/pantry.dart`:** `PantryItem` (`left`, `goodOn`, `daysLeft`, `useSoon`), `PantryPlace` (fridge, freezer, cupboard), `PantryGone` (used, thrownOut), `placeFor` (by aisle and the storage table), `keepsUntil` (the storage table's days; none in the freezer), `roughShare`, `leftText` ("2 lb", "6", "about ½ of 1 gallon", "about ½ left").
  - **`lib/domain/pantry/pantry_use.dart`:** `Portion` and `inCommon` (the same unit, the same dimension converted, else 1h's grams through `measure` when both are the same food); `sameFood` (shopping key, or the same food in the table); `useOrder` (soonest date first); `takesFor` (what cooking a meal takes: the middle of a range, scaled, optional lines and lines with no amount skipped, items with no amount untouched, under 2% left = used up); `pantryCover` (for each shopping line: `CoverKind.full`/`part`/`none` and the items; good on each meal's day; `before` = the meals before the shopping day use the pantry first; made meals count for nothing either way; items with no amount, lines with no amount, and amounts that can't be compared count as covered).
  - **`lib/data/repositories/pantry_repository.dart`:** `watchItems`/`items` (not gone, not deleted), `add(text)` (`typedAmount`: "a dozen eggs" → 12, "an onion" → 1; a unit left in the name is taken out), `addItem(name, quantity:, unit:)`, `setLeft`, `setPlace` (into the freezer clears the date, out of it gives a fresh one), `setExpiry`, `markGone`/`restoreGone`, `delete`/`restore`, `takeFor(mealId)`/`putBackFor(mealId)`. **`settings_repository.dart`:** `watchAutoMadeSince`, `autoMadeSinceDay`, `setAutoMadeSince(day or null)`.
  - **`PlanRepository`:** builds its own `PantryRepository`; `setStatus` takes a cooked meal's food when made and puts it back when un-made (or skipped); `markPastMealsMade()` (the owner's setting: from the day it was turned on up to yesterday, still-planned meals of any mode but skip become made). **Not called anywhere yet.**
  - **`ShoppingSource.made`** (from the meal's status in `ShoppingRepository.sourceOf`, which was `_source`); `unitFromName` keeps `addedOn` and `made` (it dropped `addedOn`: L-091).
  - **`lib/features/pantry/pantry_providers.dart`** (`pantryItemsProvider`, `autoMadeSinceProvider`) and **`pantry_format.dart`** (`capitalized`, `keepsText`, `atHomeText`): written, not used yet.
  - Providers: `pantryRepositoryProvider`, `settingsRepositoryProvider` (`lib/data/providers.dart`).
- **Tests:** `test/domain/pantry_test.dart` (16), `test/data/pantry_repository_test.dart` (10), the migration test, one in `test/domain/shopping_test.dart`. All passed on the first run, so **they haven't been mutation-checked yet** (§0 step 6). Full suite: 519 tests (491 + 28); one run passed everything, the next failed 3 library-order tests, a flake that isn't from this branch (L-092, §0 step 1). `flutter analyze` clean.
- **Not done:** everything on screen (§0 steps 2 to 5), the emulator, the phone. No APK built on this branch.

### Done in session 25 (Adjust: all days at once or each day on its own, D-062)
The owner's message and answer are in the status above. They were asked one question, as a scene with real dates (L-046): which settings stay shared between the two ways. Every choice is in **D-062**.
- **`a43da9d`:**
  - **Domain:**
    - `plan_settings.dart`: the `LeaveOut` class. `DayRule.people`, `includedRecipeIds` and `leaveOut` replace `excludedTagIds`, with the legacy conversion in `DayRule.fromJson(json, plan:)`. `PlanSettings.peopleOn`, `leaveOut`, `withLeaveOut`, `leaveOutOn` and `includesIn`.
    - `planner.dart`: per-day people and servings; Must include by day; `candidates(eatenOn:)`; the next-day leftovers target skips a day that leaves the recipe out; `_leavesOut`.
    - `plan_editor.dart`: "Another suggestion" keeps to the day's own rule.
  - **Screens:**
    - `plan_format.dart`: `describeDay` gained `recipeTitles`, people, "with …" and "no …".
    - `plan_settings_screen.dart`: the top part was rewritten (the choice, one way or the other, then the shared part). New `_PeopleRow` and `_LeaveOutChips`. `_DaySheet` gained People, Must include and Leave out.
- **Tests:** 8 new: 5 planner tests in the group "Each day on its own…", plus one each for the editor, `describeDay` and the widget test 'Each day on its own (D-062)…' in `plan_week_test.dart`. Older tests were updated for the new fields and the choice:
  - `setEachDay(on:)` taps a segment.
  - `eachDayShown` reads the `SegmentedButton`.
  - `openDay` uses `scrollFromTop`.
- **Mutations:** 17, all caught. Restored from a copy (L-058). The mutation script crashed once on decoding `flutter test`'s output and left one mutation in the screen; it was restored and diffed against the copy, and L-071 got a line about it.
- **Checks:** **491 tests**, analyze clean, format with 0 changes.
- **APK** from this code: 64.5 MB, SHA-1 `2782fdca55999ae730184b1c06b6da67f2bfa4dc`, signer `fc952658…77de`. The Gradle daemon was stopped afterwards.
- **Emulator** (cold boot, 5.7 GB free; `ListAgents`: the other sessions idle): `install -r`, `firstInstallTime` 2026-12-14 22:45:42 kept.
  - Adjust opened in "Each day on its own": the emulator's Last used has a Tuesday rule.
  - Both labels of the choice fit on one line at 384 dp.
  - Wed 23's sheet: People +1 to 2, Must include Spaghetti aglio e olio. Its row read "Dinner · 2 people · with Spaghetti aglio e olio". The sheet clears the 3-button bar.
  - "All days at once" showed the note, Meals, People, Time, Effort, Must include, Leave out, Leftovers and Variety.
  - Back in "Each day on its own", Generate gave Wed 23 Spaghetti, "Dinner · 3 servings" (2 people plus Thursday's 1 for the leftovers), and Thu 24 its leftovers.
  - Then back twice without saving: the Plan tab is as before. No Flutter errors in logcat.
  - **Not checked:** dark mode on this screen.
  - The emulator is shut down.

### Done in session 24 (the Plan tab's day blocks, D-061)
The owner's message is in the status above. `ListAgents`: every other session idle. The emulator was cold-booted (`-no-snapshot-load`, 5 GB free on the PC).
- **`7195bbc`**, `lib/features/plan/plan_screen.dart` only: `_DaySection` wraps its column in `Padding(vertical: 5)` → `_DropHighlight(color: dayBlockColor(...), top: 0, side: 0)` → `Padding(fromLTRB(8, 4, 8, 0))`, inside the `MetaData`; `_DropHighlight` got `color` (its box is the block's background, tinted while lit up); the heading is `titleMedium` w800 with a 4 dp lead; `dayBlockColor(theme, today:, past:)` and `dishCardColor(theme)` (both `@visibleForTesting`, after `_DropHighlight`); `_MealGroup`'s card and the dragged copy use `dishCardColor`, its outline `side: 5`; `_EmptyMeal` has a 50 % fill; the two `SliverPadding`s are 8 dp; `_PastPeriod` and `_Intro` adjusted to match. Every choice is in **D-061**.
- **Test:** `plan_test.dart` "each day is a block of its own…": the block's colour for today, tomorrow and Mon 14 (scrolled up), no border, a gap of ≥ 8 dp, the heading's size, weight and colour, the dish card's colour, and the dark-mode colours through the two functions. Six mutations (gap, block colour, heading size, dish card, two colour branches), each caught; restored from a copy (L-058). **483 tests**, analyze clean.
- **Emulator** (APK from `7195bbc`, SHA-1 `478e7f81…`, signer `fc952658…77de`, `install -r`, `firstInstallTime` 2026-12-14 22:45:42 kept): before and after screenshots of the Plan tab; light mode's first version used `surfaceContainer`/`surfaceContainerLow`, too faint against the page (earlier days nearly invisible), so light mode went a step darker (D-061). Dark mode reads well. A scripted drag of today's Shakshuka over tomorrow's heading (the block's edge outlined, the copy says "Move to tomorrow's dinner"), its Dinner card (outlined inside the block), its Lunch box, then back onto its own meal (nothing changed, no snack). Light mode at the end.
- **The phone:** the owner said "install on phone" and plugged it in; signer `fc952658…77de`, `install -r` at 18:10:01, `firstInstallTime` 2026-12-15 00:26:57 kept, the installed `base.apk`'s SHA-1 is `478e7f81…`. No screenshot taken (L-031). No lesson this time.

### Done in session 23 (one session for all three; 1h step 5's tests; the combined build checked on the emulator; D-059, L-090)
The owner (2026-12-17): "okay, i am only gonna run one session for a bit. i want to get things on my phone soon, so finish running your necessary checks (for the different tasks worked on so far, even if between sessions) and get ready to build on my phone". No other message. `ListAgents` showed the other sessions idle; none was messaged after that (they're stopped, D-059).
- **1h step 5's tests** (in the 1h worktree, `b56db4a`, pushed to `phase-1h-nutrition-cost`): the 10 tests of "Phase 1h" item 5 (typed items' cost, `approxTotal`/`approxMoney`, the cards' protein and cost, and two widget tests: the tiles and the shopping total as items are ticked). 12 mutations, 11 caught (the 12th is equivalent). A dump over the 25 samples, the 27 saved pages and a week of 8 sample dinners read sensibly; deleted. 421 tests.
- **The combined branch `combined-1c4-1f-1h`** (D-059), from `main` `126f2b0`:
  - `7dd6edb` merges 1c4. Clean; 337 tests.
  - `e40c5f2` merges 1f. Only the docs conflicted: CLAUDE.md kept ours; DECISIONS and LESSONS kept both sides; PROGRESS kept both "Done in" sections. 379 tests.
  - `b1fe738` merges 1h. `recipe_screen.dart` conflicted in its imports and in `build`'s first lines: both sides kept (the timer imports and `anyTimers`, plus `nutrition_parts.dart` and `estimate`). 482 tests, analyze clean.
  - Each merge message says what the sub-phase adds and its tests.
- **The APK** from `b1fe738`: 64.4 MB, SHA-1 `a617f192…`. The signer is `fc952658…77de`, `CN=Meal Planner, O=Personal`. The manifest has INTERNET, USE_EXACT_ALARM, RECEIVE_BOOT_COMPLETED, VIBRATE and POST_NOTIFICATIONS, plus the three notification receivers; `ic_stat_timer` survived the shrinking. The Gradle daemons were stopped afterwards.
- **On the emulator**, installed with `install -r` over 1f's build: `firstInstallTime` 2026-12-14 22:45:42 was kept and both permissions stayed granted. **The v4 → v5 upgrade kept everything:** period Mon 14 – Sun 27, today's dinners Chicken fried rice ("Made") and Shakshuka, and the empty boxes. Everything below passed:
  - **1h:**
    - Library tiles fit beside the heart at 384 dp ("41 g protein · ≈ $2.40"). Cheese toast's "1 g protein · ≈ $0.10" is right: 2 slices of bread make 4 servings, and the optional cheddar isn't counted.
    - The recipe page (Perfect Roast Chicken): the facts row (Prep, Cook, Total, Per serving) fits, then Calories, Protein, Fat and Carbs. The "Per serving, estimated" sheet fits above the nav bar.
    - The shopping header: "≈ $112 in all".
    - The editor's "Nutrition and cost" fold (BEST Hummus) fits at 384 dp, with grey "≈" hints in the labels' colour, lighter than typed text. It opens by itself when the recipe has a number of its own.
    - A typed cost of 2.50 shows "$2.50", with no "≈", on the page and the tile. Clearing it brings back "≈ $0.30" (the emulator's data is as before).
    - **An import with the site's own numbers:** `https://www.budgetbytes.com/chili/` shared to the app (one fetch; the site sent One Pot Chili Mac, as in calibration). The draft's fold had 471 kcal, 25 g protein, 25 g fat and 36 g carbs, with "These came with the recipe from its site", and the cost hint "≈ 2.10". After Save, the page said "From the site, per serving". The sheet showed the site's numbers ("From the recipe's site. Edit the recipe to change them."), then "The app's estimate", 470 kcal, with each line's share. The recipe was then deleted (soft, "Recipe deleted"), so the Library is as before.
  - **1f:**
    - Step chips: Perfect Roast Chicken "1 h 30 min" and "20 min". Two-Egg Omelette and BEST Hummus have none, correctly: their steps give no times.
    - A timer from a chip: the snack, the countdown chip, the bar at the recipe page's foot (nothing hidden) and above the tabs. The bar's "+1" means one more timer is running.
    - With the app in front: red bar, "Time's up", Stop. Heads-up, `USAGE_ALARM`, channel `timer_alarm`, `ONGOING_EVENT|INSISTENT`. Stop in the app silenced it.
    - Cancel on the countdown notification removed the timer. A notification tap while Timers was open left one Timers screen.
    - In the background: it rang on time. +1 min on the alarm moved the end exactly a minute (an exact `RTC_WAKEUP`) and it rang again. A tap opened Timers with the red card.
    - Notifications refused: the banner, the snack, and Turn on opened the app's notification settings. Turning them back on rescheduled the timer. The permission is granted again.
    - **Cook mode** with a timer running: the bar sits above Back/Next and Start/Next above the 3-button bar; the "Started Beef tacos · step 2 · 1 min" snack sits above the bar.
    - **Dark mode**: cook mode, the recipe page's nutrition row, the bar above the tabs and the red "Time's up" bar all read well. Night mode is off again.
    - **`adb reboot` with a 3-min timer** ("Reboot test", due 17:23:00): after the reboot the alarm was scheduled again for 17:23:00, and it rang at 17:23:00.3 with the app not running. Stop from the notification ended it, and the app then showed "No timers running".
    - logcat: no Flutter or app errors.
  - **1c4:**
    - Shakshuka dragged from today's dinner into tomorrow's empty Lunch box: its line read "Move to tomorrow's l…" (the copy moves with the finger, which had gone 440 px right of where it picked the dish up, so the screen's edge cut it), then the snack "Moved to tomorrow's lunch, with its leftovers". The Undo snack had gone by the time it was tapped, so it was dragged back by hand ("Moved to today's dinner, with its leftovers"); the data is as before.
    - Plan meals → Adjust: the settings screen as in session 21 (Time rows, Effort, "Set each day on its own" on, the Days list).
  - **Known, not new:** opening the shade silences a ringing alarm (D-070); the notification's large icon is Flutter's logo (the app has no icon of its own yet); an unnamed quick timer's notification says "3 min timer" as both its title and its text.
- **The emulator's clock ran about 26 s behind the PC's** and made a timer look late (L-090).
- **The phone** (2026-12-17 17:31:46): the owner plugged in. The phone asked how to use USB; "Transferring files" with "USB controlled by: This device" is fine (adb worked). The signer was checked, then `install -r`. `firstInstallTime` 2026-12-15 00:26:57 was kept, and the installed APK's SHA-1 is `a617f192…`. **The phone is on schema v5.**
- **The owner's try** (D-060, all of it):
  - **Works:** dragging meals, Change dates, the shopping refresh, the estimated totals, allowing notifications, making timers, nutrition.
  - **Fine as is:** the shade silencing an alarm.
  - **Not tested yet:** the screen staying on with a recipe open.
  - **Notes for later, not to fix yet:**
    - On vibrate, a finished timer only vibrated, with no sound (a bug against D-070).
    - Onion and bell pepper cost too little, and it isn't clear whether milk's cost is the amount used or the carton bought.
    - Adjust: "Set each day on its own" at the top, and either the per-day planning or the plan-wide settings shown, not both.
- **Not done:** the fast-forward of `main` (waiting for the owner's OK). The worktrees and the branches `phase-1c4-plan-tweaks`, `phase-1f-timers` and `phase-1h-nutrition-cost` stay until the fast-forward.

### Done in session 22 (short: 1f's checklist set up again, then a hand-off; nothing new checked)
The owner said "continue app" (2026-12-16, about 14:30), then, after a pause, "document lessons and progress for handoff" (2026-12-17). This session ran as a fork ("Continue app (fork)") sharing this folder with another "Continue app" session, which committed `28fecd7` (the emulator is off) meanwhile: run `git status` and `git log -3` before editing docs here, and message the others first (memory note on parallel worktrees).
- **1f's code is unchanged since `fb11fe6`** (`git diff --stat fb11fe6 HEAD -- lib android pubspec.*` in `B:\Personal\Meal-Plan_1f` is empty; only the docs commit `ed2e1cc` came after), so its APK from 11:06 on 2026-12-16 is still the one to test. Checked again at the hand-off: no new 1f commits.
- **The emulator had exactly 1f's APK:** the installed `base.apk`'s SHA-1 (`a74940b2…`) matched `app-release.apk.sha1` next to 1f's APK, while 1c4's APK in this folder's `build/` is `c63283ec…` (how: "How to check screens" item 9). `lastUpdateTime` 2026-12-16 14:21:56 (session 21's install), `firstInstallTime` 2026-12-14 22:45:42 kept; POST_NOTIFICATIONS and USE_EXACT_ALARM granted; no Meal Planner notification live (no timer left running); the emulator's clock matched the PC's.
- **PC memory: 1.17 GB free** (below the 1.5 GB of L-068's freeze). Nothing was built. The busy 1h session ("Step 5 of h") was asked for the emulator for about 25 minutes and agreed not to run Gradle or `flutter build` meanwhile (only `flutter test --concurrency=2`); told when done.
- **Not done:** every item of 1f's "Left to check" list ("Next steps" §1 item 2): only the Library tab was opened. No data changed. The emulator has since been shut down (`28fecd7`); its app is still 1f's build. No new lesson number; L-068 got a line about low memory.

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
### Done in session 19, 1f (widget tests, two fixes, step times on real recipes; L-073, D-071 amended)
The owner: "Continue the timers work (1f) … Only 1f". Then, before the emulator: "get to a good stopping point and document progress and lessons for handoff", and they asked why a session reserves the emulator for an hour (see "Next steps → 1f" step 5: reserve it only when ready, for the time really needed).
- **Health at the start:** 347 tests pass, analyze clean, on `3092bb5`.
- **`fb11fe6` "1f step 2: widget tests for the timers; two fixes they found (L-073)"**, pushed:
  - `test/features/timers_test.dart` (new, 13 tests). Helpers in the file: `now` + `clock` (override of `clockProvider`), `wait(tester, d)` (moves `now`, then `pump(300 ms)`), `FakeAlerts` (records `asked`, `settingsOpened`, `syncs`; `on`, `allow`, `showingIds`), `OpenedFromTimer` (an `OpenTimersRequest` whose `build` is 1, as `main.dart` leaves it), `inBar`, `onCard`, `inChips`, `colorOf`, `barMaterial`, `containerOf`, `openTimersFromMore`, `newTimer(tester, '10 min', name:)`, `openRecipe`, `longIngredients`. The tests: More → Timers → New timer ("Started Rice · 10 min", the card, the bar above the tabs on More and Plan, "1 timer", the bar opens Timers); a card's Pause/Resume/1 min/Reset/✕ + Undo with the clock moved; two timers past their end (the ringing one on top, red, Stop and no ✕; the bar red with "+1", its Stop, then the card's); the recipe page's step chip (two steps, so "step 2"; Undo; the live chip counts down and opens Timers; no bar without timers; the comment box still scrolls above the bar); the Timer button's sheet (a step's time → that step's chip goes live; Custom… → `2.5` → "Started Chili · 2 min 30 s", the bar shows the 2:30 one with "+1"); cook mode (the bar above Back/Next, the snack above the bar, Next works); notifications refused (snack + banner, both Turn on's open the settings, asked once per run); allowed when asked (`sync` twice); the banner's Turn on asks first; a notification's tap twice → one Timers; started by a tap → Timers; a button's change through a second `TimerRepository` on the same `timers.json`, then `reload()`; tidy on resume (lifecycle inactive → hidden → paused → hidden → inactive → resumed: a timer done more than 10 s ago and not showing goes).
  - **Mutation check (L-044):** a script (`mutate.py` in the session's scratchpad, not kept) took out 15 lines of UI code one at a time, ran the file, and restored each from the content read before; `lib/` was copied first and `diff -r` matched afterwards (L-058). Every mutation failed the test it should, with no compile errors.
  - **Two bugs the first run found (L-073):** cook mode's "Started … Undo" snack floated over Next (a tap would have cancelled the timer): the bar and Back/Next are now `CookModeScreen`'s `bottomNavigationBar`. A notification's tap with Timers already open pushed a second Timers: `openTimersOn(router)` in `timer_widgets.dart` (used by `openTimers` and `app.dart`'s `_openTimers`) reads `currentConfiguration.lastOrNull?.matchedLocation`.
  - **Step times on real recipes** (step 2 of the plan): a throwaway test (deleted) printed `stepTimes` for every step of the 25 samples, the importer tests' fixtures, and 10 public recipe pages fetched with the app's own User-Agent (Love & Lemons hummus, RecipeTin Eats chicken stir fry, Serious Eats pan-seared steaks, Minimalist Baker vegan fried rice, Pinch of Yum cookies, Sally's chewy cookies, King Arthur sandwich bread, Bon Appétit cookies, Budget Bytes Cajun chicken pasta, Allrecipes lasagna; Simply Recipes and BBC Good Food gave 404 for the URLs guessed, Cookie and Kate refused with 403 and wasn't retried, L-027). No wrong hits (no temperatures, sizes, counts, "3 days ahead"). The only noise, "strain for 10 seconds" and "10-15 seconds or so", is gone: `minStepSeconds = 15` in `step_times.dart`, with a test (D-071 amended). Left as is: a time in a condition ("if the dough has chilled for longer than 2 hours" → a 2 h chip next to the step's 15 min).
- **Tests: 360** (347 + 13), analyze clean, formatted.
- **The release APK** from `fb11fe6` (63.8 MB) passed step 4's checks: signer `fc952658…77de`, the timer permissions and the plugin's three receivers in the manifest, `ic_stat_timer` kept. Not installed anywhere.
- **Docs:** L-073 (new); L-071's rule gained "`python -I` ignores `PYTHONIOENCODING`" (the mutation script crashed on "→" the first time, after restoring its file); D-071's step-time bullet.
- **The other sessions** (`ListAgents`, session 19): the 1c4 session is "Continue with app" [839350] (step 4, the plan settings; it changes `plan_settings.dart`, `planner.dart`, `plan_editor.dart`, `plan_settings_screen.dart`, `plan_format.dart`, stays out of `recipe_screen.dart`, `recipe_parts.dart`, `router.dart`, `main.dart`); the 1h session is "Meal Planner Phase 1h nutrition and cost estimates" [5b9955] (pure-Dart estimators; its schema change is unwritten; it will ask before using the emulator). Both said nothing has been installed on the phone since main's 1c2 build (`8c423be`, schema v4) and nothing at schema v5 exists yet. Both lent the emulator; it was handed back unused when the owner asked to stop. The emulator still has the 1c2 build from `8c423be` (last updated 09:00:49 on Dec 16).

### Done in session 18, 1f (timers; worktree `B:\Personal\Meal-Plan_1f`; D-070 to D-072, L-070 to L-072)
The owner: "can you work on the timer functionality while the other session goes". Their answers (AskUserQuestion): a finished timer **rings anyway**, at alarm volume, also on silent; it **rings until Stop**; does the screen go dark with a recipe open: "havent checked actually"; **no Cook mode switch** (D-072).
- `ca5b76e` "1f step 1 (work in progress)" builds everything in D-070 and D-071:
  - `lib/domain/timers/cook_timer.dart`: `CookTimer` (start, pause, resume, plus, reset, JSON), `timerIdFor`, `soonestFirst`, `formatCountdown`.
  - `lib/domain/timers/step_times.dart`: `stepTimes(text)`, at most `maxStepTimes` (3).
  - `lib/data/timers/timer_repository.dart`: `TimerFile`, `TimerStore`, `FileTimerStore` (`timers.json`), `MemoryTimerStore`, `TimerRepository` (`start`, `pause`, `resume`, `plusMinute`, `reset`, `remove` → for Undo, `restore`, `press(TimerButton, id)`, `tidy(showing)`, `syncAlerts`, `settled`).
  - `lib/services/timer_alerts.dart` (`TimerAlerts`, `NoTimerAlerts`, `TimerButton`); `local_timer_alerts.dart` (`LocalTimerAlerts.create(onButton:)` → `(alerts, openedFromTimer)`, `.background()`, `sync`, `showing`, `enabled`, `requestPermission`, `openSettings`, `onOpen`; `timerIdOfPayload`); `timer_buttons.dart` (`onTimerButton`, `timersPortName`, `timersReload`).
  - `lib/features/timers/timer_providers.dart`: `timerStoreProvider`, `timerAlertsProvider` (`NoTimerAlerts` unless `main.dart` overrides it), `timerRepositoryProvider`, `timersProvider` (`Timers`: `start`, `pause`, `resume`, `plusMinute`, `reset`, `remove`, `restore`, `reload`, `refresh`), `openTimersRequestProvider`.
  - `lib/features/timers/timer_widgets.dart`: `TimerTicker` (rebuilds every 250 ms while a timer runs, when `clockProvider` has moved), `startTimerInteractive`, `makeTimersRing`, `notificationsOnProvider`, `notificationsAskedProvider`, `openTimers`, `TimerBar`, `StepTimerChips` (`timesOf`), `stepTimeChoices`, `pickTimer` (the sheet).
  - `lib/features/timers/timers_screen.dart`: `TimersScreen`.
  - Changed: `main.dart` (starts the plugin, overrides `timerAlertsProvider`, registers the port, `UncontrolledProviderScope`); `app/app.dart` (now a `ConsumerStatefulWidget`: tidies the timers on start and on resume, opens Timers when a notification is tapped); `router.dart` (`Paths.timers`); `home_shell.dart` (the bar above `NavigationBar`); `more_screen.dart`; `recipe_screen.dart` (the Timer button; the bar only while there are timers); `recipe_parts.dart` (`StepList(recipeId:)` with the chips; `TimerLabel` removed); `cook_mode_screen.dart` (chips, the bar).
  - Android: the manifest (`USE_EXACT_ALARM`, `RECEIVE_BOOT_COMPLETED`, the plugin's three receivers), `build.gradle.kts` (desugaring 2.1.4, multidex), `res/drawable/ic_stat_timer.xml`, `res/raw/keep.xml`. `pubspec.yaml`: `flutter_local_notifications: 22.3.3`, `timezone: 0.11.2`, pinned like the Reminders app's.
- Tests: `test/domain/timers_test.dart` (14), `test/data/timer_repository_test.dart` (7), `test/services/local_timer_alerts_test.dart` (8, against a stand-in for the plugin's Java side, as in Reminders). Full suite **347**, `flutter analyze` clean.
- Not done yet: the widget tests, the step-time check on real recipes, the APK, the emulator, the phone (see "Next steps → 1f").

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
| `features/plan/plan_screen.dart` | The calendar: `_DaySection` (heading, `_Badge`s for people and shopping, "+"), `_MealTile`. Refreshes "today" on resume (`AppLifecycleListener`). |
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

## Phase 1h: nutrition and cost estimates (in progress; start here to continue 1h)

**Since session 23 (D-059):** 1h part 1 (items 1 to 5 below) is merged into `combined-1c4-1f-1h` (`b1fe738`), and one session in `b:\Personal\Meal-Plan_Repo` does everything. **1h part 2 (item 6) starts on a new branch from `main` after the fast-forward, in this folder**, not in the worktree. The paragraphs below, up to "The owner's answers", are how the parallel sessions worked, kept for reference.

**Where (until session 23):** worktree `B:\Personal\Meal-Plan_1h`, branch `phase-1h-nutrition-cost` (from `main` `126f2b0`; pushed with `-u`). Work there, not in `b:\Personal\Meal-Plan_Repo`: that folder is the 1c4 session's (branch `phase-1c4-plan-tweaks`). `android/key.properties` and `android/local.properties` were copied into the worktree (git-ignored; never commit them). Run `flutter`, `dart` and `git` from the worktree folder.

**The other sessions working at the same time** (until session 23; agreed in 1h session 1; message them with SendMessage, names from ListAgents; they may have finished):
- **1c4** (the "App continuation" session): `b:\Personal\Meal-Plan_Repo`, branch `phase-1c4-plan-tweaks`, no schema change; 1d2 comes after it, with a schema change. **Until 1c4 is merged into `main`, 1h doesn't touch** `plan_settings.dart`, `planner.dart`, `PlanRepository.plannerRecipes`, `plan_settings_screen.dart`, or `plan_screen.dart`'s `_DaySection` (the day totals wait). Small edits to `shopping_screen.dart` are fine (1c4 only adds pull-to-refresh and ⋮ → Refresh list there). 1c4 said it would message when merged, but that message went to 1h session 1: check `git fetch && git log origin/main` instead.
- **1f** (timers): worktree `B:\Personal\Meal-Plan_1f`, branch `phase-1f-timers`, no schema change; adds `flutter_local_notifications` and `timezone`, and touches `recipe_screen.dart` and `recipe_parts.dart` (a Timer button, tappable step times). 1h's recipe-page line goes there too: keep the edit small and expect a merge conflict.
- **Doc numbers:** 1c4 uses D-054–D-069 and L-061–L-069; 1f D-070–D-079 and L-070–L-079; **1h D-080–D-089 and L-080–L-089** (D-080 to D-085 and L-080 to L-087 used so far; D-082 got additions in sessions 2 and 3).
- **Schema:** the first schema-changing branch to reach the phone takes v5; the other renumbers before its own phone install. Tell the other sessions before installing a schema-changing build on the phone (D-083). Ask them before using the emulator or the phone.
- PROGRESS.md: each session keeps its own section and Status row; whoever merges second resolves the conflicts (keep both).

**The owner's answers** (D-080): numbers on the recipe page, each day on the Plan tab, Library tiles and a shopping list total; a recipe's cost counts only what it uses, the shopping total counts whole packages; an imported recipe's own nutrition (JSON-LD) wins, shown as "from the site", the estimate only when it has none, and the owner can change either.

### Done in 1h session 1 (2026-12-16)
- Asked the owner the three questions above (D-080).
- Gathered the data (L-080): USDA SR Legacy (macros, portions), BLS average prices through the API (36 series with data, 12-month averages to Nov 2026), the CPI factors (fruits and vegetables ×1.0507 from 2023, food at home ×1.023 from 2025), USDA ERS fruit and vegetable prices (2023) with their yields. All kept in `B:\Personal\MealPlanner_FoodData\` (L-083).
- `tool/food_data/`: `foods.py` (the spec: 263 foods with FDC id, match phrases, grams per cup/each/unit, trim, price, how it's bought, cooked/canned alternatives), `build.py` (→ `lib/domain/nutrition/food_table.dart`; stops on any problem), `fetch_bls.py` (not run for real yet: the data was fetched by hand from the same API; `--dry-run` works), `find_food.py`, `README.md` (sources, URLs, build and refresh steps, how prices are worked out).
- `lib/domain/nutrition/food.dart` (`Food`, `centsFor(grams)`) and the generated `food_table.dart` (`foodTable`). Nothing uses them yet. Checked: the build from the durable folder gives the same file; every FDC id's description was read once (L-081 fixed seven wrong ones).
- D-080 to D-083, L-080 to L-083.

### Done in 1h session 2 (2026-12-16)
- **Step 1, the estimator** (D-082, with the details added in "Built (1h session 2)"), pure Dart in `lib/domain/nutrition/`; nothing in the app uses it yet:
  - `food_match.dart`: `matchWords` (the normalising), `matchFood(name, {unitKey})` (phrase index built at first use; longest phrase, tie to the earlier food; cooked/canned switch), `foodById`.
  - `grams.dart`: `measure(name:, quantity:, unit:, note:)` → `Measured` (food, grams eaten, kcal/protein/fat/carbs/cents getters) or null; `splitUnitFromName` ("1 15-ounce can", "1 large bunch"); `gramsEaten(food, quantity, …)`.
  - `estimate.dart`: `estimateRecipe(lines, servings)` → `RecipeEstimate` (per serving kcal, protein, fat, carbs, cents; `notCounted`, `priceIsEstimate`, `isEmpty`; `lines` with each line's `Measured` for the recipe page's sheet).
  - `shopping_cost.dart`: `shoppingCost(lines)` → `ShoppingCost` (cents, `notPriced`, `priceIsEstimate`); `lineCost(line)`; `buyingCents(food, grams)`.
  - 55 tests in `test/domain/nutrition/` (including: no phrase means two foods once normalised, and every phrase finds its own food). Committed as `9a52788`.
- **Step 2, calibration, first pass** (L-084):
  - The 25 samples through the estimator: every line matched, totals plausible (e.g. Chili con carne 359 kcal, $2.12 a serving; Spaghetti aglio e olio 690 kcal, $1.14). Output: `B:\Personal\MealPlanner_FoodData\notes\samples_estimate_session2.txt`.
  - 13 real pages fetched once each with the app's User-Agent (L-027; two Budget Bytes guesses were 404s, no site refused), saved in `B:\Personal\MealPlanner_FoodData\pages\`, run through `WebRecipeParser` and compared with each site's JSON-LD nutrition. After the fixes (kcal per serving, estimate vs site): Turkey burgers 235/233, Pancakes 163/158, Lasagna 459/448, Pot pie 437/412, Chili mac 471/471, Chicken and rice 424/421, Lentil soup 369/367, Chop suey 287/298, Pizza dough 332/322, Meatloaf 328/372 (their beef is fattier), Beef stir-fry 367/268 (our steak is top sirloin lean and fat; theirs lean only), Chicken Parmesan 672/471 (our chicken breast half is 227 g; their numbers fit ~110 g; SR Legacy's "1 piece" is 272 g, so 227 stays). Hummus has no site numbers. Output: `notes\web_pages_estimate_session2.txt`; the dump tests: `notes\zz_dump_*_tmp_test.dart.txt`.
  - Costs vs Budget Bytes' own: Chili mac $2.07 vs their $1.50, Chicken and rice $1.73 vs $1.54 (their ground beef is $4.98/lb, BLS's 2026 average $6.79; their broth is bouillon base, ours a carton).
  - Fixed: `foods.py` phrases (L-084: "X cheese" for provolone, pecorino, romano, gruyere, emmental, chevre, colby; "fresh mozzarella cheese", "pepper jack cheese", "turkey sausage", "beef sausage", "turkey bacon", "canned tomato sauce/puree/paste", "dried basil leaf"; "minced onion" is a fresh onion, "dried minced onion" the powder); pasta by the noodle (22 g) and sheet (16 g) for lasagna; a new food, **bok choy** (FDC 170390; baby bok choy, choy sum, gai lan; by the stem 25 g, "baby" 120 g): 264 foods. A new rule: oil to fry in, flour to dredge in counts ¼ as eaten, at most 60 g, all of it in the cost (D-082's addition).
  - 5 more tests (378 in all); analyze clean.

### Done in 1h session 3 (2026-12-16)
- **Step 2, calibration, second pass** (L-085, D-082 "Added in 1h session 3"): 14 more pages fetched once each (Allrecipes cookies, banana bread, tikka masala, chicken noodle soup, fried rice, mac and cheese, waffles; RecipeTin butter chicken, beef and broccoli, bolognese, Thai green curry; Budget Bytes ramen stir fry; Cookie and Kate quinoa salad; BBC Good Food chilli; one guessed Allrecipes address was a 404, no site refused). 27 pages in all.
  - Close to the sites with no change (kcal, estimate vs site): cookies 149/146, banana bread 247/231, waffles 388/379, mac and cheese 811/845, chicken noodle soup 161/162, fried rice 147/152, quinoa salad 207/205.
  - Fixed: the parser (second measures after a slash, "heaped tsp", "400g can", "2 x 400g tins"), a 5 kg limit on plain counts, 8 new foods and a few phrases (D-082's addition). Thai green curry 11,874 → 436 kcal (site 352), BBC chilli 485 → 358 (380), ramen stir fry 324 → 338 (351). The 25 samples parse and estimate exactly as before (diffed).
  - Not bent to the site, on purpose: butter chicken 690/402, beef and broccoli 409/392 (protein 28/43.5), bolognese 638/510, tikka masala 418/362 (the chicken breast half, as in session 2): each site's own numbers don't add up from its ingredients.
  - Output: `B:\Personal\MealPlanner_FoodData\notes\web_pages_estimate_session3.txt`, summaries `web_pages_summary_before_session3.txt` / `web_pages_summary_session3.txt`.
  - 390 tests; analyze clean. Committed as `3da600d`.
- **Step 3, the recipe page** (D-084), committed and pushed; **not yet seen on a device**:
  - "Per serving" in the facts row: the owner's own cost, else "≈ $2.10" from the estimate. Below it, Calories · Protein · Fat · Carbs per serving, a caption "Estimated per serving · Not counted: …", a chevron; a tap opens "Per serving, estimated" with each line's share.
  - New: `lib/features/recipe/nutrition_parts.dart`, `lib/domain/nutrition/display.dart`, `recipeEstimateProvider` in `lib/data/providers.dart`, `RecipeDetail.ingredientDrafts` (the editor's `toDraft` uses it too). `formatCents` moved from `recipe_screen.dart` to `nutrition_parts.dart`. The edit to `recipe_screen.dart` is 16 lines (imports, the provider watch, the facts row): 1f's merge will conflict there a little.
  - Tests: `test/domain/nutrition/display_test.dart`, `test/features/nutrition_test.dart` (the page, the sheet and its bottom inset, a typed cost winning, no ingredients / none counted, an edit changing the numbers). 397 tests; analyze clean.
- A fork of this session also started on 1h in this folder; it stepped back without changing anything (L-086).
- D-084, L-085, L-086.

### Done in 1h session 4 (2026-12-16)
- **Step 4, a recipe's own nutrition, schema v5** (D-085), committed and pushed; **not yet seen on a device, not on the phone**:
  - `recipes` gets four nullable reals and `nutritionSource` (declared last); `schemaVersion` 5; the upgrade adds them with plain SQL and clears the samples' seed costs (`lib/data/db/old_sample_costs.dart`, frozen). Snapshot `drift_schemas/drift_schema_v5.json`, `test/generated_migrations/schema_v5.dart`, a v4 → v5 case in `migration_test.dart`.
  - `onUpgrade` now runs each step through `step(v)` (`from < v && v <= to`): without it the old migration tests broke once a step added columns (L-087).
  - `ServingNutrition` (`lib/domain/nutrition/serving_nutrition.dart`) on `RecipeDraft` (`nutrition`, `nutritionSource`; `withPhotoAndTags` keeps them), saved by `saveRecipe`, read by `RecipeDetail.ownNutrition` / `toDraft`.
  - The importer reads JSON-LD `nutrition` (`nutritionAmount` in `schema_recipe.dart`). All 27 saved pages run through `WebRecipeParser`: the 26 with nutrition match the sites exactly.
  - `ShownNutrition` (`lib/domain/nutrition/shown_nutrition.dart`) picks own numbers over the estimate, per number; `NutritionFacts` and the sheet (`nutrition_parts.dart`) show "From the site" / "Your numbers" and keep the estimate in the sheet. `recipe_screen.dart`: two lines added in the `NutritionFacts(...)` call (1f doesn't touch those lines).
  - The editor: a "Nutrition and cost" fold (four boxes and the cost, moved from "Cost, tools, planning", now "Tools and planning"); grey "≈" hints from the live estimate (`NumberField.floatHint`, `editor_parts.dart`).
  - The samples lost `costCents` (`sample_recipes.dart`).
  - Tests: migration v4 → v5; `nutritionAmount` and the schema reader (`small_parts_test.dart`); an Allrecipes-shaped page (`web_recipe_parser_test.dart`); the repository round trip; the samples have no cost; `shown_nutrition_test.dart`; four screen tests in `test/features/nutrition_test.dart` (site numbers on the page and sheet, own numbers with no ingredients, the editor keeping the site's exact numbers until changed, the grey hints following the ingredients). 411 tests; analyze clean.
- D-085, L-087.

### Done in 1h session 5 (2026-12-16 to 17; the "Step 5 of h" session)
The owner opened a new session with "do step 5 of h" (it started in `b:\Personal\Meal-Plan_Repo`, 1c4's folder, and worked only in this worktree). It messaged both 1h sessions before editing (L-086).
- **Step 5 written** (D-086), committed as work in progress (see `git log`); **no tests of its own yet, not seen on a device**:

| File | What changed |
|---|---|
| `domain/nutrition/shopping_cost.dart` | `shoppingCost(lines, typed:)` also prices items typed in by hand; `typedItemCost(text)` reads one like an ingredient line (`parseIngredientLine`, then `measure` + `buyingCents`; no amount = one item or package; null for no food, an amount it can't weigh, or food sold by weight with no amount). |
| `features/common/money.dart` (new) | `formatCents`, `approxMoney` (moved from `nutrition_parts.dart`, which re-exports them for `recipe_screen.dart`), `approxTotal` (whole dollars from $10). |
| `data/repositories/recipe_models.dart` | `RecipeCard.protein`, `.cents`, `.costIsEstimate`; top-level `ingredientDraftOf(row)` (used by `RecipeDetail.ingredientDrafts` too). |
| `data/repositories/recipe_repository.dart` | `_toCards` loads the shown recipes' ingredient rows in one query; `_card` works out protein (own, else estimate) and cost (typed, else estimate). |
| `features/library/library_screen.dart` | The tile's facts: time, then `libraryNutritionText(card)` ("26 g protein · ≈ $2.10"), beside the heart; the grid's `mainAxisExtent` uses `max(40, text.scale(32))`. |
| `features/shopping/shopping_providers.dart` | `ShoppingRows.leftCost` (unticked non-staples; hand-added items by `name`). |
| `features/shopping/shopping_screen.dart` | `_Header`'s second line from `costSummary(rows)` ("≈ $34 in all · 2 items not priced" / "≈ $21 for what's left"). Nothing else in the file changed (1c4 rewrote its `build` and menu; expect no conflict there). |

- **Checked:** `dart format` and `flutter analyze` clean; the 127 tests in `library_test.dart`, `shopping_test.dart`, `nutrition_test.dart`, `recipe_repository_test.dart` and `test/domain/nutrition/` pass unchanged; the full suite, **411 tests, passes** (1:25 with `--concurrency=2`), the same count as at `a1b6829`.
- **While it worked:** 1h session 1 reported that, after a compaction, it had written older copies over `foods.py`, `build.py`, `food.dart` and `food_table.dart` here; they were back at `a1b6829` and the step 5 edits were untouched (L-088). Session 1 has stopped 1h work for good: **continue 1h from this section, in this worktree.** The 1c4 session drove the emulator for 1f's checklist with ~1.2 GB of the PC's memory free, so this session built nothing and ran tests with `--concurrency=2`.
- D-086, L-088.

### Next steps for 1h, in order
1. ✅ **The estimator** (1h session 2, above).
2. ✅ **Calibration** (sessions 2 and 3; L-084, L-085). It can go on whenever the owner's own imports show a wrong number. To rerun: copy `B:\Personal\MealPlanner_FoodData\notes\zz_dump_web_tmp_test.dart.txt` to `test/zz_dump_web_tmp_test.dart` and run it alone (`flutter test test/zz_dump_web_tmp_test.dart`); same for the samples' dump. Delete both before committing.
   - Fetch 10 to 20 more pages, one request each, the app's User-Agent, no retries (L-027), into `B:\Personal\MealPlanner_FoodData\pages\`: other kinds of recipe than the first 13 (curries, stir-fries with Asian sauces, baking, soups with bouillon cubes, recipes in grams from UK/Australian sites, breakfasts, salads). Compare kcal and protein with the sites' JSON-LD; look at every "--" (not counted) and every surprising match.
   - Rough edges still open (small, left for now): count units ignore size words ("2 heads baby bok choy" = 2 × 250 g); "juice of 1 lemon" has no quantity for the parser, so it counts nothing (a few kcal); "1 lemon, juiced" counts the whole lemon (close enough); "cooked bacon" has no cooked food; curry pastes use curry powder's numbers (~3× the kcal of a paste, a few tbsp at most).
3. ✅ **Recipe page** (1h session 3, D-084; "From the site" added in session 4). **Seen on the emulator in session 23** (the main folder's "Done in session 23"): a sample, an import, a typed cost, the sheet. Not seen yet: a long "Not counted" list and partial own numbers (small; look when one turns up). The original to-do: look at it on the emulator (a recipe with a long "Not counted" list, the sheet scrolled to the end, a recipe with a typed cost, a sample recipe, an import with site numbers, partial own numbers).
4. ✅ **Schema v5, a recipe's own nutrition** (1h session 4, D-085). **Seen on the emulator in session 23:** the v4 → v5 upgrade kept the data; Budget Bytes' chili imported with its own numbers, shown as "From the site"; the editor's fold and its hints fit at 384 dp. The original to-do: on the emulator, import a real page (e.g. Budget Bytes' chili) and check the page, the sheet and the editor's "Nutrition and cost" fold (the grey hints at 384 dp, the label above them). **No longer applies (D-059: 1h reaches the phone first and keeps v5; 1d2 takes v6):** if 1d2 had reached the phone first with its own v5 (D-083), the plan was to merge `main` in, make 1h's step `step(6)`, `schemaVersion` 6, delete `drift_schemas/drift_schema_v5.json` and `test/generated_migrations/schema_v5.dart` from 1h's side (keep 1d2's), re-run the dump and generate commands, rename the test to v5 → v6 and its `schemaAt(5)` / `DatabaseAtV5`. 1d2's step must use `step(N)` too (L-087).
5. **Library tiles and the shopping list total**: written in 1h session 5 (D-086; what changed is in its table above). **Items 1 to 7 done on 2026-12-17** by the one session the owner kept running (it took over 1f and 1h, see the main folder's PROGRESS and D-059): 10 new tests (`shopping_cost_test.dart` +5 for typed items, `money_test.dart` 2, `recipe_repository_test.dart` +1 for cards' protein and cost, `nutrition_lists_test.dart` 2 widget tests: the tiles and the shopping total as items are ticked). 12 mutations, 11 caught; the one missed (`q > 0` in `typedItemCost`) prices the same either way (an amount of 0 buys one item, or nothing for food sold by weight, as no amount does). The dump of the tiles (25 samples, 27 pages) and a week of 8 sample dinners (≈ $135 for 32 servings, whole packages of each spice) read sensibly; deleted. **421 tests**, analyze clean. Item 8 (the emulator) is done on the combined build in the main folder. The original list:
   1. `test/domain/nutrition/shopping_cost_test.dart`: `typedItemCost`: "2 lemons" (two of whatever `foodById('lemon')` is bought as), "1 lb ground beef" (by weight), "soy sauce" with no amount (one package), "ground beef" with no amount (null: sold by weight), "paper towels" (null), an amount it can't weigh (null); `shoppingCost(lines, typed: [...])` adds the typed items and counts the unpriced ones. Work out the expected cents the way the existing tests do (`centsOf`).
   2. `approxTotal` (a small `test()` file, e.g. `test/features/money_test.dart`): 3427 → "≈ $34", 994 → "≈ $9.90", 999.6 → "≈ $10" (10¢ rounding reaches $10), 4 → "<$0.10".
   3. `test/data/recipe_repository_test.dart`, next to "cards carry the time and first cuisine": a card's `protein`/`cents`/`costIsEstimate` from the estimate (compare with `estimateRecipe`); own protein (`nutrition: ServingNutrition(protein: 30)`) and `costPerServingCents: 250` win (`costIsEstimate` false); no ingredients → both null; after `saveRecipe` with more chicken, the next card from `watchLibrary` has the new protein.
   4. Widget tests in a **new file** `test/features/nutrition_lists_test.dart` (1c4 changed `shopping_test.dart` and `library_test.dart`; a file of 1h's own keeps the merge simple): the Library tile shows `'${gramsText(e.protein)} protein · ${approxMoney(e.cents)}'`, "$2.50" for a typed cost, nothing for a recipe without ingredients. The shopping header, with the setup of `shopping_test.dart`'s `pumpShopping` copied (clock Tue 15 Dec 2026 noon, periods Mon 14 – Sun 20 and Mon 21 – Sun 27, a meal added through `PlanRepository.addMeal`): a recipe with "2 lb ground beef" on Thu 17, plus "2 lemons" and "paper towels" added by hand (`ShoppingRepository(db).addItem(Day(2026, 12, 20), …)`) → "≈ $… in all · 1 item not priced"; tick the beef → "… for what's left"; tick the rest → no cost line, "all ticked". Expected text from `approxTotal(…)` of the domain's numbers, not typed in by hand.
   5. Mutation-check each new test (L-044): copy `lib/` to the scratchpad first and restore from the copy (L-058); `diff -r` afterwards.
   6. **Read it on real data** (L-040, L-042): a throwaway dump test of `libraryNutritionText` for the 25 samples and the 27 saved pages (`B:\Personal\MealPlanner_FoodData\pages\`, as the calibration dump does), and the total of a week's shopping list from the samples. Look for silly numbers; delete the dump before committing.
   7. Format, analyze, full suite (`--concurrency=2` if the emulator is running and memory is low), commit, push.
   8. **Emulator** (ask the other sessions first; check the PC's free memory before building, the main folder's L-068): the tiles at 384 dp (does "26 g protein · ≈ $12.40" fit beside the heart? dark mode too), the shopping header, then steps 3 and 4's emulator items above. Stop the Gradle daemon after the build (`android/gradlew.bat --stop`).
6. **1h part 2, after `main` fast-forwards to `combined-1c4-1f-1h` (D-059), on a new branch from `main` in `b:\Personal\Meal-Plan_Repo`:** the day totals on the Plan tab (`_DaySection`), then 1h's settings on the plan settings screen (cost per meal or week, protein/fat/carbs targets, plan-wide or per day by 1c4's "Set each day on its own" switch; D-052 item 5) and the planner aiming for them. Ask the owner how strict targets should be (a scene with real dates, L-046) before building that part.
7. Each step: `dart format lib test`, `flutter analyze`, `flutter test`, commit (Bash heredoc, Co-Authored-By line), push. Then the emulator (check free memory first, L-068), the phone, the owner's try, and the merge (`git merge --no-ff` with a message file, L-003).

**Known rough edges in `foods.py`** (fix during calibration): brewed coffee's price assumes 1 lb of grounds makes 16 lb of coffee; lemon zest costs nothing (the lemon is bought anyway); "mixed berries" uses blueberries' macros; garam masala, curry pastes and most spice blends use curry powder's; dijon uses yellow mustard's; rice vinegar uses distilled vinegar's; zucchini's trim (0.95) differs from ERS's 0.77 on purpose (L-082). Kept on purpose after session 2's calibration: "steak" (sirloin, rib eye, …) is top sirloin lean and fat (what's sold; Allrecipes counts lean only, ~90 kcal a serving less in a 1 lb stir-fry); a chicken breast is 227 g (Allrecipes' "breast half" is smaller; SR Legacy's piece is 272 g).

---

## Next steps (start here in a new session)

### 0. 2a, the pantry: finish it on `phase-2a-pantry` (D-064, D-065)
`git checkout phase-2a-pantry` in `b:\Personal\Meal-Plan_Repo` (it's on top of `combined-1c4-1f-1h`; if that branch gets more commits first, merge it in). §1 below (the owner's OK, the fast-forward) still stands and doesn't block this. Steps, in order:
1. ✅ (session 28) **Fix the library-order flake (L-092):** a tie-breaker in `RecipeRepository.watchLibrary` that keeps the save order (`recipes.rowid` descending, qualified), then run `test/data/recipe_repository_test.dart` and `test/data/sample_recipes_test.dart` five times in a row. Commit on this branch.
2. ✅ (session 28) **The shopping list uses the pantry** (`lib/features/shopping/shopping_providers.dart`, `shopping_screen.dart`):
   - `shoppingRowsProvider` also watches `pantryItemsProvider` and, for a period that starts after today, `shoppingSourcesProvider(PlanPeriod(today, trip.start.add(-1)))` as `before`; then `pantryCover(lines, items, before: before)`.
   - `ShoppingRow` gets its `PantryCover`. `ShoppingRows` puts planned, non-staple rows with `CoverKind.full` in `staples` ("You probably have"), so they leave the count, the cost and the shared text by themselves.
   - The detail: a covered row says `atHomeText(cover.items)` ("In the fridge · 1 gallon"); a part-covered row keeps its recipes and adds "You have …" (`leftText` of its items).
   - The item sheet: an "At home" part (each item: where, how much, `keepsText`) and **"I'm out of it"** → `pantry.markGone(ids, PantryGone.used)`, a snack with Undo (`restoreGone`).
   - Widget tests in a new `test/features/pantry_test.dart` (`pumpApp`, the clock fixed as in `shopping_test.dart`): an item covered moves to You probably have; one past its date stays; part covered says "You have"; "I'm out of it" brings it back, Undo too.
3. ✅ (session 28) **The Pantry tab** (`lib/features/pantry/pantry_screen.dart`, replacing `ComingSoon`):
   - Sections "Use soon" (`useSoon(today)`, by date), then Fridge, Freezer and Cupboard (by date, then name). A row: `capitalized(name)`, `keepsText` under it (error colour when past its date), `leftText` on the right.
   - `Dismissible`: start to end = **used up**, end to start = **thrown out** (green and red backgrounds with an icon and a word), each with a snack and Undo.
   - Tap → the item's sheet (`showAppSheet`, L-012): how much is left as **chips** (All, ¾, ½, ¼, A little = 1, 0.75, 0.5, 0.25, 0.1; D-065 said a slider, chips are one tap: amend D-065 when built), place chips (`setPlace`), the date (a `showDatePicker` row and "No date"), Used up, Thrown out, Delete ("Added by mistake"). Each choice closes the sheet first, then the snack (D-031).
   - Empty state: "Nothing here yet. Tap + to add what you have at home."
   - Today from `clockProvider`, refreshed on resume like the Shopping tab.
4. ✅ (session 28; the chips changed after the emulator, D-065) **The "+"** (`PantryFab` in `HomeShell`'s `floatingActionButton` switch, index 3, L-018): a sheet with a text field ("2 lb chicken, milk, a dozen eggs…"); Enter adds the line (`pantry.add`), clears it and keeps the focus; under it, what was just added (each with ✕ = `delete`); then chips with the shopping list's items (the period under way, else the next: `shoppingRowsProvider`'s planned lines), one tap each adds it with its amount when the line has one `Amount` (`pantry.addItem(line.name, quantity:, unit:)`). The field's controller and focus node belong to the sheet's `State` (L-023); unfocus before closing (L-010).
5. ✅ (session 28; the sweep runs on start and resume only) **The More tab's switch** and the sweep: a `SwitchListTile` "Count meals as made" with the subtitle "When a meal's day is over, it counts as made unless you mark it Skipped, and its food comes off the pantry. Only from today on." (`autoMadeSinceProvider`; on → `setAutoMadeSince(today)`, off → null). Call `ref.read(planRepositoryProvider).markPastMealsMade()` in `app.dart`'s `initState` and in its `AppLifecycleListener.onResume` (next to `_refreshTimers`), and right after the switch is turned on. Watch widget tests for a query left running at teardown (L-021): if the app-start call makes tests slow or hang, start it only when the setting is on.
6. ✅ (session 28) **Mutation-check** every new test (L-044; copy `lib/` to the scratchpad first and restore from the copy, L-058): e.g. `useOrder`'s date order, `goodOn`'s `isBefore`, `takesFor`'s optional skip, `pantryCover`'s `made` skip and `before`, `setPlace`'s fresh date, `putBackFor`'s `finished` check, `markPastMealsMade`'s since/yesterday bounds.
7. ✅ (session 28) **Read it on real data** (L-040, L-042): a throwaway dump test of `placeFor`/`keepsUntil`/`leftText` for every shopping key in the 25 samples and the saved pages (`B:\Personal\MealPlanner_FoodData\pages\`), and of `pantryCover` for a week's sample list with a few pantry items (milk, eggs, chicken, rice, onions). Look for silly places and dates (bread's 14 days in the cupboard is a known gap, D-065). Delete the dump before committing.
8. ✅ (session 28) **Format, analyze, full suite, commit, push.** Then the emulator (free memory first, L-068): add items by typing and from the list's chips, swipe both ways with Undo, the sheet, mark a meal Made and see the pantry change (and un-mark it), the list's "You probably have", the switch.
9. ✅ (session 28, 23:40:53; `base.apk` SHA-1 `80a36f05…8337`, `firstInstallTime` kept) **The phone:** schema **v6**, so tell the owner in plain words that this update changes how the app stores data again and an older version can't go back on afterwards (their data stays). Ask before installing. The APK is `build/app/outputs/flutter-apk/app-release.apk` from `1dcc907` (SHA-1 `80a36f05…8337`; rebuild if `lib/` changed since). Auto Blocker off (L-013), `adb -s R5GL40DL5CR install -r`, check `firstInstallTime` (2026-12-15 00:26:57) and the installed `base.apk`'s SHA-1. Then tell them what to try, as scenes:
   - after a shop: Pantry → + → tap what you bought (or type "2 lb chicken thighs"), Done; the Shopping tab's "You probably have" then holds those;
   - something used up or gone off: swipe it right (used) or left (thrown out); a half-used carton: tap it → ½;
   - mark tonight's dinner Made (⋮ on the dish): its food comes off the pantry;
   - More → "Count meals as made", if they'd rather not mark meals by hand.
10. **Merge** after their OK, and after `main` has fast-forwarded to `combined-1c4-1f-1h` (§1): `git merge --no-ff phase-2a-pantry -F scratch/merge_msg.txt` (L-003).

### 0e. 1i, adding ingredients by hand and own ingredients, on `phase-1i-ingredient-picker` (D-104, D-105)
1. ✅ (2026-12-21) The pop-up, own ingredients, More → My ingredients; emulator; 705 tests.
2. ✅ (2026-12-21 10:49:26, the APK from `e0aa9b4`'s code, SHA-1 `fd1525de…8804`) On the phone, schema **v10**.
3. **Tell the owner what to try, as scenes:** Library → a recipe → ⋮ → Edit → Ingredients: each row has its calories; "+ Add ingredient": "1 cup" + "chick…" → pick chickpeas → its numbers → Add; "Add another" for the next; tap a row to change it, swipe it away (Undo); a protein bar from the cupboard: type its name → "Add its nutrition" → the label's numbers for "1 bar", the price for "6 bars"; More → My ingredients to fix one. "Type or paste several" is the old box.
4. **Next, D-105 step 2:** the calendar's "+" (Plan → Month, a meal with nothing planned) uses the pop-up; "Save as a meal part" (a name; the Library gets a view of its own for meal parts, the owner's name "Meal part" for now). Ask the owner, as scenes, before building: what the Library's switch looks like (Recipes | Meal parts), and whether a meal part has servings. Then **step 3:** meal formulas ("Sandwich lunch" = 1 Sandwich + 3 Lunch side, no repeats; "Chicken dinner" = chicken + 1 Seasoning + 1 Grain + 1 Canned) and the planner mixing them in. Both may need schema v11 (then 1d2 moves to v12): tell the other sessions.
5. **Merge** after the owner's OK, after `phase-3c-weight-graphs` (it's this branch's base). Merge message for `scratch/merge_msg.txt`:

    1i: add ingredients one by one, with their nutrition; your own ingredients (D-104)

    - The recipe editor's ingredients are a list: "+ Add ingredient"
      asks the amount and the name, suggests names (yours, ones from
      your recipes, the app's foods) and shows what that amount comes
      to; a tap changes a row, a swipe removes it (Undo); "Type or
      paste several" keeps the old box.
    - Your own ingredients, with the label's numbers for an amount and
      an optional price: counted in recipes, the shopping total and
      the food log. More → My ingredients to change or delete them.
    - Schema v10: own_foods.

### 0d. 3c, weight and graphs, on `phase-3c-weight-graphs` (D-102)
1. ✅ (2026-12-21, see the 3c status above; five fixes, L-113) **The emulator:** More → Weight and graphs at 384 dp, light and dark (the charts, the range switch, the week bar, the settings rows); the weight sheet with the keyboard up; the targets sheet (does it scroll, do the height boxes fit); Plan → Month's weight row and target line. **The reminder for real:** set its time a minute ahead, let it ring, type a weight in the notification (with the app open, and with it swiped from Recents): "Saved: …" shows, the app's page updates, and a typo gets the reminder back with "Couldn't read". The waiting notifications should be the next 14 days, none for a day already weighed.
2. ✅ (2026-12-21 00:10:44, `1bea827`) **Ask the owner before installing:** schema **v9**: afterwards only builds with v9 or later install over it (the calendar sessions' v8 builds can't). Then `install -r`, check `firstInstallTime` 2026-12-15 00:26:57 and the installed `base.apk`'s SHA-1.
3. **Tell the owner what to try, as scenes:** tomorrow at 7:30 am the "Weigh-in" notification: pull it down, "Enter weight", type 172.4, send; More → Weight and graphs: Week | Month | 3 mo | Year at the top changes every chart; the trend and, after a week, the change a week; tap a point on the fat line and see the same day on calories, protein and carbs (D-103); Targets: goal, sex, year born, height, how active → "≈ 2,150 kcal · 95 g protein · 70 g fat · 285 g carbs"; Plan → Month: the day's weight and "Target …" under the day's calories; lb or kg in the weight sheet or the page's settings; turning the reminder off or moving it.
4. **Merge** after their OK, in order after `phase-3b-month-calendar` (which waits for 2a and 2b, §0, §0b, §0c). The merge message, for `scratch/merge_msg.txt`:

    Phase 3c: weight, a daily weigh-in reminder, and graphs (D-102, D-103)

    - More → Weight and graphs: one Week | Month | 3 months | Year
      switch for every chart; the weight's trend (a smoothed average,
      with the change a week over the last 4 weeks) and a chart of
      each weigh-in and the trend; line charts of calories, protein,
      fat and carbs against their targets (a point a day, or a week's
      average for 3 months and a year; a tap picks the same day on
      every chart); the weigh-ins (tap to change, swipe to delete
      with Undo).
    - A daily weigh-in reminder (7:30 am, changeable or off) that
      takes the weight inside the notification; none on a day
      already weighed.
    - Targets worked out from height, age, sex, activity and goal
      (Mifflin–St Jeor; fat 30% of the calories, carbs the rest), or
      typed in. lb or kg.
    - Plan → Month: the day's weight and its target.
    - Schema v9: weight_log.

5. **Later (ask the owner):** Health Connect (a smart scale or watch), other measures (waist, steps), the planner aiming at the targets (1h part 2, which can now read `targetsProvider`). Whether the trend's lag in the first week bothers them (start it from the first few days' average?) and whether "Month" should start at the first weigh-in while there are few.

### 0c. 3b, the month calendar and meal times, on `phase-3b-month-calendar` (D-090, D-091; worktree `B:\Personal\Meal-Plan_3b`)
1. **Before installing on the phone:** merge any newer `phase-2b-receipts` commits, and the timer session's fix ("Timer vibrates no ring": a native ring service; it conflicts with this branch in `lib/services/local_timer_alerts.dart` and `lib/main.dart`: keep its ring service **and** this branch's `onOtherTap`/`openedFrom`). Run analyze and the tests, build, check the signer (`fc952658…77de`).
2. **Ask the owner before installing:** this build moves the phone to schema v8, and an older build can't be installed over it afterwards (only builds with v8 or later). Then `install -r`, check `firstInstallTime` 2026-12-15 00:26:57 is kept.
3. **Tell the owner what to try, as scenes:** Plan tab → "Month" at the top (D-101; "Period" goes back): today's meals already counted, tap one for "½ serving" or "Skipped"; "+" on Snack, type "1 apple"; More → Meal times: change dinner to 7:00 pm; on the Calendar, tomorrow's dinner time → "Start cooking at"; the reminder 10 min before. Ask whether reminders came when expected.
4. **Then:** the owner's OK, and the merge (after `phase-2a-pantry` and `phase-2b-receipts` are merged, §0 and §0b). The merge message, for `scratch/merge_msg.txt`:

    Phase 3b: the month calendar and food log, meal times and reminders (D-090, D-091)

    - Plan tab → Month (Period | Month, D-101): a month with each
      day's calories, the shopping days, and per meal what was
      eaten. The plan counts as eaten;
      half a serving, Skipped, and food off the plan (typed with an
      estimate, own numbers, recipes, "same as yesterday").
    - More → Meal times: usual times; each cooked meal reminds 10 min
      before it's time to start, and to prep ahead, thaw and preheat.
      A day's meal can have its own time.
    - Schema v8: food_log and meal_times.

5. **Later (ask the owner):** 3c (weight, its reminder, graphs); the drawer of all tabs they mentioned (D-090); the planner's lead-time rule using these meal times (D-091 Revisit).

### 0b. 2b, receipt scanning, on `phase-2b-receipts` (D-064, D-066 to D-068)
`git checkout phase-2b-receipts` (from `phase-2a-pantry`; if that gets more commits, merge it in). Steps:
1. ✅ (session 29, `95ecd5e`) Part 1: ML Kit, rows, the rules, what each line is.
2. ✅ (sessions 29 and 30, `63df36d`) Part 2: schema v7, the repository, the review screen, "Scan a receipt", tests, the mutation check.
3. ✅ (session 30, `63df36d`) The text of every scan kept in a file for calibration (D-068).
4. ✅ (session 31, 2026-12-18: build of `63df36d`, installed over v6; the pantry kept; the scanner, the review (Kroger, Wed 16, 8 lines, $32.37, HNY BNCH OTS asked about), the sheet, saving dated Wed 16, the text file pulled, all fine. Undo not tapped in time (the snackbar went first; widget tests cover it); dark mode not looked at. Tip: the scanner auto-captures the emulator camera, so in one `adb shell "..."` tap Got it (913,532), Manual (372,2032), then the gallery (240,1784)) **The emulator** (free memory first, L-068; `ListAgents`): build the APK, `install -r` over the pantry build (the v6 → v7 upgrade keeps the pantry), Pantry → + → Scan a receipt → Play services' scanner → import the made-up receipt from the gallery (`scratch/receipt_kroger_like.jpg`, made up, drawn by `python -I scratch/make_receipt.py <out.jpg>`; pushed to `/sdcard/Pictures/`) → the review: rows right, 384 dp, the sheet, the store sheet, dark mode; save → the pantry dated the receipt's day; Undo. The text file appears under `/sdcard/Android/data/com.personal.meal_planner/files/receipts/` and `adb pull` can read it.
5. ✅ (session 31: installed 2026-12-18 09:18:11, `firstInstallTime` 2026-12-15 00:26:57 kept; signer checked) **The phone** (schema **v7**: tell the owner an older version can't go back on afterwards; their data stays; ask before installing, Auto Blocker off, L-013). **Then the new app icon (D-087, `a762709`, same code otherwise) went on at 2026-12-18 09:23:31.** Then tell them what to try, as scenes: after a shop, Pantry → + → Scan a receipt, hold the phone over the receipt (a long one in several photos, top to bottom), fix what it got wrong, Add to the pantry. And that **what the app read is kept as text on the phone** (not the photo) so Claude can improve the reading: scan every receipt they have, even ones that read badly, and back out of those if they like.
6. ⏳ (session 32: the first two, a Lowe's and a Kroger, read and fixed, D-088; keep going as more come) **Calibrate on their receipts** (L-040, L-042), with the owner's OK to copy them: `adb -s R5GL40DL5CR pull /sdcard/Android/data/com.personal.meal_planner/files/receipts/` into `B:\Personal\MealPlanner_Receipts\` (outside the repo: receipts carry card digits, addresses and member numbers). A throwaway test reads every file through `rowsOfPages`, `RuleReceiptParser` and `guessItem` and prints each line; compare with the photo's lines as the owner sees them (or ask for a photo of a hard one). Fix the rules; add each real receipt as a test with its personal lines removed. Diff the output of every file before and after each rule change.
7. **Merge** after the owner's OK, after `phase-2a-pantry` (§0 step 10): `git merge --no-ff phase-2b-receipts -F scratch/merge_msg.txt` (L-003).

### 1. Next: the combined build on the phone, the owner's try, then `main` fast-forwards (D-059)
**Since session 28 the phone has the pantry build (schema v6, `phase-2a-pantry`), so no build of `combined-1c4-1f-1h` alone may go on it any more.** The fast-forward of `main` itself is unaffected (it's only git); the owner's OK for it is still open.
**Where things stand:** the branch `combined-1c4-1f-1h` (pushed) is `b1fe738`, plus the owner's changes `7195bbc` (D-061) and `a43da9d` (D-062), plus docs commits. The APK at `build/app/outputs/flutter-apk/app-release.apk` was built from `a43da9d` (SHA-1 `2782fdca…`, the same build the emulator has). The phone has it too (since 21:42:29). Docs-only commits don't change the APK. If anything in `lib/`, `android/` or `pubspec.*` changes, rebuild: check free memory first (L-068), and stop the Gradle daemon afterwards (`android/gradlew.bat --stop`). After a rebuild, check the APK as session 23 did:
- The signer: `build-tools/36.1.0/apksigner.bat verify --print-certs <apk>` gives `fc952658…77de`, `CN=Meal Planner, O=Personal` (L-015).
- The manifest: `build-tools/36.1.0/aapt2.exe dump xmltree --file AndroidManifest.xml <apk>` lists INTERNET, USE_EXACT_ALARM, RECEIVE_BOOT_COMPLETED, VIBRATE and POST_NOTIFICATIONS, and the three `com.dexterous.flutterlocalnotifications…` receivers.
- The notification icon: `aapt2.exe dump resources <apk> | grep ic_stat_timer` (it must survive the shrinking).

1. **The phone:**
   - Ask the owner to plug it in with Auto Blocker off (L-013). In the same message, tell them in plain words that this update changes how the app stores recipes (schema v5), so an older version can't go back on the phone afterwards (CLAUDE.md). Their data stays.
   - `adb devices` lists `R5GL40DL5CR`. The APK's signer is `fc952658…77de` (`build-tools/36.1.0/apksigner.bat verify --print-certs`, L-015).
   - `adb -s R5GL40DL5CR install -r build/app/outputs/flutter-apk/app-release.apk`.
   - Then `adb -s R5GL40DL5CR shell dumpsys package com.personal.meal_planner | grep -E "firstInstallTime|lastUpdateTime"`: `firstInstallTime` must still be 2026-12-15 00:26:57.
   - It's the owner's own phone: screenshot only with Meal Planner in front, and ask the owner for screenshots of glitches (L-031).
2. ✅ **Told the owner what to try** (session 23); their answers are D-060. Kept for the next build's try:
   - **Plan tab (1c4):**
     - Each day's empty Breakfast, Lunch and Dinner boxes: drag a dish into one and back, or tap one to add a recipe there.
     - ⋮ on a period in the list of periods (tap the dates at the top).
     - Plan meals → Adjust: time (total, prep, cook) and effort for the whole plan, Must include a recipe. Since session 25, the choice "All days at once" | "Each day on its own" at the top. A day's sheet has its own People, Must include and Leave out (D-062).
   - **Shopping:** pull down to refresh; the "≈ $… in all" line under the dates.
   - **Timers (1f):**
     - Tap a step's time on a recipe (Beef tacos has three). The first timer asks to allow notifications.
     - Leave the app and let it ring with the phone on silent. Stop or +1 min from the notification.
     - Two timers at once; the bar above the tabs; More → Timers → New timer.
   - **Nutrition and cost (1h):**
     - The recipe page's Calories, Protein, Fat and Carbs and "Per serving ≈ $…"; tap the row for each ingredient's share.
     - Protein and cost on the Library tiles.
     - Edit → "Nutrition and cost" to type your own numbers.
   - **Ask**, as scenes (L-046):
     - Does the screen stay on while a recipe is open (D-072)?
     - Is the alarm's sound and volume right?
     - Does it matter that pulling down the notification shade silences the alarm (D-070)?
     - Do the costs look about right for what they pay?
   - If a timer rings late: Samsung's battery settings, Meal Planner in "Never sleeping apps".
3. **Fixes the owner asks for** go on `combined-1c4-1f-1h` (D-059): code, tests, the emulator, then the phone again. The owner's notes so far (D-060) are **not** to fix before the fast-forward: they asked for notes only.
   - **Session 24: D-061's day blocks (`7195bbc`) are on the branch, the emulator and the phone (18:10:01).** Its APK was SHA-1 `478e7f81…` (`build/` now has session 25's). Ask the owner how the days look on their phone's own colours. The owner said "first thing", so expect more changes.
   - **Session 25: D-062's Adjust screen (`a43da9d`) is on the branch, the emulator and the phone (2026-12-17 21:42:29, `firstInstallTime` kept).** The APK in `build/` is from it (SHA-1 `2782fdca…`). Told the owner what to try:
     - Plan meals → Adjust → "Each day on its own".
     - Tap Wednesday and set People 2, Must include a recipe and Leave out something. Its row says so.
     - Generate: Wednesday gets that recipe, cooked for 2 (more if the next day eats the leftovers).
     - "All days at once" shows the settings for the whole plan instead. Leftovers, Variety and the two switches are under both.
4. **Once the owner OKs it** (asked at the end of session 23: "Should I make this the main version now, with your notes kept as later fixes?"; if they haven't answered, ask again in one line):
   - `git checkout main && git pull --ff-only && git merge --ff-only combined-1c4-1f-1h && git push origin main`.
   - A docs-only hand-off on `main`:
     - The Status rows say merged (`7dd6edb`, `e40c5f2`, `b1fe738`).
     - PLAN.md's lines for 1c4, 1f and 1h (part 1).
     - CLAUDE.md's "Current phase".
   - Remove the worktrees: `git worktree remove B:/Personal/Meal-Plan_1f`, then the same for `B:/Personal/Meal-Plan_1h`.
     - First check `git status` is clean in each.
     - Each holds a git-ignored copy of `android/key.properties`. The key itself is in `B:/Personal/MealPlanner_Keys/`, and this folder keeps its own `key.properties`.
     - If git refuses only because of ignored build files, use `--force`.
5. **Then ask the owner what's next.** The choices:
   - **D-060's notes:**
     - the timer that only vibrates on vibrate (a bug against D-070);
     - produce prices, and saying what a cost counts;
     - (the Adjust screen's layout was built in session 25, D-062);
     - and their answer on the screen staying on, once they've tried it.
   - **1h part 2:** the day totals on the Plan tab, and targets in the settings. Ask how strict targets should be, as a scene with real dates (L-046).
   - **1d2:** schema v6 (§2).
   - Branch from the new `main`.

**1c4's first emulator check** (session 20) and 1f's checklist (sessions 21 and 23) are done. What each found is in their "Done in" sections. 1f's own plan, with its design notes, is in D-070 to D-072. Its merge message is `e40c5f2`'s (`git log -1 e40c5f2`).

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

### 2. After the phone and the fast-forward: 1h part 2, 1d2, then the rest
**One session does all of it now (D-059).** Ask the owner which comes first, 1h part 2 ("Phase 1h" above, item 6) or 1d2. Each gets its own branch from `main`. The notes below on 1f and 1h are from before they were built; what was built is in D-070 to D-072 and D-080 to D-086.
- **1d2. Shop for recipes** (D-052 item 2, D-053 item 1): a **Shopping list** button on the recipe page (that recipe's list at the servings shown, by aisle, through `buildShoppingLines`) with **Add to shopping list**; **Shop for these** in the Library's selection; the Shopping tab shows a period's list or everything. Ask the owner D-052's and D-053's scenes first (which list the recipes join; ticked items go or stay). Schema v5 or v6 (CLAUDE.md's migration steps, D-041's plain-SQL rule): **1h committed a schema v5 on its branch** (`a1b6829`, `phase-1h-nutrition-cost`, 14:26 on 2026-12-16, D-085), so ask the 1h session before picking 1d2's number; the first to reach the phone takes v5 (D-054), and the other renumbers. **The recipe page (`recipe_screen.dart`, `recipe_parts.dart`) is 1f's file** (D-054): message the 1f session before touching it, or do the recipe page's button after 1f is merged.
- **1f. Timers** (D-010, D-024, D-053; another session's, D-054): no Cook mode switch, the screen stays on with a recipe open (the owner, D-054). See "Timers (1f)" below.
- **1c3. Sides, desserts and drinks:** an option when planning (entrées only stays the default). Each recipe can name the library sides, or the kinds of sides, that go with it; otherwise sides are picked at random among side-dish recipes. D-035 already keeps side dishes, sauces and desserts from being planned as a meal of their own.
- **1h. Nutrition and cost estimates, then daily targets** (in progress now, see "Phase 1h" above): calories/protein/fat/carbs and cost per serving for every recipe, worked out from the ingredients (USDA FoodData Central subset and portion weights, D-016; US national average prices bundled), using an imported recipe's JSON-LD `nutrition` when it has one; the owner can override each. Then rough targets per weekday (cost, time, protein, fat, carbs) that the planner aims for.
- **1e. Prep reminders** (push notifications; also the thaw reminders from 1c2 step 5; the notification service 1f builds), **1g. backup**.
- **Later:** a month calendar on the Plan tab where a tap on a day shows its meals, past days included, as a history (D-053 item 4). **Since D-063 it's Phase 3b, with a food log, and 3c adds weight and graphs**; meal times with "start cooking" reminders go in 1e. Ask D-063's questions before building any of it. Sharing and planning together come in Phase 5.
- **Leftovers tab** (Phase 3) unless the owner asks for it sooner. The leftover options are "enough for now" (the owner, D-054; D-039 item 9 closed).
- **1h's settings** (D-052 item 5; the 1h session's, after 1c4 is merged): cost per meal and per week, protein/fat/carbs, on the settings screen, plan-wide or per day by 1c4's switch.

**Not built yet from 1c/1d (later, if the owner wants them):** a month view and a day view (D-033, D-039 item 1); past days on the calendar; adding "eat out" or "skip" by hand (the data model has the modes); cuisine weights on the settings screen (kept in the JSON); recipe photos on the proposed plan; shopping amounts rounded to what shops sell (packs, cans); merging a hand-added item with a planned one of the same name.

**Timers (1f)** (the plan before session 18; what was built is D-070 to D-072, and what's left is "1f (this branch)" above): D-010 has the full spec: several named timers at once; each stores its **end time**; pause, resume, +1 min, reset, cancel; a timer bar above the bottom nav (and in cook mode) showing the next to finish; a live countdown notification, and an alarm-style one with sound, vibration, Stop and +1 min when it ends; ask once for the exact-alarm permission ("Alarms & reminders"). The owner's entry points (D-024): a **Timer** button on the recipe page where Cook was, and tapping a step's "⏱ 9 min" label (`TimerLabel` in `recipe_parts.dart`) to start that step's timer. Per CLAUDE.md, only a notification service schedules notifications, never a screen; 1e's prep reminders use the same service, so design it for both. The timer math goes in `lib/domain/` with unit tests. Notification packages have native Android parts: build the APK in the same session (L-008), and check the manifest permissions (notifications, exact alarms) and Samsung's battery settings on the phone. Timers could also suggest a step's time from its text ("bake for 25 minutes"), for imported recipes.

### Unverified spots to watch
- Receipts (2b): nothing has run on a device yet. The document scanner is a Google Play services module that may download on first use (needs the internet once; the emulator is a Play image); the "Operation cancelled" message the plugin gives when backing out (`MlKitReceiptScanner.scan`) was read from its source, not seen; ML Kit's real lines and boxes may group differently from `FakeScanner`'s two clean columns; the text log's folder under `/sdcard/Android/data/` must be readable by `adb pull` on Android 16 / One UI 8. The rules are from typical US receipts, not the owner's (D-066).
- Timers (1f): on vibrate, a finished timer only vibrated on the owner's phone (D-060, a bug, later). D-070's known gaps (the ringing stops when the shade opens; a swiped-away alarm; no sound without notifications; Samsung's sleeping apps; a restart; saving at the same instant).
- Imported photos aren't resized (sizes weren't measured; the cap is 15 MB, and the photo choice prefers about 1000 px when a site offers sizes). Worth a look before backup (1g) zips them.
- A photo downloaded by an import that's still loading when Android kills the app stays behind (the same gap as photos picked mid-edit).
- Pages that need JavaScript to show their recipe data won't import (none seen among the sites tried).
- `image_picker`: Android can kill the app while the camera is open (`retrieveLostData` isn't handled). Fine for now; note it if it happens on the phone.
- `formatCents` uses `NumberFormat.simpleCurrency()` with the default locale (en_US → "$").
- Photos left behind if the app is killed mid-edit aren't cleaned up. A sweep could come with backup (1g).
- Dragging a step while its box has focus: each tile now owns a `FocusNode`, and the drag proxy is a separate tile with its own. Check on the phone that dragging keeps the text and the keyboard behaves.

### Merge messages for 1c4, 1f and 1h part 1
Already written: they are the messages of the merge commits on `combined-1c4-1f-1h` (`git log -1 7dd6edb`, `e40c5f2`, `b1fe738`), and `main` will get them as they are when it fast-forwards (D-059).

### Merge message for `phase-2a-pantry` (step 10; update "Checked" once the phone has it)
```
Phase 2a: the pantry

- Schema v6 (D-065): pantry items (name, shopping key, amount, share
  left, fridge/freezer/cupboard, added and good-until days), what each
  made meal took, and app settings. Places and dates come from the
  food storage table, read on every sample and saved recipe (herbs and
  greens in the fridge, bananas out, cupboard bread 3 days).
- The Pantry tab: "Use soon", then Fridge, Freezer and Cupboard. Swipe
  right for used up, left for thrown out, each with Undo. Tap for how
  much is left (All, ¾, ½, ¼, A little), the place, the date, Delete.
- Its "+": one typed line at a time ("2 lb chicken thighs"), the
  keyboard staying up, or one tap per chip from the shopping list
  (ticked first; the amount only when it's how food is sold; "Freeze
  it" items go in the freezer). Chips stay put; a second tap takes one
  back out.
- The shopping list: what the pantry has, good on the meal's day, moves
  to "You probably have" ("In the fridge · 6"); a part says "You have
  ½ lb". Meals before a later period's shopping day use the pantry
  first. "I'm out of it" in the item's sheet, with Undo.
- Marking a meal Made takes its food off the pantry; Planned again
  puts it back. More → "Count meals as made" counts meals as made once
  their day is over, from the day it's turned on.
- Library and pantry order no longer flake for rows saved in the same
  millisecond (L-092).

Tests: 537 (491 at the combined build). Checked on the emulator (incl.
the v5 → v6 upgrade) and on the phone.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
```

### Merge message for `phase-2b-receipts` (§0b step 7; update "Checked" and the test count first)
```
Phase 2b: receipt scanning

- Pantry → + → "Scan a receipt": Google Play services' document
  scanner (edges, crop, several photos for a long receipt, or from
  the gallery; no camera permission) and on-device text recognition
  (D-066). The photos are deleted once read.
- The rules (D-066): rows rebuilt from where the text is (names and
  prices come as two columns), items with their prices, weights and
  counts matched by their arithmetic, savings taken off, tax, fees and
  deposits dropped, the store, the day and the total. Receipt
  shorthand spelled out, brands dropped, sizes read as amounts.
- What each line is: the owner's earlier answer for that store, not
  food (paper towels, cat food…), a shopping list name, 1h's food
  table, the aisles; else "What's this?".
- The review (D-067): store and day, "What's this?" first, then Food,
  then Not food folded; a line's sheet (type what it is, a shopping
  list name, Not food, Skip); a warning when lines are missing.
  "Add N items to the pantry" dates them the day shopped, with Undo.
- Schema v7: receipts, their lines (the price history) and the
  answers remembered per store (D-004).
- What each scan read is kept as text in the app's folder on the
  phone, to calibrate the rules on real receipts (D-068).
- Calibrated on the owner's first real Kroger receipt (D-088): the
  tax letter and weights as text recognition misreads them, names
  that keep the kind ("2% milk", "80/20 beef patties") and drop
  brands, known or not; hardware stores' lines are not food.
- The Pantry tab (D-089): chips for the place and the food group, a
  search, and the same food bought twice as one row (a swipe takes
  the first, a tap lists each).

Tests: N (537 at the pantry). Checked on the emulator (incl. the
v6 → v7 upgrade) and on the phone.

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
| `data/db/database.dart` | `AppDatabase([QueryExecutor?])`: the default is the file `meal_planner`; tests pass an in-memory one. `schemaVersion` 5 (v2: D-032, v3: D-036, v4: D-041, v5: D-085; each upgrade step runs through `step(v)`, L-087), seeding, foreign keys. |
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
4. Build and install: `flutter build apk --release --split-per-abi`, then `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-x86_64-release.apk` (since 2026-12-27 the emulator has a split build, code 4001; the universal `app-release.apk`, code 1, is refused there now, L-284). If its screen is asleep (black screenshots, lost taps), send `input keyevent KEYCODE_WAKEUP` in the same command as the tap.
5. Launch: `adb shell monkey -p com.personal.meal_planner -c android.intent.category.LAUNCHER 1`.
6. Screenshot: `adb exec-out screencap -p > scratch/shot.png` (`scratch/` is git-ignored). To take two in one device-side command (a choice, then its snack's Undo, L-041): `adb shell "input tap X Y; sleep 1.2; screencap -p /sdcard/d1.png; …"`, then `adb pull`. **In Git Bash, start the command with `export MSYS_NO_PATHCONV=1;`** (L-069): otherwise every unquoted `/sdcard/d1.png` (`adb pull`, `adb shell rm`, `adb shell screencap -p /sdcard/…`) is rewritten to `C:/Program Files/Git/sdcard/d1.png` (paths inside a quoted `adb shell "…"` string are left alone).
7. Drive it:
   - `adb shell input tap X Y` (pixels on the 1080×2340 screen; dp × 2.8125 = px). The bottom-nav labels sit at y ≈ 2090; tab x centers are about 108, 324, 540, 756 and 972.
   - `input text "word%sword"` (`%s` is a space);
   - dark mode: `adb shell "cmd uimode night yes"`.
   - To hide the keyboard in a sheet, tap the nav bar's "v" at about (121, 2270). **Not `input keyevent 111` (Esc): it closes the whole sheet**, like back.
   - On the Plan tab, a tap on a dish opens its recipe page; its ⋮ (x ≈ 955) opens the meal sheet. "Plan meals" sits at about (840, 1856); its sheet's Generate at about (838, 2092). Swipe the list with `input swipe 300 1600 300 500 600` (wait a second or two after launching first, or the swipe is lost).
8. Share a link to the app, as Chrome does (works whether it's open or closed): `adb shell "am start -a android.intent.action.SEND -t text/plain --es android.intent.extra.TEXT 'https://www.loveandlemons.com/hummus-recipe/' -n com.personal.meal_planner/.MainActivity"`. Check it's a share target: `adb shell cmd package query-activities --brief -a android.intent.action.SEND -t text/plain`.
   - Shared **text** works the same way: put the multi-line text in a bash variable and pass `--es android.intent.extra.TEXT '$TEXT'` (add `--es android.intent.extra.SUBJECT '…'` for a subject). Don't escape `$` or newlines: inside single quotes the device shell keeps them as they are (escaping `$` put stray backslashes into the text in session 4). Avoid `'` in the text.
   - The selection menu's "Add recipe": `-a android.intent.action.PROCESS_TEXT --es android.intent.extra.PROCESS_TEXT '…'`.
9. Which app is in front: `adb shell dumpsys activity activities | grep -m1 topResumedActivity`. **Which build is installed** (several branches share the emulator; `lastUpdateTime` doesn't say whose): `P=$(adb shell pm path com.personal.meal_planner | sed 's/package://' | tr -d '\r'); adb shell sha1sum "$P"`, then compare with the `app-release.apk.sha1` Flutter writes next to each APK (`build/app/outputs/flutter-apk/`, in each worktree).
10. When the phone and the emulator are both connected, pass `-s R5GL40DL5CR` (phone) or `-s emulator-5554` to adb, and `-d` with the same ID to `flutter run`.
11. **A second, different phone** (D-274; set up 2026-12-27): `Pixel_3a_API_30`, Android 11, 393×807 dp.
   - Start: `"$LOCALAPPDATA/Android/Sdk/emulator/emulator.exe" -avd Pixel_3a_API_30 -memory 1536 -no-snapshot-save -no-boot-anim -port 5556` in the background. It's `emulator-5556`, so it can run next to `emulator-5554` with about 2.5 GB of RAM free (check first, L-068). Boot takes about a minute. Shut it down with `adb -s emulator-5556 emu kill`.
   - Install **`app-x86_64-release.apk`** from `flutter build apk --release --split-per-abi`, never the arm64 one (L-281).
   - Its Play services is too old for ML Kit's scanners. They fail with the app's own message.
   - **To open a test file** (L-282): put it alone in a folder, serve it with `python -I -m http.server 8765 --bind 127.0.0.1` from that folder, then `adb -s emulator-5556 shell am start -a android.intent.action.VIEW -d "http://10.0.2.2:8765/<name>" com.android.chrome` and tap Open on Chrome's download bar. Stop the server afterwards. A test `.mealplan`: a short Dart script in `scratch/` that calls `writeRecipeFile` (`lib/domain/recipes/recipe_file.dart`), run with `dart run` from the worktree.

**As of session 28 the emulator has the pantry build from `1dcc907`** (schema **v6**, SHA-1 `80a36f05…8337`; installed with `install -r` over this session's earlier builds (`8554634`, `750227a`) and session 25's `a43da9d`; `firstInstallTime` 2026-12-14 22:45:42). Its pantry: Eggs (8, fridge, until 7 Jan), Boneless chicken thighs (1½ lb, freezer), Carrots (2, fridge, from a chip); chicken thighs and lemons were added and taken out again. **"Count meals as made" is on** (since Thu 17); Chicken fried rice on Thu 17 was already Made. The sweep itself wasn't watched on a device (only widget tests cover it, at start and on resume): the first start after midnight should mark Thu 17's Shakshuka made and take 4 eggs; look when the emulator is next started. Light mode again at the end. Earlier sessions' state below still holds otherwise. **As of session 24 it had the build from `7195bbc`** (SHA-1 `478e7f81…`, D-061's day blocks; light mode; the data as below). It was shut down at the end of session 24 (`emu kill`); start it as below. **Before that, in session 23, it had the combined build** (`combined-1c4-1f-1h` at `b1fe738`, SHA-1 `a617f192…`, **schema v5**; no timer running; POST_NOTIFICATIONS and USE_EXACT_ALARM granted; light mode), installed over 1f's (`fb11fe6`), which went over 1c4's and 1c2's. To start it when it's off: `"$LOCALAPPDATA/Android/Sdk/emulator/emulator.exe" -avd Medium_Phone_API_36.1 -no-snapshot-load` in the background, then wait for `getprop sys.boot_completed` = 1 (about 40 s; check free memory first, L-068). Sessions 18 to 23 saved no plan and undid or dragged back every move, so the data below still holds. Session 23 also typed a cost on BEST Hummus and cleared it, and imported Budget Bytes' One Pot Chili Mac and deleted it (soft delete: it's in the database with `deletedAt` set). Earlier: the emulator had the 1c2 build from `8c423be` (session 17: everything of 1c2; **schema v4**; sessions 15 to 17 only generated plans and backed out, so the data is as session 14 left it), light mode, with the samples, "Cheese toast", an imported "BEST Hummus", "Perfect Roast Chicken" (Food Network), "Two-Egg Omelette" from text, and **one shopping period, Mon 14 – Sun 27** (made from the old plan by the upgrade; its first day moved to Mon 14 in session 11; 2 weeks long since session 13). Session 14 saved a plan from "Plan meals" for **Tue 15 – Sun 27**: the locked or hand-added meals stayed (Two-Egg Omelette locked on Wed 16's breakfast; Sat 19/Sun 20's meals), the rest was planned again. **"Last used"** now has an "Every Tuesday: lunch from leftovers, dinner" rule. The shopping list there has no ticks, no hand-added items and the default staples. The Reminders app is installed there too (with sample data), and its sessions use the emulator as well: don't uninstall it or clear its data, and ask a busy session before driving the emulator. Tap coordinates on a sheet: take a screenshot first (L-038). The Plan tab's "Plan meals" button is at about (840, 1856); the Shopping tab's share button at (877, 147).
12. **Two people, two devices** (2026-12-28): the phone is the owner's account, `emulator-5554` their second one (signed in, stays so across restarts).
   - `bash tool/adb_shot.sh <name> "input tap X Y"` taps and takes a screenshot only while Meal Planner is in front; `DEV=emulator-5554` for the emulator, `W=` seconds to wait. The emulator's y is 29 px less than the phone's (shorter status bar), except in sheets anchored at the bottom.
   - Ask the owner before driving the phone. "NOT IN FRONT" means they're using it: do the emulator's part and ask.
   - A change takes 1-2 s to reach the other device: wait 3 s before calling it missing.
   - Test leaving a plan from the emulator, so the kept copies don't land in the owner's own plan. Delete test plans afterwards, and check: `supabase db query --remote --read-only "select count(*) from public.shared_plans where deleted_at is null"`.
   - If the emulator doesn't respond, or its window is off the screen: L-287.

## Environment notes
- Windows 11. Flutter 3.38.7 at `B:\MoreApps\Flutter\flutter` (on PATH), Dart 3.10.7, Java 17 (Eclipse Adoptium), Android SDK at `%LOCALAPPDATA%\Android\Sdk` (platforms 34 and 36, build-tools 36.1.0). **Shared with Reminders: don't `flutter upgrade`.** The app targets SDK 36 (Android 16), so predictive back applies (L-014).
- **Code generation:** `dart run build_runner build --force-jit` (L-016).
- **Tests with the database** use `NativeDatabase.memory()`. On Windows, sqlite3 2.9.4 falls back to the system's `winsqlite3.dll` when there's no `sqlite3.dll`, so no setup is needed.
- adb isn't on PATH: `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`. To check an APK's signer, use `build-tools/36.1.0/apksigner.bat verify --print-certs <apk>` (L-015).
- Phone: Galaxy S25 FE, model `SM-S731U1`, adb serial `R5GL40DL5CR`, Android 16 / One UI 8. 1080×2340 px at density 450 = **384×832 dp**, **3-button navigation**. USB debugging is already on (set up for Reminders); Auto Blocker must be off to install (L-013).
- Emulator: `Medium_Phone_API_36.1` (x86_64 Google Play image), set up to match the phone. A second one, `Pixel_3a_API_30` (Android 11, Google Play image, files in `B:\Personal\MealPlanner_AVD\`), for checks on another kind of phone ("How to check screens", item 11).
- **Command-line SDK tools** are installed since 2026-12-27 (`%LOCALAPPDATA%\Android\Sdk\cmdline-tools\latest`, 24.0.0). `sdkmanager.bat` and `avdmanager.bat` need `JAVA_HOME=C:\Program Files\Android\Android Studio\jbr`. This `sdkmanager` takes package names with `/` (`system-images/android-30/google_apis_playstore/x86_64`): the old `;` form says "Package … not found" and still exits 0. `avdmanager` still takes `;`.
- `flutter doctor` warned about cmdline-tools and licenses before they were installed. That's harmless (L-001). Gradle cache trouble: L-002. Git commits: Bash with a heredoc (L-003).
- Python 3.10 is installed (handy for one-off data prep, e.g. trimming the USDA datasets in Phases 2 and 4). Node and the `gh` CLI aren't installed.
