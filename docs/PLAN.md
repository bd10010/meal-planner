# Meal Planner App: Implementation Plan (Android / Flutter, local-first)

> **Note:** This is the plan as approved on 2026-12-14. Later decisions in `docs/DECISIONS.md` override it where they differ. Current status: `docs/PROGRESS.md`.

## Context
You're a student who now cooks for yourself and wants to spend as little time as possible deciding what to eat and what to buy. The app stores your recipes and builds a weekly meal plan from them using your constraints: days and meals, time, effort, cuisine mix, budget and number of people. It puts the plan on a calendar and makes a shopping list. Later it also tracks your pantry (from receipt scans) and your leftovers, so the plans and lists get smarter. v1 runs fully locally on a Samsung Galaxy S25 FE. Social features (shared recipes, profiles, chat) come much later, but the data model is designed now so they won't need a rewrite.

The repo (`b:\Personal\Meal-Plan_Repo`) is empty and not yet a git repo. The machine already has Flutter 3.38.7, Android Studio, the Android SDK (API 34 and 36) and JDK 17. An earlier project on this PC, Reminders (`B:\Personal\Reminder_Repo`), uses the same stack and the same phone. Its doc system, GitHub setup and lessons learned are reused here.

### Is it feasible? Yes.
Everything in v1 is standard mobile work, and all of it runs offline on the S25 FE. The hard parts are about accuracy, not about whether they can be built:

| Hard part | Why | How the plan handles it |
|---|---|---|
| Receipt scanning | Receipts use abbreviations ("GV WHL MLK 1G") | OCR, then a parser, then a quick review screen. The app remembers every correction, so the next receipt from the same store matches automatically |
| Recipe from a photo | Recipe layouts vary a lot | OCR plus rules (headings, lines that start with quantities) fill the form for you to review. An AI parser can plug in later |
| Nutrition and shelf life | They can only be estimates | Bundled public USDA datasets (FoodData Central, FoodKeeper), shown as "estimate" |
| Cost | There is no price data until you scan receipts | Optional manual cost in Phase 1. From Phase 2, receipt prices fill it in automatically |

**The easy win is URL import.** Almost every major recipe site embeds a machine-readable schema.org `Recipe` block (JSON-LD) so it shows up in Google results. Reading that block fills in the ingredients, steps, times, servings and photo reliably, with no AI.

## Decisions (confirmed)
- **Flutter/Dart.** Android only for now; iOS can be added later from the same code.
- **Offline-first.** On-device OCR (Google ML Kit) plus rule-based parsing, with review screens. Parsers sit behind a `RecipeParser` / `ReceiptParser` interface, so an on-device or cloud AI can replace them later.
- **Claude writes the code phase by phase.** You run it on your phone, test it and steer. Every sub-phase ends with something you can use on the phone.
- **First goal:** recipes, then plan, then calendar, then shopping list.
- **GitHub:** private repo `bd10010/meal-planner` over HTTPS, using the GitHub sign-in already saved in Git Credential Manager (the same as Reminders: no SSH key, no `gh` CLI). **Claude commits; you push.**
- **One branch and one pull request per sub-phase** (from Phase 1a on).
- **Tracking lives in .md docs in the repo**, written mainly so every Claude session can pick up where the last one stopped. No GitHub issues or project board.

## Project docs (built in Phase 0a, kept up to date as we go)
These docs are written mainly for Claude: a new session must be able to continue from them alone, without the old chat. You can read them at any time to see where things stand. The setup matches what already works in Reminders.

| File | Holds | Updated |
|---|---|---|
| `CLAUDE.md` | Entry point, loaded automatically every session: what the app is; "read these docs first"; the rules for keeping docs current; commands (including adb and emulator paths); architecture rules; hazards (never change the app ID or signing key, never commit keys, schema changes need a migration); current phase | When the rules or the phase change |
| `docs/PLAN.md` | This plan: roadmap and phases | When scope changes (DECISIONS records why) |
| `docs/PROGRESS.md` | Status; a done checklist per sub-phase; exact next steps; dated session log; ready-to-paste PR title and description for the current branch | End of every session and sub-phase |
| `docs/DECISIONS.md` | `D-0NN` entries: Decision / Why / Rejected / Revisit if. Reversing one means a new entry, with the old one marked "Superseded by". Wins over PLAN.md where they differ | Whenever a decision is made |
| `docs/LESSONS.md` | `L-0NN` entries: Symptom / Root cause / Fix / **Rule** | Whenever a bug's root cause is found or something costs real time |
| `README.md` | Short: what the app is, how to build and install it | Rarely |

