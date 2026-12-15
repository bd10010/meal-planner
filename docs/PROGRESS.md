# Progress & handoff

Updated at the end of every working session. Newest status first. Read it
together with `DECISIONS.md` and `LESSONS.md`. These docs are meant to be
enough on their own: you shouldn't need an earlier session's transcript.

---

## Status as of 2026-12-14 (end of session 1)

| Phase | State |
|---|---|
| 0a. Git repo + project docs | 🟡 **Committed locally on `main`. Waiting for the owner to create the GitHub repo and push (owner to-dos below).** |
| 0b. Flutter project, signing, app shell | Not started (next steps below) |
| 1a–1g. Recipes → plan → shopping list | Not started |
| 2–5 | Not started |

**Branch:** `main` (Phase 0 is committed straight to `main`, D-012).

### Done in session 1: planning, repo and docs
- **Planning with the owner.** The approved plan is `docs/PLAN.md`. The owner's answers:
  - Flutter (D-001);
  - offline first, AI pluggable later (D-004);
  - Claude writes the code, the owner tests and steers;
  - recipes → plan → shopping list first (D-007).
- **Added by the owner after the first draft:**
  - saved plan presets and exclusions (D-009);
  - several cooking timers at once (D-010);
  - a GitHub repo and docs for tracking (D-011 to D-013).
- **Repo:** `git init -b main`, `.gitignore` (Flutter template plus signing secrets), `README.md`, `CLAUDE.md`, `docs/PLAN.md`, `docs/DECISIONS.md` (D-001 to D-016), `docs/LESSONS.md` (L-001 to L-013, carried over from Reminders), this file.
- **Remote:** `origin` = `https://github.com/bd10010/meal-planner.git` is added, but the GitHub repo may not exist yet.

---

## Next steps

### 1. Owner: put the repo on GitHub (blocks nothing else, but do it first)
1. On github.com (account `bd10010`): **New repository** → name `meal-planner` → **Private** → leave "Add a README", ".gitignore" and "license" **all off** (the repo must be empty, or its history clashes with the local one) → Create.
2. In VS Code, open `B:\Personal\Meal-Plan_Repo` → Source Control → **Publish Branch** / **Sync Changes**. It signs in with the saved GitHub account (Git Credential Manager), the same as Reminders.
3. Check on github.com that the docs are there.

### 2. Claude: Phase 0b, the Flutter project (on `main`)
1. `flutter create --project-name meal_planner --org com.personal --platforms android .`. It keeps existing files; check with `git status` that `.gitignore` and `README.md` weren't changed. App ID: `com.personal.meal_planner` (permanent, D-003).
2. **Signing key (D-003):**
   - Create `B:/Personal/MealPlanner_Keys/` with `keytool -genkeypair -v -keystore B:/Personal/MealPlanner_Keys/meal-planner.jks -alias meal_planner -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Meal Planner, O=Personal"` and a generated password.
   - Next to the key: a short README (what it is, never lose it, back it up) and a backup copy of `key.properties`.
   - `android/key.properties` (git-ignored): `storeFile`, `storePassword`, `keyAlias`, `keyPassword`.
   - `android/app/build.gradle.kts`: one `signingConfigs` entry used by **both debug and release**. Look at Reminders' `android/app/build.gradle.kts` for the working version.
   - Verify the APK's certificate is `CN=Meal Planner, O=Personal` (`keytool -printcert -jarfile build/app/outputs/flutter-apk/app-release.apk`).
3. App label "Meal Planner" in `android/app/src/main/AndroidManifest.xml`.
4. **Packages for the shell:** `flutter_riverpod`, `go_router`, `dynamic_color: 1.8.1` (exact, L-008), `intl`, `uuid`. Drift and the rest come with Phase 1a.
5. **Skeleton:**
   - `lib/main.dart`;
   - `lib/app/` with `app.dart` (MaterialApp.router, theme from the wallpaper seed color, `dynamicColor` flag per L-006) and `router.dart`: a go_router `StatefulShellRoute` with 5 tabs, **Plan · Library · Shopping · Pantry · More**, each a placeholder screen in `lib/features/<tab>/`;
   - empty `lib/domain/`, `lib/data/` and `lib/importers/` folders (with a `.gitkeep` if needed).
