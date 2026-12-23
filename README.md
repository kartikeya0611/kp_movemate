# Workout (kp_movemate)

Personal iPhone + Apple Watch workout logger. SwiftUI + SwiftData, local-first, $0 to run.
Spec: `docs/spec.md`.

## Setup

1. Install the tools: Xcode 27, then `brew install xcodegen xcbeautify`.
2. Download the exercise thumbnails (personal use, git-ignored): `scripts/fetch-exercise-images.sh`
   (the app still builds without them and shows equipment icons instead).
   Likewise `data/seed/history.json` (Muse's past sessions, git-ignored) is bundled when it is present on the building Mac
   and loaded once on first launch; the app builds and runs fine without it.
3. Generate the Xcode project: `xcodegen` (run again after every change to `project.yml`).
4. Signing (once): add your Apple ID in Xcode → Settings → Accounts. Open `Workout.xcodeproj`,
   select the **Workout** target → Signing & Capabilities → Team → your Personal Team.
   Copy the 10-character ID that Xcode writes (`grep DEVELOPMENT_TEAM Workout.xcodeproj/project.pbxproj`)
   into `Local.xcconfig` (`cp Local.xcconfig.example Local.xcconfig` first), then run `xcodegen` again so it sticks.
   `Local.xcconfig` is git-ignored; never commit the Team ID.
5. Connect the iPhone, choose the **Workout** scheme and the iPhone, and press Run.
6. First install only: on the iPhone, Settings → General → VPN & Device Management → your Apple ID → Trust
   (and turn on Developer Mode if asked). Free signing expires after 7 days: press Run again to re-install.

## Importing from Muse

Ask Muse for your plan or workout history as JSON. Then either:

- copy the reply, and in the app tap the download-arrow button on the Plan tab, then **Paste**; or
- save the `.json` file and tap **Choose File** there, or share it to **Workout** from Files.

You always see what will change first. Nothing is saved until you tap **Import**.

- **Plan file:** each day in the file replaces that day. Days not in the file are kept, unless you turn on
  "Also remove these days" (past workouts stay in History).
- **History file:** adds past workouts and skips ones already imported. **Undo** on the Import screen removes
  what the last history import added.
- If a workout is open, the file waits until you finish or close it.
- Errors name the line and field, for example `Line 6, …targetSets: expected a whole number`.

## Tests

`cd Packages/WorkoutCore && swift test`

UI tests run with the **Workout** scheme (Product → Test in Xcode, or `test_sim` in XcodeBuildMCP). They launch the app with
`-uiTestInMemory`, which uses a throwaway in-memory store, so they never touch your real data.

## Manual test — slice 2

Do these on the iPhone 13 (tick each box):

- [ ] Log a full Pull session in airplane mode: every tick and edit is saved.
- [ ] Single-arm exercises show L and R rows; the rest countdown starts after R.
- [ ] Lock the phone during rest: the notification sounds when the rest ends.
- [ ] Kill the app mid-workout, reopen it: the Resume bar appears and your ticks are still there.
- [ ] Swap an exercise and remove another during a workout: the plan day itself is unchanged afterwards.
- [ ] In History, edit a finished workout (weight, date) and delete one.
- [ ] The week strip on the Plan screen shows a tick for the day you trained.
- [ ] Muse's history shows in History and prefills the PREVIOUS column and the starting weights.
- [ ] Set the text size to large (Settings → Accessibility → Display & Text Size → Larger Text): plan cards still read well.
- [ ] Installing over the existing slice 1 install keeps your plan (it upgrades without losing it).
- [ ] Remove an exercise with ticked sets (⋯ → Remove Exercise → Remove): it disappears, no crash.
- [ ] Swipe-delete a "1 L" row while typing in its "1 R" kg box: both rows go, no crash.
- [ ] Leave a workout unfinished, next day tap Start → "Finish … and start …": yesterday's workout is in History ending at its last ticked set, and today's starts.
- [ ] With the workout screen closed (on the Plan tab), let a rest run out: the "Rest over" banner shows.

### Polish (after slice 2)

- [ ] During a workout the phone doesn't auto-lock while the workout screen is open; after closing it, it auto-locks as usual.
- [ ] ⋯ → Add Note on an exercise: the note shows under its name for today only; the plan day is unchanged.
- [ ] Mark set 2 of a 3-set exercise as a drop set: labels read "1, D, 2", and after ticking set 1 the rest bar says "next: Drop set · …".
- [ ] Finish one exercise (it folds), then use Move Up/Down on another: it always moves past the next unfinished exercise.

**Focus modes:** a free Apple account can't use "time-sensitive" notifications, so a Focus (Sleep, Work…) can hold back
"Rest over". To let it through: Settings → Focus → your Focus → Apps → Add → Workout.

## Apple Watch

The Watch app (`WorkoutWatch` scheme) currently runs on its own in the Watch simulator. It is not yet embedded in the iPhone app,
because free signing needs the Watch registered first. See the "WATCH EMBEDDING" comment in `project.yml`.