**Starting decisions:**
- Flutter, Android only.
- Offline-first, with pluggable parsers.
- A data model ready for sync (UUIDs, owner, visibility, soft delete).
- Drift + Riverpod + go_router.
- Phase 1 order: recipes, plan, shopping list.
- Permanent app ID and signing key.
- GitHub repo and branch/PR workflow; docs-only tracking.
- Presets, exclusions and timers are in Phase 1.
- `dart format` on all code from day 1 (Reminders can't do that only because its code was hand-formatted).

**Starting lessons, carried over from Reminders** (same PC, phone and Flutter version). Each one is marked "from Reminders L-0NN".
- **Builds and tooling:**
  - The `flutter doctor` warnings about cmdline-tools and licenses don't block builds.
  - Gradle cache corruption: stop the daemons first, then delete only the folder named in the error.
  - The Kotlin "different roots" warning is harmless.
- **Git:** make multi-line commits from Bash with a heredoc, never from PowerShell.
- **Starting the project:** delete the template's counter test when replacing `main.dart`.
- **Packages and APIs:**
  - `dynamic_color`: pin 1.8.1 and turn it off in widget tests.
  - After adding any package with native code, build an APK in the same session. Judge success by flutter's exit code, not through `| tail`.
  - Check Flutter APIs against the local SDK source for deprecations.
- **UI:**
  - A SnackBar with an action needs `persist: false`.
  - Unfocus text boxes before opening sheets (otherwise the keyboard pops back up).
  - Open every bottom sheet through one helper that wraps it in `SafeArea(top: false)`.
- **Testing on the phone:**
  - Check layouts at the phone's real size: 384×832 dp, 3-button navigation, density 450. The emulator is set up to match.
  - Driving the emulator with adb: turn off stylus handwriting first, and send one back press at a time.

## Git workflow
- **Phase 0 commits go straight to `main`**, since there's nothing to protect yet.
- **From Phase 1a, each sub-phase gets its own branch**, e.g. `phase-1a-recipe-library`:
  1. I create the branch from `main`, commit as I go, and update the docs. The last commit records the finished sub-phase.
  2. You publish the branch (VS Code's Sync / Publish Branch button). GitHub then shows "Compare & pull request": open the PR and paste the title and description I give you (they're also in `PROGRESS.md`).
  3. You test on the phone, where I've installed the build. Fixes go on the same branch, and you sync again.
  4. You merge the PR on GitHub, then switch to `main` locally and Sync. I start the next branch from the updated `main`.
- **Never committed:** `android/key.properties`, `*.jks`, `*.keystore`.

## Tech stack
| Concern | Package |
|---|---|
| Local DB | `drift` + `drift_flutter` (SQLite, reactive queries, migrations, FTS5 full-text search) |
| State / navigation | `flutter_riverpod`, `go_router` (bottom nav: Plan · Library · Shopping · Pantry · More) |
| UI | Material 3 + `dynamic_color` pinned to 1.8.1 (picks up your Samsung theme colors; 1.9 breaks the build on AGP 8, as found in Reminders), `table_calendar` |
| Photos | `image_picker`, `path_provider` (files in the app folder, file paths in the DB) |
| URL import | `http` + `html` (JSON-LD extraction), `receive_sharing_intent` (share a link from Chrome into the app) |
| Notifications | `flutter_local_notifications` + `timezone` (prep reminders, plus timer notifications with a live countdown and an alarm when time is up) |
| OCR (Phase 2) | `google_mlkit_document_scanner` (crop/deskew camera UI) + `google_mlkit_text_recognition` |
| Backup | `archive` + `share_plus` / `file_picker` |
| Misc | `uuid`, `intl`, `wakelock_plus` (keeps the screen on while a recipe is open) |
| Dev | `build_runner`, `drift_dev`, `flutter_lints`, `flutter_test` |

## Architecture
```
lib/
  main.dart, app.dart                 theme, router, bottom nav
  data/
    db/tables/*.dart, database.dart   Drift schema + migrations
    repositories/                     recipe_repo, plan_repo, shopping_repo (pantry_repo later)
    seed/                             tag lists, sample recipes (dev button)
  domain/                             pure Dart, no Flutter imports, fully unit-tested
    planner/      plan_settings.dart, planner_engine.dart, scoring.dart
    ingredients/  ingredient_line_parser.dart, units.dart, scaler.dart
    shopping/     shopping_aggregator.dart
    timers/       timer_logic.dart (time left, pause/resume, +1 min)
  importers/
    recipe_parser.dart                interface: html/text -> RecipeDraft
    jsonld_recipe_parser.dart         (Phase 1)
    heuristic_text_parser.dart, receipt_parser.dart   (Phase 2)
  features/  library/ recipe_detail/ recipe_edit/ plan_wizard/ calendar/ shopping/ timers/ pantry/ settings/
assets/data/   FoodKeeper, FoodData Central subset (later phases)
test/          mirrors domain/ and importers/, with fixtures
```
Data flows one way: UI → Riverpod providers → repositories → Drift. The planner and the parsers are plain Dart functions, so they can be tested exhaustively and could later run on a server.

**Ready for social and sync from day 1 (no extra cost now):** UUID keys, `createdAt`/`updatedAt`, soft delete (`deletedAt`), plus `ownerId` (a local "me" profile) and `visibility` (private/public) on recipes. Comments and likes are their own tables with an `authorId`. Adding a backend later (Supabase, D-271) then means syncing tables, not migrating every row. Only what's shared goes online; everything else stays on the phone (D-270).

## Data model (core)
- **recipes:** title, description, cover photo, base servings, prep/cook/total minutes, effort (easy/medium/hard), `leadTimeHours` + advance-prep notes (marinate, thaw, soak), fridge days, freezer days, freezing instructions, reheating instructions, cost per serving (manual now, automatic from Phase 2), rating 1–5, favorite, times cooked, last cooked, source type (manual/url/photo), source URL, macros per serving (Phase 4), owner/visibility/timestamps.
- **tags** (kind: cuisine | method | mealType | course | diet | custom) + **recipe_tags**. This is many-to-many, so a recipe can have several cuisines. Seeded with a long list you can add to:
  - Cuisines: Italian, Mexican, Chinese, Japanese, Korean, Thai, Indian, Mediterranean, American, Southern, Cajun, Tex-Mex, …
  - Methods: oven, air fryer, stovetop, slow cooker, Instant Pot, grill, microwave, no-cook, sheet pan, one-pot.
- **recipe_variants:** other ways to cook the same recipe (oven vs air fryer), each with its own times and method tag. **recipe_steps:** order, text, photo, timer, `variantId` (null means the step applies to every variant).
- **recipe_ingredients:** group (e.g. "Sauce"), quantity, unit, `ingredientId`, raw text, note, optional. **ingredients:** canonical name, store aisle category; later, links to shelf-life and nutrition data.
- **recipe_tools**, **comments**, **likes**.
- **plan_presets:** name, settings (JSON), last used, is default. Settings are stored relative to the week (weekdays, "the next shopping day"), not as fixed dates, so a preset works for any week.
- **meal_plans:** date range + the settings used (stored as JSON, so you can regenerate with the same settings). **planned_meals:** date, slot (breakfast/lunch/dinner/snack), mode (cook/leftovers/frozen/eat out/skip), recipe, variant, servings, locked, status (planned/made/skipped).
- **shopping_lists / shopping_items:** ingredient, quantity, unit, aisle, checked, which meals need it.
- **timers:** label, optional recipe + step, duration, end time, time left when paused, state (running/paused/done). Timers store the time they end, not a counter, so they stay correct when the screen is off or the app is closed.
- Phase 2 and later: locations, pantry_items, receipts, receipt_lines, receipt_aliases (learned "receipt text → ingredient"), price_history, prepared_dishes (leftovers); food_log and weight_log (Phase 3b/3c), and a meal time on planned_meals (1e) (D-063).

## Meal plan generator (core of the app)
**Saved presets.** Save the wizard settings under a name, e.g. "School week", "Exam week (all easy)", "Friends over Saturday". The Plan tab lists your presets: tap one, then **Generate**, with no settings to touch. You can also open a preset to adjust it for one week only, or save the changes back to it. Mark one preset as the default; the last settings you used are always kept as an extra "Last used" preset.

**Wizard options:**
- Shopping day and the period it covers (e.g. Sunday to Saturday).
- Which days and which meals to plan.
- Mode for each slot: auto, cook, leftovers, frozen, eat out or skip, with presets such as "all dinners".
- Per-day limit on active time and effort ("easy Monday").
- Number of people.
- Cuisine control: weight sliders (turned into probabilities), a cuisine pinned to a specific day/slot, or "any".
- Weekly budget cap.
- Variety: no repeats within N days, a maximum per cuisine.
- Boost favorites and high ratings.
- "Cook once, eat twice" (extra servings become leftovers later in the week).
- Whether recipes that need advance prep are allowed.
- **Exclusions:** leave specific recipes out of this generation ("had it last week"), exclude whole types by tag (a cuisine, a cooking method, a meal type, a diet tag, e.g. "no Indian, nothing that needs the oven"), and optionally exclude ingredients ("no mushrooms this week"). Exclusions are part of the settings, so presets save them too. A recipe can also be set to "don't auto-plan": it stays in your library but is never picked automatically.
- Pantry/location to cook from (Phase 2).

**Algorithm.** Plain Dart. Each plan uses a random seed: the same seed gives the same plan, and "Regenerate" uses a new seed to get new picks.
1. List the open slots in date order, skipping locked slots and slots that aren't "cook" or "auto".
2. For each slot, apply hard filters: excluded recipes, tags and ingredients, "don't auto-plan" recipes, meal-type tag, that day's time/effort limit (each variant is checked, and the one that fits is chosen), pinned cuisine, repeat window, whether advance prep is allowed.
3. Score each remaining candidate. Higher for: cuisine weight, rating/favorite, sharing ingredients with recipes already picked this week (less to buy and less waste), and from Phase 2 using pantry or soon-to-expire items. Lower for: recipes cooked recently.
4. Pick by weighted random choice. If the recipe makes more servings than the people being fed and leftovers are allowed, fill the next suitable open slot with "leftovers of X".
5. Budget pass: if the estimated total is over the cap, swap the most expensive picks for cheaper candidates until the plan fits, or warn that the budget can't be met.
6. Return the plan with warnings, e.g. "only 2 recipes fit Tuesday's 15-minute limit".

**Editing, before or after generating:** lock a slot, ask for a different meal in one slot, pick a recipe from the library, move, delete, change servings, regenerate only the unlocked slots.

**Prep reminders.** For each planned recipe that needs advance prep, schedule a local notification at the meal time minus the lead time. Meal times come from per-slot defaults (e.g. dinner at 6:00 pm). Example: "Take the chicken out of the freezer tonight for tomorrow's dinner." Reminders are rescheduled whenever the plan changes.

## Cooking timers (several at once)
- **Starting a timer:** from anywhere, as a quick timer (1/3/5/10/15 min or a custom time). From a recipe step that has a time, tap "Start 12:00 timer" and the timer is named after the step and recipe (e.g. "Pasta: boil").
- **Any number at once,** each with its own name. The timers screen lists them with the soonest-finishing first. Each one has pause/resume, +1 min, reset and cancel.
- **Timer bar:** while any timer is running, a small bar above the bottom nav (and on the recipe page) shows the next one to finish. Tap it to open the timers screen.
- **Screen off or app closed:** each running timer shows a notification with a live countdown. When time is up, an alarm-style notification plays a sound and vibrates, with "Stop" and "+1 min" buttons. Timers are restored when the app reopens, because they store their end time.

## Shopping list
1. Collect every "cook" meal in the period and scale each recipe to its servings.
2. Normalize units: mass to mass, volume to volume; counts stay separate.
3. Merge the same ingredient across recipes and group by aisle.
4. Show a checkable list where you can also add items by hand, and share it as text.

From Phase 2, it subtracts what's in the pantry at the chosen location, labels items as have / need / low, and always re-buys anything marked spoiled.

## Phases

### Phase 0: Repo, docs and setup (first)
**0a. Git repo + project docs** (first commit, on `main`)
- `git init -b main` in `b:\Personal\Meal-Plan_Repo`. Write `CLAUDE.md`, `README.md`, the four `docs/` files with their starting entries (see "Project docs"), and a `.gitignore` that also ignores the signing files. Commit.
- **You:** on github.com, create an **empty, private** repo named `meal-planner`, with no README, license or .gitignore (anything there would clash with the local history).
- **Me:** `git remote add origin https://github.com/bd10010/meal-planner.git`.
- **You:** push with VS Code's Sync / Publish button.

**0b. Flutter project** (also on `main`)
- `flutter create --project-name meal_planner --org com.personal --platforms android .`. This sets the app ID to `com.personal.meal_planner`, which is then permanent.
- **Don't** run `flutter upgrade`: Reminders uses the same SDK and has pinned packages.
- **Signing key:** a new key in `B:/Personal/MealPlanner_Keys/`, outside the repo, referenced by a git-ignored `android/key.properties`. Debug and release builds are both signed with it, so any build installs over any other without wiping your data. Back that folder up.
- The phone is already set up for USB/Wi-Fi debugging from Reminders. `flutter devices` should list the S25 FE.
- Packages, lints, folder skeleton, theme, and a bottom nav with placeholder tabs. A smoke test replaces the template's counter test.
- Checks: `flutter analyze` is clean, `flutter test` passes, `flutter build apk --release` succeeds, and the app installs on the phone.
- **Done when:** the repo and its docs are on GitHub, and the starter app with 5 tabs runs on your phone.

### Phase 1: Recipes → Plan → Shopping list (the MVP)
- **1a. Data layer + recipe library**
  - Phase 1 Drift tables, repositories, seeded tags.
  - Library: Instagram-style scrolling photo grid (placeholder tile when there's no photo), search (full-text over titles and ingredients), filter chips (cuisine, method, meal type, max minutes, favorites).
  - Create/edit form: cover photo and step photos; ingredients typed as free lines and parsed live into quantity/unit/name; steps; variants; tags; times; servings; advance prep; freezing/storage; cost; notes.
  - Recipe page: summary (photo, times, servings, cost); servings stepper that rescales the ingredients; variant toggle; favorite; rating; comments; "Add to plan"; the screen stays on (no cook mode, D-380).
- **1b. URL import:** paste a link, or use Chrome's Share → Meal Planner. The app fetches the page and parses the JSON-LD `Recipe`: ISO-8601 durations, yield, `HowToStep`/`HowToSection` instructions, image. You get a filled-in form to review and save, and the image is downloaded locally.
- **1c. Planner + calendar**
  - Plan wizard (including exclusions), planner engine, and a result screen to edit, lock, swap or regenerate.
  - Saved presets: save, rename, set as default, delete; generate from a preset in one tap on the Plan tab.
  - Calendar tab: a week view (grid of slots) and a month view (dots on days that have meals). *(Built as a day-by-day agenda instead, D-034; 1c2 makes it one shopping period at a time, D-040. A month view and a day view may come later.)*
  - Tap a day to see its meals, tap a meal to open its recipe. Add, move or delete meals by hand; mark meals made or skipped.
- **1c2. Shopping periods and the calendar** (D-039, D-040; added after the owner tried 1c): the owner creates shopping periods (a start day and an end day, shopping on the start day); the Plan tab shows one period at a time with dishes grouped by meal; drag to move; select and delete many; "Plan meals" fills the shown period; per-day options by date (meals, limits, leftovers, tags left out); a custom Variety number; food storage (fresh ingredients must keep until the day they're cooked, or get frozen). The shopping list's trips become the periods.
- **1c4. The Plan tab and settings, from the owner's try of 1c2** (D-052): empty Breakfast/Lunch/Dinner rows on every day to drag dishes into; ⋮ on each period in the list (change dates, delete); plan-wide options with a "Set each day on its own" switch; prep, cook and total time limits; recipes to include; a refresh on the shopping list.
- **1d2. Shop for recipes** (D-052, D-053): a recipe's own shopping list on its page, with "Add to shopping list"; select recipes in the Library and shop for them without planning them; the Shopping tab shows a period's list or everything.
- **1c3. Sides, desserts and drinks** (D-039 item 3): planning can add sides to entrées (at random, or from what each recipe says goes with it), plus desserts and drinks. Entrées only stays the default.
- **1d. Shopping list** as described above.
- **1e. Prep reminders and meal times:** ask for notification permission, and show a tip about Samsung battery settings. **Meal times** (D-063): a default time for each meal, changeable for one day or one meal. A meal can be "eat at 6:30" (Chili takes 45 min, so "Start Chili now" comes at 5:45) or "start at". The same times place the prep and thaw reminders.
- **1f. Cooking timers:** several timers at once, the timer bar, step timers from recipes, countdown and alarm notifications (see "Cooking timers" above). No Cook mode switch: the recipe page keeps the screen on whenever it's open (D-072). In progress on `phase-1f-timers` (D-070, D-071).
- **1g. Backup/restore:** export everything (DB + photos) as a zip to Files or Google Drive, and restore from it. This is essential for a local-only app.
- **1h. Nutrition and cost estimates, then daily targets** (D-039 items 7 and 13): Phase 4's nutrition data pulled forward, plus bundled US national average prices, so every recipe shows an estimated cost and calories/protein/fat/carbs per serving; then rough targets per day of the week (cost, time, protein, fat, carbs) that the planner aims for. **Started early, in parallel with 1c4 and 1f** (D-080 to D-083): a generated food table (USDA SR Legacy macros; BLS and ERS prices brought up to date with the CPI), an estimator from the ingredient lines, the site's own nutrition for imported recipes, then the numbers on the recipe page, Library tiles, the Plan tab's days and the shopping list.
- **Order** (D-039, then D-053's proposal): 1c2 (done) → 1c4 → 1d2 → 1f → 1c3 → 1h → 1e → 1g. The leftovers tab stays in Phase 3 unless the owner asks for it sooner.
- **Done when:** you can import about 10 real recipes, generate a week from a saved preset (with some exclusions), tweak it, see it on the calendar, shop from the list, get a reminder and cook with several timers running, all on your phone and offline except for fetching recipe links. Then install a release APK (`flutter build apk --release`) so you can use the app daily without the laptop.

### Phase 2: Pantry, receipts and photo recipes (one shared OCR pipeline)
*Since D-064 (session 27) Phase 2 comes next, ahead of 1d2, 1c3, 1e and 1g: **2a** the pantry (D-065; no locations for now, items added by hand, Made takes food off, "You probably have" on the list), **2b** receipt scanning on the owner's real receipts (non-food handled as D-064 says), **2c** recipes from photos. Where D-065 differs from this section, D-065 wins.*
- **Pantry page:**
  - Locations: Home, plus any others you add.
  - "Expiring soon" first, then a list by category, with search and storage (pantry/fridge/freezer).
  - Manual add with autocomplete.
- **Zero-effort removal:** swipe left = thrown out, swipe right = used up, tap = a slider for "partly used / partly thrown out".
- **Shelf life** comes from bundled USDA FoodKeeper data (by category and storage) and can be changed per item. Spoiled items count as unavailable and go back on shopping lists.
- **Receipt scan:** document scanner → OCR → line parser (item, quantity, price) → review screen with a best-guess ingredient match. Saving creates pantry items and records prices. Every correction is remembered in `receipt_aliases`.
- **Recipe from a photo:** the same scanner and OCR, then rules (Ingredients/Directions headings, lines that start with quantities) fill the recipe form.
- **Planner and shopping list now use the pantry:** they prefer soon-to-expire items and subtract what you already have. Recipe costs are estimated from your price history. *(The planner's half is built: D-420, `phase-2d-plan-home-food`.)*

### Phase 3: Cooked meals, leftovers, and a food and health log
**3a. Cooked meals and leftovers**
*The list is built (D-350, 2026-12-29, branch `phase-3a-leftovers`). The planner puts them on the plan first (D-420). Left: warnings before they expire, dishes added by hand in plans, and picking a frozen dish for a "From the freezer" meal.*
- **"I made this"** on a planned meal adds the dish to the fridge. Fridge life comes from the recipe's fridge days, or a default.
- **Quick buttons:** ate N servings, moved to freezer, threw out, not made.
- **Fridge view** sorted by expiry, with the same swipe-to-remove as the pantry.
- **Planner** fills slots with real leftovers first and warns you before they expire.

**3b. Month calendar and food log** (D-053 item 4, D-063; the questions to ask first are in D-063)
- **Month view** on the Plan tab, switched with the period view: dots for meals, 🛒 on shopping days, and each day's calories against its target. Tap a day to see what was planned and eaten, past days included: each meal's calories, protein, fat and carbs, the day's totals and cost, and that day's weight.
- **The plan is the log:** a planned meal counts as eaten unless marked skipped or eaten in another amount (to confirm with the owner).
- **"+ Add food"** for anything off the plan: recent entries, your recipes, the food table, or a quick name and calories for eating out. "Same as yesterday" copies a meal. Later, maybe barcodes (Open Food Facts) and nutrition labels (Phase 2's OCR).
- An entry keeps its numbers as eaten, so editing a recipe later doesn't change past days.

**3c. Weight and graphs** (D-063)
- **A daily weigh-in reminder** you can answer by typing the number into the notification itself. Pounds or kilos. Weight is shown as a smoothed trend, since it swings from day to day. Missing days is fine.
- **Graphs:** weight over time; calories and protein a day against the targets; maybe food cost a week.
- **Optional:** targets worked out from height, age, weight and activity; weight and steps from Samsung Health through Health Connect.
- **Private:** it stays on the phone and is never shared. Every part can be turned off, and nothing scolds.

3b and 3c don't need the pantry, so they can come before Phase 2 if the owner wants them sooner.

### Phase 4: Nutrition estimates
*Mostly pulled forward into 1h (D-039). What's left here: daily totals on the calendar if 1h doesn't do them, and anything 1h leaves out. Totals of what was actually eaten are Phase 3b's (D-063).*
- **Data:** a bundled subset of USDA FoodData Central: macros per 100 g, plus standard portion weights so "1 cup rice" can be turned into grams.
- **Display:** calories/protein/fat/carbs per serving on recipe pages, and daily totals on the calendar. All are labeled as estimates, and you can override them per recipe.
- **Planner:** optional macro targets.

### Phase 5: Sharing (D-270 to D-274, designed 2026-12-27)
*Signed out, the app works as before. Only what other phones must reach goes online: a group's calendar and list, and recipes and plans set to Friends or Everyone. "Only me" data, the food log and weight stay on the phone (D-270). The backend is Supabase's free plan; Drift stays the app's database, with a sync service under the repositories (D-271). Sign-in is Continue with Google (D-272). The order is D-273's.*
- **5a. Send a recipe** (no account, nothing online, no schema change): recipe page ⋮ → Share (named Send until D-386) makes a `.mealplan` file (recipe and photos) for the share sheet. On the other phone, tapping it opens the recipe editor filled in, ready for "Save to my recipes". It's also the first build for friends, so it comes with the first check on other phones (D-274).
- **5b. Accounts and sync:** More → Account → Continue with Google. The sync service (outbox triggers, push and pull, Realtime while open), schema v20 (1d2 moves to v21), and the server's tables and row-level security in `supabase/migrations/`. Before it, the owner's one-time setup (PROGRESS has the steps).
- **5c. Plan and shop together** (redesigned by the owner: D-278, D-279, D-280; built as D-281, plan in `docs/PLAN_5c1.md`): **5c-1 (done 2026-12-28, D-280 to D-283)** shared plans in the Plan tab (Mine | Shared tabs, each with List | Month; owner, invite code, leave, delete; who's eating; your portion; "just me"; claiming dishes onto your own list) with the sync service, schema v21. **5c-3 (done 2026-12-29, D-290, D-291, plan in `docs/PLAN_5c3.md`)** shared pantries, a pantry per plan, schema v22. Send selected list items as text: built 2026-12-28 (D-284).
- **5d. Friends and browsing:** "Who can see it" on recipes (Only me / Friends / Everyone), friends by invite, a profile page with their recipes in a photo grid and "Save to my recipes", and their plan if they share it. *(Built 2026-12-29 on `phase-5d-friends`: D-301, D-302, `docs/PLAN_5d.md`. Left for **5d-2**: friends see your plan, if you share it.)*
- **5f, boards** (D-320 to D-322, `docs/PLAN_5f.md`): part A built (posts, replies, votes, own boards; Pantry moves into Shopping); part B later (bell, photos, polls, "This helped").
- **5e and later:** likes and comments (the tables exist), a feed, recommendations, an online backup (ask first), and "Update available" in the app.
- **Getting it to friends** (D-274): an APK file the owner sends, always with the same app ID and key; the arm64 APK from `--split-per-abi`; Google's developer verification in 2027 (a free account for up to 20 devices); no iPhone.

### Later (not designed yet)
- An AI parser for receipts and photos (an on-device model, or a cloud API with your own key).
- Tracking exercise beyond steps (what you eat, your weight and the graphs moved to Phase 3b/3c, D-063).
- Choosing a store, and coupons.

## Verification
- **Unit tests** (`flutter test`, pure Dart):
  - Ingredient line parser: "1 ½ cups flour, sifted", "2-3 cloves garlic", "salt to taste".
  - Unit conversion and scaling.
  - JSON-LD parser, against saved HTML from several recipe sites.
  - Planner rules: time limits respected, locked slots untouched, pinned cuisines, no repeats within the window, budget cap or warning, leftovers placement, same seed gives the same plan, excluded recipes/tags/ingredients and "don't auto-plan" recipes are never picked.
  - Presets: saving and loading gives back the same settings, and a preset saved one week turns into the right dates when used in a later week.
  - Timer logic: time left is computed from the end time; pause/resume and +1 min; several timers at once.
  - Shopping list aggregation.
- **DB tests:** an in-memory Drift database for the repositories and migrations.
- **Before every commit:** `flutter analyze` is clean and `flutter test` passes. After adding a package with native code, `flutter build apk --release` must also succeed.
- **Docs check at the end of each sub-phase:**
  - `PROGRESS.md` has the status, next steps and PR text.
  - New decisions and lessons are logged.
  - `CLAUDE.md`'s "Current phase" is updated.
  - `git status` is clean after the commit.
- **On the phone after every sub-phase:** `flutter run` on the S25 FE. A dev-only "Load sample recipes" button (about 25 varied recipes) lets you try the planner right away.
- **Phase 1 acceptance:** walk through the "Done when" scenario on the phone:
  - With airplane mode on, everything except fetching recipe links still works.
  - A prep reminder notification arrives.
  - Start 3 timers, lock the phone and swipe the app away: each alarm still goes off at the right time.
  - A backup zip restores on a fresh install.

## Risks and notes
- Samsung battery optimization can delay reminders. An in-app tip will tell you to set the app's battery usage to "Unrestricted".
- Some recipe sites block automated fetches or have no JSON-LD. Then the app falls back to a partly filled form (title + page text) for you to finish.
- Since Android 14, alarms at an exact time need a special permission. Prep reminders can be approximate, but cooking timers must be exact. The first time you start a timer, the app asks you once to allow "Alarms & reminders" in Android settings. Without that permission, alarms may go off up to a few minutes late.
