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
**"Android only" is over: D-470** (an iPhone version for the owner's family).
**Decision:** Build with Flutter/Dart for Android (Samsung Galaxy S25 FE). Only the `android` platform folder is created.
**Why:** Flutter 3.38.7, Java 17 and Android SDK 36 were already installed and are proven on this PC by the Reminders app. A single codebase can add iOS later, which matters once friends share recipes (D-005). Mature packages exist for local DB, OCR, notifications and calendars.
**Rejected:** native Kotlin/Compose (Android only; an iPhone version would mean a rewrite).
**Revisit if:** a needed Android feature has no workable Flutter plugin.

## D-002 (2026-12-14) Local-first: everything stored on the phone
**Superseded in part by D-270:** what's shared (a group's calendar and list, recipes and plans for friends or everyone) goes online through Supabase (D-271); everything else stays on the phone.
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
- State: `flutter_riverpod`. Navigation: `go_router`, with bottom tabs Plan · Library · Shopping · Pantry · More. *(Boards takes Pantry's place, and Pantry is a tab in Shopping: D-321.)*
- UI: Material 3 with the wallpaper colors through `dynamic_color`, **pinned to 1.8.1** (L-008), and `table_calendar`. *(Wallpaper colors are now only the look Original's: D-430.)*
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
**Superseded in part by D-380:** cook mode is gone from the ⋮ menu too.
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
**Superseded in part by D-455:** a meal already made needs nothing from the list any more.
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
**Superseded in part by D-380:** ⋮ → Cook mode is gone; the screen still stays on.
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
**The switch's look and place superseded by D-450** (2026-12-30): two icons at the right of the bar, not words beside the title. The rest stands.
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

## D-102 (2026-12-20) Weight, its daily reminder and graphs (3c): a page in More, lb or kg, 7:30 am, targets worked out
**The owner** (session "Graphs and weights", 2026-12-20): "do graphs and weight now". Their answers (AskUserQuestion, as scenes, D-063 questions 4 to 6):
- **Unit:** "select unit": the owner picks pounds or kilograms in the app (default pounds; the choice sits on the weight sheet and the page).
- **Reminder:** 7:30 am, changeable.
- **Graphs:** a page in More ("Weight and graphs"), not a third view on the Plan tab. The day picked in Plan → Month also shows that day's weight (said in the question).
- **Targets:** the app works them out (height, age, sex, activity, goal), labelled an estimate, and they can be changed.
**Decision** (the rules above are the owner's; the rest is Claude's; branch `phase-3c-weight-graphs`, from `phase-3b-month-calendar` at `3734945`, in `b:\Personal\Meal-Plan_Repo`):
- **Data: schema v9**, one table `weight_log` (`SyncedRow`, rows `WeightRow`; the domain has `WeighIn`): `day`, `grams` (an int: D-020's permanent units, so the unit setting never touches stored data), `source` (`app` or `notification`). **One weigh-in a day:** typing another the same day replaces it (the old row soft-deleted, so Undo brings it back). The settings live in `app_settings` (they belong to this phone and are never shared, D-063): `weight_unit` (`lb`/`kg`), `weigh_in_at` (minutes from midnight, or `off`; absent = 7:30 am), `body_profile` (JSON: height in cm, birth year, sex, activity, goal, and the owner's own calories and protein if typed).
- **The reminder:** "Weigh-in · Type today's weight, in lb. Skipping a day is fine." with an **Enter weight** button that takes the number **inside the notification** (`AndroidNotificationActionInput`). It runs in the notification plugin's own engine (as the timers' buttons, `lib/services/notification_buttons.dart` → `weigh_in_buttons.dart`): it opens its own connection to the database file, saves, shows "Saved: 172.4 lb" for a few seconds (or the reminder again with "Couldn't read “abc”"), schedules the next days, and tells the app through the timers' port (`IsolateNameServer`), which re-reads the table (`markTablesUpdated`). The app's own database connection is unchanged (`shareAcrossIsolates` was rejected: it would change how the app opens all its data).
  - Scheduled one day at a time for the next 14 days (exact moments, as the meal reminders; no repeating alarm, which would need the phone's time zone database), worked out again when the app opens or comes back, when a weigh-in is saved, and after each answer in the notification, so answering keeps it going. **None on a day that already has a weigh-in.** Ids `0x03000000` + the day's number (timers are `0x01…`, the ring service `0x02000000`, meal reminders `0x40000000` up). Channel `weigh_in`, default importance. A tap on the notification itself opens the Weight page.
  - The typed text: "172.4", "172,4", "172.4 lb", "78 kg" (a unit typed wins over the setting); anything outside 25–350 kg isn't saved.
- **The trend:** each weigh-in pulls the trend 10% of the way towards it per day since the last one (the usual exponentially smoothed average, `1 − 0.9^days`). The headline is the trend, with that day's weight under it, and the change a week from a least-squares line through the last 4 weeks' weigh-ins (at least 3 weigh-ins over at least 7 days): "−0.4 lb a week over the last 4 weeks", "Steady" under 0.1 lb (45 g) a week. No streaks, no colours for up or down.
- **The page (More → Weight and graphs, route `/weight`):** the weight card (trend, change, a chart of dots and the trend line, **Month | 3 months | Year | All**, "Add today's weight" or "Today: 172.4 lb"); **Calories** and **Protein** cards, a bar a day for one week (Sunday to Saturday, as the calendar; ‹ › to page; days with nothing eaten have no bar and don't count in the average) with the target as a dashed line; the weigh-ins, newest first (tap to change, swipe to delete with Undo); then **Settings**: unit, the daily reminder (on/off and its time), "Notifications are off" with Turn on, and **Targets**. Charts are drawn with `CustomPaint` (no chart package: nothing native to add, and full control of the look).
- **Targets (`lib/domain/body/targets.dart`):** Mifflin–St Jeor (10 × kg + 6.25 × cm − 5 × age, +5 for men, −161 for women) × activity (mostly sitting 1.2, on your feet some 1.375, exercise 3–5 days 1.55, very active 1.725); lose −500 kcal, keep 0, gain +300; never below 1,500 (men) or 1,200 (women); rounded to 50 kcal. Protein 1.6 g per kg to lose or gain, 1.2 g to keep, rounded to 5 g. The weight is the latest trend. Or the owner's own numbers. Shown as "≈ 2,100 kcal · 130 g protein a day, an estimate". The Month view's day card adds "of ≈ 2,100" when there's a target, never a warning.
- **Month view:** the picked day shows "Weight 172.4 lb" (tap to change) or "+ Weight" on today and past days.
**Why:** the owner's answers; the trend keeps normal water swings from looking like gains (D-063); typing into the notification makes a weigh-in one step.
**Rejected:** a third Plan view (the owner chose More); a chart package (see above); a repeating daily alarm (time zones); several weigh-ins a day (the trend wants one; the last one typed is kept).
**Revisit if:** the owner wants Health Connect (a smart scale or watch), other measures (waist, steps), the graphs somewhere else, or the planner aiming at the targets (1h part 2).

## D-103 (2026-12-21) Line graphs for weight, calories, protein, fat and carbs, under one time switch; fat and carb targets
**The owner** (session "Line graphs for macros, calories, weight", 2026-12-21): "i want the graphs to be line graphs, not bar graphs, and there needs to be some for all macros (protein, fats, carbs) as well as calories and weight. so i guess that means setting targets for these as well". Asked (as a scene) how far back the charts should look, they chose **one switch for all** charts: Week | Month | 3 months | Year.
**Decision** (amends D-102; the rest is Claude's; on `phase-3c-weight-graphs`):
- **One switch** (`GraphRange` in `lib/domain/body/series.dart`: Week 7 days, Month 30, 3 mo 91, Year 365, each ending today) at the top of More → Weight and graphs, for every chart. D-102's weight-only Month | 3 months | Year | All switch and the calories/protein week ‹ › are gone ("All" too: Year covers everything so far).
- **Charts, in order:** Weight (unchanged: a dot for each weigh-in, the trend as the line), then **Calories, Protein, Fat, Carbs**, each a line chart (`DayLineChart`, `CustomPaint`, no package, as D-102) from 0, the target as a dashed line named "Target".
  - A point a day for Week and Month; **a point a week for 3 months and a year** (that Sunday-to-Saturday week's average over its days that have a number, placed in the middle of its days on the chart), so a year isn't 365 zigzags. `seriesPoints`.
  - **Days with nothing eaten break the line** and don't count in "Average … a day" (as D-102's empty bars). A day without that number (a fat-less log) is the same for that chart only.
  - Dots on the points while there are 31 or fewer (a month of days, 3 months of weeks); always on a point with no neighbour.
  - **A tap picks the nearest point, and the same day on every food chart** ("Sun 20 Dec · 75 g fat"; a week: "13–19 Dec · ≈ 750 kcal a day"). The weight chart keeps its own pick.
- **Targets (`targets.dart`):** worked out, **fat = 30% of the calories ÷ 9**, **carbs = (calories − 4 × protein − 9 × fat) ÷ 4**, both rounded to 5 g, carbs never below 0 (e.g. 2,150 kcal, 95 g protein → 70 g fat, 285 g carbs). "Use my own numbers" has Calories, Protein, **Fat, Carbs**; a blank one means no target there (`BodyProfile.ownFat`/`ownCarbs`, in the same `body_profile` JSON: older saves read as blank). `targetsText` lists all four, each number held to its unit by no-break spaces (L-114); the Month view's "Target …" line shows them too.
**Why:** the owner's words and choice; a line shows a direction over weeks better than bars; weekly points keep long spans readable; one shared pick lets a day be compared across the macros.
**Rejected:** a switch per chart, or weight and food apart (the owner chose one); bars; one chart with all three macros on it (their targets differ, and four lines on 384 dp are hard to tell apart); daily points over a year.
**Revisit if:** the owner wants the macros together, percentages instead of grams, other splits (e.g. a lower-carb goal), or the weight chart's dots joined.

## D-104 (2026-12-21) Adding an ingredient by hand: a "+" pop-up with suggestions and nutrition, and the owner's own ingredients (schema v10)
**The owner** (session "Recipe ingredient entry with nutrition autofill", 2026-12-21): "when adding ingredients to recipe by hand, i want to hit plus button to add ingredient. then it should pop up and ask for amount and name of ingredient. can select ingredient from list of previous ingredients and will autofill nutrition information based on that ingredient. or if your ingredient is not in that list, you can add it, along with nutrition informtion at a given amount". Asked (as scenes): **the ingredients become a list with a "+"** (each row tappable, swipe to remove; "Type or paste several" still opens the old box), and **an own ingredient can have a price, optional** ("$5.99 for 6 bars").
**Decision** (the rest is Claude's; branch `phase-1i-ingredient-picker`, from `phase-3c-weight-graphs` at `06ebf7f`):
- **The editor's text box stays the source of truth** (one line per ingredient, as saved since 1a): the list shows its parsed lines, the pop-up writes a line ("2 cups flour, sifted"), editing a row rewrites that line, removing deletes it. Saving, ids (`_keepIds`) and unsaved-change checks are unchanged.
- **The pop-up** (`showAppSheet`): Amount ("2 cups") and Name in a row, a Note, Optional; suggestions under the name as it's typed: the owner's own ingredients first, then names used in their recipes, then the app's 272 foods; each says what it counts as. Below, what that amount comes to ("≈ 280 kcal · 24 g protein · 18 g fat · 2 g carbs · ≈ $1.10"), worked out by 1h's estimator. A name nothing matches: "No nutrition for …" and **"Add its nutrition"**. "Add another" keeps the pop-up open for the next one; "Add" closes it.
- **Own ingredients** (`own_foods`, schema **v10**, `SyncedRow`): name, the amount the numbers are for as typed ("1 bar", "2 tbsp (32 g)", "100 g"), calories, protein, fat, carbs, and an optional price for an amount ("$5.99" for "6 bars"; blank = the same amount as the nutrition). They become a `Food` (`OwnFood.toFood`, `lib/domain/nutrition/own_food.dart`) that the matcher checks **before the table's** at the same phrase length (`useOwnFoods` in `food_match.dart`), so recipes, the shopping total, the food log and the pantry all count them. Grams: a weight written beside the amount wins; a weight unit is itself; a volume counts 1 ml as 1 g (a guess, used only between volumes and weights); a count ("1 bar") with no weight is taken as 100 g each, so only counts of it are right. No price → `Food.priced` false: costs nothing in a recipe's estimate, and "not priced" on the shopping list.
- **More → My ingredients:** the list; tap to change, swipe to delete with Undo.
**Why:** the owner's words; keeping the text as the data means no change to how recipes are stored or imported.
**Rejected:** storing a food id on each ingredient line (the name already decides the food everywhere else; a schema change for every recipe); putting nutrition on the `ingredients` table (every typed name gets a row there; own ingredients are chosen on purpose).
**Revisit if:** the owner wants to reorder rows by dragging, barcodes or label photos (D-063), or to change the app's own foods' numbers.
**After the emulator check (same session):** the price boxes have labels ("Price", "For how much", hint "blank: 1 bar") instead of hints that looked filled in; "≈" is held to the amount with a no-break space (L-114); an own ingredient by the typed name says "Your ingredient" (else "Counted as … (yours)"); the pop-up's nutrition line has a visible background; More's row has an egg icon. A suggestion shows only what it counts as, not its numbers: the numbers show once it's picked, for the amount typed.

## D-105 (2026-12-21) Meal parts and meal formulas: the plan (meal formulas built as D-415)
**The owner**, while D-104 was being built: "in calendar, if no meal planned for day, can add "ingredients" so you can track nutrition. can this be similar to adding ingredients to recipe? with exception of you can add "combinations" like milk and cereal or pb&j sandwich... can we add tags for these "comibinations" in library so we can easily construct calendar or even meals from them". Then, asked whether the planner should pick these on its own: "i want to add functionality where you can construct a meal from combo ingredients. for instance, for lunch, i often eat a sandwhich, but not always the same type of sandwhich. and the sides are not always the same either (sometimes chips, sometimes yogurt, etc.) ... you create a meal consisting of a sandwich combo, but you dont specify the type of sandwich, and say 3 lunch sides ... could pick any of your current sides assuming they dont overlap (chips, cheese stick, and raisins, but not chips chips and chips) ... dinners ill often have chicken, some sort of grain, and canned goods. chicken will get one of a number of seasonings i like, grain can be butter toast, rice, etc, cans can be beans, veggies, potatos, etc... so generating a meal generates one randomly from these subsets".
**Their answers** (AskUserQuestion, as scenes):
- The calendar's "+" on a meal with nothing planned uses D-104's pop-up; what's added there can be saved, named, as a small food with ingredients and no steps. **Called "Meal part" for now** ("still dont know what to name"); "Combo" isn't clear to them. **The Library gets a view of its own for meal parts** (apart from recipes).
- **The choices come from Library tags:** chips, cheese stick, raisins and yogurt are each a meal part tagged "Lunch side"; turkey sandwich and PB&J are tagged "Sandwich".
- **A meal built from parts is a "Meal formula"**: e.g. "Sandwich lunch" = 1 Sandwich + 3 Lunch side (no repeats within the meal); "Chicken dinner" = chicken + 1 Seasoning + 1 Grain + 1 Canned.
- **The planner mixes formulas in**, like recipes for their meal ("Another suggestion" re-rolls the parts); Adjust can make a meal use only formulas.
**Order:** D-104 first (on the phone for a try), then the calendar's pop-up and meal parts, then meal formulas and the planner. Each gets its own decision with the details when it's built.
**Changed by D-107:** meal parts are plain recipes now (no view of their own); meal formulas still pick by Library tag, from recipes.

## D-106 (2026-12-21) Meal parts (1j): recipes of their own kind, a Library view, and the calendar's "+" like the ingredient pop-up (schema v11)
**Superseded in part by D-107:** no more meal parts (the kind, the Library view, the editor and page modes); the calendar's "+" stays as built, with "Save as a recipe".
**The owner** (session "Meal parts", after trying 1i: "Works for now. Let's do meal parts now"). D-105 has their answers; this is how it's built (Claude's details; on `phase-1i-ingredient-picker`, which this session was given to work on, so 1j continues that branch rather than getting its own).
- **Data: schema v11**, one column `recipes.kind` (`RecipeKind`: `recipe` | `part`, default `recipe`). A meal part is a recipe row with ingredients, servings (1 for a new one), tags, photo, notes and nutrition, and no steps, times, ways to cook, advance prep or storage. Everything that reads recipes for a recipe's sake filters by kind: the Library's view, the planner (`plannerRecipes`: parts never planned on their own until meal formulas), the Plan's pickers (`recipeSearchProvider`). Names are one namespace for both kinds (D-027's duplicate check covers both).
- Details of the Library view, the editor, the page and the calendar's sheet: written as built (below).
- **Library:** the app bar's title is a **Recipes | Meal parts** switch (`_KindSwitch`, `LibraryFilterNotifier.view`: a clean search and filters). The Meal parts view: search "meal parts or ingredients", chips Favorites, Meal and Tags (no Time), tiles show kcal · protein (`partNutritionText`), an empty state that explains meal parts with "New meal part"; the "+" opens a new meal part straight away (`Paths.newPart` = `/part/new`).
- **Editor** (`RecipeEditorScreen(kind: RecipeKind.part)`; an edit keeps its kind): "New/Edit meal part", "Meal part name" (hint "PB&J sandwich"), a new one makes 1; photo, Makes, Ingredients, tags Meal and Other, Description and notes, Nutrition and cost only. No effort, times, steps, cooking methods, advance prep, storage, tools.
- **Page:** no Add to plan, Timer, Steps or Cook mode; "Meal part deleted".
- **Calendar "+"** (`showAddFoodSheet`, `AddFoodSheet`): an **Amount** box and **What did you eat?**, as in D-104's pop-up. Typing shows what it comes to (estimated), or "No nutrition" with **Type its numbers** / **Add its nutrition** (own ingredient sheet); food names suggested under it fill the box. Meal parts (all, with nothing typed), recipes and recents: **one tap adds and closes** (the amount is servings), the ⊕ on a row adds and keeps the sheet open. **Add another** (also the keyboard's Enter) adds the typed line and keeps it open; the added things show as chips (✕ takes one out). **Save as a meal part** shows with 2 or more added, all typed: asks a name, makes a meal part (1 serving) with those lines as its ingredients, and the log gets the part in their place. One snack when the sheet closes, however it closes (`AddedFoods.report`): "Added X to today's lunch" / "X and Y" / "3 foods", with Undo for all.
- Not built yet (next): meal formulas and the planner (D-105); tagging a saved part with its meal.
**After the emulator check (session "Meal parts" 2, 2026-12-21):** the calendar's "+" opens **without the keyboard** (it squeezed the sheet so the meal parts, the one-tap choices, were hidden; tap the box to type); the Amount box is 112 dp like the ingredient pop-up's (84 cut "Amount" to "Amo…"); the name box keeps the keyboard after "Add another" and after the keyboard's Enter (L-118); "Save as a meal part" has a line of its own above the buttons (beside them it wrapped into four lines); "≈" and the price stay together (`holdUnits` in `money.dart`, shared with the ingredient pop-up, L-114); no "PB&J sandwich" hint that looked filled in (the editor's name box has none, like a recipe's; the name dialog says "A name, like “PB&J sandwich”"); an entry of a meal part says "Open meal part"; the helper under the name box is "2 eggs · 1 cup milk · 1 apple" (the longer one was cut off).

## D-107 (2026-12-21) No more meal parts: a sandwich is a recipe like any other (schema v12)
**The owner** (session "Mealparts tab removal", the same day 1j went on the phone): "i changed my mind. making a recipe for a sandwich is no different than any other recipe. have mealparts tab is redundant." This reverses D-106's split; the owner asked for it, so no question was needed.
**Decision** (on `phase-1i-ingredient-picker`):
- **Schema v12 drops `recipes.kind`** (`ALTER TABLE recipes DROP COLUMN kind`, plain SQL, L-119). A row that was a meal part is a recipe from then on: in the Library, the planner, the pickers, with its ingredients, tags and log entries as they were. `RecipeKind` is gone.
- **Library, editor, recipe page, router, providers, planner:** back to how they were before 1j (`de119c0`): one Library titled "Recipes", one editor (steps, times and the rest are optional, as before), every recipe page has Add to plan, Timer and Steps. `/part/new` is gone.
- **The calendar's "+"** keeps D-106's layout (Amount, What did you eat?, Add another, one tap on yesterday's meal or a recent food), but has no "Your meal parts" list; recipes show once something is typed ("Your recipes"). **"Save as a meal part" is "Save as a recipe"**: the typed foods become a recipe (1 serving, no steps) and the log gets it in their place. Once eaten, it's one tap under Recent. An entry's button always says "Open recipe".
- `RecipeCard.kcal` stays (the calendar's recipe rows show it).
- **Meal formulas (D-105)** are unchanged in idea: a formula picks by Library tag ("Sandwich", "Lunch side"), now among recipes.
**Why:** the owner's words; one kind of thing is less to learn and less to choose between.
**Known effect:** a small recipe (a PB&J, chips) can now be planned on its own by "Plan meals", like any recipe with its meal tag. If the owner wants such things kept out of plans until meal formulas exist, the editor's "Tools and planning" → "Let the planner pick it" switch (`autoPlan`) already does that, per recipe.
**Revisit if:** the owner wants small foods kept apart again in some other way (a tag filter, a "quick" chip) once meal formulas are built.

## D-108 (2026-12-21) Single items (chips, a banana, yogurt): kept in My ingredients, planned as sides and, if Adjust allows, as a whole meal (built in 1m, schema v14)
*(On screen a single item is a "simple food" since D-405.)*
**The owner** (session "Single items as sides", 2026-12-21, after 1c3 part 1, D-115): "for pick sides, can we make it so in addition to recipes we can also pick, like, single items (kinda like ingredients). like if i want to pick chips as a side, that wouldnt be a recipe ... we need an amount and an estimate nutrition information for a given amount... maybe we can have a sides/single item meal item section? maybe another view in library?"
**Their answers** (AskUserQuestion, as scenes with Chips 1 bag (28 g) 150 kcal $0.60, Banana, Yogurt, Wed 23 Dec):
- **Where they live: More → My ingredients** (D-104's own ingredients, which already hold a name, the amount the numbers are for, nutrition and an optional price), not a Library view. Picked over "Library: Recipes | Single items" and "mixed in with recipes, marked Item".
- **Each one says which meals it goes with** (Breakfast, Lunch, Dinner, Snack): "i want to be able to specify what meal it should go with".
- **A meal can be made only of single items**: "a breakfast for instance could compose completely of single meal items... the most important thing is whether nutrition targets are hit i guess... maybe we could add an option in adjust with the meal (breakfast, lunch, etc.) that states whether main dish should come from recipe or can come from single items".
**Decision so far:**
- An own ingredient gets **which meals a plan may use it for** (none = never planned, the default, so existing own ingredients stay out of plans). Chips ticked Lunch can be added as a lunch side; it also shows in a recipe's "Pick sides" (D-115) so it can be listed in "Goes with".
- **Adjust, per meal: the main dish comes from recipes only (default), or may be single items** (wording to be settled with the owner when built). The Adjust part belongs with "Per-meal planning options" (D-110–D-114).
- A planned single item goes onto the shopping list by its amount ("1 bag chips"), counts in the day's nutrition and in the pantry like any ingredient line.
- **How it's stored is Claude's choice when built.** Candidates: a `meals` column on `own_foods` with the planner's dish able to name an own food; or a hidden one-line recipe made for each plannable item (fewer changes to the planner, shopping list and calendar, but a second place for one thing). Pick whichever keeps the planned-meal model of "Per-meal planning options" simplest once it exists.
**How many items in a meal of single items** (the owner, same session: "plan adds items until target hit. can set number, which overrieds the target thing"): **by default the plan adds items until the meal reaches about its share of the day's calorie target** (D-102's worked-out target; the meal's share is Claude's detail when built), **and a number of items can be set, which overrides the target.** (Asked with Wed 23 Dec, breakfast ≈ 500 kcal: Banana 105 + Yogurt 150 + Granola bar 190.)
**The planner as a whole aims at the targets:** asked, the owner said yes, for every meal: see **D-109**.
**Order:** after 1c3 part 1 (`phase-1l-sides`) and "Per-meal planning options" (`phase-1k-meal-settings`) are merged, since it builds on both.
**Why:** the owner's answers; own ingredients already carry exactly what a single item needs (an amount and its nutrition), so nothing new has to be typed or learned.
**Rejected:** a Library view for single items (the owner chose My ingredients; D-107 dropped a similar view as redundant); making the owner write a one-step recipe for chips.
**As built (1m, branch `phase-1m-single-items`, `685a585`, schema v14; Claude's choices where the owner left them open):**
- **Storage: a hidden one-line recipe for every own ingredient** (`recipes.own_food_id`), written and kept in step by `OwnFoodRepository.publish()` → `_syncItems` (rename, new numbers, delete and restore; skipped when nothing changed). The plan, calendar, shopping list, pantry and nutrition already work with recipes, so nothing else needed a second path. These recipes are left out of the Library, its count, the same-name check and the ingredient suggestions. Their one line is structured from the own food's amount: "1 bag Chips", so the shopping list adds it to the same ingredient elsewhere (Banana + Banana bread's bananas → "Bananas 8"). `own_foods.meals` holds the ticked meals (MealSlot names, comma-joined; '' = never planned).
- **My ingredients → an ingredient's sheet:** "Plan it as a single item" with a chip per meal (Breakfast, Brunch, Lunch, Dinner, Snack); the list says "Planned for lunch and snack".
- **A planned item's page** (tap it on the Plan tab or a recipe's "Goes with"): "A single item from My ingredients", one serving, its nutrition, the meals it's planned for, "Change it" (the ingredient's sheet).
- **Pick sides:** a "Single items" section lists every own ingredient, ticked or not. As a side, an item is planned at the meals it's ticked for, or with a recipe that lists it in "Goes with" at any meal.
- **Adjust → a meal's sheet:** "Main dish from: A recipe | Either | Single items" (shown when the meal has a main); with Either or Single items, "Fill to calories" or a number from 1 to 6. **Either** is a coin toss per meal between a recipe and items, and falls back to a recipe when no item fits. **Single items** with no item ticked for that meal warns ("No single items fit breakfast on Wed 23 Dec.") and leaves the meal empty rather than slipping in a recipe. An items meal never feeds leftovers; it still gets the meal's sides, desserts and drinks.
- **Filling to calories:** the meal's share of the day's calorie target (breakfast 25 %, brunch 35 %, lunch 30 %, dinner 35 %, snack 10 %); items are added while the meal is under 90 % of it, and once one is in, no item bigger than 1.25 × what's left; at most 6. No targets set: 2 items. Each pick is weighted toward the calories still wanted (D-109's `targetFit`).
- **The result screen:** items read "Breakfast · Item"; a dish's sheet offers "Another item" (or "No other item fits today's breakfast").

## D-109 (2026-12-21) When targets are set, the planner aims to get close to them, for every meal (built in 1m)
**The owner** (session "Single items as sides", asked after D-108 whether the planner should aim at the targets only for meals of single items or for every meal, with the scene "Wed 23 Dec: it wouldn't pick a heavy pasta dinner if lunch was already big"): "if targets are set, it should always aim to get close (not excat -- that would be hard)".
**Decision so far:**
- **When the owner has targets** (D-102: worked out from their body profile, or their own numbers; D-103 adds fat and carbs), **"Plan meals" prefers choices that bring each day close to them**, for recipes as well as single items (D-108). **Close, not exact**: variety, the meal tags, leave-outs, time, effort and the owner's other rules still come first; the targets steer among what's allowed. No targets set: the planner works as now.
- A meal of single items fills to its share of the day's calories unless a number of items is set (D-108).
- This is D-102's "Revisit if … the planner aiming at the targets (1h part 2)".
**Claude's details when built:** what "close" means (e.g. within about 10% of calories, protein at least near its target), which targets count and how much (calories and protein first), how servings and the number of people come in (the targets are for the owner, one person), how the existing logged food of a day counts, and what the plan shows (e.g. "≈ 2,050 of 2,100 kcal" on a day). Recipes without nutrition: counted as unknown, never as zero. Ask the owner as a scene if any of these turns into a product choice.
**Order:** with or after D-108, on top of "Per-meal planning options" (D-110–D-114), which reworks the planned meal.
**Why:** the owner's words.
**As built (1m, with D-108):**
- **Every pick is weighted by how close it brings the meal to what's wanted** (`targetFit` in `planner.dart`): mains, sides, desserts, drinks and single items. What's wanted for a dish = the day's target × the meal's share (as in D-108) × the dish's share (main or item 1, side or dessert 0.3, drink 0.1), less what the day already has (kept and locked meals, leftovers, dishes already chosen). The weight is log-normal on the ratio of the dish's calories to that (spread 0.35), so near is likely and far isn't ruled out; protein only lowers the weight when it falls short (spread 0.7). A recipe without nutrition gets 0.5, never counted as zero. Calories and protein only; fat and carbs don't steer yet. Per person: a serving's numbers (the targets are the owner's).
- **Targets** are D-102's: the owner's own numbers, or worked out from the profile and the weight trend (`loadPlanTargets`, read from the repositories, not a paused StreamProvider, L-028). No targets: weights are all 1, so plans are as before. The food log isn't counted (plans are for days ahead).
- **"Another suggestion"** weighs the same way, counting the day's other meals.
- **The result screen** shows under each day "≈ 1,640 of 2,450 kcal · 42 of 95 g protein", plus "· 2 dishes not counted" for dishes without nutrition. The Plan tab doesn't show it (yet).

