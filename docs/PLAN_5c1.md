# 5c-1: shared plans (with claiming)

**Status: built, tried by two people and merged (2026-12-28).** Where this differs from D-282 and D-283, they win.

## Context
Phase 5's next piece: plan and shop together (D-278, D-279). The owner already
designed it: a shared plan has an owner who can hand it over or delete it, and
others can leave. There are Mine | Shared views, "just me" meals, who's eating,
your portion, and claiming dishes onto your own list. The sync service (D-271,
D-277) gets built with it, as schema v21.

The owner's answers in this session (become **D-280**):
- **Mine** shows only the shared dishes you're eating.
- A dish on a shared plan is **on nobody's list until someone taps "I'll make
  it"**. That includes a week you share from your own plan.
- If the owner **deletes** a plan, its meals disappear from everyone's plan.
  Leaving keeps a copy, as D-273 said.
- **Mine | Shared are tabs under the title.** Each tab has List | Month.
- **Shared → List steps through one shared plan at a time**, the way Mine →
  List steps through shopping periods. Shared → Month shows every shared plan.

Claude's choices (become **D-281**; process and design details are Claude's):
- **Claiming moves into 5c-1** (D-279 had it as 5c-2). Without it, a shared
  plan's food would be on nobody's list and there'd be no way to change that.
- **Invites use a code, not a link.** The app owns no web address for an
  Android App Link, and WhatsApp and Messages don't make a custom-scheme link
  tappable.
- **Servings to cook a shared dish are worked out, not typed.** Each person
  eating counts 1 serving (members who haven't tapped themselves off, plus
  guests), the eaters of its leftovers count too, and the cook can add extra.
  Your portion stays on your phone and only affects your own nutrition.
- **Others' recipes come to your phone but stay hidden** from the Library and
  the planner. Their page offers "Save to my recipes".
- **Generating meals on a shared plan isn't in 5c-1.** Dishes get there by
  hand, or come along when you share your week.

## Screens
The aims: short, smooth and nice to look at. All writes go to the phone's
database first, so the screen changes at once and syncing happens in the
background. Live updates arrive in about a second. New screens reuse what's
already there: day blocks, meal groups, dish cards, sheets (`showAppSheet`,
`SheetScaffold`), `_PeriodBar`'s look, and the D-150/D-151 wording rules.

**App bar** (all four views). The title row stays as it is. Below it is a
40 dp `TabBar` (text only), then the bar for the view shown. The tab choice
persists like `planViewProvider` does. Tabs change by tap only, with a 150 ms
fade, because a swipe would fight dish dragging and the month swipe.
```
│ Meal plan     [List|Month]       ⋮ │
│       Mine           Shared        │
│       ━━━━                         │
│   ‹    Sun 3 – Sat 9 Jan ▾     ›   │   Mine·List: periods (as now)
```
**Mine → List.** Same as today, plus the shared dishes you're eating. A shared
dish has a small group badge (tertiary colour) on its photo's corner, and its
subtitle starts with the plan: `Game night · for 5 · 2 days · Not claimed`.
"2 days" counts its leftovers, and "Not claimed" is shown in tertiary. Your
portion shows as it does now ("you eat 1¼"). A shared dish can only be dragged
to days inside its plan.

**Mine → Month.** Unchanged. It counts the shared dishes you're eating, at
your portion, because it reads the same day log.

**Shared → List**
```
│  ‹   Game night · Sat 9 Jan ▾   ›  │   ▾: plans · New shared plan · Join with a code
├────────────────────────────────────┤
│ (Y)(S)(A) You, Sam and Alex [Invite]│  people strip → People sheet
│           Sam's plan · Up to date  │  sync status lives here
│ Sat 9                          +   │
│  Dinner                        +   │
│  [img] Tacos                   ⋮   │
│        For 3 · Not claimed         │
│  [img] Brownies                ⋮   │
│        For 2 · Sam's making it     │
```
- Avatars are initials in a circle. Each person keeps the same colour on
  every phone (from their profile id), and you come first.