6. **Test:** replace `test/widget_test.dart` (L-004) with `test/app_smoke_test.dart`. It pumps the app at the phone's size (1080×2340 px, devicePixelRatio 2.8125, L-012) with `dynamicColor: false` (L-006) and taps through all 5 tabs.
7. `dart format lib test` → `flutter analyze` (clean) → `flutter test` → `flutter build apk --release` (L-008: check the exit code, not through `| tail`).
8. **Install on the phone:** ask the owner to plug it in with **Auto Blocker off** (L-013), then `flutter run --release -d R5GL40DL5CR` or `adb -s R5GL40DL5CR install -r build/app/outputs/flutter-apk/app-release.apk`.
9. Update this file and `CLAUDE.md`'s "Current phase", commit on `main`, and ask the owner to sync.

### 3. Then Phase 1a on branch `phase-1a-recipe-library`
See `docs/PLAN.md`, "Phase 1". Branch from an up-to-date `main` (D-012).

---

## Owner to-dos
- Create the GitHub repo and push (step 1 above).
- After Phase 0b: **back up `B:\Personal\MealPlanner_Keys\`** (Google Drive or USB). Losing it means app updates need an uninstall, which deletes all recipes and plans.

---

## How to check screens without the phone
1. Start the emulator in the background: `"$LOCALAPPDATA/Android/Sdk/emulator/emulator.exe" -avd Medium_Phone_API_36.1`.
2. Wait until `adb shell getprop sys.boot_completed` prints 1.
3. **Make it match the phone** (L-012). These settings should survive restarts. Re-run them if a screenshot isn't 1080×2340 or shows the gesture bar:
   - `adb shell wm size 1080x2340`
   - `adb shell wm density 450`
   - `adb shell cmd overlay enable com.android.internal.systemui.navbar.threebutton`
   - `adb shell settings put secure stylus_handwriting_enabled 0` (L-011)
4. Build and install: `flutter build apk --release`, then `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-release.apk`.
5. Launch: `adb shell monkey -p com.personal.meal_planner -c android.intent.category.LAUNCHER 1`.
6. Screenshot: `adb exec-out screencap -p > scratch/shot.png` (`scratch/` is git-ignored).
7. Drive it:
   - `adb shell input tap X Y` (pixels on the 1080×2340 screen; dp × 2.8125 = px);
   - `input text "word%sword"` (`%s` is a space);
   - dark mode: `adb shell "cmd uimode night yes"`.
8. When the phone and the emulator are both connected, pass `-s R5GL40DL5CR` (phone) or `-s emulator-5554` to adb, and `-d` with the same ID to `flutter run`.

## Environment notes
- Windows 11. Flutter 3.38.7 at `B:\MoreApps\Flutter\flutter` (on PATH), Dart 3.10.7, Java 17 (Eclipse Adoptium), Android SDK at `%LOCALAPPDATA%\Android\Sdk` (platforms 34 and 36). **Shared with Reminders: don't `flutter upgrade`.**
- adb isn't on PATH: `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`.
- Phone: Galaxy S25 FE, model `SM-S731U1`, adb serial `R5GL40DL5CR`, Android 16 / One UI 8. 1080×2340 px at density 450 = **384×832 dp**, **3-button navigation**. USB debugging is already on (set up for Reminders); Auto Blocker must be off to install (L-013).
- Emulator: `Medium_Phone_API_36.1` (x86_64 Google Play image), set up to match the phone (see above).
- `flutter doctor` warns about cmdline-tools and licenses. That's harmless (L-001). Gradle cache trouble: L-002. Git commits: Bash with a heredoc (L-003).
- Python 3.10 is installed (handy for one-off data prep, e.g. trimming the USDA datasets in Phases 2 and 4). Node and the `gh` CLI aren't installed.
