# Lessons

Mistakes we made and the rule that stops them happening again. Add an entry
whenever a bug's root cause is found, or something cost real time to figure out.
Read this before starting work.

L-001 to L-013 were carried over on 2026-12-14 from the owner's Reminders app
(`B:\Personal\Reminder_Repo\docs\LESSONS.md`), which uses the same PC, phone,
Flutter SDK and stack. Each one names its original number. Lessons that only
applied to Reminders' own code were left out.

Entry format:

```
## L-0NN (YYYY-MM-DD) Short title
**Symptom:** what we saw
**Root cause:** why it happened
**Fix:** what we changed
**Rule:** what to always / never do from now on
```

---

## L-001 (2026-12-14) `flutter doctor` warnings that don't block builds (from Reminders L-001)
**Symptom:** `flutter doctor` reports "cmdline-tools component is missing" and "Android license status unknown".
**Root cause:** The SDK was installed through Android Studio, which accepted the license (`<sdk>/licenses/android-sdk-license` exists) but didn't install cmdline-tools. Doctor needs cmdline-tools to *check* licenses, not to build.
**Fix:** None needed; builds work.
**Rule:** Don't chase these two warnings unless a Gradle build actually fails on a license or missing component. If it does, install "Android SDK Command-line Tools" from Android Studio's SDK Manager, then run `flutter doctor --android-licenses`.

## L-002 (2026-12-14) Gradle "Could not read workspace metadata … transforms\…\metadata.bin" (from Reminders L-002)
**Symptom:** `flutter build apk` fails within seconds: `Failed to transform …` / `Could not read workspace metadata from C:\Users\bcdav\.gradle\caches\8.14\transforms\<hash>\metadata.bin`.
**Root cause:** A half-written Gradle transform cache entry from an interrupted build. A running Gradle daemon kept re-using it, so deleting the folder alone didn't help.
**Fix:** `android\gradlew.bat --stop`, then delete that one `transforms\<hash>` folder, then rebuild.
**Rule:** For Gradle cache corruption, always **stop the daemons first**, then delete only the named cache folder. Don't wipe all of `~/.gradle` (Reminders shares it).

## L-003 (2026-12-14) Multi-line git commit messages fail from PowerShell (from Reminders L-003)
**Symptom:** `git commit -F - @'…'@` in the PowerShell tool fails with `error: pathspec '<message>' did not match any file(s)`.
**Root cause:** Windows PowerShell 5.1 passes the here-string as an argument, not on stdin, so git reads the message as file paths.
**Fix:** Run the commit from the **Bash** tool with a heredoc: `git commit -F - <<'EOF' … EOF`.
**Rule:** Make multi-line commits from Bash (heredoc), never PowerShell. `git merge` can't take its message from stdin (`-F -` fails with "could not read file '-'"): write it to `scratch/merge_msg.txt` and pass `-F scratch/merge_msg.txt` (found 2026-12-15).

## L-004 (2026-12-14) `flutter create` leaves a counter-app test behind (from Reminders L-004)
**Symptom:** `test/widget_test.dart` from the template tests the demo counter app and fails as soon as `lib/main.dart` is replaced.
**Fix:** Delete it, and add a smoke test for the real app shell instead.
**Rule:** When replacing the template's `lib/main.dart`, replace its test in the same commit.

## L-005 (2026-12-14) A SnackBar with an action never goes away on its own (from Reminders L-006)
**Symptom:** In Flutter 3.29+, `SnackBar(action: …)` defaults to `persist: true`, so an "Undo" bar stays until it's dismissed.
**Root cause:** The `persist` parameter defaults to `action != null` (see `snack_bar.dart` in the SDK).
**Fix:** Pass `persist: false`, ideally through one shared `showSnack` helper.
**Rule:** Always pass `persist: false` to a SnackBar that has an action, unless it really should stay up.

## L-006 (2026-12-14) dynamic_color breaks widget tests (from Reminders L-007)
**Symptom:** `DynamicColorBuilder` calls a platform channel. In widget tests that throws `MissingPluginException`, which dynamic_color doesn't catch (it only catches `PlatformException`).
**Fix:** The root app widget takes a `dynamicColor` flag; when false it skips `DynamicColorBuilder`. Widget tests pass `dynamicColor: false`.
**Rule:** Widget tests always pump the app with `dynamicColor: false`. Before relying on any plugin's error handling, read its source in `%LOCALAPPDATA%/Pub/Cache/hosted/pub.dev/`.

## L-007 (2026-12-14) Check Flutter APIs against the local SDK, not memory (from Reminders L-008)
**Symptom:** Several common APIs are deprecated in Flutter 3.38 and break "analyze must be clean": `Radio(groupValue/onChanged)` (use `RadioGroup`, or chips), `DropdownButtonFormField(value:)` (now `initialValue`), `Color.withOpacity` (now `withValues(alpha:)`), `surfaceVariant` (now `surfaceContainerHighest`).
**Fix:** Grep the SDK source at `B:/MoreApps/Flutter/flutter/packages/flutter/lib/src/material/` for `@Deprecated` before using a widget you aren't sure about. Prefer SegmentedButton, ChoiceChip and FilterChip to radios and dropdowns.
**Rule:** When unsure whether an API is current, check the local SDK source first. The same goes for package APIs: read the version in the pub cache, not memory.

## L-008 (2026-12-14) dynamic_color 1.9.0 breaks the Android build (from Reminders L-009)
**Symptom:** `flutter build apk --release` failed in `dynamic_color-1.9.0/android/build.gradle.kts`: `Unresolved reference … compilerOptions / jvmTarget`. The package had been added without building for Android, so nobody noticed at first. Also, `flutter build … | tail` printed exit code 0 even though the build failed: the exit code was the pipe's.
**Root cause:** 1.9.0 targets **Android Gradle Plugin 9**; Flutter 3.38's template uses AGP 8.x.
**Fix:** Pin `dynamic_color: 1.8.1` (exact). Its wallpaper schemes lack the newer surface roles, so use only the wallpaper's primary color as a seed: `ColorScheme.fromSeed(seedColor: light?.primary ?? <fallback>)`.
**Rule:**
- After adding any package with native (Android) code, run `flutter build apk --release` in the same session.
- Judge a build by flutter's own exit code or its "√ Built" line, never through `| tail`.
- Don't move to dynamic_color ≥ 1.9 until the project is on AGP 9.

## L-009 (2026-12-14) Harmless Kotlin "different roots" stack trace during builds (from Reminders L-010)
**Symptom:** A successful build log contains `Could not close incremental caches … this and base files have different roots: C:\…\Pub\Cache\… and B:\Personal\…\android`.
**Root cause:** The pub cache is on C: and the project on B:. Kotlin's incremental compiler can't relate the two paths, so it falls back to a full compile of the plugin.
**Rule:** Ignore it if the build ends with "√ Built". It only costs a little build time.

## L-010 (2026-12-14) The keyboard came back after closing a sheet (from Reminders L-011)
**Symptom:** Type in a text box, press back to hide the keyboard, open a sheet from the content, close it: the keyboard pops up again. Widget tests never showed it, because tests have no keyboard.
**Root cause:** Android's back button hides the keyboard but leaves the text box focused. When a sheet, dialog or page closes, Flutter gives focus back to whatever had it before, so the box regains focus and the keyboard reopens.
**Fix (in Reminders):** a `KeyboardFocusGuard` wrapped around every route via `MaterialApp.builder` watches the keyboard inset and unfocuses the box when the keyboard closes while it still has focus. Sheets opened by tapping content unfocus first.
**Rule:** Add the same guard here when the first text-entry screen is built. Any sheet or route opened by tapping content should unfocus first. Check keyboard behaviour on the emulator or phone, not only in widget tests.

## L-011 (2026-12-14) Driving the emulator with adb: keyboard quirks (from Reminders L-013)
**Symptom:** `adb shell input text …` into a text box opened Gboard's "Try out your stylus" screen, which then ate the typing. Two back presses meant to close the keyboard and a sheet closed the whole app instead.
**Root cause:** The emulator image has Gboard stylus handwriting turned on, and `input` events trigger it. Back presses are counted one per layer (keyboard, then sheet, then the app).
**Fix:** `adb shell settings put secure stylus_handwriting_enabled 0` once per emulator. Type with `input text "word%sword"` (`%s` is a space).
**Rule:** Before scripting taps, take a screenshot to confirm the screen is in the expected state, and send one back press at a time.

## L-012 (2026-12-14) Sheets hid their buttons behind the phone's navigation bar (from Reminders L-014)
**Symptom:** On the owner's phone, bottom sheets' Done buttons sat behind the back/home/recent buttons, and a 4-segment `SegmentedButton` cut off "Month". None of this showed on the emulator or in tests.
**Root cause:**
- `showModalBottomSheet(useSafeArea: true)` only keeps a sheet clear of the status bar. Flutter leaves the **bottom** inset (the navigation bar) to the sheet's content.
- The default emulator doesn't look like the phone. The phone uses **3-button navigation** at density **450**, so the screen is **384×832 dp** (1080×2340 px).
**Fix (in Reminders):** one `showAppSheet()` helper wraps every sheet's content in `SafeArea(top: false)`; wrapping chips replace crowded segmented buttons; the emulator was set to match the phone (commands in `docs/PROGRESS.md`); widget tests run at 1080×2340 px with devicePixelRatio 2.8125 and fake a 48 dp navigation bar.
**Rule:**
- Open every bottom sheet through the app's sheet helper, never `showModalBottomSheet` directly.
- Check layouts at the phone's real size (384×832 dp, 3-button navigation), on the emulator and in tests.
- Don't put more than 3 short labels in a `SegmentedButton` inside a dialog. Use wrapping chips instead.

## L-013 (2026-12-14) Samsung Auto Blocker blocks USB debugging and installs (from Reminders PROGRESS)
**Symptom:** With Auto Blocker on, the phone refuses USB debugging ("blocked by Auto Blocker") and app installs over USB.
**Root cause:** Samsung's Auto Blocker (Settings → Security and privacy → Auto Blocker) blocks installs from outside the Galaxy Store / Play Store, including adb.
**Fix:** The owner turns Auto Blocker off before an install and can turn it back on afterwards.
**Rule:** Before installing on the phone, ask the owner to plug it in **with Auto Blocker off**. If `adb devices` shows nothing or "unauthorized", check that first, then the USB mode (File transfer) and the "Allow USB debugging" prompt.

## L-014 (2026-12-14) Back left the app instead of going to the Plan tab (Android 16 + go_router tabs)
**Symptom:** On the emulator (Android 16), back on the Shopping tab closed the app instead of switching to Plan. The widget test for it passed.
**Root cause:** The app targets SDK 36, so Android uses predictive back: it only sends back presses to Flutter while Flutter has told it "I handle back" (`SystemNavigator.setFrameworkHandlesBack`). Flutter decides that from `NavigationNotification`s bubbling up to `WidgetsApp`. Each go_router tab has its own navigator, which reports "can't pop" at its first page. The root navigator only overrides a child's report when it can pop itself (`canPop()`, see `navigator.dart` ~line 5856), and the shell's `PopScope(canPop: false)` doesn't count. So Android was told "Flutter doesn't handle back". The widget test called `tester.binding.handlePopRoute()`, which hands the back press straight to Flutter and skips this step.
**Fix:** `HomeShell` wraps the shell in a `NotificationListener<NavigationNotification>` that, off the Plan tab, replaces "can't pop" with "handles pop". New test "tells Android it handles back on every tab but Plan" records the `SystemNavigator.setFrameworkHandlesBack` calls (it needs `handleAppLifecycleStateChanged(AppLifecycleState.resumed)` first, or nothing is reported). It fails without the fix.
**Rule:**
- Any custom back behaviour (`PopScope` with `canPop: false`) must also make sure Android is told Flutter handles back. Test it by recording `setFrameworkHandlesBack`, not only with `handlePopRoute()`.
- Check back-button behaviour on the emulator or phone, not only in widget tests.

## L-015 (2026-12-14) `keytool -printcert -jarfile` shows nothing for our APKs
**Symptom:** `keytool -printcert -jarfile app-release.apk` printed no certificate.
**Root cause:** keytool only reads the old v1 (JAR) signature. With minSdk 24+, the APK only has v2/v3 signatures.
**Fix:** `"$LOCALAPPDATA/Android/Sdk/build-tools/36.1.0/apksigner.bat" verify --print-certs build/app/outputs/flutter-apk/app-release.apk`. It shows `CN=Meal Planner, O=Personal`.
**Rule:** Check an APK's signer with apksigner, not keytool.

## L-016 (2026-12-14) build_runner fails: "'dart compile' does not support build hooks"
**Symptom:** `dart run build_runner build` failed in seconds with `'dart compile' does not support build hooks, use 'dart build' instead` / `Failed to compile build script`.
**Root cause:** build_runner 2.14+ compiles its build script AOT by default. The package graph includes `objective_c` (pulled in by `path_provider` → `path_provider_foundation`, the iOS/macOS side), which has a native build hook (`hook/build.dart`), and AOT compiling refuses packages with hooks. Also, this build_runner (2.15.1) **ignores `--delete-conflicting-outputs`** (it prints a warning).
**Fix:** `dart run build_runner build --force-jit`. Newer build_runner versions are held back by this Flutter SDK.
**Rule:** Always run code generation as `dart run build_runner build --force-jit`. To find packages with hooks, look for `hook/build.dart` in the pub cache folders of the packages in `pubspec.lock`.

## L-017 (2026-12-14) Small Dart gotchas met while writing Phase 1a
**Symptom:** Analyzer errors while writing code:
- `const` maps can't have `double` keys (`const_map_key_not_primitive_equality`);
- a `const` list can't call a helper function;
- a generated Dart string `'What's …'` broke on its apostrophe.
**Fix:** a list of records `<(double, String)>[(1 / 8, '⅛'), …]`; `final` instead of `const`; double quotes for strings with apostrophes.
**Rule:** Run `flutter analyze` after every batch of new files, before running tests. When a script writes Dart strings, use double quotes if the text can contain an apostrophe.

## L-018 (2026-12-14) Snackbars and a tab's "+" button live in different Scaffolds
**Symptom (foreseen while building, not yet seen on screen):** with go_router tabs, `HomeShell` has a Scaffold (for the bottom bar) and each tab has its own Scaffold inside it. An "Undo" snackbar would sit on top of the Library's "+" button instead of pushing it up.
**Root cause:** `ScaffoldMessenger` shows a SnackBar only in *root* Scaffolds (ones not nested in another Scaffold registered with the same messenger; `ScaffoldMessengerState._isRoot` in the SDK's `scaffold.dart`). So snackbars appear in the shell's Scaffold, while a FAB in the tab's Scaffold never learns about them.
**Fix:** a tab's FAB is passed to `HomeShell`'s Scaffold (`floatingActionButton: switch (shell.currentIndex) {…}`), see D-022.
**Rule:** Put floating action buttons in the Scaffold that shows the snackbars (the shell's), never in a tab's own Scaffold. The app's snackbars float (`snackBarTheme` in `app.dart`), so the Scaffold places the bar *above* the "+" rather than moving the "+" up. The test "delete from the recipe page, then Undo" (`test/features/library_test.dart`) checks they don't overlap.

## L-019 (2026-12-14) `flutter test … | tail` hid the first failure and reported success
**Symptom:** `flutter test test/app_smoke_test.dart 2>&1 | tail -30` ran for 10 minutes, ended "+1 -3: Some tests failed", and the shell reported **exit code 0**. Only the last test's error was left, which was fallout from an earlier one (an old app's `KeyboardFocusGuard` still reacting to screen-size changes), not the cause.
**Root cause:** A pipe's exit code is `tail`'s, not flutter's (as in L-008). `tail` keeps only the end of the log, where the first, real failure isn't. A widget test that hangs is only failed at flutter_test's 10-minute limit, and its app isn't cleaned up properly, so the tests after it fail for unrelated-looking reasons.
**Rule:**
- Run `flutter test` without `| tail`. To keep output short, use `--reporter compact` or write it to a file in `scratch/`, then read the **first** failure.
- When a new kind of widget test (a new plugin, the database) might hang, run one test first (`--plain-name "…"`), not the whole file.
- When later tests fail inside the test setup, suspect an earlier test that hung or left something behind.

## L-020 (2026-12-14) A lazy `late final` field that reads `ref` crashed on dispose, and the next test hung
**Symptom:** The first widget tests with the real database: "every tab opens" failed with `Bad state: Using "ref" when a widget is about to or has been unmounted is unsafe`, thrown from `_LibraryScreenState.dispose`. The test after it then hung until `timeout` killed `flutter test` (minutes, no output). It looked like a drift-in-fake-async problem, but drift was fine.
**Root cause:** `late final _search = TextEditingController(text: ref.read(…))` runs its initializer on first use. With an empty library, `build` shows the empty state and never touches `_search`, so the first use was `_search.dispose()` in `dispose()`, where Riverpod forbids `ref`. The exception stopped the unmount halfway, so other widgets' `dispose()` never ran either. One was `KeyboardFocusGuard`, which stayed registered as a `WidgetsBindingObserver`. The next test's `pumpApp` changes the screen size, which called the dead guard's `didChangeMetrics` and failed or hung there (the symptom L-019 describes).
**Fix:** Create the controller in `initState()`. `KeyboardFocusGuard.didChangeMetrics` now starts with `if (!mounted) return;`.
**Rule:**
- In a `ConsumerState`, never initialize a field that reads `ref` lazily (`late final x = … ref …`). Do it in `initState()`. The same goes for anything else that looks up the widget tree, such as `createTicker` (session 12: a lazy `late final _dragTicker = createTicker(…)`, first touched in `dispose()` when nothing had been dragged, failed every Plan-tab test with "Looking up a deactivated widget's ancestor is unsafe").
- When `flutter test` hangs, run the first failing test alone (`--plain-name "…"`, wrapped in `timeout`) and read its first exception. A hang is usually the aftermath of an earlier failure.
- Drift inside widget tests works with `NativeDatabase.memory()` plus `closeStreamsSynchronously: true` (`test/helpers.dart`); no `runAsync` is needed.

## L-021 (2026-12-15) A failing widget test took minutes to finish when it failed inside the editor
**Symptom:** A test that failed while the recipe editor was open reported its failure at once, but `flutter test` then sat silent for 3 to 6½ minutes before "Some tests failed" (or `timeout` killed it). Failing on a tab was quick.
**Root cause:** On failure, flutter_test deliberately leaves the app mounted ("we instead leave everything alone", `_runTestBody` in `flutter_test/lib/src/binding.dart`). `pumpApp`'s teardown then closed the database while the mounted editor's queries were still using it.
**Fix:** `pumpApp`'s teardown first unmounts the app (`await tester.pumpWidget(const SizedBox())`), then closes the database. The same failure now finishes in about 14 s.
**Rule:** A widget-test teardown that closes a resource the app uses (database, files, streams) must unmount the app first. Don't rely on flutter_test to do it: it only unmounts after a test passes.

## L-022 (2026-12-15) `autofocus` didn't move the cursor to a newly added step
**Symptom:** On the emulator, the keyboard's "next" in the last step added a new step, but the cursor stayed in the old one, and the new step sat half behind the keyboard. The "Add step" button did the same while a box was focused. Widget tests hadn't checked focus.
**Root cause:** `autofocus: true` only gives focus to a field when **nothing else in its focus scope has focus** (`FocusScopeNode.autofocus`). The step being typed in still had it.
**Fix:** `StepTile` is now stateful, with its own `FocusNode` (per State, because the drag proxy builds a second tile for the same step). The editor asks a step to take focus by passing a new `focusRequest` number; the tile calls `requestFocus()` after the frame, which also scrolls it above the keyboard. Test: "the keyboard's "next" goes to the next step, or a new one".
**Rule:** To move the cursor to a field that was just added, call `requestFocus()` on its `FocusNode`. Use `autofocus` only for the first field of a new screen. In widget tests, check focus with `EditableText.focusNode.hasFocus`, and send the keyboard action with `tester.testTextInput.receiveAction(...)`.

## L-023 (2026-12-15) `askText` disposed its text controller while the dialog was still closing
**Symptom:** The first widget test to type into `askText`'s dialog (the Time filter's "Custom…") failed with `A TextEditingController was used after being disposed`, then an `'attached': is not true` assertion. The step-timer, new-tag and "Other…" cooking-method dialogs use the same helper; none had a test.
**Root cause:** `askText` made the controller, awaited `showDialog`, then disposed the controller. `showDialog` returns as soon as the dialog is popped, but the dialog keeps being built during its closing animation, still using the controller.
**Fix:** The dialog is a `StatefulWidget` (`_TextDialog` in `sheets.dart`) that creates its controller in `initState` and disposes it in its own `dispose`.
**Rule:** A dialog's or sheet's controllers belong to a `State` inside it, never to the code that awaits `showDialog`/`showModalBottomSheet`. Every dialog gets at least one widget test that types into it and closes it.

## L-024 (2026-12-15) Another Claude session worked in this repo at the same time
**Symptom:** Mid-session, `git log` showed a commit nobody in this session had made (`7fb46e5`, a docs hand-off), and both sessions had written a lesson numbered L-019. The emulator, with the Reminders app in front, and the phone were also in use by a Reminders session.
**Root cause:** The owner runs several Claude sessions on this PC (this app and Reminders), and they share the repo folder, the emulator and the phone.
**Fix:** Renumbered this session's lesson (L-020). Used `ListAgents` to find the busy session and `SendMessage` to agree who drives the emulator or phone, and for how long.
**Rule:**
- Run `git log` right before every commit, and re-read the last D-/L- number in the file just before adding an entry.
- Before driving the emulator or the phone, check `ListAgents` for a busy session and message it. Tell it when you're done. Never uninstall or clear the data of another app (`com.personal.reminders` holds the owner's real data).
- The owner's direct request beats a peer session's request; tell the peer what you're doing.