## D-110 (2026-12-21) Settings for each meal: dishes, people, time, effort, Must include, Leave out, leftovers; Brunch (1k)
**The owner** (session "Per-meal planning options"): "when planning a meal, i want the ability to, for each meal (lunch, dinner, breakfast, brunch, etc.) the ability to specify number of entrees/sides/desserts, etc., prep/cook/total time, number of people served, must include, leave out, leftovers, etc." Their answers (AskUserQuestion, as scenes):
- **Each meal once, then change one day:** set lunch and dinner once for every day; with "Each day on its own", tap Tue 22 Dec to change only that day's dinner (3 people). (The first wording, "cards… then days", got "clarify question", L-046.)
- **Sides** are another session's ("Recipe side pairing suggestions", D-115 on): each recipe gets a suggested number of sides and a "Goes with" list (recipes and tags) with an "Only these sides" tick; Adjust offers "each recipe's suggested number" or a number, and "from each recipe's list" or "purely random". That session writes `pickSides` (`lib/domain/planner/sides.dart`); this one puts the choices on the meal and calls it.
- **Brunch is a meal** like the others (turned on for the days you want it), not a replacement of breakfast and lunch, and not meals of your own naming.
- **Leftovers on a meal:** all four: "Cook extra for later", "Eat leftovers here", "Never leftovers here", and how many days later.
**Decision** (the asks and answers are the owner's; the rest is Claude's, on `phase-1k-meal-settings`; the owner can overrule any):
- **Three levels, the nearest wins:** the plan's own settings ("Every meal": People, Time, Effort, Leave out, Must include, as D-057) → **each meal on every day** (`PlanSettings.mealRules`, a `MealRule` per `MealSlot`) → **one day's meal** (`DayRule.mealRules`, only with "Each day on its own"). In a `MealRule`, null = "as above", as in D-062; a meal's Leave out **replaces** the one above whole (its sheet opens showing what applies). `PlanSettings.askAt(day, slot)` gives what applies to one meal (`MealAsk`).
- **A day keeps only what's about the day:** its meals, its Must include ("once that day") and "Every Monday". Its People, Time, Effort and Leave out move into its meals: old JSON with a day-wide value reads as that value on each of the day's meals (`DayRule.fromJson`), so old presets plan the same. The day's "Lunch from leftovers" chips (D-046) become that meal's "Eat leftovers here".
- **Must include** on a meal: once on that meal ("Chili for a dinner") (**amended by D-120: on every such meal**); on one day's meal: that meal that day. As in D-062, the plan's and every-day meals' lists apply with "All days at once", the days' with "Each day on its own"; never both.
- **Dishes** (`Dishes`): Mains (1 by default; 0–3), Sides (each recipe's suggested number, or 0–3; from its list or at random: the other session's rules), Desserts and Drinks (0 by default; 0–3), picked at random among recipes whose course tags are Dessert / Drink, never the same twice in a meal. A meal with no dishes at all isn't planned. **Every dish must fit the meal's time and effort limits on its own** (they're cooked side by side; a meal's time is its longest dish, as D-091 already counts it). Dishes are rows of the same meal (`planned_meals.position`, which exists already): no schema change. The plan's result screen shows each dish with its own menu.
- **Leftovers** (`MealLeftovers`), on a meal's sheet: **As usual** (the plan's Leftovers rule, D-030), **Cook extra for** a meal *n* days later (1–3: "next day's lunch"), **Eat leftovers here** (from an earlier lunch, brunch or dinner at most *n* days before, 1–3; D-046's rule), **Never** (always cooked fresh, never makes extra). A leftovers meal gets leftovers of every dish of the meal it comes from; each is cooked for both meals' people (D-062).
- **Brunch** (`MealSlot.brunch`, between breakfast and lunch, usual time 11:00): off by default. Recipes tagged Brunch, Breakfast or Lunch fit it.
- **The screens:** Adjust's Meals chips become **one row per meal** with a tick (planned or not) and a summary ("2 people · up to 45 min · 1 main + 2 sides"); tapping a row opens **the meal's sheet**: Dishes, People, Time, Effort, Leftovers, Must include, Leave out. A day's sheet (Each day on its own) has the same rows for that day, its Must include and "Every Monday".
**Why:** the owner's ask and answers. One chain (plan → meal → day's meal) means every setting has one place it comes from, and each sheet can show exactly what applies.
**Rejected:** day-wide People/Time/Effort/Leave out next to meal rules (a day's "People" would be ambiguous when lunch is for 1 and dinner for 2); a dish's time added up across the meal (most sides cook while the main does); a `course` column on `planned_meals` (the plan only needs it until it's saved).
**Revisit if:** the owner wants a day-wide setting back ("Tue 22: everything for 3"), meals of their own naming, or a meal's time to add its dishes up.
**After the emulator check (same session, 2026-12-21):** "Cook extra for" a meal that isn't ticked (dinner → the next day's lunch, lunch off) now plans that meal anyway, eaten from the leftovers only; it stays off when nothing was cooked for it (Claude's call: that's what the sheet's "the next day's lunch is its leftovers" promises). A side, dessert or drink that spoils is warned about as itself ("No dessert that keeps fits dinner on Fri 25 Dec. …"), not as the meal. The result screen draws a thin line between meals within a day.

## D-115 (2026-12-21) Sides that go with a recipe (1c3, part 1): "Goes with", a suggested number of sides, "Only these sides" (schema v13)
*(On screen "Goes with" is "Suggested sides" since D-405.)*
**The owner** (session "Recipe side pairing suggestions"): "in the library when clicking on a recipe, i want there to be an option to list what sides/other recipes can potentially go with the meal so when the plan is picking a meal and selects that entree for example, it knows what sides ought to go with it", then "and there can be an option associated with that meal that when checked restricts sides to those in that list". This is D-039 item 3 (1c3), which D-035 left for later ("Revisit if … wants sides suggested with a main").
**Their answers** (AskUserQuestion, as scenes with Chicken Parmesan, Garlic bread, Caesar salad, Mashed potatoes, Tacos):
- **How many sides:** a suggested number on each recipe, **default none (0)**; Adjust can use each recipe's number or override it with one of its own (the Adjust part belongs to "Per-meal planning options", D-110–D-114).
- **The list holds recipes and tags** ("anything tagged Veggie" as well as "Garlic bread").
- **Not ticked:** **mostly the list, now and then another side**, for variety.
- **Ticked, with Adjust on "purely random sides": the tick wins**, only the list.
- **Adjust** (theirs, built by the other session): "use each recipe's suggested number" or a custom number; "sides from each recipe's list" or "purely random sides".
**Decision** (the rest is Claude's; branch `phase-1l-sides`, worktree `B:\Personal\Meal-Plan_sides`, from `phase-1i-ingredient-picker` at `9d083fd`):
- **Data: schema v13.** `recipes.side_count` (0–`maxSides` = 6) and `recipes.only_listed_sides`; table `recipe_sides` (a `RecipeChild`: `side_recipe_id` or `side_tag_id`, one of them), replaced on every save like the other parts (D-018). `RecipeDraft.sideCount`, `onlyListedSides`, `goesWith` (`SideDraft.recipe`/`.tag`). A save keeps each line once and never the recipe itself.
- **Deleted sides:** rows pointing at a deleted recipe or tag stay (Undo brings them back, as a deleted tag's recipe links do, D-031); the page, the sheet and the planner skip them; every save keeps them (`RecipeDetail.sides` holds all rows, `goesWith` the live ones with names).
- **Where it's set: the recipe page only**, a "Goes with" section under Add to plan / Timer, with a summary ("No sides yet." / "Plans add 2 sides with it, only from these." / "…mostly from these." / "…: any side.") and the list as chips (a recipe opens it; a tag reads "Any Veggie"). **Not shown on a side, sauce, dessert, drink or appetizer** (`isSideOnly`, D-035): they never lead a meal. **"Pick sides"** (not "Edit": the ⋮ menu has Edit for the whole recipe) opens a sheet: "Sides a plan adds" − None/1/2… +; "Side recipes" (every recipe with the course tag Side, as chips; listed non-sides first); "Kinds of side" (the tags those side recipes have, without meal tags and Side itself; "Any …"); "Another recipe" search (any recipe, 5 results); "Only these sides" (off while the list is empty). **Picking the first side of a recipe with None makes it 1** (picking a side means wanting one). **Saved when the sheet closes, however it closes**; nothing is written if nothing changed. The editor doesn't show sides; it keeps them as loaded.
- **The planner's part:** `PlannerRecipe.isSide` (course tag Side: `isSideCourse`), `sideCount`, `onlyListedSides`, `goesWithRecipeIds`, `goesWithTagIds` (live only), from `PlanRepository.plannerRecipes()`. **`pickSides(main:, count:, fromList:, candidates:, rng:, alreadyUsed:)`** in `lib/domain/planner/sides.dart` makes the choice among the candidates the planner passes (already checked for leave-outs, time, effort, storage): ticked with a list → only listed; `fromList` with a list → each side from the list `listShare` (0.8) of the time, else another side (course Side), the other group when one runs out; otherwise (random, or no list) any side, listed ones included. Never the main, never twice in a meal; sides in `alreadyUsed` only when nothing else is left. Listed recipes needn't be tagged Side ("Tomato soup" can be listed); unlisted ones must be. **Wiring it into `generatePlan`, Adjust's switches and showing sides in a planned meal are "Per-meal planning options"' (D-110–D-114)**, which reworks `PlannedMealDraft`/`PlanEditor` for several dishes per meal; this branch doesn't touch them.
**Why:** the owner's answers; the page is where they asked for it; one sheet with tappable sides is the fewest taps for "Garlic bread and any veggie, 2 sides".
**Rejected:** sides in the editor too (two places for one thing; the page saves at once; **superseded by D-190**: the owner wants them in Edit as well); a picker of every recipe as chips (the Library is long; sides as chips and a search for the rest); a number of sides per meal only in Adjust (the owner: "depending on what meal is selected will determine number of sides").
**Revisit if:** the owner wants sides set while making a new recipe, desserts and drinks the same way (the rest of 1c3), or a weight per listed side.
**After the emulator check (same session, 2026-12-21):** "Kinds of side" offered every tag the sides had ("Any Air fryer", "Any Oven", "Any British"): it now offers only **course tags (not Side itself) and the owner's own tags** (`_sideKinds`), with the hint "Tag your sides (like Veggie or Salad) to pick a whole kind here." when there are none. The search box couldn't be typed in: the keyboard closed as soon as it opened (L-127); `SheetScaffold(avoidKeyboard: true)` now sits above the keyboard, and the results scroll into view once they come.

## D-140 (2026-12-21) Plans aim at targets with portions and extra sides; targets just for planning; each meal's share of the day; a weekly budget (1q, schema v15)
**The owner** (session "Meal plan nutrition targets", 2026-12-21): "i want to be able to set nutrition targets when generating plan so i can hit like calorie/carb/fat/whatver daily goal... maybe adds sides in add to entree until goal is close to hit? or maybe increases the amount to be eaten per person (2 servings per person for entree, for instance) to hit goals? or both?" Their answers (AskUserQuestion, as scenes with Wed 23 Dec, 2,450 kcal / 95 g protein, Tuna melt and Chicken tikka masala):
- "have an option in planner to either set targets manually or use the generated target... and a separate option to generate meals to target or just to your desire number of entrees/sides".
- "a gap could come from, say, not having planned a breakfast yet... maybe a meal not planned for, assume the others take up 1/3 each of daily goal? maybe have proportion change in settings, if say you eat bigger dinners?" Then, asked: **per meal, an unticked meal is either "eaten, just not planned" (room is left for it) or "skipped"**.
- "if number of sides is specified, it sticks with those and just increases portion size. and if number of sides option is not ticked, maybe could in addition increase side number up to a reasonable point".
- **What may be added: side recipes too**, not only single items.
- **Portions: ½ to 2 servings** (smaller as well as bigger).
- **Which targets: calories, protein, fat, carbs, and cost**; for cost, **stay under a weekly budget**.
- **Targets typed in Adjust are just for planning**: Weight and graphs keeps its own.
**Decision** (the asks above are the owner's; the rest is Claude's; the owner can overrule any):
- **Adjust → "Targets"** (one row, its own sheet; `PlanSettings.aim`, an `Aim` in the settings JSON, so presets and "Last used" keep it; no table):
  - **"Aim at these targets"**, on by default. Off: no target steers anything: the dishes as set, 1 serving each (the result screen still shows the day line). **This changes D-109's "always aim"** into a switch that starts on.
  - **Numbers: "From Weight and graphs"** (D-102/D-103: own or worked out, as now) **or "Just for planning"**: calories, protein, fat, carbs, each blank = no target there. Never written back to Weight and graphs.
  - **Weekly budget** in dollars, blank = none. Applies whether or not the switch is on (it isn't nutrition).
  - **How the day splits:** each meal's share in % (defaults: breakfast 25, brunch 35, lunch 30, dinner 35, snack 10) and, for a meal not ticked on a day, **"Eaten anyway" or "Skipped"** (default: eaten anyway, except brunch: skipped). A day's goal for the plan = the day's target × the shares of its planned (and kept) meals ÷ the shares of every meal eaten that day. Wed 23 Dec with lunch and dinner planned, breakfast and snack eaten anyway: 2,450 × 65/100 ≈ 1,590 kcal for the plan. **This also fixes a D-109 flaw:** a dinner-only plan aimed one dinner at the whole day.
- **The planner** (`generatePlan`, with the switch on and targets known):
  1. **Picks** lean toward each meal's part of the day's goal, as D-109, now also on **fat and carbs** (looser than calories), and toward the budget (below).
  2. **Your portion**: once a day's meals are picked, each meal's portion for the owner is set among **½, 1, 1½ and 2 servings** to bring the day closest to the goal (calories first; protein only when short, at a quarter of their weight; fat and carbs a tenth, only to break ties, since a portion grows all four together, L-151), with a small cost on every step away from 1, so it changes only when that helps clearly (about 10 %). Only the owner's plate changes: every other person eats 1 serving. All dishes of a meal share its portion. A meal of single items, a kept meal, a meal with a dish of unknown calories: 1. Leftovers may have their own portion; the meal they come from cooks for it.
  3. **Extra sides**: if the day is still short (under 90 % of the calorie goal, or of protein while the calories are under the goal, L-151) and a meal's sides are "each recipe's suggested number" (`Dishes.sides == null`), a side is added (recipes tagged Side, its main's "Goes with", single items ticked for that meal; by `pickSides`, weighted toward what's missing), then portions are set again; **at most 2 extra sides a meal and 3 sides in all**. Not on a meal that makes or eats leftovers. A meal with a set number of sides keeps it.
  4. **Servings to cook** = (people − 1 + your portion) + the same for each meal eating its leftovers, **rounded up to a whole serving** (`planned_meals.servings` stays whole; the half left over is a bit extra). Worked out again after every change in the editor.
  5. **Budget**: the plan's share = the weekly budget × days ÷ 7. Each pick costing more per serving than what's left of the budget allows per dish still to plan is weighted down (log-normal, spread 0.5); cheaper or unknown cost isn't. Portions only grow while the plan is within its budget so far; over it, they may still get smaller.
- **Schema v15: `planned_meals.portion`** (REAL, default 1): the owner's servings of that dish. The calendar's food log starts a planned meal at its portion (`LogEntry.servings`), so the Month view counts what the plan meant.
- **Screens:** the result screen's day line has all four numbers ("≈ 1,560 of 1,590 kcal · 120 of 62 g protein · …", the goal being the planned meals' part, "· breakfast not planned" when room was left), a meal's rows say "Your portion: 1½ servings" when it isn't 1, its sheet has **"Your portion" chips (½, 1, 1½, 2)** to change it by hand, and with a budget a line at the top: "≈ $54 of $60 for these 7 days". The Plan tab's dish says "1½ servings for you" likewise.
**Why:** the owner's answers. Portions first because they cost no extra cooking; sides only where the owner left the number open; shares and "eaten anyway" make a plan of two meals aim at two meals' worth.
**Rejected:** writing planning targets into Weight and graphs (the owner said no); quarters (fussy, the owner chose halves); extra sides on a meal with a set number (the owner's rule); a real-number `servings` column (every reader of servings would change; a whole serving more is harmless).
**Revisit if:** the owner wants targets per day (training days), portions for the other people, cost on the shopping list's real total (pantry counted), or shares per day.

## D-121 (2026-12-21) Plan tab: a meal takes as many dishes as wanted by hand: a "+" on every meal, a picker that stays open (built in 1n)
**The owner:** "when i go to period plan and hit plus sign to add item for breakfast for instance, it adds one item and no more. i want option to add like sides to, so i can see all items for meal there". Built without asking first (the ask was clear; nothing recorded said otherwise); the owner can overrule any part.
- **A meal with dishes has its own "+"** at the right end of its label line ("Breakfast  +", tooltip "Add to today's breakfast"). An empty meal keeps D-055's slim box with "+" ("Add today's breakfast"). The "+" is a 44×28 dp `IconButton` with `tapTargetSize: shrinkWrap`, so each meal's label line is about 10 dp taller than before, not 28 (L-131). Disabled while selecting.
- **The dish picker** (`lib/features/plan/dish_picker.dart`, `pickDishes`), used by a meal's "+" and by the day's "+" after its day-and-meal sheet: titled "For today's breakfast", a **Done** button, the hint "Tap everything this meal has: a main, sides, single items.", a search box. **Each tap adds the dish at once** (✓, row highlighted); a second tap takes it out again. Closing in any way (Done, Back, a swipe) keeps what was added. After it closes, one snack: "Added Toast to …" / "Added Toast and Banana to …" / "Added 3 dishes to …", with **Undo for all of them**.
- **What it lists:** with an empty search, **Sides** (the Library's recipes tagged Side) first, **only when the meal has a dish already**, then **Single items** (D-108's own-ingredient recipes, all of them, not only those set for this meal), then **All recipes** ("Recipes" when there's no Sides group). With a search, recipes as the Library finds them (title or ingredients) and single items by name. Each dish feeds as many people as a new plan would (`startingSettings().people`), as before.
- **Unchanged:** "Add to plan" on a recipe page (one recipe, its day and meal), the meal sheet's "Another recipe", the result screen's and Adjust's single pickers (`pickRecipe`).
**Why:** a meal is often several things (eggs, toast, a banana); one sheet that stays open is the fewest taps for that, and adding at once means nothing is lost when the sheet is swiped away. Sides first only once a main is there; an empty meal usually wants its main first.
**Rejected:** a tap that adds and closes, then "+" again for each side (a sheet per dish); collecting ticks and adding on Done (a swipe would lose them); a "+ Add a side" row under each meal's card (40 dp per meal on a two-week list).
**Revisit if:** the owner wants the meal's main's "Goes with" sides (D-115) first, single items set for this meal only, dishes already in the meal marked in the list (today it shows them like any other, and a tap adds a second one), or the one-tap-and-close back for an empty dinner.

## D-130 (2026-12-21) The app starts with 43 common single items in My ingredients; own ingredients borrow the table's measures they lack (branch `phase-1o-starter-items`)
*(The menu says Add / Remove simple foods since D-405.)*
**The owner** (session "Single food items by meal", after 1m was on the phone): "can you go ahead and add a bunch of single items. like, do fruits (which are good sides for lunch or breakfast), nuts (lunch), raisins (lunch or breakfast), canned goods like beans, peas, soup, etc (dinner), chips (dinner), breads (dinner), etc etc".
**Decision (Claude's choices where the owner left them open):**
- **A starter list in code**, `lib/data/seed/starter_items.dart` (`starterItems`, 43): fruit (Banana, Apple, Orange, Clementine, Pear, Peach, Grapes, Strawberries, Blueberries, Applesauce cup, Fruit cup) and dried fruit (Raisins, Dried cranberries): **breakfast and lunch**; nuts (Almonds, Cashews, Peanuts, Walnuts, Mixed nuts, Trail mix) and String cheese, Crackers: **lunch**; Baby carrots: lunch and dinner; Greek yogurt cup, Granola bar: breakfast and lunch; Hard-boiled egg, Bagel, English muffin, Instant oatmeal: **breakfast**; canned goods (Black beans, Refried beans, Baked beans, Canned corn, Canned peas, Canned green beans, Chicken noodle soup, Tomato soup), chips (Potato chips, Tortilla chips, Pretzels) and breads (Dinner roll, French bread, Garlic bread, Biscuit, Naan): **dinner**. None is ticked for Snack (the owner didn't ask; they can tick it).
- **Numbers:** foods the table has take its USDA numbers and price for the amount (generated from `foodById`, then written in as constants, so a later table change doesn't move saved items); the rest are typical US labels and shelf prices. Every amount carries its weight ("1 medium (118 g)", "½ can (130 g)"), the price is for what's bought ("1 bag (16 oz)", "12 rolls (420 g)") so the shopping list buys packages. Beans and canned vegetables are drained weights, so their can reads "1 can (260 g)". Names say "Canned …" where the plain name would mean the fresh food (Canned corn, not Corn).
- **Added once, at the first start of a build that has it** (`addStarterItemsOnce`, settings key `starter_items_added`), before the own foods are published, so the two never write the items' recipes at once. A name already saved (any case) is skipped, so the owner's own "Banana" stays theirs. Later starts add nothing: a deleted item stays deleted.
- **My ingredients → ⋮:** "Add common single items" (adds the ones not there, deleted ones too) and "Remove common single items" (soft-deletes those still as the list made them: same name, amount and calories; meal ticks and price may be the owner's), with Undo. As the Library's sample recipes (D-021).
- **Own ingredients borrow the table's measures** (`useOwnFoods` → `Food.withMeasuresFrom`): an own food whose name is exactly a table phrase gets that food's cup, "one", sizes and count units where it has none of its own. Without it, an own "Banana" saved per piece would have made every recipe's "1 cup mashed banana" uncounted (own foods beat the table at the same length, D-104). Its own numbers, price and amount still win; only exact names borrow ("Chicken noodle soup" doesn't get chicken's).
**Why:** the owner's words; a list in code is one place to fix a number; once-only keeps "deleting is easy" true (CLAUDE.md); the menu is the way back.
**Rejected:** a schema step that inserts them (no schema change is needed, and a migration that writes data is harder to undo); adding them on every start (a deleted one would come back); prices left empty (the plan's cost would ignore them).
**Revisit if:** the owner wants other items or meals, Snack ticked, or their own prices (receipts could set them later).
**After the emulator check (same session):** package weights are written in whole grams ("1 bag (454 g)", not "(16 oz)", which read back as "(453.6 g)").

## D-131 (2026-12-21) Builds read the signing passwords from the keys folder; no key stops the build
**The owner** (session "Single food items by meal", after being asked to copy `android/key.properties` into a new worktree for the second time, L-120): "why do i have to copy? i feel like i didnt have to do this before..."; offered this change, "sure, builds read key file from that location".
**Decision:** `android/app/build.gradle.kts` reads `B:/Personal/MealPlanner_Keys/key.properties` (the backup kept next to the key, D-003's README), and `android/key.properties` only when that's missing. **No key file at all stops every build** with "No signing key: …" instead of signing with the debug key as before: an APK with another key can't go over the phone's app, and `flutter run` or a person may then uninstall it, which wipes the data. The build prints "Meal Planner signing: <file>" (seen with `flutter build apk -v`).
**Checked:** the release APK from this worktree read the keys folder, its signer is `fc952658…77de`, and it is byte-for-byte the APK built with the copied file before (SHA-1 `40ab8b2a…a596`); with both paths pointed at missing files, `gradlew help` failed with the message.
**Not changed:** the key, its alias, its passwords, `applicationId` (D-003). New worktrees no longer need the copy once their branch has this commit (`phase-1o-starter-items` until merged; other branches can cherry-pick it).
**Why:** one place for the passwords; worktrees are routine now (several sessions at once), and the copy is blocked for Claude (L-120).
**Revisit if:** the keys folder moves (change the path here) or the app is built on another computer.

## D-120 (2026-12-21) A meal's Must include under "All days at once" goes on every such meal, even past its number of mains (amends D-110)
**The owner** (session "Must include on every meal"): "when i am generating a plan, when all days at once are selected, clicking lunch for example, if i make it so that turkey sandwich must include, then that should apply for all days at once". Until now (D-110) Lunch's Must include meant "once this week, on some lunch". Asked as a scene (Turkey sandwich and Tuna melt both on Lunch's Must include, lunch with 1 main, Mon 21 – Sun 27): **"Both every day"**: every lunch has both, as two dishes, although lunch is set to 1 main (not "take turns").
**Decision** (the ask and the answer are the owner's; the rest is Claude's, branch `phase-1p-include-every-meal`, worktree `B:\Personal\Meal-Plan_include`):
- **A Must include that names a meal goes on every open meal it names**: with "All days at once", every lunch (`PlanSettings.mealRules`); with "Each day on its own", that day's lunch (one meal, as before). Each is a **main**, all of them, **even past the meal's number of mains**; with fewer must-includes than mains, the rest are picked as usual (`mainCount = max(dishes.mains, reserved.length)` in `generatePlan`).
- **"Every meal"'s own Must include (the plan's, and a day's)** keeps D-057/D-062: **once, on one meal it fits**. These are placed after the meal ones, on a meal with nothing reserved if there is one, else beside what's reserved (so with only lunch planned and Turkey sandwich on every lunch, "Chili" from Every meal goes on one lunch as a second main).
- **Meals it skips:** a kept (locked) meal stays as it is; a meal eating leftovers asked for elsewhere ("Cook extra for" / "Eat leftovers here") or planned only for leftovers doesn't get it; nor a meal with 0 mains. A reserved lunch isn't used for the automatic dinner leftovers (as before).
- **Warnings:** where it doesn't fit (meal type, time, effort, Leave out, leftovers): one warning per recipe: "Turkey sandwich didn't fit any lunch of this plan (…)", "… didn't fit lunch on Mon 21 Dec (…)" or "… didn't fit lunch on Mon 21 Dec, Tue 22 Dec (…)". Food that may not keep until a lateish lunch: **it goes there anyway**, with "Fish is on lunch on Wed 23 Dec as asked, but its cod may not keep until then: …" (the plan-wide once-include still goes on the earliest meal, D-058).
- **The sheet's help** under a meal's Must include ("All days at once") reads "On every lunch." (was "Planned once, on a lunch."). A day's meal still reads "Planned once, on this lunch.".
**Why:** the owner's ask and answer; a meal's sheet under "All days at once" describes every lunch, so its Must include applies to every lunch, like its People and Time.
**Rejected:** taking turns between several must-includes (the owner chose both); a "once / every" switch on the sheet (one more choice; "once this week" is still possible from Every meal's Must include, or from one day with "Each day on its own").
**Revisit if:** the owner wants "Turkey sandwich on 3 of the lunches", or several must-includes to take turns.

## D-160 (2026-12-21) Adjust → Targets: "Split by meal" shows each meal's real part of the day after skipped meals; "Still eaten" | "Skipped" (built in 1s, no schema change)
**The owner:** "if a meal is marked as skipped, its percentage of target macros should be distributed to the other meals...and what ddoes the eaten anyway label mean?"
**What was already true (D-140):** a skipped meal's share already goes to the day's other meals, each in proportion to its own share (`Aim.goalShare` leaves skipped meals out of the total; tested in `plan_targets_test.dart`). Wed 23 Dec, 2,450 kcal, lunch and dinner planned, breakfast skipped, snack still eaten: lunch 30/75 = 40 % (≈ 980 kcal), dinner 47 % (≈ 1,145), snack 13 %. The sheet hid it: each row kept its set share ("30%"), and one line at the bottom said "…add up to 75%: each counts as its part of that", which the owner couldn't read.
**Decision** (told to the owner, who said yes):
- The section heading is **"Split by meal"**, help "Each meal's share of the day's targets. A skipped meal's share goes to the others."
- Under a meal's name, **"40% of your day"**: its real part of a usual day (shares of the meals planned on every day or still eaten, skipped ones left out), shown **only when it differs from the share set** (so with the defaults and nothing skipped, no extra lines; a skipped meal says "0% of your day"; brunch, skipped by default, says it too).
- Each row's chips: **"If not planned:" [Still eaten] [Skipped]** (was "Planned. If not:" / "Not planned:" and "Eaten anyway"). "Still eaten" = you eat it, the app just doesn't plan it, so room is left for it.
- The "add up to X%" line is gone. The planner's numbers don't change.
- Wording agreed with the "Meal plan labels and toggles" session (1r, `phase-1r-clear-labels`, D-150–D-159), which changes the top of the same sheet; this branch changes only the split section. The owner's ask said "target macros", so the heading isn't "Calories by meal" (the shares split protein, fat and carbs too).
**Why:** the redistribution was there but invisible; the owner reads the number next to each meal.
**Rejected:** spreading a skipped meal's share evenly (a snack would get as much as dinner); changing the set share itself when a meal is skipped (unskipping would lose it).
**Revisit if:** the owner wants per-day splits ("Each day on its own" uses the same shares; the sheet shows a usual day by the meals planned on every day).

## D-150 (2026-12-21) Labels in plain, short, common words (1r, no schema change)
**The owner:** "toggles and labels and such are very ambiguous right now… to someone unfamiliar with the project (most people), the labels aren't helpful. furthermore, names of things should not be longer than necessary. and labels should use common terms for what similar apps would use. some examples. adjust in mealplan -- what are we adjusting?? aim at these targets... huh? just go through all the labels and fix"
**Decision:** every label was read again (commit `3e467c1` on `phase-1r-clear-labels`). The rules for any new label:
- **Words other apps use:** Settings, Presets, Regenerate, Swap, Remove, Servings, Progress, My foods, Nutrition targets, Coming soon. No made-up names ("Adjust", "Aim at these targets", "Weight and graphs").
- **Short:** a chip or button says 1–3 words; a toggle's title says what "on" does ("Plan to hit targets", "Prefer favorites", "Allow prep-ahead recipes", "Repeat every Monday", "Auto-mark meals as made").
- **What a setting does goes in its ⓘ** (D-151), not in grey lines under it. A short grey line stays only where it says what's happening now ("Now: the next day's dinner.") or what to type.
**The main renames** (behaviour unchanged; the decisions that named them keep their numbers): Plan meals sheet **Adjust → Settings**, its "Settings" → **Presets**; plan settings **All days at once | Each day on its own → Same every day | By day**, **Every meal → All meals**, **Any time → No limit**, effort **Easy only | Easy or medium**, **Favorites come up more often → Prefer favorites** ("And well-rated recipes"), **Recipes that need prep ahead → Allow prep-ahead recipes**, Variety "Don't repeat a recipe within", **Targets → Nutrition targets**, ⋮ **Save as new preset… / Update <preset>**; the day sheet's **Repeat every Monday**; the meal sheet's **Main dish: Recipe | Single items | Either**, sides **Per recipe**, **Matching sides | Random sides**, leftovers **Default | Cook extra | Eat leftovers | No leftovers**; the targets sheet **Plan to hit targets**, **Targets from: Progress | Custom**; the result screen **Regenerate**, **Swap**, **Remove dish / Remove meal**; the Plan tab's **Period | Month → List | Month**; More's **Weight and graphs → Progress**, **My ingredients → My foods**, **Count meals as made → Auto-mark meals as made**; the editor's **Makes → Servings**, **Use in generated plans**; a food's sheet **New food / Edit food**, **Serving size**, **Package size**, **Plan as a single item**.
**Why:** the owner designed the features and still couldn't read the labels; a new person would have no chance.
**Revisit if:** the owner finds a label still unclear: change the word, not add a line under it.

## D-151 (2026-12-21) Settings are sections: a line, a heading bigger than the controls, and an ⓘ for what it does (1r)
**The owner:** "it may be helpful to shorten labels and put an info button next to each setting that, when clicked, tells you more about it??? before you do that tho, prioritize making settings be separated from one another a little better. for instance, "leave out" is smaller text than the content below it (like the + recipe button, which is bigger than the leave out heading above it, which does not make sense. idk, maybe lines between sections???"
**Decision:** `lib/features/common/settings_parts.dart`:
- **`SectionHeading`**: a divider line (none for the first), then the title at **18 sp semibold**, an **ⓘ** when the setting needs explaining, and an optional control at the right (People's − 1 +).
- **`SubHeading`**: a heading inside a section (All meals → People, Time, Effort, Must include, Leave out): **16 sp semibold**, no line. Both are bigger than a chip's or a button's 14 sp.
- **ⓘ (`InfoButton`)** opens a small dialog: the setting's name, what it does in two to four short lines, OK. Its tooltip is "About <name>".
- Used in: Plan settings (and its day and meal sheets), Nutrition targets (plan), the Plan meals sheet's Presets, Progress (Weigh-ins, Settings) and its Nutrition targets sheet (Goal, About you, Activity, Your targets), a food's sheet (Plan as a single item, Price), a recipe's Goes with sheet. Lists of rows (More, Meal times, Pantry, Shopping) keep their own look.
**Why:** the owner's example: "Leave out" (14 sp, grey) sat above "+ Recipe…" buttons in bigger text, so nothing showed where one setting ended. Lines and bigger headings make each one a block; the ⓘ keeps the screen short and still explains.
**Rejected:** grey help under every setting (what the owner found long); cards around each section (heavier, and the sheets are already cards).
**Revisit if:** the owner wants the ⓘ text shown inline somewhere, or a section heading still looks smaller than what's under it.

## D-180 (2026-12-21) Restaurant and store food: its own page in More, a starter list of chain items, planned as a main where ticked (1t, schema v16)
*(On screen this is "Takeout & ready-made" since D-405.)*
**The owner** (session "Store and restaurant food defaults"): "can we add store/restaurant bought food defaults to more in a similar way as single food items. cause lets say i bought a cheeseburger at mcdonalds for lunch one day and i want to log -- if i could just select it without having to look up calories and stuff every time". Their answers (AskUserQuestion, as scenes with Tue 22 / Wed 23 Dec):
- **A starter list, filled in** with the chains' published numbers (as D-130's single items), not an empty page.
- **Store food goes on the shopping list, restaurant food never**: each food is marked Store or Restaurant when saved ("a frozen pizza from Walmart" vs "a McDonald's cheeseburger").
- **Plan meals may pick it, for the meals ticked**, as with single items (not only when added by hand).
**Decision** (the rest is Claude's; branch `phase-1t-bought-food`, worktree `B:\Personal\Meal-Plan_bought`, from `phase-1r-clear-labels` at `f900604`):
- **Data: schema v16**, two columns on `own_foods`: `place` ('' = not said) and `bought` ('' = one of My foods; `store` | `restaurant`, `BoughtFrom` by name). Bought food is an own food like D-104's, with a hidden one-line recipe (D-108) for the plan and the log; nothing else is new. `sameFoodKey`: the same name at another place is another food.
- **A restaurant's** one-line recipe is titled "McDonald's Cheeseburger" (`OwnFood.itemTitle`: place + name, unless the name starts with the place), has **no ingredient line** (so nothing on the shopping list, nothing off the pantry), and its own `costPerServingCents` (the price is for one serving; the sheet has no package size for it). It is **never handed to the matcher** (`publish` leaves it out), so a recipe's "fries" never count as McDonald's Medium Fries, and it isn't offered as an ingredient or in a recipe's "Pick sides". **A store's** is a single item exactly as D-108 (matcher, shopping list by its amount, sides), with a place.
- **Planning** (`PlannerRecipe.eatenOut`): a restaurant food ticked for meals is a **main** there (not an item, not a side), chosen among the recipes when Settings → a meal → Main dish is "A recipe" or "Either"; **no sides are added to it** (`sidesWith` = 0, even when the meal asks for sides, and not for the targets either); **never the dish a meal cooks extra of for leftovers**; its portion stays 1 (`DayMeal.fixed`). Ticked for no meal, it is never planned (`autoPlan` false: an untagged main would mean lunch or dinner).
- **More → Restaurant & store food** (`lib/features/ingredients/bought_foods_screen.dart`, route `/bought-food`, below My foods): a search ("Search food or places"; "mcdonalds cheese" finds it, apostrophes and word order don't matter), restaurants by place, then "Any store"; each food "1 burger: 300 kcal · 15 g protein · 13 g fat · 32 g carbs · $2.79" and "Planned for …"; tap to change, swipe to delete with Undo, + to add, ⋮ "Add common foods" / "Remove common foods" (Undo). My foods no longer lists bought food.
- **The sheet** (D-104's, with `bought`): Restaurant | Store, Where (with the saved places as chips), Serving size (a new one starts at "1 order"), the numbers, "Plan it for" (a restaurant's ⓘ: the main dish of those meals, nothing added) or "Plan as a single item" (a store's), Price.
- **Picking it:** the Plan tab's "+" (dish picker, D-121) and the Month view's "+" (D-106/D-107) show **the places as chips** ("Restaurant & store food") while nothing is typed; a chip puts the place in the search, listing its foods ("Chipotle · 1 serving · 660 kcal"); one tap adds it (the log: the Amount as servings; ⊕ adds and keeps the sheet open). With a place's name in the log's box, Add is off (only its foods can be added), and no "Type its numbers" card shows.
- **The item's page** says "Restaurant food from McDonald's (More → Restaurant & store food)", and "Plans have it only when you add it." when nothing is ticked.
- **The starter list** (`lib/data/seed/starter_bought.dart`, 60): 53 chain items (McDonald's 16, Chick-fil-A 7, Taco Bell 7, Wendy's 6, Burger King 3, Subway 3 six-inch, Chipotle 4 (bowls added up from its menu), Starbucks 4, Panda Express 2, Popeyes 1) and 7 store foods with weights (frozen pepperoni pizza, frozen burrito, frozen dinner, instant ramen, microwave mac and cheese, deli sandwich, sushi pack). Numbers: the chains' published nutrition from memory, the less certain ones (Subway, Wendy's, Burger King, Starbucks) checked against nutrition databases by web search; every item's calories agree with its macros within 12 % (a test). Prices: typical US prices, late 2026 (they vary by place). **None is ticked for a meal**, so no plan has fast food until the owner ticks one. Added once at the first start of a build with it (`starter_bought_added`), after the single items.
- **Also changed:** single items and restaurant food get no "Start cooking" reminder and add no 30 minutes to a meal's cooking time (`MealTimeRepository._dishes`); before, a planned Banana counted as a 30-minute dish there. The sort of bought food puts "8 Nuggets" before "12 Nuggets" (`compareNames`).
**Why:** the owner's words and answers; an own food already holds exactly what's needed, so bought food is one more kind of it rather than a new table; places as chips keep a 60-item list one tap from the right place.
**Rejected:** a table of its own (a second path through the planner, log and shopping list); restaurant food as single items (a cheeseburger as a side of a home dinner, or mixed with a banana into a meal of items); listing all 60 in the pickers with nothing typed (the recipes would be far down).
**Revisit if:** the owner wants other chains or items, a meal from one place planned together (burger + fries + drink), restaurant food as a choice of its own in Settings → Main dish, the "Servings to cook" row hidden for it on the meal sheet, or prices of their own area.

## D-190 (2026-12-21) "Goes with" in the recipe editor too, and "New single item" in the Pick sides sheet (1v)
**The owner** (session "Recipe library side dishes for meal planning"): "when i click on a recipe in library, it does not give me place to add compatible sides for meal planning... (which could be anything, be it store/fastfood, single meal items, or other recipes...)". Told where D-115's "Goes with" is (the recipe page, under Add to plan / Timer; hidden on a side, sauce, dessert, drink or appetizer) and that restaurant food is never a side (D-180), they answered: "ah found. this should be in edit. restarunt food not need pickable as side. also, i see list of single food items and stuff here -- but what if i want to add another directly from here?"
**Decision** (the details are Claude's; branch `phase-1v-sides-in-editor`, worktree `B:\Personal\Meal-Plan_sides2`, from `phase-1t-bought-food` at `e525b9f`; no schema change, v16):
- **The editor gets "Goes with"** as the first fold under the steps (`FoldSection`, icon `dinner_dining`), open when the recipe has sides or a number of sides: the page's summary line, the sides as `InputChip`s whose × takes one off ("Take off the list"), and **Pick sides**, which opens **the same sheet** as the page (`editSides` in `lib/features/recipe/sides_parts.dart`). In the editor the sheet only changes the form; **Save saves it** with the rest of the recipe, and the unsaved-changes check counts it. **Hidden while the chosen course tags make it side-only** (`isSideOnly`, as on the page); its sides are kept then. Sides pointing at a deleted recipe or tag aren't shown and stay on the list (as D-115, for Undo).
- **The page keeps its "Goes with"** (saved as the sheet closes, as D-115): two places, the one the owner found and the one they expected.
- **"New single item"** is the first chip under the sheet's Single items (some 50 items with the starter lists, so first, not last): it opens the food form (D-104's `showOwnFoodSheet`, "New food"); the food saved is **ticked at once** (and a recipe with None gets 1 side, as any first pick). `OwnFoodRepository.sideItemOf(foodId)` gives its one-line recipe; null for restaurant food (if the form was switched to Restaurant, nothing is ticked) and deleted food.
- **Restaurant food stays out of "Pick sides"** (D-180; the owner: "not need pickable as side").
- `SidesEdit` (was `_SidesEdit`) holds a name for every side picked (`Map<SideDraft, String>`), so the editor's chips can show the names of sides picked in the sheet.
**Why:** the owner's words; one sheet for both places keeps it one thing to learn; making a food without leaving the sheet is the fewest taps for "pickles go with this burger".
**Rejected:** moving it off the page (the owner found it there); saving at once from the editor (the editor saves everything with Save; a sheet that saved half a recipe would surprise); a "New side recipe" in the sheet (a whole recipe editor from inside a sheet; the owner asked about single items, and Another recipe finds any recipe already in the Library).
**Revisit if:** the owner wants a new side recipe made from the sheet, sides set while importing a recipe, or Goes with higher up in the editor.
**After the emulator check (same session, 2026-12-21):** a food made with "New single item" was ticked but sat far down the A-to-Z list (Pickles, some 30 chips down), so it looked as if nothing had happened; the sheet now shows the items made there first, right after "New single item" (`_madeHere`).

## D-200 (2026-12-21) Scan a nutrition label into a food's page; the whole package by default; "Scan label" in the Month log (1u, no schema change)
**The owner** (session "Nutrition label scanning"): "for adding store bought foods, single meal items, fast food, etc, can we add functionality to scan like a nutrition label? say for instance i buy like a can of potatoes and i want nutrition for that can. i want to take pic and scan nutrition label on can". Their answers (AskUserQuestion, as a scene: a can labelled ½ cup (130 g), about 3.5 servings, 60 kcal):
- **The whole can, with a switch**: the page fills in "1 can (455 g): 210 kcal · 7 g protein · 0 g fat · 45.5 g carbs", and a "Whole can | 1 serving" switch puts the label's serving back before saving.
- **On the food's page and in logging**: More → My foods "+" (and Restaurant & store food "+", for store food), and Plan → Month → a meal's "+", where the scan saves the food to My foods and logs it for that meal in one go.
**Decision** (the rest is Claude's; branch `phase-1u-label-scan`, worktree `B:\Personal\Meal-Plan_scan`, from `phase-1t-bought-food` at `e525b9f`; doc numbers D-200–D-209, L-210–L-219, since the "Recipe library side dishes" session (1v, `phase-1v-sides-in-editor`) took D-190–D-199 and L-200–L-209):
- **No schema change (v16).** An own food already holds what a label gives: an amount (`own_foods.amount`, with its grams in brackets) and the four numbers. Fibre, sugar and sodium aren't kept (the app tracks none of them).
- **The scan:** the receipts' `ReceiptScanner` (Google's document scanner, then on-device text recognition; no camera permission; gallery import allowed), now with `scan(pages: 1)`. The photo is deleted once read; its text is kept in `files/labels/<time>.json` (`FileReceiptTextLog(folder: 'labels')`, `labelTextLogProvider`) for calibrating on real labels, as D-068 does for receipts.
- **Reading** (`lib/domain/nutrition/nutrition_label.dart`, pure Dart): the receipts' `rowsOf` rebuilds rows from where the text was (so "Calories" and its big "60" are one row); the rows are joined and the **first** of each thing in reading order is taken. That's the serving's column on a label with "Per serving | Per container", and it comes before the old labels' footnote table ("Total Fat Less than 65g"). Calories ignore "Calories from Fat" and "2,000 calories a day"; fat prefers "Total Fat" and never takes saturated, trans or "from fat"; milligrams and percents are never grams. Recognition slips put right: "Og" → 0 g, "2,5" → 2.5, "less than 1g" → 0.5 g, and a "9" read for "g" ("Protein 29") when the calories only add up without it (4/9/4 kcal per gram, within 25 %). Serving size: up to the end of its row (or the next row when its own has no number), "about" dropped, only the grams kept in brackets ("(130g/4.6oz)" → "(130 g)"; "(240mL)" dropped). Servings: "about 3.5 servings per container", "Servings Per Container About 8", "Servings: about 2" (the small cans' all-in-a-few-rows labels).
- **The food's page** (`own_food_sheet.dart`): "Scan its label" under the title (not for restaurant food); while reading, "Reading the label…". Filled in: the serving size and whichever numbers were read; numbers not read are left as they were, and named: "Not read: fat, carbs. Type them in." Nothing read: "No nutrition label found in the photo. Try again closer, or type the numbers." With more than one serving, **the whole package by default**: "1 package (455 g)" with numbers × servings (calories whole, grams to 0.1), the word from the name (`packageWord`: "Canned potatoes" → can; also jar, bottle, box, bag; else package), changing as the name is typed while the serving size is still the scan's. **"Whole can | 1 serving"**: 1 serving fills in the label's serving and puts the package in "Package size", so a price typed is for the can. The owner checks and saves as before (D-004's spirit: nothing is saved unseen).
- **The Month log** (`log_sheets.dart`, `AddFoodSheet`): "Scan label" beside "Add to …". It opens the food's page with the scanner already open (`showOwnFoodSheet(scan: true)`), with what's typed in the name box as the name; once saved, the food is logged for the chosen meal at the Amount typed (1 when blank) with its numbers and price, as one of My foods (`foodId` `own:<id>`; its line for "Save as a recipe" by weight, "455 g Canned potatoes"), and the sheet closes with the usual "Added … to today's lunch" and Undo.
**Why:** the owner's words and answers; the scanner, recognition and row-building were already there for receipts, and an own food already holds a label's numbers, so this is a reader and a button, not a new kind of food.
**Rejected:** a camera of the app's own (a permission, and the document scanner crops to the label); saving straight from the scan without the page (a misread number would go unseen); reading fibre, sugar and sodium (nothing in the app uses them).
**Revisit if:** real labels read badly (calibrate on `files/labels/`, as D-089 did for receipts); a scanned food should go to Restaurant & store food rather than My foods from the log; the owner wants the scan on the Plan tab's "+" too; a curved can label won't scan flat (try a plain photo, `image_picker`, which is already a dependency).

## D-230 (2026-12-22) Versions of a recipe: Chili A, B, C, each a whole recipe; stars for taste; the plan picks the best tasting or the quickest (1y, schema v18)
**The owner** (session "Multiple recipe variants with taste ranking"): "i want the ability to have multiple recipes for the same thing. so when i open a recipe, i should be able to switch between the different collected ones. bmyabe differentiated by A, B, C, ... in order added? i want to be able to rank them against eachother in terms of taste... i want ability when planning meals to be able to choose best tasting one, or least time consuming one to make (if selecting a meal that has multiple options)". Their answers (AskUserQuestion, as scenes: three chili recipes, A Budget Bytes, B Mom's, C Allrecipes; a plan for Mon 28 Dec – Sun 3 Jan with Chili on Wednesday's dinner; a 4th chili found on Sat 26 Dec):
- **Taste: stars on each** (the 1–5 stars recipes already have; ties allowed), not an order to drag.
- **Choosing: a plan setting and a switch.** Adjust → Settings: "Recipes with versions: Best tasting | Quickest | Mix" for the whole plan; on the Plan tab a planned dish with versions switches to A, B or C.
- **Adding a version, all four ways:** "Add version" on the recipe's page (paste a link or type it in); "Save as a version of…" when saving an import; the app noticing the name ("You already have Chili: add as Chili D?"); and joining two recipes already saved.
- **Library: one tile** with the best-tasting version's photo, time and protein, and "3 versions"; it opens on that version, with A B C to switch.
**Decision** (the rest is Claude's; branch `phase-1y-recipe-versions`, worktree `B:\Personal\Meal-Plan_versions`, from `combined-1u-1v` at `1421cd7`; doc numbers D-230–D-239, L-240–L-249, since "Single-item drinks and sides" took schema v17, D-210–D-219, L-220–L-229 and "Goes with" search took D-220–D-229, L-230–L-239):
- **A version is a whole recipe** (its own ingredients, steps, times, stars, nutrition, link): a `recipes` row like any other. **Not** a "cooking method" (`recipe_variants`, D-018: Oven | Air fryer, one ingredient list), which stays as it is, inside each version.
- **Schema v18:** `recipes.dish_id` (TEXT NULL: the versions of one dish share it; it's the id of the recipe that was A when the dish was made, kept as a plain key with no foreign key, so it stays valid after A is deleted) and `recipes.version_order` (INTEGER NOT NULL DEFAULT 0: the order added). A recipe with no versions has no `dish_id`.
- **Letters** come from the order added among the versions not deleted: A, B, C… Deleting B makes the old C the new B (no gaps). A dish left with one version is a plain recipe again (no switcher).
- **The dish's name** in the Library is the best-tasting version's own title (each version keeps its title; they may be the same).
- **D-027 amended:** versions of one dish may share a name; a name taken by a recipe outside the dish is still refused.
- **Best tasting** = most stars among the versions that fit the meal (its time, effort and what's left out); unrated counts below 1 star; a tie goes to the quicker, then the earlier letter. **Quickest** = shortest total time (the cooking method's own when one fits, as `wayToCook`); unknown time last; a tie goes to more stars, then the earlier letter. **Mix** = any of them, each as likely as the others (the dish as a whole isn't more likely to come up for having three versions). Default: Best tasting. Presets keep it.
- **The planner counts a dish once:** versions are one candidate (collapsed after the hard filters), "Don't repeat a recipe within" counts any version as a repeat, and one meal never gets two versions of a dish. Must include and Leave out name a version and keep meaning that version.
- **As built (the screens):**
  - **Recipe page:** under the title, a **Versions** row (only with two or more): a chip per version, "A ★4", "B ★5", "C" (stars when rated), this one selected; tapping another *replaces* the page (back still goes where it came from); an "+ Add" chip; and a line "Best tasting: B · Quickest: C, 30 min" (what each plan setting would take, with no time limit). **⋮** has **Add a version** always, then **Make it its own recipe** (with versions; Undo) or **Make a version of…** (without; picks a recipe, with Undo). **Add a version** is a sheet: From a link, Paste a recipe, Type it in, One I already have (a recipe joins this dish; Undo when it had no versions of its own).
  - **Editor (new recipes only):** under the name, "Version D of Chili" with ✕ "Not a version" when it's one (from Add a version, with the dish's name filled in when blank); else, when the name says it's the same dish as one saved (`dishNameKey`: case, punctuation, plural "s", filler like best/easy/recipe and "30-minute" don't count; "Mom's chili" and "Chili mac" aren't Chili), a card "You already have Chili. Add this as its version B?" with **Add as version B** and **Keep separate**; else a **Save as a version of…** button. The check runs 0.4 s after typing stops, and when an import opens. A taken name (D-027) only shows its error after Keep separate (or on Save).
  - **Library:** one tile per dish, the best tasting of the versions that match the search and filters, with a "3 versions" pill on its photo; a filter that only one version matches shows that one. The count of recipes counts a dish once. Selecting a tile and deleting deletes all its versions (Undo brings them back). The recipe pickers (Swap, Must include…) show the same tiles, "· 3 versions" under the name.
  - **Plan tab:** a version's meal reads "Chili (B)" (`MealView.title`), so two of the same name differ. Its meal sheet (a cooked meal, not leftovers) has a **Version** row of the same chips and line; a tap switches the meal to it (`changeRecipe`: the meal's leftovers follow, and it's locked as with Swap). The proposed plan's Swap picks a tile (its best version); switching is on the Plan tab.
  - **Adjust → Settings:** after Variety, **Recipes with versions: Best tasting | Quickest | Mix**, with an ⓘ.
- **After the emulator check (2026-12-22):** switching versions on the recipe page happens **in place** (the page shows the other version; nothing is pushed or replaced), so back always goes where the page was opened from. A version saved from **Add a version** closes the editor and the page switches to it (`addedVersionProvider`); the old way (replace the page) left A under B, and back went to A. The selected chip has a no-op `onSelected` (with `null` Flutter greys it out like a disabled chip, L-242).
**Why:** the owner's words and answers; stars and the planner's star weighting were already there, and a whole recipe per version means import, editor, shopping list, nutrition and cook mode all work unchanged.
**Rejected:** a `dishes` table with its own name and photo (one more thing to keep in step for little gain; revisit with sharing); versions as cooking methods (they share one ingredient list); dragging versions into a taste order (the owner chose stars).
**Revisit if:** the owner wants to name the dish apart from its versions, letters to stay fixed after a deletion, or a per-meal "Quickest on weekdays" (asked; they chose one setting for the plan).

## D-240 (2026-12-22) The Plan tab's Period view: each day shows what its food comes to (1z, no schema change)
**The owner** (session "Period view macros and cost per day"): "period view does not show macros/cost/etc for each planned day (should update every time an item is added to meal)". This is D-080's "each day on the Plan tab (day totals)", planned in 1h part 2 and never built. Built without asking first (the ask was clear); the owner can overrule any part.
- **A quiet line under each day's heading** (`_DaySection.totals`, text from `dayTotalsText` in `plan_format.dart`): "≈ 2,380 of 2,450 kcal · 116 of 95 g protein · 67 of 80 g fat · 308 of 340 g carbs · ≈ $10.00 · no price for Banana". It wraps between items only (`holdUnits`). It's in the theme's colour on today's block and muted on others. There's no line on a day with nothing that counts.
- **The same numbers as the Month view:** it is that day's `DayLog` from `rangeLogProvider` (the period's days). That means the owner's plate: portions counted (D-140), a meal marked skipped left out, an eaten amount changed in the log used, food off the plan logged that day included, and for today and past days what was eaten. **Cost** is that plate's cost too (the share of each ingredient used, D-080), so leftovers cost on the day they're eaten, not the day they're cooked. It's a Riverpod stream on the database, so it follows every dish added, moved, deleted or changed at once.
- **Against the targets the next "Plan meals" aims at** (`dayTargetsProvider` in `plan_week.dart`): Adjust → Targets' "Just for planning" numbers in the starting settings when there are some, otherwise Weight and graphs'. The whole day's target, not the planned meals' share as on the result screen (D-140), because this line counts the whole day. A number with no target shows alone ("60 g fat").
- **A missing number is never 0:** the food counted that day with no calories is named ("no calories for Banana", "… for Banana and Toast", "… for 3 items"), and so is food with no price ("no price for …"), but the price note only shows when the day has a cost at all. A dish with calories but no protein just adds nothing to protein (rare: the estimate gives all four or none).
**Why:** the owner's words; matching the Month view means one set of numbers everywhere.
**Rejected:** counting only the dishes shown (the Month view would then disagree for the same day); the planned meals' share as the goal (confusing on a list of whole days); abbreviations ("P 118 g") (D-150: plain words); a separate card per day (too tall on a two-week list).
**Revisit if:** the owner wants it shorter (calories and protein only), tappable (to open the day in Month), or the cost of cooking (all servings) instead of the plate's.
**Changed by D-304 (2026-12-29):** how it looks. What it counts stays as written here.

## D-241 (2026-12-22) A number left blank on a food is "not known", never 0 (1z, schema v19)
**The owner** (same session): "have we accounted for meal items which dont have macros plugged in yet (for instance, some single meal items dont have default values -- if not entered, go to zero...)". No, not for own foods: `own_foods.kcal/protein/fat/carbs` were `NOT NULL DEFAULT 0`, the sheet saved a blank box as 0 and showed a 0 as blank, so a single item left blank counted as 0 kcal everywhere (plan targets, the planner, the log, recipes using it). Recipes without numbers were already unknown (D-109). Built without asking; Claude's choices below.
- **Blank = not known, typed 0 = 0**, for each of the four boxes (`OwnFood.kcal` etc. are `double?`; `_value` returns null for blank; a 0 shows as "0").
- **Only the calories decide whether a food counts** (`OwnFood.hasNumbers`). Without calories it adds nothing to nutrition anywhere: its item recipe's numbers are null (the planner weighs it as unknown, 0.5, D-109; the Plan tab names it, D-240; the Month view counts it in "N items without calories"), a recipe's estimate lists its line under "Not counted" but still counts its price (`Food.hasNumbers`, `RecipeEstimate._withNumbers`), and typed into the log it logs no numbers. With calories, a blank protein, fat or carbs counts as 0 in recipes and in its item recipe's estimate (per-number unknowns weren't worth a second kind of estimate).
- **An own food without calories whose name is a table food** ("banana") takes the table's numbers per gram (`Food.withNumbersFrom` in `useOwnFoods`), at its own weight per item and price. So an own "Banana" with only a price and meal ticks still counts, as an estimate (≈).
- **Schema v19** (v17 is "Single-item drinks and sides"' `own_foods.course`, v18 "Multiple recipe variants"', both built at the same time): the four columns are nullable. SQLite can't drop NOT NULL, so the step makes the table again from its own `CREATE` statement in `sqlite_master`, with the four columns rewritten to `REAL NULL`, then `INSERT … SELECT *`, drop and rename. So v17's column comes along whichever branch merges first (tested with it added by hand). **Existing rows whose four numbers are all 0 become null**, in their item recipes too (the owner couldn't have told blank from 0); rows with some numbers keep their 0s. My foods says "No calories yet per 1 cookie"; the dish picker's restaurant rows say "no calories yet".
**Why:** the owner's question; "never counted as zero" was already the rule for recipes (D-109); a real 0 (water, diet soda: drinks are coming in 1w) must stay possible, so "all zero means unknown" wasn't an option going forward.
**Rejected:** treating all-zero as unknown without a schema change (water and diet soda would be "not counted" forever); a column listing the blank boxes (the nullable column is the plain model, D-020, D-005); nullable numbers inside `Food` (263 generated table foods, and every estimate's sums).
**Revisit if:** the owner types calories only and wants protein shown as unknown rather than 0; or wants the table's numbers not borrowed for an own food of the same name.

## D-210 (2026-12-22) Drinks as single items, a drink with every meal, a meal's own drinks; white rice, quinoa and toast (1w, schema v17)
**The owner** (session "Single-item drinks and sides"): "can we add drinks as single items as well? and add white rice, quinoa, toast, rolls, biscuits as single items as well". Asked (a scene: Wed 23 Dec, breakfast Bagel + Banana; should the plan add "Orange juice, 1 cup" without being asked?): "every meal get 1 drink by default. have setting in adjust to change number of drinks and to select specific drink must have, like with recipe".
**Decision** (the rest is Claude's; branch `phase-1w-drink-items`, worktree `B:\Personal\Meal-Plan_drinks`, from `combined-1u-1v` at `1421cd7`; doc numbers D-210–D-219, L-220–L-229):
- **A single item can be a drink:** My foods → a food's sheet, "It's a drink" under the meal chips (not for restaurant food). Saved in **`own_foods.course`** ('' a food, 'drink'; `ItemCourse`), **schema v17**. To the planner a drink item is course "drink" (`PlanRepository._plannerRecipe` gives it the course name; `isSide` false; `PlannerRecipe.isDrinkItem`): a meal's drink **at the meals it's ticked for** (as D-108's ticks), never a side (also not from a "Goes with" list) and never an item of a meal of single items. "Pick sides" leaves drinks out (`watchSideChoices`). The list reads "A drink for breakfast and lunch".
- **A drink with every meal but a snack by default** (`Dishes.drinks` defaults to 1; `Dishes.usualAt(slot)`, a snack's 0; `PlanSettings.planAskAt(slot)`). The usual drink is never mentioned in a meal's summary ("no drinks" or "2 drinks" when changed), takes no share of the meal's calories when nothing could be a drink there, and **never warns** when none fits (a number the owner set does: "Only 1 of 2 drinks fit dinner on …"). Old saves: every meal saved by 1k–1v wrote `"drinks": 0` whether asked or not, so a 0 there now reads as the usual drink; a number above 0 stays, and a meal with no other dish (one turned off) stays at 0. New saves write `"drinkCount"`.
- **Adjust → a meal → Drinks:** the − / + count as before, and **"Drink…"** (chips with ×), a list of the drink items and recipes tagged Drink: drinks it always has (`MealRule.drinkIds`; null: as above, so a day's meal takes every day's). Each goes on every such meal, ticked or not, even past the number (as Must include's mains, D-120); the summary says "Chocolate milk to drink".
- **A drink is a dish:** a meal of one drink and nothing else is planned (that's how "Another drink" asks the planner, see L-220). The dinner's leftovers for the next day go only to a meal that asks for a main (`mains > 0`), so a "Mains 0" lunch gets only its drink.
- **Starter list, batch 2** (`starter_items.dart`, `StarterItem.batch`; each batch added once, keys `starter_items_added` and `starter_items_added_2`, so the phone, which had batch 1, gets batch 2 at the first start of this build): **White rice** and **Quinoa** as **dry** amounts (⅓ cup (62 g) / ⅓ cup (57 g), about 1 cup cooked; the table's numbers and prices), lunch and dinner; **Toast** (2 slices (58 g), the table's white bread), breakfast; drinks **2% milk** (breakfast, lunch, dinner), **Chocolate milk** and **Apple juice** (breakfast, lunch), **Orange juice** (breakfast), **Soda** (lunch, dinner), **Sports drink** (lunch), **Protein shake** (breakfast). 2% milk and orange juice are the table's; the rest typical US labels. **Rolls and biscuits were already there** (D-130's Dinner roll and Biscuit, dinner).
- **Own foods borrow the table's cooked form** (`Food.withMeasuresFrom`), so with an own "White rice" a recipe's "1 cup steamed white rice" is still cooked rice (205 kcal, not 675).
**Why:** the owner's words; dry rice keeps the shopping list, the pantry and every recipe's "white rice" right (a cooked own "White rice" would have made every recipe's dry rice count as cooked); drinks fit the Drinks dish that already existed (D-110).
**Rejected:** drinks as sides or as items of a meal (a breakfast of milk and juice); a cooked "White rice" item; water as a starter drink (nothing to buy, no numbers); coffee and tea (brewed from grounds or bags, so a cup's price and the shopping line would be wrong).
**Revisit if:** the owner wants other drinks or ticks, a drink at snacks, drinks as Must include for the whole plan, desserts as single items too (`ItemCourse` has room), or a leftovers meal (eaten from a dinner's extra) to get a drink of its own: today it gets the dinner's drink's extra serving with the rest.

## D-220 (2026-12-22) "Goes with": one search over every side, and picked sides come off with an × (1x, no schema change)
**The owner** (session "meal-plan-repo-01", trying the combined 1u + 1v build): "when i add a side in the goes with menu, i cant search for specific ones there. and if i add one, i cant delete it from there". The sheet's only box, "Another recipe" at the bottom, searched the Library and left out everything the sheet already showed, so it never found a single item ("banana") or a side recipe. A side could only come off by finding its tick again among some 50 chips, or, for a recipe found by name, in "Side recipes". The page's chips had no × at all.
**Decision** (the details are Claude's; branch `phase-1x-sides-search`, worktree `B:\Personal\Meal-Plan_sidesearch`, from `combined-1u-1v` at `1421cd7`; doc numbers D-220–D-229, L-230–L-239; v17 is "Single-item drinks and sides" (1w), v18 "Multiple recipe variants" (1y), v19 "Period view macros" (1z)):
- **"Picked"**, right under Number of sides: every side on the list as an `InputChip` with an × ("Take off the list"), a tag as "Any Veggie". Taking one off is the same as unticking it. Sides the caller has no name for (deleted, kept for Undo, D-115) aren't shown.
- **One "Search sides" box** under Picked, with ✕ to clear ("Recipes, single items, kinds"). It filters Side recipes, Single items and Kinds of side by any part of the name, upper or lower case (`sideMatches`), hiding a section with no match, and lists up to 5 **Other recipes** (Library recipes not tagged Side, `recipeSearchProvider`) last, tapped to add. Nothing at all → 'Nothing called "…".' and "New single item". "Another recipe" is gone.
- **While typing, the box jumps to the top of the sheet** (`Scrollable.ensureVisible`, no animation, L-230), so its matches have the space above the keyboard.
- **The recipe page's chips get the × too** (`takeOffSide`): off the list and saved at once, as the page's sheet is, with "Took … off the list" and Undo. The number of sides stays; the last one off also turns "Only these sides" off. A recipe chip still opens the recipe. The editor's chips already had an × (D-190).
**Why:** the owner's words. One box at the top finds anything, wherever it sits in the sheet; a row of what's picked, each with an ×, is where you'd look to take one off.
**Rejected:** a search per section (three boxes); taking a side off only by unticking (the ticks are spread over the sheet, below the fold); deleting the food itself from the sheet (that's More → My foods; "delete it from there" read as "off this recipe's list").
**Revisit if:** the owner meant deleting a single item itself (a long-press, or an × on a food made with "New single item"); they want the Picked row hidden when empty.

## D-260 (2026-12-22) How much of a dish the owner eats: seen on the Plan tab, changed in one sheet, by a chip, a count or a weight (1ab, no schema change)
**The owner** (session "Meal item quantity editing"): "when i add a single meal item to say a meal for a day, it does not say how much ive added, and i dont have the ability to change the amount there (say i ate only a fraction of a serving or something) -- can there be a way to see how much is currently put, and some way to change that amount. sometimes it might be beneficial to be able to input a weight, in case i decide to weight the item to figure out how much im eating...". Their answers (AskUserQuestion, scenes with Banana at today's breakfast and Chili at tonight's dinner, all three recommended options):
- **Tapping a single item on the Plan tab opens "How much"** (its info page is one more tap away in that sheet, "Open its page"). Before, a tap opened the info page.
- **Recipes too, from ⋮** ("How much you eat"), no weight box; a tap on a recipe still opens the recipe.
- **The Month view's entry sheet uses the same sheet**, so one amount shows in both views.
**As built** (Claude's choices where the owner left them open; branch `phase-1ab-item-amount`, worktree `B:\Personal\Meal-Plan_amount`, from `6204645`, 1z part 1):
- **The row:** a single item always says its amount and calories under its name: "1 medium (118 g) · 110 kcal", "½ bag (14 g) · 80 kcal" (kcal rounded to 10, D-082; no calories: just the amount). A recipe says "you eat ¾" only when it isn't 1 serving (D-140's wording, now from the log's amount). An item's "N servings" (to cook) isn't shown: the amount says it. Nothing for a skipped dish.
- **The sheet** (`showAmountSheet`, `AmountChooser` in `lib/features/common/amount_parts.dart`): the meal ("Today's breakfast · one serving is 1 medium (118 g)"), "How much will / did you eat?", chips **Skipped (planned dishes) ¼ ½ 1 1½ 2 3** in the item's words ("½ bag", "3 slices"; a recipe's "1½ servings"), one tap picks and closes; then two boxes, **How many [1.5] bags** and **Weighed [42] g**, each filling the other as typed ("1.5", ".75", "1,5", "½", "3/4" all read), a live line ("1½ bags (42 g) · 230 kcal · 3 g protein") and **Save**. Every change gives a snack "Banana: ½ medium (59 g)" with **Undo**. Amounts from 0.05 to 20 servings.
- **A serving's weight** (`ServingMeasure.of` in `lib/domain/log/amount.dart`): the weight beside the food's amount ("1 bag (454 g)"), else its weight unit ("1 oz", "100 g"), else the food table's food of exactly the same name (`tableFoodNamed`: an own "Banana" of "1 medium" weighs the table banana's grams each; a volume uses the table's grams per cup). Never D-104's 100 g guess for a count. With no weight known there's no Weighed box, and a line says how to add one: 'To weigh it, add its weight on its page, like "1 bar (100 g)"'.
- **Words:** the item's unit as units.dart writes it ("½ bag", "3 slices"); a word or, with neither, the food's name made plural above 1 ("3 bars", "2 Bananas", "2 Peaches"; `pluralWord`), a size never ("2 medium"). The snack says "Chips: ½ bag (14 g)", or just "½ Banana (59 g)" when the amount already names it.
- **Where it's kept:** the planned dish's **`planned_meals.portion`** (REAL since v15, D-140), and its `food_log` row's servings too when it has one (past days kept by `keepPastMeals`, or an amount set before), so both always say the same. So the day's line (D-240), the Month view and the plan's targets follow with no new column. **Servings to cook follow in whole servings** (`PlanRepository.setPortion`): a cooked dish's servings change by as many whole servings as the owner's plate needs (3 bananas: 3 on the shopping list; ½ bag: still 1), and leftovers eaten bigger make the meal they come from cook more. Food off the plan: its log row's servings, as before.
- **Changed from D-090:** the Month view's amount for a planned dish no longer writes a log row for a day still to come (that froze the recipe's numbers early); it sets the portion like the Plan tab. Its chips gained ¼ and lost nothing (3 stays).
**Why:** the owner's words and answers; the portion already was "how much the owner eats", so seeing and setting it is the whole feature, with nothing new to keep in step.
**Rejected:** a column for grams eaten (the portion × the serving's weight says it); quarters-only chips with no box (the owner asked for any fraction and a weight); a weight box guessing 100 g for a count (it would be wrong for nearly everything); writing log rows for future meals (frozen numbers).
**Revisit if:** the owner wants the amount on the result screen's rows too, a weight for recipes (needs a recipe's cooked weight), or calories not rounded to 10 on an item's row.

## D-250 (2026-12-22) 353 more foods built in (625 in all), listed in My foods in groups; tap one to copy it
**The owner** (session "Comprehensive food nutrition list"): "can you create a comprehensive list of possible food items (ingredients) with their nutrition info to put in my foods … if i am ever inputting a recipe from scratch, i likely wont have to do any work to input … nutrition values myself". Asked (a choice of three): the foods go **into the app's built-in table, and My foods also lists them** under their own heading, searchable; tapping one makes the owner's own copy to change. (Rejected by them: putting ~600 rows into My foods itself; also the only way to keep "1 cup" right, since an own food guesses 1 ml = 1 g.)
**Decision** (branch `phase-1aa-more-foods`, worktree `B:\Personal\Meal-Plan_foods`, from `1421cd7`; **no schema change**, v16):
- **`tool/food_data/foods.py` has 625 foods (272 + 353)**, each new one from its USDA SR Legacy entry (description read, L-081) with cup, each, can and slice weights from SR's portions, a trim where something is thrown away, and a price: ERS's where it has the item (fruit, vegetables, canned), else Claude's 2025 store-brand estimate. New areas: game and deli meats, more fish and shellfish, milks and cheeses, yogurts, breads, breakfast foods, cereals, baking mixes, more beans, ~40 vegetables (incl. canned ones), ~35 fruits (incl. dried and canned), spices, sweets and desserts, dressings and sauces, condensed soups, nuts, **two new groups: Snacks, and Ready-made and frozen** (pizza, burritos, pot pie, canned chili …), and drinks (juices, sodas, teas, liquor). **Seven are set by hand** where SR has nothing (`fdc=None`, `macros=`, from typical US labels): roast beef (deli), prosciutto, oat milk, mascarpone, ravioli/tortellini, gnocchi, jarred alfredo sauce.
- **Phrases moved** to the new, closer food (they had been stand-ins): skim/nonfat/1% milk (from low-fat milk), oat milk (from almond milk), catfish, cantaloupe and honeydew (from watermelon), clementine/mandarin/tangerine (from orange), blackberry, nectarine, refried beans, split peas, collard greens and chard (from kale), lima and butter beans, acorn squash, pumpkin seeds, almond butter, kimchi (from sauerkraut), relish and capers (from dill pickles), taco shell and tostada (from corn tortillas), dark/milk chocolate (from chocolate chips), mixed vegetables (from peas and carrots). **Phrases added** to old foods: jams by fruit ("apricot jam", "orange marmalade" …) to jam, guacamole to avocado, ponzu to soy sauce, cocktail sauce to ketchup, pancetta to bacon, celery salt to salt. **`canned` links** for green beans, peas, mushrooms, potatoes, spinach, carrots, beets, peaches, pears and pineapple ("1 can green beans" is the canned food).
- **Groups:** `G("Poultry")` markers in `foods.py` start each group (17: Poultry, Beef and lamb, Pork, Fish and shellfish, Eggs and dairy, Grains, bread and pasta, Beans, lentils and tofu, Vegetables, Fruit, Fresh herbs, Spices and baking, Sweets, Oils, sauces and dressings, Nuts and seeds, Snacks, Ready-made and frozen, Drinks); `build.py` writes `foodTableGroups` (name, first index) beside `foodTable`. New foods go **at the end of their group**, so a tie between equal-length phrases still goes to the old food (D-082).
- **My foods** (`own_foods_screen.dart`): a search box ("Search foods") that stays at the top while the list scrolls (a new search shows from the top); then **Yours** (the owner's foods as before; the old explanation shows above while there are none); then a section **"Built into the app"** (ⓘ: USDA numbers for 100 g, used without typing anything; tap to make your own copy, which is used in its place) and the line "Nutrition for 100 g of each.", then each group's heading and its foods: name, "120 kcal · 22.5 g protein · 2.6 g fat · 0 g carbs" (one line at the phone's width, which "per 100 g" broke onto two), and "1 cup = 140 g · 1 = 227 g · ≈ $0.91 per 100 g". The search goes through names and every other name a food counts for (`searchTableFoods`, `lib/domain/nutrition/food_list.dart`), each word starting a word, as the ingredient pop-up does; a food found by another name says "Also for “tilapia”". Nothing found: "Nothing matches “…”. Add it with +." The list is built lazily (`ListView.builder`).
- **Tap a built-in food:** the food's sheet opens as a new food (`showOwnFoodSheet(copyOf:)`): its name ("White fish"), "100 g", its numbers (0 written as 0, so it's known, not blank), and its price for 100 g. Saved, it's one of the owner's foods and wins over the table's for that name (D-104), keeping the table's cup and piece weights (D-130); the search clears and the list goes to the top to show it under Yours.
- **The Month view's "+" sheet** (`log_sheets.dart`): with a recipe found for what's typed, it suggests 3 ingredients, not 4, so the recipe stays in sight (typing "chil" now also finds chili powder, chili flakes, canned chili and green chiles, which hid the recipe Chili below the fold).
**Why:** the owner's choice; the table is where the editor, the planner, the shopping list and the pantry already look, and it knows cup and piece weights. Adding foods there means a recipe typed from scratch counts with no typing, and My foods stays the owner's own list.
**Rejected:** seeding own foods (hundreds of rows to manage, and "1 cup" of an own food is a guess); a brand per food (D-089: names say what the food is; a few brand phrases are kept where people say the brand for the food, like "velveeta", "spam", "oreo", "gatorade", but none that's a company name before many foods, like "kraft" or "jiffy", which would keep brands in receipt names); a Food field for the group (other branches change `Food`; a separate list doesn't touch it).
**Revisit if:** the owner wants to hide the built-in list, edit a built-in food in place, or wants foods that are still missing (add them to `foods.py` and build, README); the matching changes a real recipe badly (dump it as L-260 says).

## D-270 (2026-12-27) Sharing (Phase 5): what goes online and why; Only me, Friends, Everyone
**The owner** (session "Collaborative app planning and database"): "lets start planning for how we are gonna make this app collaborative. right now, other people will download the app from a file i send them … i guess user data will have to be stored in some sort of database... since there wont be many users, this will probably be free". Their answers (AskUserQuestion, scenes with a roommate "Sam"):
- First big piece: **plan and shop together** (one calendar for Mon 4 – Sun 10 Jan; either adds Tue dinner; one shopping list, whose ticks reach both phones).
- Sign-in: **Continue with Google** (D-272).
- The order otherwise: "i dont care what comes first. you pick what makes most sense for you" (D-273).
- Asked what of theirs should be kept online, they asked back: "why do i need online stuff? is this necessary for sharing?", then "what happens if i want to share like a recipe with someone?", then: "in future, i want maybe like an instagram style interface where people can, assuming they are freinds or accounts are public, to be able to browse other people's recipes or maybe look at their plan too (for collaboration for instance). so would that need certain things to be online already?"

**Decision:**
- **Sending a recipe needs nothing online** (5a, D-273). It goes as a file through Messages or WhatsApp, and the other phone saves its own copy.
- **Online holds only what other phones must reach while yours may be off:**
  - what two phones keep changing (a shared calendar and shopping list, 5c);
  - what friends, or anyone, browse (recipes and plans set to Friends or Everyone, 5d).
- **"Who can see it"** on each recipe, and a switch for the plan:
  - **Only me:** stays on the phone, as now.
  - **Friends.**
  - **Everyone.**
  - `RecipeVisibility` gets a `friends` value (enums are stored by name, so no migration, D-020). What's in a shared group (5c) is seen by its members.
- **Never online:** the food log and weight (D-063), receipts and their text (amended by D-410: the food prices on them are, without the receipt), the pantry (until the owner asks for a shared one, 5c), the phone's settings (`app_settings`), timers.
- **No online backup of "Only me" data for now.** The owner didn't choose one: ask again once accounts exist (5e). 1g's zip is the offline backup.
- **Signed out, the app works as now.** An account is needed only to share with a group or friends.

**Why:** the owner's answers. Phones can't reach each other directly over the internet: they have no fixed address and are often not online at the same time. So something both phones reach has to hold what's shared. Holding only that keeps D-002's "private, on the phone" for everything else.
**Rejected:**
- Everything online as a backup: asked, but the owner hadn't yet seen why anything had to be online. Offered later instead.
- Phone to phone over Bluetooth or Wi-Fi: it only works in the same room, so a tick at the store wouldn't reach home.
- No online part at all: no shared list, and no browsing.

**Revisit if:** the owner wants an online backup, a shared pantry, or anything here kept off the server.

## D-271 (2026-12-27) The backend: Supabase's free plan; the app stays local-first with a sync service
**Decision:**
- **Supabase, free plan:** Postgres, Auth (Google, D-272), Storage (photos), row-level security and Realtime. One project, on the owner's account.
  - Free limits, checked 2026-12-27 on supabase.com/pricing: 500 MB database, 1 GB files, 5 GB transfer a month, 2 projects.
  - **A project with no use for 7 days is paused.** The data is kept and the project can be restored from the dashboard. The app keeps working meanwhile and syncs once the project is back.
- **Drift stays the app's database.** Screens and repositories read and write it as now. A sync service in `lib/data/sync/` copies shared rows up and down. It sits under the repositories and is never called by screens. Offline, everything works, and changes go up once online.
- **Changes to send:**
  - SQLite triggers on each shared table write `(table, row id)` into `sync_outbox` on insert and update, so no repository can forget a change.
  - A recipe's parts (`RecipeChild`, D-018) queue their recipe.
  - Rows applied from the server don't queue again: the triggers' `WHEN` checks a one-row flag that the sync service sets while applying.
- **Push:** outbox rows are upserted in batches.
  - **A recipe goes up as one row**, with its parts as JSONB (D-018: the recipe is the unit that changes).
  - Photos go to a Storage bucket at the same `photos/<uuid>.jpg` paths (D-020), shrunk first (about 1600 px, JPEG).
- **Pull:**
  - Each server table has a `server_updated_at` column, set by a trigger from the server's clock.
  - The phone keeps the last value it saw for each table (`sync_state`) and asks only for newer rows, so phone clocks don't matter.
- **Conflicts:**
  - The last change to reach the server wins, per row.
  - Deletes travel as `deletedAt` (soft delete, D-005).
  - Two ticks on the same item agree anyway. If two people edit one recipe at once, the later save wins (D-018's "revisit if").
- **Live updates:** while the app is open, Supabase Realtime reports its groups' changes, so a tick shows on the other phone in about a second. Otherwise it pulls on start, on resume and on pull-to-refresh.
- **Server schema as code:**
  - SQL files in `supabase/migrations/` in the repo, applied with the Supabase CLI (`supabase db push`).
  - Row-level security on every table: a group's rows only for its members; a recipe by its visibility (its owner, friends, everyone).
- **Keys:**
  - The project URL and publishable (anon) key go in the app. That's safe: row-level security decides what each user can reach.
  - The service-role key and the database password stay in `B:/Personal/MealPlanner_Keys/`, never in the repo, like the signing key (D-003).
- **Schema v20 is 5b's:** `sync_outbox`, `sync_state`, `profiles.user_id`, and `space_id` on the shared tables. **1d2 moves to v21.**

**Why:**
- D-005 planned for it.
- It's relational like Drift, so the tables map one to one.
- It's free at this size.
- Google sign-in, storage and live updates come in one place, and row-level security keeps the access rules on the server.

**Rejected:**
- Firebase/Firestore: a second, non-relational database beside Drift, with an offline cache that duplicates Drift.
- PowerSync or ElectricSQL: sync engines that take over the local SQLite, so all 19 schema versions and every query would be redone.
- Self-hosted PocketBase: needs a server that's always on, and the PC isn't.
- A paid plan: not needed at this size.

**Revisit if:** the free limits get close (500 MB holds many thousands of recipes; photos fill the 1 GB first), the pause causes trouble, or Supabase's free plan changes.

## D-272 (2026-12-27) Sign-in: Continue with Google
**Decision:**
- More → Account → **Continue with Google**. Android's account picker takes one tap. `google_sign_in` gets an ID token and Supabase signs in with it (`signInWithIdToken`).
- The name and photo come from Google and can be changed.
- The local "me" profile (`Profiles.isMe`) is linked to the account (`profiles.user_id`). On a new phone, signing in adopts the server's profile id, and the owner ids on that phone's recipes move with it.
- **Setup it needs:** a Google Cloud project with two OAuth clients.
  - An Android client: package `com.personal.meal_planner` plus the release key's SHA-1. Every build is signed with that one key (D-003), so one client covers them all.
  - A Web client, for Supabase.
  - Get the SHA-1 with `apksigner verify --print-certs` on a built APK, never by reading the keystore.

**Why:** the owner's choice. Nothing to type or remember, and every Android phone with Play services has a Google account.
**Rejected:**
- Email with a code: Supabase's free email only sends to the project's own team members, 2 an hour. It needs a separate mail service set up first.
- No account, only a code: uninstalling the app or breaking the phone loses the person and their place in the group.

**Revisit if:** a friend has no Google account, or someone wants an iPhone version (D-274).

## D-273 (2026-12-27) Phase 5's order: send a recipe, accounts and sync, plan and shop together, friends and browsing
**The owner** left the order to Claude ("you pick what makes most sense for you"), with plan and shop together as the first big piece (D-270).
**Decision:**
- **5a. Send a recipe.** No account, nothing online, no schema change.
  - Recipe page ⋮ → **Send** makes a `.mealplan` file (a zip: `recipe.json` and its photos) and opens Android's share sheet.
  - Tapping the file on another phone opens Meal Planner on the recipe editor, filled in. "Save to my recipes" saves it; nothing is saved before that (D-004).
  - It takes the same path as imports (`RecipeDraft`, `RecipeRepository.saveRecipe`, `lib/app/share_receiver.dart`), with an intent filter for the file.
  - Tags and ingredients match by name, and D-027's same-name check applies. A "Goes with" side recipe matches by title, or is left out.
  - It's the first build friends get, so it's also the first check on other phones (D-274).
- **5b. Accounts and sync** (D-271, D-272): the Account page, the sync service, schema v20, and the server's tables and rules. Nothing is shared yet except the profile.
- **5c. Plan and shop together.**
  - More → **Plan together** → Invite sends a link or code through the share sheet. The friend signs in and joins.
  - **Shared:** shopping periods, the planned meals and plans (the calendar), the shopping list's ticks and items added by hand, staples (`shopping_prefs`), and the recipes on the shared plan (the other phone needs them to show the meal and build the list).
  - The list itself is still worked out from the meals (D-036), so it needs no new logic.
  - **Each person's own:** Adjust's settings and presets, targets and portions (D-140), the food log, weight, the pantry.
  - Leaving a group keeps a copy on the phone.
  - **Ask the owner when building** (as scenes with real dates, L-046):
    - Does joining share the whole calendar, or are there meals only you see?
    - Is the pantry shared (one fridge)?
    - Does each meal show who's eating it (people fed per day, D-033)?
    - What's the group called (plain words, D-150)?
- **5d. Friends and browsing** (the owner's "instagram style"):
  - "Who can see it" on recipes (D-270).
  - Friends by invite, accepted by both sides.
  - A profile page with a photo grid of their visible recipes (the Library's grid) and "Save to my recipes", plus their plan if they let friends see it.
- **5e and later:** likes and comments (the tables exist, D-005), a feed, recommendations, discussion boards, an online backup (ask first, D-270), and "Update available" in the app (D-274).

**Why:**
- 5a is useful on its own, needs no setup by the owner, and puts the app on friends' phones early.
- 5b is what 5c and 5d both build on.
- 5c is the owner's first pick.
- 5d needs 5b's profiles.

**Revisit if:** the owner wants 5d before 5c, or a different piece first.

## D-274 (2026-12-27) Getting the app to friends: an APK file, one key, Google's 2027 rules
**"iPhones can't install it": superseded by D-470** (the family's iPhones, free, from a Mac).
**Decision:**
- **An APK file the owner sends**, as they said.
  - Always the same `applicationId` and signing key (D-003), so a new file installs over the old one and keeps the data.
  - A friend allows "Install unknown apps" once, for the app they open the file from.
- **Size:** today's release APK is 104 MB, with every ABI in it. For friends, build with `flutter build apk --release --split-per-abi` and send `app-arm64-v8a-release.apk`, which fits nearly every phone sold in recent years.
- **Updates:** at first, a new file each time. Later, an "Update available" line in the app (5e) that reads the newest version from the server.
- **Google's developer verification:**
  - Sideloaded apps on certified Android phones will need a registered developer. Google says this goes global in 2027.
  - Google offers a free "limited distribution" account for students and hobbyists (an email address, up to 20 devices).
  - Before the rule applies, register the package name and the key there. The owner signs up, and Claude gives the steps. Check developer.android.com/developer-verification for the rules at that time.
- **iPhones can't install it.** iOS needs a Mac, Apple's developer program ($99 a year) and TestFlight. Out of scope (D-001).
- **Other phones:** before the first file goes to a friend (with 5a):
  - an emulator image other than the S25 FE's (a Pixel, and an older Android version);
  - the arm64 APK installed fresh;
  - a quick look at each tab, the timer ring (D-100) and the scanner (Play services).

**Why:** free, no store review, and what the owner asked for.
**Rejected:**
- The Play Store: a fee, review and privacy forms. Maybe later, for many users.
- Firebase App Distribution: one more account, plus a tester app for each friend.
- GitHub Releases: the repo is private (D-011).

**Revisit if:** Google's rules change, there are more than 20 friends, or someone has an iPhone.

## D-275 (2026-12-27) 5a as built: the `.mealplan` file, what travels in it, and how it opens
**The owner:** "start building step 1, sending a recipe as a file" (D-273's 5a). The details below were Claude's to decide (memory: process choices are Claude's); none changes what D-273 promised.
**Decision:**
- **Sending:** recipe page ⋮ → **Send** (after Cook mode). The app writes `<Title>.mealplan` (`recipeFileName`: no `/ \ : * ? " < > |`, at most 60 characters) and opens Android's share sheet without Meal Planner on it. The subject is the recipe's title.
  - Sent as **`application/zip`**: messaging apps take it as a document. A custom type risked apps refusing it.
  - Android writes it into `cache/sent/` (emptied first, so only the last one stays) and hands it over through a `FileProvider` (`${applicationId}.files`, `res/xml/shared_files.xml`), which can reach only that folder.
- **The file:** a zip with `recipe.json` (`"format": "meal-planner-recipe"`, `"version": 1`) and `photos/1.jpg`, `photos/2.png`, … (`lib/domain/recipes/recipe_file.dart`).
  - **In it:** everything the editor has: name, description, photos (the cover and each step's), servings, times, effort, advance prep, storage, cost, nutrition and its source, "don't auto-plan", the source link, notes, ingredients (raw line and parsed parts), steps with groups and timers, variants, tools, tags, sides.
  - **By name, not id:** tags (`{name, kind}`), a variant's cooking method, "Goes with" (a side recipe by its name; a side tag as `{name, kind}`).
  - **Not in it:** rating, favorite, comments, cooking history, versions (D-230), owner and visibility. They're the sender's own. On the other phone, the editor's same-dish check (D-230) offers to make it a version of theirs.
- **Opening:** a tap on the file in Messages, WhatsApp or Files (VIEW), or Share → Meal Planner (SEND). The intent filters take `application/zip`, `application/x-zip-compressed` and `application/octet-stream`, plus a VIEW of any type whose path ends in `.mealplan`.
  - So Meal Planner also shows in the "Open with" list for other zip files. If one is opened with it, the app says "This file isn't a recipe from Meal Planner."
  - Android reads the file off the main thread and gives Dart the bytes, at most 40 MB (`maxRecipeFileBytes`, `MAX_FILE_BYTES`).
  - Flutter's own deep linking is off (`flutter_deeplinking_enabled` false). It took the file's `content://` address for a page (L-280). The app has no deep links.
  - `/recipe/received` (`ReceivedRecipeScreen`) shows "Opening the recipe…", then the **recipe editor, filled in**, with the card "Sent from Meal Planner. Check it over, then Save." Nothing is saved before Save (D-004). A discard deletes its photos too.
- **The Save button stays "Save"**, not D-273's "Save to my recipes": the app bar has no room for it, and imports already work that way ("Check it over, then Save").
- **Matching on the other phone** (`RecipeFiles.open`, `lib/data/sharing/recipe_files.dart`):
  - Tags by kind and name, ignoring case and spaces. As with imports, a received recipe never makes tags.
  - A side recipe by its name (`recipeNameKey`): a Library recipe before a single item's.
  - Tags and sides the phone doesn't have are left out. The card names them: "Not added, as you don't have them: the tag Street food; the side Kimchi slaw."
  - Every variant, step and ingredient gets a new id, so the same file can be opened twice, or a recipe sent back, without clashing.
  - A sample recipe there is an ordinary one here ("Remove the samples" mustn't take it).
- **Reading is lenient:** a field of the wrong type or an enum value this app doesn't know (a newer app's) is skipped, not an error. A file without the format marker, a title or a readable `recipe.json` is "not a recipe". Photos are read only from `photos/`, by a plain name with an image extension.

**Why:** the owner asked for 5a as designed. Names travel because ids mean nothing on another phone. Leaving out unknown tags keeps the receiver's tag list theirs (importers do the same). Bytes go over the method channel, so Dart never deals with another app's file paths or permissions.
**Rejected:**
- `share_plus` and `receive_sharing_intent`: one more native plugin each, against the app's own share channel that already works (`MainActivity.kt`).
- JSON with photos in base64: a third bigger, and D-273 named a zip.
- Making the missing tags on Save: the editor has no "new tag" waiting state, and a tag the owner never picked would clutter their list.
- A custom MIME type: some messaging apps refuse types they don't know.

**Revisit if:** a messaging app on a real phone won't send it or won't open it in Meal Planner (try WhatsApp, Google Messages, Samsung's Quick Share); friends want the missing tags added; or 1g's backup zip should share this format.

## D-276 (2026-12-27) Google sign-in stays in "Testing" for now; friends are added as test users
**What happened:** in Google Auth Platform → Audience, "Publish app" was refused: "To publish your app, you must complete your configuration on the Branding page" (it wants a home page and a privacy policy link, which the app doesn't have).
**Decision:**
- The OAuth app stays in **Testing**. Audience → Test users lists who can sign in (at most 100). The owner's Gmail first; a friend sends theirs and the owner adds it before the friend taps Continue with Google.
- Testing's 7-day expiry applies to Google's own tokens. The app only uses the ID token once, to start a Supabase session (D-272), so it doesn't sign people out weekly. **Check this in 5b** by signing in, then opening the app again more than 7 days later.
- **Publish later**, when friends are many or adding them gets tedious: a simple home page and privacy page first (where to host them is still open; the repo is private, D-011).
**Why:** it's the shortest way past the refusal, it changes nothing in the app, and a few friends fit easily.
**Rejected for now:** writing and hosting a privacy policy before the first sign-in works.
**Revisit if:** a friend can't sign in ("Access blocked: app not verified" / "has not completed the Google verification process" means they aren't on the list), sessions expire after 7 days, or more than about 20 people need access.

## D-277 (2026-12-27) 5b in two parts: the account now; the sync service with 5c's first shared table
**Decision** (Claude's, on how to build; memory: process choices are Claude's):
- **5b part 1 (built, `phase-5b-accounts`):** More → Account → Continue with Google (`google_sign_in` 7 → ID token → Supabase `signInWithIdToken`), who's signed in, Sign out; the More row says who or "Not signed in". The server's `profiles` (row-level security: own row only). **Schema v20 = `profiles.user_id` only.**
- **Linking on sign-in** (`AccountRepository.link`):
  - the account has no profile on the server: the phone's profile goes up with the phone's id;
  - it has one (made on another phone): this phone takes that id and name; recipes, comments and likes move to it (insert the new row, move references, delete the old: foreign keys are on);
  - the phone was linked to a different account before and this one has none: a new id, so two accounts never share one.
  - The name: the phone's if changed from "Me", else Google's. If linking fails, the person is signed out again.
  - `RecipeRepository.meId()` is no longer cached, as the id can change.
- **The account code sits behind `AccountBackend`.** `SupabaseAccountBackend` starts in `main()`. Tests and a failed start get `NoAccountBackend` (the button is off, with a line saying so), so no test touches the network.
- **Part 2, the sync service** (`sync_outbox`, `sync_state`, triggers, `space_id`; D-271), is built **with 5c**, when there's a shared table to sync and to check it on. So D-271's other v20 tables move to **5c's schema (v21)**, and **1d2 moves to v22**.
- Not in part 1: changing your name, the Google photo on the phone (the server stores `photo_url`), sign-in sessions checked after 7 days (D-276).
**Why:** a sync service with nothing to sync can't be checked for real. The account works and can go on the phone now.
**Revisit if:** the owner wants something synced before 5c (for example an online backup, D-270).

## D-278 (2026-12-27) 5c as the owner wants it: shared plans live in the Plan tab, with an owner; pantries are shared on their own
**The owner's answers** (asked as scenes with "Sam" and the week Mon 4 – Sun 10 Jan 2027, L-046):
1. **A meal can be "just me":** everything on a shared plan is shared, except a meal marked "just me". That one stays on your phone, off the others' plan and shopping list.
2. **Pantry:** "add option to share pantry with others (like roomates or family for ex). independent of shared mealplan, which could be for a gathering where igredeints are not shared but meals are. btw, shared pantry should still be in pantry tab. pantry tab needs to be able to toggle between pantires of different houses. should show somewhere that a given pantry is shared."
3. **Who's eating:** each meal shows the people on the plan; tap someone off (Sam is out Thursday), and the amounts and the shopping list shrink to match.
4. **Where it lives:** "it should not be a new page in more. it should still be part of plan tab. will show somewhere that a plan is being shared between people. one person is owner (default person who created and shared. can be transferred). owner can delete plan. others can leave plan."

**Decision:**
- **Sharing a plan is done from the Plan tab**, not More (this replaces D-273's "More → Plan together"). A shared plan shows that it's shared, and with whom.
- **Each shared plan has an owner:** whoever created and shared it, and the role can be handed to someone else. The owner can delete the plan; the others can leave it (and keep a copy, D-273).
- **Pantries are shared separately from plans.** The Pantry tab switches between pantries ("houses"), and a shared one is marked as shared. A shared plan doesn't share a pantry: a gathering shares meals but not ingredients.
- **"Just me" meals** and **who's eating** (per meal, by person) as in answers 1 and 3.
- Still open; asked next: how a shared plan sits beside your own week on the Plan tab, whose shopping list a shared plan's food goes on, and which pantry a list checks against.

## D-279 (2026-12-27) 5c, the rest: two Plan views, claiming dishes, sending list items, a pantry per plan
**The owner's answers** (scenes: a game night on Sat 9 Jan 2027 with 4 friends, an "Apartment" pantry with Sam):
1. **Two views on the Plan tab:** "i want one view to show all my plan for the week, including shared (cause i still eat that) so i can continue tracking like nutrition. note that the shared plan will cook for multiple people, so it needs to say how many people its for and for how long so i know how much of it i will be eating for keeping track nutrition... and then i want a separate togglable view that shows just shared plans".
2. **Shopping:** "people should be able to claim dishes on shared plan, and then it adds item to a lsit according to what that person claimed. separately, shopping lists should be able to be shared (whole lists, or just selected items on the list) and sent to other people (say i want to tell my dad to get certain items from the list)".
3. **Pantry for a list:** pick one per plan.

**Decision:**
- **The Plan tab has a view switch:**
  - **Mine** (the default): your own meals plus the shared plans' meals you're eating, in one calendar, so the day totals and food log keep counting them (D-240). A shared meal shows how many people it's for and how many days it lasts, and your portion (D-140), so the nutrition counts only your share.
  - **Shared:** only the shared plans, each marked with who's in it.
- **Claiming:** on a shared plan, a person taps "I'll make it" (claim) on a dish. Its ingredients go on **that person's** shopping list. An unclaimed dish is on nobody's list yet and is shown as unclaimed.
- **Sending list items:** the Shopping tab's share sends the whole list as text, as now. New: select some items and send just those. It goes as text through the share sheet, so it works with someone without the app ("Dad"). A live shared list isn't part of this.
- **A pantry per plan:** each plan (your own, and each shared one) is tied to one pantry, or none. Its shopping list's "You probably have" checks only that pantry.
- **Build order** (Claude's, D-273's spirit; each part is tried on the phone before the next):
  1. **5c-1:** the sync service (D-271, D-277; schema v21) and shared plans: share from the Plan tab, invite by link through the share sheet, owner / transfer / delete / leave, the Mine | Shared views, "just me" meals, who's eating, and your portion of a shared meal.
  2. **5c-2:** claiming dishes onto your list.
  3. **5c-3:** shared pantries: the Pantry tab's switch, "Shared with …", the pantry picked for each plan.
  4. **Any time (no server):** send selected list items.
- **Still to ask when building 5c-1** (as a scene): does "Mine" show every meal on a shared plan you're in, or only the ones you're ticked as eating (D-278's who's eating)? Default if not asked: only the ones you're eating.
- **Answered 2026-12-27 (D-280):** only the ones you're eating.

## D-280 (2026-12-27) 5c-1: the owner's answers on views, claiming and deleted plans
*(On screen "Not claimed" is "Needs a cook", and Mine is "My plan", since D-405.)*
**The owner's answers** (session "Accounts and sync setup", part 4; scenes with Game night on Sat 9 Jan 2027, Sam and Alex):
1. **Mine shows only the shared dishes you're eating.** A dish you tapped yourself off is only in the Shared view. (D-279's open question.)
2. **A dish on a shared plan is on nobody's shopping list until someone taps "I'll make it".** This holds even for a week you share from your own plan: its meals go on the shared plan unclaimed.
3. **If the owner deletes a shared plan, its meals disappear from everyone's plan.** Leaving a plan yourself still keeps a copy of what you were eating (D-273).
4. **Mine | Shared are tabs under the title**: "shared should still have period and month view". So both tabs have List | Month. (The owner turned down a third "Shared" button beside List | Month.)
5. **Shared → List steps through one shared plan at a time** (‹ Game night · Sat 9 Jan ›), the way Mine → List steps through shopping periods. Shared → Month shows every shared plan's dishes together.
**Revisit if:** the owner, after trying it, wants unclaimed dishes on someone's list, or a different frame for Shared → List.

## D-281 (2026-12-27) 5c-1 as designed: claiming included, invite codes, worked-out servings, hidden recipes of others
**Decision** (Claude's; memory: design details and process are Claude's; the owner approved the plan). The full plan, with the screens drawn out, is **`docs/PLAN_5c1.md`**: follow it.
- **Claiming moves into 5c-1** (it was 5c-2 in D-279). With D-280's "nobody's list", a shared plan's food would otherwise be on no list with no way to change it. 5c-2 is now empty; 5c-3 (shared pantries) follows.
- **Invites use a code** (8 characters without look-alikes, shown as `K7QM-4X2P`), sent as text through the share sheet. Join is Plan → Shared → ▾ → Join with a code. A link can't work: the app owns no web address for an Android App Link, and messaging apps don't make custom-scheme links tappable.
- **Servings to cook a shared dish are worked out:** 1 per person eating (members not tapped off, plus guests), plus the eaters of its leftovers, plus the cook's "extra". Each person's portion stays on their phone (local `portion`) and changes only their own nutrition.
- **Others' recipes come down** (the dish needs them) **but stay out of the Library and the planner**; their page shows "Sam's recipe" and Save to my recipes.
- **No generating on a shared plan in 5c-1.** Dishes are added by hand, or brought along by "Share these days…".
- **Sync:** plans and members are written on the server only through RPCs (security definer); dishes, who's eating and recipes are pushed from phones through an outbox filled by SQLite triggers. Pulls overlap by 5 s, because commit order doesn't follow `server_updated_at` order. A row still waiting in the outbox isn't overwritten by a pull.
- **Photos** of recipes on shared plans go to a Storage bucket `photos` that signed-in users can read (paths are random UUIDs). Revisit in 5d, when recipes have "Who can see it".
**Why:** the owner's answers (D-280) and D-271's design; each choice keeps 5c-1 usable on its own when tried with a friend.
**Revisit if:** a tappable invite link becomes possible (a web address the app owns), or the photo bucket needs tighter reading rules.

## D-282 (2026-12-27) 5c-1 as built: the details the plan left open
**Decision** (Claude's, while building D-280/D-281 on `phase-5c-shared-plans`; the owner hasn't tried it yet). Where these differ from `docs/PLAN_5c1.md`, this wins.
- *(Since D-435 the owner has Leave plan too, which hands the plan over on the way out.)* **The owner can't leave** (the server refuses: `owner_cannot_leave`), so the owner's menus show Delete plan instead of Leave plan; to leave, they make someone else the owner first (People → ⋮ → Make owner, which asks).
- **Anyone in a plan can add, move, swap and delete its dishes** ("Delete for everyone", with Undo), not only the owner: it's a shared list among friends. Only the plan itself (name, dates, delete, owner) is the owner's.
- **"+" on a shared day adds a recipe** (your own, from the picker); sides and single items aren't offered there yet. A shared plan is at most 31 days.
- **Mine → List shows shopping-period days only**, as before, so a shared dish on a day no period covers appears on Mine → Month and on Shared, not on Mine → List.
- **Moving a shared dish** (drag or Move) is limited to its plan's days; the repository clamps too.
- **Put on Game night** (your own dish's sheet, when a shared plan covers its day) moves it there unclaimed as a new row; Undo brings yours back. **Just me** does the reverse.
- **Your own recipe used on a shared plan goes up with it** (and again when you change it). Someone else's recipe is read only on your phone: no favourite, rating, versions or Add to plan; **Save to my recipes** makes your own copy (new ids, its own photo file), refused if you have one of that name (D-027).
- **Photos aren't shrunk before upload** (D-271 said ~1600 px): the editor's picker already gives 1600 px, and the bucket refuses files over 10 MB (those stay on the phone and the recipe goes without them). A photo goes up once (its name is a new UUID when it changes). A downloaded photo keeps its name in `photos/`; a name that isn't a plain file name is refused.
- **A recipe row the phone can't read gets a stand-in** ("Recipe") instead of stopping the pull.
- **Invite with no share sheet** (widget tests) copies the invite to the clipboard instead.
**Why:** each keeps the feature small and safe to try with a friend; none changes what the owner decided in D-280.
**Revisit if:** the owner wants owner-only dish edits, sides on shared days, or shared dishes on Mine → List outside shopping periods.

## D-283 (2026-12-28) A dish you said you'd make is on Shopping even without a shopping period
**The owner's words:** "if no period yet and say will make something, does not create shopping period, but ingredients do show up in shopping anyway. if a period is made that includes the ill make it meal, then that meal shows up as normal."
**As built** (the details are Claude's):
- Each shared plan with claimed dishes from today on, on days no period covers, has **a list of its own** on Shopping, under the plan's name ("For tomorrow · no shopping period yet · 6 to buy"). It's a chip after the periods' when there are any. `ShoppingTrip` (`lib/domain/shopping/shopping_trip.dart`) is a period's list or a shared plan's.
- It opens first when no period is under way and its first dish is before the next period; else the periods' rules stay (D-036, D-040).
- **No period is ever made by claiming.** When a period comes to cover the dish (New period, Change dates, saving a plan), the dish leaves that list and is on the period's: `ShoppingRepository.takeOverShared` copies the ticks of that dish's items and moves unticked hand-added items, so nothing bought is bought twice. A tick the period already has wins.
- Its ticks are `shopping_items` rows under day 1970-01-01 with keys `plan:<id>/<key>`, so a period ending on the plan's last day never shares them. No schema change (still v21).
**Revisit if:** the owner wants own dishes on days without a period on Shopping too, or one list for all shared plans.

## D-290 (2026-12-28) 5c-3: the owner's answers on shared pantries
**The owner's answers** (session "Shared pantries"; scenes with Sam and a shared "Apartment" pantry):
1. **When you leave, the food stays for the others** and goes from your phone. Your own pantry isn't touched.
2. **No deleting while someone else is in it:** "if i leave apartement, the food is still theoretically there unless it gests thrown out. if someone else is living there and is part of shared pantry, the food should still be there".
3. **Each person picks the pantry a shared plan uses, on their own phone.** One person's pick changes nothing for the others.
4. **Yes to adding the new tables to the owner's Supabase**, and to running the privacy check there with made-up people (it undoes itself).
**Revisit if:** the owner wants to take someone out of a pantry (someone who moved out without leaving): not possible yet.

## D-291 (2026-12-28) 5c-3 as built: no owner, one pantry shown at a time, moving is copy and delete
**Decision** (Claude's; the plan is `docs/PLAN_5c3.md`; the owner hasn't tried it yet).
- **A shared pantry has no owner.** Anyone in it renames, invites and leaves. "Stop sharing" is offered only to the last person in it: the food moves to their My pantry, with Undo. The server refuses it otherwise (`not_alone`), and refuses the last person leaving (`last_member`).
- **The Pantry tab shows one pantry at a time.** With no shared pantry it looks as before, plus a ⋮ with New shared pantry and Join with a code. With one, the title is the switch ("Apartment ▾"), and a strip shows who's in it, whether your meals use it, and Invite. It opens on the pantry your own meals use.
- **"+" and a scanned receipt go to the pantry shown**, and their button and message name it.
- **Making one** offers "Bring my N items" (on) and "Use it for my meals" (on). **Joining** offers the same, but bringing is off: it may be someone else's home.
- **Which pantry a plan uses:** Shopping → ⋮ → Pantry it checks, Pantry → ⋮ → Pantry for your meals, Plan → Shared → ⋮ → Pantry for this plan. A shared plan with no pick uses the same one as your own meals. "None" puts everything on the list. A pick whose pantry is gone counts as not made. For the owner's own plan the pick covers all periods.
- **Moving an item copies it and soft-deletes the old row**; `shared_pantry_id` never changes from one pantry to another or back to null, or the people in the old one would never hear that it left. My pantry → shared changes the row in place.
- **What a meal took (`pantry_uses`) stays on the phone** that marked it Made, so only that phone can put it back.
- **Two people changing the same item at once: the last change wins** (as in 5c-1).
- **Marking someone else's dish Made takes from nobody's pantry**, as before: only the person who claimed it takes food out.
**Why:** it follows from "the food is still there" (D-290): a home's food belongs to whoever lives there.
**Revisit if:** the owner wants all pantries on one screen, the pick per period, or a way to take someone out.

## D-284 (2026-12-28) Sending some of the shopping list: pick items from ⋮, sent as a short text
**The owner's words:** "Send part of your shopping list: pick a few items and text them to someone." (D-279, answer 2: "say i want to tell my dad to get certain items from the list".)
**As built** (the details are Claude's):
- **Shopping → ⋮ → Send some items** starts picking: ✕, "N selected", Select all, Send. A tap or a press picks an item; round marks instead of tick boxes, so it doesn't look like ticking off. The "+" hides. The share button still sends the whole list in one tap, as before (D-279), and press and hold still opens an item's sheet when not picking.
- **Any item can be picked,** also under "You probably have" and ticked ones. Select all takes what's left to buy.
- **Send** opens Android's share sheet (as text, so the other person needs no app). The text is "From my shopping list:" and "• Garlic: 2 cloves" lines in store order. No dates, aisle headings, "optional" or "freeze it": those are for the cook.
- **Nothing is ticked off by sending:** Android doesn't say whether it was sent, and sent isn't bought. Picking ends once the share sheet opens. Back, ✕ or switching lists ends it too.
**Rejected:** press and hold to start picking (it opens the item's sheet, D-036); a menu on the share button (one more tap for the whole list).
**Revisit if:** the owner wants sent items marked ("Dad's getting it") or left out of "to buy".

## D-300 (2026-12-28) Shop for chosen recipes without planning them (1d2, schema v23)
**The owner's answers** (scenes: a period Mon 28 Dec – Sun 3 Jan with Tacos planned; Chili and Pancakes picked in the Library):
1. **Which list:** the same one. They join the period's list and amounts add up; with no period they get a list of their own until one is made.
2. **After buying:** "Stays until I remove it": Chili stays, crossed out, until its × is tapped.

**As built** (the details are Claude's):
- **Library:** select recipes, then the cart ("Shop for these"). They go on the list at the servings each recipe makes, and the Shopping tab opens on that list, with Undo. A tile with versions stands for the version it shows.
- **Recipe page:** "Shopping list" under the ingredients (D-053 item 1): what the servings shown need, by aisle, with what the pantry has, and "Add to shopping list". It stays on the recipe.
- **Shopping tab:** "Also for" (or "For") under the header, a chip per recipe ("Chili · for 4"): a tap opens its servings and its page, × takes it off with Undo.
- **Which period:** they're on the list that opens by itself (D-036's rule, from planned meals only), one list only (`_chosenTrip`, `shopping_providers.dart`). Nothing ties a recipe to a period, so making, changing, ending or deleting one never loses it. The own list is `ShoppingTrip.chosen`.
- **Ticks:** a planned meal's tick is the list's (`shopping_items`); each chosen recipe keeps its own bought keys (`chosen_recipes.bought`, a JSON list). An item is ticked when it's bought for everything that needs it. Bought for Tacos before Chili was added, the row asks only for Chili's share; the item's sheet says "bought" next to the rest.
- **Choosing a recipe that's already there** sets its servings and starts it unbought again (needed, since they stay until removed).
- **Freezing:** none, as no day says when it's cooked. **Pantry:** the list checks it as for any item, but only a planned meal marked Made takes food off it.
- **Schema v23:** one table, `chosen_recipes` (v22 is the shared pantries').
**Rejected:** copying ticks to the next period (Tacos' onions would look bought because Chili's were); a hidden planned meal without a day (every plan query would need to leave it out).
**Known:** planning a recipe that's also chosen counts it twice, until its × is tapped.
**Revisit if:** the owner plans what they've already chosen and minds the double count, or wants to pick which period a recipe joins.

## D-301 (2026-12-29) Friends and browsing (5d): the owner's answers
**Point 1's side panel: superseded by D-306.**
1. **Where other people's recipes are** (the owner's words): "in recipe library, there needs to be a home tab, that shows recommended recipes from across the users (most highly rated? most similar to your tastes?? might have to implement some sort of likes system). needs to be a search bar to search for recipes here. should be able to save recipes found here. another tab needs to show all your personally saved recipes (this is the library view we already have). another tab should be the friends tab. when in this tab, a panel that opens from the side should list friends, and searchable. when friend is clicked on, brings to their recipes page. can also search for non friends here. if not private, should be able to look at their recipes page too. can send friend requests."
2. **What a new friend sees of your existing recipes:** all of them, later ones too. The odd one can be set to Only me.
3. **Typing someone's friend code:** "You're friends right away."
4. **A stranger who finds you by name:** sees your recipes too. **Accounts start public**; Private account is a switch.
5. **The Library opens on Home.**
6. **Server:** the owner said yes to the tables and rules for friends, and to likes, friend requests and searching people by name, once built and tested. Promised: only additions, a check with made-up people that undoes itself, and emails never shown.
**Builds on D-005** (`visibility`): it now has Friends too, and a new recipe starts as Everyone. Until now nothing used it and every recipe was private.
**Revisit if:** people the owner doesn't know start using the app (public by default is a choice made for a small group).

## D-302 (2026-12-29) Friends and browsing as built (Claude's choices; `docs/PLAN_5d.md`, schema v24)
- **Library:** Home | Mine | Friends. Signed out it opens on Mine; the last tab is kept while the app runs. The "+" is hidden on Friends. The Friends tab counts the people asking.
- **Who can see it:** Everyone / Friends / Only me, in a recipe's menu and for several at once (the eye while selecting), for the whole dish with its versions, with Undo. **Private account** (More → Account) caps everything at friends.
- **Browsing is online, only through RPCs.** The read policies on `recipes` and `profiles` are never widened: sync copies every row they allow to the phone.
- **Only me or deleted** empties the recipe on the server and removes its photos, unless a shared plan has ever used it.
- **Likes** are separate from your own stars: a count on the recipe, never who. Stars, favorites and what you cook never leave the phone, so "For you" is sorted on the phone.
- **A recipe saved from someone is a copy that starts as Only me,** so a friends-only recipe isn't passed on.
- **Photos** are readable only with a recipe you may see (before: any account could read all of them, D-280).
- **Tightened:** a shared plan lets its people read a recipe only when the recipe's owner is or was on that plan.
- **Told once:** a card on Home says other people can see your recipes too, and the sign-in says so.
- **Left for 5d-2:** friends seeing your week (PLAN.md, "their plan if they share it").
**Rejected:** showing who liked a recipe; the server ranking by your ratings (they'd have to be uploaded).
**Revisit if:** the server's 1 GB fills up (photos go up unshrunk), or "For you" gets slow with hundreds of recipes (it fetches the 200 newest and the 100 most liked).

## D-303 (2026-12-29) When Friends asks the server again (Claude's choice, after the two-device try; amends D-302)
**There's no panel any more (D-306): asked again when the tab is tapped, when the app comes back, and by pulling down.**
- **Friend requests are asked for again** when the Friends tab is tapped, when its panel opens, and each time the app comes back. Before: only by pulling down, or after 10 minutes away, so a request could sit unseen behind an open panel. Home and the friends' recipes keep the 10 minutes.
- **Someone else's recipe page:** no "Goes with" (it's read only, D-281), and "In your recipes" in place of "Save to my recipes" when one of yours has its name.
**Rejected for now:** live updates for requests (one more thing on the live connection for something rare).

## D-304 (2026-12-29) The Plan tab's List: a day's numbers in columns with target bars, not a sentence (1ac, no schema change)
**The owner:** "the nutrition information in the list plan view is kinda cluttterd. can we make look nicer". D-240's line wrapped over two or three lines a day, with up to nine numbers in it.
- **Under each day's heading, side by side:** Calories, Protein, Fat, Carbs, Cost: a small label over the number (as on the recipe page, D-084), and a thin bar towards its target when there is one. Always five equal columns, so they line up from day to day. A full bar means the target is reached or passed: no other color, never a warning (D-102).
- **The target numbers moved to a tap:** a sheet with each number "2,380 of 2,450", a bigger bar, and the food with no calories or no price, all named.
- **"+" after a number** ("$10.00+", "74+ g") says some food that day lacks it, so a missing number still never passes for 0 (D-240). "–": no food has it. When no food has any number, the day keeps one plain line: "No calories for Banana".
- **No "≈" in the row** (as D-084); the sheet says "estimated". TalkBack still reads D-240's whole sentence (`dayTotalsText`).
- What counts, and which targets, is unchanged (D-240). Code: `lib/features/plan/day_totals.dart`.
**Rejected:** targets in the row (that was the clutter); calories and protein only (the owner asked for macros and cost, D-240); a color for each macro.
**Not changed:** the result screen after Generate has a line of the same kind (`dayTargetText`, D-109, D-140). Offer the same look there.
**Revisit if:** the owner wants the target numbers back in the list, or fewer columns.

## D-305 (2026-12-29) Usernames: @samlee tells two Sam Lees apart (server only, no schema change)
The owner asked whether names are unique "so can search for people and distinguish between people with same name", and said "add usernames" to the proposal below.
- **Everyone has one, made for them** from their name when they first sign in: samlee, then samlee2 for the next Sam Lee. Accents are dropped (José → jose). A name with nothing to use ("Me", another alphabet) gives cook, cook2; a two-letter one gets _cook. **Never from the email.**
- **Rule:** 3 to 20 small letters, digits or _, a letter first. Capitals typed become small ones. The same rule in `usernameProblem` (`lib/domain/sharing/social.dart`) and in the server's table.
- **Shown** as @samlee under the name in the Friends panel (search, requests, friends, waiting) and on a person's page, never cut off: its end is what differs. Not on recipe tiles.
- **Search people** finds names and usernames; "@sam" usernames alone; an exact username comes first.
- **More → Account → Username** changes it, any time. Taken or bad is said in place. The old one is free for anyone at once.
- **Server:** table `usernames`, not a column of `profiles`: people write their own profile row straight from the phone. It's reached only through RPCs (`set_username`; `person_card`, `my_friends` and `search_people` say it too). A trigger on `profiles` makes it. Builds from before it ignore the new key.
**Rejected:** asking for a username at sign-in (one more step); making it from the email (D-301: emails are never shown); finding people by friend code without adding them (a code is a yes, D-301).
**Revisit if:** people the owner doesn't know start using the app: then a freed username should stay reserved for a while, and names like "admin" be refused.

## D-306 (2026-12-29) Friends is a list of people, and someone's page can be sifted like Mine (replaces D-301's side panel; no server or schema change)
The owner, after opening it on the phone: "before i select a freind, it shows a bunch of recipes... i think freinds view should have search bar and list of people below, and when person clicked on, opens their recipes (if not private), has option to sift through their recipes like sifting through your own".
- **Friends tab:** a search box, then the people: requests, friends, waiting; then Type a code, Send my code, My page *(in the ⋮ menu now: D-340)*. Typing finds friends at once and everyone else by name or @username. The side panel, its app bar button and the mixed grid of friends' newest recipes are gone. Home still has friends' recipes among everyone's.
- **Someone's page:** the search (names and ingredients) and Mine's chips, by the same rules (`BrowseFilter`, `lib/domain/sharing/browse_filter.dart`). They stay on screen while scrolling. Someone private who isn't a friend: "Ben's account is private", no search.
- **Claude's choices:** "Liked" in place of Favorites, which are for your own recipes; only the tags that person's recipes have, so no choice is a dead end; a kind of tag none of them has gets no chip. The filter works on the phone, on what the page fetched. My page has it too, without Liked.
**Rejected:** a filter for friends' recipes on Home (not asked for).
**Revisit if:** the owner misses seeing friends' newest recipes in one place, or someone has so many recipes that their page loads slowly (it fetches all of them).

## D-307 (2026-12-29) Every recipe tile shows its views, likes and comments, also at 0 (no server or schema change)
The owner: "when looking at other peoples recipes, it should show number of views, likes, and comments under tile".
- **What was wrong:** 5e had the numbers, but left out the ones at 0. With a few people nearly all are, so tiles showed nothing.
- **Now:** eye, heart, speech bubble, in the owner's order, always all three, on a line of their own under the tile: Explore, a person's page, My page, For you and Home's sideways rows. The heart is filled once anyone likes it.
- **Claude's choices:** a line of its own, so it no longer shares its width with the bookmark; made smaller rather than cut off when the numbers or the phone's text are big; opening a recipe shows your view on its tile at once (`viewCountsProvider`), as likes and comments did.
- **Under your own recipes too** (Mine; the owner: "my rcipes should also show views, likes, and comments"). Asked from the server (`person_page` for yourself, `mySocialProvider`) when Mine opens and when the app comes back; offline it keeps what it had. Claude's choices: "Only me" with a lock in place of the numbers on a recipe nobody else can see; nothing until the server has answered, and no line at all signed out. A tile with versions shows the numbers of the version on it.
- **Mine's search box** is as far down as Explore's and Friends' (the owner: "a little high up"): 8 above it, was 0.
- **Not changed:** Home's full posts say likes and comments in words, only when there are some, and no views; the recipe page leaves out 0 likes and 0 views.

## D-310 (2026-12-29) Comments, views and names on likes (5e; amends D-302's "never who")
The owner's answers: friends' names on likes, everyone else counted; new comments told when the app is opened.
- **Likes:** "You, Sam and 3 others". Only friends of yours are named, two at most; anyone else is a number.
- **Comments:** anyone who can see a recipe or post can comment, with their name, up to 1,000 characters. You delete your own, and any on what's yours, with Undo by whoever deleted it.
- **Views:** each person counts once, you never on your own. Nobody is told who.
- **The bell** in the Library's bar, with a number, also on the Library icon as the app opens on Plan: comments on what's yours (or after yours), likes, friend requests and yeses, and a friend who made your recipe. No phone notifications.
- The recipe page's old private comments are now **"My notes · Only you see these"**. They never go online.
**Rejected:** phone notifications (the owner chose the bell); saying who viewed.
**Revisit if:** strangers use the app: comments then need blocking and reporting.

## D-311 (2026-12-29) Library: Home | Explore | Mine | Friends; Home is a feed (5e)
*(The bottom tab says Recipes since D-405.)*
- **Explore** has the search, the filters (cuisine, method, meal, time, cost) and the sorting (for you, most liked, most viewed, newest, cheapest, quickest). Home has no search.
- **Home:** friends' news by time, then recipes you may like as full posts, with sideways rows in between, each with See more: **For you** (its own page, not a fifth tab), **People you may know**, **Popular this week** (opens Explore, most liked first). Empty rows are left out.
- **Claude's choices** (`buildFeed`): three or more recipes by one person on one day are one post; a friend's recipe is news for 60 days; a recipe shows once; Popular picks before For you, or the most liked would always be in the other row; your own like alone makes nothing popular; half the picks are in the row and half are posts, or a small circle's Home would end at once.

## D-312 (2026-12-29) "I made this" posts (5e, schema v25)
- **Never by itself.** You press Post: from Home's "What did you make?", a cooked meal's sheet once it's Made, or a recipe's menu. A meal counted as made for you (D-065) offers it, no more.
- **For friends only**, on a public account too: what you cook has been private until now. The card about being seen says "unless you share it".
- **Whose recipe:** a post about a copy you saved leads to the original while you can open it (`recipes.copied_from`, schema v25, on this phone only). Copies saved before v25 lead to your copy.
- **An Only me recipe:** friends see its name and can't open it; the sheet says so.
- A photo is optional (several since D-360); without one the recipe's own is shown. No editing: delete it and post again.
**Rejected:** posting on Made (the owner chose "posts you choose to share").

## D-313 (2026-12-29) People you may know (5e)
- Friends of your friends first, by how many you share, then open accounts by how many recipes they show. A **private account only with a friend in common**. "2 friends in common" is a number; it never says who.
- Not people you've asked or who've asked you: they're under Friends. × takes someone off for good (on this phone only), with Undo.
**Revisit if:** many strangers join: open accounts with nothing in common may then need leaving out.

## D-320 (2026-12-29) Boards, a place to talk about cooking (5f): the owner's answers
"i am thinking of adding reddit-style discussion boards, where people can post questions and just talk about cooking and stuff in threads".
- **Everyone in the app sees every post.** People make their own boards. Up and down votes.
- **Boards has its own button in the bottom bar, in Pantry's place**; Pantry goes inside Shopping (D-321). It opens on posts from every board.
- **Whoever made a board, and the owner on any board,** can take a post down.
- **A post can have** a recipe, photos, web links, "whatever we may be forgetting lol". Claude added, and the owner approved with the plan: search, editing, @names, polls, "This helped". Photos, polls, "This helped" and the bell are part B (`docs/PLAN_5f.md`).
**Rejected:** friends only; Pantry under More; upvotes only.
**Revisit if:** people the owner doesn't know can sign in: then boards need reporting, blocking and a posting limit first.

## D-321 (2026-12-29) Pantry is a tab inside Shopping (the owner's choice; amends D-006)
- **Shopping has List | Pantry** under its title. The tab picked is remembered while the app runs. "+" is the shown tab's own. Back goes to Plan from both.
- **"Shop for these" and the plan's cart open List,** whichever tab was open last. Going to Pantry ends picking items to send (D-284).
- The two screens stay two screens; `ShoppingTabScreen` shows one.

## D-322 (2026-12-29) Boards as built (Claude's choices, approved with the plan; `docs/PLAN_5f.md`; no schema change)
- **Online only:** nothing of it is kept in the phone's database. What you're writing is kept while the app runs: after a failed send, after going back ("Your post is kept", Throw away) and after a reply's sheet is swiped away.
- **Questions and General exist from day one.** Anyone can make more; names are unique, ignoring capitals and spaces.
- **Posts show @usernames.** A private account's posts are still seen by everyone; the app says so once, before the first post or reply.
- **An attached recipe follows its own "Who can see it"** (D-301). Someone who can't open it sees "A recipe you can't open", without its name. The write page warns, and offers to show it to everyone.
- **Replies:** best score first, then the oldest; 4 steps of indent, deeper ones say who they answer; −4 or lower starts folded, never your own. A deleted reply with answers under it stays as "Deleted", without text or name.
- **No voting on your own.** A vote shows at once and is put back if the server says no; the order stays until the next refresh, so nothing jumps.
- **Undo** only for whoever took it down: a writer can't put back what a board's maker removed.
- **Asked again** by pulling down, and when the tab is opened or the app comes back after five minutes. No live connection.
- **Hiding a board** leaves it out of your All; "All boards" brings it back.
**Left out for now:** joining boards, private boards, direct messages.
**Revisit if:** a post gets hundreds of replies (`board_thread` sends them all).
## D-323 (2026-12-29) Finding a board when there are many (amends D-322; no server or schema change)
The owner: "there needs to be a search in boards. i forsee there being a lot of boards in the future., so the tabs up top prob arent going to cut it...". The rest is Claude's choice:
- **A search box in the title's place**, always in sight (it was an icon for posts only). It finds boards by name or line, above the posts that match. Three boards at first, then "All N boards". A tap opens one and ends the search. With a board picked, the box searches that board's posts, and still finds every board.
- **Six chips at most:** the boards opened last, then the busiest, in the server's order so a tap never moves them. Then "N more" and [+]. The boards opened are kept on the phone (`app_settings`, `boards_opened`).
- **All boards** has its own box, and makes a board with the name that wasn't found. New post picks its board from the same list, not from a dropdown.
- **Searched on the phone:** `board_list` already sends every board. Capitals and accents don't count.
**Rejected:** no chips at all: one tap more for the boards used every day.
**Revisit if:** there are so many boards (thousands) that sending them all is slow: then the server has to search.

## D-330 (2026-12-29) Parallel sessions merge first, then one emulator test of everything together (amends D-012, D-023 and D-054's "ask before driving the emulator")
**The owner** asked: "would it be faster if, instead of doing an emulator for each session, have sessions finish their work, merge, and test full thing in just 1 emulator, and then if something is broke then fix?" and said yes to this version of it.
**Decision,** when more than one session builds at the same time:
1. **Each session finishes on its own branch without the emulator:** code, tests, analyze, format, docs, commit, push. Then it tells the combining session: branch, commit, test result, any schema or server change, and **what to look at on the emulator**.
2. **The combining session merges the branches one at a time** into a combined branch from `main` (`git merge --no-ff`), about 3 to 5 features at once, not into `main`. The whole test suite passes there before the emulator.
3. **One emulator test of the combined build:** every new feature, plus Plan, Shopping and Pantry.
4. **What's broken is fixed on the combined branch** by the combining session, which can ask the session that wrote it.
5. **Then it goes into `main` and, with the owner's OK, on the phone.** The owner tries it there.
**Schema and server changes go in one at a time, in order.** The first schema change merged takes the next version; a later one is renumbered (snapshot, generated tests, migration test). Only the combining session applies server migrations, with the owner's OK.
**Doc numbers:** each session gets a block, as in D-054.
**Why:** the sessions share one emulator and take turns, each with its own build and up to 30 minutes of checking, and the merged build had to be checked again anyway. The PC hasn't the memory for several emulators.
**Rejected:** an emulator per session (memory); merging straight into `main` before the test (`main` has to stay fit for the phone).
**Cost:** a bug can be harder to trace to its feature, and layout problems, which tests mostly miss, show up later.
**Revisit if:** the combined test keeps finding so much that fixing it takes longer than the separate checks did. A session working alone checks on the emulator as before.
## D-340 (2026-12-29) Friends: codes and My page are in a ⋮ menu, not under the people (amends D-306; no server or schema change)
The owner: "the type a code, send my code, my page things are just tacked at the bottom of friends in library. could we add an optins icon or something that when clicked lets us see these things".
- **The ⋮ is at the top right on Friends,** where Mine has its own: Type a code, Send my code (with the code under it), Make a new code (it was a small icon on that row; still asks first), My page. Not there when signed out.
- **Claude's choice:** with nobody on the list yet, Send my code and Type a code are also buttons under "Add your first friend", as that's all there is to do there.
- The text sent with a code now says "Library → Friends → ⋮ → Type a code".
**Revisit if:** the owner looks for My page somewhere else, such as under More.

## D-345 (2026-12-29) Inviting a friend to a shared plan from the friends list; invites are answered on Plan → Shared (adds to D-281's codes; server change, no schema change)
**The owner:** "when i invite someone to a shared plan, i want to be able to select from friends list. also, where in app can i see plan invites and incoming friend requests?" Friend requests were already in Library → Friends and the bell; plan invites were nowhere, as an invite was only a text with a code.
**Claude's choices:**
- **Invite** (the people strip, ⋮, People, "Made …") opens your friends, each with Invite. A tap asks at once; a tap on Invited takes it back; "On the plan" for who's in it. **Send a code** is under them, for anyone else, as before.
- **They're asked, not added:** the friend sees "Ben invited you to Game night", No and Join, above whatever Plan → Shared shows (List and Month), one at a time, newest first. A number on the Shared tab, and a line in the bell that leads there.
- **Anyone on the plan can ask their own friends,** as anyone could already pass the code on. Nobody is told about a No; asking again is allowed.
- **An invite stops counting** when the plan is deleted or over, or when who asked has left the plan or isn't a friend any more. Joining with the code answers it.
- Asked of the server when Shared is tapped or pulled down and when the app comes back, like friend requests (D-303). No phone notification (D-310).
**Rejected:** adding friends without asking (their plan and shopping list would change by itself).
**Not done:** the same for shared pantries, which still use a code only. Ask the owner.

## D-350 (2026-12-29) The leftovers list (3a, schema v26): Shopping → Leftovers, filled by marking meals Made
**The owner:** "do leftovers list". They asked for it in D-039, item 8 ("what's left, when it expires, 'eaten'"). The details are Claude's; the owner hasn't tried it yet.
**Decision:**
- **Where:** a third tab in Shopping: List | Pantry | **Leftovers** (as D-321 put the pantry there), with its own "+".
- **It fills itself.** Marking a cooked meal Made (by hand, or by "Count meals as made") leaves what was cooked less what its people ate, with the owner's portion (D-140). Under one serving is the bit extra from rounding up, and isn't listed. Un-marking takes the dish off; marking it again brings it back with what was eaten still off.
- **Made meal's sheet:** "Servings left over (−) 3 (+)" in place of "Servings to cook" (what's cooked is cooked), since plans cook only what they need and the pot often holds more. A shared dish's sheet has both. Later changes to the meal (servings, people, portion, recipe) move the dish by the difference.
- **Not from:** single items (a bag of chips; restaurant food does count), and shared dishes someone else makes (the cook's phone has them, D-279).
- **How long it keeps:** the recipe's fridge days, else 3 (D-048), from the day it was cooked. No date in the freezer; out of it, a fresh date from that day, as in the pantry.
- **Taking it off:** a button "Ate 1"; swipe right "All eaten", left "Thrown out" (the pantry's gestures); a tap opens the sheet (servings, Fridge/Freezer, date, recipe, Delete). All with Undo.
- **Planned leftovers:** a dish says "Planned for tomorrow's lunch". That meal takes its servings when it's marked Made. Eating from the list on the day of such a meal marks that meal Made, so nothing is taken twice; the button then says that meal's servings.
- **Once a meal is Made, its servings to cook no longer change** when a leftovers meal planned from it is deleted or resized: what's cooked is cooked. (Before that they still do, D-032.)
- **Data (v26):** `leftovers` and `leftover_uses` (what a leftovers meal took, as `pantry_uses`), on this phone only, not synced. The list starts empty.
**Not yet:** the planner using what's really left first, a warning before something expires, the "From the freezer" meal picking a frozen dish (the rest of 3a); food eaten from the list that wasn't planned isn't put in the food log.
**Rejected:** counting leftovers straight from the plan without Made (it would list food never cooked); a tab in the bottom bar (five already).
**Revisit if:** the owner doesn't mark meals Made (the list stays empty then), wants leftovers shared with a shared pantry, or wants eaten leftovers logged.

## D-355 (2026-12-29) Recipes from a photo (2c): the scanner, the page put in reading order, then the copied-text rules (no schema change)
**The owner:** "do recipes from a photo". The details are Claude's, within D-004 (on the phone, rules, always a review) and D-026 (photos become text for the same reader).
**Decision:**
- **Where:** Library → "+" → **From a photo** ("A cookbook page, a card or a screenshot"), and a recipe's ⋮ → Add a version → From a photo (D-230). It opens Google's document scanner (D-066): take a photo or pick one from the gallery, up to 5 pages of **one** recipe. Backing out does nothing.
- **Then** "Reading the recipe…" (`/recipe/photo`, `PhotoRecipeScreen`), then the usual editor, filled in: "Filled in from the photo. Check the amounts and the steps against it, then Save." Nothing is saved before that. Text that can't be sorted is all in Notes, as with pasted text. No text at all: tips, Scan again, Type it in instead.
- **The photos are deleted once read.** The page isn't used as the recipe's picture. The text read is kept in `files/recipes/<time>.json` on the phone (`recipeTextLogProvider`), saved or not, for improving the rules on real pages, as D-068 does for receipts.
- **Reading order** (`lib/importers/recipe_page_text.dart`, pure Dart), from where each printed line is:
  - the page is put straight; page numbers, running heads and a screenshot's clock go;
  - the name is the biggest print, when it's clearly bigger than the rest;
  - times and servings are taken out first, wherever they are ("PREP TIME" over "10 mins" too);
  - an amount or a step number in a column of its own joins the line beside it;
  - columns are found by an empty strip with lines side by side, and read one after the other; a heading under two columns comes after both;
  - wrapped lines are joined: a line ended where the next word would still have fitted; an amount starts a new ingredient, a number a new step; words cut by a hyphen are mended; a step can go on over the page; overlapping screenshots count once;
  - without a "Method" heading, "1. …" starts the steps and the sentences right above it become the description.
- **Slips put right only where one reading makes sense:** "l cup" → 1 cup, "11b beef" → 1 lb, "11/2 tsp" → 1 1/2, "4250F" → 425°F. Others stay for the owner to see.
- `TextRecipeParser.parse(photo: true)`: source `photo`; a printed web address isn't the source link; the introduction becomes the description.
**Why:** the scanner, recognition and text rules were all there. What a page adds is columns and wrapped lines.
**Rejected:** a cloud AI (D-004: later, if the rules aren't good enough); the page as the recipe's picture (a page of text on a tile); a camera of the app's own (a permission).
**Known limits:** handwriting (the recognizer is made for print); an introduction above steps without numbers comes in as the first step; amounts can be misread, which is why the notice says to check them.
**Revisit if:** the owner's own books read badly (calibrate on `files/recipes/`); they want to share a screenshot straight to the app; they'd like the photo in view while checking.

## D-356 (2026-12-30) Recipes from a photo: amounts that can't be known are named, not guessed (adds to D-355)
**Why now:** the first try with Android's own text recognition, on the emulator (L-357). It reads small printed fractions badly: 1½ teaspoons became "12 teaspoons", ¼ tsp salt "4 tsp salt", ¾ cup milk "A cup milk".
**Decision** (Claude's, within D-355's "only where one reading makes sense"):
- **Put right:** "V2", "V3", "V4", "V8" and "VA" before a measure (½, ⅓, ¼, ⅛, ¼), "12 teaspoons" (1½: nobody writes twelve teaspoons), "l egg", "I lemon" (in the ingredients only), "15-0unce".
- **Named in the notice over the editor,** at most three: "These were hard to read: “4 tsp salt”, “A cup milk”." They are four teaspoons or more, a cup or tablespoon amount like 12 or 14 (1½, 1¼), a letter for a number, and a measure without a number. A right one now and then ("12 tbsp butter") is named too: it costs a glance.
**Rejected:** guessing ¼ for "4 tsp": a wrong guess looks checked.
**Revisit if:** the owner's own books bring other slips (`files/recipes/`), or the notice names right amounts too often.

## D-360 (2026-12-29) Several photos in an "I made this" post (5e; amends D-312)
**The owner:** "when posting, i want ability to include multiple photos in a post".
- Pick several at once from the gallery, or take them one by one. They stand in a row in the sheet, each with ×; the button to add more stays beside them.
- On Home and on the post's page you swipe through them, with "2/3" in the corner and dots. A tap still opens the recipe. The first one picked shows first, and in the bell.
- **Claude's choices:** ten at most (`maxPostPhotos`, and `add_post` on the server); no changing their order: take one out and add it again.
- The server keeps them in `posts.photos` in place of `posts.photo`. Builds from before this still send and read one photo.
**Rejected:** a grid of small photos in the post (each would be too small to see the food on a phone).
**Revisit if:** the owner wants another order, or a tap to see a photo full screen.

## D-365 (2026-12-29) "+" is each Library tab's own, and Mine is called My recipes (amends D-311)
**The owner:** "the plus button should only add recipe in mine tab (also, mine tab should be renamed to something more intuitive, like my recipes or something). plus button should add a post in home".
- **My recipes** (was Mine): "+" adds a recipe. **Home:** "+" starts a post, the same as "What did you make?" at the top, from anywhere in the feed. **Explore and Friends:** no "+", as before.
- **Claude's choices:** the box at the top of Home stays; no "+" on Home while signed out, where there's nothing to post with; the name shrinks to fit with a big text size. The Plan tab's Mine | Shared keeps its names.
- Older entries and plans that say Library → Mine mean My recipes. In code it's still `LibraryTab.mine`.

## D-370 (2026-12-29) Photos in board posts (5f part B, item 2; amends D-322)
**The owner:** "i want ability to include pictures in posts on boards".
- **Up to four** (`maxBoardPhotos`, and `private.check_board_photos` on the server), as in the plan they approved. "Add photos" stands beside "Add a recipe"; the row of picked ones, with × on each, is the one Home's posts have (D-360).
- **On the post's page** they stand between the text and the recipe: swipe, "1/3" in the corner, and a tap shows one whole on a black page (pinch or double tap to look closer). In the list a post has its first photo at the right, with how many there are.
- **Everyone in the app sees them,** like the rest of the post, until the post or its board goes. Editing can add photos and take them off.
- **Kept with the draft** while the app runs, as the words are. A photo alone counts as something to keep.
- **Files:** one taken off is deleted at once; those of a post that went, a day later, at the writer's next look at Boards.
- **What a camera writes into a photo** (place, date, phone) is taken out before it goes up, in Home's posts too (L-370).
**Left out:** photos in replies (the owner said posts); changing their order (take one out and add it again).
**Revisit if:** the owner wants photos in replies.

## D-375 (2026-12-29) More has one "Foods" row, with the tabs My foods | Restaurant & store (the owner's request; amends D-104, D-180)
**The two tab names are superseded by D-405:** Ingredients | Takeout & ready-made.
**The owner:** "i want my foods and restaurant and store food to be combined in more -- one clickable option in more that when opened has tabs up top that allow switching between".
- **More → Foods** (`foods_screen.dart`, route `/foods`; `/my-ingredients` and `/bought-food` are gone). The title is "Foods", the tabs are under it, as Shopping's List | Pantry (D-321). The two screens stay two screens, each with its own search, + and ⋮.
- **Claude's choices:** the names "Foods" and "Restaurant & store"; the app starts on My foods and remembers the tab while it runs; tabs change by a tap only, since a swipe deletes a food; a search is cleared when the tab changes.
- Texts that point there say "More → Foods" (Plan settings, a food's page, Pick sides). The pickers' heading "Restaurant & store food" is unchanged.
**Revisit if:** the owner wants one search through both, or Restaurant and Store as separate tabs.

## D-380 (2026-12-29) Cook mode is removed (finishes D-024; amends D-072; no schema change)
**Decision:** The owner: "can we get rid of/hide cook mode option. not a fan". ⋮ → Cook mode, its screen (`cook_mode_screen.dart`), its route (`/recipe/:id/cook`) and `IngredientList`'s `large` are gone. The recipe page is the only page to cook from: it still keeps the screen on, scales the amounts, shows the chosen method's steps, and has the step timers and the timer bar.
**Why:** the owner's words, for the second time (D-024). Nothing else used the screen.
**Rejected:** only hiding the menu entry (a screen nobody can reach still has to be kept working).
**Revisit if:** the owner asks for bigger text while cooking. Make the recipe page's text bigger then; the old screen is in git before this branch.

## D-385 (2026-12-29) A clock button in the corner of an open recipe starts a timer (adds to D-071)
**The owner:** "when a recipe is open, i want a button in the corner with a clock icon that creates a timer".
**Decision:** a floating button at the bottom right of the recipe page (`Icons.more_time`), on your own and other people's recipes. It opens the same sheet as the Timer button ("Timer for Chili": the steps' times, then quick lengths). It stays while the page scrolls, sits above the timer bar, and hides while the keyboard is up (it would cover the note's send button). The page's end has room to scroll clear of it.
**Bottom right, not the top bar:** in reach of the thumb while cooking (Claude's choice).
**Kept:** the Timer button next to Add to plan (D-071). The owner hasn't said whether it should go.
**Known:** the "Started Chili · 20 min" message floats above the button, so it sits higher on the page than before.

## D-386 (2026-12-29) The recipe's ⋮ menu: Share, Make a post, Visibility
**The owner:** "send option in recipe view should be share", "share that you made it shoud be make a post and who can see it should be visibility".
**Decision:** Send → **Share** (share icon), Share that you made it → **Make a post**, Who can see it → **Visibility** (also the title of the sheet it opens, one recipe or several). Only the words changed. Older entries (D-275, D-301, D-312) use the old names.

## D-387 (2026-12-29) Add a version → Copy this recipe (adds to D-230)
**The owner:** "adding a version of a recipe does not give optin to duplicate recipe so it can be tweaked".
**Decision:** the first choice in Add a version is **Copy this recipe**: the editor opens filled in with everything on the recipe, and Save makes it the next version (B, C…).
- **A copy of its own:** new ids for the recipe and its parts (`RecipeDraft.asCopy`) and its own photo files (`PhotoStore.copy`). Changing or deleting one never touches the other.
- **Not copied:** stars, favorite, your notes under the recipe, cooking history.
- **Visibility is the original's**, not Everyone as for other new recipes: a copy of an Only me recipe stays Only me.
- **The name stays the same** until changed; versions may share one (D-230).
- **Leaving without a change** doesn't ask, and saves nothing.
- Nutrition and cost typed in, or from the site, come along and don't follow changed ingredients, the same as when editing (D-085).

## D-390 (2026-12-29) "+" on the shopping list works without a shopping period (amends D-036, D-300)
**The owner:** "hitting the plus button in shopping does nothing right now". With no period from today on, no chosen recipes and no shared plan's list, the button had no list to add to and was switched off, without looking it.
- **"+" then starts your own list**, the one chosen recipes already had (D-300): now `ShoppingTrip.own`, titled **"Your list"** instead of "Chosen recipes", as it holds both.
- **Items never bought from a period that ended** show there too. Until now they were hidden till the next period was made.
- The next period takes over what isn't ticked, as any earlier trip's items carry over (D-036). A ticked item stays, struck through, for the rest of that day. A shared plan's own list carries these items itself, so there's no second list next to it.
- No schema change: an item is stored under today's date.
**Rejected:** asking for a period first (a bottle of milk needs no plan).

## D-395 (2026-12-29) A friend's page has their posts: Recipes | Posts (5e; adds to D-306; server only, no schema change)
**The owner:** "when i click on a friend, i want ability to see their posts. maybe new tab in the view that shows their recipe library?"
- **Two tabs under the name:** Recipes (first, as before) and Posts: their "I made this" posts, newest first, as they look on Home, with likes, comments and photos. The tabs stay on screen while scrolling. The recipes' search and filters are kept while you look at the posts. Changing tabs is by a tap only: the filters and a post's photos scroll sideways.
- **Only for friends and on My page,** as posts are for friends only (D-312). Anyone else's page has no tabs and looks as before.
- **Claude's choices:** their new recipes aren't repeated under Posts, they're on the tab beside it. The name on a post there isn't a link, or the page would open over itself. Your own can be deleted from My page, with Undo. The latest 100.
- **Server:** one more RPC, `person_posts`, because Home's `friend_posts` stops at the latest 60 of all your friends' together.
**Rejected:** picking theirs out of Home's list on the phone (older posts would be missing without a word).
**Not in it:** what they wrote on Boards. The owner's "posts" was read as Home's; ask if they miss it.
**Revisit if:** someone has more than 100 posts.

## D-400 (2026-12-29) A second tap on a filled bookmark takes the saved recipe back (5j, no schema or server change; amends D-303)
**The owner:** "i bookmarked a recipe from friends view, but i cant unbookmark from tapping the icon again". A filled bookmark was a switched-off button.
- **Everywhere there's a bookmark:** tiles (Explore, someone's page), Home's posts ("Saved"), the recipe's page ("In your recipes") and the recipe with a board post, whose bookmark now fills in too.
- **It deletes your copy** (the usual soft delete) at once, with Undo and no question, as deleting from the recipe's page. Changes you made to the copy go with it; Undo brings them back.
- **Only a copy of that very recipe** (`recipes.copied_from`, D-312). The bookmark is filled by name (D-303), so it can stand for a recipe you wrote yourself: that one is never removed; the message says "You have your own recipe called “Chili”", with Open.
- **Copies saved before v25** don't know where they came from, so they count as your own: delete them from their page.
**Rejected:** asking first (Undo is enough); filling the bookmark by `copied_from` alone (saving a second recipe with the same name is refused, D-027).

## D-405 (2026-12-30) Names that say what a thing is, across the app (extends D-150; renames parts of D-108, D-115, D-130, D-180, D-280, D-311, D-375; no schema or server change)
**The owner:** "library should say recipes instead. in foods, rather than my foods, should say something more intuitive for what it actually is (which is a list of like base foods/ingredients. my foods implies i own all them...) ... the foods label and restaurant & store label should also be made more intuitive... as should the add/remove common single items buttons. honestly, maybe take a bit to go through the app and see where labels can be made more [intuitive]". The new names are Claude's choices.

| Where | Before | Now |
|---|---|---|
| Bottom bar | Library | **Recipes** |
| More → Foods, tabs | My foods, Restaurant & store | **Ingredients**, **Takeout & ready-made** |
| Ingredients, its two parts | Yours, Built into the app | **Added foods**, **Built-in foods, per 100 g** |
| Foods ⋮ | Add/Remove common single items; … common foods | **Add/Remove simple foods**; **Add/Remove popular foods**, each with examples under it |
| A food with no place | Any store | **Grocery store** |
| Everywhere | single item | **simple food** (needs no recipe: chips, a banana) |
| A food's page | Plan as a single item; Planned for lunch | **Plan it for**; **Good for lunch** |
| A recipe | Goes with | **Suggested sides** |
| Plan tab | Mine, Not claimed | **My plan**, **Needs a cook** ("Nobody's making it yet" in its sheet) |
| Plan settings | Per recipe; Matching / Random sides; Fill to calories; Recipes with versions | **Auto**; **Suggested / Any sides**; **Fill to calorie goal**; **Which version to cook** |
| More | Meal times | **Meal times & reminders** |
| Shopping ⋮ | Pantry it checks | **Choose pantry** |
| Friends ⋮ | Type a code | **Enter a friend's code** |
| A cooked meal's ⋮ | Share what you made | **Make a post**; its sheet is **New post** (as D-386) |

- **In the code the old words stay:** `LibraryScreen`, `isItem`, "Goes with" in the domain and in older comments. Library = the Recipes tab, single item = simple food.
- **Left alone:** "shopping period" (the owner's own word), Boards, Effort, the recipe page's Shopping list button.
**Rejected:** "Pantry foods" and "Basics" for Ingredients (one reads as what's at home, the other says nothing); "Eating out" for the second tab (it also has frozen pizza from a store).
**Revisit if:** the owner corrects a name.

## D-406 (2026-12-30) Long explanations go behind ⓘ; icons that say what they do (extends D-151)
**The owner:** "if there are places with long descriptive text, consider either shortening or maybe better putting in a help button next to the respective label", and "if there are any visual elements that might be made more intuitive, feel free to do that as well".
- **At most one short line stays on the screen;** the rest is behind the ⓘ next to its label. Three pieces in `lib/features/common/settings_parts.dart`: `SectionHeading`/`SubHeading` with `info:` (D-151), **`InfoLine`** (a short muted line with an ⓘ) and **`EmptyPage`** (icon, title, one line, ⓘ, a button that fixes it). An ⓘ's dialog scrolls when the text is taller than the screen.
- **Texts about who can see something stay in sight:** the note at sign-in, the one before a first board post, the one on Home. They're what the owner's friends agree to.
- **The proposed plan:** Regenerate was an unlabelled ↻ at the top; it's a button with its name beside Save plan. Swapping a dish is ⇄ (it was the shuffle icon, which doesn't say that only this dish changes); ✨ suggests a dish where there's none.
- **Empty Foods pages** have a button that adds the starter foods, which was only in ⋮. More → Progress has a line chart (it was a scale, but it's nutrition too). A food you added has the egg of Foods, not a person.
**Rejected:** ⓘ on everything: a label that needs one gets a better name first.

## D-410 (2026-12-30) Receipts set what food costs, by themselves, and everyone's receipts move the default (amends D-081, D-270; server change, no schema change)
**The owner:** "their price, or the price of fast/restaurant food, might also be updated by other users … maybe have like a rolling average that discards old values", then "more accurate prices will come from receipts, so when scan a receipt, automatically update default value". Asked with a scene (Tue 5 Jan, a bell pepper for $1.29, the app had guessed $0.57) whether it should count for everyone: **"yes, help set default. note that the price will be a rough approximation because it will be different across different stores and brands … but having that rough estimate is better than no estimate"**.
- **Which price counts, first to last:** one typed on the owner's own food (as before) → the owner's receipts → other people's → the built-in one (D-081). The built-in foods keep their nutrition; only the price moves.
- **The owner's receipts:** the middle (median) of the newest 5 purchases of a food in the last year, so one sale doesn't throw it off. Nothing to tap. Undo of a receipt takes it back.
- **The app's single items** (D-130: Banana, 2% milk …) follow their food's price while they still have the one the app gave them; one the owner typed stays. `item_prices` in `app_settings` says which prices are the app's.
- **A line's price per kilogram** (`paidPrice`, `lib/domain/nutrition/receipt_prices.dart`): from its weight, volume or count; with no amount, one usual package of the food. **Left out when too far from the built-in price:** more than 4 times either way with a weight, volume or a printed count of pieces; 3 for one piece (a $1.29 pepper is 2.3 times the built-in one, D-060; a $3.99 bag of onions read as one onion is 13); 2 when the package size is a guess. On the owner's receipt of 18 Dec, 15 of 18 lines set a price; chives, a bag of potatoes and beef patties (matched as steak) are left out.
- **Everyone's** (`price_reports`, `share_prices`, `food_prices` in `20261231000000_food_prices.sql`): while signed in, the phone sends its food, store, month and price per kilogram for this month and the five before. **Not sent:** the receipt, the day, what was printed, a store that isn't one of the app's known names (a typed one could say where somebody lives), wine, beer and liquor.
- **A shared price counts only once two OTHER people bought the food** (Claude's choice, told to the owner): with one, you could tell whose receipt it was and that they bought it. Your own never counts in what you're told. **This protects against a look, not against trying:** someone with two accounts can send a price from one and work out the third person's from the middle. Each person counts once, with their newest month; the middle is taken. The phone then moves the built-in price towards it: the built-in one weighs as two people (one when it's a guess, D-081), and a price over 4 times off is ignored.
- **On until turned off:** More → Account → "Share my food prices"; off removes what was sent. The receipt's review says that prices are shared, while they are.
- The phone sends its whole set each time it changed, so nothing needs a queue, and asks for others' once in 20 hours. **A person with two phones that both have receipts: the last one to send wins** (rare; revisit if it happens).
- **More → Foods** says "from your receipts" or "from people's receipts" next to a price.
**Rejected:** averaging nutrition: a different kind or brand isn't a correction, and USDA's numbers don't go out of date. A chain's new menu is a jump, so an average would be wrong for both. Averaging in the odd price with the rest (the middle ignores it).
**Not built, told to the owner:** nutrition fixes ("Suggest a fix" for basic foods; for fast food, the new number once two people entered the same), restaurant prices (receipts are only read for groceries), and **the owner's "later thing": tap almonds in More and see prices by store and brand**. The store is already kept on the server for it; brands aren't, as receipts often don't print them.
- **Receipts already scanned** in the last six months are sent too, the first time a signed-in phone runs a build with this.
**Revisit if:** prices look off for a food (first check which package size it assumed); more people join (raise the 2 in `food_prices`); or there are enough people for prices by area.

## D-415 (2026-12-30) Meal formulas: a meal built from parts, which plans fill in (builds D-105; schema v27, no server change)
**The owner:** "implement meal formulas". What one is comes from D-105 (their two examples); D-107 and D-108 made the parts recipes and simple foods.
- **A formula** has a name, the meals it's for, and up to any number of **parts**; each part picks 1 to 6 different dishes. The first part is the main dish. No dish twice in a meal, versions of a dish counted as one.
- **What a part picks from** (any mix of these): recipes with a tag ("Any Sandwich"), recipes and simple foods by name, and **Any side** (recipes tagged Side, and simple foods marked as good for that meal). By name is new against D-105: chips and raisins became simple foods (D-108), and those can't have tags.
- **Where:** More → **Meal formulas** (list, swipe or the bin to delete with Undo). Without a name it's called after its parts ("Any Sandwich and any side"). A part that can't be filled says "Only 2 dishes to pick from".
- **In plans, mixed with recipes:** a formula is as likely as the average recipe that fits the meal, and half as likely for each time it's already planned within the no-repeat days. One that can't be filled within the rules never comes up. A formula stands in for the meal's mains and sides; its drinks and desserts stay.
- **Only formulas:** Plan settings → a meal → Main dish → **Meal formulas** (`MainFrom.formulas`). Mains and Sides are hidden then, as the formula sets them. With none that fits, the meal stays empty and the plan says why; with too few dishes, the meal is short and says so. Automatic leftovers never take its place.
- **The rules hold for every part:** Leave out, time, effort, food that keeps. **"Let the planner pick it" off doesn't matter:** butter toast isn't a dinner, but it can be a chicken dinner's grain. Restaurant food never. The main isn't repeated within the no-repeat days while there's another; sides vary, but may repeat.
- **Must include wins:** a meal with one is a recipe meal, as with simple foods (D-108). With targets, a formula's meal gets no extra sides (D-140), only portions.
- **On the proposed plan:** the formula's name is on its first dish. ⇄ swaps a dish for another of the same part; the dish's sheet has **Swap all dishes**, with Undo.
- **Claude's choices:** the place (More), Any side, dishes by name, the odds, hiding Mains and Sides, and ignoring "Let the planner pick it".
- **Data:** table `meal_formulas` (name, meals, parts as JSON). Only on this phone, not synced. Deleted dishes and tags stay in the JSON, so Undo brings them back; they're skipped until then.
**Not in it:** after Save plan, a meal no longer knows its formula, so Swap recipe on the Plan tab offers any recipe. Keeping it needs a column on `planned_meals`, which syncs with shared plans (a server migration).
**Rejected:** formulas in the Recipes tab (they aren't something to cook from); a "Lunch side" tag for simple foods (the meals they're marked for already say it).
**Revisit if:** the owner swaps dishes of a saved plan often, wants a formula more or less often, or wants formulas on a second device.

## D-420 (2026-12-30) Plans use the food at home: the pantry's and the leftovers list's (rest of 2a's and 3a's plan; no schema change)
**The owner:** "implement planning around food that we already have". The details are Claude's; the owner hasn't tried it yet.
**Decision:**
- **A setting, on by default:** Plan settings → **Food you have**: Off · **Prefer** · As much as possible. Kept with presets and Last used (`PlanSettings.useHome`); presets from before count as Prefer.
- **The pantry:** a recipe is likelier to be picked the more of its ingredients are at home, and much likelier when it uses something close to its date. Mains, sides, desserts, drinks and single items alike.
  - "At home" is what the shopping list means by it (D-065): the same matching, only while the item is good on that day, an item without an amount counts as enough. Staples and optional lines count for nothing.
  - Each dish takes its share, so two dinners don't both count on the same chicken. Food that other meals take first is left out: those before the plan, and those in it that Generate keeps. Must include's dishes take theirs before the rest is picked.
  - Which pantry: the one your own meals use (D-290), so a shared one works too.
  - How strong: 41 recipes, one of which uses spinach that's good for two more days (its other two ingredients aren't there). Out of 200 plans of a week, it came in time 13 times with Off, 155 with Prefer, 200 with As much as possible. When it uses only a quarter of the spinach: 13, 119, 200. Using half of an item counts as saving it, because a dinner for one rarely finishes a pack.
  - Everything else still holds: no repeats, limits, Leave out, targets, budget.
- **Leftovers first:** dishes on the leftovers list go on the plan before anything is cooked, the soonest date first, one meal a day, on the meal the Leftovers setting sends extra servings to (lunch when lunches are planned, else dinner). Also on a meal set to eat leftovers when no earlier meal of the plan can give it any.
  - Sides cooked with the dish come along. Only when there's enough for everyone eating. Never past its date, on a Must include meal, a meal that leaves that dish out, or with "No leftovers". Not on a lunch that's over.
  - A dish eaten as leftovers isn't cooked fresh within "no repeats" of that day (a frozen one from weeks ago would otherwise come up again).
  - The planned meal points at the cooked one (`leftoverOfId`), so D-350's rules do the rest: the list says "Planned for…", and marking it Made takes the servings off.
  - The freezer's only with As much as possible: they keep, and may be saved for a busy day.
- **The proposed plan says so:** at the top "Uses 3 foods and 1 meal of leftovers you have." and "Won't keep and not in this plan: milk (use by Fri 18)."; on a dish "Uses your spinach and eggs", or "Leftovers you have". What's at home in full isn't "to freeze when you shop" there.
**Not yet:**
- Dishes added to Leftovers by hand ("Mom's lasagna"): a planned meal can't point at one without a schema change.
- The budget counts food you have at its full price.
- The Plan tab's own "Freeze when you shop" doesn't look at the pantry.
- Leftovers take the earliest day they can, even when raw food goes off sooner.
- 3a's warning before something expires, and picking a dish for a "From the freezer" meal by hand.
**Rejected:** a separate "What can I make?" screen (a second place to decide what to eat); planning only what's fully at home (few recipes ever are).
**Revisit if:** plans feel samey because the same foods are always there, or food still goes to waste with Prefer.
- **With meal formulas (D-415, settled when the two were merged):** a formula's dishes are picked for the food at home as well, also when a whole one is suggested for an empty meal. Leftovers at home don't take a meal that is only Meal formulas, as automatic leftovers don't (D-415); a meal set to eat leftovers still gets them.

## D-425 (2026-12-30) No help cards above content that already works without them
**The owner:** "not fan of the help bubbles like "nothing planned yet"...".
**Decision:** three are gone, with nothing in their place:
- Plan, a period with no meals: "Nothing planned yet. Tap Plan meals to fill the days…".
- Plan → Shared, a shared plan with no dishes: "Nothing planned yet. Add dishes with +…".
- Plan → Month, a day with nothing in it: "Nothing planned yet." / "Nothing logged. Tap + to add what you ate." (`DayTotals` shows only when something counts).
The "+" on each empty meal and the Plan meals button are right there.
**Claude's reading of "like":** a card of explanation over a screen that works without it. **Kept:** cards that hold the way forward (New shopping period, Plan together, Continue with Google), Home's "Other people can see your recipes too" (said once, then OK), and the message in the middle of a page that is otherwise blank (Shopping, Pantry, Leftovers, Timers).
**From now on:** don't add a help card above content.
**Revisit if:** the owner wants the blank pages' messages gone or shorter too.

## D-430 (2026-12-30) A new look in four colors, and a switch back to the old one: More → Theme (amends D-006's wallpaper colors; no schema change)
**The owner:** "is there a way we can make the ui slightly more stylish and trendy in the way it looks and color scheme... maybe when you implement this, make sure it can be undone in case i dont like".
- **More → Theme** has five looks; a tap changes the whole app at once. **Matcha** (leaf green, butter yellow; the standard one), **Raspberry** (deep pink, pistachio), **Blueberry** (blue violet, pink), **Tangerine** (orange, mint), and **Original**: exactly the app from before, wallpaper color and Android's font included. Going back is one tap, with nothing to install.
- **What the new looks share** (`lib/app/looks.dart`): titles in Bricolage Grotesque and the rest in Figtree (both in `assets/fonts/`, open license); white cards on a very pale page instead of one tint over everything (dark mode: nearly black, with lifted cards); the "+" and what's chosen in the full accent color; chips, segments and search boxes as pills without lines; rounder cards, boxes and tick boxes.
- **"Slightly":** only colors, fonts and shapes. Nothing moved and no spacing or text size changed, so every screen works as the owner knows it.
- **Colors go through the same Material roles as before** (D-061), so a screen never asks which look is on. A new screen gets all five for free, as long as it takes its colors from `Theme.of(context).colorScheme` and doesn't name its own.
- **Every text and background pair is tested** for contrast (4.5 or more), in each look, light and dark (`test/features/look_test.dart`).
- **Saved** as `look` in `app_settings`. It's read before the first frame, so the app never opens in one look and jumps to another. Light or dark still follows the phone.
- **A search box** (filled, round, no line) ends its decoration with `.borderless`, or the new looks draw a line around it: they set `enabledBorder` for all text boxes, which wins over a box's own `border`.
**Claude's choices:** the colors and their names, the fonts, and that the new look is on after the update (the owner asked for it; Original is there for not liking it).
**Rejected:** only a git revert as the way back (the owner would have to ask and wait for an install); wallpaper colors in the new style (they'd undo the picked color pairs; offer it if they miss their wallpaper's color); a new layout ("slightly").
**Revisit if:** the owner settles on one (the others could go), wants their wallpaper's color in the new style, or never goes back to Original.

## D-435 (2026-12-30) The owner of a shared plan can leave it, and every plan in the list has a ⋮ (amends D-282; no schema or server change)
**The owner:** "what if i want to leave a shared plan (rather than just deleting it). i dont see optin for that", then "yes, add. also, if i click on shared plans dropdown, there should be a ⋮ symbol next to the plan that gives options for it, like leaving and people and stuff...". They saw only Delete plan, because the plan was theirs; making someone else the owner first (D-282) was too hidden.
- **Leave plan is in the owner's menu too**, above Delete plan, once someone else is in the plan. With one other person it asks "Leave Game night?" and says they will own it. With more: "Who takes over?", and a tap on someone hands it over and leaves.
- **Alone in your own plan** there is only Delete plan: nobody can take it over.
- **What stays is as before** (D-273, D-280): the meals you were eating stay on your plan as copies, and what you said you'd make needs a cook again.
- **Someone who isn't the owner still leaves at once**, without a question, as before.
- **The list of plans** (▾ in the plan bar): each row has a ⋮ with the same menu as the Shared tab's own, for that plan, also when another is shown: Invite people, People, Pantry for this plan, Change name and dates (owner), Leave plan, Delete plan (owner). The list closes first, as the shopping periods' does (D-056).
**As built:** two calls to the server, `make_plan_owner` and then `leave_shared_plan`, so no migration was needed. If the connection goes between them, the other person owns the plan and you're still in it; Leave plan again finishes it (`_handOver` lets `not_owner` pass).
**Revisit if:** the owner wants an Undo or a question for everyone who leaves, or the plan handed over without asking who.

## D-440 (2026-12-30) "Save as a version of…" is in an arrow on the Save button (amends D-230; no schema change)
**The owner:** "when saving a new recipe, the save button should have an arrow that when clicked opens a dropdown option for saving as version of, that way we can get rid of teh original out of place "save as version of" text".
- **New recipe → Save ▾ → Save as a version of…**: pick the dish and it's saved as its next version, on the new version's page. The text button under the name is gone.
- **The pick saves** (before, it only marked the recipe and Save was a second tap). The wrong dish: ⋮ → Make it its own recipe.
- **With nothing filled in yet** there's nothing to save: the recipe only becomes a version ("Version B of Chili", ✕ "Not a version"), and the editor stays open.
- **The arrow is only on a new recipe that isn't a version yet:** not when editing a saved one, and not from Add a version.
- **Unchanged:** the card "You already have Chili. Add this as its version B?" when the name matches.
**Claude's choices:** saving on the pick, and the case with nothing filled in.

## D-445 (2026-12-30) The Plan tab's "+" finds any food, not only recipes and saved simple foods (extends D-121, D-250; no schema or server change)
**The owner:** "when i am adding food that i ate to lets say todays mealplan … i dont see certain things from simple foods, like butter... i want ability to add everything i ate".
The dish picker (D-121) listed recipes, takeout and the owner's saved simple foods. The 625 foods built into the app were only in More → Foods and the Month view's "+", and drinks were in none of the picker's lists (it used the list for sides, which leaves them out, D-210).
- **A search finds the app's own foods too**, under "More foods" ("Foods" when no simple food matches), between the simple foods and the recipes: the best 4, then "Show N more", so recipes stay in reach. Best first: the food called just that, then names that start with it, then shorter ones; the cooked form right after the raw one ("Rice", "Cooked rice"). "eggs" finds Egg. A food found by another name goes by that name ("Tilapia", not White fish).
- **One tap adds it at a usual serving** ("1 tbsp (14 g) · 100 kcal"): `lib/domain/nutrition/usual_serving.dart`, a rule for each group of foods and a list of exceptions, all 625 read through. The amount is changed as for any simple food: tap it on the plan (D-260).
- **It becomes a simple food** (an own food with its item recipe, D-108), so the plan, amounts, log and shopping list work as they do for the rest, and next time it's under Simple foods. Ticked for no meal, so plans never pick it. A second tap, or Undo, takes the new simple food back too.
- **Drinks are listed** with the simple foods.
- **"Add “…” as a new food"** at the end of every search: the food's page with the name filled in; once saved, it's on the meal. Calories can be left blank (D-241).
- **An own food with no price, called exactly what a built-in food is called, now costs what that one costs** (`Food.boughtAs`; before, nothing, D-104). So a saved Butter doesn't make every recipe with butter free, and receipts still move its price (D-410). It takes the peel or bone share and the canned form as well, so recipes count as before.
**Claude's choices:** all of the above; the owner asked for the ability, not the way.
**Rejected:** putting all 625 in the list with nothing typed; food on the plan without a simple food behind it (a second path through the plan, shopping list and log).
**With D-455:** food added after its meal is made at once, so it isn't bought. "Not yet" keeps the dish, so it keeps the simple food made for it too. Food added before its meal goes on the shopping list, as any planned food does.
**Revisit if:** the list of simple foods gets long from one-time foods; the owner wants to type "2 tbsp butter" here, as in the Month view; or wants this in Suggested sides and Meal formulas too.

## D-450 (2026-12-30) Plan's List | Month switch is two icons in a pill at the right (amends D-101; no schema change)
**The owner:** "the list/month toggle is sitting in an awkward place at the top of plan screen... not visually appealing. can we fix? either move, or a different kind of toggle or switch or something?"
- **The bar reads "Meal plan ... [list icon | calendar icon] ⋮".** The title stands alone; the switch is at the right, before ⋮. The shown view has the bottom bar's soft color and a filled icon. Holding one says "List" or "Month" (and so does TalkBack).
- **In Month there's no ⋮**, so the switch sits at the edge, with "Today" to its left. List then lands about where Month was tapped, so a second tap on the same spot goes back.
- **The same on My plan and Shared.** What each view shows, and that the choice is kept while the app runs, is unchanged (D-101).
- **Code:** `PlanViewSwitch` and `_actions` in `plan_screen.dart`. In tests: `planView('List')` and `openMonth` in `test/helpers.dart`.
- Meal times' ⓘ says "tap the calendar at the top of Plan", as "Month" is no longer a word on the screen.
**Claude's choices:** all of it; the owner left it open.
**Rejected:** the same button moved to the right (its solid green half was the heaviest thing on the screen); one icon that changes (it shows where you'd go, not where you are); words in the pill (with "Today" they don't fit beside the title at large text); a row of its own (48 dp less for the days).
**Revisit if:** the owner misses the words, or the two icons aren't clear enough.

## D-455 (2026-12-30) A made meal needs nothing from the shop; a dish added after its meal is made at once (amends D-036, D-037; no schema change)
**The owner:** "i added for example two hardboiled eggs to my plan because i ate them this morning. they had not previously been added to pantry, so plan automatically put them in my shopping list. how should i deal with this?", then "yes" to building both parts below.
- **The shopping list leaves out what made meals need**, unless it's ticked: that was bought, so it stays, struck through. An item other meals need too stays for those, with their amount. The item's sheet still lists the made meal ("· made"). Un-marking Made brings it all back. This holds for every way of becoming Made, "Auto-mark meals as made" too.
- **When every planned meal is made** the empty list says "Nothing to buy · Every meal planned for Mon 14 – Sun 20 is made."
- **A dish added to a meal that's over is Made at once** (the plan's "+", and Add to plan on a recipe): an earlier day, or today an hour or more after the meal's time (More → Meal times, or that day's own time; "start cooking at" counts half an hour of cooking first). It comes off the pantry like any made meal. The message: "Added Boiled egg to today's breakfast as already eaten", with **Not yet** in place of Undo, which makes it an ordinary planned dish.
- **Not for** dishes added to a shared plan (whoever cooks marks those), nor for what "Plan meals" makes, nor for a dish moved to an earlier meal.
**Fixed with it, since dishes are now often Made before their amount is set** (Claude's choices):
- **Changing how much of a made dish** (2 eggs, not 1) changes what came off the pantry too. If nothing came off when it was made, nothing does now, whatever was bought since. Another recipe for a made meal puts the first one's food back and takes the new one's.
- **Deleting one made dish gives the pantry its food back** (a mistake), and Undo takes it again. Deleting several at once, or clearing or deleting a period, doesn't: that's tidying up.
**Why:** nobody shops for what's been eaten, and the owner shouldn't need to know that Month's "+" logs food without planning it.
**Rejected:** asking "Eaten already?" each time (a tap more on every add); taking planned meals of past days off the list too (they may just not have been marked; the owner has "Auto-mark meals as made" for that).
**Revisit if:** dishes meant for a late meal get marked eaten too often (lengthen `mealOverAfter`, one hour).

## D-460 (2026-12-30) "Add N ticked items to the pantry" on the shopping list (amends D-064, D-065; no schema change)
**The owner:** "can we make a button to add all checked items from shopping list to pantry (say someone lost their receipt)".
- **A button below what's to buy**, above "You probably have": "Add 8 ticked items to the pantry". It's there only while something ticked can go in. One tap adds everything, with Undo; there's no review first. Ticking alone still adds nothing (D-064).
- **Each item goes in as from the pantry's "+" chips** (D-065): the amount when that's how food is sold, else "some"; the freezer when the list said to freeze it. It's dated the day it was ticked, not the day of the tap.
- **Never twice.** Left out is what you've put in a pantry since you ticked it (this button, a scanned receipt, the "+"), used up since or not, and what the pantry has enough of anyway. So the button counts only what's new, and a list can be put away in several goes.
- **Not food stays out:** hand-added things in the receipts' not-food list ("Paper towels"). The message names it ("left out Paper towels"). A hand-added thing the app doesn't know goes in.
- **Meals made since:** what they needed by amount (2 eggs) is eaten, so it's left out; what was bought for a spoonful (a jar, a head of garlic) goes in as "some".
- **Which pantry:** the one the list checks (D-279), by name when it's shared ("to Apartment"). A list that checks none: My pantry.
**How "since you ticked it" is known:** the tick's `checkedAt` against the pantry row's `createdAt` (`watchPutAway`). So Undo of "Untick all" puts back the old times (`retick`). A chosen recipe (D-300) doesn't keep when its items were ticked: there it's since the recipe went on the list, counting only food still in the pantry.
**Code:** `lib/features/shopping/ticked_to_pantry.dart`, `PantryRepository.addItems`, `deleteAll`, `watchPutAway`; `typedNotFood`.
**Claude's choices:** all of the above but the button itself.
**Rejected:** a list to check first (a tap more; Undo and the pantry's swipes do the same); the button at the top (it would push the list down under a finger at the first tick); a schema column for "put away".
**Revisit if:** the owner doesn't find it at the bottom of a long list, wants to pick items first, or non-food gets in.

## D-470 (2026-12-31) An iPhone version for the owner's family, installed free from their Mac (amends D-001, D-274)
**The owner:** "i would like to go ahead and see if we can get an iphone version working that i can put on my family members phone so they can start using - this is something i do want to start soon". The app stores come later: "i dont want to start app store stuff now". Their answers:
- **Free, with a cable every week**, not Apple's $99 a year. The family has iPhones and a Mac.
- **"literally whole app"** has to work before the family starts: signing in and sharing, timers and reminders, scanning, sharing from Safari.
- Whether everyone has a Google account: not sure. So Google sign-in stays the only one (Sign in with Apple needs the $99 account; a Google account is free to make).

**Decision:**
- **A free Apple account's limits:** an app stops opening 7 days after it was installed, until it's installed again (the data stays); 3 iPhones; 3 apps on each.
- **App id `com.personal.mealplanner.family`**, always signed by the same Apple account. Changing either, or deleting the app, loses the recipes on that iPhone. A store version later gets another id, and the data moves by backup (1g, to be built before that).
- **iPhone only, iOS 15.5 or later** (ML Kit's text reading needs it).
- **Pictures from a simulated iPhone on GitHub's Mac** (`.github/workflows/ios.yml`), as there's no Mac here. It runs only on a push to `ios-build`, and leaves its pictures and log on `ios-results`, so `git fetch` is enough (D-011). About 190 free minutes a month; GitHub says it stops there when no card is on file.
- **`tool/ios/install.command`** on the family Mac gets the newest code, builds and installs.
- **Two Flutters:** Android stays on this PC's 3.38.7 (shared with Reminders). The iPhone builds use 3.50.4, as Xcode 27 needs a newer one; a copy is in `B:/Personal/MealPlanner_Tools/flutter_ios`. The tests have to pass on both. `dart analyze` has to be clean on 3.38.7 and free of errors and warnings on 3.50.4, which also lists about 107 later renames (`material.dart` moves to `material_ui`, Riverpod's `exists`): leave those, 3.38.7 doesn't have the new names.
- **On an iPhone** a timer has no countdown notification (iOS has none that counts by itself), only its alert at the end. A finished timer stays in the app until Stop: iOS takes a tapped notification away, which on Android means "dealt with". Meal reminders: the 40 soonest, as iOS keeps 64 waiting for the whole app.

**Rejected:** TestFlight (the $99 account; it would end the weekly installing, and can come later); tools that install iPhone apps from Windows (they want the Apple password).
**Not known yet:** whether a free account may use AlarmKit (a timer that rings on silent) and a Share menu entry in Safari. To be tried on a real iPhone early. Without them: a normal notification, and copying the link.
**Revisit if:** the weekly installing gets tedious, more than 3 iPhones want it, or the family Mac is too old for the Xcode their iPhones need.
