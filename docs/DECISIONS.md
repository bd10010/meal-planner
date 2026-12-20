# Decisions

What we decided and why. Add a new entry whenever a decision is made or changed;
never silently rewrite an old one. If a decision is reversed, add a new entry
that replaces it and mark the old one **Superseded by D-0NN**.

Entry format:

```
## D-0NN (YYYY-MM-DD) Title
**Decision:** …
**Why:** …
**Rejected:** alternatives considered
**Revisit if:** what would make us reconsider
```

---

## D-001 (2026-12-14) Flutter, Android only for now
**Decision:** Build with Flutter/Dart for Android (Samsung Galaxy S25 FE). Only the `android` platform folder is created.
**Why:** Flutter 3.38.7, Java 17 and Android SDK 36 were already installed and are proven on this PC by the Reminders app. A single codebase can add iOS later, which matters once friends share recipes (D-005). Mature packages exist for local DB, OCR, notifications and calendars.
**Rejected:** native Kotlin/Compose (Android only; an iPhone version would mean a rewrite).
**Revisit if:** a needed Android feature has no workable Flutter plugin.

## D-002 (2026-12-14) Local-first: everything stored on the phone
**Decision:** All data lives in a local SQLite database (Drift) on the phone, with photos as files in the app folder. No server, account or sync in this version. Backups are an exported zip (DB + photos). The only network use is fetching recipe pages the owner pastes in (and, later, an optional AI parser: D-004).
**Why:** The owner asked for a completely local first version. No cost, no login, works offline, private.
**Rejected:** a cloud backend from day 1 (much more work before anything is usable).
**Revisit if:** recipe sharing between people starts (Phase 5+). D-005 keeps sync addable.

## D-003 (2026-12-14) Installed straight from the PC, with a permanent app ID and signing key
**Decision:** Install by USB or Wi-Fi debugging (`flutter run --release` / `adb install -r`), no Play Store. App ID `com.personal.meal_planner`. All builds, debug and release alike, are signed with one personal key in `B:/Personal/MealPlanner_Keys/` (outside the repo, referenced by a git-ignored `android/key.properties`).
**Why:** Free and fast, and the same setup works for Reminders. One key for every build means any build installs over any other without uninstalling, and uninstalling would wipe the owner's recipes and plans.
**Rejected:** Play Store internal testing (fee and review, no benefit for one user).
**Revisit if:** never change the app ID or key. The owner should back up the key folder.

