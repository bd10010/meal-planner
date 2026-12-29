# 5c-3: shared pantries

Built on `phase-5c-shared-pantries` (worktree `B:\Personal\Meal-Plan_pantry`),
schema **v22**. The owner's wishes: D-278 (answer 2), D-279 (answer 3) and
D-290. Claude's choices: D-291. It reuses 5c-1's sync (D-281, `PLAN_5c1.md`).

## What it does
- **My pantry** stays on the phone, as before. A **shared pantry** ("Apartment")
  is one list of food that everyone in it sees and changes.
- **Pantry tab:** once there's a shared pantry, the title is a switch
  ("Apartment ▾"). A shared one shows its people under the title. "+", the
  receipt scan and the swipes work on the pantry shown.
- **No owner.** Everyone in it is equal: anyone can rename it, invite, or leave.
- **Leaving:** the food stays for the others and goes from your phone.
- **Stop sharing** is only offered to the last person in it: the food moves to
  their own pantry, with Undo.
- **A pantry per plan, picked on each phone:** your own meals have one, and each
  shared plan can have its own (My pantry, a shared one, or none). The shopping
  list checks it, and marking a meal Made takes from it. A shared plan with no
  pick uses the same one as your own meals.
- **Moving** an item to another pantry is in its sheet, with Undo.

## Data
- Phone (v22): `shared_pantries` (name, invite code), `pantry_members`;
  `pantry_items` gets `shared_pantry_id` (null: My pantry) and `added_by`.
  The picks are phone settings: `pantry_own`, `pantry_plan:<plan id>`
  (`mine`, `none` or a pantry's id). `pantry_uses` stays on the phone.
- Never set an item's `shared_pantry_id` back to null, or to another pantry:
  people in the old one would never hear that it left. Copy it and soft-delete
  the old row (`PantryRepository.move`). Null to a pantry in place is fine.
- Server: `shared_pantries`, `pantry_members`, `pantry_items`, readable only by
  the pantry's people. Pantries and members change only through RPCs: create,
  join, leave, rename, delete (last person only), restore.

## Build order
1. Docs. 2. Schema v22 and its triggers. 3. Server migration and its check.
4. Sync. 5. Repositories and "which pantry". 6. Screens. 7. Tests, mutation
check. 8. Server push, emulator, docs.
