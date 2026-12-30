# 5d: friends and looking through other people's recipes

Branch `phase-5d-friends`, schema **v24**. The owner's answers: D-301.
Claude's choices: D-302. Their plan ("let friends see my week") isn't in it:
that's 5d-2.

## What it does
- **Library tab:** Home | Mine | Friends under the title. Signed in it opens
  on Home; signed out on Mine. It keeps the last tab while the app runs.
- **Home:** search everyone's recipes, and "For you": other people's recipes,
  the ones most like yours and most liked first. A bookmark on each tile saves it.
- **Mine:** the Library as it was. Selecting recipes has "Who can see it".
- **Friends** (D-306): a search box (friends at once, then everyone by name or
  username) and under it the people: requests, friends, waiting; then your code.
- **Someone's page:** Add friend / Accept / Friends, and their recipes you may
  see, with a search and Mine's filters (D-306), done on the phone.
- **Usernames** (D-305): @samlee under each name; search finds them; changed in
  More -> Account. `20261229230000_usernames.sql`.
- **Who can see it** on a recipe: Everyone (new ones start here) / Friends /
  Only me. **Private account** (More -> Account): at most friends see anything.

## How it works
- **Browsing is online only, through RPCs** (`20261229200000_friends.sql`).
  Never widen the read policies on `recipes` or `profiles`: the sync service
  pulls every row they allow, so every phone would download everyone's recipes.
- **Your recipes go up** through the outbox (triggers, v24) unless Only me. One
  that becomes Only me, or is deleted, goes up emptied, unless a shared plan
  has used it: people there may still need it.
- **Photos nobody needs online are removed** from the bucket after a push
  (`SyncService._dropUnusedPhotos`).
- **Opening someone's recipe** writes it to this phone's database as someone
  else's (as a shared plan's recipes are), so the recipe page just works.
- **Sorting "For you"** is on the phone (`lib/domain/sharing/recommend.dart`):
  your ratings, favorites and what you cook never leave it.
- **A copy saved from someone starts as Only me**, so a friends-only recipe
  isn't passed on to everyone.

## Build order
1. Server migration and its check. 2. Schema v24 and triggers. 3. Sync.
4. Domain and repository. 5. Screens. 6. Tests, mutation check. 7. Server push,
emulator, docs.