## D-004 (2026-12-14) Offline-first parsing, with pluggable AI later
**Decision:** Recipe photos and receipts are read with on-device OCR (Google ML Kit document scanner + text recognition), then rule-based parsers. Every parser returns a draft that the owner reviews and fixes on a quick review screen before anything is saved. Parsers sit behind `RecipeParser` / `ReceiptParser` interfaces, so an on-device model or a cloud AI (with the owner's own key) can replace them later without a rewrite. Receipt corrections are remembered (`receipt_aliases`), so the same store's receipts match automatically next time.
**Why:** The owner chose "offline first, AI pluggable later". Rules plus a review screen are good enough to start, free and private.
**Rejected:** strictly offline forever (rules out a cloud parser even as an option); cloud AI from the start (needs internet and costs money per scan).
**Revisit if:** the review screens take too long in practice, especially for receipts.

## D-005 (2026-12-14) Data model ready for sharing and sync from day 1
**Decision:** Every table uses UUID primary keys, `createdAt`/`updatedAt` and soft delete (`deletedAt`). Recipes carry `ownerId` (a local "me" profile) and `visibility` (private/public). Comments and likes are their own tables with an `authorId`, even though only the owner uses them for now.
**Why:** The owner plans Instagram-style recipe profiles, sharing, comments, recommendations and discussion boards later. With these fields, adding a backend (e.g. Supabase) means syncing tables, not migrating every row. It costs almost nothing now.
**Rejected:** auto-increment integer IDs (they collide across devices once sync exists).
**Revisit if:** the social features are dropped for good.

## D-006 (2026-12-14) Stack: Drift, Riverpod, go_router, Material 3
**Decision:**
- Database: `drift` + `drift_flutter` (reactive queries, migrations). *(The FTS5 full-text search first planned here is superseded by D-019.)*
- State: `flutter_riverpod`. Navigation: `go_router`, with bottom tabs Plan · Library · Shopping · Pantry · More.
- UI: Material 3 with the wallpaper colors through `dynamic_color`, **pinned to 1.8.1** (L-008), and `table_calendar`.
**Why:** The app has many related tables and live-updating screens (plan, shopping list, pantry), which Drift's reactive queries and Riverpod handle well.
**Rejected:** a plain ChangeNotifier store as in Reminders (D-016 there). Fine for a prototype, but this app's data is bigger and more relational from the start.
**Revisit if:** Riverpod adds more friction than it removes.

## D-007 (2026-12-14) Build order: the weekly loop first
**Decision:**
- Phase 1: recipe library (manual entry + URL import) → plan generator → calendar → shopping list, plus prep reminders, cooking timers and backup.
- Phase 2: pantry, receipt scanning, recipes from photos (one shared OCR pipeline).
- Phase 3: cooked meals and leftovers.
- Phase 4: nutrition estimates.
- Phase 5+: AI parser, intake/weight tracking, stores and coupons, accounts, sharing.
**Why:** The owner chose "Recipes → plan → shopping list" first: it's the loop they'd use every week, and everything later builds on the recipe library.
**Rejected:** pantry first; a thin slice of every page at once.

## D-008 (2026-12-14) Planner: hard filters, then weighted random picks
**Decision:** The planner is pure Dart in `lib/domain/planner/`. For each open slot it applies hard filters (exclusions, meal type, time/effort limit, pinned cuisine, repeat window, advance prep allowed), scores the remaining recipes (cuisine weight, rating/favorite, shared ingredients with the week's other picks, recency penalty, later pantry use), and makes a weighted random pick from a seed. The same seed gives the same plan; "Regenerate" uses a new seed and only refills unlocked slots. Extra servings can fill a later slot as leftovers ("cook once, eat twice"). A budget pass swaps expensive picks for cheaper ones or warns. It returns warnings such as "only 2 recipes fit Tuesday's 15-minute limit".
**Why:** Simple, explainable and testable; randomness keeps weeks varied, and the seed makes tests reproducible.
**Rejected:** a full constraint solver (overkill for a few dozen recipes).

## D-009 (2026-12-14) Saved plan presets and exclusions (Phase 1)
**Decision:**
- **Presets:** the owner can save the plan wizard's settings under a name ("School week", "Exam week (all easy)") and generate from a preset in one tap. Settings are stored relative to the week (weekdays, "the next shopping day"), never as fixed dates, so a preset works for any week. A preset can be tweaked for one week without saving, or saved back. One preset can be the default; the last used settings are kept as an extra "Last used" preset.
- **Exclusions** (part of the settings, so presets save them): specific recipes, whole types by tag (cuisine, method, meal type, diet), and ingredients ("no mushrooms this week"). A recipe can also be marked "don't auto-plan": it stays in the library but is never picked automatically.
**Why:** The owner asked for both, so that planning a typical week needs no fiddling with settings.

## D-010 (2026-12-14) Several cooking timers at once (Phase 1)
**Decision:** Built-in timers, any number running at once, each with a name. Start them as quick timers or from a recipe step that has a time ("Pasta: boil"). Each one can be paused, resumed, extended by 1 minute, reset or cancelled. While any timer runs, a small bar above the bottom nav (and in cook mode) shows the next one to finish. Each timer stores its **end time**, not a counter, so it stays right with the screen off or the app closed. A notification with a live countdown shows while it runs; when it ends, an alarm-style notification plays sound and vibrates, with Stop and +1 min. Timers ask once for Android's exact-alarm permission ("Alarms & reminders").
**Why:** The owner asked for timers to run several things cooking at once.
**Rejected:** a foreground service per timer (more battery and complexity; scheduled notifications plus stored end times do the job).

## D-011 (2026-12-14) GitHub: private repo, Claude commits and the owner pushes
**Superseded in part by D-023:** Claude now pushes too.
**Decision:** The code is on GitHub at `https://github.com/bd10010/meal-planner` (**private**, remote `origin`). Claude commits locally; the owner pushes (VS Code's Sync / Publish Branch button). Pushing uses the GitHub sign-in already saved in Git Credential Manager (account `bd10010`), so there's no SSH key and no `gh` CLI.
**Why:** It's how the owner already works in Reminders (D-022 there). No extra tool or sign-in.
**Rejected:** installing `gh` so Claude can push and open PRs (one more tool and login); a public repo (personal app; the docs say where the signing key lives).
**Revisit if:** opening PRs by hand gets tedious; then install `gh` and let Claude open them.

## D-012 (2026-12-14) One branch and one pull request per sub-phase
**Superseded in part by D-023:** still one branch per sub-phase, but no pull requests; Claude merges.
**Decision:** Phase 0 commits go straight to `main`. From Phase 1a, each sub-phase (1a, 1b, …) is built on its own branch from `main`. At the end, Claude writes a PR title and description (in `docs/PROGRESS.md` and in chat). The owner publishes the branch, opens the PR on GitHub, tests on the phone (fixes go on the same branch), merges, and syncs `main`. Claude starts the next branch from the updated `main`.
**Why:** The owner chose it: `main` always holds a working app, and each PR records what changed.
**Rejected:** committing straight to `main` (simpler, but `main` could be half-finished).

## D-013 (2026-12-14) Tracking lives in the repo's .md docs only
**Decision:** Progress, decisions and lessons are tracked in `docs/PROGRESS.md`, `docs/DECISIONS.md` and `docs/LESSONS.md`, with `CLAUDE.md` as the entry point and `docs/PLAN.md` as the roadmap. No GitHub issues, milestones or project board.
**Why:** The owner said the tracking is mainly for Claude, and they'd only look back occasionally. Every session reads these files; Claude can't open GitHub issues without `gh` (D-011); and tracking in two places drifts apart.
**Revisit if:** the owner starts wanting to file bugs or ideas from their phone; GitHub issues would suit that.

## D-014 (2026-12-14) `dart format` from day 1
**Decision:** All Dart code is formatted with `dart format` (the default "tall" style for Dart 3.7+), on every change.
**Why:** A fresh project can be consistent from the start. (Reminders can't do this only because its code was hand-formatted first; see its L-012.)

## D-015 (2026-12-14) URL import reads the page's schema.org Recipe data
**Decision:** Pasting or sharing a recipe link fetches the page and reads its JSON-LD `Recipe` block (name, image, `recipeIngredient`, `recipeInstructions` as `HowToStep`/`HowToSection`, ISO-8601 times, `recipeYield`, `recipeCuisine`, nutrition). The result fills the recipe form for review; the image is downloaded locally. If a page has no JSON-LD or blocks the fetch, the form gets whatever was found (title, page text) for the owner to finish.
**Why:** Almost every major recipe site publishes this block for Google's search results, so it's reliable, free and needs no AI.

## D-016 (2026-12-14) Shelf life and nutrition from bundled USDA data, shown as estimates
**Decision:** Shelf life (Phase 2) comes from the USDA FoodKeeper dataset, and nutrition (Phase 4) from a bundled subset of USDA FoodData Central (macros per 100 g plus portion weights). Both are public domain and ship inside the app. They're labelled as estimates, and the owner can override them per item or recipe. Recipe cost is entered by hand in Phase 1 and estimated from scanned receipt prices from Phase 2.
**Why:** Works offline and costs nothing; good enough for "best effort".

## D-017 (2026-12-14) Back on any tab but Plan returns to Plan
**Decision:** Plan is the home tab. Android's back button on any other tab (at that tab's first page) switches to Plan; back on Plan leaves the app. Tapping the tab you're already on goes back to that tab's first page.
**Why:** It's what the owner's Reminders app does (D-026 there), and leaving the app from a side tab by accident is annoying.
**How:** `PopScope` plus a `NavigationNotification` listener in `lib/app/home_shell.dart`; the listener is required on Android 16 (L-014).

## D-018 (2026-12-14) A recipe's parts are replaced on every save
**Decision:** A recipe's steps, ingredients, variants, tools and tag links are "parts". `RecipeRepository.saveRecipe` deletes all of a recipe's parts and inserts them again in one transaction, keeping the ids the editor passes in (`RecipeDraft`). Parts have a UUID key, `recipeId` and `position`, but **no** `createdAt`/`updatedAt`/`deletedAt` (mixin `RecipeChild` in `tables.dart`). `recipe_tags` has a composite key. Tables that are things of their own (recipes, tags, canonical ingredients, comments, likes, profiles) keep the full D-005 columns (mixin `SyncedRow`).
**Why:** Diffing each list on save is a lot of code for no benefit. For sync later, the recipe (its `updatedAt`) is the unit that changes. This refines D-005, which said "every table".
**Rejected:** per-row timestamps and soft delete on parts (bookkeeping nobody reads).
**Revisit if:** two people ever need to edit the same recipe at once (merging edits would need per-part tracking).

## D-019 (2026-12-14) Library search uses LIKE, not FTS5
**Decision:** The library search box matches recipe titles and ingredient names with SQL `LIKE '%term%'` (case-insensitive for ASCII; `%`, `_` and `\` are stripped from the term). Tag filters are OR within a kind and AND across kinds (Italian or Mexican, and Dinner). The max-time filter leaves out recipes with no known time. The library sorts newest first.
**Why:** A personal library holds hundreds of recipes, not millions; LIKE is instant at that size. FTS5 would need trigger-maintained index tables, and the SQLite used in Windows tests (`winsqlite3.dll`) may not include FTS5.
**Rejected:** FTS5 (D-006's first plan).
**Revisit if:** search gets slow, or ranked or fuzzy matching is wanted.

## D-020 (2026-12-14) Database conventions
**Decision:**
- Dates are stored as ISO-8601 text (`store_date_time_values_as_text: true` in `build.yaml`), as drift advises for new projects.
- Enums are stored by name (`textEnum`), so adding a value needs no migration, but renaming one does.
- Unit keys in `recipe_ingredients.unit` come from `lib/domain/ingredients/units.dart` and are never renamed.
- Generated code (`*.g.dart`) is committed, so the app builds without running build_runner first.
- Photos are files in `<app documents>/photos/`; the database stores only `photos/<uuid>.jpg` (`PhotoStore`), so a restored backup still works.
**Why:** Each one keeps stored data valid across app updates and backups.

## D-021 (2026-12-14) Sample recipes are real recipes, marked `sample`, removable in one go
**Decision:** About 25 built-in recipes (`lib/data/seed/sample_recipes.dart`) can be loaded from the Library's empty state or its ⋮ menu. They're saved through `saveRecipe` like any recipe, with `sourceType: RecipeSource.sample` (a new enum value; enums are stored by name, so no migration, D-020). The ⋮ menu's "Remove sample recipes" soft-deletes all of them at once, with Undo. Loading again only adds the samples whose titles aren't already there.
**Why:** The planner (1c) needs a varied library to be tried before the owner has typed in many recipes. A student will want the samples gone, or kept, without deleting 25 recipes one by one. A sample the owner edits stays a sample (the editor passes `sourceType` through), so "remove" still removes it.
**Rejected:** a dev-only button (PLAN.md's first idea): the owner is the only user and would want this too; marking samples with a hidden tag (it would show in tag pickers).
**Revisit if:** sharing arrives (samples shouldn't be shared as the owner's own recipes).

## D-022 (2026-12-14) Recipe UI choices made while building Phase 1a
**Decision:**
- Recipe pages (`/recipe/:id`, `/recipe/:id/edit`, `/recipe/:id/cook`, `/recipe/new`) are **top-level go_router routes**, so they open on the root navigator above the tabs. No root `navigatorKey` / `parentNavigatorKey` is needed for that.
- The Library's "+" button lives in `HomeShell`'s Scaffold (shown on tab 1), not in the tab's own Scaffold: snackbars show in the outer Scaffold, and only a button in the same Scaffold moves up out of their way.
- Delete (recipe, comment, step) happens at once with Undo; no "are you sure?" (CLAUDE.md: removing must take no effort).
- Library filters: a horizontal chip row (Favorites, Time, Cuisine, Method, Meal). The "Clear filters" button sits in a results line under the chips ("3 recipes · Clear filters"), not as a chip, so chips never shift under a finger.
- Advance prep is shown as a card near the top of the recipe page, not folded away: missing it means not cooking that meal.
- A variant's own times win on the recipe page; fields it leaves blank come from the recipe. For recipes with variants, the recipe-level times should be the first (default) variant's, so the library card and time filter show a real total.
- Editor: tag kinds with ≤ 8 tags show all their chips inline; longer ones (cuisines) show only the chosen ones plus "More…" (a sheet). Adding a cooking method (variant) from a method tag also adds that tag to the recipe, so the Method filter finds it. Step text boxes wrap like paragraphs but the keyboard's Enter goes to the next step (or adds one after the last).
**Why:** Speed and low effort (CLAUDE.md), and the phone's 384 dp width.

## D-023 (2026-12-15) Claude does all the GitHub work; no pull requests
**Decision:**
- Claude pushes (`git push origin <branch>`; the GitHub sign-in saved in Git Credential Manager is used automatically).
- Each sub-phase still gets its own branch from an up-to-date `main` (D-012).
- When a sub-phase is done, Claude installs it on the phone and the owner tries it. Once the owner says it works, Claude merges it into `main` with `git merge --no-ff <branch>`, puts what would have been the PR description in the merge commit's message, and pushes `main`. The branch stays on GitHub as the record.
- No GitHub pull requests: opening one needs the `gh` CLI or GitHub's API, and reading the saved sign-in to call the API is blocked by Claude Code's permission checks.
**Why:** The owner doesn't want to type anything on GitHub ("on previous projects, you were able to do all yourself").
**Rejected:** installing `gh` (CLAUDE.md said not to, and it needs a one-time browser login by the owner); calling the API with the saved token (blocked).
**Revisit if:** the owner wants pull requests on GitHub again. Then install `gh` (`winget install GitHub.cli`) and have the owner run `gh auth login` once.

## D-024 (2026-12-15) Changes after the owner's first try on the phone
**Decision:**
- **No Cook button on the recipe page.** The owner found cook mode (one step per full screen) pointless and prefers to cook from the normal scrolling page. Cook mode stays reachable from the recipe page's ⋮ menu. The recipe page itself now **keeps the screen on while it's open** (`ScreenAwake`, counted, so closing cook mode doesn't undo it). "Add to plan" (1c) stays where the buttons were. The owner suggested a **timer button** there instead; it comes with timers (1f, D-010).
- **Time filter says "Less than …" and takes any number.** The sheet ("Ready in") offers Any time, Less than 15 min / 30 min / 45 min / 1 h / 1 h 30 min, a "Custom…" chip that asks for minutes, and the custom value as a chosen chip when set. The filter chip reads "Less than 25 min". A limit still **includes** recipes that take exactly that long (recipe times are estimates; "less than 30 min" should show the 30-minute meals).
- **Select several recipes and delete them at once.** Long-press a tile to start selecting; while selecting, a tap picks or unpicks (the photo shrinks and gets a tick), the app bar shows "N selected" with ✕, Select all and Delete, and the "+" hides. Delete is immediate with Undo (D-022). Back, ✕, or a new search or filter ends selecting. The selection lives in `librarySelectionProvider`, which `HomeShell` reads for back and the "+".
- The filter chip order (Favorites, Time, Cuisine, Method, Meal) stays as it is: the owner was asked about moving Meal forward and said the rest is fine for now.
**Why:** The owner's feedback after trying Phase 1a on the phone (2026-12-15).
**Revisit if:** the owner misses the screen sleeping on the recipe page (battery), or asks for more bulk actions (favorite, tag) on the selection.

## D-025 (2026-12-15) Link import (Phase 1b): how it fetches, what it fills in, how sharing works
**Decision:**
- **Order:** the owner chose link import (1b) before timers (1f), so the plan's order stands (asked at the start of session 4).
- **Honest requests, no workarounds.** The app fetches a page as `MealPlanner/1.0 (personal recipe app; imports one page when its owner asks)`, with ordinary `Accept` headers. A site that refuses (Food Network: 403) gets a plain message ("… doesn't let apps read its pages") with **Try again** and **Type it in instead** (an empty editor that keeps the link). Never imitate a browser or work around a refusal (L-027).
- **What is read:** the page's schema.org `Recipe` from JSON-LD (including `@graph` pages and `@id` references), else microdata. With neither, only a page that has its own `og:title` counts: its title, description and photo, marked incomplete. Block pages ("Just a moment…", "Access Denied") have no `og:title`, so they fail instead of becoming a "recipe".
- **Tags:** the recipe's cuisine, category, keywords and diets are matched to the owner's **existing** tags only (case, hyphens, plurals and a few synonyms such as "Main Course" = Main). Importing never creates tags.
- **Photo:** downloaded into `PhotoStore` (JPEG, PNG, WebP or GIF, at most 15 MB; anything else is skipped and the notice says so). Among several sizes, the smallest at least 1000 px wide wins, then one of unknown size, then the largest. The page's `og:image` competes too. Photos aren't resized.
- **http links** are fetched over https (Android blocks plain http, and nearly every site has https).
- **Review first (D-004):** the import opens the normal editor, pre-filled, with a notice card ("From site.com. Check it over, then Save."). It counts as unsaved: back asks "Discard changes?", and discarding deletes the downloaded photo.
- **Share → Meal Planner** uses the app's own small method channel (`meal_planner/share`, `MainActivity.kt` + `lib/app/share_receiver.dart`) rather than the `receive_sharing_intent` plugin PLAN.md listed: about 40 lines, no extra native dependency (L-008). The activity's `launchMode` is now `singleTask`, so a share reaches the running app (`onNewIntent`) instead of starting a second copy inside Chrome's task.
- **Release manifest** gets `android.permission.INTERNET`: Flutter's template only puts it in the debug and profile manifests.
**Why:** Speed with little effort (CLAUDE.md), and the owner sees and fixes everything before it's saved. Checked against 17 real recipe sites in session 4 (16 import fully; Food Network refuses); the honest User-Agent is what made Allrecipes, Serious Eats, Simply Recipes and Budget Bytes work.
**Rejected:** an in-app browser (a WebView the owner taps "Import" in) for sites that refuse apps. It's a bigger feature with a native plugin, and with the honest User-Agent only Food Network refused among the sites tried. Nutrition from the JSON-LD (no field for it until Phase 4).
**Revisit if:** sites the owner uses keep refusing; then an in-app browser is the honest way to get them (the owner is the one viewing the page).

## D-026 (2026-12-15) Recipes from shared or copied text, by rules (part of 1b)
**Decision:**
- **The owner asked** how to get recipes from "every type of website", suggesting saving pages as PDF and asking whether AI would be needed. Agreed (session 4): first **text**, sorted by rules with no AI; an **in-app browser** later, as its own sub-phase, if sites the owner uses refuse apps (D-025); **screenshots, photos and PDFs** with Phase 2's on-device OCR (they become text and go through the same text reader); AI only as an optional extra later (D-004 still holds: the owner reviews everything). A PDF of a web page was rejected: it loses the page's hidden recipe data and keeps the clutter.
- **Three ways in, one reader** (`lib/importers/text_recipe_parser.dart`, `shared_text.dart`):
  - select text in Chrome (or any app) → **Share → Meal Planner**;
  - select text → **"Add recipe"** in the text selection menu (Android's `PROCESS_TEXT`, labelled on the intent filter);
  - copy it, then "+" → **Paste a recipe** (reads the clipboard at once; no text box to paste into).
- **Text or link?** (`readShared`): text that reads as a recipe wins over a link in it (Chrome shares a selection as `"text"` + a `#:~:text=` link, and the owner chose the text). Next to a link, the text must have ingredients (two, or one and a step), because apps share links with a message ("Check out this recipe!"). Otherwise the link is imported as before. Longer text (3+ lines or 120+ characters) with no recipe in it still opens the editor, with all the text in **Notes** and a notice saying so. One short line with no link gets a snack.
- **How the text is read:** headings ("Ingredients", "Instructions", "Notes", "Equipment", "Nutrition"…) split it into sections; labelled facts anywhere ("Servings 4", "Prep Time: 10 mins", "Yield: 2 dozen", "Cuisine: American", "Course Main Course") fill the times, servings and tags; recipe-card buttons ("Print Recipe", "1x 2x 3x", "Cook Mode", ratings) and sign-up forms are dropped; ingredient groups ("For the sauce", "Cajun Seasoning" above a list) become groups; price notes ("($0.18*)") go. Without headings, each line is judged alone: a quantity first means an ingredient, a numbered line or a sentence (8+ words) means a step, and the first short line is the name. A missing name comes from the share's subject, else the link's address ("worlds-best-lasagna" → "Worlds best lasagna").
- **Same review as link import:** the editor opens pre-filled with a notice ("Filled in from the text from site.com. Check the ingredients and steps, then Save."), cuisine and category matched to existing tags, and back asks before discarding.
**Why:** Recipe text is on every page, including the sites that refuse apps, and copied recipe cards are regular enough for rules. Calibrated on copied cards from Budget Bytes, Pinch of Yum, Sally's Baking Addiction and RecipeTin Eats in session 4.
**Rejected:** PDF upload (above); AI now (needs a paid service or a big on-device model, and rules handle recipe cards); a paste box in the "+" sheet (one more step; the editor already shows the result for checking).
**Revisit if:** the owner finds the "Add recipe" item in every app's selection menu annoying (drop the `PROCESS_TEXT` filter); shared texts come out badly sorted often (look at the actual text, add rules, or consider OCR-era AI help).

## D-027 (2026-12-15) No two recipes with the same name
**Decision:**
- The owner asked for it after trying 1b on the phone ("name duplication of recipes should not be allowed").
- Names compare by `recipeNameKey` (`lib/domain/recipes/recipe_names.dart`): case, extra spaces and the kind of apostrophe don't count ("Mum’s  Chili" = "mum's chili"). Only the owner's recipes that aren't deleted count.
- `RecipeRepository.saveRecipe` refuses a taken name (throws `DuplicateRecipeName`); `sameNameAs(title, exceptId:)` answers the question. Saving a recipe under its own name is fine.
- The editor shows "You already have a recipe with this name" under the name and scrolls up to it. An import (link or text) whose name is taken shows the message as soon as the editor opens, so the owner can rename it or discard it before checking the rest. Typing in the name clears the message.
- Loading the sample recipes skips any whose name is already in the library.
**Why:** Keeps the library free of double imports (the same link shared twice) and of names the planner and shopping list couldn't tell apart.
**Rejected:** a unique index in the database (soft-deleted rows and, later, other people's shared recipes would need exceptions; the rule lives in the repository instead). Offering "Open the other one" from the message (not asked for; easy to add).
**Revisit if:** recipes from other people arrive (D-005): the rule is for the owner's own recipes only; or Undo after deleting restores a recipe whose name was reused meanwhile (allowed for now; rare).

## D-028 (2026-12-15) After 1b: an in-app browser next, then the planner
**Decision (the owner's answers at the start of session 5):**
- **Phase 1b was merged as it stood** (`dbb1931`): link import, text import and no duplicate names.
- **An in-app browser comes next, as its own small sub-phase** (branch `phase-1b2-in-app-browser`): for sites that refuse apps (Food Network), the owner opens the page inside Meal Planner and taps "Get recipe"; the page's HTML goes through the same `WebRecipeParser`. This settles D-025's and D-026's "Revisit if" about an in-app browser. The owner had said Food Network pages are hard to copy whole, so text import alone doesn't cover them.
- **Then the meal planner and calendar (1c)**, before timers (1f).
- **"Add recipe" in the text selection menu stays for now**: the owner finds it "not terrible" and will decide later (D-026 "Revisit if" still open).
- The "title slightly longer than it should be" report is dropped: the owner doesn't remember which recipe. If it comes back, ask for the link.
**Why:** The owner's choices; finishing 1b first keeps each branch small (D-012/D-023).
**Revisit if:** the owner asks to remove "Add recipe" from the selection menu (drop the `PROCESS_TEXT` filter in `AndroidManifest.xml`).

## D-029 (2026-12-15) The in-app browser (1b2): when it opens, what it reads
**Decision:**
- **Where:** the link import's failure screen shows **"Open the page"** (the first, filled button) when a browser might succeed where the app's own request didn't: the site refuses apps (401/403/429/503), the page as sent had no recipe, a timeout, or another server error (`ImportFailure.browsable`). Not for a missing page (404/410) or no connection. "Try again" and "Type it in instead" stay.
- **The owner opens it and taps "Get recipe".** Nothing opens or reads by itself: the owner is the one viewing the page, which is what makes this the honest route (D-025, L-027).
- **The page:** a WebView (`webview_flutter` 4.14.1) with JavaScript on and **its own User-Agent, never changed**. Only http/https pages open; links to other apps (intent:, market:, mailto:) are ignored. The app bar shows the site and a loading bar; ✕ closes at once; back goes back in the page's history, then closes.
- **"Get recipe"** reads `document.documentElement.outerHTML` (the page as it is now, including recipe data its scripts added) and passes it to `RecipeImporter.importFromPage`, i.e. the same `WebRecipeParser`, photo download and tag matching as a link import. Only a whole recipe counts (ingredients or steps). Without one, the browser stays open with a snack: "The page is still loading…" or "No recipe on this page. Open the recipe itself, or select its text and tap Add recipe."
- **The photo** is downloaded by the app's own client (honest User-Agent, the page as Referer). If the image server refuses, the editor's notice says the photo couldn't be downloaded.
- **The source link** is the page's address when "Get recipe" was tapped (the owner may have followed links).
- **After "Get recipe"** the editor replaces the browser in the same route, as for a link import: Save opens the recipe page, Discard leaves the import.
**Why:** The owner's request (D-028), with the fewest taps that still leave the owner in charge of what is viewed.
**Rejected:** opening the browser by itself on a refusal (saves a tap, but the app would be using a browser to get round a refusal on its own); a JavaScript channel to send the HTML (any page could call it), `runJavaScriptReturningResult` instead; reading the whole page's visible text with the text reader when there's no recipe data (whole pages are mostly clutter; selecting the recipe's text works better); a "Browse" item in the "+" sheet (not asked for).
**Revisit if:** the owner wants to start from the browser (a "Browse for a recipe" item), or photos are often refused.

## D-030 (2026-12-15) Planner defaults (1c), from the owner
**Superseded in part by D-040:** the shopping day is now the first day of a shopping period the owner creates, not a weekday followed by Monday to Sunday.
**Decision (asked at the start of 1c, session 5):** the default settings of the plan wizard and its default preset (D-009). Every one can be changed when generating a plan, and saved into presets.
- **Meals:** dinner only by default. Breakfast, lunch and snacks can be turned on when generating.
- **Shopping day:** Sunday by default, so a plan runs Monday to Sunday. Changeable.
- **Leftovers ("cook once, eat twice"):** on by default, and where they go follows the meals planned: with **only dinners** planned, a recipe's extra servings become **the next day's dinner**; with **lunch and dinner** planned, they become **the next day's lunch**. Can be changed, including **no leftovers at all** ("some people may not want to eat the leftovers, period").
- **People:** 1 by default (the owner cooks for themselves); changeable for anyone cooking for more.
**Why:** The owner's own week, while keeping every choice open for other habits (they said "customization" for each).
**Revisit if:** the owner finds themselves changing a default most weeks.

## D-031 (2026-12-15) Tags can be renamed and deleted (long press)
**Decision:**
- The owner reported (in a note in their Reminders app): "I added a tag but now I can't delete it."
- **Press and hold any tag chip** (in the editor and in the Library's filter sheets) → a dialog with the tag's name and how many recipes have it, and **Cancel / Rename / Delete**. A line under the tags says "Press and hold a tag to rename or delete it."
- **Delete** is a soft delete (`TagRepository.deleteTag`): the tag leaves every list, recipe page and filter at once (the queries already skip deleted tags); its recipe links stay, so adding a tag with the same name again brings it back with its recipes. Starter tags can be deleted too. A selected tag that's deleted is dropped from the filter or the editor's selection.
- **Rename** refuses a name another live tag of the kind has ("There's already a tag called …"). A deleted tag with exactly that name is given a name of its own first, because the database allows one tag per kind and exact name, deleted or not.
- No Undo bar: the tag lists live in sheets, and a snack bar would show behind them. The dialog is the confirmation.
**Why:** The owner's report; deleting is rare, so a dialog with the count is clearer than an Undo bar.
**Rejected:** a "Manage tags" screen (more to build, and the tags are already on screen where they're used); an ✕ on each chip (FilterChips toggle on tap; an ✕ next to every tag invites mistakes).
**Revisit if:** the owner doesn't find the long press, or wants to merge two tags.

## D-032 (2026-12-15) Meal plan data (1c, schema v2)
**Decision:** Schema v2 adds three tables (`lib/data/db/tables.dart`). The upgrade step creates them, and `test/data/migration_test.dart` checks it against the snapshots in `drift_schemas/` (CLAUDE.md "Commands" has the steps for the next schema change). All three use `SyncedRow`; nothing is hard-deleted, so sync stays possible (D-005).
- **Days** are ISO date text (`2026-12-21`) through `DayConverter` and the pure-Dart `Day` (`lib/domain/planner/day.dart`): a meal's day has no time and no time zone, so it can never shift by a day.
- **`planned_meals`**: one row per dish, several per meal allowed (`position`).
  - `mode` (cook / leftovers / from the freezer / eat out / skip) and `recipeId`, a foreign key, which is safe because recipes are only soft-deleted.
  - `variantId` has **no foreign key**: `saveRecipe` deletes and re-inserts variants (D-018), and a foreign key would fail that. Variant ids survive a save; an id that's gone means "cook it the recipe's own way".
  - `title` names a meal without a recipe ("Pizza with friends").
  - `servings` is how much to cook (twice `people` when making leftovers). `people` is how many eat it, so the calendar can show people fed each day (D-033).
  - Also `locked`, `status` (planned / made / skipped), `leftoverOfId` (the cooked meal the leftovers come from), `planId` (null: added by hand) and `note`.
- **`meal_plans`**: the period, **the shopping day** (marked on the calendar, D-033), and the settings JSON and seed, so a plan can be made again.
- **`plan_presets`**: name, settings JSON, `isDefault` and `lastUsedAt`. "Last used" is one row with `isLastUsed`, overwritten by every saved plan; renaming it makes it an ordinary preset. Names must differ in more than letter case among presets that aren't deleted. The repository enforces that rather than a database constraint, because a UNIQUE constraint counts deleted rows too (the tag trouble in D-031). A new plan starts from the default preset, else "Last used", else the D-030 defaults.
- **Planning a week again** (`PlanRepository.savePlan`) keeps meals that are locked, made or skipped, or added by hand. It replaces the rest (generated meals that are unlocked and still planned) with a soft delete. Moving a meal or giving it another recipe locks it, because the owner chose it.
- **Edits that carry over to leftovers:** another recipe for a cooked meal also goes to its leftovers. Deleting a cooked meal deletes its leftovers too, and Undo (`restoreMeals`) brings both back.
- **Made:** marking a cooked meal "made" counts as cooking the recipe (times cooked +1, last cooked = now), which feeds the planner's "not cooked recently" weight. Undoing it takes the count back; leftovers never count.
- Meals of a deleted recipe disappear from the calendar and come back if the recipe is restored.
**Why:** Regenerating must never throw away what the owner chose or already ate, and the calendar needs people per day and shopping days (D-033).
**Rejected:**
- Hard-deleting replaced meals (it breaks sync later, D-005).
- A foreign key on `variantId` (see above).
- One fixed slot per meal (a main and a side are two dishes).
**Revisit if:** a plan needs per-day people counts ("Friends over Saturday"). `PlanSettings` would get them; the meals already store `people`.

## D-033 (2026-12-15) The owner's notes on the calendar and sharing
**Superseded in part by D-040:** the calendar shows one shopping period at a time; shopping days are the periods' first days.
**Context:** Two notes on the "Meal plan app" page of the owner's Reminders app, passed on by the Reminders session (Claude can't read that app itself):
1. "What is suggested calendar functionality? Want to see meals each day and when grocery shopping..."
2. "Ability to share meal plans or create collaboratively. Maybe have like a collaborative library people can add meals to when we add social feature? Or maybe a collaborate calendar for like family events. This calendar should show number of people being fed each day..."
**Decision:**
- **The calendar (1c)** shows each day's meals and **marks the shopping day**: the plan's own shopping day, or the default preset's shopping weekday for weeks without a plan. It also shows **how many people each day feeds** (from `planned_meals.people`, D-032).
- **Sharing and collaboration** go with accounts and sync (Phase 5, PLAN.md): shared or jointly made meal plans, a shared library others can add to, and a shared calendar with family events. Nothing is built for it now. Plans and meals are `SyncedRow`s, so adding an owner or household column later is a small migration.
**Agreed:** Claude proposed the calendar as described in PROGRESS.md "Next steps" §2 (part 2): the Plan tab is the calendar; days from today through next week, each with its meals, people fed and the shopping day; a meal sheet to mark meals made, move, swap, change servings or delete; "Plan a week" → a preset → Generate → review → Save; "Add to plan" on recipes; a month view later. The owner answered "continue" (session 5).
**Why:** The owner's notes. The people count is cheap now and useful even alone (cooking for guests).

## D-034 (2026-12-15) How the Plan tab, "Plan a week" and the proposed plan behave (1c screens)
**Superseded in part by D-040:** the calendar's range, "Plan a week"'s choice of weeks, the long press on a meal (now drag or select), and the day chips for adding meals. The proposed plan's screen and the meal sheet stand.
**Decision:** Choices made while building D-033's calendar, for the owner to try:
- **Calendar:** today through the end of next week (or the last planned day), one section per day: heading, 👤 people (the most at any meal that day, skipped meals don't count), 🛒 on shopping days, and "+" to add a meal. A meal row has the recipe's photo, its meal, mode, way to cook and extra servings, a tick when made, a lock when locked. Tap opens the recipe; long press or ⋮ opens the meal sheet.
- **Meal sheet:** Planned / Made / Skipped as one segmented row; **people and servings as −/+ steppers right in the sheet** (no dialogs: changing them is one tap). Changing people moves servings by the same amount, so a meal that makes leftovers still does. Lock, Open recipe, Another recipe, Move, Delete (with Undo).
- **Adding by hand** ("+" on a day, "Add to plan" on a recipe): a sheet of day chips (two weeks) and meal chips, then the recipe picker (search). It feeds the starting settings' people. The snack says where it went, with Undo.
- **"Plan a week"** is an extended button on the Plan tab (in `HomeShell`, L-018). Its sheet offers the rest of this week or next week (the first one without a plan is chosen; a "rest of the week" of one day never is), a preset (or "Default"), a summary line, **Generate** and **Adjust**.
- **Adjust opens the settings screen, which has its own Generate** (instead of "Use for this plan" returning to the sheet). Its ⋮ menu saves the settings as a new preset or back to the preset they came from. "Last used" is never offered as "Save to".
- **The proposed plan:** every planned meal by day, meals already on the calendar dimmed ("Already planned"), the planner's warnings on top. Each meal has **Lock** and **Another suggestion** buttons on the row (the two most common tweaks, one tap each); a tap adds **Pick a recipe** and **Remove**. "New suggestions" in the app bar replans everything not locked or removed. Remove and New suggestions have Undo. Save plan saves the owner's locks too, and goes back to the calendar; back leaves without saving.
- **Another suggestion** brings a recipe not offered yet for that meal and not planned elsewhere that week; then the week's other recipes; then round again. A removed meal stays empty through New suggestions (the owner said "nothing here"); the leftovers of a removed cooked meal open up instead.
- **Leftovers given another recipe** (on the calendar or in the proposed plan) become a meal of their own, and the meal they came from is made for fewer. Deleting leftovers alone does the same; Undo puts it back.
- **The shopping day saved with a plan** is the day before it starts, or today for the rest of this week.
- **Presets:** press and hold a preset chip → Rename / Make default (or Not default) / Delete. No Undo bar: the dialog is the confirmation, as for tags (D-031), because a snack shows behind the sheet. PROGRESS.md had planned Delete with Undo.
**Why:** Fewest taps for what the owner does most (mark made, swap a meal, lock what they like), nothing lost by accident, and every choice visible before saving.
**Rejected:** a dialog for servings (the earlier plan; two taps more); "Use for this plan" returning to the sheet (opening a page from a sheet and coming back is fragile with go_router, and Generate is what comes next anyway); recipe photos on the proposed plan (the planner's recipes don't carry them; may come later).
**Revisit if:** the owner wants a month view (D-033 says later), past days on the calendar, eat-out or "skip" meals added by hand (the data model has them; there's no button yet), or cuisine weights (kept in the settings JSON, no screen yet).

## D-035 (2026-12-15) Side dishes aren't planned as a meal; adding a recipe starts on its meal
**Decision:** Made by Claude after the emulator check in session 6 (L-037); the owner hasn't seen it yet and can overrule it.
- **A recipe whose course tags are all Side, Sauce, Drink, Dessert or Appetizer is never planned as a lunch or dinner by itself.** It can still be breakfast or a snack if tagged so (banana bread), and the owner can still add it to any meal by hand (the "+", "Add to plan", "Pick a recipe"). A recipe with no course tag, with Main/Soup/Salad/Sandwich, or with a course of the owner's own can be a meal. `isSideOnly(courseNames)` and `sideCourses` in `domain/planner/planner.dart`; `PlannerRecipe.sideOnly`, filled by `PlanRepository.plannerRecipes()`; the filter is in `_candidates`.
- **"Add to plan" on a recipe page starts on the recipe's meal:** dinner, unless the recipe's meal tags are only others (then breakfast, lunch, snack, in that order). `MealSlot.usual(tagged)`. One tap less for a breakfast recipe.
- **A meal's placeholder tile on the calendar is tinted by the recipe's cuisine**, as in the Library, so a recipe has the same colour everywhere (`MealView.cuisine`, a subquery in `PlanRepository._watchViews`).
**Why:** The first generated plan on the emulator put "Crispy roast potatoes" (the sample tagged Dinner + Side) down as a whole dinner. Matching course names is simple and covers the starter tags; the owner rarely renames them.
**Rejected:** a "not a main" flag on each recipe (one more thing to fill in); planning sides next to mains (a later feature, if wanted).
**Revisit if:** the owner renames the starter course tags (renamed ones no longer match), or wants sides suggested with a main.

## D-036 (2026-12-15) The shopping list (1d): what it covers, staples, live updates
**Superseded in part by D-040:** trips are the owner's shopping periods; the weekly trips from the default shopping weekday are gone.
**The owner's answers** (session 7, each the recommended option):
- **Staples** (salt, pepper, oil, water) are **out of the way**: a folded "You probably have" section at the bottom of the list. The owner can change which items count as staples.
- **The list updates by itself** when the plan changes. Ticks and hand-added items stay.
- **It covers the next shopping trip**: the meals the next shopping day buys for (shop Sun 20 → meals Mon 21 to Sun 27). The days can be changed.

**Decided by Claude while designing** (the owner can overrule any of them):
- **Trips.** A saved plan is a trip: its period and its shopping day. Weeks without a plan get weekly trips from the default shopping weekday (shop Sunday → Monday to Sunday). The *next* trip is the one with the first shopping day on or after today; the *current* trip is the one whose days include today. The list opens on the next trip, **unless nothing is planned in it yet and the current trip has meals**: then it opens on the current trip (an empty list helps nobody mid-week). Chips at the top switch between the two when they differ.
- **What counts:** every "cook" meal in the trip's days, planned or already made, scaled to its servings (meal servings ÷ recipe servings). Skipped meals, leftovers, eat out and frozen meals add nothing. Meals added by hand count like generated ones.
- **Merging** (`lib/domain/shopping/`): names are reduced to a shopping key: lower case; preparation words that don't change what you buy dropped (chopped, grated, shredded, minced, sliced, crumbled, fresh, large/medium/small, ripe, cooked/uncooked…, but not diced/crushed tomatoes, ground, dried, smoked, frozen, boneless); a few synonyms ("feta cheese" = feta, "extra virgin olive oil" = olive oil, "kosher salt" = salt, "scallions" = green onions, "all-purpose flour" = flour); the last word made singular. "Salt and pepper" becomes salt and black pepper. Amounts add up within a dimension: weights and volumes convert (shown in the largest unit the recipes used when that makes at least ½ of it, moved up from teaspoons to tablespoons at 1 tbsp, tablespoons to cups at ½ cup and ounces to pounds at 1 lb; metric if any recipe used metric), counts add per unit (cloves, cans, or plain numbers). Different dimensions show side by side ("4 slices + 1 cup"). Amounts are rounded **up** to something you can buy or measure: whole counts (½ lemon + ½ lemon = 1; ½ onion = 1) and ¼, ⅓, ½, ⅔ or ¾ for cups and spoons. A range counts its upper end. An item all of whose lines are optional says so.
- **Aisles,** in store-walk order: Produce, Meat & fish, Dairy & eggs, Bakery, Pantry, Baking & spices, Frozen, Other. Chosen by keyword rules; the owner can move an item to another aisle (remembered for that item).
- **Staples by default:** salt, black pepper, water, olive oil, vegetable oil (and canola/cooking oil). The owner marks or unmarks others.
- **Ticking:** a tap ticks an item (struck through, moved to the end of its aisle). Ticks belong to the trip, so next week starts unticked. Press and hold an item for its sheet: which meals need it and how much, "I always have this" (staple), and the aisle.
- **Adding by hand:** "+" (in `HomeShell`'s Scaffold, L-018) asks for one line ("2 lemons", "paper towels"); the item goes into its aisle. It belongs to the trip it was added for and **carries over to later trips until ticked**. Delete has Undo.
- **Share** the list as text through Android's share sheet (the app's own method channel, like receiving shares in D-025; no plugin). Unticked items only, by aisle, staples left out.
- **Storage (schema v3):** only what the owner does is stored: `shopping_items` (ticks and hand-added items, with the trip's last day) and `shopping_prefs` (per shopping key: staple yes/no, aisle). The list itself is computed from the planned meals every time, so it can't go stale.
**Why:** The owner's answers, and CLAUDE.md's "deciding what to buy should take as little time and thought as possible".
**Rejected:** a stored list made on request (PLAN.md's `shopping_lists` tables; it goes stale when the plan changes, which the owner didn't want); merging every name into the canonical `ingredients` table (its names are as written, "large onion"; the shopping key is a looser match only the list needs); the `share_plus` plugin (a native dependency for one call, L-008).
**Revisit if:** merging joins things that aren't the same, or misses things that are (look at the actual names, add a synonym); the owner wants the amounts rounded to what shops sell (packs, cans); or pantry tracking (Phase 2) starts subtracting what's at home.

## D-037 (2026-12-15) The Shopping screen (1d): choices made while building it
**Decision:** Made by Claude in session 8, building on D-036; the owner hasn't seen them yet and can overrule any.
- **Layout** (`features/shopping/shopping_screen.dart`): a header with the trip's days (chips when there's a choice), then "Shopping day: Sun 20 · 12 to buy" ("today", "tomorrow", "was Sun 13"; "all ticked"). Below it, the aisles in store order, each a heading and a card of rows: tick box, name, a muted line (the recipes; "Optional · …"; "Added by you"), the amount on the right (at most 132 dp, 2 lines). Staples come last, folded, in "You probably have · N", with their names as the subtitle.
- **Tap** anywhere on a row ticks it; ticked rows are struck through and sink to the end of their aisle. **Press and hold** opens the item's sheet.
- **Item sheet:** "4 cloves + 1 head in all" when several meals need it; "For" lines ("Thu 17 · Chili · 2 cloves (optional)"); "I always have this" (planned items only); aisle chips; Delete (hand-added items only). Every choice closes the sheet first, then shows a snack with Undo. A choice that matches what the defaults would give anyway stores null: a staple flag equal to the default list, or an aisle equal to the rules' guess. Later rule improvements then still reach that item.
- **On a trip's own shopping day** (the current and next trips are the same one, e.g. a "rest of the week" plan made today), the chips offer that trip and **the one after it** (`tripAfter`, `tripChoicesProvider`), so next week's list can always be reached. A picked trip sticks only while it's still on offer.
- **A hand-added item carried over** from an earlier trip moves to the trip it's ticked on (`setItemTicked(tripEnd:)`), so it stays on that list struck through instead of vanishing.
- **Share** is disabled when nothing is left to buy. It sends the unticked non-staples by aisle; without a share sheet (no Android side) it copies the list ("Copied the list"). **⋮ → Untick all** with Undo ("Unticked 2 items").
- **"+"** (`ShoppingFab`, in `HomeShell`) asks for one line. The calendar's 🛒 Shopping badge opens the tab.
- **Rules for the shopping key, from the imported Food Network recipe** (L-042):
  - A unit behind a size word ("1 large bunch fresh thyme") or at the start of a saved name ("bulb of fennel") is read as the unit (`unitFromName`). One-letter words never count ("t" means teaspoon).
  - An instruction after the name with no comma ("carrots cut into 2-inch chunks", "oil for frying") is dropped from the key: everything from `cut`/`for`/`to`, unless it's the first word ("cut green beans"), then a dangling `and`/`or`/`then`/`with`.
  - `bulb` is a new count unit.
  - Fennel, chard, okra, parsnip, turnip, watercress and bok choy are Produce.
  - The parser is unchanged for sizes, so the recipe page shows the line as written.
**Why:** Speed and low effort (CLAUDE.md), and what the list looked like on the emulator with real data (L-037, L-040, L-042).
**Rejected:** a confirmation for Untick all (Undo instead, D-022); taking the unit after a size word in the ingredient parser (the recipe page would show "1 bunch large fresh thyme"); `or` as an instruction word ("chicken or vegetable broth" would become chicken); oregano and tarragon as Produce (recipes mostly mean dried).
**Revisit if:** the owner wants a hand-added item merged with a planned one of the same name (now two rows); made meals to drop off the list (D-036 counts them, so the list doesn't shrink mid-trip); or the FAB covering a row's amount while scrolling bothers them (the list has room at the bottom, so the last row clears it).

## D-038 (2026-12-15) Shopping: a shopping day's 🛒 opens that day's trip; a hint when nothing is planned
**Decision:** Made by Claude in session 9, after the emulator recheck of 1d; the owner hasn't seen it yet and can overrule it.
- **The calendar's 🛒 Shopping badge opens the list of what that day's shop buys**, whatever trip the Shopping tab showed last. The pick is kept as the trip's **shopping day** (`pickedTripProvider` holds a `Day`, not a `ShoppingTrip`): the chips set it to their trip's shopping day, and the badge to its own day (`onShopping` in `plan_screen.dart`). `tripChoicesProvider` and `shownTripProvider` turn the day back into a trip.
- **A trip the chips don't usually offer gets a chip of its own while it's picked.** The calendar runs to the end of next week, so its last Sunday's trip (shop Sun 27 → Mon 28 – Sun 3) isn't one of the two usual chips. That trip (`tripsAround(day, …).next`, kept only if its shopping day is that day and not in the past) is added to the chips, sorted by shopping day; three chips wrap onto two rows at 384 dp. Picking another chip, or the day passing, takes it away again.
- **A list with only hand-added items** (carried over from an earlier trip, D-036) shows "No meals planned for these days yet." with **Go to the plan** above them (`_NoMeals`), because the empty state's own hint doesn't show once there's a row.
- **Hand-added items show with a capital first letter** ("paper towels" → "Paper towels"), like the planned ones. They're stored as typed; the snack still says "Added paper towels".
**Why:** On the emulator, after looking at next week's list, today's 🛒 opened next week's empty list instead of today's shop (L-044). A badge on a day means that day's shop.
**Rejected:** forgetting the pick whenever the owner leaves the Shopping tab (a quick look at the calendar would lose the week they chose); badges only on the days whose trip is a chip (the last Sunday would have a badge that does nothing different from the tab).
**Revisit if:** the owner finds the third chip cluttered, or wants the list to open on a given trip by default after some time away.

## D-039 (2026-12-15) The owner's feedback after trying 1b2, 1c and 1d on the phone; what comes next
**The owner's list** (session 9, after using the planner on the phone), in their order:
1. The Plan tab shows one period at a time, as an agenda (a month view and a day view may come later).
2. Planning picks a **start day and an end day**, not only "rest of this week / next week" (the quick choices can stay).
3. "Generate" can add **sides** to the entrées (entrées only stays the default): at random, or from a section on each recipe naming the library sides, or the kinds of sides, that go with it ("steamed veggies, beans, mixes, salads"). **Drinks and desserts** as well.
4. A way to **delete many meals at once**.
5. Within each day, dishes **grouped by meal** (lunch, dinner…).
6. **Drag meals** around the plan.
7. Every recipe has an **estimated cost and calories, protein, fat and carbs**, worked out by the app where it can.
8. A **leftovers tab**: what's left, when it expires, "eaten" (already Phase 3 in PLAN.md; the owner said to add it to the plan if it wasn't there).
9. The owner is still thinking about whether the leftover options are enough for planning.
10. **Busy days don't say which date** they mean, and a shopping period can be longer than Monday to Sunday.
11. Per-day options also let you **choose leftovers for a given day**, and **leave out certain meals or types** that day.
12. **Variety takes a custom number.**
13. **Rough targets per day of the week** (cost, time, protein, fat, carbs) that the planner aims for.
14. **Reminders for making things ahead**, as push notifications (1e).

**Their answers to Claude's questions** (AskUserQuestion, session 9):
- **Shopping periods:** "plan tab should show shopping periods, which won't necessarily be a week long (could be a couple days, could be two weeks). planner should account for food storage and potentially expiring before the meal is made. … there should be some way to create a shopping period and then if there are multiple periods you can switch between them. shopping period defined by start and end days." Design: D-040.
- **Build first:** the calendar and planning changes (items 1, 2, 4, 5, 6, 10, 11, 12, plus food storage).
- **1b2 and 1d both worked** on the phone, so 1b2, 1c and 1d were merged into `main` (`6431c41`, `b03fbb1`, `1148d8c`).
- **Prices for cost estimates:** US national averages from government data, bundled in the app; later replaced by prices from scanned receipts (Phase 2).

**Order (Claude's proposal, agreed by the owner's choice of what comes first):**
1. **1c2 Shopping periods and the calendar** (D-040): items 1, 2, 4, 5, 6, 10, 11, 12 and food storage.
2. **1c3 Sides, desserts and drinks** (item 3).
3. **1h Nutrition and cost estimates, then daily targets** (items 7, 13): Phase 4's nutrition data (D-016) is pulled forward, with US average prices.
4. **1e Prep reminders** (item 14), then 1f timers and 1g backup.
5. **Leftovers tab** (item 8): Phase 3, unless the owner asks for it sooner.
**Why:** The owner's choice of what comes first; the rest in the order each builds on the one before (sides go under the meals of the new calendar; targets need the nutrition and cost data).

## D-040 (2026-12-15) Shopping periods (1c2): the Plan tab, planning, and the shopping list follow them
**Supersedes in part** D-030 (shop Sunday, plan Monday to Sunday), D-033 and D-034 (the calendar runs from today through next week; "Plan a week" picks the rest of this week or next week), and D-036 (weekly trips from the default shopping weekday).
**Decision** (the owner's answer in D-039; the details are Claude's, and the owner can overrule them):
- **Confirmed by the owner** (session 10, AskUserQuestion, each the recommended option): the shopping is done on a period's **first day**; meals go **only on days inside periods**; **press and hold, then drag** moves a dish, and letting go without moving selects; a day's options are **for that date, unless "Every Monday" is switched on**.
- **A shopping period** has a start day and an end day, from 1 to 28 days. **The shopping is done on the start day**, and it buys for every meal from the start day through the end day.
- **The owner creates periods.** A new one starts the day after the last period ends (today, if that's past or there are none) and runs a week. Start and end can be changed (a date picker each), with quick lengths **3 days / 1 week / 2 weeks**: the "discrete toggles" the owner wanted to keep. **Periods never overlap**: a change that would overlap another period is refused, and the message names it. Gaps are allowed (days away from home); nothing is planned on them.
- **Every meal belongs to a period by its day.** "+" on a day, "Add to plan" on a recipe, and Move offer the days of existing periods (from today on), plus "New shopping period…". A period can be given new dates (meals left outside it are deleted, with Undo) or deleted with all its meals (with Undo).
- **The Plan tab shows one period at a time** as an agenda: ‹ "Sun 20 – Sat 26" › at the top (arrows switch; tapping the dates lists every period and "New shopping period"). It opens on the period that includes today, else the next one, else the last. Each day has its heading (🛒 on the start day, 👤 people), then the **dishes grouped by meal** (Breakfast, Lunch, Dinner, Snack, each only when it has dishes), then "+". With no periods at all, the tab offers to create the first.
- **Drag to move:** press and hold a dish, then drag it onto another day's meal; the drop target lights up and the list scrolls near its edges. Released without moving, the press **starts selecting** instead (as in the Library, D-024): tap dishes to add them, tap a day's heading for all its dishes, Select all, then **Delete with Undo**. ⋮ on the app bar also has "Clear all meals" for the period (with Undo), "Change dates" and "Delete period".
- **Planning fills the shown period.** The button is "Plan meals"; its sheet shows the period's dates (tap to change them), the preset and Generate / Adjust, as before. Meals that are locked, made, skipped or added by hand stay (D-032).
- **Per-day options, by date** (items 10, 11): the settings screen lists the period's days with their dates ("Mon 21 Dec · Dinner · up to 30 min"). A day's sheet sets: the **meals** to plan that day; the **time and effort limits**; **leftovers** for a meal that day (the planner cooks an earlier meal bigger, within what keeps); and **tags to leave out** that day ("no oven on Wednesday"). A switch "Every Monday" saves the choice for that weekday (kept in presets, which stay relative to weekdays, D-009); otherwise it's for that date only (kept with the plan). The old "Shopping day" setting is gone from the screen (the period decides; the JSON field is kept and ignored).
- **Variety** gets a "Custom…" chip for any number of days.
- **Food storage** (the owner's "account for food storage and potentially expiring before the meal is made"): a built-in table of how long fresh ingredients keep in the fridge (keyword rules like the aisles, values from USDA FoodKeeper, D-016). A recipe goes on day *n* of a period only if its fresh ingredients keep *n* days, unless they freeze well (meat, fish, bread): then the meal and the shopping list say "Freeze it when you shop" and the meal reminds to thaw it the day before (a notification once 1e exists). Recipes with quick-spoiling ingredients are favoured early in the period. Leftovers are planned only within the recipe's fridge days (3 when it doesn't say).
- **The shopping list follows the periods:** its trips are the periods (the current one, and the next), the 🛒 badge on a period's start day opens it (D-038), and ticks and hand-added items stay with the period's last day as before (`tripEnd`).
- **Storage (schema v4):** a `shopping_periods` table (`SyncedRow`: `startDay`, `endDay`). The upgrade makes a period from each saved plan (overlapping ones merged) and, for meals on days no plan covers, from the weekly trip around them (D-036's rule), so nothing disappears and ticks keep their trip. `meal_plans` stays as the record of what was generated with which settings.
**Why:** The owner's answer (D-039). Periods made by the owner match how shopping actually happens (a few days, a week, two weeks, time away), and one rule decides both the calendar page and the shopping list.
**Rejected:** fixed weeks from a shopping weekday (the owner's periods vary); overlapping periods (a meal would belong to two shopping lists); showing days outside periods (gaps are days without shopping: nothing to plan); a drag handle on every dish next to long-press for selecting (one more thing to aim at on a small row; one press-and-hold does both).
**Revisit if:** the owner shops more than once within a period (a mid-period top-up shop), wants meals on days outside periods, or wants the month or day views (D-039 item 1).

## D-041 (2026-12-15) Shopping periods, step 1: the data, the upgrade and the Shopping tab
**Decision:** Made by Claude while building 1c2's first step (D-040); the owner hasn't seen them and can overrule any.
- **Storage:** `shopping_periods` (schema v4; rows are `ShoppingPeriodRow`, the domain's class is `ShoppingPeriod` in `lib/domain/planner/periods.dart`). `PeriodRepository` adds, re-dates and deletes periods; overlaps throw `PeriodOverlap(other)` and lengths outside 1–28 days an `ArgumentError` (the screens prevent those).
- **The upgrade** makes periods from each saved plan (overlapping plans merged), then from the weekly trip (D-036) around every day that has a meal **or a shopping-list item** no plan covers, cut short where it meets a plan's days. The weekday is the default preset's, else "Last used", else Sunday. It reads with plain SQL, so later changes to those tables can't break the step.
- **New dates** delete the meals left outside (with their leftovers; leftovers left alone make their meal for fewer, as `deleteMeal` does) and **move the period's ticks and hand-added items to its new last day** (they're keyed by `tripEnd`). **Deleting** a period deletes its meals; its unticked hand-added items carry over to the next period like any others. Both return a `PeriodEdit` for Undo, which is refused (`PeriodOverlap`) if another period has taken the days meanwhile.
- **Saving a generated plan gives its days without a period a period of their own** (`gapsIn`). It keeps "Plan a week" feeding the list until step 4 makes planning fill an existing period; after that it does nothing, and it guarantees no generated meal is left off every list.
- **The Shopping tab:** chips for the period under way and the next one; a period opened from its 🛒 on the calendar is added as a third chip while picked (past periods too, since the Plan tab can show them). It opens on the picked period; else on the one under way when today is its shopping day; else on the next, unless nothing is planned in it and the one under way has meals (D-036's rule). With no period under way or to come: "No shopping period yet" and Go to the plan. `tripAfter` and the weekly trips are gone (`trips.dart` deleted): the period under way and the next one are never the same now.
- **The calendar's 🛒** shows only on periods' first days (no more weekday fallback).
- `PlanRepository.deleteMeals(ids)` deletes several meals at once with `deleteMeal`'s rules, for periods now and for selecting (step 3).
**Why:** Nothing the owner planned or ticked may disappear in the upgrade (D-040), and the list must follow the period's days when they change.
**Rejected:** keying ticks by period id (a schema change to `shopping_items` for little gain; D-040 kept `tripEnd`); typed drift queries in the upgrade step (a later column change would break upgrades from v3).
**Revisit if:** a period's dates get changed often enough that orphaned ticks on old last days ever show up on a new period with the same last day.

## D-042 (2026-12-15) Shopping periods, step 2: how the Plan tab shows them
**Decision:** Made by Claude while building 1c2's second step (D-040); written in session 10, tested and checked on the emulator in session 11 (not yet on the phone); the owner can overrule any.
- **The period bar** sits in the app bar's bottom: ‹ and › go to the period before or after (disabled at the ends); the dates (with ▾) open the list of periods.
- **The list of periods:** "New shopping period" first, then the periods from today on in date order, then "Earlier" ones, most recent first. Each row: its dates, "Now · 7 days · shopping Sun 20 Dec" (shopped/shopping/today); a tick on the one shown.
- **Which days show:** all of the shown period's days. In the period under way the list **starts at today**, and the days before it sit above, a scroll up away (a `CustomScrollView` centred on today), so opening the tab still shows today first. Earlier days' headings are muted. A period that's over says "This shopping period is over" with **New period**.
- **No periods at all:** a card "Plan by shopping period" explaining it (the days one shop is for, shopped on the first day) with **New shopping period**.
- **The period sheet** (new and Change dates): First day ("You shop on this day") and Last day rows, each opening a date picker; chips **3 days / 1 week / 2 weeks**; a line "7 days: Sun 20 – Sat 26". In a **new** period, moving the first day keeps the length (the period moves). In **Change dates** it keeps the **last day** (session 11, seen while checking the sheet on the emulator: with the old rule, "I shopped Monday, not Tuesday" on Tue 15 – Sun 20 would have moved the end to Sat 19 and offered to delete Sunday's meals); only when the last day would then be before the first, or more than 28 days on, does the length stay instead. The last day can be at most 28 days on; the first from 60 days back to a year ahead. An overlap shows "Overlaps Sun 13 – Sat 19: shopping periods can't share days." and disables the button; Change dates also says how many meals the new dates would delete.
- **The ⋮ menu came in step 2** (D-040 had it with drag and select): Change dates, Clear all meals, Delete period, each done at once with Undo (D-022). Undo is refused with a message if another period took the days meanwhile.
- **Adding or moving a meal** offers the days of periods from today on, grouped under each period's dates when there's more than one, plus the day it started from (so Move from a past day works); "New shopping period…" opens the period sheet there and then selects its first day (or today). With no period from today on, it says so and the button waits.
- **Dishes are grouped by meal** under a small label ("Dinner"), so a dish's own line no longer names its meal: it shows only what differs (Leftovers, the way to cook, servings, Made, Skipped).
**Why:** D-040, with the fewest taps for what comes up every day (today's meals first; a new period from wherever a meal is being added).
**Rejected:** showing only today and later in the period under way (the shopping day and the days just gone, where meals get marked made, would be out of reach); a separate screen for managing periods (the list sheet and ⋮ cover it); date-picker rules that grey out other periods' days (the picker asserts its starting date is allowed, which a 2-week chip can break; the overlap message does the job).
**Revisit if:** the owner misses the earlier days above today, or finds the list of periods too long once there are months of them.

## D-043 (2026-12-15) Shopping periods, step 3: dragging, selecting and deleting dishes
**Decision:** Made by Claude while building 1c2's third step (D-040); written in session 11, **not yet covered by its own tests or seen on a device**; the owner can overrule any.
- **Press and hold a dish** (`LongPressDraggable`, Android's long-press delay, a buzz when it lifts) picks it up. **Dropped on one of a day's meal groups** ("Breakfast" card), it joins that meal; **dropped anywhere else on a day** (its heading, "Nothing planned", the gaps), it keeps its own meal on that day: a dinner dragged to Thursday is Thursday's dinner. The group or day under the finger lights up. Dropping where it already is does nothing.
- **No drop zones for meals a day doesn't have** (PROGRESS's earlier plan): they'd appear the moment a dish lifts, shifting the whole list under the finger. A dinner can still become a lunch on a day without lunch through ⋮ → Move.
- **Let go without moving** (less than the touch slop, 18 px) → selecting, as in the Library (D-024): the app bar shows ✕, "N selected", Select all and Delete; tapping a dish (or pressing it) picks or drops it; the day's "+" becomes a circle button ("Select Wednesday's meals"), and tapping the day's heading does the same; ⋮ and the 🛒 badge are off meanwhile; the "Plan a week" button hides. **Delete** is immediate with Undo ("Deleted 3 meals", "… and their leftovers"). Back or ✕ ends selecting; switching periods ends it too, so Delete never hits dishes off screen.
- **A press no longer opens the meal sheet** (D-034 had long press or ⋮); ⋮ does, and a tap on a dish without a recipe.
- **Moving a cooked meal moves its leftovers by as many days**, locked like the meal, so they never come before it (Tue's chili with Wed's leftovers → Thu, leftovers Fri). Leftovers whose new day is in no shopping period stay where they are. This applies to dragging and to the sheet's Move.
- **Every move has Undo** now, the sheet's Move too ("Moved to Thursday's dinner, with its leftovers").
- **Scrolling while dragging:** within 40 dp of the list's top or bottom edge the list scrolls (Flutter's `EdgeDraggingAutoScroller`, the one `ReorderableList` uses), driven by a `Listener` around the list (L-050).
**Why:** D-040's "press and hold, then drag", and selecting from the same press, with nothing moving under the finger when a dish lifts.
**Rejected:** drop zones for missing meals (above); dragging while selecting (several dishes at once: not asked for, and a press while selecting already means "pick this").
**Revisit if:** the owner wants to drag a dish into a meal the day doesn't have yet, or drag several selected dishes at once.

## D-044 (2026-12-15) Dragging a dish: the screen finds the drop spot; edge scrolling by frame; a clear day outline
**Decision:** Made by Claude in session 12, after the emulator check of D-043's drag (L-051); refines D-043; the owner can overrule any.
- **No `DragTarget`s.** Each day section and each meal group carries a `_DropSpot(day, slot?)` in a `MetaData` (translucent). The Plan screen hit-tests the finger's position itself (`_spotAt`): on every pointer move, on every frame while a dish is dragged, and once more when it's let go. The innermost spot that would move the dish wins: a meal group ("Breakfast") before its day; never the dish's own day (for a day) or own meal (for a group). So when the list scrolls under a still finger, the lit-up spot follows, and letting go drops the dish where the finger is.
- **Scrolling near the edges:** within 48 dp of the list's top or bottom edge, a ticker scrolls the list with `jumpTo` every frame, 150 dp/s at the zone's start up to 1200 dp/s at the edge (and past it). It works upwards too, into the days before today. Flutter's `EdgeDraggingAutoScroller` is gone (it animates, and an animating list ignores pointers).
- **The day under the finger** gets a 10 % primary tint **and a 2 dp primary outline 8 dp outside its cards**, so it shows on both sides of the dragged copy, which covers the middle. Nothing inside the day moves or resizes. A meal group still gets its primary label and card border.
- **A tick** (`HapticFeedback.selectionClick`) each time a new spot lights up.
- **The "Plan a week" button hides while a dish is dragged** (`planDraggingProvider`, read by `HomeShell`), so it covers no day near the bottom right.
- Unchanged from D-043: letting go less than the touch slop from the press selects; letting go anywhere that isn't a spot (or on the dish's own day) does nothing; every move has Undo.
**Why:** On the emulator, holding a dish at the bottom edge scrolled the list by 20 dp and stopped, and letting go there did nothing at all; and the day highlight was almost invisible behind the dragged copy (L-051).
**Rejected:** keeping `DragTarget`s and sending a synthetic zero-distance pointer move after each scroll step so they look again (works, but fakes input events); keeping `EdgeDraggingAutoScroller` with `onScrollViewScrolled` (it still animates, so the list ignores pointers while it scrolls); moving the dragged copy above the finger (it would no longer look picked up).
**Revisit if:** the owner finds the edge scrolling too fast or too slow (`_edge`, `_slowest`, `_fastest` in `plan_screen.dart`), or the tick annoying.

## D-045 (2026-12-15) Dragging a dish: below the last day counts as the last day; meals light up outside their card; only the list is searched
**Decision:** Made by Claude in session 13, after the emulator check of D-044 (1c2 step 3.7); refines D-044; the owner can overrule any.
- **The room below the last day** (96 dp kept free for the "Plan a week" button) is a drop spot for **the last day**: held at the bottom edge, the list scrolls to its end and the finger ends up below the last day. That day lights up, and letting go puts the dish there (same meal). Before, nothing happened.
- **A meal group under the finger** ("Dinner") lights up like a day: a 10 % tint and a 2 dp outline 8 dp outside its card (`_DropHighlight` with `top`/`bottom`), plus its primary label. The card's own border is gone: the dragged copy is exactly as wide as the card and hid it, and `Material` animated the border in and out (200 ms), so a meal just passed still showed a fading outline.
- **The drop spot is searched in the list only** (`box.hitTest` on the list's render box, not the whole window): a snack bar ("Moved to … · Undo" from the move just made) or a button drawn over the list no longer hides the day underneath. The snack sits right over the bottom edge zone while a dish is dragged (the button it normally floats above is hidden then).
**Why:** On the emulator, a dish held at the bottom edge until the list ended was let go below Sun 27 and nothing happened; and a meal group's highlight showed only as a blue "Dinner" label. The widget test showed the snack case.
**Rejected:** hiding the snack when a drag starts (the previous move's Undo would go too); shrinking the dragged copy so the card's border shows (it should look like the dish it is).
**Revisit if:** the owner drops a dish below the last day by mistake (then make that area a plain "nothing" again and stop the edge scrolling a little earlier).

## D-046 (2026-12-15) Day rules: planning options by weekday and by date (1c2 step 4a, the planner)
**Decision:** Made by Claude in session 13, filling in D-040's "Per-day options, by date" (which the owner confirmed); the owner can overrule any.
- **`DayRule`** (`lib/domain/planner/plan_settings.dart`): the meals to plan that day (`meals`; null = the plan's own meals, empty = nothing that day, `DayRule.off`), `maxMinutes`, `maxEffort`, the meals to make from leftovers (`leftovers`, e.g. Tuesday's lunch) and tag ids left out that day (`excludedTagIds`, added to the plan's own).
- **Two places:** `PlanSettings.days` (weekday 1–7 → rule) is kept in presets and "Last used" (D-009: presets stay relative to weekdays). `PlanSettings.dates` (date → rule) is kept only in the plan's own settings JSON (`meal_plans.settings`); presets and "Last used" are saved `withoutDates`.
- **A date's rule replaces its weekday's rule whole** (`ruleFor(day) = dates[day] ?? days[weekday] ?? DayRule()`), not field by field: what a day's sheet shows is exactly what applies. So a plain date rule is kept in the JSON on purpose: "this date as usual", even if its weekday's rule is off (Tuesdays off, but Tue 22 planned). Plain weekday rules are dropped.
- **Leftovers asked for by a day:** the planner takes the latest lunch or dinner before it, at most `leftoverDays = 3` days earlier, that is still to be planned (not kept, not itself asked to be leftovers, not already feeding another meal), cooks it with double servings and fills the asked-for meal with its leftovers (`leftoverOf`). With none, that meal is cooked fresh and the plan warns "No meal before lunch on Tue 22 Dec to make leftovers from: it's cooked fresh." If nothing fits the source meal, the asked-for meal is cooked fresh (the "Nothing fits" warning says why). The 3 days become the recipe's fridge days in step 5.
- **The plan-wide leftover rule** (D-030: a cooked dinner feeds the next day's lunch or dinner) still applies, but never takes a meal some day asked to be leftovers, or a meal that already feeds one.
- **Warnings name the date**, not the weekday ("Nothing fits dinner on Mon 21 Dec (30-minute limit)"): a two-week period has two Mondays.
- **`weekdays`, `maxMinutes` and `maxEffort` are gone** from `PlanSettings`. Old JSON (presets, "Last used", saved plans) is converted when read: a weekday missing from `weekdays` becomes `DayRule.off`, and the limits go into that weekday's rule. `toJson` writes only the new fields. `shoppingDay` stays in the class and the JSON because the v3 → v4 upgrade reads it; nothing else uses it (D-040: a period's first day is its shopping day).
- "Suggest another" (the plan editor) plans just that meal through a date rule (`ruleFor(day)` with `meals: {that meal}` and no leftovers), so the day's limits and tags still apply.
**Why:** D-040 asks for options per date with an "Every Monday" switch. One whole rule per day keeps the day sheet simple: no "same as Mondays" state per field. "Cook an earlier meal bigger" is what the owner asked for leftovers on a day; three days is a safe fridge limit until recipes say otherwise.
**Rejected:** merging a date's rule into its weekday's field by field (each field would need an "inherit" state on the sheet); one meal feeding two later meals (triple servings; maybe with food storage, step 5); cooking the source after the leftovers (impossible).
**Revisit if:** the owner wants leftovers from a particular meal or day, or one big cook to cover two later meals.

## D-047 (2026-12-15) "Plan meals" and the day sheet (1c2 step 4b, the screens)
**Decision:** Made by Claude in session 14, building D-040's "Planning fills the shown period" and D-046's day rules into the screens; the owner can overrule any.
- **The button is "Plan meals"** and plans the period the Plan tab shows, **from today on** (a period under way: today to its last day; a future one: all of it). If the shown period is over, it plans the period under way, else the next one, and the tab switches to it. With neither, the new-period sheet opens first, then "Plan meals" for the new period.
- **The saved plan** covers the days planned (today to the end), and its shopping day is the period's first day, even when that's before today. Planning inside a period makes no new periods.
- **The sheet:** a row with the days planned ("Tue 15 – Sun 20", "6 days left · shopped Mon 14 Dec"; only a trailing edit-calendar icon, since a leading calendar icon beside it read as doubled on the emulator); tapping it opens **Change dates** (the same as ⋮ → Change dates, Undo included), stacked on top, and the sheet follows the new dates. "Already planned…" when a generated plan covers any of those days. Presets, the summary, Adjust and Generate as before. Its "Days" chips (rest of the week / next week) are gone, with `PlanWeek`, `currentPeriod`, `nextPeriod` and `nextShoppingDay`.
- **The settings screen** lost "Days", "Shopping day", "Days of the week" and "Busy days". New: **"Days"**, one row per date being planned, titled like the calendar ("Today · Tue 15 Dec"), with what the day asks for: "Dinner", "Lunch, dinner · up to 30 min", "Lunch from leftovers, dinner · no oven · every Monday", "Nothing planned". "every Monday" marks a day that follows its weekday's rule. Cuisines read as names ("no Indian"), other tags lower case ("no oven").
- **A day's sheet** (tap a row): **Meals** chips (none = nothing that day; picking exactly the plan's own meals again means "as the plan", so a later change to the plan's meals reaches the day); **Leftovers** chips "Lunch from leftovers" / "Dinner from leftovers", only for the meals that day has; **Ready in** (Any time, up to 15/30/45/60 min); **Effort** (Any, Easy only, Up to medium effort); **Leave out** (cuisine, method, diet, other tags, on top of the plan's own); the last four are hidden when nothing is planned that day. **"Every Monday"** (the weekday's name) at the bottom.
- **The switch:** it starts on only when the date has no rule of its own and its weekday has one. On: what the sheet shows becomes the weekday's rule, and the date's own rule goes. Off: it's the date's rule, and the weekday's rule goes back to what it was when the sheet opened, so switching on and off again changes no other Monday; switching off a rule that was already the weekday's gives the date a copy, and every other Monday keeps it. A date rule with nothing in it is kept only while its weekday has a rule ("this Monday as usual", D-046).
- **Days off every week** (the old "Days of the week" chips): a day's sheet with no meals and "Every Saturday" on.
- **Variety** has "Custom…" (a number, 1 to 60 days; more is taken as 60); a custom value shows as a chosen chip.
- **The presets' summary line** says "options by day" for any weekday or date rule other than a day off (it said "busy days", which only covered time and effort).
- Change dates' code moved to `period_sheets.dart` (`changeDatesInteractive`, `undoPeriodEdit`), shared by ⋮ and the sheet. The unused `startingSettingsProvider` went.
**Why:** D-040 and D-046; the fewest taps for the usual case (Plan meals → Generate), and a day sheet that shows exactly what applies to that date.
**Rejected:** carrying a period's date options from its last plan into the next "Plan meals" for the same days (they'd apply unseen unless the owner opens Adjust; one-off dates are rarely planned twice); hiding the button on a period that's over (the tab would have nothing to plan from; switching to the period under way is one tap less); closing the sheet for Change dates and reopening it (the stacked sheet keeps the place, and Change dates warns in red before deleting meals); a "same as Mondays" state per field on the day sheet (D-046: one whole rule per day).
**Revisit if:** the owner plans the same period twice and misses the date options of the first plan, or finds the list of days long on a two-week period (fold it, or show only days with options).

## D-048 (2026-12-16) Food storage: a meal goes only on a day its fresh food still keeps; freeze meat, fish and bread when you shop (1c2 step 5)
**Decision:** Made by Claude in session 15, building D-040's last bullet (the owner's ask: "account for food storage and potentially expiring before the meal is made"); the owner can overrule any.
- **The table** (`lib/domain/storage/shelf_life.dart`): `shelfLifeFor(key, unitKeys:, name:)` gives `ShelfLife(days, freezes:)` for a shopping key, or null for food that keeps (dry goods, cans/jars/bottles, sauces, spices, oils, cured meats, frozen food, and anything with no source). **Days are the lower end** of the sources for the fridge, counted from the shopping day (1–2 days → 1). Sources, read in session 15: FoodSafety.gov's Cold Food Storage Chart (the PDF hosted by the Virginia Department of Health; foodsafety.gov and fsis.usda.gov refuse automated fetches, L-027), UNL Extension's Home Food Storage Chart, Ohio State HYG-5403 (cream), and produce guides found by search (FoodKeeper-based, UConn) for peppers, mushrooms, berries, green beans, green onions, eggplant and tofu. The values and the order of the rules are in the file's doc and tests.
- **Only meat, fish and bread freeze** (`freezes: true`). Vegetables and dairy don't: frozen raw vegetables need blanching first, and milk and soft cheese change texture.
- **Left out** for lack of a number (they count as keeping): fresh herbs, bean sprouts, kale and other cooking greens, leeks, mangoes, lemons and limes, ginger, tomatoes (kept on the counter).
- **A recipe's perishables** (`perishablesOf`): its non-optional ingredient lines with a shelf life, once per food as shown ("chicken thighs", with boneless/skinless/raw dropped). Optional lines don't count.
- **The planner** (`generatePlan(shoppingDay:)`, null = the period's first day; `makePlan` and `PlanEditor` pass the period's shopping day): a recipe goes on day *n* after the shop only if every perishable that doesn't freeze keeps *n* days (`storageFor(perishables, n).keeps`). The ones that freeze may go later: the meal says to freeze them. While a short-lived item (≤ 4 days) is still fresh, the recipe's weight is ×2, so what spoils first is eaten first and what keeps is left for the end of the period.
- **Leftovers only from a dish that keeps until they're eaten:** `PlannerRecipe.leftoversKeep` = the recipe's `fridgeDays`, else 3 (`defaultFridgeDays`; FoodSafety.gov gives 3–4 days for leftovers). A dinner's next-day leftovers need ≥ 1; a meal a day asked to be leftovers (D-046) needs the gap in days. `leftoverDays = 3` stays the outer limit.
- **When nothing fits a meal**, the planner gives in, in this order: repeats, then a day's leftovers (that meal is cooked fresh: "Nothing for dinner on Mon 21 Dec keeps 3 days: dinner on Thu 24 Dec is cooked fresh, not leftovers."), then storage ("Nothing fits dinner on Sat 26 Dec with food that keeps. Greek salad's cucumber may not keep until then: about 4 days from the shop."; worded so since D-058).
- **Where it shows** (no schema change: everything is worked out from the recipe and the period): the proposed plan's row ("Freeze the salmon when you shop", "The cucumber may not keep until then") and its sheet; the calendar tile ("Freeze when you shop · thaw Wed 23", "Frozen · thaw Wed 23" after the shop, "Thaw today" the day before; nothing on the day) and the meal sheet ("Freeze the salmon when you shop; thaw in the fridge on Tue 22 Dec."); the shopping list row ("Freeze it", or "Freeze what's for Fri 25 Dec" when only some meals need it), the item sheet ("· freeze it" per meal) and the shared text ("(freeze it)" / "(freeze some)"). **Thaw = the day before** in the fridge; the reminder itself waits for 1e's notifications.
**Why:** The owner shops once per period and cooks through it; a meal late in the period mustn't depend on food that's gone off by then, and freezing is the cheap way out for meat and fish. Lower bounds and few, sourced numbers because these are estimates (D-016).
**Rejected:** a column for "frozen" on planned meals (it can be worked out, and no schema change means no migration); counting herbs (they'd push most recipes to the first days for a garnish); letting vegetables freeze; using FoodKeeper's whole dataset (not reachable from here, and far more detail than a planner needs).
**Known gaps:** a whole chicken or a big roast takes more than a day to thaw; "thaw the day before" is approximate. The fridge days of an opened can, or of a cooked component (rice), aren't modelled. **Revisit if:** the owner finds meals with salad greens or berries always at the start of the period, or wants items like herbs counted.

## D-049 (2026-12-16) When the planner has to repeat a recipe, it repeats the one planned longest ago
**Decision:** Made by Claude in session 16, after diffing the samples' plans before and after food storage (1c2 step 5.4, L-057); refines D-008 and D-048; the owner can overrule it.
- When no recipe outside the no-repeat window fits a meal (the "repeats" fallback, D-048's first tier), the planner now keeps only the candidates whose nearest use (in this plan, in the meals kept, or in `recentMeals`) is furthest from that day, then makes its usual weighted pick among them. Before, any recipe that fitted could come back, at random.
- The warning is unchanged ("Not enough recipes to avoid repeats: some come up more than once.").
- This also applies to "Another suggestion" on the proposed plan (the plan editor plans one meal through `generatePlan`).
**Why:** Late in a two-week period, food storage leaves only the recipes with nothing fresh or with meat and fish to freeze (six of the 25 samples). With random repeats, a two-week lunch-and-dinner plan had Spaghetti aglio e olio for four of six meals in a row (dinner, leftovers, dinner, leftovers). With this rule, the closest repeat in the samples' two-week plans is 6 days apart (it was 2–4; 7–10 before food storage).
**Rejected:** weighting by days since last use (still allows a dish two days running); widening the storage rule instead (the meals would rely on food that's gone off).
**Revisit if:** the owner wants favourites to come back more often than "longest ago" allows.

## D-050 (2026-12-16) Food for a meal planned after the shop is bought when it's planned; storage notes on their own line
**Decision:** Made by Claude in session 16, after the emulator check of D-048 (1c2 step 5.5); refines D-048 and D-047; the owner can overrule any.
- **When a meal's food is bought** (`foodBoughtOn` in `domain/storage/shelf_life.dart`): its period's first day, or the day the meal was put on the plan (`planned_meals.createdAt`) when that's later. Everything about storage counts from that day: the planner, the calendar tile, the meal sheet and the shopping list's "Freeze it" (`ShoppingSource.addedOn`).
- **"Plan meals" after the shop** (a period under way, D-047) counts from the first day planned, which is today: `makePlan` gives the editor `foodBoughtOn(period's first day, days.start)`. The saved plan's own `shoppingDay` stays the period's first day (D-047), a record nothing reads.
- **`PlanRepository` takes the app's clock** (`now:`; `planRepositoryProvider` passes `clockProvider`, which moved to `data/providers.dart`), and `addMeal`/`savePlan` set `createdAt` from it, so tests control the day a meal was planned.
- **The meal sheet after the food is bought:** "Keep the salmon in the freezer; thaw in the fridge on Thu 17 Dec.", "Thaw the salmon in the fridge today.", and nothing once the thaw day is gone (the day of the meal). Before: "Freeze the salmon when you shop; thaw in the fridge on …" as in D-048. The proposed plan's sheet keeps D-048's wording (its food isn't bought yet).
- **The calendar tile** (`storageNote` in `plan_format.dart`) puts its note on a line of its own under the other details, so a date never wraps away from its word: "Freeze when you shop" until the food is bought (the thaw day is in the sheet), then "Frozen · thaw Thu 17" ("thaw tomorrow"), "Thaw today" the day before, nothing on the day. **Food that may not keep shows on the tile too** ("Cucumber may not keep", one more line), not only in the sheet: a meal moved or added by hand, or planned before food storage existed, can depend on food that will have gone off, and that should be visible without opening it.
**Why:** On the emulator (today Wed 16, period shopped Mon 14), "Plan meals" put Beef tacos on tonight's dinner with "Freeze the ground beef when you shop": counted from Monday, but that beef wasn't bought on Monday (the meal didn't exist then). Also, the tiles wrapped "2 servings · Frozen · thaw Sun" with "20" alone on the next line, the sheet still said "Freeze … when you shop" days after the shop, and Chicken tikka masala 7 days after the shop showed only its frozen chicken on the tile, not its cream (3 days).
**Rejected:** a "bought on" column (a schema change for something `createdAt` already tells); the plan's own shopping day (hand-added meals have no plan); counting every meal from today once the shop is past (food bought at the shop would look fresher than it is); non-breaking spaces inside the note instead of its own line (the note still wrapped mid-tile).
**Known gaps:** "Another recipe" on a meal keeps its `createdAt`, so a recipe swapped in after the shop is counted from the earlier day (it may say to freeze what's bought fresh). A meal moved into a period keeps its day of planning, which is right.
**Revisit if:** the owner does a top-up shop on a set day (then periods may need more than one shopping day, D-040's "Revisit if").

## D-051 (2026-12-16) No recipe that needs prep ahead on a meal whose prep should already have started
**Decision:** Made by Claude in session 17, after the emulator check of food storage found a 12-hour marinade on tonight's dinner (L-059); refines D-008 and D-047; the owner can overrule it.
- **Usual meal times:** breakfast 8:00, lunch 12:00, snack 15:00, dinner 18:00 (`MealSlot.usualHour`, `MealSlot.timeOn(day)` in `domain/planner/plan_enums.dart`). Prep reminders (1e) are meant to start from the same times, and may let the owner change them.
- **The rule** (`generatePlan(now:)`, in `_candidates`): a recipe with a lead time (`leadTimeMinutes` > 0: marinate, soak, overnight oats) goes on a meal only if the meal's usual time less the lead time is not before now. Planned at noon, Chicken tikka masala (12 h) can't be tonight's dinner (prep would have started at 6:00) but can be tomorrow's; Beef bulgogi (2 h) can be tonight's; Overnight oats (8 h) can be tomorrow's breakfast if planned by midnight. A prep start exactly at now counts as in time.
- **A hard filter with no fallback tier:** if nothing else fits, the meal stays empty with the usual "Nothing fits dinner on Tue 15 Dec." warning. Giving in would plan a meal that can't be cooked.
- **Where the time comes from:** `makePlan` passes the app clock (`clockProvider`) to `PlanEditor(now:)`, which reads it at each call, so "New suggestions" and "Another suggestion" tapped later check against the time then. `now: null` (the default) checks nothing, so code and tests that don't pass it plan as before.
- **Not affected:** the owner's own picks ("Pick a recipe" on the proposed plan, "Another recipe" and "Add to plan" on the calendar) and meals already on the calendar. 1e's reminders will cover those.
**Why:** "Plan meals" plans from today (D-047), so the first day is partly over when the plan is made, and the planner works in whole days. A plan should never ask for something that can't be done any more.
**Rejected:** dropping lead-time recipes from today altogether (bulgogi's 2 h is fine at noon); a fallback that plans it anyway with a warning (the meal couldn't be cooked); the owner's own meal times now (no screen for them yet; 1e is where they'd be set).
**Revisit if:** the owner eats at other times (then 1e's settings for meal times should feed this rule too), or plans late at night for the next morning and misses a recipe.

## D-052 (2026-12-16) The owner's feedback after trying 1c2 on the phone; 1c2 merged; what comes next
**The owner's words** (session 17, after trying the 1c2 build on the phone), in their order:
1. "If I move a meal in the meal plan, say from lunch to dinner, there is no moving it back to lunch... can there be breakfast/lunch/dinner slots for each day, even if not filled, so I can move stuff into?" (D-043 left out drop zones for meals a day doesn't have; the way back was ⋮ → Move, which the owner didn't find. L-060.)
2. "Select multiple meals from the library (or just one) and generate a shopping list from those specific meals... in the shopping tab there will probably need to be an option to show the list for a certain shopping period, or for the total items, including these added meals."
3. "How do I delete a shopping period after I have made it?", then: "I meant from the little dropdown list where you can see all periods. Also, what happens when a period is over? Does it disappear from the dropdown?" (Delete period is in the Plan tab's ⋮, for the period shown. **Answered in session 17:** a period that's over stays in the list, under "Earlier", most recent first; shown on the tab, it says "This shopping period is over" with New period. The tab opens on the period under way, else the next, else the last.)
4. "Amend plan settings: there should be a checkbox that if unticked applies the plan settings to all period days, while if ticked lets edit days' plan settings individually."
5. "Options in plan settings for cost of meal / cost per week, nutrition (protein/fats/carbs), max prep time / cook time / total time, specific preference for a dish / desire for exclusion."
6. "The changes you made though all seem to be functioning without bugs from what I've done so far." → **1c2 was merged into `main` as `1feeb09`** (D-023). The phone has that code (schema v4).
7. (Sent while the hand-off was being written) "Have a refresh button that refreshes the current shopping list to match the current plan after any changes." The list is meant to follow the plan by itself (D-036): `ShoppingRepository.watchSources` is a drift stream over `planned_meals`, `recipes` and `recipe_ingredients`, so any change to those redraws it; the periods come from `periodsProvider`, and "today" is refreshed when the app resumes. So either a change didn't reach the list (a bug: find which), or the owner looked at another period's list than the one changed, or expected a meal marked Made to leave the list (it stays, D-037 "Revisit if").

**Claude's proposal for each** (the details are Claude's; confirm the marked questions with the owner, as small scenes with real dates, L-046):
- **Item 1 → 1c4: every day shows Breakfast, Lunch and Dinner,** filled or not (Snack only when it has a dish). An empty meal is a slim row ("Lunch" label, "Nothing planned", a "+" that adds a recipe straight to that meal, skipping the meal chips). The rows are always there, so nothing shifts when a dish lifts (D-043's worry), and each is a drop spot like a meal group (D-044's `_DropSpot(day, slot)`). Supersedes D-043's "No drop zones for meals a day doesn't have". *Ask:* none needed (the owner said all three, "even if not filled"); mention that a dinner-only plan gets two empty rows a day, and offer to hide empty rows for meals the plan doesn't use if the list feels long.
- **Item 3 → 1c4: each period in the list of periods gets ⋮** with Change dates and Delete (Undo, as ⋮ on the tab). Past periods stay listed (history; a period's meals feed "not cooked recently"). *Revisit if* the list gets long: fold "Earlier".
- **Items 4 and 5 (times, dishes) → 1c4: the settings screen's options apply to every day; a switch "Set each day on its own"** (off by default) shows the Days list (D-047) for per-day options. The day sheet's options (meals, leftovers, time and effort limits, tags to leave out) move up to the plan level, so a plan-wide time limit exists again (D-046 removed it with "Busy days"). Off: day rules (by date and by weekday) are kept but don't apply, so switching back on brings them back; the summary line says so. **Time limits** become three: prep, cook and total (`maxPrepMinutes`, `maxCookMinutes`, `maxMinutes`; a recipe with an unknown time fits, as now; `wayToCook` checks the variant's own times, else the recipe's, like `wayTotalMinutes`). **Dishes:** "Leave out" already has recipes, tags and ingredients; add **"Include"**: recipes to plan once each in the period, on a day they fit (a warning when one can't). *Ask:* "Say you want Chili this period for sure: is 'Include Chili' (planned once) what you meant, or 'plan Chili more often'?", and whether the switch should start on for presets that already have day rules ("Every Tuesday: lunch from leftovers" on the emulator).
- **Item 5 (cost, nutrition) → 1h:** cost per meal and per week, and protein/fat/carbs, need 1h's estimates first (D-039 items 7 and 13). 1h's targets go on the same settings screen, plan-wide or per day by the same switch.
- **Item 7 → 1c4, first thing: find out what didn't update.** *Ask (one scene):* "When the shopping list didn't match the plan: what had you changed (moved a meal, marked one Made, changed a recipe's ingredients, changed a period's dates), and which period's list were you looking at?" Reproduce it in a widget test before fixing. Then add a refresh anyway, as the owner asked: pull down on the list (`RefreshIndicator`) plus ⋮ → "Refresh list", which re-reads the periods, today's date and the sources (invalidate `periodsProvider`'s dependents, `shoppingSourcesProvider`, `shoppingItemsProvider`) and says "List matches the plan" so the owner knows it ran.
- **Item 2 → 1d2, shop for chosen recipes:** the Library's selection (D-024) gets **"Shop for these"** next to Delete; one recipe's page gets it in ⋮. The recipes (with servings, default the recipe's) are stored in a new table (schema v5, with the migration steps in CLAUDE.md), not as planned meals (meals need a day in a period, D-040). The Shopping tab gets a way to show **a period's list, or everything** (the period's meals plus the chosen recipes). *Ask (one scene):* "You pick Chili and Tacos in the Library on Wed 16 and tap Shop for these. Should they go on the list of the period you're in (Mon 14 – Sun 27), or on a list of their own that the Shopping tab can show alone or added to a period's?" and "Once you've bought them, do they go away when ticked, or stay until you remove them?"

**Proposed order** (ask the owner once, recommending the first): **1c4** (items 7, 1, 3, 4 and the time and dish parts of 5: all on screens the owner just used, no schema change) → **1d2** (item 2, schema v5) → **1c3** (sides, desserts, drinks) → **1h** (cost and nutrition estimates, then the cost and nutrition settings and daily targets) → 1e → 1f → 1g. Still open from D-039 item 9: whether the leftover options are enough for planning (asked in session 17, not answered yet).
**Why:** the owner's list after using 1c2; the order puts first what fixes daily friction on the screens they use most.

## D-053 (2026-12-16) More of the owner's asks (session 17): a recipe's own shopping list, cook mode as a switch, timers, a month calendar with history, sharing
**Amended by D-063:** item 4's month calendar is now Phase 3b, together with a food log, weight and graphs.
**The owner's words** (session 17, after D-052, during the hand-off), with what already exists:
1. "In a recipe, there should be a button to view the shopping list for that recipe. There should also be a button to append that list to the shopping list already made." Nothing like it yet; it's the recipe-page side of D-052 item 2.
2. "When using a recipe, there should be a cook mode toggle that keeps the screen on while the recipe is open." **Since D-024 the recipe page already keeps the screen on whenever it's open** (`ScreenAwake` with `wakelock_plus`, counted with the step-by-step cook mode in ⋮), with no switch. It was never checked on the phone (PROGRESS "Not checked on the emulator… the screen staying on"), so either the owner didn't know, or it doesn't work on their phone.
3. "There should also be a way to open timers in the app so they can be going while you are cooking other recipes / parts of a single recipe in tandem" ("we discussed this; to reiterate"). That is 1f, specified in D-010 (several named timers at once, a timer bar, a timers screen, from a step's time, countdown and alarm notifications) and D-024 (a Timer button on the recipe page, tapping a step's "⏱ 9 min").
4. "Eventually, a monthly calendar that, when clicking on a day, shows the meals planned/ate that day, like a history." A month view was deferred (D-033, D-034, D-039 item 1); past days aren't on the calendar yet. The data is kept: `planned_meals` with `status` made/skipped, and soft-deleted rows stay out of it.
5. "Eventually, the ability to share meal plans or work on them collaboratively (closer to the end of this project)." Phase 5 (D-033, PLAN.md); the tables are `SyncedRow`s for it (D-005).
6. "Again, the planner should account for food spoilage." **Built in 1c2** (D-048 to D-050, merged): a meal goes only on a day its fresh food still keeps after the shop, food that spoils soon is planned first, leftovers only from a dish that keeps, and meat, fish and bread to freeze are marked with when to thaw. Phase 2 (pantry, with what's actually in the fridge and when it expires) and Phase 3 (real leftovers and their expiry) take it further, as PLAN.md has them.

**Claude's proposal** (confirm the marked questions with the owner, L-046):
- **Item 1 → 1d2, "Shop for recipes", now from both places:** on the recipe page, a **Shopping list** button opens that recipe's own list for the servings shown (by aisle, staples folded, `buildShoppingLines` on its lines: the same rules as the Shopping tab), with **"Add to shopping list"** at the bottom; the Library's selection gets "Shop for these" (D-052 item 2). Added recipes are kept in 1d2's new table (schema v5) with their servings. *Ask (one scene, with D-052's):* "On Wed 16 you open Chili, set 4 servings and tap Add to shopping list: should it join the list of the period you're in (Mon 14 – Sun 27; recommended), or ask which list each time?"
- **Item 2** (*the switch is superseded by D-072: no Cook mode switch, the owner's choice*) **→ first, ask:** "When you have a recipe open on your phone and leave it for a few minutes, does the screen go dark?" If it does, that's a bug (find it on the phone: `wakelock_plus` on One UI, the counting in `ScreenAwake`), fixed in 1c4. Then a **Cook mode switch** on the recipe page (in the app bar or by the servings) that keeps the screen on while on: *ask* whether it should start on (as now; recommended, since the owner cooks from the page) or off, and whether it stays as the owner left it for the next recipe. The step-by-step page now in ⋮ → Cook mode would be renamed "Step by step" so the two don't share a name.
- **Item 3 → 1f, proposed earlier than before:** right after 1d2, ahead of 1c3 and 1h, since the owner cooks every day and asked twice. As D-010 specifies, plus: the timer bar opens the timers screen from any tab, and a recipe's Timer button and step labels start named timers ("Chili: simmer"). The notification service it needs is shared with 1e's prep and thaw reminders: design it for both (CLAUDE.md).
- **Item 4 → a later sub-phase, "Month calendar and history"** (with Phase 3, which records what was cooked and eaten): a month grid on the Plan tab (a switch between the period view and the month), dots on days with meals, a tap opens that day's meals, past days included (made, skipped, planned but not marked).
- **Item 5:** Phase 5 as planned; nothing now.
- **Item 6:** nothing new; tell the owner what 1c2 does (above) and ask whether they saw a meal planned with food that would have gone off. If so, that's a bug or a missing rule in `shelf_life.dart` (ask which recipe and day).

**Proposed order now** (replaces D-052's; ask the owner once): **1c4** (D-052 items 7, 1, 3, 4, 5's time and dish parts; plus a screen-on fix if item 2 is a bug) → **1d2** (shop for recipes, from the recipe page and the Library; schema v5) → **1f** (timers and the cook mode switch) → **1c3** (sides, desserts, drinks) → **1h** (cost and nutrition estimates, their settings, daily targets) → **1e** (prep and thaw reminders) → **1g** (backup) → Phase 2 → Phase 3 with the month calendar and history → … → Phase 5 sharing.
**Why:** the owner's asks, in the order that removes daily friction first (planning, shopping, cooking), with the big data work (nutrition, pantry) after.

## D-054 (2026-12-16) 1c4 starts: the owner's answers; three sessions in parallel; the shopping list's refresh
**The owner's answers** (session 18, AskUserQuestion; the "Include" question had to be asked again as a scene, L-046):
- **The shopping list not matching the plan** (D-052 item 7): "I actually didn't check to see if it updated on its own when the plan changed." No known bug. A widget test now shows the list following a meal added, moved and deleted, and a period given new dates, with no refresh.
- **The screen on the recipe page** (D-053 item 2): not checked yet; "ignore cook mode until I do". The owner told the timers session (1f) "screen should stay on whenever recipe is open, don't worry about the switch": no Cook mode switch; 1f records it.
- **"Must include"** (D-052 item 5): asked as "you're craving Chili for Mon 21 – Sun 27": **Chili on one day** (exactly one dinner it fits, plus its leftovers if any; the rest as usual).
- **Leftovers** (D-039 item 9, open since session 9): "enough for now".
- **After 1c4: 1d2** (shop for recipes), as D-053 proposed.

**Three sessions at once** (the owner's choice, session 18): this one does 1c4 then 1d2 in `b:\Personal\Meal-Plan_Repo`; a "Timer functionality" session does 1f in the worktree `B:\Personal\Meal-Plan_1f` (branch `phase-1f-timers`); a "Proteins/carbs/fats/cost estimation" session does 1h in `B:\Personal\Meal-Plan_1h` (branch `phase-1h-nutrition-cost`). Agreed by message:
- **Doc numbers by block**, since branches can't see each other's entries: 1c4/1d2 D-054–D-069 and L-061–L-069; 1f D-070–D-079 and L-070–L-079; 1h D-080–D-089 and L-080–L-089. Unused numbers are skipped.
- **Schema:** 1c4 and 1f change none. 1d2 and 1h each need one: **the first to reach the phone takes v5**, the other renumbers to v6 before its phone install (snapshot, generated tests, migration test). Nobody installs a schema-changing build on the phone without telling the others.
- **Files:** 1h leaves `plan_settings.dart`, `planner.dart`, `PlanRepository.plannerRecipes`, `plan_settings_screen.dart` and `plan_screen.dart`'s day sections alone until 1c4 is merged (its settings and day totals go on 1c4's screens). 1c4 stays out of the recipe page, the router and `main.dart` (1f's). Whoever merges second resolves conflicts; each session keeps its own "Done in" section and Status row in PROGRESS.md.
- Each asks the others before driving the emulator or the phone.

**The shopping list's refresh** (D-052 item 7, as the owner asked): **pull down on the list**, or **⋮ → Refresh list**. Both re-read the periods, today's date, the meals, ticks and staples, then say "The list matches the plan". It matters for one real case: the app left open past midnight (the date otherwise moves on only when the app is resumed).
**Why:** the owner's answers; a refresh costs little and answers "is this up to date?" at a glance.
**Rejected:** a refresh button in the app bar (Share is there; a pull and a menu item are enough for something the list does by itself).
**Revisit if:** the owner sees the list out of step with the plan (then it's a bug: ask what was changed and which dates the list showed).

## D-055 (2026-12-16) Every day shows Breakfast, Lunch and Dinner, empty ones side by side on one line
**Decision:** Made by Claude building D-052 item 1 (the owner: "can there be breakfast/lunch/dinner slots for each day, even if not filled, so I can move stuff into?"); supersedes D-043's "No drop zones for meals a day doesn't have"; the owner can overrule any.
- **Every day on the Plan tab shows Breakfast, Lunch and Dinner,** in that order, with dishes or not. Snack shows only when it has a dish (it's rarely planned; the day's "+" adds one).
- **An empty meal is a slim outlined box** (40 dp) with its name and "+". **Empty meals next to each other share one line** ("Breakfast +", "Lunch +", then the Dinner card below): a dinner-only plan costs one extra line a day, not two, which matters on two-week periods. A meal with dishes keeps its label above its card, as before.
- **A tap on an empty box asks only for the recipe** (the picker is titled "For Thursday's lunch"); the day and meal are the box's. The day's own "+" stays, for a second dish or a snack.
- **Each empty box is a drop spot** (`_DropSpot(day, slot)` in a `MetaData`, D-044): a dish dropped there moves into that meal; it lights up like a meal group, its outline 3 dp outside the box (8 dp would run into its neighbour). The boxes are always there, so nothing moves when a dish lifts (D-043's worry), and a dish dragged from lunch to dinner can be dragged back (L-060).
- While selecting, the boxes do nothing.
**Why:** the owner's ask; dragging back must undo a drag (L-060). One line for a run of empty meals keeps a 14-day period short enough to scroll.
**Rejected:** one full-width row per empty meal (two extra lines a day for a dinner-only plan; tried first, the days got so tall that the drag tests' dishes fell off screen); showing only the meals the plan uses (a dish couldn't be dragged to lunch in a dinner-only plan, the owner's own case); hiding empty boxes until a dish is lifted (the list would shift under the finger).
**Revisit if:** the owner finds the boxes cluttered on a dinner-only plan (then hide breakfast boxes unless a plan or day uses breakfast), or wants Snack always there.

## D-056 (2026-12-16) Each period in the list of periods has ⋮: Change dates, Delete period
**Decision:** Made by Claude building D-052 item 3 (the owner looked for Delete "from the little dropdown list where you can see all periods", L-060); the owner can overrule any.
- **Every row of the list of periods** (the sheet the period bar's dates open) has a ⋮ with **Change dates** and **Delete period**, for any period: coming, under way or over ("Earlier").
- **The sheet closes first, then the Plan tab acts** (`pickShownPeriod` returns a `PeriodChoice`: `ShowPeriod`, `NewPeriod`, `ChangePeriodDates`, `DeletePeriod`), so the snack with Undo shows (a snack would sit behind the sheet, D-031). Change dates opens the same sheet as the tab's ⋮ (it counts the meals it would delete from that period's own meals, `PeriodRepository.mealDays`); Delete is at once, with Undo (D-022).
- **Deleting a period that isn't shown leaves the tab where it is**; its Undo brings the period back without switching to it. Deleting the one shown falls back as before (D-042), and its Undo shows it again.
- The tab's own ⋮ (for the shown period) stays as it is.
- **Periods that are over stay in the list**, under "Earlier" (the owner was told in session 17): they are the record of what was planned, and their meals feed "not cooked recently".
**Why:** L-060's rule: an item's actions go where the items are listed.
**Rejected:** swipe to delete a row (no other list in the app swipes yet; easy to trigger by accident while scrolling a sheet); hiding periods that are over (history the planner uses).
**Revisit if:** the list of periods gets long (fold "Earlier" or show the last few).

## D-057 (2026-12-16) Plan settings apply to every day; "Set each day on its own"; total, prep and cook limits; Must include
**Decision:** Made by Claude in session 19, building D-052 items 4 and 5 (the time and dish parts) with the owner's answer in D-054 ("Chili on one day"); the design was worked out in session 18 (PROGRESS "Next steps"). The owner can overrule any.
- **The settings screen's options apply to every day** of the plan. New plan-wide options: **Time** (three rows, Total, Prep and Cook, each a menu: Any time, up to 10, 15, 20, 30, 45, 60 or 90 min; "A recipe with no time given always fits") and **Effort** (Any / Easy only / Up to medium effort). `PlanSettings.maxMinutes`, `maxPrepMinutes`, `maxCookMinutes`, `maxEffort`.
- **"Set each day on its own"** (`PlanSettings.perDay`, off by default): only while it's on are day rules applied (`ruleFor` returns a plain rule otherwise) and the Days list shown (right under the switch, no heading of its own). Off, the rules stay saved ("Every day as above; days set on their own are kept for when this is on"), so turning it on brings them back. **Old JSON** (presets, "Last used", saved plans) without `perDay` reads it as on when it has any day rule, so the emulator's "Every Tuesday: lunch from leftovers" keeps working. `onlyOn(weekdays)` turns it on too.
- **A day's limits are the plan's unless the day sets its own,** looser or stricter: in `DayRule`, null = as the plan, `DayRule.anyTime` (0) = no time limit that day, `Effort.hard` = any effort. The day sheet shows the values in effect; picking the plan's own value stores null (a later change to the plan reaches the day); "Any time" under a plan limit stores `anyTime`. `DayRule` also got `maxPrepMinutes` and `maxCookMinutes`. `PlanSettings.limitsOn(day)` / `effortOn(day)` (via `DayRule.limitsWith` / `effortWith`) give what applies; `TimeLimits(total, prep, cook)` with `allows(...)`: a time a recipe doesn't give always fits.
- **Old keys reused:** before D-046, `maxMinutes`/`maxEffort` were maps by weekday; the same keys now hold the plan-wide values, so a map reads as no plan-wide limit (the legacy conversion still turns it into day rules).
- **Prep and cook times:** `PlannerRecipe` and `PlannerVariant` carry `prepMinutes`/`cookMinutes` (a variant's own, else the recipe's, as `wayTotalMinutes` takes them, L-054). `wayToCook(recipe, TimeLimits)` takes the recipe's own way if all three fit, else the first variant whose three fit.
- **Must include** (`includedRecipeIds`, recipe chips with "Recipe…", "Each planned once, on a meal it fits."): before the rest of the plan, each included recipe gets one open meal it fits, picked at random (only when there are includes, so plans without them are unchanged for a seed: checked against `HEAD` on 12 plans), with storage, then without: then the earliest such meal, with its own warning (D-058). It ignores Leave out by name and "don't auto-plan", not left-out tags, cuisines at weight 0, time, effort, meal type, prep ahead (D-051) or the keep-days of a meal feeding later leftovers. Skipped when a kept meal in the period already has it; never on a meal a day asked to be leftovers; the plan's next-day leftovers never take a reserved meal; the normal picks never choose an included recipe. Its leftovers are made as usual. With no meal for it: "Chili didn't fit any meal of this plan (its meal type, a time or effort limit, or what's left out)." Its ingredients count as bought from the start (shared-ingredient weight).
- **Must include and Leave out never hold the same recipe:** adding to one takes it out of the other. Each "Recipe…" chip has a tooltip naming its list ("Must include a recipe", "Leave out a recipe").
- **Must include is for one plan:** the plan's own settings JSON keeps it; presets and "Last used" don't (`forPreset`, which replaced `withoutDates`, drops dates and includes).
- **"Another suggestion"** plans its one meal with `perDay: true` (its date rule must apply whatever the switch says; without it, it planned the day's first meal, e.g. a lunch recipe for a dinner) and with no includes (else the included recipe came straight back).
- **Summaries:** `describeDay` shows the limits in effect ("up to 30 min", "prep up to 10 min", "cook up to 20 min"; "any time" / "any effort" when the day lifts the plan's). `describeSettings` adds the plan-wide limits and effort, and shows the weekday list and "options by day" only while the switch is on.
- **The screen's order:** intro, Meals (its "unless a day below" help only with the switch on), People, Leftovers, Time, Effort, the switch and the Days, Must include, Leave out, Variety, the two switches.
**Why:** the owner's asks (D-052 items 4 and 5; "Chili on one day", D-054). Plan-wide first keeps the usual case to one screen; the switch keeps day rules for those who want them without making everyone open seven sheets.
**Rejected:** chips for the three time limits (three rows of 8 chips each on a 384 dp screen); "plan Chili more often" (the owner chose once); keeping Must include in "Last used" (a craving for one period would follow every later plan); removing day rules when the switch goes off (turning it back on would lose them).
**Revisit if:** the owner wants a recipe twice in a period, wants Must include on a chosen day, or finds the time menus fiddly (then chips for Total only).
**Changed by D-062 (2026-12-17):** the switch became a choice at the top ("All days at once" | "Each day on its own"), the screen shows one or the other, and a day also has its own People, Must include and Leave out. The screen's order above is out of date; D-062 has the new one.

## D-058 (2026-12-16) Fixes from 1c4's emulator check: the dragged dish says where it lands; storage warnings say "may not keep"; Must include whose food can't keep goes on the earliest meal
**Decision:** Made by Claude after the 1c4 emulator check (session 20); the owner can overrule any.
- **The dragged copy says where it would land.** While it's over a day or meal it would move to, its second line (the details: servings, "Made", leftovers) becomes **"Move to tomorrow's lunch"** (primary colour, bold; `mealName`, the snack's own wording, D-040). Over its own meal or nothing, the usual details. The day and meal outlines stay as they are. `_PlanScreenState._landing` (a `ValueNotifier<String?>`, set in `_hoverAt` next to `_hover`): the copy is in the overlay and isn't rebuilt with the list, so it listens to the notifier. **The copy has no lock or ⋮** (`_MealRow(actions: false)`, session 21): they can't be tapped on a copy, and their ~66 dp cut the line to "Move to tomorrow's breakf…" on the emulator; without them the longest wordings ("Move to Wednesday's breakfast", "Move to breakfast on Wed 23 Dec") fit at 384 dp.
- **Storage warnings say "may not keep until then":** "Nothing fits dinner on Sat 26 Dec with food that keeps. Greek salad's cucumber may not keep until then: about 4 days from the shop.", the meal sheet's own wording (`storageHints`). The old "…'s green onions keeps about 3 days" agreed the verb with the number of foods, and one food's name can be plural (L-067).
- **Must include, when no open meal is in time for its fresh food** (all kept, or all too late): it goes on **the earliest open meal it fits** (any way to cook it there at random), not a random one, with its own warning: "Easy pad thai is on the earliest meal it fits, dinner on Mon 21 Dec, but its green onions may not keep until then: about 3 days from the shop." Plans without that case are unchanged for a seed (the random draw is the same one).
**Why:** On the emulator, the copy (about 70 dp tall, nearly screen-wide) covered the 40 dp empty boxes and their outlines whole, so between Breakfast and Lunch side by side nothing showed which would take the dish (L-066). A plan put the pad thai on Fri 25 when Mon 21 was free: four more days for its green onions to go off (L-057 again). "green onions keeps" read wrong.
**Rejected:** moving the copy above the finger (D-044 rejected it: it would no longer look picked up); a smaller copy (D-045 rejected it); see-through copy (looks less like the dish, and a 2 dp outline under it is still faint); a bigger outline round the empty boxes (any outline round a box smaller than the copy is under the copy); for the warning, "keep" / "keeps" by guessing plurals from the name (names like "feta", "green onions", "chives" make that a guessing game).
**Revisit if:** the owner finds the changing line distracting while dragging, or wants to see the target itself (then the copy could hang below the finger by half its height, asking first, since D-044 rejected moving it).

## D-059 (2026-12-17) One session again: 1c4, 1f and 1h part 1 go to the phone in one build; `main` moves by fast-forward after the owner's OK
**The owner** (session 23, 2026-12-17): "i am only gonna run one session for a bit. i want to get things on my phone soon, so finish running your necessary checks (for the different tasks worked on so far, even if between sessions) and get ready to build on my phone". From then on **one session owns 1c4, 1f and 1h**, in `b:\Personal\Meal-Plan_Repo`; D-054's parallel rules (number blocks, file ownership, asking before the emulator) lapse for as long as only one runs. The worktrees `B:\Personal\Meal-Plan_1f` and `B:\Personal\Meal-Plan_1h` stay until the merge, then can be removed (`git worktree remove`).
**Decision:** Made by Claude (the owner leaves process choices to Claude):
- **The integration branch `combined-1c4-1f-1h`**, made from `main` (`126f2b0`) with one `git merge --no-ff` per sub-phase, each with its own merge message as before (D-023): `7dd6edb` 1c4, `e40c5f2` 1f, `b1fe738` 1h part 1 (steps 1 to 5: the estimator, the recipe page, schema v5 with a recipe's own numbers, the Library tiles and the shopping total). The phone gets the APK built from it, and **once the owner says it works, `main` fast-forwards to it** (`git checkout main && git pull --ff-only && git merge --ff-only combined-1c4-1f-1h && git push origin main`). `main` then has the three merges, as if done one by one, and nothing reached `main` before the owner's OK.
- **1h's v5 reaches the phone first, so it keeps v5** (D-054's rule); 1d2 takes **v6**, with the `step(N)` pattern (L-087).
- **1h part 2** (the Plan tab's day totals, targets on the settings screen, the planner aiming for them; D-052 item 5, D-080) waits for its own branch from the new `main`.
- **Fixes the owner asks for after trying it** go on `combined-1c4-1f-1h` (a commit there, the full suite, the emulator, the phone again) before the fast-forward.
**Why:** the owner wants it all on the phone soon, and three phone installs (each with a try and a merge) would take three times as long. Merging each branch on its own keeps `main`'s history one merge per sub-phase. Installing schema v5 once, with everything, means the phone sees one upgrade.
**Rejected:** merging each into `main` before the phone (D-023's rule: merge after the owner's try); installing 1c4, then 1f, then 1h one at a time (three installs and tries, and the schema question each time); squashing the three into one commit (loses each sub-phase's own history and message).
**Revisit if:** the owner runs parallel sessions again (then D-054's rules come back, with new number blocks, decisions from D-090 and lessons from L-100). **Next free numbers while one session runs:** decisions from D-069 (D-060 is the owner's try, D-061 the day blocks, D-062 each day on its own, D-063 the food and health log in the plan, D-064 Phase 2's order, D-065 the pantry, D-066 to D-068 receipts; then skip the used D-070 to D-072 and D-080 to D-086: D-073 to D-079 and D-087 to D-089 are free); lessons from L-099 (L-090 is the emulator's clock, L-091 to L-096 the pantry, L-097 and L-098 receipts).

## D-060 (2026-12-17) The owner's try of the combined build (1c4, 1f, 1h part 1): what works, and notes for later
**The owner** (session 23, right after the install at 17:31, in one message). Each item marked "later" is **not to be fixed yet** (the owner: "dont fix yet, but make a note"); ask the owner before starting any of them.
- **Works:** dragging meals on the Plan tab; Change dates; the shopping list's refresh ("works i think (although it is automatic when plan changes, so)"); the estimated totals; allowing notifications; making timers; nutrition on the recipe page.
- **The screen staying on while a recipe is open** (D-072): not tested yet; the owner will try it later.
- **Pulling down the notification shade silences a ringing timer** (D-070's known gap): "does not bother me". Closed; no change.
- **Later, a bug: a finished timer only vibrated, with no sound.** The phone was set to vibrate. D-070's owner choice was that a timer rings at alarm volume even on vibrate or silent, like the Clock app, so this doesn't do what was decided. The emulator check (session 23) ran with the ringer on normal only, so vibrate mode was never tested. Not diagnosed. Ways in:
  - Put the emulator's ringer on vibrate, start a 1-min timer, and when it rings look at `dumpsys audio` (is a `USAGE_ALARM` player started?) and `dumpsys notification` (the record's sound).
  - On the phone (with Meal Planner in front, L-031), check the alarm volume and repeat the same.
  - Likely cause, unproven: Android or One UI doesn't play a notification's own sound in vibrate mode, even with alarm audio attributes. The fix would then be to play the alarm sound from the app (a full-screen alarm or a service playing on the alarm stream, as clock apps do). That's a design choice for then.
  - **Fixed in D-100 (session 33, 2026-12-20):** a native service plays the alarm sound while the notification shows.
- **Later: costs look too low for produce, and it isn't clear what a cost counts.** The owner tried onion and bell pepper ("too cheap"), and milk ("not sure what the cost was to match — the amount needed, or the amount expected to be bought (gallon, quart, etc)"). What the app uses now (`tool/food_data/foods.py` → `food_table.dart`):
  - **Onion:** ERS 2023 $1.06/lb × CPI 1.0507 ≈ $2.46/kg. A medium onion is 110 g eaten, trim 0.9, so about 122 g bought: **≈ $0.30 an onion**.
  - **Red, yellow and orange bell pepper:** ERS "Red peppers" $1.71/lb × 1.0507 ≈ $3.95/kg. One pepper is 119 g eaten, trim 0.82: **≈ $0.57 a pepper**.
  - **Green pepper:** ERS "Green peppers".
  - **Whole milk:** BLS ≈ $4.15 a gallon. A recipe's cost counts what it uses (1 cup ≈ $0.26, D-080). The shopping total counts whole half gallons (`packageGrams` ≈ 1951 g).
  - Likely causes:
    - ERS's averages are national, from 2023, and over every way the item is sold (bags included). That's below what one loose onion or pepper costs.
    - USDA's "medium" is smaller than store produce.
  - For then:
    - Ask the owner what they pay for an onion, a bell pepper and a gallon of milk, and where (loose or bagged), as a scene (L-046).
    - Consider per-each store prices for produce sold by the piece, and bigger "each" weights.
    - Say on the recipe page and in its sheet that a recipe's cost is what it uses, while the shopping list counts what you buy (for example "1 cup milk · $0.26 of a ≈ $2.10 half gallon").
    - Diff the samples' and saved pages' costs before and after (L-040, L-042).
- **Later: the settings screen** (Plan meals → Adjust; changes D-057's layout once built). **"Set each day on its own" goes at the top.** When it's on, only the per-day planning shows (the Days list). When it's off, only the settings for the whole plan show. Never both at once. Work out with the owner, when building it, which settings stay common to both (People, Leftovers, Must include, Leave out, Variety?), asking as a scene (L-046). **Built in session 25 (D-062).**
**Why:** the owner's words after trying it on the phone.
**Revisit if:** the owner tries the screen-on behaviour and reports back (add it here), or asks for any of the "later" items.

## D-061 (2026-12-17) The Plan tab: each day is a block of its own; bigger day headings
**The owner** (session 24, about the combined build on the phone, asked to change now): "for the meal plan tab, days of the period need to be better/more obviously separated from eachother -- maybe each day gets its own colored section. maybe also each day is a little bigger/darker font?"
**Decision** (the details are Claude's; built in `7195bbc` on `combined-1c4-1f-1h`; the owner can overrule any):
- **Each day is a rounded block** (radius 16) of its own colour, with 10 dp of page between blocks (5 dp above and below each). The list's sides went from 16 to 8 dp and the block pads its cards by 8, so the dish cards stay 352 dp wide, the dragged copy's width (D-044). The heading and meal labels sit 20 dp from the screen's edge, the cards 16.
- **Colours are Material roles**, so they follow the phone's wallpaper colours like the rest of the app (`dayBlockColor` in `plan_screen.dart`): today `primaryContainer`; later days `surfaceContainerHigh` in light mode, `surfaceContainer` in dark; earlier days one step fainter (`surfaceContainer` / `surfaceContainerLow`). Light mode goes a step further because its tones are closer together: `surfaceContainer` alone was hard to see against the page on the emulator, and earlier days' `surfaceContainerLow` nearly invisible.
- **The dishes' cards are lighter than their block** in both modes (`dishCardColor`: `surfaceContainerLowest`, white, in light mode; `surfaceContainerHighest` in dark). The dragged copy uses the same colour; an empty meal's box gets a half-transparent fill of it, so it reads as a slot on any block, today's included.
- **Headings:** `titleMedium` (16 sp, was `titleSmall`, 14 sp), weight 800 (was bold). Today's is `onPrimaryContainer` (was primary, which would be low contrast on its block); later days `onSurface`; earlier days muted as before.
- **Dragging is unchanged in behaviour:** a day's drop outline is now the block's own edge (still 8 dp outside its cards, so it shows beside the dragged copy); a meal group's outline is 5 dp outside its card (was 8), inside the block; the gap between days belongs to the days on each side (the `MetaData` wraps the gap), so no drop falls between days. Checked on the emulator: a dish dragged over tomorrow's heading, its Dinner card and its Lunch box, in light mode.
**Why:** the owner's ask; blocks with a gap separate days at a glance, and one colour for today makes it easy to find after scrolling through the earlier days above it.
**Rejected:** a different colour per day or weekday (wallpaper colours give one accent hue; seven tints would fight the cuisine-coloured placeholder tiles and the selection colour, and would need hand-picked colours that ignore dark mode); lines between days (weaker than blocks); alternating tints (the gaps already separate).
**Revisit if:** the owner wants more colour (per weekday), the blocks look off with the phone's own wallpaper colours, or the proposed plan's screen ("Plan meals" → Generate, `plan_result_screen.dart`, still the old look) should match.

## D-062 (2026-12-17) Plan settings: "All days at once" or "Each day on its own"; each day has its own People, Must include and Leave out
**The owner** (session 25, about Plan meals → Adjust): "next, i want you to change set each day as its own, so either set all at once or individually". Asked as a scene which settings stay common to both ways, they answered: "meals, people, time, effort, must include, leave out, should all be day specific only when that option checked, and the rest still apply to whole week".
**Decision** (the rule is the owner's; the details are Claude's; built in `a43da9d` on `combined-1c4-1f-1h`; the owner can overrule any). This builds D-060's settings-screen note and replaces D-057's switch and the screen's order.
- **The screen:** the intro, then a choice of two (`SegmentedButton<bool>` on `PlanSettings.perDay`): **"All days at once" | "Each day on its own"**. Under it, one or the other, never both:
  - **All days at once:** Meals, People, Time, Effort, Must include, Leave out (the plan's). If any day has its own rule, a note first: 'What you set on each day is kept for when you pick "Each day on its own".'
  - **Each day on its own:** 'Tap a day to set it. Each starts as "All days at once" has it.', then the days. A day's row lists what applies that day, for example "Lunch, dinner · 2 people · up to 30 min · with Chili · no mushrooms".
  - **Then, in both ways, for the whole plan:** Leftovers (with "Each day on its own" its help starts "For every day: …"), Variety, "Favorites come up more often" and "Recipes that need prep ahead".
- **A day's sheet:** Meals, People, Leftovers (the day's own "Lunch/Dinner from leftovers" chips, D-046; kept because they choose that day's meals, while the plan-wide Leftovers rule stays for the whole plan), Time, Effort, Must include ("Each planned once this day."), Leave out (recipes, tags, ingredient words), and "Every Monday". It opens showing the plan's values. A field set back to the plan's value is stored as null ("as the plan"), so a later change to the plan reaches the day.
- **Data** (settings are JSON, so no schema change):
  - `DayRule` gains `people`, `includedRecipeIds` and `leaveOut`, and loses `excludedTagIds`.
  - The new `LeaveOut {recipeIds, tagIds, ingredients}`: null means the plan's. A day's own Leave out **replaces** the plan's whole, so a day can put back something the plan leaves out.
  - `PlanSettings` gains `leaveOut` / `withLeaveOut`, `peopleOn(day)`, `leaveOutOn(day)` and `includesIn(period)`.
  - A date's rule still replaces its weekday's rule whole.
- **Old JSON:** a day's `excludedTagIds` (before this, they were added to the plan's tags) reads as the plan's Leave out plus those tags. Old presets plan the same.
- **Must include:**
  - **All days at once:** the plan's list, each planned once anywhere in the period (D-057).
  - **Each day on its own:** each day's own list, each planned once on that day. If it doesn't fit, the warning is "Chili didn't fit any meal on Tue 22 Dec (its meal type, a time or effort limit, or what's left out)." A kept meal that day with the recipe counts. The plan-wide list is ignored; it only shows with "All days at once".
  - **Weekday rules keep their includes in presets** ("Every Wednesday: chili" is a habit). Date rules and the plan's own list stay with one plan (`forPreset`, as in D-057).
- **People by day:** each meal is cooked for its day's people. Leftovers are servings for the people of the day they're eaten. A dinner that feeds the next day's leftovers is cooked for both days' people (Wed 2 + Thu 1 = 3 servings; checked on the emulator).
- **Leftovers respect the eating day's Leave out** (by name, tag or ingredient word):
  - The plan-wide "next day's lunch or dinner" rule doesn't send leftovers to a day that leaves the recipe out. That day is planned as usual instead.
  - A day that asks for leftovers takes them only from a meal neither day leaves out (`candidates(eatenOn:)`, `LeaveOut.plus`).
- **"Another suggestion"** keeps to the day's own Leave out and people. It plans one meal with the day's rule, Leave out = the day's own plus the recipes already offered.
- **A day's row** (`describeDay`):
  - "2 people" whenever the day's people isn't 1.
  - "with Chili, Tacos".
  - What's left out that day, own or the plan's: "no oven, mushrooms, Stew" (tags, then ingredient words, then recipes). More than 3 are counted instead: "4 left out".
**Why:** the owner's ask and answer. One way at a time keeps the screen short. "Each day on its own" now really is each day's own: everything the owner named as by-day is on the day's sheet, and nothing hidden from the plan-wide list still applies.
**Rejected:**
- A day's Leave out added to the plan's (as the old day tags were): with "Each day on its own" the plan's list isn't shown, so it would apply out of sight.
- Showing the plan's Must include with "Each day on its own" too: that's two places for one craving.
- Leftovers rule or Variety by day: the owner wants those for the whole week.
**Revisit if:** the owner wants a Leave out for every day on top of each day's ("never mushrooms"), wants a recipe included on several days to be planned more than once, or misses the plan-wide settings while setting days.

## D-063 (2026-12-17) A food and health log, a month calendar, weight and meal times: in the plan, not built yet
**The owner** (session 26, "i have another idea i want to add to the plan (but not implement yet)"): "i want a way for people to track eating and health. i dont know a lot about this, so i dont know exactly what should be included, but could be useful. so like, have a calendar view that shows past meals, macros for each meal/day. there will be a graph somewhere that shows weight over time (which would require person to track weight each day. might need a reminder for this...). probably need some sort of way to add things you've eaten besides what was in your plan... i guess calendar view should also show things like when scheduled grocery shopping days are. calendar should also be able to input when you want to start a meal or finish a meal, so it knows when to send you a notification if you want to start/end by that time"
**Decision:** The asks are the owner's. Since they said they don't know what such tracking should include, the rest is Claude's proposal; confirm it with the questions below before building. Nothing is built now. PLAN.md has it in 1e (meal times) and Phase 3b/3c.
- **Four pieces, each placed with what it builds on:**
  1. **A day's planned totals and targets:** 1h part 2, as already planned (D-059).
  2. **Meal times and "start cooking" reminders → 1e.** Prep reminders already need a time for each meal (PLAN.md: "meal time minus the lead time"). Both use 1f's notification service.
  3. **The month calendar and the food log → Phase 3b.** D-053 item 4's "month calendar with history" becomes this, next to Phase 3's "I made this" (now 3a), which records what was cooked.
  4. **Weight, its reminder and the graphs → Phase 3c.**
  Phase 5's "Tracking what you eat, your weight and exercise, with graphs" moves here, except exercise beyond steps. 3b and 3c don't need the pantry (Phase 2), so they can come before it if the owner wants them sooner: ask when Phase 1 is done.
- **Meal times (1e):**
  - A default time for each meal in the settings (say breakfast 8:00, lunch 12:30, dinner 18:30), changeable for one day or one meal on the Plan tab and the calendar.
  - Each meal has **"eat at"** (the app works out the start from the recipe's total time, or its chosen variant's) or **"start at"**. Chili takes 45 min and dinner is at 6:30, so at 5:45: "Start Chili now to eat at 6:30". Leftovers get a reheat reminder only if wanted; eat out and skip get none.
  - The same times place 1e's prep and thaw reminders ("Take the chicken out tonight for tomorrow's dinner").
  - Data: one nullable time on `planned_meals` (null means the meal's default). That is a schema change.
- **The month calendar (3b):** a month grid on the Plan tab, switched with the period view (D-053 item 4). On each day: dots for meals, 🛒 on shopping days (each period's first day, D-040), and the day's calories against its target once there's a log. Tap a day to see its meals, planned and eaten, past days included, each with calories, protein, fat and carbs, plus the day's totals, its cost and that day's weight.
- **The food log (3b):**
  - **The plan is the log:** a planned meal counts as eaten unless you say otherwise ("Skipped", "Ate half", "Ate 2 servings"), so a day that went as planned takes no taps at all. This is a proposal; ask (question 1).
  - **Food off the plan:** "+ Add food" on any day and meal. It searches one list: recent entries first, then your recipes, then 1h's food table (an apple, 2 slices of bread, a cup of milk), in everyday amounts. **Quick entry** for restaurant or dining-hall food: a name and calories, with protein, fat and carbs optional. It joins the recents, so the next "Chipotle bowl" is one tap. **"Same as yesterday"** copies a meal.
  - **Later, if the owner wants them:** a packaged food's barcode, looked up in Open Food Facts (a free online database; the app identifies itself honestly, D-025), and a nutrition label read with Phase 2's OCR.
  - An entry keeps its numbers as they were when eaten, so editing a recipe later doesn't change past days.
- **Weight (3c):**
  - **A daily reminder at a time you choose** (say 7:30 am), with a box **in the notification itself** to type the number, so the app doesn't have to open. `flutter_local_notifications` 22.3.3 (already in the app) has `AndroidNotificationActionInput` for this.
  - Pounds or kilograms, chosen once. Stored as grams (D-020's permanent-unit idea).
  - **Shown as a trend:** weight goes up and down by 1–2 kg (2–4 lb) from day to day with water and salt. The graph shows the day's dots plus a smoothed line through them, and a line such as "−0.4 lb a week over the last 4 weeks". This keeps a normal jump from looking like a gain.
  - Missing a day is fine: no streaks, no nagging.
  - **Optional:** weight and steps from Samsung Health through Android's Health Connect (on the phone, no internet), if the owner has a smart scale or a watch.
- **Graphs (3c):** weight over time (a month, 3 months, a year, all); calories a day against the target (bars, a week at a time); protein a day; maybe what food cost each week (1h's estimates; receipts from Phase 2). Where they live is a question: a screen in More, or a tab (Pantry is a placeholder until Phase 2).
- **Targets:** typed in (1h part 2), or worked out from height, age, weight and activity with the usual formula (Mifflin–St Jeor), labelled as estimates. Much later, possibly from the log itself: what was eaten against how the weight trend moved gives the calories that really keep weight steady.
- **Principles:**
  - Everything stays on the phone (D-002) and goes into the backup (1g).
  - When sharing comes (Phase 5), food logs and weights are never shared. They are each person's own rows, always private (D-005).
  - Every number is an estimate and says so.
  - Nothing scolds: no red "over" warnings.
  - Each part can be turned off. Some people would rather not see calories or weight.
- **Data (a sketch; settle it when building):**
  - `food_log` (`SyncedRow`): day, meal, what it was (a planned meal, a recipe, a food or a typed name), the amount, and calories, protein, fat, carbs and cost as eaten.
  - `weight_log` (`SyncedRow`): when, grams, and where it came from (typed or Health Connect).
  - Meal times: the defaults in the settings, plus the time on `planned_meals` above.
  - An optional profile for targets: height, birth year, sex, activity.
  - Each step takes the next schema version after 1d2's v6.
**Questions for the owner when it's built** (as scenes, L-046; give them the dates of that week):
1. "Say Chili was your dinner on Tue 12 Jan and you ate it. Should Meal Planner count it as eaten by itself, or only when you tap 'Ate it'?" (Recommended: by itself, with a quick "Skipped" or "Ate half".)
2. "On Tue 12 Jan you want dinner at 6:30 and Chili takes 45 min. Do you set 'eat at 6:30' and get 'start now' at 5:45, or set 'start at 5:45' yourself?" Also: when they said "finish a meal", did they mean the food being ready by a time, or being done eating by a time (for example before a class)?
3. "What do you eat that isn't from your plan: snacks, the dining hall, restaurants, packaged food?" The answer decides whether barcodes matter.
4. Pounds or kilos; what time for the weigh-in reminder; anything else to track (waist, body fat, water, steps, workouts)?
5. A goal (lose, keep or gain weight) with targets worked out by the app, or targets typed in?
6. Where the graphs go: a screen in More, or a tab of their own?
**Why:** the owner's idea. Splitting it lets each piece come with what it builds on: meal times with the reminders that already need them, the log with "I made this", the graphs once there's data to draw. Counting the plan as eaten keeps logging close to no effort (CLAUDE.md: laziness must never get in the way). A trend line keeps normal day-to-day swings from looking like real changes.
**Rejected:**
- A separate diary that ignores the plan: it would mean typing every meal twice.
- A full nutrient tracker with vitamins and minerals: the food table has macros only, and the owner asked for macros.
- An online food database as the main search: the app works offline (D-002).
**Revisit if:** the owner answers the questions above, wants it sooner than Phase 3, or wants to share any of it with someone.

## D-064 (2026-12-17) Phase 2 next: the pantry first (2a), then receipt scanning (2b); the owner's answers
**The owner** (session 27): asked how quickly receipt scanning could be built, noting "some things other than food might be purchased and would have to be ignored". Told: a first version (prices only) is about 2–3 sessions, the pantry about as much again, and how non-food is handled (below). They have no receipts yet: "i dont usually shop anywhere. i guess kroger and public [Publix] is slightly most frequent, but literally anywhere. i dont have any receipts right now, but ill try to start collecting some... lets start in the meantime. what makes most sesnse for you? A first? B first? or both concurrently??"
**Decision** (Claude's, as the owner asked):
- **2a. The pantry first** (branch `phase-2a-pantry`, from `combined-1c4-1f-1h` at `4a6abad`, which `main` will fast-forward to). It needs no receipts, so it's built and tried while the owner collects them. **2b. Receipt scanning** next, calibrated on the owner's real receipts (Kroger, Publix, any other store), saving into the pantry and into price history. **2c. Recipes from photos** (the same scanner and OCR, D-026) after that.
- **One session, one after the other**, not both at once: the receipt review saves into the pantry's tables, both change the schema, and parallel sessions cost the owner coordination (D-054).
- Phase 2 goes ahead of D-053's remaining order (1d2 → 1c3 → 1e → 1g), which comes after, unless the owner says otherwise. D-063's 3b/3c are unchanged.
- **Non-food on receipts (2b), as told to the owner:**
  1. Lines that aren't purchases (subtotal, tax, total, card, change, bag fees, coupons, deposits, points) are dropped by rules.
  2. Items are checked against 1h's food table and a list of non-food words (paper towels, detergent, shampoo, batteries, trash bags, pet food…). Food is kept; non-food goes into a folded "Ignored" group, one tap to bring one back.
  3. Lines it can't read come first, as "What's this?". Save always works: unanswered lines are skipped. Every answer, "not food" included, is remembered per store (`receipt_aliases`, D-004).
**The owner's answers for the pantry** (AskUserQuestion in session 27, asked as scenes):
- **Ticking the shopping list doesn't add to the pantry:** "No, I'll add them myself." The pantry holds what the owner adds (and, from 2b, what receipts add).
- **Food comes off the pantry when a meal is marked Made:** "only when i mark made but add an option in settings or something for automatically." So marking Made subtracts the recipe's ingredients, and a setting counts meals as made once their day has passed.
- **The shopping list:** what the pantry has moves to "You probably have" (the staples' section, D-036). The owner asked "are you planning on accounting for the possibility the milk could expire?" Yes: an item counts only if it will still be good on the day a meal needs it (D-065).
- **Locking the combined build in as `main`:** the owner asked "why do you ask? if i say lock in, is there no changing after that???". Told: nothing is frozen. It only makes that version the base that new work starts from, and the rule is to move it only with their OK. Not answered yet. The pantry branch starts from the combined branch either way, so nothing waits on the answer.
**Why:** the pantry is useful on its own and needs nothing the owner doesn't have yet. A scanner without real receipts would be calibrated on guesses (L-040, L-042: read real data).
**Revisit if:** the owner wants scanning sooner (prices only, before the pantry is done), or would rather have 1d2, 1e or the food log first.

## D-065 (2026-12-17) The pantry (2a): what's stored, how it's shown, how food comes off, how the shopping list uses it
**Decision** (the rules are the owner's, D-064; the details are Claude's; the owner can overrule any):
- **Data (schema v6):**
  - `pantry_items` (`SyncedRow`; rows are `PantryItemRow`, L-039): `name` as typed ("chicken thighs"), `itemKey` (its shopping key, as for a hand-added shopping item, `keyOfTyped`), `quantity`/`unit` as added (null: "some"), `left` (the share still there, 1 down to 0), `place` (fridge, freezer, cupboard), `addedOn` (a `Day`), `expiresOn` (a `Day`; null: keeps), `goneAt` and `goneReason` (used / thrown out). Gone items stay as a record (for Undo, and later for what gets wasted); `deletedAt` is for mistakes.
  - `pantry_uses` (`SyncedRow`): what marking a meal Made took: `mealId`, `itemId`, `taken` (a share of the item) and `finished` (it used the item up). Un-marking puts back exactly that.
  - `app_settings` (`key`, `value`; not `SyncedRow`, because settings belong to this phone). The first setting is `auto_made_since`: the day "Count meals as made" was turned on, or none when it's off.
  - No locations ("Home" and others, PLAN.md): one home for now.
- **Adding** (the Pantry tab's "+", in `HomeShell`, L-018): a sheet with one line to type ("2 lb chicken thighs", "milk", "12 eggs"), read by the ingredient parser. Enter adds it and clears the line, so several go in quickly, and the sheet lists what was just added. **Chips with the shopping list's items** (the period under way, else the next) add one with its amount in one tap. That isn't automatic (the owner's answer), but it saves typing.
- **Where it goes, and how long it keeps:**
  - The place comes from the aisle: Meat & fish and Dairy & eggs go in the fridge. Frozen, or "frozen" in the name, goes in the freezer. Produce goes in the fridge when the storage table gives it a shelf life, else in the cupboard (onions, potatoes, tomatoes, bananas). Everything else goes in the cupboard.
  - The date is `addedOn` plus the storage table's days (D-048, the lower end), in the fridge or the cupboard. There's no date in the freezer, or for food that keeps.
  - Moving an item into the freezer clears its date. Moving it out gives it a fresh date from that day. The owner can set any date, or none.
- **The Pantry tab:** "Use soon" first (past its date, or 2 days or fewer left, by date), then Fridge, Freezer and Cupboard (each by date, then name).
  - A row has the name, what's left ("2 lb", "about ½ of 1 gal", "some") and how long it keeps ("Keeps until about Fri 25", "Use by tomorrow", "Past its date: Wed 16", "Frozen since Sat 19").
  - **Swipe right: used up. Swipe left: thrown out.** Both happen at once, with Undo (D-022).
  - **Tap** opens a sheet: how much is left (a slider in quarters, with the amount when it's known), the place (chips), the date (a picker, or "No date"), and Used up, Thrown out and Delete ("added by mistake").
  - No search for now (a few dozen items). **Superseded by D-089** (chips, a search, one row for the same food).
- **Marking a meal Made** (`PlanRepository.setStatus`) takes its recipe's ingredients off the pantry: the lines scaled to the meal's servings, optional lines left out, cooked meals only (as the shopping list counts them).
  - For each line: the items with the same shopping key, or the same food in 1h's table, oldest date first.
  - Amounts convert within weight or within volume, by count when the units are the same, and otherwise through 1h's grams (`measure`) when both sides match a food.
  - When they can't be compared, or the item has no amount, nothing is taken: it stays until the owner swipes it away.
  - An item with under 2% left counts as used up.
  - Un-marking Made puts back what was taken.
- **"Count meals as made"** (the owner's setting) is a switch on the More tab: "Count meals as made when their day is over: from today on, a planned meal counts as made the day after, unless you mark it Skipped, and its food comes off the pantry."
  - Turning it on stores today's date.
  - When the app starts or comes back, it marks as Made the meals from that day up to yesterday that are still Planned (any mode but skip), through the same `setStatus`. That also counts as cooking the recipe (D-032).
  - Meals from before the switch was turned on are never touched.
- **The shopping list:** a planned item (not a hand-added one, not a staple) moves to **"You probably have"** when the pantry covers it on the day it's needed.
  - What counts: the items with its key or food that will still be good on the first day a meal needs it (no date, or a date that day or later), minus what the meals planned before the period's shopping day will use first (for a period that hasn't started yet).
  - These must add up to at least what the list needs. An item with no amount covers whatever is needed, and a line with no amount ("salt") is covered by any item.
  - The row says where it is: "In the fridge · 1 gal".
  - A partly covered item stays on the list, with "You have 1 cup".
  - **Its sheet gets "I'm out of it"**, which marks those pantry items used up (with Undo), so the item comes straight back onto the list.
- **Not yet:** the planner preferring what's about to expire (PLAN.md), prices (2b), a summary of what was thrown out.
**Why:**
- The owner's answers (D-064).
- Swipes and a slider, so removing things takes no effort (CLAUDE.md).
- Amounts go through tables the app already has (units, 1h's grams).
- A conservative date, so nothing spoiled is counted on.
**Rejected:**
- Adding ticked shopping items automatically (the owner said no).
- A quantity overwritten as it's used: `left` keeps the size as added, for "about ½ of 1 gal".
- Locations.
- Sweeping past meals when the switch is turned on (months of history would hit the pantry at once).
**Revisit if:**
- The owner finds adding items too slow (then the receipt scan, or "Add ticked items" on the list).
- The owner wants the planner to use up what's about to expire.
- The cupboard dates for bread look wrong (the storage table's 14 days is for the fridge).

**Amended while building the screens (session 28, Claude's choices):**
- **How much is left is chips, not a slider:** All, ¾, ½, ¼, A little (1, 0.75, 0.5, 0.25, 0.1). One tap, and the sheet closes with a snack and Undo, like every other choice there (D-031). Undo of any sheet choice puts back the amount, the place and the date together (`PantryRepository.revert`).
- **The "+" sheet's chips come from the list the Shopping tab shows** (`shownTripProvider`), not "the period under way, else the next": that's the list just shopped from, also when shopping early for the next period. Only items still to buy, ticked ones first (with a ✓). A chip whose list row says "Freeze it" adds the item to the freezer. A tapped chip goes at once. The keyboard comes up by itself only when there are no chips. One line at a time: commas aren't split, since "boneless, skinless chicken thighs" is one item.
- **A covered row** on the shopping list shows only where it is ("In the cupboard · 2"), not its recipes (the sheet has them), and no "Freeze it" (it's at home already). **"I'm out of it"** shows for a part too; there it only takes the items off the pantry.
- **The sweep** ("Count meals as made") runs when the app starts and each time it comes back. Turning the switch on doesn't sweep: it counts from today, so there's nothing to do yet.
- **Swipes:** a green "Used up" (fixed `#2E7D32`, the theme has no green) and the theme's red "Thrown out", each with an icon and the word.
- **Places and dates, after a dump of every ingredient of the 25 samples and the 27 saved pages added as if typed** (246 shopping keys; L-040):
  - Fresh herbs, leafy cooking greens, sprouts and pea pods (parsley, cilantro, basil, thyme, kale, choy, bean sprouts, snow peas, coleslaw mix…) went in the cupboard: the storage table has no days for them, and produce without days was taken for onions and potatoes. Now they go in the **fridge, still with no date** (no source gave a number, D-048; the owner can set one). The rule is the pantry's own (`_fridgeProduce` in `pantry.dart`), so the planner and the shopping list's notes are unchanged.
  - Bananas (and plantains) went in the fridge, though D-065 meant them to stay out: the table gives them 3 days. Now the **cupboard**, keeping the 3 days.
  - **Bread, buns and pita in the cupboard keep 3 days**, not the table's 14 (that's UNL's fridge figure): NDSU's cupboard chart says about 3 days, Clemson HGIC 3–7 (the lower end, as D-048). In the fridge they keep 14. This settles the "Revisit if" on bread above.
  - Read and left alone: meat and fish 1 day, milk 7, eggs 21, cheese and butter with no date, onions, garlic, potatoes, tomatoes, lemons and limes in the cupboard with no date, canned and dry goods with none. Shopping-key gaps seen on the way (not the pantry's): "celery seed" and "egg noodles" read as fresh celery and eggs, a British "red pepper" as a spice, "choy sum" and "coleslaw mix" fall in Other.
  - The pantry's cover on a real week (7 sample dinners, a pantry of milk, a dozen eggs, chicken thighs, frozen chicken breasts, rice, onions, garlic) read right: the milk past its date by the Saturday isn't counted, 12 eggs cover the 12 needed, the frozen breasts cover Monday's, the thighs bought on Tue 15 are gone by Wed 23.
- **After the emulator check (session 28):**
  - **A chip carries its amount only when that's how food is sold** (`boughtAmount` in `pantry_use.dart`): a weight, a plain number, or a pack (can, bunch, bulb, head, jar, bag, box, bottle, stick, fillet, package). Otherwise the chip is the name alone and adds "some": a recipe's spoons and cups ("Ginger · ⅔ tbsp" was a root, "Rice · 3 cups" a bag), its pinches, cloves, slices, sprigs, handfuls, pieces, stalks and sheets ("Bread · 1 slice" was a loaf), and lines with several amounts. "Some" covers whatever the meals need, which is right for something just bought.
  - **Dates in another month say the month** ("Keeps until about Thu 7 Jan"), and the year when more than half a year away ("Frozen since Tue 20 Jan 2026"); this month's stay short ("Tue 22"). Seen on the emulator: eggs added on 17 Dec said "Thu 7".
  - **A shopping row the pantry has some of gives what the meals not made yet need**, so it compares with "You have…": the period's 8 eggs, 1⅓ of them in a fried rice already made, showed "8" next to "In the fridge · 6" under You probably have. Now it shows 6. Rows the pantry doesn't touch keep the period's total, as before. The item sheet keeps the total ("8 in all") and marks a made meal's line "· made".
  - The "How much is left" snack says "Eggs: 6 left" (it said "Eggs: 6").
  - **The "+" chips stay put** (supersedes "a tapped chip goes at once" and the ✓ for ticked ones above): they're taken once when the sheet opens; a tapped chip stays where it is, selected (a `FilterChip`), and a second tap takes its item back out. "Just added" lists only typed lines. On the emulator, adding Eggs put "Just added" above the chips and pushed them all down a row, so the next tap, aimed at Ginger, hit nothing; unloading shopping with quick taps would add the wrong thing. Ticked ones still come first, said in words ("Tap what you bought: what you ticked comes first"), since a ✓ now means "added". Each chip has an icon in the same spot, "+" before and ✓ after, so it keeps its width: Material's own checkmark widened a chip when it came, which wrapped the next one to another row (seen on the emulator).

## D-066 (2026-12-17) Receipts (2b): ML Kit's scanner and text recognition, rows rebuilt from where the text is, rules for what each row is
**The owner** (session 29): "start working on receipt scanning". They have no receipts collected yet (D-064), so the rules were written from what US receipts usually print, to be calibrated on theirs. Every choice here is Claude's (D-064: the owner left the how to Claude).
**Decision** (session 29 built it as `95ecd5e`; session 29 ran out of usage before writing this entry, so session 30 wrote it from the code):
- **Packages:** `google_mlkit_document_scanner` 0.5.0 and `google_mlkit_text_recognition` 0.16.0 (they resolve with Flutter 3.38.7, AGP 8 and Kotlin 2.2.20).
  - **The document scanner** is Google Play services' own screen: it finds the receipt's edges, crops and straightens it, and allows photos from the gallery. Up to 5 photos per receipt, top to bottom, for a long one. The app needs **no camera permission** (the manifest gains only ML Kit's `ACCESS_NETWORK_STATE`).
  - **Text recognition** runs on the phone, Latin script, with its model inside the APK: **64.5 MB → 94.8 MB**. R8 needs `-dontwarn` lines for the optional Chinese, Devanagari, Japanese and Korean recognizers (`android/app/proguard-rules.pro`, L-097).
  - `lib/services/receipt_scanner.dart` (`ReceiptScanner`: `scan`, `read`, `discard`; `MlKitReceiptScanner`) is the only code that touches ML Kit, so tests put a fake in `receiptScannerProvider`.
- **Photos are deleted once read**; only the text is kept, as plain data (`OcrPage`/`OcrLine`: each line's text, its box and its slope, as JSON), so the rules can read a receipt again once they get better, and be calibrated on real ones.
- **Rows** (`receipt_rows.dart`): the recognizer groups text by how it looks, so on a receipt the names and the prices come back as two columns. A row is rebuilt from the lines' places: straightened by the lines' usual slope (a crooked photo), a line joins a row whose middle is within half a line's height and has nothing already where it is across the page. Where a second photo starts with rows the first ended with (2 or more in a run), they're kept once.
- **The rules** (`RuleReceiptParser`, behind the `ReceiptParser` interface, D-004):
  - Items end at the first subtotal, total or payment row. Those are matched on the **whole** description ("TOTAL CEREAL" and "CHANGE MAKER CANDY" are items, L-029).
  - A price ends a row: "3.49 B", "$3.49", "1.00-", "-1.00", "3,49". A weight row ("2.31 lb @ 0.59 /lb") or a count row ("2 @ 1.25", "3 @ 2/5.00") belongs to the item above or below whose price its arithmetic gives (within 2¢), else the one above. A name on its own row followed by a weight row with the price is one item ("BANANAS" / "2.31 lb @ 0.59 /lb 1.36").
  - Savings (a negative amount, or savings words: "SC KROGER SAVINGS 1.00-") come off the item above. "You Saved 2.00" under a price already paid is information only.
  - **D-064's layer 1:** tax, deposits, CRV, fuel points, round-ups, donations, cash back and bag fees are dropped ("BAGELS" and "BAG SALAD" are items).
  - The total is the largest total-like amount after the items ("Grand Total" over "Order Total"); the subtotal likewise.
  - The store: the first of 29 US chains named on a row that isn't an item ("TARGET" could be a product). The day: the first US-order date that exists, isn't after today and is within a year; else the day scanned.
- **What each line is** (`receipt_match.dart`, `guessItem`), in order:
  1. The owner's answer for the same text on an earlier receipt: this store's first, then any store's (D-004).
  2. **D-064's layer 2:** words that aren't food (paper towels, detergent, cat food, batteries…; about 85) → **Not food**. Words food uses too are left out (cups, plant, sponge, vitamin, bulbs: L-029).
  3. A name on the shopping list all of whose words are in the line (the longest): the owner's own name for it.
  4. 1h's food table; else a shopping key whose aisle isn't "Other" → **Food**.
  5. Else **What's this?**, with the app's best reading as a start.
  - Before matching, about 150 receipt abbreviations are spelled out ("GRND BF" → ground beef, "CHKN BRST BNLS"), store brands ("KRO", "Great Value", "Simple Truth") and selling words ("organic", "premium") dropped, and sizes read as amounts ("GAL" → 1 gallon, "12CT" → 12, "1/2 GAL", "DZ" → 12, "16 OZ").
  - How much was bought: the weight printed, else the size in the name (times the count), else the count, else 1 for a food bought by the piece (1h's `buyEach`), else nothing ("some").
**Why:**
- D-004: on-device and free, with an interface a model or an AI can take over later.
- The document scanner does the cropping, straightening and gallery import, with no camera permission and no camera code to maintain.
- Keeping the text, not the photos, is small and private, and lets the rules be improved on what was really read.
**Rejected:**
- The `camera` or `image_picker` plugin plus our own cropping: more code, and a camera permission.
- Keeping the photos: space, and receipts carry card digits and addresses.
- A cloud OCR or AI now (D-004: later, with the owner's own key, if the rules aren't good enough).
**Revisit if:** the owner's real receipts read badly (calibrate on the kept text, D-068); the APK's size matters (the unbundled model downloads through Play services instead, at the cost of a first-use download).

## D-067 (2026-12-17) Receipts (2b): the review screen, and what saving does (schema v7)
**Decision** (Claude's; sessions 29 and 30):
- **Where it starts:** the Pantry tab's "+" → **"Scan a receipt"**, at the top of the sheet. The sheet closes and the scanner opens; backing out of the scanner does nothing.
- **The review** (`/receipt`, `ReceiptScreen`): "Reading the receipt…", then:
  - **Store** (tap: the known stores as chips, or type another) and **Day shopped** (a date picker, up to a year back).
  - A summary: "5 lines · $21.33 · total $21.99". When the lines come to more than $1 **and** 5% less than the subtotal, a red line says "Some lines may not have been read: the subtotal is …, the lines come to …". Bag fees and deposits are left out on purpose, so a little is always missing.
  - **"What's this? (n)"** first, then **"Food (n)"** ("Goes into the pantry"), then **"Not food (n)"** folded ("Left out of the pantry"). D-064 called that group "Ignored"; "Not food" says why.
  - A food row: "Whole milk · 1 gallon" over what was printed, and the price. A weight from the store's scale shows as printed ("2.31 lb", not the kitchen's "2⅓ lb", so opening the line keeps it).
- **A line's sheet:** the printed text, the price (and any savings), a field "What is it?" with the amount and the name in it, **selected** (typing replaces it, a tap edits it), the shopping list's names as chips (one tap), and **Not food**, **Skip**, and **It's food** (**Done** on a food line). What's typed is read like the pantry's "+" ("8 oz mozzarella", `typedItem`).
- **Saving:** "Add 4 items to the pantry" (or "Save receipt" with no food) at the foot. Food lines go into the pantry, **dated the day shopped**, their place and date by D-065's rules. A snack with **Undo** takes back the receipt, its lines, the pantry items and the answers.
- **Leaving:** Back or ✕ leaves at once, unless the owner changed something; then "Leave without saving?" (Keep reviewing, Leave), as the recipe editor does.
- **When it goes wrong:** a photo with no prices → "No prices found on this receipt.", tips (flat, good light, the whole width; a long one in several photos) and **Scan again**. A scanner that can't start → a snack with the error (L-031).
- **Schema v7** (`tables.dart`, `database.dart` step 7; every table `SyncedRow`):
  - `receipts` (rows `ReceiptScanRow`, since the domain has a `ReceiptRow`, L-039): `store` (null: not known), `shoppedOn` (a `Day`), `totalCents`, `ocr` (the `OcrPage`s as JSON).
  - `receipt_lines` (`ReceiptLineRow`): `receiptId`, `position`, `printed`, `cents` (savings taken off), `savedCents`, `kind` (food, notFood, unknown), and for food `name`, `itemKey`, `quantity`, `unit`, `pantryItemId`. Index on `item_key`: **the price history**.
  - `receipt_aliases` (`ReceiptAliasRow`): `store` ('' when not known), `printedKey` (`receiptTextKey`: lower case, letters and digits), `name` (null: not food). Index on both.
- **Answers remembered:** food and not food, per store; a changed answer replaces the old one. Skipped and unanswered lines aren't remembered. Every line is kept with its price either way.
- `PantryRepository.addItem(addedOn:)` (a receipt's day), and `typedItem` taken out of `add` for the review's sheet.
**Not yet:** 1h's cost estimates using the price history; a list of past receipts; scanning from the Shopping tab; ticking the shopping list from a receipt.
**Why:** D-004 (always a review before saving), D-064's three layers, and the pantry's own rules for places and dates. What can't be read comes first, so the owner's few taps go where they're needed; save always works.
**Rejected:** saving without a review (D-004); a confirm before saving (Undo instead, D-022); a sheet that closes the review for each answer (the review stays, and each answer moves its line to its group at once).
**Revisit if:** the owner finds the review slow (then fewer questions: e.g. unknown lines skipped without showing, or a cloud parser, D-004), or wants the receipts' history.

## D-068 (2026-12-18) Receipts (2b): the text of every scan is kept in a file on the phone, so the rules can be calibrated on the owner's receipts
**Decision** (Claude's, session 30; a process choice, D-064 left calibration to Claude; tell the owner in plain words when it reaches the phone):
- Each time a receipt has been read, before the review shows, `ReceiptTextLog.keep` writes what text recognition read (the `OcrPage`s as JSON, the same as `receipts.ocr`) to `receipts/<yyyyMMdd-HHmmss>.json` in the app's own folder on the phone's storage (`getExternalStorageDirectory()`: `/sdcard/Android/data/com.personal.meal_planner/files/`). **Saved or not**: the receipts that read badly, which the owner may back out of, are the ones the rules most need.
- Only text and where it was on the photo; never the photo. Nothing leaves the phone: Claude copies the files over USB with `adb pull`, with the owner's OK each time (L-031), into `B:\Personal\MealPlanner_Receipts\`, outside the repo. Tests made from them leave out the lines that are personal (card digits, member numbers, addresses, cashier names).
- A failure to write is printed and ignored: the review never waits on it.
- `lib/services/receipt_text_log.dart` (`ReceiptTextLog`, `FileReceiptTextLog`); `receiptTextLogProvider` (tests record instead).
**Why:** D-064 and D-066: the rules were written from what receipts usually print, and must be calibrated on the owner's real ones (L-040, L-042). The database keeps the text of saved receipts only, and a release build's database can't be read from the PC (not debuggable, so no `run-as`). Asking the owner to photograph receipts separately and send them is more work for them than scanning them in the app.
**Rejected:** keeping the photos (receipts carry personal details, and text is enough to re-run the rules); a "Send what was read" button (the owner would have to send each one); reading the database over USB (impossible on a release build).
**Revisit if:** the rules read the owner's stores well (then stop writing the files, or only for a store not seen before), or the owner would rather it didn't keep them.

## D-070 (2026-12-16) Timers (1f): kept in a file; one notification each, a quiet countdown that turns into an alarm; the owner's choices
**Decision:** Built in session 18 by the timers session, in the worktree `B:\Personal\Meal-Plan_1f` (branch `phase-1f-timers`), while two other sessions did 1c4 and 1h at the same time (the owner's choice). That setup is recorded in D-054 on `phase-1c4-plan-tweaks`, not visible on this branch. In short: doc numbers go by block (1c4/1d2 D-054–D-069 and L-061–L-069; **1f D-070–D-079 and L-070–L-079**; 1h D-080–D-089 and L-080–L-089); 1f has no schema change, and 1d2 and 1h each take the next free version when they reach the phone; nobody installs a schema-changing build on the phone without telling the others; whoever merges second resolves the conflicts. D-010's spec, with these choices:
- **The owner's answers** (session 18): a finished timer **rings anyway**, at alarm volume, also when the phone is on vibrate or silent, like the Clock app; it **rings until Stop** (or +1 min). **On the owner's phone set to vibrate it only vibrated (D-060, 2026-12-17): a bug, to fix later when the owner says.** **Fixed by D-100 (2026-12-20): the app plays the ring itself; the notification is silent, on channel `timer_done`.** The shade silencing it is fine with the owner (D-060).
- **Storage: `timers.json` in the documents folder, not the database** (`lib/data/timers/timer_repository.dart`): `{version: 1, counter, timers: [...]}`. Timers last minutes and belong to this phone (nothing to sync, D-005). A notification's button changes them from the plugin's own Flutter engine, which can't share the app's database connection. With no schema change there's no clash with 1d2 or 1h. Every change reads the file, changes it and writes it back synchronously (`TimerRepository._edit`; the write goes to `timers.json.tmp`, then a rename), then queues a sync of the notifications (one at a time; each sync reads the file when it runs). Ids come from the stored counter (`timerIdFor`: `0x01000001` to `0x01FFFFFF`, a range kept for timers; `id*16+15` stays inside a Java int, the Reminders app's L-032).
- **A timer** (`CookTimer`, `lib/domain/timers/cook_timer.dart`) stores its end time while it runs (`endsAt`), or its time left while paused (`leftMs`), plus `addedMs` from +1 min for the progress bar. +1 min on a ringing timer gives one minute from now. Reset makes it paused at its full length.
- **One notification per timer**, with the timer's id and the tag `timer` (`lib/services/local_timer_alerts.dart`):
  - while it runs, a quiet **countdown** (channel `timer_countdown`, low importance, no sound). Android's chronometer counts down to `endsAt` by itself, so nothing has to update it. Buttons: +1 min, Cancel.
  - at its end, an **alarm** scheduled with the same id and tag takes its place: channel `timer_alarm`, max importance, the phone's alarm sound (`content://settings/system/alarm_alert`) with alarm audio usage, `FLAG_INSISTENT` (repeats), ongoing, not auto-cancelled, category alarm. Buttons: Stop, +1 min. A tap on either notification opens the Timers screen.
  - It's scheduled with `AndroidScheduleMode.alarmClock` (exact, even in Doze). `USE_EXACT_ALARM` is granted without asking for a sideloaded app, so D-010's "ask once for Alarms & reminders" isn't needed.
  - A paused timer has no notification.
  - The payload `timer:<id>:<endsAt in ms>` lets a sync skip a timer that already has its countdown showing and its alarm set for the same end.
- **The buttons** run in the plugin's own engine (`onTimerButton` in `lib/services/timer_buttons.dart`, one tap at a time). They change the file through the same `TimerRepository`, sync, then send `reload` to the app's `IsolateNameServer` port `meal_planner/timers` if the app is running (`main.dart` registers it). The countdown's +1 min leaves its notification up, so it doesn't flicker; the other buttons close theirs, which stops the ringing at once.
- **Tidying on start and on resume** (`Timers.refresh` → `TimerRepository.tidy`): a timer that ended more than 10 s ago and whose notification isn't showing any more (stopped, swiped away) is removed. With notifications off, nothing is removed, since that can't be known.
- **Permission:** Android's "Allow notifications?" is asked when the first timer of a run of the app starts; the timer starts first. If it's refused: a snack, "Notifications are off, so timers can't ring", with Turn on (the plugin's `openAppNotificationSettings`), and a banner on the Timers screen.
- **Only the notification service shows or schedules notifications** (CLAUDE.md): the `TimerAlerts` interface (`lib/services/timer_alerts.dart`); `LocalTimerAlerts` on Android; `NoTimerAlerts` in widget tests and when the plugin fails to start (the timers still run in the app). 1e's reminders should reuse the plugin setup with their own channels, a different id range and a different tag.
- **Plugin facts checked in its source** (22.3.3): `cancel(id, tag)` cancels both the waiting alarm and the shown notification; `zonedSchedule` throws for a time already past, so a timer ending this instant is scheduled 1 s from now; a button's `PendingIntent` request code is `id*16+k`; `ActionBroadcastReceiver` closes the notification when `cancelNotification` is true (the default); `getActiveNotifications` gives back id and tag, not the payload (Reminders' L-029).
**Why:** the owner's answers. A file is the simplest store both engines can use. A countdown and an alarm sharing one id need no foreground service (D-010's reason) and nothing running in the app.
**Rejected:** a database table (a schema clash with 1d2 and 1h; the button's engine can't share the connection); a foreground service that updates a notification every second (battery and complexity; the chronometer does it); `timeoutAfter` on the countdown (it could cancel the alarm that replaces it); the app playing the sound itself (no sound with the app closed); a full-screen alarm page over the lock screen (more native code; the heads-up alarm already rings until Stop).
**Known gaps** (check on the phone, then decide):
- Android stops an insistent sound when the notification shade is opened, so pulling the shade down silences the alarm (the notification stays, with Stop).
- On Android 14 and later an ongoing notification can be swiped away while the phone is unlocked. That stops the ringing, and the timer is tidied away on the next resume.
- With notifications refused there's no sound at all; the app just shows "Time's up".
- Samsung's battery "Sleeping apps" setting hasn't been checked.
- `alarmClock` puts the alarm icon in the status bar and may show as the "next alarm".
- After a restart the plugin's boot receiver sets the waiting alarms again. One whose time passed while the phone was off is unverified.
- If the app and a button save in the same instant, one change could be lost.
**Revisit if:** a timer rings late or not at all on the phone; the owner minds the ringing stopping when the shade opens (then a full-screen intent, or the alarm played from a foreground service); the owner wants another sound.

## D-071 (2026-12-16) Timers on screen: chips on the steps, a Timer button, the Timers screen, a timer bar
**Decision:** Made by Claude in session 18 (1f); the owner can overrule any part.
- **Each step with a time shows a chip** (`StepTimerChips` in `lib/features/timers/timer_widgets.dart`). It sits under the step's text on the recipe page and in cook mode, and replaces D-024's `TimerLabel`. The chip comes from the step's own timer if it has one, otherwise from the times found in its text (`stepTimes` in `lib/domain/timers/step_times.dart`):
  - "Simmer 20 to 25 minutes" → 20 min (a range gives its lower end, so the cook checks early);
  - "1 hour 15 minutes" is one time; "1½ hours", "1 1/2 hours", "2.5 hours", "half an hour", "an hour and a half", "ten minutes" and "a minute" all count;
  - at most 3 per step; anything under 15 s or over 24 h is dropped; temperatures, "3 days" and "overnight" aren't times. (The floor was 1 s until session 19: read over the 25 samples and 10 real recipe pages (Love & Lemons, RecipeTin Eats, Serious Eats, Minimalist Baker, Pinch of Yum, Sally's, King Arthur, Bon Appétit, Budget Bytes, Allrecipes), the only noise was "strain for 10 seconds" and "10-15 seconds or so" taking a chip. There were no wrong hits: no temperatures, sizes or counts. Still offered, and left so: a time after "longer than" in a condition, Sally's "if the dough has chilled for longer than 2 hours, let it sit … about 15 minutes" → 2 h and 15 min.)
- **Tapping a chip** starts "Chili · step 3", with the step's text as its detail, and shows "Started Chili · step 3 · 20 min" with Undo. While that timer exists the chip shows it live (the countdown, "Paused · 4:32", or "Time's up") and opens the Timers screen.
- **The recipe page's Timer button**, next to Add to plan (D-024 promised it), opens a sheet, "Timer for Chili": "From the steps" (each step's time), then "Quick timer" chips (1, 3, 5, 10, 15, 20, 30, 45 and 60 min, and Custom…, in minutes).
- **The Timers screen** (`/timers`, a top-level route) opens from More → Timers, the timer bar, a step's live chip, or a tap on a notification. Its cards are sorted by what finishes next: ringing first, then running, then paused. Each has the name and detail, a big countdown, Pause/Resume, + 1 min, Reset, and ✕ (cancel, with Undo). A ringing card is red with Stop. "New timer" asks for an optional name ("Rice") and a length.
- **The timer bar** (`TimerBar`) shows while any timer exists:
  - above the bottom tabs (`HomeShell`);
  - at the foot of the recipe page, but only while there are timers, since any `bottomNavigationBar` removes the page's bottom inset;
  - above cook mode's Back/Next.
  It shows the next timer to finish, "+N" for the others, and its countdown; it turns red with Stop when that timer is ringing. A tap opens the Timers screen.
- **The More tab** has a "Timers" row ("Kitchen timers, several at once", or "2 timers").
**Why:** D-010's and D-024's ways in. The text times are there because imported recipes have no step timers.
**Rejected:** the upper end of a range (it overcooks); the bar on every page (the editor and import pages don't need it).
**Revisit if:** the text times pick up wrong numbers in the owner's recipes, or the owner wants the bar somewhere else.

## D-072 (2026-12-16) No Cook mode switch: the recipe page keeps the screen on whenever it's open
**Decision:** The owner, asked by the timers session in session 18: "screen should stay on whenever recipe is open. dont worry about the switch again like i said i forgot you were implementing when screen is on feature". So there's no Cook mode switch: the recipe page keeps the screen on while it's open, as it has since D-024 (`ScreenAwake`), and ⋮ → Cook mode keeps its name. Whether the screen really stays on on the phone is still unchecked (the owner: "havent checked actually").
**Supersedes** D-053 item 2's switch.
**Why:** the owner's words.
**Revisit if:** the screen goes dark on the phone with a recipe open (a bug in `ScreenAwake` or `wakelock_plus`), or the owner wants a way to let it sleep.

## D-080 (2026-12-16) 1h: where the estimates show, what a cost counts, and imported recipes' own numbers
**Context:** 1h started early, in parallel with 1c4 and 1f (the owner: "can you work on the proteins/carbs/fats/cost estimation while the other sessions go"), on branch `phase-1h-nutrition-cost` in the worktree `B:\Personal\Meal-Plan_1h`.
**The owner's answers** (1h session 1, AskUserQuestion):
1. **Where the numbers show** (all four chosen): the recipe page; each day on the Plan tab (day totals); Library tiles; a total on the shopping list.
2. **What a cost counts**, in the owner's words: "meal cost should only be whats used. shopping list cost should include cost of jar if bought". So a recipe's cost per serving counts only the share of each ingredient it uses (2 tbsp of a jar of soy sauce costs 2 tbsp's worth), while the shopping list's total counts the whole packages, cans and items you'd buy (the whole jar; 3 onions, not 2.4).
3. **Imported recipes:** use the site's own nutrition (schema.org `nutrition` in the page's JSON-LD) when it has one, shown as "from the site"; the app's estimate only when the site gives none; the owner can change either.
**How (planned):** "≈ 520 kcal · 32 g protein · 18 g fat · 55 g carbs · ≈ $2.10 a serving" on the recipe page, with the ingredients the estimate couldn't use listed ("Not counted: saffron"); protein and cost on Library tiles; a day's totals on the Plan tab (after 1c4 merges: 1c4 rewrites `plan_screen.dart`'s `_DaySection`); "≈ $34 for what's left to buy" on the shopping list (staples left out, D-036).
**Supersedes** D-016's "recipe cost is entered by hand in Phase 1" (the hand-set `costPerServingCents` stays, as an override). The 25 samples' hand-set costs were Claude's guesses: drop them from the seed and clear them in the migration where they still equal the seed's value, so the estimate shows.

## D-081 (2026-12-16) 1h's data: a generated food table from USDA and BLS data, prices brought up to date with the CPI
**Decision:** one generated Dart file, `lib/domain/nutrition/food_table.dart` (263 foods), built by `tool/food_data/build.py` from a hand-written spec, `tool/food_data/foods.py`. Never edit the Dart file; change the spec and rebuild (`tool/food_data/README.md`). The downloads stay out of git, in `B:\Personal\MealPlanner_FoodData\`.
- **Nutrition:** USDA FoodData Central **SR Legacy** (2018; public domain): kcal, protein, fat, carbs per 100 g. SR Legacy, not Foundation Foods or FNDDS: it has the plain raw and canned foods recipes name, with portion weights (a cup, one item). Each food in the spec names one FDC id; the Dart file carries the FDC description as a comment.
- **Prices, in order of preference:** (1) the **BLS average price** series (U.S. city average, `APU0000…`; 12-month average, today's prices) where one exists (36 series for 46 foods: meat, eggs, milk, butter, cheddar, flour, rice, pasta, bread, sugar, coffee, bananas, potatoes, tomatoes, lettuce, …); (2) **USDA ERS Fruit and Vegetable Prices** (2023) × the CPI for fruits and vegetables (×1.0507), for produce, canned and frozen vegetables, beans (46 foods); (3) **Claude's estimate** of a typical 2025 store-brand price × the CPI for food at home (×1.023), marked `priceIsEstimate`, for the rest (171 foods: spices, sauces, packaged foods, some meat and fish). US national averages: the owner's real prices come later from scanned receipts (Phase 2).
- **Everything per edible gram.** A food has `trim`, the part of what's bought that's eaten (bone, peel, core, a can's liquid: bone-in thighs 0.80, onions 0.90, canned beans 0.65). A weight written in a recipe is as bought ("2 lb bone-in thighs", "a 15 oz can"); a cup, a spoon or a count is what's eaten. Price per edible gram = price as bought ÷ trim.
- **How each food is bought**, for the shopping list's total: whole items (`buyEach`: onions, lemons, avocados), packages of `packageGrams` as bought (a 16.9 fl oz bottle of olive oil, a 15 oz can), or by weight (meat, loose produce).
- Grams per cup, grams of one item (with sizes: small/large) and grams per count unit (a clove of garlic 3 g, a stick of butter 113 g, a can of beans 260 g drained) come from SR Legacy's portions where it has them.
- `cooked` and `canned` name another food in the table to use when the ingredient says it's cooked ("leftover rice", "rotisserie chicken") or it comes in a can ("1 can tomatoes").
**Why:** works offline and costs nothing (D-016); the generated file keeps sources and numbers reviewable in one place and re-buildable when prices change; BLS and ERS are the only free public US food price data; CPI keeps older prices current.
**Rejected:** bundling the full SR Legacy (7,793 foods; most never appear in recipes, and matching gets worse with more near-duplicates); an online nutrition API (needs the network and a key; D-016); Open Food Facts (branded products, not ingredients).

## D-082 (2026-12-16) 1h: how an ingredient line becomes grams, macros and cents (the estimator's rules)
**Decision** (Claude's design, the details left to Claude; built next, in `lib/domain/nutrition/`, pure Dart with unit tests):
- **Matching a name to a food:** lowercase the ingredient's **name** (never its note); hyphens to spaces, apostrophes dropped, accents folded (jalapeño → jalapeno); each word made singular with `singularWord` (`shopping_key.dart`); the spec's phrases go through the same steps once, at first use. Every phrase found as a run of whole words counts; the **longest phrase (in words) wins**, and a tie goes to the food listed first in the table ("brown sugar" beats "sugar"; "chicken broth" beats "chicken"; "salt and pepper" → black pepper, listed first; both are staples). No match → the line is "not counted".
- **Switching:** a word like cooked, leftover, rotisserie, precooked, roasted, grilled, baked, steamed or boiled in the name switches to the food's `cooked`; the unit "can" (or the word "canned") switches to its `canned`.
- **Grams eaten:** a range counts as its midpoint. Mass: the weight × `trim` (as bought). Volume: ml ÷ 236.588 × `gramsPerCup`. Pinch = 1/16 tsp, dash = 1/8 tsp, handful = ½ cup (all through `gramsPerCup`). A count unit (clove, can, stick, slice, bunch, sprig, …): a weight or volume in the note ("1 (14 oz) can", "15-ounce") × `trim` first; then the food's `units`; then, for can/jar/bag/box/bottle/package, its `packageGrams` × `trim`; a sprig with nothing else is 1 g. No unit: a first word of the name that's one of the food's `units` ("2 ears corn", "3 strips bacon"); then a size word (small, medium, large, extra-large, jumbo) from `sizes`; then `gramsEach`. Nothing fits → "not counted".
- **What's counted:** optional lines are left out; a line with no quantity ("salt to taste", "oil for frying") counts as nothing and isn't reported. A recipe's totals ÷ its servings; the variant's own ingredients when there are variants.
- **Shopping list total:** per line, the grams eaten ÷ `trim` = grams as bought; then whole items (`buyEach`: rounded up), whole packages (rounded up × `packageGrams`), or by weight; staples left out (D-036); a line with no food match adds nothing and the total says "≈" with "n items not priced".
- **Display:** always "≈" and rounded (kcal to 10, grams to 1, cents to 10); never more precise than the data.
**Why:** the owner wants low effort: every recipe gets numbers without typing; listing what wasn't counted keeps the estimate honest.
**Built (1h session 2)** in `lib/domain/nutrition/` (`food_match.dart`, `grams.dart`, `estimate.dart`, `shopping_cost.dart`; tests in `test/domain/nutrition/`), with these details the rules above left open:
- **A unit or package size left in the name** is taken out first, like the shopping list's `unitFromName`: "1 15-ounce can black beans" → 1 can, size 15 oz, "black beans"; "1 large bunch fresh thyme" → 1 bunch (`splitUnitFromName`). Matching then uses what's left, with that unit (so "can" still switches to canned).
- **A weight in the note** counts for plain counts too, not only count units ("4 chicken thighs (about 1½ lb)"). It's the weight of one item, unless the note says "total"/"in all" (all of them) or "each" (one), or the food's usual weight of one (its unit's grams, its package, else `gramsEach`) is closer, by ratio, to the weight divided among the quantity: "4 thighs (1½ lb)" is 1½ lb in all, "2 (6 oz) salmon fillets" is 12 oz. A number after "plus" isn't a size ("1 can coconut milk, plus 2 tbsp").
- **Any word of the name** that's one of the food's units counts, not only the first ("2 celery ribs", "1 lemon wedge", "2 bouillon cubes"; "1-inch piece ginger" → the inch, 6 g).
- "2-inch" in a note, for a food with an `inch` unit, is that many inches ("1 (2-inch) piece ginger" → 12 g).
- A piece, fillet, stalk, head or bulb of a food with no weight for that unit is one item (`gramsEach`); a slice or sheet of one isn't counted.
- Size words: "big" means large; a size in the note counts when the name has none.
- `priceIsEstimate` ignores free foods (water's price is a guess of $0).
- **Oil to fry in, flour to dredge in** (the name or note says "for frying", "for deep frying", "frying oil", "for dredging", "for dusting", "for greasing", "for brushing", "for the pan", "to fry"): a quarter of it counts as eaten, at most 60 g per line (`fryingShare`, `fryingMaxGrams` in `grams.dart`; `Measured.eaten`); the cost counts all of it, since it's used up. Found in calibration: Allrecipes' Chicken Parmesan has "½ cup olive oil for frying", 955 kcal if counted in full. The share is a rough guess (shallow frying soaks up a few spoonfuls; deep frying's quarts are capped).
- **Shopping total:** each source is matched by its own name ("cooked rice" and "rice" share a line but are different foods), except a name that makes two lines ("salt and pepper"), matched by the line's key; amounts are the top of a range, scaled, as the list shows them; optional lines are left out, like a recipe's; a food with no amount on the list costs one item or one package, and isn't priced when it's sold by weight.

**Added in 1h session 3** (calibration on 14 more pages, L-085):
- **The parser** (`ingredient_line_parser.dart`, so the shopping list gets it too): a second measure after a slash goes to the note ("1 lb / 500g beef mince", "400 g/14oz coconut milk"); "heaped/level/rounded/scant/generous" before a unit goes to the note; "400g can X" is 1 can with "400g" in the note, "2 x 400g tins X" is 2 cans.
- **A plain count over 5 kg** of one food isn't counted (`implausibleCountGrams`): it's a weight the parser missed, and it's listed under "Not counted" rather than swamping the recipe.
- **New foods** (272 in all): stock cubes and bouillon granules (4 g a cube, ~7¢; "chicken bouillon" alone is still broth), instant ramen (fried, 440 kcal/100 g; "ramen noodle" left pasta), snow and snap peas (not green peas), Japanese eggplant (150 g, not a 458 g globe one), lime and curry leaves (bay leaf's numbers: SR Legacy has neither), lemongrass, cooked quinoa and cooked lentils (`cooked` of quinoa and lentils; priced from the dry food's yield, `ers(..., makes=2.5)`). New phrases: "tomato passata", "lean minced beef" (and "ground sirloin" moved to lean ground beef), "chilli powder", "tumeric", "dried mint".
- **Left as they are, on purpose:** where a site's own numbers can't be right, the estimate isn't bent to them: RecipeTin's butter chicken (a cup of cream alone has more fat than the site's whole recipe), beef and broccoli (more protein than 360 g of beef has), Thai green curry's 7 g protein (350 g of chicken is 17 g a serving).

## D-083 (2026-12-16) 1h's schema change: nutrition per serving on recipes (schema v5, or v6 after 1d2)
**Decision (planned):** `recipes` gets `caloriesPerServing`, `proteinGramsPerServing`, `fatGramsPerServing`, `carbsGramsPerServing` (nullable reals) and `nutritionSource` (enum by name: `site` / `manual`; null = use the estimate). The importer fills them from JSON-LD `nutrition` (`schema_recipe.dart`: `calories` "320 calories", `proteinContent` "25 g", …) as `site`; the editor can change them (`manual`), or clear them to go back to the estimate. The estimate itself is never stored: it's worked out when shown (cheap; follows ingredient and price changes). The migration also clears the sample recipes' `costPerServingCents` where it still equals the old seed value (D-080).
**Schema number:** the first schema-changing branch to reach the PHONE takes v5; the other renumbers its step before its own phone install (agreed between the 1c4/1d2, 1f and 1h sessions). Nobody installs a schema-changing build on the phone without telling the other sessions first. If 1d2 lands first, 1h's step becomes v6: rename the snapshot, the generated migration test and the `onUpgrade` step.

## D-084 (2026-12-16) 1h: how the recipe page shows the estimate (step 3)
**Decision** (Claude's design, from D-080's plan; the owner hasn't seen it yet):
- **Cost** stays in the facts row under the title (Prep · Cook · Total · Effort · **Per serving**): a cost the owner typed in shows as it is ("$2.50") and wins; otherwise the estimate, "≈ $2.10" (rounded to 10¢, D-082). No cost at all when nothing could be priced.
- **Nutrition** is a block of its own right below, in the same label-over-value style: **Calories · Protein · Fat · Carbs** per serving (no "≈" on each: the caption says it's an estimate), then a muted caption "Estimated per serving · Not counted: saffron, …" (two lines at most), and a chevron. Nothing shows for a recipe with no ingredient amounts; "No estimate: no ingredient could be counted" when none matched.
- **A tap** opens a sheet (`showAppSheet`, L-012), "Per serving, estimated": the totals, the cost (with "(yours); estimated ≈ …" when the owner set one), then each counted line as written, with the food it was counted as and its grams in the whole recipe ("chicken breast, 454 g in all"; oil to fry in adds "most left in the pan") and its share of a serving on the right (kcal, ≈ money). Then "Not counted" with each line as written and how to fix it (the line's name or amount, in Edit), and a footnote on what counts as nothing and where the numbers come from.
- **Per serving of the recipe's own servings**: the servings stepper doesn't change these numbers.
- Through `recipeEstimateProvider(id)` (`lib/data/providers.dart`), worked out from `RecipeDetail.ingredientDrafts` whenever the recipe changes, never stored (D-083). Ingredients are shared by all variants, so there's one estimate per recipe.
- Files: `lib/features/recipe/nutrition_parts.dart` (`NutritionFacts`, the sheet, `approxMoney`, and `formatCents`, moved here from `recipe_screen.dart`), `lib/domain/nutrition/display.dart` (rounding: `roundKcal`, `roundGrams`, `roundCents`, `kcalText` "<10 kcal", `gramsText` "<1 g").
**Why:** the cost already had a place on the page; four macros fit one row at 384 dp in the facts style; listing what wasn't counted keeps the estimate honest (D-082).
**Revisit if:** the owner finds the block too busy, or wants the numbers to follow the servings stepper.

## D-085 (2026-12-16) 1h step 4: a recipe's own nutrition (from its site or typed in), schema v5
**Decision** (Claude's design, from D-080 and D-083; the owner hasn't seen it yet):
- **Stored** on `recipes` (schema v5): `caloriesPerServing`, `proteinGramsPerServing`, `fatGramsPerServing`, `carbsGramsPerServing` (nullable reals) and `nutritionSource` (`site` / `manual`, by name; null = no numbers of its own). Declared last in `Recipes`, where `ALTER TABLE` puts them. `RecipeDraft.nutrition` (`ServingNutrition`, `lib/domain/nutrition/serving_nutrition.dart`) and `nutritionSource`; `saveRecipe` stores no source without numbers, and `manual` for numbers with no source. `RecipeDetail.ownNutrition` reads them back.
- **The upgrade** (plain SQL, D-041) adds the five columns and clears each sample's cost while it still equals the seed's (`lib/data/db/old_sample_costs.dart`, a frozen copy of the 25 values; titles and costs never changed in git history). The samples no longer have a cost (D-080), so the estimate shows for them.
- **The importer** reads JSON-LD `nutrition` (`schema_recipe.dart`, `nutritionAmount`): `calories`, `proteinContent`, `fatContent`, `carbohydrateContent`, per serving, as `site`. Formats seen on the 27 saved pages: "146 kcal", "380 calories", "16.08 grams fat", "350.63 kcal"; also handled: "12,5 g", "1,250 kcal", kJ (÷ 4.184; a kcal number beside it wins), mg (÷ 1000). Over 5,000 kcal or 1,000 g isn't one serving: dropped. `servingSize` is ignored: sites give the weight of one serving there ("310 g"), still per serving. All 26 pages with nutrition come through exactly; their servings match the sites' yields.
- **Shown** (`ShownNutrition`, `lib/domain/nutrition/shown_nutrition.dart`): the recipe's own number wherever it has one, the estimate for the others. Own calories show whole, as given ("146", not the estimate's rounding to 10). Caption: "From the site, per serving" or "Your numbers, per serving", plus "· Fat and carbs estimated" when some came from the estimate. The sheet is titled "Per serving", says where they came from ("From the recipe's site. … Edit the recipe to change them."), then "The app's estimate" with its totals and each line's share, to compare. A recipe with numbers of its own and no ingredient amounts still shows them.
- **The editor**: a "Nutrition and cost" fold (open when the recipe has numbers or a cost): Calories, Protein, Fat, Carbs (whole numbers) and Cost per serving, moved from the old "Cost, tools, planning" fold (now "Tools and planning"). An empty box shows the estimate in grey ("≈ 520", `NumberField.floatHint`), worked out from the ingredients as they're typed. Boxes left as they were keep the site's exact numbers and source (16.08 g stays 16.08); a change to any box makes all four the owner's (`manual`); all four empty = the estimate again.
**Left as is, on purpose:** changing a recipe's servings doesn't rescale its own numbers (it may be a fix of a misread yield, or a different portion size: either guess is wrong half the time). The site's numbers win even where calibration showed them implausible (RecipeTin's butter chicken 402 kcal vs the estimate's 690, D-082): the owner chose the site's (D-080), and the sheet shows the estimate beside them. Recipes imported before v5 have no site numbers; importing again, or typing them in, adds them.
**Revisit if:** the owner wants the numbers to follow a servings change, or would rather see the estimate when it differs a lot from the site.

## D-086 (2026-12-16) 1h step 5: protein and cost on Library tiles; the shopping list's total
**Decision** (Claude's design, from D-080's plan; the owner hasn't seen it yet):
- **Library tiles:** a muted line under the time, beside the heart: "26 g protein · ≈ $2.10", per serving. Protein is the recipe's own number (from its site or typed in, D-085), else the estimate's. Cost is the cost the owner typed in ("$2.50", no "≈"), else the estimate's ("≈ $2.10", to 10¢), as on the recipe page (D-084). Whatever isn't known is left out; with neither, no line. No calories on the tile (D-080 named protein and cost). The facts row grew from `max(40, text.scale(20))` to `max(40, text.scale(32))` for its two lines; the line is cut with "…" if it doesn't fit the ~130 dp beside the heart.
- **Where it's worked out:** `RecipeRepository._toCards` → `_card`: one query loads the ingredient rows of every recipe shown (`ingredientDraftOf`, shared with `RecipeDetail.ingredientDrafts`), then `estimateRecipe` per recipe, on every library update. Never stored (D-083). The library stream re-fires after an edit because `saveRecipe` rewrites the recipe's own row. `recipeSearchProvider` (the Plan tab's recipe picker) gets the numbers too, unused there.
- **Shopping list total:** a second line under "Shopping day: … · 12 to buy": "≈ $34 in all · 2 items not priced", and "≈ $21 for what's left" once something is ticked. It counts the unticked rows that aren't staples (as "12 to buy" does), leaves optional lines out (as D-082 does), and buys whole items and packages (D-080). Items added by hand are read like an ingredient line (`typedItemCost`): "2 lemons" is priced, "paper towels" counts as not priced. No line when nothing left could be priced, or when everything is ticked. Worked out in `ShoppingRows.leftCost`; the text is `costSummary` in `shopping_screen.dart` (only `_Header` changed there, which 1c4 doesn't touch).
- **A total's rounding:** whole dollars from $10 ("≈ $34"), else to 10¢ ("≈ $4.30") (`approxTotal`). Cents on a $34 list would be more precise than the prices are.
- **Money formatting moved** to `lib/features/common/money.dart` (`formatCents`, `approxMoney`, `approxTotal`). `nutrition_parts.dart` re-exports the first two, so `recipe_screen.dart` (1f's file) needed no change.
**Why:** protein and cost are the two numbers the owner asked for on tiles (D-080), and they help pick a recipe at a glance. A total that drops as items are ticked says how much is left to spend.
**Rejected:** the line under the title (it would part the time from the other facts); a sheet listing the unpriced items (step 5 was meant as a small edit; the item sheet could show each item's price later).
**Revisit if:** the tile's line is cut off on the phone (larger font), the owner wants calories on tiles or to sort or filter by protein or cost, or a total looks wrong for a real week's list.

## D-087 (2026-12-18) The app's icon: a calendar page whose binder rings are a fork and a knife
- The owner asked for "something clever". An Android adaptive icon (`res/mipmap-anydpi-v26/ic_launcher.xml`): background the seed green `#3B7A57` (`values/ic_launcher_background.xml`), foreground a vector (`drawable/ic_launcher_foreground.xml`): cream page, tomato `#E4572E` header, the fork and the knife as its two rings, six day "plates", today's ticked. A `monochrome` layer (`drawable/ic_launcher_monochrome.xml`) for One UI's themed icons. The `mipmap-*/ic_launcher.png` files (only used before Android 8) are renders of the same design.
- To change it, edit the vectors (108-unit canvas; keep everything inside the circle of radius 33 around 54,54, the safe zone). Committed on `phase-2b-receipts`, the branch the phone runs.
**Revisit if:** the owner wants another design or colour.

## D-088 (2026-12-20) Receipts (2b): calibrated on the owner's first real receipt; names say the kind, not the brand
**The owner** (session 32, after scanning a Kroger receipt): "the receipt will say something like "kroger 2% rf milk", and it will save the pantry item as "rf milk" -- why does it keep the acronym? if it is a tye of milk, i would rather it said. otherwise, the rf is clutter. and like, what happens if it just a namebrand? then if you buy milk from somewhere else, you have multiple entries, even thogh it is essentially the same milk??" They agreed to have the scans' text copied (D-068): `B:\Personal\MealPlanner_Receipts\receipts\` holds a Lowe's receipt (hardware, 10 Oct) and a Kroger one (18 items, 18 Dec).
**What the Kroger receipt showed** (the rules were written before any real receipt, D-066): 3 of 18 items lost, both weights lost, and most names cluttered. Fixed (Claude's choices; the owner asked for names that say the kind and drop the brand):
- **Prices:** text recognition read the tax letter B as "8" ("3.29 8"): a lone 8 after a price is now the tax letter (L-099).
- **Weights:** Kroger prints "0.56 (0.57) lb @ 0.99 /lb", net then gross, and the last "lb" came back as "1b" or "Tb": both read now.
- **Kinds stay:** "2%", "93%" and "80/20" are kept as words, at the front ("80/20 beef patties"). With a percentage, "reduced fat" or "low fat" goes ("KROGER 2% RF MILK" → **2% milk**, "1% LOWFAT MILK" → 1% milk); "fat free milk" stays.
- **Brands go, also unknown ones:** words the lists don't know at the *start* of a name are dropped while what's left is still a food the app knows (1h's table, or an aisle): "TYSON BNLS SKNLS CHKN BRST" → boneless skinless chicken breast, "BARILLA SPAGHETTI" → spaghetti, "SRGNTO MOZZ CHEESE" → mozzarella cheese, "STO CHIVES" → chives. Known words are 1h's food words, what the abbreviations spell out, colours and sizes, and kind words (creamy, spicy, smoked…). Not when the line has a not-food word ("CAT FOOD SALMON" keeps "cat"). An unknown name stays whole ("What's this?"). So the same food reads the same at any store, and the Pantry puts it in one row (D-089).
- **Misreadings:** accents on plain letters ("ASPARAĞUŠ") are folded; a zero inside a word is an O ("P0TATOES", "SARGENTO0 0TB"); a word split in two whose halves spell an abbreviation's start is joined ("HORSERAD IS").
- **Kroger's marks and brands:** "PC" after a name (also stuck on: "CHEESEPC"), "PO" (its misreading); Private Selection "PRSL", Smart Way "SMRTWY", Heritage Farm. New shorthand: RF, LF, FF, NF, SK, YLW, SQZ, SPRDEL, CHSE, OTB (Sargento's off the block: shredded), PTTY, HORSERAD, ASPAR, BN, and phrases ("HAM BN" → hamburger buns).
- **Word order:** a food followed only by colours or sizes turns around ("ONION YLW COLOSSAL" → yellow onion; "colossal" is a selling word).
- **Stores that don't sell food:** Lowe's and Home Depot are known stores, and every line there starts as Not food unless the owner answered otherwise. "ALUM" is aluminum, and aluminum, flashing, paint, screws, nails and washers are not food.
- The Kroger receipt is a test (`receipts_test.dart`, "the owner's Kroger receipt"), without its address, phone, member, card and survey numbers: 18 items adding up to the total before tax, the two weights, every name.
**Still asked about** at first: "creamy horseradish", "squeeze horseradish" and "fries"; known since the amendment below.
**Why:** the owner's words; the same food from two stores must read the same, or the pantry has two entries.
**Amended the same day (the owner: "the old names are still the same i think"):** names saved before are read again, once per version of the rules (`receiptReadingVersion`, now 2; the setting `receipt_reading_version`), when the app starts (`ReceiptRepository.rereadNames`, from `app.dart`). **Saving a receipt remembers the app's guesses as answers too** (D-067), so without this "KROGER 2% RF MILK" would have kept coming back as "rf milk". A saved food line is read again only when its name still has a word the rules don't know (`hasReceiptShorthand`: "rf", "srgnto", "ylw"), so a name the owner typed is kept; and only when the new reading is food. Then the line, its pantry item (if it still has that name) and the name remembered for that store all get the new one. **Raise `receiptReadingVersion` whenever the rules read names better.**
**Amended again (the owner, after that build: "i dont think brand names should be included..."):** lines the owner had marked as food with the brand still in them ("prsl creamy horser") were skipped, because the rules didn't read them as food. Now **horseradish** is a jar (the Pantry aisle) and **fries, french fries and tater tots** are frozen (`aisles.dart`; only the exact keys "fry" and "french fry", so a stir fry's sauce stays a sauce), so every line of the owner's Kroger receipt is food. The re-read also takes a reading that isn't food when it has no shorthand left ("creamy horseradish"). `receiptReadingVersion` is 3.
**Revisit if:** more receipts read badly (pull and compare again, D-068); a brand gets kept because it's also a food word (e.g. "Kettle", "Simply"), or a kind word gets dropped as a brand; the owner wants the brand kept somewhere (it is: each receipt line keeps what was printed).

## D-089 (2026-12-20) The Pantry tab: chips for places and food groups, a search, and one row for the same food
**The owner** (session 32): "in pantry, food items need to be searchable by category, like storage location (fridge, pantry, freezer, etc) and food group (dairy, seasonings, etc.)". Supersedes D-065's "No search for now". Asked (AskUserQuestion, as a scene: a gallon of 2% milk from Kroger on Monday, another from Publix on Friday): **"One row"** (recommended), not two rows.
**Decision** (the details are Claude's):
- **Chips at the top of the list:** Fridge, Freezer, Cupboard on one row; the food groups present on a second, which scrolls sideways. None picked shows everything, several in a row show either, a place and a group show both together. The food group is the item's shopping aisle (`aisleFor(key)`), so the pantry and the list sort food the same way. Labels: Produce, Meat & fish, Dairy & eggs, Bakery, **Cans, jars & dry** (the "Pantry" aisle: "Pantry" would be confusing on the Pantry tab), **Spices & baking** (the owner's "seasonings"), Frozen, Other. The group row shows only when there are two groups or more.
- **Search:** a search button in the title bar turns it into a box ("Find in the pantry"). Each word typed must start a word of the name ("chi" finds chicken thighs and chives; "milk" finds 2% milk). ✕ or Back closes it and clears what was typed.
- **Nothing matches:** "Nothing like that at home" and **Show everything** (clears the chips and the search).
- **The same food is one row:** items with the same name (ignoring case and spaces) in the same place, within a section, are one row (`sameFoodTogether`). Its amount is added up when the units are the same ("2 gallons", "1½ gallons"), else listed ("6 + some"). Its line is the first one's ("Keeps until about Sat 19 · first of 2"). **A swipe takes the first** (soonest date). **A tap lists each** ("1 gallon · added Sat 12 Dec", with how long it keeps); tapping one opens its usual sheet. One that's nearly past its date shows under Use soon on its own, as before.
- Nothing stored changes (no schema change): the filter and the grouping are worked out when the tab is drawn.
- `lib/domain/pantry/pantry_groups.dart` (`foodGroupOf`, `foodGroupLabel`, `PantryFilter`, `foodGroupsIn`, `sameFoodTogether`, `leftTogetherText`).
**Amended the same day (the owner, on the phone: "can we make the ui for filtering more dropdown -- seems very cluttered ... or maybe have it similar in filtering to library tab"):** the two rows of chips and the search button are replaced by **the Library's pattern**: a search box always at the top ("Search the pantry", ✕ clears it), one row of two dropdown chips, **Where ▾** and **Food group ▾**, each opening a sheet of chips (each tap filters at once, behind the sheet; Done closes it), the chip saying what's picked ("Fridge", "Where · 2"), and while anything is filtered a line "3 items · Clear filters" under the chips. Nothing found: the Library's "search off" icon, "Nothing like that at home" and Clear filters. The Food group sheet offers only the groups at home. The bullets about chips and the search button above are superseded by this.
**Why:** the owner's words and answer. Chips are one tap, which matters more than typing (CLAUDE.md). The aisles already sort every food. The same pattern as the Library, so there is one way to filter in the app.
**Rejected:** two rows for the same food (the owner chose one); a food group stored on each item (the aisle can be worked out, and it improves when the aisles do).
**Revisit if:** the owner wants the chips to stay put while scrolling, a "Use soon" chip, or renaming items (items saved before D-088 keep names like "rf milk"; the item sheet can't rename yet).

## D-090 (2026-12-20) The month calendar and food log (3b): its own screen from More; the plan is the log
**The owner** (session 32, after a recap of D-033, D-039, D-053, D-061 and D-063): "the view we have is the shopping period view. there should also be a monthly calendar view that has all the tracking stuff, like meals eaten, macros for the day, etc. go ahead and start working". Their answers (AskUserQuestion, as scenes, L-046):
- **A planned meal counts as eaten by itself** (D-063 question 1, the recommended option): "Chili for dinner on Tue 22 Dec, you ate it and never opened the app" shows as eaten, with its numbers; a tap only for Skipped or another amount.
- **Food off the plan, all four kinds:** snacks, the dining hall or restaurants, packaged food, and recipes cooked without planning them (D-063 question 3).
- **Meals first, weight next:** weight, its reminder and graphs (3c) come in the build after this one.
- **Where:** "make it a tab of its own, and put it in more for now. in the future, i might decide to have a menu slide out from the side with all the tabs on it so theres not space constraints". So: a Calendar screen opened from More (first row), not a sixth bottom tab. A side menu with every tab is the owner's idea for later; don't build it unasked.
**Decision** (the rules above are the owner's; the details are Claude's; built on `phase-3b-month-calendar`, from `phase-2b-receipts` at `f812c34`, in the worktree `B:\Personal\Meal-Plan_3b`):
- **The screen** (`lib/features/calendar/`, route `Paths.calendar` = `/calendar`, pushed over the tabs like Timers): a month grid, Sunday first (`monthGrid`: whole weeks from the Sunday on or before the 1st). Each day: its number (today ringed, the picked day filled), its calories (eaten; a day to come shows its planned calories in italics), 🛒 on a shopping period's first day, one dot per meal with food (hollow on a day to come). ‹ › and a swipe change the month; "Today" comes back. Below the grid, the picked day: "Today · Tue 22 Dec", a totals card ("Eaten" or "Planned", "≈ 1,850 kcal", protein · fat · carbs, "≈ $8.40 of food", "2 items without calories"), then Breakfast, Lunch, Dinner, Snack, each with "+" and its entries.
- **The plan is the log** (`buildDayLogs`, `lib/domain/log/day_log.dart`): every planned meal (not mode Skip) counts as eaten on its day and before, as one serving (the owner eats one serving; `people` and `servings` are about cooking), and as planned after today. Skipped (the meal's status) counts for nothing. Today counts as eaten: the plan is the log.
- **`food_log`** (schema **v8**, `FoodLogRow`): day, meal, `mealId` (a planned meal) or none (food off the plan), `recipeId`, `name`, `servings` (how much was eaten), one serving's kcal, protein, fat, carbs and cents, `estimated`, `foodId` (the food table's, for typed food). A planned meal with no row counts as one serving with its recipe's numbers as they are now; **`keepPastMeals`** (at app start and on resume, after "Count meals as made") gives every planned meal whose day is over a row with its numbers then, once, so changing the recipe later doesn't change past days (D-063). A row whose meal is deleted (or whose recipe is) counts for nothing; a meal moved after it was kept shows on its new day.
- **A recipe's numbers per serving:** its own where it has them (D-085), else the estimate (D-083); cost: the typed cost, else the estimate. `estimated` when any of them is the estimate.
- **An entry's sheet:** "How much did you eat?" (or "will you eat"): Skipped (planned meals only, with Undo), ½, 1, 1½, 2, 3 servings, one tap, then it closes. A recipe's numbers per serving (read only, "(estimated)"); Open recipe. Food off the plan and planned meals without a recipe (Eat out) get boxes for their own numbers (calories, cost, protein, fat, carbs; all optional). Food off the plan: Delete with Undo.
- **"+" on a meal:** the meal as chips (can change), a box "What did you eat?" ("1 apple · 2 eggs · 1 cup milk · Chipotle bowl"). Typed food is read like an ingredient line (`readTypedFood`: no amount means one; "an apple" through the pantry's `typedAmount`) and weighed with 1h's food table: "Add “1 apple”" with its estimate. Anything typed can be added "with your own numbers" (a label, a restaurant). Then recent foods (one per name, newest first) and the owner's recipes (1 serving). With nothing typed: "Same as yesterday's breakfast" (copies yesterday's eaten entries of that meal as food off the plan) and the recents. Adding closes the sheet: "Added 1 apple to today's snack", Undo.
- **Not built (later, if wanted):** barcodes (Open Food Facts) and nutrition labels by OCR (D-063); targets on the calendar (1h part 2); weight, its reminder and graphs (3c, next); turning the log off (it's only on its own screen, so it's out of the way).
**Why:** the owner's answers. Counting the plan as eaten means a day that went as planned takes no taps at all (CLAUDE.md: laziness must never get in the way); typed food with a food-table estimate is faster than any search.
**Rejected:** a sixth bottom tab (the owner's choice); a switch on the Plan tab (the owner's choice; **superseded by D-101**: the owner asked for that switch the same day); writing a row for every planned meal as soon as it's planned (planned meals would need two places kept in step; rows are only for what differs from the plan, and for the past).
**Revisit if:** the owner wants weight now, targets on the calendar, barcodes, or the side menu.
**Placement superseded by D-101** (2026-12-20): the calendar is the Plan tab's Month view, not a page in More.

## D-091 (2026-12-20) Meal times and reminders: start cooking, prep ahead, thaw, preheat
**The owner** (session 32, while 3b was being built): "can also calendar have functionaliy for like adding when i plan to eat a meal (lunch, dinner, etc.) or like when i plan to start cooking for a certain day, that way the app can send me a notification so i know when to start cooking/prepping/preheting/etc?" Their answers (AskUserQuestion, as scenes):
- **Every cooked meal gets a start-cooking reminder** from the usual meal times: "if no time specified, use default meal start time, which should be somethng that can be specified somewhere".
- **10 minutes before** the time to start ("Start Chili in 10 min").
- **Also:** prep ahead, thaw, and preheat reminders.
- **Usual times:** breakfast 8:00, lunch 12:30, dinner 18:30 (changeable).
**Decision:** this is D-063's "meal times (1e)" piece, built with 3b on the same branch because the owner asked for it on the calendar (`478f803`, fixes in session 33's emulator check). As built:
- **Where:** usual times on More → **Meal times** (breakfast 8:00 am, lunch 12:30 pm, dinner 6:30 pm, snack 3:00 pm; stored in `app_settings` as `meal_time_<slot>`, minutes after midnight), with a "Coming up" list of the next reminders and a "Turn on" row when notifications are off. On the Calendar, each meal of today or later has a time button ("6:30 pm", or "Start 5:45 pm") that opens a sheet: **Eat at | Start cooking at**, the time ("Your usual time" / "This day only"), **Remind me**, "Back to the usual time", and that meal's reminders. A day's own time is a `meal_times` row (schema v8: day, slot, kind, minutes, remind; soft delete).
- **Which meals:** cooked meals (mode Cook, still planned) with a recipe. Leftovers, From the freezer, Eat out and Skip get none, and the Calendar line says which they are ("Leftovers · 1 serving · …").
- **How long cooking takes:** the variant's or recipe's whole time (`effectiveTotalMinutes`), 30 min when it doesn't say. Switching a meal to "Start cooking at" starts it that long before its eat-at time (the longest dish, when there are several).
- **The reminders** (`lib/domain/reminders/meal_reminders.dart`):
  - **Start:** 10 min before the time to start. "Start Chili in 10 min", with "45 min, to eat at 6:30 pm." or "You planned to start today's dinner at 5:45 pm."
  - **Preheat:** its own reminder 15 min before the prep is done, when a step says to preheat and that is more than 10 min after the start; otherwise the start reminder adds "First: preheat the oven to 425°F."
  - **Prep ahead:** at the recipe's lead time (D-057's notes) before the start; between 10 pm and 7 am it moves to 9 pm the evening before.
  - **Thaw:** at 8 pm the evening before, naming the frozen food (the pantry's storage rules, as the Plan's "Thaw today").
- **Scheduling:** only `LocalMealAlerts` schedules (channel "Meal reminders", high importance, exact alarms like the timers), 14 days ahead, worked out again when anything changes and when the app comes back. Tapping a reminder opens the recipe.
- **Revisit:** the planner's lead-time rule still uses `MealSlot.usualHour`; it could use these meal times.

## D-100 (2026-12-20) A finished timer's ring is the app's own: a native service plays the alarm sound while the "Time's up" notification shows
**The owner** (session 33): "can we fix the timer vibrates no ring issue" (D-060's bug: on vibrate, a finished timer only vibrated). D-070's choice stands: a timer rings at alarm volume, also on vibrate and silent, until Stop or +1 min.
**Cause (inferred, not seen):** the sound was the notification's own (channel `timer_alarm`, alarm usage, `FLAG_INSISTENT`). Stock Android plays that on vibrate (it only checks the alarm stream's volume), so the phone's One UI must be what mutes it. Whatever the cause, a sound the app plays itself with alarm usage isn't a notification sound, and rings on vibrate and silent, as Samsung's own Clock does. This is what D-060's "ways in" expected.
**Decision** (Claude's; how it works, not what the owner sees):
- **A local plugin, `packages/timer_ring`** (Java), not code in MainActivity: a notification button runs in the notification plugin's own Flutter engine (`ActionBroadcastReceiver`: `new FlutterEngine(context)`), which registers only plugins, and that engine changes timers too (+1 min, Stop). Channel `meal_planner/timer_ring`: `schedule {id, at, channel, tag}` and `cancel {id}`.
- **`LocalTimerAlerts.sync` calls them next to the plugin's own calls:** `schedule` right after each `zonedSchedule` of a timer's alarm (same moment), `cancel` next to each `cancel`. A failure there (or no plugin, as in tests) is logged and the notifications are still set.
- **`schedule`** keeps the ring in SharedPreferences (`timer_ring`) and sets an exact alarm (`setAlarmClock`, with USE_EXACT_ALARM; `setAndAllowWhileIdle` if Android refuses exact ones). After a restart or an update (`BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`) they're set again, one already past a few seconds from then.
- **At the moment,** `TimerRingReceiver` starts `TimerRingService`, a foreground service (allowed from an exact alarm; type `systemExempted`, kept for apps with exact alarms continuing an alarm, with `mediaPlayback` as fallback). It checks the phone's notifications every 250 ms: **it rings while the timer's notification with that id, tag `timer` and channel `timer_done` shows**, and stops as soon as it's gone (Stop or +1 min on the notification or in the app, a swipe). If that notification doesn't show within 5 s (notifications off, the timer moved), it doesn't ring.
- **The ring:** `MediaPlayer` looping the phone's alarm sound (`content://settings/system/alarm_alert`; the default ringtone if none) with `USAGE_ALARM`, at alarm volume; vibration 0.8 s on, 0.4 s off, 0.8 s on, 1 s off, repeating, with alarm usage; transient audio focus, so music pauses.
- **The "Time's up" notification is silent now:** new channel **`timer_done`** ("Timer alarm", max importance so it still pops up, no sound, no vibration, no `FLAG_INSISTENT`); the old `timer_alarm` channel is deleted at start (Android keeps a channel's sound as first made).
- **The service's own notification** (Android requires one): channel `timer_ring_service` ("Timer ringing"), min importance, id `0x02000000` (outside the timers' range), no tag, so the timers' tidying never counts it. Android delays a foreground service's notification by about 10 s, so a ring stopped quickly never shows it.
- **Changes from before:** opening the notification shade no longer silences the ring (D-070's known gap; the owner didn't mind either way, D-060). Android 7 and older: no ring (the app's minimum is Android 7; the phone has 16).
**Why:** the owner's D-070 choice, and the bug. A ring tied to the notification needs no new state: everything that already stops the notification (Dart's sync, the buttons, a swipe) stops the ring too.
**Rejected:** playing the sound from Dart (no sound with the app closed; D-070); a full-screen alarm activity (more native code, and the notification already has Stop and +1 min); keeping the notification's sound as well (in normal mode it would ring twice, out of step); code in MainActivity (the buttons' engine wouldn't have it).
**Known gaps:** a timer already running when this build is installed has no ring set until its end moves (+1 min, pause and resume); not seen on the phone yet (the emulator is stock Android, where the old way also rang).
**Revisit if:** it still only vibrates on the phone (then: is the service started? `adb logcat -s TimerRing`, `dumpsys activity services com.personal.meal_planner`); the owner wants another sound, a volume, or a full-screen alarm over the lock screen.

## D-101 (2026-12-20) The month calendar is a view of the Plan tab: Period | Month
**The owner** (session "Calendar view in plan", the evening 3b went on the phone): "add calendar as selectable view in plan". This reverses D-090's placement (a page from More, "a switch on the Plan tab" rejected); the owner asked for it, so no question was needed.
**Decision** (built on `phase-3b-month-calendar`, in the worktree `B:\Personal\Meal-Plan_3b`):
- The Plan tab's app bar reads **"Meal plan [Period | Month]"**: a `SegmentedButton<PlanView>` right after the title (`_PlanTitle`, `plan_screen.dart`), so it stays in the same place whatever sits on the right (⋮ in Period, "Today" in Month).
- **Period** is the tab as before (the period bar, its days, the ⋮ menu). **Month** is D-090's calendar (`CalendarView`, `calendar_screen.dart`; `CalendarTodayButton` in the bar). Nothing of the calendar changed.
- **The choice is kept while the app runs** (`planViewProvider`, not autoDispose): switching to Shopping and back stays on Month. The app starts on Period: planning is what the tab is for. Not saved across restarts (ask if the owner wants that).
- **"Plan meals" is hidden in Month view:** the shell's floating button sat over the calendar's "+" buttons at the right edge. Planning stays in Period.
- **More → Calendar is gone**, and so is its route (`/calendar`): one way in. More keeps Meal times.
- Checked on the emulator at the phone's size, light and dark: the title, the switch and "Today" fit on one line with Roboto (widget tests can't judge this, L-025).
**Why:** the owner's ask; one tap between "what's planned this period" and "what I ate this month".
**Rejected:** a sixth tab and a page in More (D-090; the owner has now chosen the Plan tab); icons for the switch (words fit, and are clearer); keeping More's row too (two ways in to the same page).
**Revisit if:** the owner wants Month to be where the app opens, the choice kept after a restart, "Plan meals" in Month, or the side menu with every tab (D-090).