- When you're the only member, the strip says "Just you so far" with a filled
  **Invite** button.
- Pull down to sync now. The ⋮ menu holds Invite people, People, Change name
  and dates (owner), Delete plan (owner) or Leave plan.
- Long-press selection, as on Mine, offers **I'll make these** (claim many at
  once) and Delete. The "Plan meals" button is hidden on Shared.

**Shared → Month.** A month grid like Mine's. Each day cell shows one dot per
shared dish (no calories, which are personal). The panel under it lists the
picked day's shared dishes by meal, each with its plan and claim line. A tap
opens the meal sheet.

**Meal sheet for a shared dish**
```
│ Tacos                              │
│ Game night · Sat 9 · Dinner        │
│ ┌ Not claimed yet  [I'll make it] ┐│  or "You're making it · on your list  [Not me]"
│ Who's eating                       │      or "Sam's making it  [I'll make it]"
│ [✓(Y) You] [✓(S) Sam] [ (A) Alex]  │  filter chips with avatars
│ Guests                 (−) 1 (+)   │  people not in the app
│ Servings to cook       (−) 3 (+)   │  worked out; +/− changes "extra"
│ How much you eat  1¼ · 650 kcal    │  yours alone
│ Planned | Made | Skipped           │
│ Open recipe · Swap recipe · Move   │
│ Just me (leaves Sam's and Alex's)  │  takes it off the shared plan, with Undo
│ Delete for everyone                │  on Mine: "Not eating it" instead
```
There's no Lock on a shared dish. On your own dish, if a shared plan covers
that day, the sheet adds **Put on Game night** (it goes there unclaimed, with
Undo).

**Empty and signed-out states**
- Signed out, the Shared tab shows a card: "Plan together", one line on what
  it does, and a **Continue with Google** button that signs you in right there
  (`AccountRepository.signIn`).
- Signed in with no plans, the card has **New shared plan** and **Join with a
  code**.

**Sheets**
- **New shared plan:** a name (blank uses the dates), and first and last day
  with the existing date picker, then Create. Mine → List's period ⋮ gets
  **Share these days…**, which opens the same sheet with the period's dates
  and a switch "Bring my 14 meals" (on). After Create, the new plan opens
  with a snack: "Made Game night · Invite".
- **Invite:** opens the share sheet with "Join my meal plan "Game night" (Sat
  9 Jan) in Meal Planner: Plan → Shared → Join with a code: K7QM-4X2P".
