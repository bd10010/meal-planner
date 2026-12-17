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
- **When nothing fits a meal**, the planner gives in, in this order: repeats, then a day's leftovers (that meal is cooked fresh: "Nothing for dinner on Mon 21 Dec keeps 3 days: dinner on Thu 24 Dec is cooked fresh, not leftovers."), then storage ("Nothing fits dinner on Sat 26 Dec with food that keeps: Greek salad's cucumber keeps about 4 days from the shop.").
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
**The owner's words** (session 17, after D-052, during the hand-off), with what already exists:
1. "In a recipe, there should be a button to view the shopping list for that recipe. There should also be a button to append that list to the shopping list already made." Nothing like it yet; it's the recipe-page side of D-052 item 2.
2. "When using a recipe, there should be a cook mode toggle that keeps the screen on while the recipe is open." **Since D-024 the recipe page already keeps the screen on whenever it's open** (`ScreenAwake` with `wakelock_plus`, counted with the step-by-step cook mode in ⋮), with no switch. It was never checked on the phone (PROGRESS "Not checked on the emulator… the screen staying on"), so either the owner didn't know, or it doesn't work on their phone.
3. "There should also be a way to open timers in the app so they can be going while you are cooking other recipes / parts of a single recipe in tandem" ("we discussed this; to reiterate"). That is 1f, specified in D-010 (several named timers at once, a timer bar, a timers screen, from a step's time, countdown and alarm notifications) and D-024 (a Timer button on the recipe page, tapping a step's "⏱ 9 min").
4. "Eventually, a monthly calendar that, when clicking on a day, shows the meals planned/ate that day, like a history." A month view was deferred (D-033, D-034, D-039 item 1); past days aren't on the calendar yet. The data is kept: `planned_meals` with `status` made/skipped, and soft-deleted rows stay out of it.
5. "Eventually, the ability to share meal plans or work on them collaboratively (closer to the end of this project)." Phase 5 (D-033, PLAN.md); the tables are `SyncedRow`s for it (D-005).
6. "Again, the planner should account for food spoilage." **Built in 1c2** (D-048 to D-050, merged): a meal goes only on a day its fresh food still keeps after the shop, food that spoils soon is planned first, leftovers only from a dish that keeps, and meat, fish and bread to freeze are marked with when to thaw. Phase 2 (pantry, with what's actually in the fridge and when it expires) and Phase 3 (real leftovers and their expiry) take it further, as PLAN.md has them.

**Claude's proposal** (confirm the marked questions with the owner, L-046):
- **Item 1 → 1d2, "Shop for recipes", now from both places:** on the recipe page, a **Shopping list** button opens that recipe's own list for the servings shown (by aisle, staples folded, `buildShoppingLines` on its lines: the same rules as the Shopping tab), with **"Add to shopping list"** at the bottom; the Library's selection gets "Shop for these" (D-052 item 2). Added recipes are kept in 1d2's new table (schema v5) with their servings. *Ask (one scene, with D-052's):* "On Wed 16 you open Chili, set 4 servings and tap Add to shopping list: should it join the list of the period you're in (Mon 14 – Sun 27; recommended), or ask which list each time?"
- **Item 2 → first, ask:** "When you have a recipe open on your phone and leave it for a few minutes, does the screen go dark?" If it does, that's a bug (find it on the phone: `wakelock_plus` on One UI, the counting in `ScreenAwake`), fixed in 1c4. Then a **Cook mode switch** on the recipe page (in the app bar or by the servings) that keeps the screen on while on: *ask* whether it should start on (as now; recommended, since the owner cooks from the page) or off, and whether it stays as the owner left it for the next recipe. The step-by-step page now in ⋮ → Cook mode would be renamed "Step by step" so the two don't share a name.
- **Item 3 → 1f, proposed earlier than before:** right after 1d2, ahead of 1c3 and 1h, since the owner cooks every day and asked twice. As D-010 specifies, plus: the timer bar opens the timers screen from any tab, and a recipe's Timer button and step labels start named timers ("Chili: simmer"). The notification service it needs is shared with 1e's prep and thaw reminders: design it for both (CLAUDE.md).
- **Item 4 → a later sub-phase, "Month calendar and history"** (with Phase 3, which records what was cooked and eaten): a month grid on the Plan tab (a switch between the period view and the month), dots on days with meals, a tap opens that day's meals, past days included (made, skipped, planned but not marked).
- **Item 5:** Phase 5 as planned; nothing now.
- **Item 6:** nothing new; tell the owner what 1c2 does (above) and ask whether they saw a meal planned with food that would have gone off. If so, that's a bug or a missing rule in `shelf_life.dart` (ask which recipe and day).

**Proposed order now** (replaces D-052's; ask the owner once): **1c4** (D-052 items 7, 1, 3, 4, 5's time and dish parts; plus a screen-on fix if item 2 is a bug) → **1d2** (shop for recipes, from the recipe page and the Library; schema v5) → **1f** (timers and the cook mode switch) → **1c3** (sides, desserts, drinks) → **1h** (cost and nutrition estimates, their settings, daily targets) → **1e** (prep and thaw reminders) → **1g** (backup) → Phase 2 → Phase 3 with the month calendar and history → … → Phase 5 sharing.
**Why:** the owner's asks, in the order that removes daily friction first (planning, shopping, cooking), with the big data work (nutrition, pantry) after.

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