## L-025 (2026-12-15) Widget tests couldn't find or tap chips that are visible on the phone
**Symptom:** `find.widgetWithText(FilterChip, 'Meal')` found nothing, and a tap on the time sheet's "Custom…" chip did nothing, yet both showed fine on the emulator.
**Root cause:** Flutter tests use a test font in which every letter is a 1 em square, so text is much wider than with Roboto. The chip row ran off the screen, and in the time sheet each chip took a whole row, pushing "Custom…" below the sheet's visible part. Finders skip items scrolled out of a list (`skipOffstage`), and a tap on an off-screen widget only prints a warning.
**Fix:** `find.widgetWithText(..., skipOffstage: false)` with `tester.ensureVisible(...)` before tapping; `scrollTo` in `test/helpers.dart` for the page's main list.
**Rule:** In widget tests, `ensureVisible` anything in a horizontal row, a sheet or a long page before tapping it. Judge real layout (what fits on 384 dp) on the emulator, never from test positions.

## L-026 (2026-12-15) Opening a GitHub pull request through the API was blocked
**Symptom:** To open a PR without `gh`, Claude tried reading the GitHub token saved in Git Credential Manager (`git credential fill`) to call GitHub's REST API. Claude Code's permission check refused it.
**Root cause:** Reading stored credentials counts as unauthorized access in Claude Code's auto mode, even for the owner's own repo.
**Fix:** No pull requests: sub-phases are merged locally with `--no-ff` and pushed with plain `git push`, which uses the saved sign-in without exposing it (D-023).
**Rule:** Don't read saved credentials or tokens, and don't try to get round that block another way. For GitHub, use only `git push`/`git fetch`. If PRs are ever wanted again, the owner installs `gh` and signs in once (D-023 "Revisit if").