- **Join:** a code box that fills in capitals and the dash for you, a Paste
  button, and Join. Errors show in place ("No plan has that code", "You're
  offline").
- **People:** the avatar, name and Owner/You on each row. The owner gets a ⋮
  on each other member with **Make owner** (asks first). At the bottom:
  Invite, then Leave plan (keeps copies of what you were eating) or Delete
  plan (asks first: "Delete Game night for everyone?", then Undo).
- **Someone else's recipe page:** shows "Sam's recipe" and **Save to my
  recipes**, with no Edit or Delete.

## Server (`supabase/migrations/20261227230000_shared_plans.sql`)
- **Tables** (each gets the `set_server_updated_at()` trigger, switched to
  `clock_timestamp()`; soft delete; no `delete` grants):
  - `shared_plans`: name, start/end day, owner profile, unique `invite_code`.
  - `plan_members`: plan, profile, `user_id`; unique (plan, profile).
  - `planned_meals`: the synced columns only (no portion, people, servings,
    plan_id or locked), plus `claimed_by`, `guests`, `extra_servings`.
  - `meal_eaters`: meal, profile, eating. The id is a UUIDv5 of the meal and
    the person, so every phone makes the same id.
  - `recipes`: id, owner, title, `data` jsonb (5a's `recipe.json` encoding,
    `_encode` in `lib/domain/recipes/recipe_file.dart`), visibility.
- **Row-level security** through two helpers: `my_profile_id()` and
  `is_plan_member(plan)` (security definer, so `plan_members`' own policy
  doesn't loop).
  - Members read plans, members, meals and eaters, and write meals and eaters.
  - A recipe can be read by its owner, or by anyone in a plan that uses it,
    and is written only by its owner.
  - `profiles` gets "read the people you share a plan with".
  - Plans and members are written only through RPCs.
- **RPCs** (security definer, `search_path = ''`):
  - create (makes the code from an alphabet without look-alike letters, using
    `extensions.gen_random_bytes`), join by code, leave (also clears the
    leaver's claims and who's-eating rows), make owner, change name and dates
    (owner), delete and restore (owner).
- Tables added to `supabase_realtime`.
- Storage bucket `photos`: signed-in users read, uploaders write their own
  folder. The paths are random UUIDs, and only photos of recipes on shared
  plans go up.
- **Order:** `db push --remote --dry-run`, then `--yes` (L-283), then
  `db advisors --remote`. Then check the row-level security with SQL that
  pretends to be two users (`set local role authenticated` plus JWT claims)
  inside a transaction that's rolled back, through
  `db query --remote`. If the CLI's role isn't allowed to do that, it's
  checked in the two-account try instead.

## Phone database (schema v21)
- **New tables:**
  - `SharedPlans` and `PlanMembers` (written only by sync).
  - `MealEaters` (`SyncedRow`, UUIDv5 id).
  - `SyncOutbox` (table, row id, queued at).
  - `SyncState` (each table's last `server_updated_at`).
  - `SyncApplying` (a one-row flag).
- **`planned_meals` gets:** `shared_plan_id` (FK), `claimed_by`, `guests`,
  `extra_servings`.
  - On a shared dish, `people` and `servings` are worked out on the phone
    after every change, so every existing reader (shopping, the sheet, the
    "feeds" badge) keeps working.
  - On a shared dish, `portion` is your own.
- **Triggers** in a new `lib/data/db/sync.drift` (added to
  `@DriftDatabase(include:)`, so the schema dumps know about them):
  - `planned_meals AFTER INSERT / UPDATE OF <synced columns>` when it's
    shared. It also queues the dish's recipe when that recipe is yours.
  - `meal_eaters` on insert and update.
  - `recipes AFTER UPDATE` when it's yours and a live shared dish uses it.
  - Each is skipped while `SyncApplying` is set.
- **Upgrade step 21:** plain SQL for the tables, columns and triggers (L-130,
  D-041). Then the schema dump, the generated migration tests, and a v20→v21
  case in `test/data/migration_test.dart`.
- Run `build_runner` with `--force-jit`.

## Sync (`lib/data/sync/`)
- **`SyncBackend` interface:** upsert, changed since, rpc, a stream of nudges,
  photo up/down.
- **`SupabaseSyncBackend`** uses the client that `SupabaseAccountBackend`
  already started. Tests use a **fake server** shared by two in-memory
  "phones" (the pattern of `test/data/recipe_files_test.dart`).
- **`SyncService`** runs while signed in, under the repositories, never from
  screens.
  - **Push:** the outbox, batched, in foreign-key order (recipes → meals →
    eaters). Only your own recipes go up. An outbox row is removed only if it
    wasn't queued again during the push.
  - **Pull:** for each table, rows newer than its cursor minus 5 s
    (overlapping, because commit order doesn't follow timestamp order), in
    foreign-key order (profiles → recipes → plans → members → meals →
    eaters), applied with the flag set.
    - A row still waiting in your outbox isn't overwritten: your push lands
      later, and the last write wins.
    - Recipes are rebuilt from `data` through the 5a reader and tag matching
      (`RecipeFiles`). They're saved by a new
      `RecipeRepository.applyRemote(draft, id, ownerId)`, which keeps the id
      and skips the name check.
  - **When:** at start, on resume, 0.5 s after a local write, on pull-down, and
    when Realtime sends a nudge.
  - **Status** for the people strip: Up to date / Sending… / Offline / Couldn't
    reach the server.
  - **Plans you're no longer in:** if one was deleted, its meals go. If you
    left, the meals you were eating were already copied to your own before
    the leave call.

## Repositories: what counts as "mine"
- **New `SharedPlanRepository`:** create (and bring the week), join, leave,
  make owner, rename or change dates, delete/restore, members, the invite
  code, who's eating, guests and extra servings, claim and unclaim, just me,
  put on a plan. Plus providers.
- **`PlanRepository.watchDays`** (used by Mine, the day log, the food log,
  reminders) returns your own dishes plus the shared dishes you're eating.
  `watchSharedDays(plan)` and `watchShared(from, to)` feed the Shared tab.
- **Planner:** `keptMeals` and `recentMeals` include the shared dishes you're
  eating. `savePlan`, `markPastMealsMade` and the period operations (change
  dates, delete period, clear meals) never touch shared dishes.
- **Delete on Mine** means "not eating it". Moves stay inside the plan's days.
  `setPortion` on a shared dish changes only the portion. Marking it Made
  takes food from your pantry only if you claimed it.
- **`ShoppingRepository.watchSources`:** your own dishes plus the shared
  dishes you claimed.
- **Recipe queries** (Library, its count, planner recipes, side and drink
  choices) add "owned by me", as a subquery on `profiles.is_me`.

## Build order (branch `phase-5c-shared-plans` from `main`; one commit or more per step)
1. Docs: D-280 and D-281, and PLAN.md's 5c line.
2. Server migration: dry run, push, advisors, row-level security check.
3. Schema v21: tables, triggers, upgrade step, dumps, migration test.
4. Sync engine, fake server, two-phone tests: create on A, join on B, a dish
   from A shows on B, last write wins, delete, leave keeps copies, a deleted
   plan clears its meals, a pending row isn't overwritten.
5. `SharedPlanRepository` and the "mine" filters, with tests:
   - the list gets only claimed dishes;
   - the day log uses your portion;
   - generating keeps shared dishes;
   - period operations leave them alone;
   - servings follow who's eating.
6. Screens: the tabs, Shared → List, Shared → Month, the sheets, the meal
   sheet, Mine's badge, the selection claim, someone else's recipe page.
   Widget tests through `pumpApp` with fake account and sync backends.
7. Photos through Storage.
8. Finish: `dart format`, `flutter analyze`, `flutter test`, and a mutation
   spot-check (L-210).
9. Docs and hand-off: PROGRESS, LESSONS, CLAUDE.md's "Current phase", push.
   This is likely more than one session, so the docs are updated at each step.

## Verification
- **Unit and database tests:** the sync engine against the fake server with
  two phones, the repositories, and the v20→v21 migration.
- **Widget tests** at 384×832 dp: each view, sheet and empty state, and
  tapping someone off changes the servings and the list.
- **Emulator:** the x86_64 split APK (L-281, L-284). The emulator has a
  universal build (code 1), so after this only split builds go there.
  - Screenshots of every new screen, checked for fit at 384×832: tab row
    height, the people strip, chips wrapping.
  - Signed out with no setup. Signed in only if the owner adds a second
    Google account there, which also needs that Gmail added as a test user
    (D-276). I'll ask when we get there.
- **Real try**, after the owner's OK: install the arm64 split APK on the phone
  (L-284), then try it with a friend or a second account:
  - create, invite, join;
  - a dish shows on the other phone within about a second;
  - tap Sam off and the servings drop;
  - claim it and it's on your list;
  - leave, and the copies stay;
  - delete, and the meals go.
  - Also confirm the server rows with read-only `db query --remote`.