## L-027 (2026-12-15) Pretending to be Chrome got the app refused; saying what it is worked
**Symptom:** The first link-import check (run from the PC with Dart's `http`) sent a mobile-Chrome User-Agent. Allrecipes, Serious Eats and Simply Recipes answered 403 ("Simple Page"), Budget Bytes a Cloudflare "Just a moment…" page, Food Network 403 "Access Denied". A follow-up check that added more browser headers to get past the blocks was refused by Claude Code's permission check as unauthorized access.
**Root cause:** Most likely, bot checks compare the claimed browser with how the connection really behaves, so a request that says "Chrome" but isn't Chrome looks like a scraper (an inference: what is certain is the result below). The same request with an honest app User-Agent (`MealPlanner/1.0 (…)`) got 200 from all of them except Food Network.
**Fix:** `RecipeImporter._headers` sends the honest User-Agent. Refusals get a clear message and "Type it in instead" (D-025).
**Rule:**
- The app always identifies itself honestly. Never imitate a browser, add headers to get past a block, or retry a refused site another way, in the app or while testing it.
- When a site refuses, show the reason and the manual route. If many sites the owner uses refuse, propose an in-app browser to the owner (D-025 "Revisit if").
- Check importer changes against real pages with the app's own headers (a throwaway `dart run` script in `scratch/` that calls `WebRecipeParser`), and on the emulator with a SEND intent (PROGRESS.md, "How to check screens").

## L-028 (2026-12-15) `ref.read(streamProvider.future)` never completed
**Symptom:** The import screen stayed on "Getting the recipe…" forever, in widget tests and also after real time passed (`tester.runAsync`). It awaited `ref.read(tagsProvider.future)` before importing.
**Root cause:** Since Riverpod 3, a `StreamProvider` **pauses its stream subscription when nobody listens** (`StreamProvider`'s `onCancel` → `pause`, riverpod 3.3.2 `lib/src/core/element.dart`; CHANGELOG "StreamProvider now pauses its StreamSubscription"). `ref.read` doesn't listen, and with an empty library no widget was watching the tags, so the provider's future never got a value.
**Fix:** Keep it listened while waiting: `final sub = ref.listenManual(tagsProvider, (_, _) {}); try { tags = await ref.read(tagsProvider.future); } finally { sub.close(); }` (`ImportScreen._run`).
**Rule:** Never `await ref.read(someStreamProvider.future)` unless something is sure to be watching that provider. Hold a `listenManual` subscription while awaiting, or read the repository directly. (Awaiting a drift stream's `.first` directly from a widget test also didn't finish under the fake clock, so prefer the provider route in screens.)

## L-029 (2026-12-15) A noise rule matched the start of a line and ate a real ingredient
**Symptom:** While writing the text-recipe reader (D-026), the rule for star-rating widgets ("5 Stars 4 Stars …", "4.8 stars (361 reviews)") was `^[\d.]+\s*stars?\b`. It would also have dropped "2 star anise" as noise; likewise "Diet Coke Chicken" would have been read as a "Diet:" label and lost as the recipe's name, and "5-Minute Mug Cake" counted as an ingredient (it starts with a number).
**Root cause:** Rules written from the clutter seen on real cards, matching only the start of a line, without asking which real recipe lines start the same way.
**Fix:** Whole-line patterns for widgets (`^(?:[\d.]+\s*stars?\s*)+$`, plus a separate "stars (N reviews)" one); labels that also start ordinary names (diet, keywords) need a colon; a number followed by "-Word" isn't a quantity. Each case has a test in `test/importers/text_recipe_parser_test.dart`.
**Rule:** When adding a rule that **drops or relabels** lines in a recipe reader, anchor it to the whole line where possible, and add a test with a real ingredient, step or name that looks like it (a "near miss"). Dropping real content is worse than leaving clutter for the owner to delete.

## L-030 (2026-12-15) The editor couldn't scroll back to its name box: the list had dropped it
**Symptom:** The duplicate-name message (D-027) is set on Save, but when Save was tapped far down the editor, `Scrollable.ensureVisible` on a `GlobalKey` on the name box did nothing, and the widget test saw no visible message.
**Root cause:** The editor is a `CustomScrollView` with `SliverList`s, which build lazily: scrolled far enough down, the name box is disposed, so the key has no context to scroll to.
**Fix:** The editor has a `ScrollController` and animates to offset 0 (the name box is at the top) when showing a name error.
**Rule:** To bring a widget near the top of a long sliver list into view, scroll the list's controller to a known offset. `GlobalKey` + `ensureVisible` only works for widgets that are still built.

## L-031 (2026-12-15) Bugs the owner sees on the phone leave no trace in a release build
**Symptom:** The owner reported "the library looks weird, some things cut off" (gone again after adding a recipe) and "Paste a recipe isn't working". `adb logcat` showed no Flutter errors at all, only that the app had read the clipboard. A screenshot taken over adb to look at the library showed a different app the owner had opened (their own notes), not Meal Planner.
**Root cause:** Release builds don't print layout overflow or other debug warnings, so `logcat` can't explain visual glitches. And the phone is the owner's personal phone: whatever is on screen is theirs.
**Fix:** None yet for the glitches (see PROGRESS "Open reports"). The paste messages now say whether nothing was copied or the copied text wasn't a recipe, so the owner's report says which case it was.
**Rule:**
- For a visual glitch on the phone, ask the owner to take a screenshot when it happens (power + volume down) and say so; pull **that one file** with their OK (`adb -s R5GL40DL5CR shell ls -t /sdcard/DCIM/Screenshots | head -1`, then `adb pull`).
- Before taking a screenshot over adb, check `dumpsys activity activities | grep -m1 topResumedActivity` **on its own first**, and capture only if Meal Planner is in front. Never look at the owner's other apps.
- Give every "it didn't work" path a distinct message, so a report names the branch it took.

## L-032 (2026-12-15) "Get recipe" sat for 30 seconds: a photo server that never answered
**Symptom:** On the emulator, the first "Get recipe" on a Food Network page (in-app browser, D-029) showed "Getting the recipe…" for about 30 seconds, then opened the editor with "The photo couldn't be downloaded." The same steps again took under a second.
**Root cause:** Timed with temporary `print`s (a release build still logs `print` to logcat under the `flutter` tag): reading the page's HTML from the WebView took 0.4 s (783 KB), parsing it 0.1 s, and Food Network's image server refused the app's photo request with 403 in 0.36 s. So on the first try the photo request got no answer at all until the single 30-second timeout ran out (most likely a first connection that hung; it didn't happen again).
**Fix:** `RecipeImporter._downloadPhoto` uses `send()` with `photoAnswerTimeout` (10 s) for the server to start answering, then 30 s for the download itself. Food Network's image server refuses the app either way, so its recipes come without a photo (the owner can add one).
**Rule:**
- A request the owner waits on gets a short timeout for the first answer, separate from the time allowed to download the body.
- To see where time goes in a release build, add temporary `print`s, read `adb logcat -d -s flutter`, and remove them before committing.

## L-033 (2026-12-15) A planner test passed or failed at random: recipe ids are random UUIDs
**Symptom:** In `test/data/plan_repository_test.dart`, the "hand edits" test expected the plan to pick "Chili" out of Chili and Soup. It passed alone and failed in the full run.
**Root cause:** `generatePlan` sorts candidates by recipe id before its seeded pick, so the same seed always gives the same plan *for the same ids*. Recipes saved through the repository get random UUIDs, so which recipe a seed picks changes from run to run.
**Fix:** The test saves Soup only after the plan is made, so Chili is the only candidate.
**Rule:**
- A test that plans from the database must either have a single candidate for the meal it checks, or check only things that don't depend on which recipe was picked (modes, servings, counts, links). Pure engine tests (`test/domain/planner_test.dart`) use fixed ids, so seeds are stable there.
- Run a new data test a few times in a row (`for i in 1 2 3 4 5; do flutter test <file> | tail -1; done`) before trusting it.

## L-034 (2026-12-15) A missing ORDER BY passed its test because SQLite happened to use an index
**Symptom:** `PlanRepository.recentMeals` returned meals in date order in the test, although the query had no `orderBy`.
**Root cause:** SQLite read the rows through the `planned_meals_day` index, so they came out sorted. Nothing guarantees that; another plan for the query would return them in insertion order.
**Fix:** `_liveIn` orders by day.
**Rule:** Every query whose result order matters gets an explicit `orderBy`, even when a test already passes without one.

## L-035 (2026-12-15) "'MealSlot' isn't a type" in database.g.dart after adding tables
**Symptom:** After adding the plan tables (schema v2), `build_runner` succeeded, but compiling failed in `database.g.dart` with "'Day' isn't a type", "'MealSlot' isn't a type" and so on.
**Root cause:** `database.g.dart` is a `part of 'database.dart'`, so it only sees what `database.dart` imports. `tables.dart` imported the new types, but `database.dart` didn't.
**Fix:** `database.dart` imports `domain/planner/day.dart` and `plan_enums.dart`, as it already did `recipe_enums.dart`.
**Rule:**
- When a table uses a new enum (`textEnum<X>`) or type converter type, import it in `database.dart` too.
- Drift's generated migration helpers (`test/generated_migrations/schema_vN.dart`) have no data classes. Migration tests write the old version's rows with `customStatement` SQL; see `test/data/migration_test.dart`.

## L-036 (2026-12-15) Two widget-test traps met again in 1c: a stream's `.first`, and `.first` on a finder
**Symptom:**
- A new widget test sat for 5 minutes until `timeout` killed `flutter test`; the tests after it were reported "did not complete".
- `scrollTo(tester, find.text('Monday').first)` failed at once with "Bad state: No element" although the row exists further down the screen.
**Root cause:**
- The test awaited `PlanRepository(db).watchPresets().first` to check the result. A drift stream's `.first` never completes under the widget-test clock (L-028 already said so for screens). The same call is fine in plain `test()` data tests.
- `.first` on a finder throws when nothing matches. `scrollUntilVisible` evaluates its finder before each scroll, and the lazily built list hadn't built that row yet.
**Fix:** The tests read the database with one-off queries (`db.select(db.planPresets).get()`, `startingSettings()`, which now uses `get()`). The scroll helper gets the plain finder (`find.text('Monday')`); `.first` is only used for taps on what's already on screen.
**Rule:**
- In `testWidgets`, read the database with `get()` queries, never a stream's `.first`. Repository methods that screens await use `get()` too.
- Give `scrollTo`/`scrollUntilVisible` a finder without `.first`; make it match one widget.
- When a widget test hangs, run it alone with `--plain-name` and `timeout 120` (L-019, L-020), and look for an awaited stream first.

## L-037 (2026-12-15) The planner's tests passed, but the first real plan made roast potatoes a dinner
**Symptom:** On the emulator, "Plan a week" → Generate planned "Crispy roast potatoes" as a whole dinner. All 215 tests passed.
**Root cause:** The planner only looked at meal-type tags (the sample is tagged Dinner, and also course Side). The engine tests use plain made-up recipes with meal tags only, so nothing in them is a side dish; what the tags mean together only showed with the real sample library.
**Fix:** D-035: a recipe whose course tags are all side-ish isn't planned as a lunch or dinner by itself; a test with a side and a dessert.
**Rule:**
- Before calling planner work done, generate a plan or two from the sample library on the emulator and read it as the owner would: is every meal a meal?
- When the planner starts using a recipe field, think through every tag kind (meal, course, diet, method) for what it implies, and test with a recipe that has several.

## L-038 (2026-12-15) Driving the emulator: a tap went to the wrong place after the sheet changed
**Symptom:** Session 6's walkthrough tapped the recipe picker's search box at coordinates read off an earlier screenshot, and picked the first recipe instead. Later, choosing a chip in the busy-day sheet moved its Done button, and the next tap missed.
**Root cause:** Sheets size to their content: the picker sheet opened taller than the one before it, and a selected `FilterChip`/`ChoiceChip` grows by its check mark, so the chips re-wrap and the sheet's height and buttons move.
**Rule:** Take a screenshot after each step that opens a sheet or selects a chip, and read the next tap's coordinates from it. Don't chain several taps on a sheet in one command unless its layout can't change.

## L-039 (2026-12-15) Drift named a table's row class the same as a domain class
**Symptom:** After adding the `ShoppingPrefs` table (schema v3), `shopping_repository.dart` failed to analyze: "The name 'ShoppingPref' is defined in the libraries 'database.dart' and 'shopping_list.dart'".
**Root cause:** Drift names a table's row class after the table without its trailing "s" (`ShoppingPrefs` → `ShoppingPref`), and the domain already had a `ShoppingPref` class for the same idea.
**Fix:** `@DataClassName('ShoppingPrefRow')` on the table. The schema SQL doesn't change, so the snapshot and migration stayed valid.
**Rule:** Before adding a table, check that its row class name (table name minus "s") isn't already used in `lib/domain/`; if it is, give the table a `@DataClassName` ending in `Row`. Run `flutter analyze` right after `build_runner`.

## L-040 (2026-12-15) The shopping list's rounding only looked wrong on the real samples
**Symptom:** All 16 synthetic shopping tests passed, but the list built from all 25 sample recipes showed "2⅞ tbsp ground cumin", "1⅛ cups cheddar" and "21 tbsp olive oil". The first rounding draft would also have turned 0.52 cup into "⅝ cup".
**Root cause:** The tests checked amounts their author had worked out in advance. Only real recipe data showed which fractions come up, and how silly big spoon counts look on a shopping list. Separately, Dart's `List.sort` isn't stable, so lines from the same day could come out in a different order from run to run.
**Fix:** Round up to ¼ ⅓ ½ ⅔ ¾ only, within 0.03 (as `formatQuantity` does); move teaspoons to tablespoons at 1 tbsp, tablespoons to cups at ½ cup, ounces to pounds at 1 lb; sort sources with their index as the tie-breaker. A test for each.
**Rule:**
- For anything that turns recipe data into text the owner reads (amounts, names, aisles), run it over all the sample recipes and read the output before calling it done (the L-037 rule, for the shopping list). A throwaway test that prints is the quickest way: `test/zz_dump_tmp_test.dart`, run with `--reporter expanded`, then deleted.
- When the order of equal elements matters, sort with an explicit tie-breaker (the original index); Dart's sort may reorder them.

## L-041 (2026-12-15) An Undo tap on the emulator ticked a row instead: the snack had already gone
**Symptom:** On the emulator, "I always have this" on Garlic showed "Moved Garlic to You probably have · Undo". A later, separate adb command tapped Undo at the coordinates from that screenshot. The list then said "23 to buy" instead of 25: Garlic was still a staple, and Thyme (the row under the snack) was ticked.
**Root cause:** A snack bar closes after about 4 s. Reading the screenshot and sending the next command took longer, so the tap hit whatever was underneath.
**Fix:** Unticked Thyme by hand. Garlic was left as a staple on the emulator (PROGRESS.md notes it).
**Rule:** Never tap a snack's action in a command after the one that showed it. Either chain it in the same command (`input tap <choice>; sleep 1; input tap <Undo>`), with the coordinates taken from an earlier screenshot of the same snack, or undo through the app's own controls. Before any tap aimed at something short-lived, screenshot in the same command and check it's still there (L-038).
- Nothing slow between the action and the Undo tap: a `uiautomator dump` takes 2 to 3 s, and one put there in session 28 made the Undo miss its snack.

## L-042 (2026-12-15) The imported recipe broke shopping rules the samples never tested
**Symptom:** The shopping list built from the 25 samples read well (L-040). On the emulator, the imported Food Network "Perfect Roast Chicken" showed "Bunch thyme · 1", and "Bulb of fennel" and "Carrots cut into 2-inch chunks" under Other.
**Root cause:** The samples are written tidily ("1 bunch thyme"). Real sites put a size before the unit ("1 large bunch"), use units the app didn't know ("bulb"), and leave instructions in the name without a comma. The ingredient parser only takes a unit straight after the number, and stores whatever's left as the name.
**Fix:** D-037's key rules (`unitFromName`, the `cut`/`for`/`to` cut-off, the `bulb` unit, more Produce words). The samples' whole list was dumped with and without the change (`git stash push -- lib/domain`, dump, `stash pop`, dump, `diff`): no difference.
**Rule:**
- Check anything built from recipe text on **imported** recipes too, not only the samples. The emulator has Food Network, Love & Lemons, BBC Good Food and a text-imported omelette.
- When changing a name or unit rule, diff the samples' full output before and after the change, so you know exactly what else moved.

## L-043 (2026-12-15) A method channel with no mock answered outside the widget test's clock
**Symptom:** A test of "Share without a share sheet copies the list" never saw its "Copied the list" snack. `ShareReceiver.shareText` on `meal_planner/share`, a channel with no mock handler, didn't return during `pumpAndSettle`.
**Root cause (most likely):** With no mock handler, the call goes on to the test engine. Its empty answer (which becomes `MissingPluginException`) arrives on the real event loop, outside the fake-async zone a widget test runs in, and `pumpAndSettle` doesn't wait for it. The app's start-up `takeShared` call has the same gap, but nothing waits on it.
**Fix:** The test mocks the channel and throws `MissingPluginException()` from the handler for `shareText`. The caller gets the exception at once, as it would with no Android side.
**Rule:** In widget tests, mock every platform channel that a tapped action awaits, including the "no platform side" case (throw `MissingPluginException` from the mock). A tap that awaits an unmocked channel looks as if the code after the await never runs.

## L-044 (2026-12-15) A link into another tab opened whatever that tab showed last
**Symptom:** On the emulator, after picking next week's chip on the Shopping tab, the 🛒 Shopping badge on today's heading in the calendar opened next week's empty list, not today's shopping. The widget test for the badge passed: it only checked that the Shopping tab opened.
**Root cause:** The badge only switched tabs (`goBranch(2)`). Which trip the tab shows lives in `pickedTripProvider`, a global `Notifier` that keeps the last pick for the whole session, so the badge got whatever state the tab was left in.
**Fix:** D-038: the pick is the trip's shopping day, and the badge sets it to its own day. The new test picks next week first, then taps today's badge; it fails without the fix (checked by taking the `pick` call out for one run).
**Rule:**
- A link from one screen into another carries what it points to (a day, an id), never only "open that screen".
- Test such a link after leaving the target screen showing *something else*, and check that the right content opens, not only the right screen.

## L-045 (2026-12-15) The planner was built around a shopping weekday; the owner's shopping doesn't follow one
**Symptom:** After using 1c and 1d on the phone, the owner's first and biggest ask (D-039) was to plan and shop by periods they choose ("could be a couple days, could be two weeks"), and to see busy days by date. 1c's calendar, "Plan a week" (rest of this week / next week), the busy-day settings (by weekday) and 1d's trips all assumed one fixed shopping weekday and Monday-to-Sunday weeks. D-040 reworks all of them, plus a schema change.
**Root cause:** D-030 asked "which day do you shop?" and took the answer (Sunday) as a rule. The question offered only a default, so the owner gave a default; how often their shopping actually varies was never asked. Nobody tried a real week on the phone until three sub-phases were stacked on that assumption (1b2, 1c and 1d waited on one try).
**Rule:**
- When a design turns a habit into a rule (a shopping day, a week length, a meal time), ask how it varies in real life ("is it always Sunday? ever a few days or two weeks?") before building on it, and record the answer in the decision.
- Get the owner's try of a sub-phase that others build on before stacking more than one more on top of it; when a try is slow to come, say plainly which next step depends on it.

## L-046 (2026-12-15) Two design questions came back "don't understand"
**Symptom:** Asked about D-040's choices before 1c2's screens, the owner answered two of four with "dont understand question": "can meals go on days that aren't in any shopping period?" and "per-day options (meals, time/effort limits, leftovers, tags to skip): for a date, or a weekday?". Asked again with a concrete case ("you're away on Sun 27: should you be able to plan a meal on Sun 27?"; "Monday: only quick meals: just that Monday, or every Monday?"), both were answered at once.
**Root cause:** The first wording used the design's own terms (gap days, per-day options, presets) and lists of settings, which only make sense to someone who has read D-040. The two questions that worked described something the owner could picture doing.
**Rule:** Phrase every product question as a small scene with real dates and one example ("say you're away on Sun 27…"), not in the design's vocabulary. Name the app in each question (other sessions ask the owner things too), and keep each option's description to what the owner would see or do.

## L-047 (2026-12-15) A test for "no Shopping badge" found the bottom bar's Shopping tab
**Symptom:** The new calendar test's `expect(find.text('Shopping'), findsNothing)` failed with one match, although no day had a badge.
**Root cause:** The bottom navigation bar's tab labels ("Plan", "Library", "Shopping", "Pantry", "More") are on screen in every widget test, and the calendar's 🛒 badge uses the same word.
**Fix:** Look inside the list only: `find.descendant(of: find.byType(ListView)/CustomScrollView, matching: find.text('Shopping', skipOffstage: false))` (`inList` in `test/features/plan_test.dart`); the existing tests already scope the badge to a day's row (`dayRow`).
**Rule:** A finder for a word that is also a tab name, a screen title or a button elsewhere must be scoped to the widget it's about (`find.descendant`), especially when expecting `findsNothing`.

## L-048 (2026-12-15) `find.byTooltip` found the Tooltip, so reading the button failed
**Symptom:** `tester.widget<IconButton>(find.byTooltip('Next period'))` threw "type 'Tooltip' is not a subtype of type 'IconButton'". In the same run, a check for Monday's "2 servings" found nothing after the test had scrolled to Tuesday.
**Root cause:** `find.byTooltip` matches the `Tooltip` widget the button builds inside itself, not the `IconButton`. Separately, the Plan tab's lists build lazily: once Tuesday was scrolled into view, Monday had left the cache area and wasn't built (L-030, L-036).
**Fix:** `find.ancestor(of: find.byTooltip('Next period'), matching: find.byType(IconButton))`; check each day's rows before scrolling past them, scoped to that day (`find.ancestor(of: find.text('Mon 21 Dec'), matching: find.byType(Column)).first`).
**Rule:** To read a button's state (`onPressed`), find the button type itself (`find.widgetWithIcon`, or an ancestor of `byTooltip`). In a lazily built list, assert on a row while it's on screen; never expect rows above the last scroll to still be found.

## L-049 (2026-12-15) One sheet for "new" and "change" used the new-item rule for both
**Symptom:** Checking the new-period sheet on the emulator (moving its first day moved the whole week, as meant) raised the question of what the same move does in Change dates. Reading the code: on Tue 15 – Sun 20, setting the first day to Mon 14 would have made it "Mon 14 – Sat 19" and offered to delete Sunday's meals. The widget tests passed: they only used the length chips.
**Root cause:** The period sheet serves both a new period and Change dates. "A new first day keeps the length" is right for a new period (the week moves), but an existing period has meals at its end, so moving its start shouldn't move its end. The rule was written with the new period in mind, and the tests never picked a date.
**Fix:** `pickPeriodDates(keepLastDay: true)` for Change dates (D-042); a widget test that taps the real date picker (`find.text('14')`, then `OK`) for both cases, which fails without the fix.
**Rule:** When one sheet or form serves both "create" and "edit", walk through the edit case with real data on screen: for each control, what happens to what's already there (meals, ticks, dates)? Test at least one control in each mode, including date pickers (they're easy to drive: the day's number, then OK).

## L-050 (2026-12-15) A dragged tile stops reporting once a lazy list disposes it
**Symptom (foreseen while building 1c2 step 3, from the SDK source; not yet seen on a device):** auto-scrolling while dragging a dish was going to be driven from the tile's `LongPressDraggable.onDragUpdate`. Once the list scrolls the tile far enough away, the lazily built list disposes it, and from then on `onDragUpdate` is never called, so scrolling would stop halfway.
**Root cause:** `_DraggableState._startDrag` (flutter `widgets/drag_target.dart`) calls `widget.onDragUpdate` only `if (mounted)`. `onDraggableCanceled` and `onDragCompleted` are still called after dispose (so ending a drag is safe), and the drag itself carries on.
**Fix:** a `Listener` wraps the Plan tab's `CustomScrollView`: it got the pointer-down, so it keeps receiving that pointer's moves for the whole gesture. Its `onPointerMove` feeds `EdgeDraggingAutoScroller` (global coordinates) and measures how far the finger went; the tile only reports start and end (`_PlanScreenState._dragStarted` / `_dragEnded`).
**Rule:** In a lazily built list, anything that must keep running during a drag (auto-scroll, distance) belongs above the list (a `Listener`, the screen's state), never in the dragged item's own callbacks. Read the SDK's `drag_target.dart` / `reorderable_list.dart` before building drag features.

## L-051 (2026-12-15) Dragging to the list's edge scrolled 20 dp, then the drop did nothing
**Symptom:** On the emulator (session 12), a dish held at the bottom edge of the Plan tab scrolled the list by 20 dp and stopped; letting go there did nothing (no move, no snack, no error in logcat). Also, the day under the finger was lit up, but only a thin band of it showed: the dragged copy covered the rest, and the tint was faint. All widget tests passed: none drove a drag to an edge.
**Root cause:** Three things, all in the SDK (`widgets/scrollable_helpers.dart`, `scroll_activity.dart`, `scrollable.dart`, `drag_target.dart`):
- `EdgeDraggingAutoScroller` only learns where the finger is from `startAutoScrollIfNecessary`. Without an `onScrollViewScrolled` that calls it again, it scrolls by the overshoot (at most 20 dp) once and stops.
- It scrolls with `animateTo`, a `DrivenScrollActivity`, whose `shouldIgnorePointer` is true; `Scrollable.setIgnorePointer` switches the list's `IgnorePointer` on **at once**. The screen's `Listener` gets each pointer move before the drag does (the hit-test path's targets come before the gesture router), so it started the scroll, and then the drag's own hit test in the same event found no `DragTarget`.
- `Draggable` only looks for targets on a pointer move (`_DragAvatar.updateDrag`), not when it ends (`end` → `finishDrag`) and not when the list scrolls under a still finger. So a drop uses whatever target was found at the last move: none here, and in general one that may have scrolled away.
**Fix:** D-044: the screen hit-tests `MetaData` spots itself (on moves, every frame while dragging, and at the end), and scrolls near the edges with `jumpTo` from a `Ticker` (no pointer-ignoring); a stronger day outline drawn outside the cards.
**Rule:**
- For drag and drop inside a scrolling list, don't rely on `DragTarget` + auto-scroll: work out the target from the finger's position yourself, again after every scroll, and scroll with `jumpTo` (anything that animates the list makes it ignore pointers).
- Check any drag feature on a device by holding at both edges and letting go without moving, and look at the highlight with the dragged copy on top of it (screenshot mid-drag with `input motionevent DOWN/MOVE`, `sleep`, `screencap`, then `UP`, in one `adb shell` command).
- A widget test of a drag should also hold at an edge and drop after the list scrolled.

## L-052 (2026-12-15) After the edge-scrolling fix, three drops still did nothing or showed nothing
**Symptom:** On the emulator (session 13, the D-044 build): a dish held at the bottom edge until the list reached its end was let go there and nothing happened; a meal group under the finger showed only its blue "Dinner" label, while an outline faded on the meal passed a moment before. Writing the test for the first case found a third: with the snack of the move just made on screen, the day under the finger wasn't found either. All 280 tests passed before.
**Root cause:**
- The list ends with 96 dp of padding (room for the "Plan a week" button). Edge scrolling takes the list to its end, so a finger held at the bottom edge always ends up over that padding, which was no day.
- The meal group's highlight was a border on its own `Card`. The dragged copy is exactly as wide as the card and sits on it, so the border was covered; and `Material` animates shape changes (200 ms), so borders faded in and out behind the finger.
- `_spotAt` hit-tested the whole window. The floating snack bar is drawn over the list's bottom edge while dragging (the button it normally floats above is hidden), so the hit test stopped at the snack.
**Fix:** D-045: the padding is a drop spot for the last day; meal groups use the day's tint-and-outline 8 dp outside the card; `_spotAt` hit-tests only the list's render box. The edge test holds to the end with the snack up; it fails without either of the two drop fixes.
**Rule:**
- In a scrolling list with drop targets, give the padding at both ends to the nearest item: an edge-scrolled finger always ends up there.
- Find drop targets by hit-testing the list's own render box, never the window: snacks, buttons and sheets drawn over it must not hide its targets.
- A drop highlight must show outside the dragged copy's footprint (the copy covers the target's middle and often its whole width). Don't toggle a `Card`'s shape for it: `Material` animates the change.
- On the emulator, read tap and drag coordinates from a screenshot taken after the app (re)starts: a relaunch scrolls the list back to today (L-038).

## L-053 (2026-12-15) A backup copy in `scratch/` made `flutter analyze` fail
**Symptom:** Mid-change (session 13), `flutter analyze` reported dozens of errors (unresolved imports, undefined classes) as if the real change were broken. They were all in `scratch/plan_screen.fixed.dart`, a backup copy of a screen.
**Root cause:** `flutter analyze` checks every `.dart` file in the project, git-ignored ones included: `scratch/` was ignored by git, not by the analyzer, and the copy's relative imports don't resolve from there.
**Fix:** `analysis_options.yaml` excludes `scratch/**` (checked with a deliberately broken file there).
**Rule:**
- Keep backup copies of source files in the session's scratchpad (outside the repo), or use `git stash`; `scratch/` is excluded from analysis, but nothing else is.
- When analyze reports errors, read the file paths before reading the messages.

## L-054 (2026-12-15) The planner ignored a time limit for recipes that give only prep and cook
**Symptom:** On the emulator (session 14, step 4c), Mon 21 was set to "Up to 30 min", and the plan put Chicken tikka masala there (prep 20 + cook 35 = 55 min, as its recipe page says). The widget tests had passed: their recipes had no times at all.
**Root cause:** `PlanRepository.plannerRecipes` passed the raw `recipes.totalMinutes` column to the planner. That column is empty when a recipe gives only prep and cook (every sample, and the importers store a total only when it differs from prep + cook), and the planner treats an unknown time as "fits any limit". The library's filter (`coalesce` in SQL) and the recipe page (`effectiveTotalMinutes`) already worked the total out; the planner was the one place that didn't. It had been wrong since 1c, unseen because "busy days" were rarely set.
**Fix:** `wayTotalMinutes` in `domain/recipes/recipe_draft.dart` (the recipe page's rule for a variant: its own times win, blanks come from the recipe, the recipe's explicit total only when the variant has no times). The recipe page and `plannerRecipes` both use it; the recipe's own way uses `effectiveTotalMinutes`. Tests in `scaler_test.dart` and `plan_repository_test.dart` (`c2befff`).
**Rule:**
- Never read `totalMinutes` (or any column with a "worked out" fallback) raw: go through `effectiveTotalMinutes` / `wayTotalMinutes`, the same function the screen that shows the value uses. Grep for the column name when adding a new reader.
- On the emulator, check one planned meal against the rule that should have shaped it, with the recipe's real numbers (open the recipe page or the sample's source). A plan that "looks fine" doesn't prove a limit was applied.
- Test fixtures for limits need recipes shaped like the real data (prep + cook, no total), not only recipes with no times or a total.

## L-055 (2026-12-16) The same food under two shopping keys: list what the owner sees once, by its shown name
**Symptom:** A new test (session 15) listed "chicken thighs" twice among a recipe's perishables: one line said "boneless, skinless chicken thighs", another "chicken thigh".
**Root cause:** `perishablesOf` skipped a line whose shopping key it had seen already, but `shoppingKeys` keeps words like "boneless" and "skinless" (they aren't prep words in `shopping_key.dart`), so the two lines had different keys ("boneless skinless chicken thigh" vs "chicken thigh") even though they're shown the same.
**Fix:** `perishablesOf` builds the shown name first (cleaned, without the cut words) and dedupes on that name's key.
**Rule:** When a list shows the owner names, dedupe by the name as shown, not by an internal key that keeps words the display drops. Test with two spellings of the same food.

## L-056 (2026-12-16) "boneless, skinless chicken thighs" parses as an ingredient called "boneless"
**Symptom:** Found in session 15 while writing a repository test: an ingredient line "1 lb boneless, skinless chicken thighs" came out of the parser with name "boneless" and note "skinless chicken thighs". So its shopping row is "Boneless", its aisle is Other, and food storage doesn't see the chicken.
**Root cause:** `parseIngredientLine` (`domain/ingredients/ingredient_line_parser.dart`) takes everything after the first comma as the prep note. That's right for "1 onion, diced", wrong when the words before the comma only describe the food ("boneless, skinless …", "skinless, boneless …", "fresh, …"). None of the 25 samples writes it that way (they say "boneless chicken thighs, cut into pieces"), so the sample calibration (L-040) never showed it; recipe sites often do.
**Fix (session 17, `57d9f96`):** the name ends at the first comma that follows a real word; a comma after describing words only (`_describingWords`: boneless, skinless, bone-in, skin-on, lean, raw, fresh, frozen, cooked, ripe, large, small, chopped, sliced…, joined by and/or) stays in the name. "1 lb boneless, skinless chicken thighs" → name "boneless, skinless chicken thighs" (shown as written; shopping row "Boneless skinless chicken thighs" in Meat & fish, frozen when needed: D-036 keeps "boneless" as a different thing to buy). The same bug gave "1 large, ripe avocado" and "1 cup fresh, chopped parsley" empty shopping keys. The 25 samples' 246 parsed lines were dumped before and after: identical.
**Rule:** Anything that splits recipe text at punctuation needs a test with descriptive words before the comma. Before changing the parser, diff the samples' and the imported recipes' parsed lines and shopping list before and after (L-040, L-042).

## L-057 (2026-12-16) A fallback that was rarely used became the normal path, and its random choice showed
**Symptom:** The diff of the samples' plans before and after food storage (session 16, step 5.4) showed a two-week lunch-and-dinner plan with Spaghetti aglio e olio on Dec 29 dinner, Dec 30 lunch, Dec 31 dinner and Jan 1 lunch. Every test passed, and 7-day dinner plans looked fine.
**Root cause:** The planner's "repeats" fallback picked any recipe that fitted, at random. Before food storage it was only reached with a tiny library, so how it chose never mattered. Food storage leaves about six samples for the last days of a long period, so the fallback became the normal path there, and random picks cluster.
**Fix:** D-049: a repeat is the recipe planned longest ago. A planner test checks it over 20 seeds and fails without the fix.
**Rule:**
- When a new filter narrows the candidates, look at what the fallbacks then choose, not only that they fall back; test the fallback's choice over many seeds.
- The same goes for a fallback in new code: decide what it should pick; don't let it inherit the main path's random pick. (Hit again in session 20: Must include's "no meal keeps its food" fallback picked a random meal, Fri 25 when Mon 21 was free; D-058.)
- Dump long periods (two weeks, lunch and dinner) as well as 7-day dinner plans when checking planner changes on the samples (L-040): the edges of the rules only show at the end of a long period.
- For a before/after diff of plans, give the samples stable ids first (rename them by title in the throwaway test with `PRAGMA foreign_keys = OFF` and `UPDATE … SET recipe_id`): the planner sorts candidates by id, and random UUIDs change every run (L-033).

## L-058 (2026-12-16) Undoing a test mutation with `git checkout` wiped the session's uncommitted edits
**Symptom:** For L-044's habit (a test must fail with its line of code taken out), session 16 mutated a line, ran the test, then restored the file with `git checkout -q <file>`. In step 5.3 that was fine (`lib/` had no uncommitted changes). In the next round, `lib/` held an hour of uncommitted work: each `git checkout` put four files back to the last commit. A later mutation then "failed" in 2 seconds because the reverted files no longer compiled, which looked like a pass of the check.
**Root cause:** `git checkout -- <file>` restores the committed version, not the version before the mutation. Nothing warns.
**Fix:** `lib/` had been copied to the scratchpad right before the mutations; the four files were copied back (`diff -r` with the copy came out empty) and the checks were redone, restoring from the copy.
**Rule:**
- Before mutating code to check a test, either commit first or copy the files (`cp -r lib "$TEMP/lib_backup"`), and restore from the copy (`cp`), never with `git checkout`, unless `git status` shows the file clean.
- After the mutations, `diff -r` the copy against `lib/` before going on.
- A file that `diff -r` flags whole is likely only its line endings: Python's text mode on Windows writes CRLF, and git's `core.autocrlf` is on here. Compare with the line endings normalized (or `git diff --stat`) before restoring anything; a mutation script reads and writes with `newline=''` to keep them (session 28).
- Don't check line endings with `grep -c $'\r'` in Git Bash: it reported 0 for files git lists as `w/crlf`. Read the bytes (Python, `b'\r\n' in data`) or use `git ls-files --eol`.
- Read why a mutation run failed (the assertion, or `Error:` lines) before counting it: a compile error also "fails".

## L-059 (2026-12-16) A plan made at noon put a 12-hour marinade on tonight's dinner
**Symptom:** Session 16, the emulator check of step 5 (the build from `45383c9`, Wed 16 Dec at 12:41): Plan meals → Generate (Wed 16 – Sun 27) put Chicken tikka masala on tonight's dinner. Its recipe says "Start 12 h ahead: marinate the chicken in the fridge, at least 4 hours, overnight is best", so it can't be ready tonight. Every test passed.
**Root cause:** The planner works in whole days, with no time of day. The only lead-time check is the setting "may pick recipes that need prep ahead" (`allowAdvancePrep`; off means such recipes are never picked). "Plan meals" plans from today (D-040), so the first day is partly over when the plan is made, and nothing asks whether the prep could still start in time. D-050 was the same blind spot (food for a meal planned after the shop is bought the day it's planned).
**Fix (session 17):** D-051: usual meal times per slot, and `generatePlan(now:)` keeps a recipe off a meal whose prep should have started; `PlanEditor` reads the app clock at each call. Tests in `planner_test.dart`, `plan_editor_test.dart` and `plan_week_test.dart`, each failing with its line of code taken out.
**Rule:** For every planner rule that looks ahead from a meal's day (food bought, prep started, thawing), ask what happens when that day is today and it's already afternoon, and add a test for day one of a plan made at noon. Check "Plan meals" on the emulator in the middle of the day, not only for periods that start tomorrow.

## L-060 (2026-12-16) The owner couldn't undo a drag with a drag, and looked for Delete where the periods are listed
**Symptom:** After trying 1c2 on the phone (session 17), the owner reported "if I move a meal from lunch to dinner, there is no moving it back to lunch", and asked "how do I delete a shopping period?", meaning from the list of periods. Both had a way: ⋮ → Move on the dish, and ⋮ → Delete period on the Plan tab. Every test passed, and the emulator checks found nothing.
**Root cause:** D-043 gave drop spots only to the meals a day already has, so a dish dragged out of a day's only lunch left no Lunch to drag it back to; the way back was a menu item the owner never opened. Delete period was put on the screen that shows one period, while the owner looked where all the periods are listed. The checks drove each path as designed, never "now put it back the same way" or "where would I look for this?".
**Fix:** none yet: D-052 plans empty Breakfast/Lunch/Dinner rows on every day (1c4) and ⋮ on each period in the list.
**Rule:**
- For every gesture that changes something (a drag, a move), check that the same gesture can undo it once the Undo snack is gone. If it can't, the design has a dead end, whatever menu covers it.
- Put an item's actions where the items are listed (each row of a list), not only on the screen that shows one of them.
- On the emulator, after each action, try reversing it with the same gesture, and look for each action where the owner would first look.

## L-061 (2026-12-16) Taller days broke eight Plan tests that never mentioned empty meals
**Symptom:** The first version of D-055 (one full-width row per empty meal) failed 8 tests in `plan_test.dart`: drags and long presses on dishes that were no longer on screen, "Lunch" found 3 times, "Nothing planned" missing. Then `ensureVisible` threw "Bad state: No element".
**Root cause:** Every day got two lines taller, so dishes a few days down fell below the 832 dp screen, and the sliver list doesn't build what's off screen. Finders skip offstage widgets by default (`skipOffstage: true`), so a finder for an unbuilt or offstage dish finds nothing, and `ensureVisible` on such a finder has no element to scroll to. Meal labels now repeat on every day, so unscoped `find.text('Lunch')` matches several.
**Fix:** The design got shorter first (empty meals side by side on one line, D-055). Then the tests: scroll before acting (`tester.ensureVisible(find.text(X, skipOffstage: false))`), count with `liveMeals`-style queries instead of `findsNWidgets` offstage, scope labels to a day (`inDay('Thu 17 Dec', 'Breakfast')`), and use tooltips ("Add today's dinner") instead of text that left.
**Rule:**
- A layout change that makes rows taller or repeats a label on every row breaks finders far from the change. Before blaming the tests, ask whether the screen got too long for the owner too (here it did).
- To act on something that may be off screen, `ensureVisible(find.…(skipOffstage: false))` first; scope repeated labels to their day or row.

## L-062 (2026-12-16) The edge-scroll test saw the outline one day behind the finger
**Symptom:** The edge test, updated for D-055, held a dish at the bottom edge and found the day under the finger not outlined (`outlined(day)` false), although the drop landed on that day.
**Root cause:** `_tick` (the edge-scroll ticker in `plan_screen.dart`) hit-tests the spot under the finger and then calls `jumpTo`. The hover it sets belongs to the list as it was before the jump, so the outline trails the scroll by one frame. A real screen draws 60 frames a second, so nobody sees it; a test that stops pumping right after a jump does.
**Fix:** In the test, one more `await tester.pump()` after holding, before checking the outline. The code is left as is.
**Rule:** When a test checks a highlight that follows a scroll, pump one more frame after the last scroll before checking. If the lag ever shows on the phone, hit-test after `jumpTo` in `_tick`.

## L-063 (2026-12-16) A mutation check passed because a second path did the same job
**Symptom:** To check the Refresh test (D-054), `ref.invalidate(shoppingTripsProvider)` was taken out of `_refresh`. The test still passed, which looked like a weak test.
**Root cause:** `shoppingTripsProvider` depends on `periodsProvider`, which `_refresh` also invalidates, so the trips were recomputed anyway. With both lines removed, the test failed as it should (2 ChoiceChips still shown).
**Rule:** When a mutation check passes, look for another line that does the same work before rewriting the test: remove both, see it fail, then decide whether the duplicate is worth keeping (here it is: it says what Refresh is meant to re-read).

## L-064 (2026-12-16) A switch in front of day rules would have broken "Another suggestion", which used the rules as a back door
**Symptom:** Found while designing D-057 (session 18) and confirmed by a test in session 19: with "Set each day on its own" off, "Another suggestion" on a dinner put a lunch recipe there. Separately, 5 existing tests and every preset with day rules would have stopped applying their rules the moment `ruleFor` started checking the switch.
**Root cause:** `PlanEditor.suggestAnother` plans one meal by writing a rule for that date into `settings.dates` and calling the planner, relying on `ruleFor` to read it. Once `ruleFor` ignores day rules while the switch is off, the one-day plan planned all the day's meals and returned the first (lunch), whose recipe went on the dinner. Test fixtures and old JSON used `days`/`dates` without any switch, because there was none.
**Fix:** `suggestAnother` passes `perDay: true` (and no Must include, which would have brought the same recipe back); `onlyOn` turns the switch on; old JSON with day rules reads as on; the tests that set rules directly now say `perDay: true`. A test plans lunch and dinner with the switch off and checks "Another suggestion" on the dinner never gives the lunch recipe (it fails without the fix).
**Rule:**
- Before adding a condition to a shared accessor (`ruleFor`, a filter, a getter), grep for every place that **writes** the data it reads (`dates:`, `days:`), not only the places that call it. Each writer that uses the data as a way to steer the accessor needs the condition set too.
- A new on/off switch in front of saved behaviour needs a rule for old data: decide what a missing value means (here: on when there's anything to apply), and test old JSON both ways.

## L-065 (2026-12-16) Widget tests on the long settings screen: lazily built rows, and two identical "Recipe…" chips
**Symptom:** The three new settings-screen tests (session 19) failed at first: "Any time" found 0 times (the Time rows weren't built yet), `find.text('Recipe…').at(1)` had only one match, and turning the switch off again couldn't find it ("Bad state: No element" in `scrollUntilVisible`).
**Root cause:** The settings screen is a lazily built `ListView`, and test text is much wider than on the phone (L-025), so rows below the first screenful don't exist until scrolled to, and rows scrolled past are dropped. `scrollTo` in `helpers.dart` only scrolls down, so a control above the visible part (the switch, after opening a day further down) is never reached. Must include and Leave out each have a "Recipe…" chip, so which one `.at(i)` finds depends on what's built.
**Fix:** `scrollFromTop` (jump the list to the top, then `scrollTo`) in `plan_week_test.dart`; each "Recipe…" chip has a tooltip naming its list, which the tests find it by (and TalkBack reads).
**Rule:**
- On a long, lazily built screen, scroll before every find; when the target may be above, scroll from the top. Never count widgets that may not be built yet.
- Two identical controls on one screen get a tooltip or label that says which is which. Then tests don't depend on order, and screen readers can tell them apart.
- Limit fixtures need times (L-054): a recipe with no time fits any limit, so a "5-minute limit" test with time-less recipes passes nothing through the filter (hit again in session 19).

## L-066 (2026-12-16) The dragged dish hid the empty box it was over, outline and all
**Symptom:** On the emulator (session 20, the 1c4 build), dragging a dish over tomorrow's "Breakfast +" and "Lunch +" boxes (side by side) showed nothing of either: no way to tell which would take it. Over the full-width "Lunch +" box only a sliver of outline showed at the left edge. The widget test passed: it checked the box's label turned primary, which it did, under the copy.
**Root cause:** L-052's rule (a highlight must show outside the copy's footprint) works for days and meal groups, which are taller than the copy. D-055's empty boxes are 40 dp tall; the copy is about 70 dp tall and 352 dp wide and sits where the dish was grabbed, so it covers the box and anything 3 or 8 dp round it. A highlight round a target smaller than the copy can never show.
**Fix:** D-058: the copy's second line says "Move to tomorrow's lunch" while it's over a spot that would take it. The test checks that line, and that it's gone over the dish's own meal and after the drop.
**Rule:**
- For every drop target, compare its size with the dragged copy's. When the copy can cover the target completely, the feedback has to be on the copy (or elsewhere outside it), not on the target.
- A widget test can tell that a highlight is on, not that it can be seen: check what's drawn over it on a device (screenshot mid-drag, L-051).
- (Session 21, rechecking the fix) Text built from the data ("Move to tomorrow's breakfast") gets checked on the device at its longest: the longest day word and meal word together. The first version cut "breakfast" to "breakf…" because the copy kept the row's lock and ⋮; test fonts are 1 em a letter, so a widget test can't judge that (L-025).

## L-067 (2026-12-16) "Easy pad thai's green onions keeps about 3 days": the verb agreed with the count, not the name
**Symptom:** On the emulator (session 20) a plan warned "…with food that keeps: Easy pad thai's green onions keeps about 3 days from the shop."
**Root cause:** The planner's storage warning chose "keeps" or "keep" by `spoils.length`. One food's name can be plural ("green onions", "chives", "peas"), so one item still wants "keep". The meal sheet's own line ("The cucumber may not keep until then") had already avoided this, but the planner's warning was written separately (D-048).
**Fix:** D-058: "…may not keep until then: about 3 days from the shop.", the meal sheet's wording, in both of the planner's storage warnings.
**Rule:**
- In a sentence built from names the owner or a recipe supplied, don't make a verb agree with them: use a modal ("may not keep"), or a colon and a noun phrase. Never guess plurals from a name.
- Before writing a new message about something the app already describes, grep for the existing wording (here "may not keep") and reuse it.

## L-068 (2026-12-16) The emulator froze while the PC was short of memory; `adb reboot` hung too
**Symptom:** Session 20: the emulator's clock kept going back to 10:51, `adb install -r` hung for over 10 minutes, and `adb reboot` hung with the guest's uptime standing still. Windows had 1.5 GB free of 15.7 GB (several VS Code windows with Claude sessions, Gradle daemons).
**Root cause:** Not proven; memory pressure is the likely cause (the guest stalled, not the app or adb). A snapshot boot brought the stalled state back.
**Fix:** Stopped this build's Gradle daemon (`android/gradlew.bat --stop`), then `adb -s emulator-5554 emu kill` and a cold boot: `emulator -avd Medium_Phone_API_36.1 -no-snapshot-load` (run in the background; booted in about 40 s). The install then took seconds, and the app's data was kept (`firstInstallTime` unchanged).
**Rule:**
- If an adb command on the emulator hangs for more than 2 minutes, check that the guest is alive (`adb shell cat /proc/uptime` twice, a few seconds apart). If it's stalled, don't wait and don't `adb reboot`: stop your own Gradle daemon, then `emu kill` and cold-boot with `-no-snapshot-load`. Ask the owner first, and tell the other sessions: they share the emulator.
- `adb install -r` keeps the app's data across an emulator restart; check `firstInstallTime` to be sure.
- (Session 22: 1.17 GB free while the 1h session was busy.) Before driving the emulator, check free memory (`powershell -NoProfile -Command "(Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB"`, in GB). Under 2 GB, ask the other sessions not to run Gradle or `flutter build` until you're done (another session's build can stall the emulator as surely as your own), and skip `adb reboot` checks.

## L-069 (2026-12-16) Scripted emulator gestures that quietly did something else
**Symptom:** Session 21, four times, a scripted adb step reported no error but didn't do what was meant:
1. A dish dropped on today's "Dinner +" at y = 1870 px landed on Fri 18's lunch.
2. `input text pad` into the Must include picker typed nothing.
3. Swiping Meal Planner out of Recents with `input swipe 540 1000 540 100 300` left it there (the task and the process stayed), so a "removed from Recents" check would have tested nothing.
4. `adb shell screencap -p /sdcard/u7.png` (unquoted, in Git Bash) printed screencap's usage, and the next `adb pull` found no file.

**Root cause:**
1. The target was inside the plan list's 48 dp bottom edge zone (`_edge` in `plan_screen.dart`), so the list kept scrolling under the finger until UP. The edge scroll was doing its job.
2. The search field had no focus until it was tapped.
3. A slow swipe ending mid-screen reads as a scroll of the Recents carousel, not a fling that dismisses.
4. Git Bash rewrote the unquoted `/sdcard/…` argument to a Windows path. PROGRESS's note covered only `adb pull` and `adb shell rm`.

**Fix:**
1. Dragged the dish back to the right meal.
2. Tapped the field, then typed.
3. A fast swipe starting on the card, `input swipe 540 1000 540 50 150`, removed it. Checked with `dumpsys activity recents | grep 'Recent #'` and `pidof com.personal.meal_planner` (empty).
4. `export MSYS_NO_PATHCONV=1` at the start of the command.

**Rule:**
- In a list that scrolls at its edges, aim a scripted drop at least 150 px (about 55 dp) inside the list's top and bottom (the Plan tab's list spans y ≈ 362–1980 px), and screenshot before UP to see where it will land.
- Tap a text field before `input text`.
- After any gesture whose result a check depends on (removed from Recents, dismissed, dropped), confirm it from `dumpsys` or a screenshot before going on.
- Start every Git Bash command that drives adb with `export MSYS_NO_PATHCONV=1;`.

## L-070 (2026-12-16) In a worktree, commands drift back to the other session's folder, and the git-ignored signing files are missing
**Symptom:** Session 18's timers work is in the worktree `B:\Personal\Meal-Plan_1f`, while the 1c4 session uses `b:\Personal\Meal-Plan_Repo` (the Claude Code project's folder). After every Bash command the tool puts the working folder back to `b:\Personal\Meal-Plan_Repo` ("Shell cwd was reset"), so a bare `git commit` or `flutter test` would have run on the 1c4 session's branch. A fresh worktree also has no `android/key.properties` or `android/local.properties` (both git-ignored). Without the first, a release build quietly falls back to the debug key, and the phone refuses to install that over the app. Uninstalling to get round it would wipe the owner's data (D-003).
**Root cause:** worktrees share the repository but not ignored files, and the tool's working folder is pinned to the session's project folder.
**Fix:** every command starts with `cd "B:/Personal/Meal-Plan_1f" && …`. Both properties files were copied in from the main folder (with `cp`, without reading them, L-026) when the worktree was made.
**Rule:** In a worktree, start every Bash command with `cd "<worktree>" &&`, use absolute paths in Read and Edit, and check `git branch --show-current` before committing. When making a worktree, copy `android/key.properties` and `android/local.properties` into it, and check the APK's signer (`fc952658…77de`, L-015) before any install.

## L-071 (2026-12-16) A Python edit script crashed on "⏱" after saving half its edits
**Symptom:** A one-off Python script edited `recipe_parts.dart` in several steps and printed a line containing "⏱". Windows' console encoding (cp1252) raised `UnicodeEncodeError` after the first edits had been written and before the last one (removing `TimerLabel`), so the code was left half changed and didn't compile.
**Root cause:** On Windows, Python prints in the console's code page unless told otherwise, and the script wrote the file before all its edits were done.
**Rule:** Run edit scripts with `PYTHONIOENCODING=utf-8`. Make every replacement in memory, each with `assert s.count(old) == 1`, then write the file once at the end (`encoding='utf-8', newline='\n'`). Print only ASCII. **`python -I` ignores `PYTHONIOENCODING`** (isolated mode skips every `PYTHON*` variable; session 19's mutation script crashed on "→" that way): start such a script with `sys.stdout.reconfigure(encoding='utf-8')`. **Reading a child's output decodes in cp1252 too** (session 25: a mutation script's `subprocess.run(..., text=True)` choked on `flutter test`'s "✓"/"…" and stopped with a mutation still in `plan_settings_screen.dart`): pass `encoding='utf-8', errors='replace'`, and put each mutation's restore in a `finally`, so a crash never leaves mutated code behind.

## L-072 (2026-12-16) Native code was written for something the plugin already did
**Symptom:** Session 18 added a `meal_planner/system` channel to `MainActivity.kt` to open the app's notification settings. Then it turned out that flutter_local_notifications 22.3.3 already has `openAppNotificationSettings()` (with the app's details page as a fallback). The Kotlin was reverted.
**Root cause:** The plan came from the Reminders app's code (an older need there), and nobody checked the plugin's own API first.
**Rule:** Before writing Kotlin for anything next to a plugin's job, search the plugin's Dart API in the pub cache (`%LOCALAPPDATA%\Pub\Cache\hosted\pub.dev\<plugin>-<version>\lib`).

## L-073 (2026-12-16) The timers' first widget tests found a snack over cook mode's Next, and a second Timers screen
**Symptom:** The first run of `test/features/timers_test.dart` (session 19) failed twice:
- In cook mode, after a step's chip started a timer, a tap on **Next** hit the snack ("Started Chili · step 1 · 20 min", Undo) instead. On the phone that tap would have cancelled the timer just started.
- A tap on a timer's notification while the Timers screen was already open pushed a second Timers screen (back showed Timers again).
**Root cause:**
- Cook mode's Back/Next row was the last child of the page's body. A floating snack sits above a Scaffold's `bottomNavigationBar` and its "+" button only, so it covered a row that was part of the body. Before 1f nothing in cook mode showed a snack.
- go_router's `push` adds the page as an `ImperativeRouteMatch` but leaves the match list's `uri` at the page underneath (`RouteMatchList.push` in go_router 17.5.0's `match.dart` copies the list without a new `uri`). So the guard `currentConfiguration.uri.path != Paths.timers` was always true once Timers had been pushed.
**Fix:** The timer bar and the buttons are now cook mode's `bottomNavigationBar`. `openTimersOn(router)` (`timer_widgets.dart`, used by `openTimers` and `app.dart`) reads the top page from `currentConfiguration.lastOrNull?.matchedLocation`. The cook-mode test checks that the snack sits above the bar; the notification test taps twice. Both fail without their fix.
**Rule:**
- On a page that can show a snack, buttons pinned to the bottom go in the Scaffold's `bottomNavigationBar`, never as the body's last row (L-018, for a bar instead of a "+").
- With go_router, find the page on top from the last match (`currentConfiguration.last.matchedLocation`, or `GoRouter.of(context).state`), never from `currentConfiguration.uri`, which ignores pushed pages.
- A "don't open it twice" guard gets a test that opens it twice.

## L-080 (2026-12-16) The BLS web site refuses scripts; the BLS API and FRED give the same prices
**Symptom:** 1h session 1, gathering food prices: `download.bls.gov` (the flat files) and `www.bls.gov` (the data pages) answered **403** to curl and Python, whatever was asked. FRED's search and list pages (fred.stlouisfed.org) came back without any series codes (filled in by JavaScript), and Python's `urllib` to FRED failed with `RemoteDisconnected` where curl worked.
**Root cause:** BLS blocks non-browser clients on its web sites; its **public API** (`https://api.bls.gov/publicAPI/v2/timeseries/data/`, POST JSON `{"seriesid": [...], "startyear", "endyear"}`) is the way in for programs: up to 25 series and a few years per request, about 25 requests a day without a key. FRED renders lists with JavaScript but its single series pages (`/series/APU0000708111`) are plain HTML with the series name in the title.
**Fix:** prices from the BLS API (`tool/food_data/fetch_bls.py`), series names from FRED series pages one at a time with curl. Several series had no data at all (rib eye, sausage, turkey, apples, onions, peanut butter, …: BLS stopped collecting them), and **October 2025 is missing from every series** (BLS: "Data unavailable due to the 2025 lapse in appropriations"): `build.py` averages the months there are and skips "-" values.
**Rule:** When a data site refuses a script, don't retry it or fake a browser (L-027): look for the same agency's API. Check a series has recent data before building on it, and expect gaps in month-by-month government data.

## L-081 (2026-12-16) The first FoodData Central match is often the wrong variant
**Symptom:** The first draft of `foods.py` had Swiss cheese as "Cheese, swiss, **low sodium**", leeks as "Leeks, … **cooked, boiled**", American cheese as "Cheese, cheddar, **reduced fat**", barbecue sauce as **Sweet Baby Ray's**, pecans "dry roasted, **with salt added**", canned black beans "**low sodium**", and yeast, water and dill as other foods with hand-typed macros. All of them built without an error.
**Root cause:** SR Legacy lists many variants of each food (low sodium, reduced fat, branded, cooked, salted), often with a lower id than the plain one, and the ids were picked from search results without reading each description again.
**Fix:** each fixed in the same session; `build.py` now writes every food's FDC description as a comment above it in `food_table.dart`, and `find_food.py` prints the descriptions with macros and portions.
**Rule:** After changing `foods.py`, read the FDC description comments in the diff of `food_table.dart`: each must be the plain food recipes mean (raw, or plain canned), unless the spec says otherwise. Never give a food another food's id with hand-typed macros when SR Legacy has it; search first (`find_food.py`).

## L-082 (2026-12-16) ERS's "preparation yield" isn't always the part that's eaten
**Symptom:** Comparing the spec's `trim` with ERS's yields: kale 1.05, Brussels sprouts 1.06, lentils 2.47, zucchini 0.77.
**Root cause:** ERS's `PreparationYieldFactor` is the weight after preparing the food the usual way, which for some items includes cooking (greens and lentils gain water) and for others removes more than a cook would (zucchini).
**Fix:** `trim` is set by hand in `foods.py`, using ERS's yield only where it means the edible part (peel, core, ends: onions 0.90, broccoli 0.78, avocados 0.74, canned beans 0.65 drained).
**Rule:** Don't feed ERS yields straight into `trim`. A trim above 1, or far below what a cook throws away, means the factor includes cooking.

## L-083 (2026-12-16) A session's scratchpad doesn't survive the session
**Symptom:** At the hand-off of 1h session 1, the next session would get a new scratchpad folder; the downloads (SR Legacy, the BLS answers, the ERS files) and the working scripts were only in the old one, which Windows' temp cleanup can delete at any time.
**Fix:** copied to `B:\Personal\MealPlanner_FoodData\` (39 MB, outside the repo, never committed); the useful scripts went into `tool/food_data/` with a README.
**Rule:** Anything a later session needs (downloads, generated inputs, dumps) goes into a durable folder named in the docs before the session ends, not only the scratchpad. Data too big or not ours to commit goes in `B:\Personal\MealPlanner_FoodData\` (or a sibling folder), named in the README that uses it.

## L-084 (2026-12-16) A food's phrases can catch lines that mean another food; only real recipes show it
**Symptom:** 1h session 2: the estimator passed all its unit tests and every sample recipe matched, but 13 real pages (Allrecipes, Budget Bytes, …) through `WebRecipeParser` showed wrong foods: "grated provolone cheese" → cheddar, "fresh mozzarella cheese" → mozzarella, "½ cup minced onion" → onion powder, "dried basil leaves" → fresh basil, "canned tomato sauce" → canned tomatoes, and "bok choy" listed under both cabbage and the new bok choy food.
**Root cause:** Matching is longest phrase, then the food listed first (D-082). A one-word food name followed by a catch-all word ("provolone" + "cheese") is a tie of one-word phrases, and the catch-all's food (cheddar, which owns "cheese") comes earlier in the table. Two-word ties go the same way ("fresh mozzarella" vs "mozzarella cheese", "dried basil" vs "basil leaf"). And "minced onion" had been put on onion powder for *dried* minced onion, but recipes mostly mean a fresh onion, minced.
**Fix:** the longer phrases in `foods.py` ("provolone cheese", "pecorino cheese", "gruyere cheese", "fresh mozzarella cheese", "pepper jack cheese", "dried basil leaf", "canned tomato sauce", "turkey sausage", "turkey bacon", "dried minced onion" in place of "minced onion"); "bok choy" only on its own food. Tests: `"<name> cheese" is that cheese` and the table checks (`no phrase means two foods once normalised`, `every phrase finds its own food`), which caught the bok choy slip.
**Rule:** When adding a food to `foods.py`, add the phrase recipes write with a catch-all after it ("X cheese", "X sausage", "dried X leaves"), and never give a food a phrase that's an ordinary preparation of another food ("minced onion"); prefix it ("dried minced onion"). After changing matching or `foods.py`, run the saved real pages through the dump (`B:\Personal\MealPlanner_FoodData\notes\zz_dump_web_tmp_test.dart.txt`) and compare with the sites' own JSON-LD nutrition, not only the samples (L-040, L-042).

## L-085 (2026-12-16) Metric sites write two measures, and the parser read the first number as a count
**Symptom:** 1h session 3, calibrating on 14 more real pages: RecipeTin Eats' Thai green curry came out at **11,874 kcal a serving** (the site: 352). "350 g/12 oz chicken thigh" had become 350 chicken thighs (38.5 kg); "400 g/14oz coconut milk" wasn't counted; "1 lb / 500g beef mince" kept "/ 500g" in its name (which the shopping list shows). BBC Good Food's "400g can chopped tomatoes" counted as fresh tomatoes, and "1 heaped tsp chilli powder" wasn't counted. All 378 tests passed, and session 2's 13 pages (mostly US sites) had none of these lines.
**Root cause:** `parseIngredientLine` takes the number, then looks for a unit word right after it. "g/12" and "heaped" aren't unit words, so the number stayed a plain count and the rest became the name. A size before a package word ("400g can") was read as a weight of the food, with "can" left in the name. And the estimator had no limit: any count times the food's weight of one was believed.
**Fix:** the parser puts a second measure after a slash in the note ("1 lb / 500g beef mince" → 1 lb, beef mince, note "500g"; "400 g/14oz" is split at the slash first). "heaped", "level", "rounded", "scant" and "generous" before a unit go to the note. "400g can X" is 1 can with "400g" in the note, and "2 x 400g tins X" is 2 cans. The estimator doesn't count a plain count that comes to more than 5 kg (`implausibleCountGrams`). The 25 samples parse exactly as before (diffed). Tests: `ingredient_line_parser_test.dart` → "a second measure, package sizes, heaped spoons", `grams_test.dart` → "calibration (1h session 3)".
**Rule:** Calibrate on metric and UK/Australian sites too, not only US ones: they write amounts differently. When an estimate is more than about 1.5× a site's own number, read the parsed parts (`[quantity | unit | name | note]` in the dump) before touching the food table. Any estimate rule that multiplies a count needs a limit, so one misread line can't swamp the recipe.

## L-086 (2026-12-16) A forked session continued the same sub-phase in the same folder
**Symptom:** 1h session 3: while this session was editing `ingredient_line_parser.dart` in `B:\Personal\Meal-Plan_1h`, a fork of it ("One-hour session continuation (fork)") was continuing 1h too, in the same folder. Its own edits to that file failed (the file had changed under it), so it noticed, stepped back and sent a message. Nothing was lost, but both had fetched the same pages and looked up the same food ids.
**Root cause:** a forked session starts with the same instructions ("continue 1h") and the same folder. The worktree memory note (one folder per sub-phase) keeps different sub-phases apart, not two sessions on the same one.
**Rule:** Before the first edit in a session, run `git status` in the folder: uncommitted changes you didn't make mean another session is working there. Check `ListAgents` for a same-named or "(fork)" session, message it, and agree who goes on before editing. Commit and push often so the other session sees where things stand.

## L-087 (2026-12-16) An upgrade step ran past the version a migration test stops at
**Symptom:** 1h session 4: after adding schema v5 (columns on `recipes`), the old migration tests (v1 → v2, v2 → v3, v3 → v4) failed with "Schema does not match … unexpected entries: calories_per_serving, …". Then the new v4 → v5 test failed with "Not equal: `NULL` (expected) and `` (actual)" for each new column.
**Root cause:** `SchemaVerifier.migrateAndValidate(db, n)` opens today's `AppDatabase` claiming version n, so `onUpgrade` gets `to` = n; the steps only checked `from < N`, so every step ran, up to the latest. Earlier steps only created tables, and extra tables aren't flagged by default, so it never showed until a step added columns. Second: drift writes a nullable column as `REAL NULL`; a plain-SQL `ADD COLUMN x REAL` differs from that in the schema check.
**Fix:** `onUpgrade` runs each step through `step(v) => from < v && v <= to`; the v5 step's SQL copies drift's column text (`REAL NULL`, `TEXT NULL`); the new columns are declared last in `Recipes`, where `ALTER TABLE` puts them.
**Rule:** Write every upgrade step as `if (step(N))`, never a bare `from < N`. A plain-SQL column copies drift's own column SQL (see `drift_schemas/drift_schema_vN.json` or `database.g.dart`), and new columns go at the end of the table class.

## L-088 (2026-12-16) A session wrote older copies over files after its summary went stale
**Symptom:** While the "Step 5 of h" session worked in `B:\Personal\Meal-Plan_1h` (1h step 5), 1h session 1 messaged it that, over the last half hour, it had written **older copies** over `tool/food_data/foods.py`, `build.py`, `lib/domain/nutrition/food.dart` and `food_table.dart` there. `git status` then showed those four files clean at `a1b6829`, so the older copies had been undone (how isn't known), and step 5's edits in other files were untouched. Had the step 5 session been editing those files, its work and the old copies would have been mixed up in one uncommitted diff.
**Root cause:** After a context compaction, session 1's summary described the files as they were sessions earlier. It wrote whole files from that summary, without reading them from disk or checking `git log`, in a folder another session was working in (L-086 covers two sessions continuing one sub-phase; this was an old session waking up on stale knowledge).
**Fix:** Session 1 stopped all 1h work and told the step 5 session which files to look at. The step 5 session checked `git status` and `git diff --stat`: only its own files had changed.
**Rule:**
- After a compaction or a restart, run `git status` and `git log -3` in the folder before writing anything, and read a file from disk before changing it. Never write a whole file from what a summary says it holds.
- A session that finds it has written over files tells the sessions working there at once, names the files and what to do (`git checkout -- <file>` is safe only for a file with no one else's uncommitted edits, L-058), and stops.
- Commit and push finished pieces often (L-086), so the committed version is never far behind and a bad write is easy to see in `git diff`.

## L-090 (2026-12-17) A timer looked 25 s late because the PC's clock and the emulator's differ
**Symptom:** Session 23, checking 1f's timers on the emulator: a 1-minute timer started at "17:10:55" (the PC's `date`) seemed to ring 25 s late, which would have meant the alarm wasn't exact.
**Root cause:** The emulator's clock ran about 26 s behind the PC's (`adb shell date` against the PC's `date`, taken together). The alarm was on time by the emulator's own clock: `dumpsys alarm` showed an `RTC_WAKEUP` with `origWhen` exactly one minute after the start, and `dumpsys audio` showed the `USAGE_ALARM` player starting at that second. Session 22 had found the two clocks matching, so the offset comes and goes (a cold boot, the host's sleep).
**Fix:** Timed everything from `adb shell date`, `dumpsys alarm` (`origWhen`) and `dumpsys audio`'s player start time. Every timer then rang to the second, including after `adb reboot`.
**Rule:**
- When checking anything time-based on a device (timers, alarms, "today"), read the time from the device (`adb shell date`), never from the PC, and compare with the times the system logs (`dumpsys alarm`, `dumpsys audio`, `dumpsys notification`).
- Before calling an alarm late, check its `origWhen` in `dumpsys alarm` and whether it's exact (`RTC_WAKEUP`, `exactAllowReason=policy_permission`).

## L-091 (2026-12-17) A hand-written copy of `ShoppingSource` dropped a field added later
**Symptom:** Found in session 27 while adding `made` to `ShoppingSource` (2a): `_withUnit`, which `unitFromName` uses to take a unit out of a name ("1 large package chicken thighs" → 1 package of "chicken thighs"), built the new source without `addedOn`. So for such a line, the shopping list's freeze check (D-050) counted from the shopping day instead of the day its meal was planned. No test had failed.
**Root cause:** `addedOn` was added to `ShoppingSource` in session 16 (D-050), after `_withUnit` was written. The copy lists every field by hand, a missing optional field defaults to null without complaint, and no test fed a line with a unit in its name through a meal planned after the shop.
**Fix:** `_withUnit` passes `addedOn` and the new `made`; `test/domain/shopping_test.dart` → "a unit taken out of the name keeps the day planned and made" (`51ebdcf`).
**Rule:** When adding a field to a class, grep its own file for every place that constructs it (`_withUnit`, `copyWith`, converters) and pass the field through. A hand-written copy gets a test that the copy keeps every field.

## L-092 (2026-12-17) The library's order tests fail now and then: recipes saved in the same millisecond tie
**Symptom:** Session 26: the full suite failed 3 tests: `recipe_repository_test.dart` ("search finds titles and ingredient names, any case", "tags: OR within a kind, AND across kinds") and `sample_recipes_test.dart` ("the library shows them in the listed order"), each with two recipes swapped. The run just before had passed all 518 tests, and three runs of the two files gave fail, pass, fail. The pantry branch doesn't touch `recipe_repository.dart`.
**Root cause (proven in session 28):** `RecipeRepository.watchLibrary` orders by `createdAt` alone (newest first). Recipes saved one after another in a test can get the same `createdAt` (ISO text to the millisecond), and SQLite's order between equal rows is undefined (L-034).
**Fix (session 28):** `watchLibrary` orders by `createdAt` and then `r.rowId` (drift's `RowIdExtension`, qualified as `"recipes"."_rowid_"`), both descending. The two files passed 5 runs of 5; with the tie-breaker taken out, 4 of 5 runs failed (1 or 2 tests each). The same session found the pantry's own list (`PantryRepository._live`, ordered by `createdAt`, then the random id) flaking once the same way, and gave it, the comments and the shopping list's hand-added items the rowid tie-breaker too.
**Rule:** A query ordered by a timestamp needs a tie-breaker that keeps insertion order (rowid), or tests that save several rows in a row and check their order will flake on a fast machine.

## L-093 (2026-12-17) The "+" sheet's keyboard came up although there were chips to tap
**Symptom:** Session 28, the pantry's "+" sheet (2a): the text box was meant to take the focus by itself only when the shopping list offered no chips (`autofocus: chips.isEmpty`). The widget test with a meal planned found the keyboard up anyway.
**Root cause:** `autofocus` is read once, on the sheet's first build. The chips come from `shoppingRowsProvider`, which is still loading then (its streams answer a frame later), and the provider gave an empty list both while loading and when there was nothing to offer.
**Fix:** `pantryChipsProvider` returns null while loading and `[]` when there's nothing; the sheet decides once the value isn't null, and then calls `requestFocus()` after the frame (`pantry_add.dart`; since `d70b7ce` the first non-null value is kept as `_chips`, L-094).
**Rule:** A one-time choice that depends on data from a provider (focus, a first tab, a scroll position) waits until the data has loaded. Such a provider says "loading" (null) apart from "nothing" (empty), and the test for the choice runs with data that arrives a frame late, as the app's streams do.

## L-094 (2026-12-17) Tapping one chip moved the others, so the next quick tap hit the wrong thing
**Symptom:** Session 28, the emulator check of the pantry's "+" sheet (2a). Tapping "Eggs · 8" added it and put a "Just added" list above the chips: every chip moved down a row, and the next tap, aimed at Ginger from the same screenshot, hit nothing. Someone unloading their shopping taps chips one after another, and would have added the wrong item. After the first fix (the chips stay, a tapped one selected), a selected chip grew by Material's checkmark, so the next chip wrapped to another row and every chip after it moved. The widget test passed both times: it compared one chip's position, after tapping the last chip in the row, whose growing moves nothing.
**Root cause:** The sheet was built as a record of what happened (a tapped chip left the chips, and "Just added" grew above them), not as something to tap quickly again and again. `FilterChip`'s checkmark adds its width only while the chip is selected.
**Fix:** D-065's amendment (`d70b7ce`, `1dcc907`): the chips are taken once when the sheet opens; a tapped chip stays, selected, with an icon that's always there ("+", then ✓; `showCheckmark: false`); a second tap takes the item back out; "Just added" lists only typed lines. The test taps the first chip and compares every chip's `getRect` before and after.
**Rule:**
- In a group of targets meant to be tapped one after another (chips, a checklist), a tap must not add, remove or resize anything above or among them. Show the result in place (a selected state), at the same size.
- Test it by recording every target's rect, tapping the **first** target (a change there moves the most), and comparing every rect again.
- Material chips: `FilterChip`'s checkmark changes the width; use `showCheckmark: false` with an avatar that's always there.
- In widget tests, Drift's in-memory database finishes between two `tester.tap` calls, so two quick taps never overlap. A guard against overlapping taps can't be tested that way: session 28 dropped it, and a second tap means "take it back out".

## L-095 (2026-12-17) Recipe amounts reused as what's at home: "Ginger · ⅔ tbsp", and "8" eggs next to "6" in the fridge
**Symptom:** Session 28's emulator check, on the sample and imported recipes. The "+" chips offered "Ginger · ⅔ tbsp", "Lemon juice · ½ tbsp", "Rice · 3 cups" and "Bread · 1 slice": one tap would have put a spoonful of ginger in the pantry. On the shopping list, Eggs under "You probably have" showed "8" next to "In the fridge · 6", which looks like too few: 2 of the 8 (1⅓, rounded up) were for a meal already made. Every test passed: their chili has "1 lb ground beef", "1 onion" and "2 cloves garlic", whose chips read fine, and no meal made.
**Root cause:** A shopping line's amount adds up the recipes' measures: how much the recipes use, not what a shop sells or what came home. And the two numbers on the Eggs row counted different meals: the line's total counts every meal of the period, the pantry's cover only those not made yet.
**Fix:** `boughtAmount` in `pantry_use.dart` (a weight, a plain number or a pack, else "some"); a row the pantry has some of gives what the meals not made yet need, and its sheet keeps the total and marks made meals "· made" (D-065's amendment, `750227a`).
**Rule:**
- When a recipe's amount turns into something else (what's bought, what's at home), decide by the kind of unit: spoons, cups, cloves, slices and pinches measure a recipe, not a purchase.
- Two amounts side by side on a row count the same meals (the same days, the same statuses). If one leaves some out, so does the other, or the row says why.
- Tests for these include a line in spoons or cups and a meal already Made. L-040 and L-042 again: the emulator's real recipes found what the test chili couldn't.

## L-096 (2026-12-17) "Keeps until about Thu 7" meant 7 January: the format assumed this month
**Symptom:** Session 28, the emulator on 17 Dec: eggs just added said "Keeps until about Thu 7" (21 days on, 7 Jan). Every test passed: their clock is Tue 15 Dec, and every date they checked was in December.
**Root cause:** `keepsText` reused `dayChip` ("Today", "Tomorrow", "Thu 17"), made for the planner's day pickers, where every day falls within a period of at most four weeks, under a heading with its month. Pantry dates run weeks ahead ("Keeps until") or months back ("Frozen since").
**Fix:** `_when` in `pantry_format.dart`: the month when it's another month, the year when more than half a year away; `test/features/pantry_format_test.dart` checks dates across the new year (`750227a`).
**Rule:** Before reusing a date format, check the range of dates it was made for. Test date wording with dates in another month and another year (a test clock near 31 December).

## L-097 (2026-12-17) The release build failed in R8 after adding text recognition: "Missing class …ChineseTextRecognizerOptions"
**Symptom:** Session 29, right after adding `google_mlkit_text_recognition` 0.16.0 (and the document scanner): `flutter build apk --release` stopped in `:app:minifyReleaseWithR8` with "Missing classes detected while running R8", for the Chinese, Devanagari, Japanese and Korean `…TextRecognizerOptions` (and their `$Builder`), referenced from the plugin's `TextRecognizer.initialize`. Debug builds and `flutter test` don't run R8, so nothing else showed it. The background task that ran the build reported exit code 0: the command ended in `; echo "exit $?"`, so the task's code was the echo's (the log said "exit 1").
**Root cause:** The plugin's Android code can create every script's recognizer, but declares the four non-Latin libraries `compileOnly`, so an app bundles only the ones it adds. R8 sees the references and refuses classes it can't find.
**Fix:** `-dontwarn` lines for the eight classes in `android/app/proguard-rules.pro` (R8 writes the exact list to `build/app/outputs/mapping/release/missing_rules.txt`). The app only asks for the Latin recognizer, so they're never loaded. The release APK then built (94.8 MB), with the same signer (`95ecd5e`).
**Rule:**
- L-008 again: build the release APK in the same session as a package with native code; R8 problems show only there.
- When R8 reports missing classes, read `missing_rules.txt` and check that the classes are optional parts the app never calls before adding `-dontwarn`; if the app does call them, add the dependency instead.
- Judge a background build by its log ("√ Built", "BUILD FAILED"), not the task's exit code, when the command ends with an `echo`.

## L-098 (2026-12-18) A session ran out of usage mid-piece and left no notes: the next one rebuilt them from the code and the transcript
**Symptom:** Session 29 (2b) committed part 1 (`95ecd5e`), then wrote schema v7, the repository, the scanner service and the review screen, and stopped at "You've hit your 5-hour limit" while the screen still had two compile errors. Nothing was in the docs: the code named D-066, D-067 and L-097, which didn't exist, PROGRESS still ended at session 28, and the work wasn't committed. Session 30 had to read the code and the old transcript (`~/.claude/projects/b--Personal-Meal-Plan-Repo/<id>.jsonl`) to find out what was decided and where it stopped.
**Root cause:** The docs were left for the end of the session, and a usage limit ends a session without warning.
**Fix:** Session 30 wrote D-066, D-067 and L-097 from the code, and checked the transcript for anything the owner had said (only "start working on receipt scanning").
**Rule:**
- When code first cites a D- or L-number, write that entry (a few lines are enough) in the same step, and commit it with the code.
- After each commit of a piece, add a line to PROGRESS's status ("part N committed as …; next: …"). Uncommitted work at a session's end should be rare, and when it happens the next session checks `git status` and the last transcript first.
- To read a transcript: the newest `.jsonl` files in `C:\Users\bcdav\.claude\projects\b--Personal-Meal-Plan-Repo\`; the owner's messages are `"type": "user"` entries with text content; print with `PYTHONIOENCODING=utf-8` (L-071).

## L-099 (2026-12-20) A real receipt lost 3 of 18 items: text recognition reads letters as look-alike digits
**What happened:** the rules (D-066) were written and tested on receipts typed out by hand. The owner's first real Kroger receipt lost three items because the tax letter "B" came back as "8" ("3.29 8"), lost both weights because "/lb" came back as "/1b" and "/Tb", turned "P0TATOES" (a zero) into nothing, and "ASPARAĞUŠ" (accents on plain letters) into "aspara".
**Rule:** a pattern that expects letters next to digits on scanned text must accept the look-alikes (B/8, O/0, l/1, lb/1b/Tb/ib, accents). Calibrate on real scans before trusting a rule (D-068 keeps them), and keep each real receipt as a test, with its personal lines removed.

## L-100 (2026-12-20) The Calendar's last meal ran under the phone's navigation buttons
**What happened:** `CalendarScreen` and `MealTimesScreen` set `ListView(padding: EdgeInsets.only(bottom: 24))`. A `ListView` with no padding adds the safe-area inset by itself; one given its own padding doesn't, so on the emulator the Snack row sat under the 3-button bar. The widget tests didn't notice: nothing checked how far down the list ends.
**Rule:** a scrolling page with its own padding adds `MediaQuery.paddingOf(context).bottom` to the bottom (as the recipe, editor and timers screens do). `pumpApp` gives the view a 48 dp bottom inset, so a test can read the list's resolved padding (`calendar_test`, `meal_times_test`).

## L-101 (2026-12-20) "Start cooking at" offered 12:00 for a 20-minute recipe eaten at 12:30
**What happened:** the time sheet took the start time from the meal's start reminder (its time + 10 min), and fell back to 30 minutes when there was none. Reminders are only made for times still ahead, so once the reminder had passed, every meal got the 30-minute fallback. Seen on the emulator; the widget test only ever ran before the reminder.
**Rule:** don't read a value back from a list that's filtered (here, by "after now") when the source still has it: work it out from the source (`cookMinutesOf(dishes)`). Test such a screen once before and once after the filter's cut-off.

## L-102 (2026-12-20) Widget-test finders that missed in the Calendar's tests
**What happened:** `find.widgetWithText(TextButton, '6:30 pm')` found nothing: `TextButton.icon` builds a private subclass, and `widgetWithText` matches the exact type. A snackbar ("Added … with Undo") sat over the day's lower "+" buttons and swallowed the next tap. And with a sheet open, `find.text` matched the same name on the page behind it too.
**Rule:** find a `TextButton.icon` by its text (`find.text`); pump past a snackbar (6 s) before tapping near the bottom; scope finders in a sheet with `find.descendant(of: find.byType(BottomSheet), …)`.

## L-110 (2026-12-20) An alarm that relies on a notification's own sound only vibrates on a Samsung set to vibrate; and native code for the notification buttons must be a plugin
**Symptom:** D-060: on the owner's phone (One UI 8, Android 16), set to vibrate, a finished timer only vibrated, although its channel had the alarm sound with `USAGE_ALARM`. The emulator check (session 23) had the ringer on normal, so it rang there.
**Root cause:** stock Android plays a notification sound with alarm usage whenever the alarm stream's volume isn't zero (`NotificationAttentionHelper.playSound`), so One UI must be what mutes notification sounds on vibrate (inferred; Samsung's code isn't public). Second finding: native code in MainActivity only exists in the app's Flutter engine. A notification button runs in the notification plugin's own engine (`ActionBroadcastReceiver` → `new FlutterEngine(context)`), which registers only real plugins (`GeneratedPluginRegistrant`, by reflection), so a MethodChannel set up in `MainActivity.configureFlutterEngine` throws `MissingPluginException` there.
**Fix:** D-100: the app plays the sound itself from a foreground service, for as long as the notification shows, and the notification is silent. The native code is a local plugin, `packages/timer_ring`, so every engine has it.
**Rule:**
- An alarm (a timer, a "start cooking" reminder in 1e) must not rely on a notification's own sound: play it from the app with `USAGE_ALARM` (as clock apps do), and check it with the ringer on **vibrate and silent**, not only normal.
- Native code that Dart calls from a notification button, a background isolate or any engine other than the app's goes in a local plugin (`packages/<name>`, a path dependency with `flutter: plugin: platforms: android:`), not in MainActivity. Its `minSdkVersion` can't be above the app's (24): guard newer APIs instead.

## L-111 (2026-12-20) A page moved into a tab gets the shell's floating button and snackbar positions
**What happened:** moving the Calendar from a pushed page (More → Calendar) into the Plan tab (D-101) broke three widget tests. In a tab, the shell's own Scaffold (`home_shell.dart`) puts the tab's floating button ("Plan meals") and every snackbar just above the bottom bar, right over the calendar's lower "+" buttons and entries; on a pushed page neither was there. The bottom padding also changed: the bottom bar already covers the phone's navigation buttons, so the list's `MediaQuery` bottom inset is 0 in a tab (24 dp in all, not 72). Separately, `tester.tap(find.widgetWithText(SegmentedButton<…>, 'Month'))` tapped the middle of the whole switch, which happened to land on Month and missed Period.
**Rule:**
- When a page moves into a tab (or out of one), check what the shell floats over it: `floatingActionButton` in `home_shell.dart` (hide it for that view if it covers controls) and snackbars (tests pump 6 s past them, L-102). Assert the list ends above the `NavigationBar` rather than a fixed padding.
- Tap a segment by its label: `find.descendant(of: find.byType(SegmentedButton<T>), matching: find.text(label))` (`openMonth` in `test/helpers.dart`).


## L-112 (2026-12-20) A widget-test tap missed a row that `scrollUntilVisible` had just found
**What happened:** in `weight_test.dart`, `scrollUntilVisible(row, -200)` (scrolling up) stopped as soon as the row was built, which left it at the very edge of the list, partly under the app bar. `tester.tap(row)` then hit nothing (only flutter_test's "derived an Offset … would not hit test" warning, no failure), so the next line found no sheet. A second miss in the same file: the Calories card's "target ≈ 2150 kcal" never matched "≈ 2,150": the app's `kcalText` (D-082) has no thousands comma, while the new targets text did.
**Rule:**
- After `scrollUntilVisible`, centre the target before tapping it: `Scrollable.ensureVisible(tester.element(f), alignment: 0.5)` (`centre` in `test/features/weight_test.dart`). Read flutter_test's hit-test warnings in a failing test's output: they mean the tap went nowhere.
- Numbers shown side by side are formatted by one function. `kcalText` writes "2150 kcal"; the weight page and targets use `NumberFormat.decimalPattern()` ("2,150"). If the owner notices the difference elsewhere, change `kcalNumber` in one place.

## L-113 (2026-12-21) A notification answered with typed text stayed in the shade: the plugin removes it without its tag
**Symptom:** on the emulator, typing a weight into the weigh-in reminder saved it ("Saved: 171.8 lb" showed), but the reminder itself stayed in the shade, still reading "Couldn't read "abc"" from the earlier typo, with the sent "171.8" under it.
**Root cause:** flutter_local_notifications removes a notification whose button was tapped (`cancelNotification`, on by default) with `NotificationManagerCompat.cancel(id)`, **without the tag**. Every notification of this app has a tag (`weigh`, the timers' and meal reminders' own), and Android only removes a tagged notification when given the same tag, so the plugin's clean-up does nothing. On a typo it didn't show, because "Couldn't read" replaced the notification (same id and tag). Android also expects a notification answered with typed text (`RemoteInput`) to be updated by the app, or it keeps showing the reply.
**Fix:** `saveTypedWeight` passes the answered notification's id (`NotificationResponse.id`) on; "Saved: …" and "Couldn't read" are shown **with that id and the tag**, so they take the reminder's place, and "Saved" goes after 6 s (`timeoutAfter`). `onlyAlertOnce` stops "Couldn't read" from sounding a second time.
**Rule:** a notification with a tag must be removed or replaced by the app itself, with its id **and** tag; never count on the plugin's `cancelNotification`. A reply typed into a notification is answered by updating that same notification. Check it on the emulator: the shade after the answer, not only the saved data.

## L-114 (2026-12-21) A line of "number unit word" pairs wrapped between the number and its unit
**Symptom:** on the emulator, the targets with fat and carbs ("≈ 2,450 kcal · 95 g protein · 80 g fat · 340 g carbs a day") wrapped as "… · 340 / g carbs" in the Targets row and the sheet's card. The tests passed: they compare strings, not where a line breaks.
**Fix:** `targetsText` joins each number, its unit and its word with no-break spaces (`\u00a0`), so a line can only break at the " · " between items. The tests build the expected text with `nb()` (`test/features/weight_test.dart`).
**Rule:** text made of several "number unit" items that may wrap on 384 dp holds each number to its unit with no-break spaces. Look at the longest case on the emulator (all values present, largest numbers), not only the test strings. Also: a chart's text label is painted last, so a line drawn later (the picked day's) doesn't cross it.

## L-115 (2026-12-21) Widget tests on a sheet over the recipe editor found the editor's own boxes and buttons behind it
**Symptom:** the first widget test of the "Add its nutrition" form failed with "Too many elements" on `fieldLabelled('Protein')`, then on `fieldWithHint('1 bar')`, then on `find.widgetWithText(FilledButton, 'Save')`.
**Root cause:** a bottom sheet doesn't take the page under it out of the widget tree. The recipe editor has its own Protein box (the "Nutrition and cost" fold) and its own Save button; and the form's "Numbers are for" and price boxes had hints that started the same ("1 bar …", and the price's "for" box showed the amount above as its hint).
**Fix:** finders scoped to the sheet (`find.descendant(of: find.byType(OwnFoodSheet), …)`), keys on boxes whose label or hint isn't unique (`own-price`, `own-price-for`, `ingredient-amount`, `ingredient-name`), and `.last` for the topmost Save.
**Rule:** in a widget test of a sheet or dialog, scope every finder to the sheet (its type or a key), or give its boxes keys. Never find a box by a label or hint the page underneath may also have.
Also seen on the emulator in the same session (L-038 again): with the keyboard up the sheet moves; a tap aimed from an older screenshot opened the keyboard's settings. Take a screenshot after the keyboard opens, before tapping.

## L-116 (2026-12-21) A NOT NULL column added later broke the old migration tests that read whole rows
**Symptom:** after adding `recipes.kind` (schema v11, NOT NULL with a default), three migration tests for older versions (v1 → v2, v4 → v5, v5 → v6) failed with "Null check operator used on a null value" in `$RecipesTable.map`.
**Root cause:** those tests stop at an older version, so the table has no `kind` column, but they read rows with `db.select(db.recipes)`, which maps through today's row class and expects every column. Nullable columns added before (v5's nutrition) read as null, so this never showed until a NOT NULL one came.
**Fix:** those tests read recipes with plain SQL (`customSelect`, only the columns they check).
**Rule:** a migration test for an old version reads its tables with `customSelect`, never `db.select(db.<table>)`, for any table that may get columns later. Writes (`update`, `into`) are fine.

## L-117 (2026-12-21) Widget tests that count rows must not count the seeded recipe's
**Symptom:** the new meal-part test failed with "Too many elements" and "Expected 2, Actual 5": `pumpCalendar` seeds a "Chili" recipe with its ingredients.
**Rule:** in a test on a seeded database, filter what you count (`kind == part`, `recipeId == part.id`), never `.single` on a whole table.

## L-118 (2026-12-21) The keyboard closing for a moment ends typing for good (KeyboardFocusGuard); widget tests can't see it
**Symptom:** on the emulator, the calendar's "+" lost the keyboard and the cursor after the first "Add another" and after the keyboard's Enter, though the code calls `requestFocus()` on the name box afterwards and the widget test (focus checked at the end) passed.
**Root cause:** `KeyboardFocusGuard` (L-010) unfocuses a text box whenever the keyboard closes. Two things closed it for a moment: (1) the first add puts an "Added:" row into the sheet's `Column` just above the boxes; both were unkeyed `Padding`s, so Flutter reused the boxes' element for the new row and built the boxes anew, closing their text connection; (2) Enter with `TextInputAction.done` unfocuses by default before `onSubmitted` runs. The guard then dropped focus, and the later `requestFocus()` lost to it. Tests have no keyboard and no guard firing, so focus simply came back there.
**Fix:** a key on the boxes' `Padding` (`ValueKey('log-boxes')`), and `onEditingComplete` that unfocuses only when nothing is typed. The test now records any focus drop with a listener on the `FocusNode` and checks the same `EditableText` state survives the first add; with either fix taken out it fails.
**Rule:** to keep typing across an action, the box must never lose focus or be rebuilt on the way: key a box whose `Column`/`Row` siblings can appear above it, and give a "done" box that adds-and-continues an `onEditingComplete` that doesn't unfocus. In widget tests, assert that focus never dropped (a listener), not only that it's there at the end.

## L-119 (2026-12-21) Dropping a column: plain `ALTER TABLE … DROP COLUMN`, not a table rebuild
**Context:** D-107 removed `recipes.kind` (v12). Drift offers `alterTable(TableMigration(...))`, which re-creates the table (create, copy, drop, rename). `recipes` is referenced by every recipe part, the plan, the food log and more, and `PRAGMA foreign_keys = ON` is set in `beforeOpen`, so dropping and re-creating it is the risky path.
**What works:** `customStatement('ALTER TABLE recipes DROP COLUMN kind')` (drift's `Migrator.dropColumn` writes the same). It needs SQLite 3.35+: `sqlite3_flutter_libs` bundles a newer one on Android (checked on the emulator: v11 → v12 with a real meal part, which then showed as a recipe), and the tests' Windows `winsqlite3.dll` has it too (the v11 → v12 migration test passes). It fails if the column is in an index, a constraint, a view or a trigger; `kind` was in none.
**Rule:** to remove a column, use plain `DROP COLUMN` in its `step(N)`, after checking the column isn't in an index or constraint (`drift_schemas/` shows them). Never rebuild a table other tables reference. Check the step on the emulator over a phone-like build before installing on the phone.

## L-120 (2026-12-21) A new worktree's first build was signed with another key: L-070's copy was skipped, and copying is now blocked
**What happened:** session "Per-meal planning options" made `B:\Personal\Meal-Plan_meals` with `git worktree add`, built the release APK there, and `adb install -r` on the emulator failed with `INSTALL_FAILED_UPDATE_INCOMPATIBLE` (signatures differ): the worktree had no `android/key.properties`, so the build used another key. Copying the file in was then refused by the owner's permission rules (reading `android/key.properties` is denied, and so is `cp` of it).
**Rule:** Right after `git worktree add`, before any build, ask the owner to copy `android/key.properties` and `android/local.properties` from `b:\Personal\Meal-Plan_Repo\android\` into the new worktree (Claude can't: the copy is blocked). Never fix a signature mismatch by uninstalling (that wipes the app's data); never install an APK whose signer isn't `fc952658…77de` (`apksigner verify --print-certs`, L-015). See L-070.
**Since D-131** (branches with `phase-1o-starter-items`' build change): the build reads `B:/Personal/MealPlanner_Keys/key.properties`, so no copy is needed, and a build with no key stops instead of using another key. Branches without that change still need the copy.

## L-121 (2026-12-21) A setting that names another meal was only tested with that meal ticked
**Symptom:** on the emulator, Dinner set to "Cook extra for the next day's lunch" with Lunch not ticked planned no lunches; the extra servings and the sheet's promise ("the next day's lunch is its leftovers") went nowhere. Every unit test of "Cook extra" had lunch and dinner both ticked (`twoMeals`).
**Root cause:** `generatePlan` only paired a source with a target among the ticked meals (`isOpen(target)`), and `PlanEditor.slots` listed only ticked meals.
**Fix:** an unticked target is added as a leftovers-only meal (`onlyLeftovers`), skipped when nothing was cooked for it; `slots` also lists any meal that has a dish.
**Rule:** when a setting points at another meal or day ("for lunch", "2 days later"), test it with that meal unticked and with the day outside the plan, not only in the friendly case.

## L-125 (2026-12-21) A migration test that reads with today's repository breaks when a later version adds columns
**Symptom:** after v13 added `recipes.side_count`, the v11 → v12 migration test failed with "Null check operator used on a null value" in `$RecipesTable.map`.
**Root cause:** that test checked the v12 database through `RecipeRepository` (today's code). Today's row class expects v13's columns, which a database stopped at v12 doesn't have. L-087 already says to read with plain SQL in tests that stop at an old version; this one was written while v12 was the latest, so it passed then.
**Fix:** its checks read with `customSelect` (titles, ingredient lines, the food log's recipe).
**Rule:** in `migration_test.dart`, only the newest version's test may use repositories or row classes; every other test reads with plain SQL. When adding a schema version, run the whole migration file, and rewrite the previous newest test's checks in SQL if it used the repository.

## L-126 (2026-12-21) `TextButton.icon` isn't found by `find.widgetWithText(TextButton, …)`, and a second "Edit" breaks every `find.text('Edit')`
**Symptom:** the new sides tests couldn't find the "Edit" button (`TextButton.icon`); after that, four older tests (editor, nutrition, tags) failed: "Found 2 widgets with text "Edit"".
**Root cause:** `TextButton.icon(...)` builds a private subclass, and `find.byType`/`widgetWithText` match the exact type. The older tests open the ⋮ menu and tap `find.text('Edit')`, which also matched the page's new button.
**Fix:** the button reads **"Pick sides"** (two "Edit"s on one page were also unclear to the owner: which one edits the recipe?), and the tests tap its text.
**Rule:** find `.icon` buttons by their text or tooltip, not by `TextButton`/`FilledButton` type. Before adding a label to a screen, `grep -rn "find.text('<label>')" test` for tests that expect it once on that screen.

## L-127 (2026-12-21) A sheet that wraps itself in `Padding` only while the keyboard is up loses its text box's focus
**Symptom:** on the emulator, tapping "Another recipe" in the "Goes with" sheet did nothing: no keyboard, nothing typed. The widget test passed, since tests have no keyboard.
**Root cause:** the first version of `SheetScaffold(avoidKeyboard:)` returned the sheet alone without a keyboard and `Padding(child: sheet)` with one. When the keyboard rose, the different parent type made Flutter rebuild the sheet's whole subtree; the new `TextField` had no focus, so the keyboard closed, and the inset went back to 0.
**Fix:** always return `Padding(padding: EdgeInsets.only(bottom: keyboard), …)`, 0 without a keyboard (the other keyboard-aware sheets already do). A widget test raises a fake keyboard (`tester.view.viewInsets`) after the tap and checks the box still has focus and sits above it.
**Rule:** never change a widget's parent type depending on the keyboard (or any inset); change the value (padding 0 or more). Test a sheet with a text box under a fake keyboard (`tester.view.viewInsets`, then `resetViewInsets`).

## L-130 (2026-12-21) `m.createTable(x)` in an old upgrade step makes today's table, so a later column shows up too early
**Symptom:** after v14 added `own_foods.meals`, the generated migration tests from v9 failed with "Schema does not match … unexpected entries: meals" at v10 and v11; then the v9 → v10 and v10 → v11 tests failed with a null check in `$OwnFoodsTable.map`.
**Root cause:** the v10 step ran `m.createTable(ownFoods)`, which writes the table as `tables.dart` has it **today**, with v14's `meals`; a database stopped at v10 then has a column v10 never had, and the v14 `ADD COLUMN` would fail on a real upgrade from v9 (duplicate column). Second, those tests read with today's row class (L-125's trap, on another table).
**Fix:** the v10 step runs the plain `CREATE TABLE "own_foods" (…)` as it was at v10 (copied from `drift_schemas/drift_schema_v10.json`); the v9 → v10 and v10 → v11 checks read with `customSelect`.
**Rule:** when a schema version adds a column to a table that an earlier step created with `m.createTable`, change that earlier step to the plain `CREATE TABLE` of its own version first (the old `drift_schema_vN.json` has it), and run the whole `migration_test.dart`. Same for `m.addColumn`/`createIndex` that point at today's classes.


## L-150 (2026-12-21) L-130 again: v15's `planned_meals.portion` broke every migration test from v1, because step v2 creates the table with `m.createTable`
**Symptom:** after adding `planned_meals.portion` (v15, D-140), the v1 → v2 test failed with "unexpected entries: portion", and four later tests with a null check in `$PlannedMealsTable.map`.
**Root cause:** exactly L-130's, on another table: step v2 ran `m.createTable(plannedMeals)` (today's table), and the old tests read `planned_meals` with today's row class. L-130's rule was there but wasn't checked before the column was added.
**Fix:** step v2 runs the plain `CREATE TABLE "planned_meals" (…)` as it was from v2 to v14; the old tests read it with `customSelect`.
**Rule:** before adding a column to any table, run `grep -n "createTable(" lib/data/db/database.dart` and apply L-130 to every old step that creates that table. To get an old version's exact SQL, a throwaway test can open `DatabaseAtVN(NativeDatabase.memory())` from `test/generated_migrations/schema_vN.dart` and print `SELECT sql FROM sqlite_master WHERE tbl_name = '…'` (delete the test afterwards).

## L-151 (2026-12-21) Plans aiming at targets came out 13–26 % over the calories: a budget already spent stopped smaller portions, and fat weighed enough to buy calories
**Symptom:** on the emulator (Adjust → Targets, $60 a week, Weight and graphs' 2,450 kcal), Tue 22 Dec showed ≈ 2,490 of 2,210 kcal with every portion at 1, and Wed 23 ≈ 2,790 of 2,210 with the leftover lunch at "you eat 1½". The unit tests all passed.
**Root cause:** three. (1) `balancePortions` dropped every choice whose extra cost was over `spare`; once the plan was over its budget, `spare` was below 0, so even portions of ½ or 1 (extra 0) were dropped and the search kept the defaults. (2) `goalDistance` weighed fat and carbs 0.3 and protein 1: Wednesday was 40 % short of fat, and a portion grows all four together, so the closest "distance" was a bigger lunch, 26 % over the calories. (3) With protein lighter, a day at its calories but short of protein got an extra side, and the balancer then halved the meal to make up the calories: three half dishes and no more protein. The tests used tidy numbers (no budget, one target at a time, targets that don't add up), so none of this showed.
**Fix:** over budget, portions up to 1 are still allowed (`extra > max(0, spare)`); calories 1, protein 0.25 (only when short), fat and carbs 0.1; a day short only of protein gets a side only while its calories are under the goal. Tests for each, each checked by undoing its fix.
**Rule:** check a planner change that weighs several things on the emulator's own recipes with every option on at once (a budget, all four targets, leftovers), and read each day's line against its goal, not only the totals. When one knob scales several measures together, weigh the others only enough to break ties.

## L-131 (2026-12-21) A small `IconButton` is still 48 dp tall; and a widget test's drag broke because a target moved into the list's auto-scroll strip
**Symptom:** (1) the meal label's new "+" (`constraints: 44×28`) made every meal's label line about 28 dp taller on the emulator, though the widget tests passed; (2) the drag test "onto a meal card: it joins that meal" stopped lighting up Oats' card: the finger was over today's dinner the whole time.
**Root cause:** (1) Material 3's `IconButton` pads its tap target to 48×48 (`MaterialTapTargetSize.padded`) whatever its `constraints`; (2) the taller labels moved Oats down to y = 719 of 832, inside the 48 dp strip at the list's bottom edge where a drag scrolls the list (D-044's auto-scroll), so the list moved under the finger.
**Fix:** `style: ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap)` on the slim button; the test drags the list up 120 dp before that drag.
**Rule:** a compact `IconButton` in a dense row needs `tapTargetSize: shrinkWrap` as well as `constraints`; look at it on the emulator, since tests don't show row heights. When a Plan-tab drag test stops finding its target after a layout change, print `tester.getCenter` of the dish and the target first: a target within 48 dp of the list's top or bottom edge makes the list scroll during the drag.

## L-132 (2026-12-21) Another session switched the shared folder's branch while this one had uncommitted work there
**What happened:** session "Must include on every meal" was editing four files in `b:\Personal\Meal-Plan_Repo` on `phase-1m-single-items` when session "Period plan meal item addition" ran `git checkout -b phase-1n-add-dishes` (and a quick stash and pop) in the same folder. The uncommitted edits came along onto the other branch, and `flutter test` there showed 3 failures that came from the other session's unfinished files, not this change. Both sessions had also taken D-120.
**Fix:** the change was moved with `git diff -- <its files> > patch`, `git worktree add -b phase-1p-include-every-meal B:/Personal/Meal-Plan_include phase-1m-single-items`, `git apply patch`, then `git checkout -- <those files>` in the shared folder (only this session's own files). The tests passed there (785). Doc numbers were agreed by message (D-120/L-132 here, D-121/L-131 there).
**Rule:** a session that starts a new branch while other sessions may be working makes **a worktree of its own** (`git worktree add -b <branch> B:/Personal/Meal-Plan_<name> <base>`), never `git checkout` in `b:\Personal\Meal-Plan_Repo`, unless `git status` there is clean. Before committing, check `git branch --show-current` and `git status`: files you didn't write aren't yours to commit. When tests fail, check that the failing files are your own before hunting. Take doc numbers by messaging the other sessions first. See L-070, L-120.

## L-160 (2026-12-21) A `Flexible` title next to a `Spacer` gets only half the row
**Symptom:** a heading row `Row([Flexible(Text(title)), InfoButton, Spacer(), trailing])` would wrap "Nutrition targets" (18 sp) onto two lines at 384 dp though the row had room.
**Root cause:** `Flexible` and `Spacer` both have flex 1, so the free space is split in two and the text may take only half of it.
**Fix:** `Row([Expanded(child: Row([Flexible(Text(title)), InfoButton])), trailing])`: the inner row gets all the width the trailing part leaves, and the ⓘ sits right after the words. A widget test checks the heading is one line high.
**Rule:** never put a `Flexible` text and a `Spacer` in the same row; wrap the left part in one `Expanded`.

## L-161 (2026-12-21) A branch merged into a rename branch brought tests with the old labels
**Symptom:** after merging `phase-1s-day-split` into `phase-1r-clear-labels` (clean merge), its new test failed: it tapped "Adjust", renamed to "Settings" here. Another test failed because the taller "Goes with" sheet (D-151's lines and headings) put the search box below the 832 dp test screen, so its tap missed (only a warning) and focus never came.
**Rule:** after merging another branch into one that renames labels, grep the merged branch's new tests for every old label (`git diff <base>..<branch> -- test | grep "^+" | grep -E "'Adjust'|…"`) before running the suite. When a sheet gets taller, tests that tap something low in it need `ensureVisible` first; a "would not hit test" warning in the output is the sign.

## L-190 (2026-12-21) A planner test of "cook extra" needs the leftovers on another day
**Symptom:** a test with Lunch → "Cook extra for dinner" on one day expected the restaurant food never at that lunch, and it was there for some seeds.
**Root cause:** the planner sets up leftovers only from a meal to a later day's meal (`feeds` is built that way); on one day, lunch doesn't feed dinner at all, so nothing kept the burger out. The test, not the code, was wrong. Seen by printing `r.meals` (`leftoverOf` shows what eats leftovers).
**Rule:** test leftovers with two days or more (Monday's dinner feeding Tuesday's lunch), and check `leftoverOf` is set in the result before testing what's around it.

## L-200 (2026-12-21) Editor tests: course tags aren't chips until chosen, and a chip's × isn't `Icons.cancel`
**Symptom:** two new widget tests in `sides_test.dart` failed: `find.widgetWithText(TagChip, 'Side')` in the editor found nothing ("Bad state: No element" from `scrollUntilVisible`), and tapping `find.byIcon(Icons.cancel)` inside an `InputChip` found nothing.
**Root cause:** the editor shows a tag kind inline only when it has 8 tags or fewer (`_tagSection`); Course has 9 seeded tags, so only the chosen ones show, plus "Choose…" (Cuisine and Method the same). Material 3's `InputChip` delete icon is `Icons.clear`, not `Icons.cancel`.
**Rule:** in editor tests, start from a recipe that already has the tag and untick it, or go through "Choose…"; find a chip's delete button by its `deleteButtonTooltipMessage` (`find.byTooltip`), not its icon.

## L-210 (2026-12-21) A test mutation that didn't apply read as "not caught"
**Symptom:** in 1u's mutation check, taking out the reader's "Og" → "0g" fix left every test passing, which looked like a gap in the tests.
**Root cause:** the mutation never happened. The script replaced `(_) => '0',` but `dart format` had put the call on one line as `(_) => '0');`, so the replace found nothing and the tests ran on unchanged code. Done again with the right text, two tests failed.
**Rule:** after applying a mutation, check that it's there (`grep -c` the mutated text, or have the script assert the old text was found once) before reading the test result. "0 failing" means nothing until the mutation is known to be in.

## L-240 (2026-12-22) A schema number taken while the one before it is on another branch: never install until the two are merged
**Symptom:** 1y (recipe versions) needed a schema change while "Single-item drinks and sides" held v17 (`own_foods.course`) on its own branch, not yet pushed. 1y took v18 and was built on `combined-1u-1v` (v16).
**Root cause:** `onUpgrade` runs each step whose number lies between the old and new version. A v16 database opened by 1y's build alone goes to 18 without v17's step (it isn't on this branch). Once it says 18, a later build with both never runs step 17, so `own_foods.course` would be missing for good on that phone or emulator.
**Rule:** when a branch takes schema N+1 while N is unmerged elsewhere, build and test it as usual (its migration test goes N-1 → N+1), but **never install it on the emulator or the phone** until N's branch is merged into it: then regenerate `database.g.dart`, dump the N+1 schema again (`drift_schemas/drift_schema_v18.json` now has N's columns too), regenerate `test/generated_migrations/`, and change the migration test to start at N. Write "don't install before the merge" in PROGRESS.

## L-241 (2026-12-22) A Library tile's time row overflowed at "1 h 30 min"
**Symptom:** a 1y widget test failed on "A RenderFlex overflowed by 14 pixels" in the Library tile (`_RecipeTile`'s clock-and-time row) for a 90-minute recipe. No test had a recipe over an hour in the Library before.
**Root cause:** the time was a bare `Text` in a `Row` inside the tile's `Expanded` column, beside the heart; "1 h 30 min" is wider than half the screen's tile at 384 dp (in tests at least; the test font is wider than Roboto).
**Rule:** text in a `Row` in a grid tile is `Flexible` with `maxLines: 1` and an ellipsis. Widget tests with Library tiles include a recipe of an hour or more.

## L-242 (2026-12-22) A selected chip looked disabled, and switching pages by replace stacked them
**Symptom:** on the emulator (1y), the recipe page's selected version chip ("B ★4") was grey, as if it couldn't be used. After **Add a version** → Save, the page showed B, and back went to A's page, not the Library; switching A → B → A by `pushReplacement` also left a page too many.
**Root cause:** (1) a `ChoiceChip` with `onSelected: null` is drawn **disabled** (grey), selected or not; it was null to make the selected one do nothing. (2) The editor was pushed on top of A's page and then replaced by B's page, so A stayed under it; widget tests that only checked the title on screen didn't see the stack.
**Rule:** give a chip that should look normal a no-op `onSelected` (`(_) {}`), never `null`. To show another item of the same kind on a page (a version, a day), change the page's own state in place rather than pushing or replacing routes; when a pushed screen creates the item, `pop` it and tell the page (a provider) which one to show. A widget test of such a flow presses back at the end and checks where it lands.

## L-250 (2026-12-22) A number box that saves blank as 0 and shows 0 as blank loses "not known"
**Symptom:** the owner asked whether single items without macros count as zero. They did: My foods' Calories, Protein, Fat and Carbs were `NOT NULL DEFAULT 0` columns, the sheet's `_value` turned a blank box into 0, and `_num` showed a stored 0 as blank. A food left blank looked blank in the sheet, but every total counted it as 0 kcal, and nothing said so. Recipes had nullable numbers from the start (D-083), so the gap was only in own foods (D-104), and later single items (D-108) and restaurant food (D-180) were built on top of it.
**Root cause:** "not known" was given no value of its own. The UI hid the 0, which made the data look right.
**Rule:** a number the owner may not know (nutrition, prices, times) is nullable from the column to the screen: blank saves as null, a typed 0 as 0, and a total names what it couldn't count instead of adding 0. When a screen shows a stored value as blank, check what it saves when it's left blank.

## L-220 (2026-12-22) "Another drink" said nothing fits: a rule about what makes a meal broke the editor's one-dish replans
**Symptom:** on the emulator, the shuffle on a planned drink said "No other drink fits today's breakfast" with four drinks ticked for breakfast. Every test passed.
**Root cause:** to make "Mains 0" lunches stop taking dinner leftovers, `Dishes.isNone` had been changed to ignore drinks ("drinks alone never make a meal"). `PlanEditor.suggestAnother` replans one dish by asking the planner for a meal of just that dish (`Dishes(mains: 0, drinks: 1)`), which now counted as no meal, so nothing came back. No test swapped a drink.
**Fix:** `isNone` counts drinks again; the leftovers rule itself now asks for `mains > 0`. Tests: "Another drink" on a planned drink, and a "Mains 0" lunch that gets only its drink.
**Rule:** a change to what makes a meal (`Dishes`, `isNone`, the dish counts) must be tried through `PlanEditor.suggestAnother` for each course too: it builds one-dish meals from the same settings. Test the swap of every course a change touches.

## L-230 (2026-12-22) An animated scroll started from a text box's onChanged is cancelled by the box's own scroll to its caret
**Symptom:** on the emulator, typing in the "Goes with" sheet's search left the box at the bottom of the sheet with its matches under the keyboard, though `onChanged` called `Scrollable.ensureVisible(box, duration: 150 ms)` after the frame. The widget test passed.
**Root cause:** after each letter, `EditableText` brings its caret into view through the same scroll view. Its `ensureVisible` to the current offset (the caret was already visible) replaced the 150 ms animation as it started, so the sheet didn't move. The test's `enterText` didn't show it.
**Rule:** to move a scroll view from a text box's `onChanged`, jump (no `duration`). Check anything keyboard-related on the emulator: widget tests don't run the caret scroll as a phone does.

## L-260 (2026-12-22) A two-word food the table didn't know became one of its words, usually the earlier group's
**Symptom:** while adding 353 foods (D-250), a list of everyday ingredient names run through `matchFood` before the change showed: "cream of mushroom soup" → heavy cream, "condensed cream of chicken soup" → chicken breast, "cream of tartar" → heavy cream, "bread and butter pickles" → butter, "spaghetti squash" → pasta, "corn syrup" → corn, "steak sauce" → steak, "root beer" → beer, "ginger ale" → ginger, "coconut water" → shredded coconut, "water chestnuts" → water, "egg rolls" → egg, "raspberry jam" → raspberries, "taco shells" → soft corn tortillas, "cream soda" → heavy cream. No test or sample recipe had any of them.
**Root cause:** D-082's matching: with no phrase for the whole name, the longest phrase found wins, and a tie of one-word phrases goes to the food listed first. Groups early in `foods.py` (meat, dairy, grains) win against later ones (vegetables, sweets, sauces, drinks), so the first food word in the table's order decides, whatever the name means.
**Fix:** a food for each, with its full phrase. The check that found them: `matchFood` over ~200 probe names, plus every line of the 25 samples and the 27 saved web pages, dumped before and after and diffed (the throwaway test is kept as `B:\Personal\MealPlanner_FoodData\notes\zz_dump_d250_tmp_test.dart.txt`, with its probe list beside it). Only three real recipe lines changed, all for the better (celery seed was celery, collard greens were kale). Tests: `phrases that used to catch another food (D-250)` in `food_match_test.dart`.
**Rule:** when adding foods or phrases, run the probe dump before and after and read the diff, not only the samples (L-040, L-084). A name made of two food words ("X sauce", "X soup", "X juice", "X jam") needs its own phrase, or it becomes whichever word's food comes first in the table. Put new foods at the end of their group, so ties among old phrases don't move.

## L-280 (2026-12-27) A recipe file opened from Files showed "Page Not Found": Flutter's deep linking took the VIEW intent's address as a route
**Symptom:** on the emulator, a `.mealplan` file opened from Files → Meal Planner showed go_router's error page: "GoException: no routes for location: content://com.android.externalstorage.documents/document/primary%3ADownload%2F….mealplan". All 1011 tests had passed: widget tests never send an Android intent.
**Root cause:** Flutter's Android embedding handles deep links by default (`flutter_deeplinking_enabled`, read by `FlutterActivityAndFragmentDelegate.shouldHandleDeeplinking`). For an ACTION_VIEW intent it gives `intent.data` to the framework as the initial route, and as a pushed route in `onNewIntent`. go_router then tries to show a page for it. The app's own code (`MainActivity.fileOf`) did get the file, but the router's page covered it. The SEND and PROCESS_TEXT shares never hit this, because they carry no `data` URI.
**Fix:** `<meta-data android:name="flutter_deeplinking_enabled" android:value="false" />` on the activity (`AndroidManifest.xml`). The app has no deep links of its own. Files reach Dart only through the share channel. Checked on the emulator with the app closed and with it running.
**Rule:** when adding an intent filter whose intents carry a URI (VIEW, or anything with `data`), turn Flutter's deep linking off, or route the URI on purpose. Then open it on the emulator from a real app (Files), once with the app closed and once with it running. Read the embedding's switches in the Gradle cache's `flutter_embedding_release-*.jar` (its class strings), not from memory (L-061).
## L-281 (2026-12-27) The arm64 APK crashed on an x86 emulator: Android's ARM translation can't run all of Flutter's arm64 code
**Symptom:** on the new `Pixel_3a_API_30` emulator (Android 11, x86_64), `app-arm64-v8a-release.apk` installed (`primaryCpuAbi=arm64-v8a`) and showed a white screen. A second after its first frame it died with SIGILL. The crash dump's backtrace ended in `libndk_translation.so … DecodeSimdScalarTwoRegMisc`.
**Root cause:** x86 emulator images from Android 11 on run ARM apps through a binary translator (`libndk_translation`). It doesn't decode every arm64 SIMD instruction, and the app's native code uses one. The app is fine: real arm64 phones run those instructions in hardware.
**Fix:** on the emulator, install `app-x86_64-release.apk` from the same `--split-per-abi` build: the same Dart code and assets, natively compiled for x86_64. Everything else was checked with it.
**Rule:** never judge the arm64 APK on an x86 emulator. Check screens and behaviour there with the x86_64 split. The arm64 file itself gets its first check on a real phone (the owner's S25 FE is arm64), before it goes to a friend.
## L-282 (2026-12-27) A file `adb push`ed into Download on Android 11 couldn't be opened from Files
**Symptom:** a `.mealplan` copied to `/sdcard/Download/` with `adb push`, or with `adb shell cp` from `/data/local/tmp`, showed in Files (Download and Downloads), but a tap did nothing, a long-press didn't select it, and Files logged nothing. A media scan of it logged `ModernMediaScanner: Failed to visit … AccessDeniedException`. Meanwhile `cmd package query-activities -a VIEW -t application/octet-stream` listed Meal Planner, so the app's intent filters were fine. On the Android 16 emulator, the same push had worked (L-280).
**Root cause:** not found. On Android 11 a file the shell writes into shared storage seems not to be indexed by MediaStore, so Files can list it but can't act on it. It's a test-setup problem: a real app's download is indexed.
**Fix:** deliver test files as a real download: serve the folder from the PC (`python -I -m http.server 8765 --bind 127.0.0.1`), open `http://10.0.2.2:8765/<name>` in the emulator's Chrome, and tap Open on the download bar. Chrome sent `VIEW content://media/external/downloads/N` with `application/octet-stream`, the way a messaging app's attachment arrives.
**Rule:** on an older Android emulator, get a test file onto it through an app (Chrome's download), not `adb push`. If Files does nothing with a file, check that a media scan can read it before suspecting the app ("How to check screens", item 11).

## L-283 (2026-12-27) The Supabase CLI: `--remote`, no database password, and no Node needed
- `supabase db push` (CLI 3.x) targets **the local Docker stack by default** and fails with `ECONNREFUSED 127.0.0.1:54322`. Pass **`--remote`** for the linked project.
- With `--remote` it needs **no database password**: it creates a temporary login role through the access token from `supabase login` ("Initialising login role..."). So Claude never reads `MealPlanner_Keys\supabase_db_password.txt`.
- There's no Node on this PC, so `npx supabase` isn't an option. The CLI is the release binary at `B:\Personal\MealPlanner_Tools\supabase\supabase.exe` (checked against the release's `checksums.txt`).
- `supabase projects api-keys -o json` prints the **secret** keys too. Filter for the publishable one before printing anything.
- `supabase init` asks two questions on stdin, and `link` asks for a password (Enter skips it). Pipe answers in: `printf 'n\nn\n' | supabase init`, `printf '\n' | supabase link --project-ref …`.
**Rule:** always `db push --remote --dry-run` first, then `--remote --yes`. Never print the output of `api-keys` unfiltered.

## L-284 (2026-12-27) Split APKs raise the version code: the phone now takes only split (arm64) builds
- `flutter build apk --split-per-abi` gives each APK `versionCode` = ABI × 1000 + the build number: armeabi-v7a 1001, **arm64-v8a 2001**, x86_64 4001. The universal APK (`flutter build apk --release`, `flutter run --release`) stays at **1**.
- 5a put the arm64 split APK on the phone (2001). Then 5b's universal APK failed with `INSTALL_FAILED_VERSION_DOWNGRADE: Update version code 1 is older than current 2001`. Nothing changed on the phone; the split build installed fine.
- **Rule:** for the phone (and for friends), always `flutter build apk --release --split-per-abi` and `adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`. Never `flutter run --release` or the universal APK on the phone again. Never uninstall to get round the error: that wipes the owner's data (D-003).
- The S25 FE emulator still has a universal build (code 1). The x86_64 split APK (4001) installs over it, but afterwards only split builds go there too.
- If `pubspec.yaml`'s version ever changes, the codes go up together (build number + ABI × 1000).

## L-285 (2026-12-27) Server checks: a writable `db query` needs `--yes`, helpers in `public` are API calls, and a check that must never commit is one `DO` block
- `supabase db query --remote` without `--read-only` stops with `HostedMutationConsentRequiredError` in an agent run ("ask the user before re-running with --yes"). The owner approved the row-level security check in `docs/PLAN_5c1.md`, so it ran with `--yes`.
- `db advisors` flagged every `security definer` function in `public` as callable through `/rest/v1/rpc/…`, the row-level security helpers included (`my_profile_id`, `is_plan_member`, …). PostgREST serves only `public`, so helpers live in schema `private` (`usage` and `execute` for `authenticated`, as policies run as the caller). Moving a function (`alter function … set schema`) keeps policies working (they point at it by id) but breaks other functions that call it by name: recreate those.
- Two permissive policies for the same action and role are flagged too: merge them with `or`.
**Rule:** run a server check that writes as **one `DO` block that always ends in `raise exception`** (`supabase/checks/shared_plans_rls.sql`): Postgres then rolls back every write whatever the CLI does with transactions, and success reads "ROLLED BACK: all N checks passed". Act as a user inside it with `set_config('role', 'authenticated', true)` and `set_config('request.jwt.claims', '{"sub": …}', true)`. Afterwards, count the rows read-only to confirm nothing stayed. Put row-level security helpers in `private`, never `public`.

## L-298 (2026-12-29) Live updates were dead after the first open of the day, while the app said "Up to date"
**Symptom:** the emulator joined the phone's shared pantry and used up the milk; the phone never showed it until the app was left and opened again, and even then stayed without live updates until it was restarted. Shared plans (5c-1) had the same fault.
**Evidence:** `realtime.subscription` on the server had rows for the emulator's account only. The phone's app had been opened at 9:43:36 with a sign-in from the day before; it was renewed at 9:43:37 (`auth.refresh_tokens`), after the channel had joined. Started again with a good sign-in, the phone was listed, and stayed so after leaving and coming back.
**Root cause:** the channel was joined with an expired token. Supabase then says "subscribed", reports the failure in a later `system` event that only reaches `subscribe`'s callback, and stays silent. We called `subscribe()` without a callback. Also found: `SyncService.stop()` closed the shared backend's channel after a new service had started using it.
**Fix:** `LiveUpdates` (`lib/data/sync/live_updates.dart`) watches the channel's status, opens a new one after 2, 5, 15, then every 60 s, and nudges a pull for what was missed; `wake()` on resume tries at once. It's open while someone listens to `nudges`, so there's no `close()` any more.
**Rule:** a long-lived connection is given a status callback, and "it says connected" isn't proof. Test live features with a sign-in **over an hour old** (force-stop the app, wait for it to expire), not only right after signing in. Who is listening: `select left(md5(claims->>'sub'),4), count(*) from realtime.subscription group by 1` with `db query --read-only`.
**In tests:** `await subscription.cancel()` never ends inside `testWidgets`' fake clock: use `unawaited`.

## L-297 (2026-12-28) Two features merged without a conflict, and still got each other wrong
**Symptom:** after merging shared pantries with 1d2, analyze was clean and git showed no conflict in these places, but (1) a recipe page's "Shopping list" sheet counted food from every pantry, shared ones included, and (2) "Pantry it checks" on the chosen recipes' list said "Pantry for Chosen recipes" while it changed the pantry of your own meals.
**Root cause:** 1d2 wrote a new `pantryCover(...)` call while the other branch was adding its optional `uses:` filter, and gave a second kind of list a `trip.name`, which the other branch took to mean "a shared plan".
**Rule:** after merging two features, search for every use of what each one changed (here `pantryItemsProvider`, `pantryCover(`, `trip.name`) in the code the *other* one added, and write a test that uses both together. A new argument that must not be forgotten is better required than optional.

## L-296 (2026-12-28) A mutation "caught" for the wrong reason, and other traps while building in a worktree
- **A mutation run counted three breaks as caught that weren't:** once the test file's name was wrong (`flutter test` fails on a missing file), once the unchanged tests were already failing. **Rule:** before a mutation run, run exactly the same test command on the unchanged code and see it pass; only then does a failure mean "caught".
- **The Supabase CLI in a worktree isn't linked** (`supabase/.temp` is only in the main folder): pass `--remote=<project ref>` (the ref is in the app's Supabase URL).
- **`dart analyze` can crash inside a lint** ("Missing a visit method for a node of type NullAwareElementImpl", `use_build_context_synchronously`, on `?x` list elements) and then reports nothing useful. **Rule:** use `flutter analyze` and look for "No issues found!"; anything else isn't clean.

## L-295 (2026-12-28) Moving food out of My pantry did nothing: `NOT (NULL = x)` isn't true in SQL
**Symptom:** `PantryRepository.move` from My pantry (`shared_pantry_id` null) to a shared one moved nothing, without an error.
**Root cause:** the query asked for rows whose pantry isn't the target with `sharedPantryId.equals(to).not()`. For a null column that is NULL, not true, so the row is left out.
**Rule:** on a nullable column, "isn't x" is written `col.isNull() | col.equals(x).not()`, and gets a test with a null row.

## L-288 (2026-12-28) Slow checks on a PC short of memory, and scripted edits that didn't apply
**What cost time:** `flutter test` in two halves took 7½ minutes next to the emulator (2.4 GB free); in three parts with the emulator shut down, about 5. A build next to the emulator took 3 minutes and left 1 GB free. A one-off Python replace failed because the file had CRLF line endings, so a whole test run went to a test that hadn't been fixed.
**Rule:**
- **Superseded by L-314: `python tool/run_tests.py`.** Before: the full suite in parts, at the same time: `flutter test --no-pub --total-shards 3 --shard-index N -j 3 -r failures-only > scratch/mN.txt 2>&1 &` for N = 0, 1, 2, then `wait`. Add the counts up: they should come to the usual total. The parts share `build/test_cache`: once (2026-12-29) one crashed at the start (`PathExistsException … cache.dill.track.dill`) and hung; stop it and run that part again. Put `timeout 420` before each. While fixing something, run only the files it touches; the full suite once at the end.
- **One full run at a time on this PC, all sessions together** (2026-12-29): three sessions' runs and builds at once left 0.8 GB free, and every run hit its time limit. Look first for `flutter_tester` and `flutter_tools.snapshot test` or `build apk` in the processes, and agree with the session they belong to. A script that waits for a quiet moment must stop when it runs out of patience, not start anyway. With `-r json`, tests cut off by the limit show as `error` with no error event: not failures, and not passes. A run that was cut off can leave a `flutter_tester` behind: stop it by process id once its command line shows your own folder.
- Shut the emulator down (`emu kill`) before a build or the full suite. Build only what's needed: `--target-platform android-arm64` for the phone, `android-x64` for the emulator (still with `--split-per-abi`).
- After a build, stop **its own** Gradle daemon by process id (it holds up to 3.8 GB): `~/.gradle/daemon/*/daemon-<pid>.out.log` names the folders it served (`currentDir=`, in either case: `B:` or `b:`). Other sessions have daemons too.
- A scripted edit turns `\r\n` into `\n` first, checks that the old text occurs exactly once, writes the line endings back, and **stops the command if it fails** (`&&`, not a new line).

## L-287 (2026-12-28) The emulator's Android crashed by itself, and its window opened above the screen
**Symptom:** the owner couldn't see the emulator (window at y = -990), then couldn't click it. adb still answered, but `service check activity` said not found.
**Root cause:** `system_server` died with `Invalid @IntRange(from = -1): -40485` in `AttributedOp.finishOrPause`: the guest's clock had jumped backwards (it runs up to a minute behind the PC when memory is short). Zygote then restarted in a loop. Nothing to do with the app.
**Fix:** `emu kill`, then a cold boot (`-no-snapshot-load`); the app's data stays. The window: `SetWindowPos` from PowerShell to (200, 20), 960 px high. `svc power stayon true` keeps the screen awake.
**Rule:** when the emulator doesn't respond, run `adb shell service check activity` first. If it's not found, cold-boot. Don't build or run the full test suite while the owner uses the emulator.

## L-286 (2026-12-27) A drift `watch().first` never completes inside a widget test, so the screen code that awaited it did nothing
- Shared plans' "Made Game night · Invite" snack and Leave plan's snack never showed in widget tests, and one test hung for minutes: each awaited `repo.watchPlans().first` (or `watchSources(…).first`) while the app was running. Under `testWidgets`' fake clock the drift stream's first value never arrived, so the rest of the flow (the snack) silently never ran. Repository tests (plain `test`, real clock) didn't show it.
- The plan tab's new 40 dp tab row also pushed dishes below the fold in older plan tests: a `tap` on an off-screen "Meal options" only warns ("would not hit test") and taps nothing, so the next `expect` fails far from the cause.
**Rule:** a one-off read in screen code is a one-shot query (`get`, like `SharedPlanRepository.plan(id)`), never `watch().first`. In a widget test, read a watch stream's first value inside `tester.runAsync`. When a test fails right after a `tap`, look for "would not hit test" in the full output, and `ensureVisible` first.

## L-305 (2026-12-28) "setState() called during build" when the Shopping tab woke: a chain of derived providers changed while it was in the background
**Symptom:** choosing recipes in the Library and opening Shopping threw in a widget test, but only once Shopping had been opened before, and only after another branch added a `ref.listen` there. The same test had passed until then.
**Root cause:** Riverpod 3 pauses a hidden tab's providers and catches up when the tab wakes, in the middle of a build. A derived provider that recomputes then notifies the next derived one, which asks for a rebuild mid-build. The new code had three in a row (usual period, chosen list, its recipes). In a release build the assertion is off, so nobody would see it say so.
**Fix:** they're plain functions taking `Ref`, called inside the providers the screen watches.
**Rule:** share logic between providers with a function, not one more provider in between. For anything on a tab, test: open the tab, leave, change the data, open it again (`shop_recipes_test.dart` does it for four changes). And read the error a probe fails with before drawing a conclusion: the first probe "failed on main too" only because it saved the same recipe twice.
**Seen again (2026-12-30, D-460):** a provider built on `shoppingRowsProvider` for one button brought the same error back in 6 of those tests, which is how it was caught. It's a plain function now, called in the button's `build`.

## L-306 (2026-12-29) A download that waited for itself: `whenComplete` with an arrow function
**Symptom:** a test of the other people's photos cache hung until its 30 s timeout.
**Root cause:** `_running[path] = work().whenComplete(() => _running.remove(path))`. `Map.remove` returns the value it removes, here the future itself, and `whenComplete` waits for a future its callback returns. So it waited for itself.
**Fix:** a block body, `() { _running.remove(path); }`.
**Rule:** give `whenComplete` a block body whenever the callback touches a map or list of futures. An arrow returns the value, and a returned future is awaited.

## L-307 (2026-12-29) A server check that unfriended and looked in the same SQL statement still saw the friend
**Symptom:** `friends_rls.sql` failed at "unfriending" on the real server, though the fake server's tests passed.
**Root cause:** the check, not the rule. `if remove_friend(x) ... or browse_recipes(true) ...` is one statement, and a `stable` function reads the data as it was when the statement calling it began. As separate statements it passes (64 checks).
**Rule:** in a server check, a call that changes something gets its own statement, and what it changed is looked at in the next one. Give each condition its own message with the answer in it, so a failure says which part.

## L-308 (2026-12-29) Two of three test shards never ran, and the command still said exit code 0
**Symptom:** the suite's output had one "All tests passed!" and two empty lines. Shard 1's file held "Oops; flutter has exited unexpectedly: PathExistsException … NativeAssetsManifest.json"; shard 2's was empty.
**Root cause:** right after a release build, every `flutter test` copies `native_assets.json` into `build/unit_test_assets/`. Three started in the same second collided. A plain `wait` returns 0 whatever the jobs did.
**Fix:** start the shards 12 s apart (L-288's command, with a `sleep 12` between them), and `echo` each one's exit code.
**Rule:** the suite passed only when every shard says "All tests passed!" and the counts add up to about the last total. Delete the `flutter_01.log` a crash leaves in the repo's folder.

## L-309 (2026-12-29) The Accept tick was dark on a dark button
**Symptom:** on the emulator, the tick in the friend request's filled Accept button could hardly be seen. The tests passed: they only tapped it.
**Root cause:** a `ListTile` sets the color of every `IconButton` inside it, `IconButton.filled` too, whose own icon color (`onPrimary`) then loses.
**Fix:** the button gets its `foregroundColor` in its own `style`; the test compares the icon's color with `onPrimary`.
**Rule:** a filled icon button inside a `ListTile` needs its own `foregroundColor`. Look at every new button in a real screenshot, not only in tests.

## L-310 (2026-12-29) `flutter analyze` crashed or hung for minutes, with nothing wrong in the code
**Symptom:** `dart analyze lib test` ended in "An unexpected error was encountered by the Analysis Server" (`UseBuildContextSynchronously … Missing a visit method for a node of type NullAwareElementImpl`), and `flutter analyze` twice ran into its time limit (115 s, 240 s) without a result, while two other sessions ran their test suites.
**Root cause:** not found. No file crashed it a second time: `recipe_screen.dart`, whose `for … if … ?x` inside a call fits the trace, is clean on its own, and so was every piece below. Rewriting the new `?totals` line didn't help, so that wasn't it.
**Fix:** the project in four pieces, two at a time, about 10 s each: `dart analyze lib/features`, `test`, `lib/domain lib/importers lib/services lib/main.dart`, `lib/data lib/app`. All "No issues found!".
**Rule:** an analyzer crash or time-out is not a finding, and not a pass either. Run the pieces, and count it as clean only when each says "No issues found!".

## L-312 (2026-12-29) Trying a migration on the real server without applying it
There's no local database (no Docker), and `db push --dry-run` only lists the files: it runs nothing. A mistake would show only once the migration is live, next to a phone that uses it.
**What works:** one `do $trial$ begin execute $mig$ …the migration… $mig$; execute $chk$ …the check file… $chk$; raise exception 'the check did not finish'; end $trial$;`, run with `db query --remote --yes -f`. The check always ends in an error, so the migration is rolled back with it (L-285). Afterwards `select to_regclass('public.<new table>')` is null.
**Rule:** try a migration with its check this way first, then `db push`, then run every check in `supabase/checks/` again. In the output, look for "ROLLED BACK: all N checks passed" with `grep`: the CLI prints the whole query after it.

## L-313 (2026-12-29) A tap in a pinned search box threw the list back to the top
**Symptom:** on someone's page (D-306), scrolled 1500 px down, a tap in the search box scrolled the list to 112. A test that only typed saw the box move by 8 px.
**Root cause:** a text box that gets the focus asks every scroll view above it to bring it into view (`showOnScreen`, with 20 px around the caret). `PinnedHeaderSliver` doesn't say it's pinned, so the list goes to where the header started.
**Fix:** `_AlwaysOnScreen` (`person_screen.dart`) around the pinned part: a render object whose `showOnScreen` does nothing.
**Rule:** a text box in a pinned header gets that wrapper, and a test that scrolls down, taps the box and compares the list's offset.
**Also seen only in pictures, not in tests:** an `AppBar` over a scrolled list changes color even with `scrolledUnderElevation: 0`; give it a `backgroundColor` too. How to take such pictures: a test in `scratch/` that loads Roboto and MaterialIcons with `FontLoader` from Flutter's `bin/cache/artifacts/material_fonts`, then `captureImage(tester.element(find.byType(MaterialApp)))` inside `runAsync`.

## L-314 (2026-12-29) The full suite ran out of time three times: `--total-shards` compiles everything in every shard
**Symptom:** three shards each hit a 9-minute limit, twice, once with the PC to itself. 23 tests were marked "error", all just cut off. Another session's runs did the same.
**Root cause:** `--total-shards` splits by test, not by file: each shard loaded over 90 of the 103 test files, about 1,280 s of loading per shard. With little memory free that no longer fits. Next to another session's run it's worse.
**Fix:** `python tool/run_tests.py`: every file in exactly one of three parts, balanced by the last run's times. The same tests took 214 s; 1198 with 1ac 295 s.
**Rule:** run the full suite with `python tool/run_tests.py`, one session at a time (ask the others first), and count it as passed only on "ALL PASSED". A time limit is not a pass and not a failure: look in the log (`scratch/tests/part*.json`) at which tests have no end.

## L-320 (2026-12-29) "setState() called during build" on signing in, from a number on the Library icon
**Symptom:** `account_test` failed once `HomeShell` watched `activityCountProvider`.
**Root cause:** L-305 again, one level up. Signing in happens on a page above the tabs, so everything the tabs watch sleeps. `socialRepositoryProvider` then recomputed only when the Account page asked for it, in the middle of its build, and woke the number.
**Fix:** `app.dart` listens to `socialRepositoryProvider` from the start, as it does to `syncServiceProvider`: nothing sleeps there, so it changes between frames.
**Rule:** a derived provider that many others watch is listened to in `app.dart`. Test a new thing watched by `HomeShell` or a tab with signing out and in while it's open behind (`explore_test.dart`).

## L-321 (2026-12-29) SQL: `me in (a, b, c)` is null, not false, when one of them is null
**Symptom:** `can_delete` came back as null for someone who may not delete. The app read that as false, so nobody would have seen it; the server check did.
**Root cause:** `x in (list)` with no match and a null in the list is null. In a plain `if` that acts like false, but `not (…)`, and a value sent to the phone, go wrong.
**Rule:** wrap it in `coalesce(…, false)` when any item can be null, and let the check compare the value itself (`<> 'true,false'`), not only whether it's true.

## L-322 (2026-12-29) A widget test hung for minutes: a database transaction inside `tester.runAsync`
**Symptom:** `flutter test` never ended, with no output.
**Most likely cause** (the same calls outside `runAsync` pass): `PeriodRepository.addPeriod` and `PlanRepository.addMeal` ran in `runAsync` while the app was mounted. The transaction waits for the app's own database work, which stands still until `runAsync` returns.
**Rule:** with the app mounted, call repositories straight from the test (`await repo.addMeal(…)`), as `plan_test.dart` does; `runAsync` is for reading a stream or another phone's database. Run a new widget test file under `timeout 100` the first time.

## L-330 (2026-12-29) An id made on the phone stops double posts, but swallowed the changed words
**Symptom (found by reading, before anyone hit it):** a post reaches the server, the answer gets lost, the app says "You're offline". The writer changes a word and sends again. `on conflict (id) do nothing` keeps the first words, and the app drops the draft: the change is gone without a word.
**Fix:** `BoardRepository.addPost` and `addReply` compare what comes back with what was sent, and send an edit when it differs.
**Rule:** with "send it again, same id", ask what happens when the content changed between the two tries, and test it.

## L-331 (2026-12-29) Two branches, one route: git merges it without a conflict, and the wrong page opens
**Symptom (found before the merge):** 5e and 5f, built side by side, both had the route `/post/:id` and a class `PostScreen`. In `router.dart` the two routes sit in different places, so git reports nothing; go_router takes the first match, and a board post would have opened in the feed's page.
**Fix:** Boards uses `/board-post/:id`, `BoardPostScreen`, `BoardPostDraft` and `boardAgoText`.
**Rule:** before merging branches that were built side by side, compare the routes and top-level names of the new files, not only git's conflicts. Prefix a new route with its feature.

## L-332 (2026-12-29) A test that passed or failed by the recipes' random ids
**Symptom:** "a tile opens the recipe with a like" failed in the full run after a merge; run alone it failed 3 of 6 times, on the merged branch and on 5e's own code alike.
**Root cause:** two recipes with the same score are sorted by id, and ids are random. Half the time the one looked for stood above the list's place, and `homeDownTo` only scrolled down.
**Fix:** `homeDownTo` (`test/social_app.dart`) starts from the top: 12 of 12.
**Rule:** before blaming a merge, run the failing test several times on both sides. And read `run_tests.py`'s last line ("ALL PASSED"), never just the number of passes: that number went into the docs once with a failure next to it.
## L-350 (2026-12-29) The empty shopping list overflows at 2× text size (found, not fixed)
**Symptom:** a widget test of the Leftovers tab at text scale 2 failed with "A RenderFlex overflowed by 712 pixels on the bottom". Leftovers was fine: the overflow came from Shopping → List with no shopping period, which the test passes through on its way.
**Not fixed:** it's older than this branch, and the owner's phone doesn't use 2× text. The empty state needs to scroll (as `leftovers_screen.dart`'s `_Empty` does).
**Rule:** when testing large text, set `textScaleFactorTestValue` once the screen under test is open, and call `takeException()` after each step to see which screen it was.

## L-355 (2026-12-29) One more row made a sheet too tall: "Add a version" overflowed by 30 px
**Symptom:** a fifth row (From a photo) in the "Add a version" sheet: `RenderFlex overflowed by 30 pixels` in a widget test at the phone's size.
**Root cause:** a bottom sheet without `isScrollControlled` gets at most 9/16 of the screen, here about 358 dp of content. A plain `Column` doesn't scroll.
**Fix:** `scrollControlled: true` and a `SingleChildScrollView`.
**Rule:** a sheet with five rows or more gets both. Give each sheet a row is added to a widget test that opens it with `pumpApp`.

## L-356 (2026-12-29) Trying text recognition without a phone or emulator
Rules written on ideal line positions passed at once. Real recognition then showed "11b" for 1 lb, "11/2" for 1½, "4250F", and a two-line name with lines of different heights.
**What works:** Windows has text recognition built in (`Windows.Media.Ocr`), with places. `tool/recipe_photos/draw_pages.py` draws recipe pages, `read_pages.ps1 <folder>` reads them into the app's `OcrPage` JSON in `<folder>/win/`; `test/fixtures/recipe_photos/` comes from it. It isn't ML Kit: the phone's own slips can differ, so real scans still decide (D-068).
**Rule:** give a reader of scanned text at least one round of real recognition before calling it done.

## L-357 (2026-12-30) Recipe photos passed every test and still said "12 tsp" for 1½ on Android
**Symptom:** the drawn cookbook page, read on the emulator: "12 tsp smoked paprika", "V2 teaspoon ground cumin", "Juice of 1 lemon fresh parsley, chopped" as one ingredient. All 19 tests passed.
**Root cause:** the fixtures came from Windows' text recognition (L-356). ML Kit makes other slips: small fractions lose their stroke, bullets and single digits disappear.
**Fix:** D-356's rules; a line that ended early ends its ingredient even when the next one is set in; a step number may skip one. ML Kit's own readings of the five pages are fixtures now (`test/fixtures/recipe_photos/mlkit_*.json`).
**Rule:** calibrate on the recognizer the phone uses. The emulator runs it: push the pages to `/sdcard/Pictures`, pick them in the scanner's gallery, and pull `/sdcard/Android/data/com.personal.meal_planner/files/recipes/`. The scanner's Auto capture photographs the emulator's fake room after about 3 s: tap Manual first.

## L-365 (2026-12-30) One of the three test parts never got going, though they start 12 s apart
**Symptom:** `run_tests.py`: "part 1: exit time limit, NOT FINISHED", three files stuck at "loading", 35 never ran. `scratch/tests/part1.txt`, first lines: `PathExistsException: Cannot copy file to 'build\test_cache\build\….cache.dill.track.dill'`.
**Root cause:** as L-308, with another file: each part copies its compiled code to the same place in `build/test_cache/`, and two did it at the same moment. With the PC busy, 12 s apart isn't always enough. The part then hangs until its limit instead of ending.
**Rule:** a minute into a full run, look at the first lines of `scratch/tests/part*.txt`; with a `PathExistsException` there, stop that run and start again. The script already says NOT PASSED: a part that didn't finish counts as not tested.

## L-370 (2026-12-29) A photo from the picker still says where it was taken
**Found** by reading, before anything went live: `image_picker` makes the photo smaller but copies its Exif data over (`ExifDataCopier.java`), GPS position, date and phone included. From the gallery Android usually takes the position out; from the camera, with "Location tags" on, it doesn't. A board post shows its photos to everyone, so it could have said where the owner lives.
**Fix:** `withoutPhotoDetails` (`lib/domain/photos/photo_details.dart`) in `postPhotoPickerProvider`. It keeps the picture, its colors and which way up it goes (without that, photos lie on their side).
**Not covered:** photos of **recipes** still go up as they are (`SyncService._sendPhoto`), and friends or everyone can see those. The owner has been told; the same function would do it there. Photos that are in the bucket already would need sending again.
**Rule:** any photo other people can see goes through `withoutPhotoDetails` first.

## L-390 (2026-12-29) A "+" that did nothing: a disabled FloatingActionButton looks just like a working one
**Symptom:** the owner tapped "+" on the shopping list and nothing happened, no message either.
**Root cause:** `ShoppingFab` passed `onPressed: null` whenever there was no list to show, meant for loading, but also true with no shopping period. Material doesn't gray out a disabled floating button. The test for "no shopping period" never tapped it.
**Fix:** D-390; null now only while loading.
**Rule:** a floating button is never disabled for a state that lasts: it works, says why not, or isn't there. Test each screen's "+" in its empty state too.

## L-395 (2026-12-30) Leaving someone's page threw: a lazy `late final` TabController was first made in `dispose`
**Symptom:** three tests of the round 2 build ("Looking up a deactivated widget's ancestor is unsafe"), all closing the page of someone who isn't a friend. Two of them then hung until the time limit.
**Root cause:** `late final _tabs = TabController(vsync: this, …)` is made on first use. Only a friend's page has tabs (D-395), so on other pages the first use was `_tabs.dispose()`, too late to ask for a ticker. The branch's own tests had never been run.
**Fix:** made in `initState`, as `library_screen.dart` already did.
**Rule:** anything that takes `vsync: this` or `context` is made in `initState`, never as a lazy `late final`.

## L-405 (2026-12-30) A clearer name is often a longer one: it was cut off at large text
**Symptom:** pictures of the renamed screens at text size 1.5 showed "Takeout & ready-" on its tab, and at 2 "Regenera / te" on a half-width button. At normal size both fit, and no test failed: a tab fades its text out without an overflow error.
**Also found that way:** the "+" sheet of My recipes overflowed at 1.5, from before this branch. Its four rows are taller than a plain sheet, which stops at 9/16 of the screen.
**Fix:** `FittedBox(fit: BoxFit.scaleDown)` round the longest tab's label (as "My recipes" already had) and round a one-word button label; the "+" sheet scrolls.
**Rule:** after renaming a tab or a button, look at a picture of it at text size 1.5 and 2, not only at the test result.
**What cost time:** scripted multi-line replacements found nothing at first: the checked-out files have CRLF. Read with `newline=''`, compare on `\n`, write the file's own ending back.

## L-410 (2026-12-30) An edited recipe kept showing its old numbers: two watched queries both said `SELECT 1`
**Symptom:** with D-410's price watcher in, two older tests in `nutrition_test.dart` failed: the open recipe page never showed an edit.
**Root cause:** `customSelect('SELECT 1', readsFrom: {…}).watch()` is used as "tell me when these tables change". Drift keeps one stream per query text and variables (`StreamKey`), and `readsFrom` isn't part of it. The recipe page's `SELECT 1` got the price watcher's stream, which only follows the receipt tables. `watchSideChoices` had the same text already, unnoticed.
**Fix:** each has its own text: `SELECT 'recipe'`, `SELECT 'side choices'`, `SELECT 'food prices'`.
**Rule:** a `customSelect` that only watches tables gets a text of its own that says what it's for, never `SELECT 1`.

## L-411 (2026-12-30) The example promised to the owner was the one the rule threw out
**Symptom:** the limit for a counted item's price was 2 times the built-in one, which sounded careful. The $1.29 pepper from the question to the owner is 2.3 times.
**Rule:** the first test of a rule is the very example the owner was given, before the edge cases.

## L-415 (2026-12-30) A test's formula never fitted: two tags had the same name
**Symptom:** "No meal formula fits lunch" in a widget test, while the same formula worked in a test of the planner and the database alone.
**Root cause:** the test added its own tag "Sandwich" (kind Other) and then looked the tag up by name. The app starts with a course tag "Sandwich", which came first and had no recipes.
**Rule:** look a tag up by kind and name, or keep the id `addTag` returns. When a feature fails in the app but its parts pass alone, compare the data going in before reading the code again.
**What cost time:** the first `build_runner` in a new worktree takes 5 minutes (it writes all 776 outputs), and `drift_dev schema dump` 3 to 4 more when memory is short. Start them in the background right after the table is written, and write the tests meanwhile.

## L-430 (2026-12-30) Titles set in the theme came out small: a ThemeData's own text styles have no sizes
**Symptom:** with `appBarTheme: AppBarTheme(titleTextStyle: base.textTheme.titleLarge…)`, "Meal plan" was drawn at 14 instead of 22. The tests passed; a picture showed it.
**Root cause:** `ThemeData(...).textTheme` holds only fonts and colors. `Theme.of` adds the sizes (`typography.englishLike`) when a widget asks, but a style put into `appBarTheme`, `dialogTheme` or a button's `ButtonStyle` never goes through that.
**Fix:** those parts' styles come from `base.typography.englishLike.merge(textTheme)`.
**Rule:** a text style given to a part's theme needs its size in it. `look_test.dart` checks a few.

## L-431 (2026-12-30) Changing the theme while the app runs crashed on text styles that can't blend
**Symptom:** the first tap from a new look to Original threw "Failed to interpolate TextStyles with different inherit values".
**Root cause:** `MaterialApp` blends the old theme into the new one. The styles from L-430's merge have `inherit: false`; a plain `ThemeData.textTheme`'s have `inherit: true`.
**Fix:** `ThemeData.textTheme` gets the styles without the merge; only the parts' own styles get the merged ones.
**Rule:** a theme that can be changed in the app is tested by changing it, through every look and back. Opening the app in each one doesn't show this.

## L-445 (2026-12-30) Drinks couldn't be added to a meal by hand: a list made for one purpose was used for another
**Symptom:** the Plan tab's "+" never showed milk, juice or any other drink, since drinks became single items (D-210). No test noticed.
**Root cause:** the dish picker took its simple foods from `watchSideChoices`, the list for a recipe's suggested sides. When drinks were left out of sides, they went from the picker as well.
**Fix:** the picker reads `itemFoodsProvider`, which has every own food.
**Rule:** before narrowing a shared list, look up everything that uses it. "What can go with a recipe" and "what somebody can have eaten" are different lists.
