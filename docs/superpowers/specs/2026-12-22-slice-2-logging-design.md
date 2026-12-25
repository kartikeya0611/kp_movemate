# Slice 2 — Logging: design

Date: 2026-12-22 · Spec: `docs/spec.md` §7 slice 2 · Branch: `slice-2-logging`

## Intent

Make the app usable in the gym. Start a plan day, log each set (weight × reps, prefilled from last time), rest between sets with a phone countdown, finish, and see the session in History. The user's 3 Muse/MoveMate sessions (`data/seed/history.json`) load so "Previous" numbers exist from the first workout.

The user is new to Swift: plain, well-structured code; no clever abstractions.

## Scope change from the spec (user decision)

Spec §7 slice 2 also lists "create/edit workouts by hand" (the **plan editor**). The user split it out: **logging first**, the plan editor comes after logging has been used for real (slice 2b or later). In-gym changes (swap, add, remove, reorder exercises) affect **today's session only**; the plan is never changed by logging.

## Goals

1. **Start Workout** on a plan day creates a session from the day's exercises and target sets. An **empty workout** (ad hoc, no plan day) can be started from the Plan home.
2. **Active workout screen** — one scrolling list in the Hevy/Strong style (details below), finished exercises fold away.
3. **Prefill** of weight/reps (and cardio values) from the most recent time the exercise was done, in any workout.
4. **Phone rest countdown** that starts on tick, with −15s / +15s / Skip, vibration in-app and a local notification when locked.
5. **Crash-safe**: every change is saved immediately; killing the app mid-workout and reopening restores the session (spec §8).
6. **History tab** — list of finished workouts, detail view, edit and delete.
7. **Load `history.json` once** on the first launch that bundles it.
8. **Week strip** wired to real workouts.
9. Slice 1 carry-overs fixed (list below).
10. Runs on the simulator and on the user's iPhone 13; tests pass; merged to `main`.

## Non-goals

- Plan editor (deferred, see above); creating brand-new exercises (the "Add exercise" picker only lists the existing library).
- Muse import UI (slice 3). Watch, +30s/pause, Lock Screen Live Activity (slice 4 / 7). Demo videos (slice 5). HealthKit (slice 6). Progress charts (slice 7).
- Supersets in the UI (the model field stays, unused).
- Highlighting the "next" plan day on the home screen.

## Anti-goals

- Any change to the plan as a side effect of logging.
- Losing a ticked set — to a crash, a kill, backgrounding, or a migration.
- A failed migration that wipes or re-seeds the user's store.
- Third-party dependencies or runtime network access. Committing `history.json`, exercise images, or the Team ID (public repo).
- MoveMate/Hevy/Strong names, assets or branding — match layout and feel only.

## Constraints

As slice 1: $0, Apple frameworks only, local-first, iOS 27.0, Swift 6 strict concurrency, xcodegen (`project.yml`, never `.pbxproj`). Weights in kg (Double), reps Int. Unilateral exercises log per side; one set = L + R, rest after both (spec §3).

## Approaches considered (where the in-progress workout lives)

1. **Saved in SwiftData from Start — chosen by the user.** Start inserts a `Workout` with `finishedAt == nil`; every visible row is a stored `WorkoutSet` (`completedAt == nil` until ticked). Crash restore = fetch the unfinished workout. Editing a past workout reuses the same screen. Cost: one additive schema change (below).
2. **In-memory draft + snapshot file, written to SwiftData on Finish.** Clean database, but two representations and converters both ways (draft→records on Finish, records→draft for editing History) — more code on the gym-critical path.
3. **Store only ticked sets; rebuild unticked rows from the plan.** Rejected: can't remember today's swaps/removals/additions after a kill.

## Design

### Data model — schema V2 (additive)

New `@Model WorkoutExercise` — one exercise's slot in one workout, a copy of the plan's targets so today-only changes never touch the plan:

- `id`, `workout: Workout?`, `exercise: Exercise?`, `sortOrder: Int`
- `targetSets: Int`, `repRangeLow: Int?`, `repRangeHigh: Int?`, `restSeconds: Int`, `notes: String`, `supersetGroup: Int?`
- `sets: [WorkoutSet]` — cascade delete, inverse `WorkoutSet.workoutExercise`

Changes to existing models:

- `Workout.exercises: [WorkoutExercise]` — cascade, inverse `WorkoutExercise.workout`. `Workout.sets` stays (every set belongs to both its workout and its workout-exercise) so prefill queries can sort by `workout.startedAt` without a second hop.
- `WorkoutSet.workoutExercise: WorkoutExercise?` (new, optional) and `WorkoutSet.rowOrder: Int = 0` (row position within its exercise, so warm-ups and added sets keep their place) — added while planning.

**Migration.** The store on the user's phone holds only the seeded plan (no workouts). V2 adds an entity and optional relationships, so a lightweight stage V1 → V2 is expected to work. To make SwiftData's versioning real, `WorkoutSchemaV1` must hold frozen nested copies of the V1 model classes; `WorkoutSchemaV2` uses the live classes. The `ModelContainer` is created with `WorkoutMigrationPlan` (this was a slice 1 carry-over). **Required test:** create a V1 store on disk with the seeded plan, open it with the V2 container + migration plan, and assert the 5 days / 36 exercises survive. If the migration fails at launch, the app must show an error screen and not delete the store.

### Starting a workout (`WorkoutStarter`, in WorkoutCore)

- **From a plan day:** insert `Workout(planDay:, title: day.name, startedAt: now, source: .app)`. For each `PlanExercise` in order → a `WorkoutExercise` copying its targets; then `targetSets` set rows (two rows per set index — `side: .left`, `.right` — for unilateral exercises; one row for cardio), each prefilled (below), `completedAt = nil`, `targetRestSeconds = restSeconds`. Save.
- **Empty workout:** title "Workout", no plan day, no exercises.
- **Only one unfinished workout at a time.** If one exists, Start offers "Resume" or "Discard and start new" (discard deletes it after confirmation).

### Prefill (`Prefill`, in WorkoutCore — pure logic, unit-tested)

Source: the completed sets of the same exercise from the **most recent finished workout** (by `startedAt`) that contains any completed set of it, plan day or ad hoc (spec §3).

- Strength: row with `setIndex` i (and side) takes weight/reps from that session's completed **normal** set with the same `setIndex` and same `side`; if no side match, the same `setIndex` with `side == nil` (imported history has no sides). If that session had fewer sets, use its last normal set. No history → blank.
- The same lookup fills the **PREVIOUS** column text ("70×10"; "—" when none).
- Cardio: duration / speed / incline from the most recent completed cardio set; no history → blank.
- Rows added mid-workout ("+ Add Set") copy the row above if it has values, otherwise prefill as above.
- Prefilled values are stored in the row's fields. Ticking keeps them; typing overwrites. Unticked rows show values in grey, ticked in white on a lime-tinted row.

### Active workout screen

- **Top bar:** collapse chevron (back to the app, session keeps running), title, **Finish** (lime). Stats row: duration (live), volume (Σ weight × reps of ticked normal + drop sets, kg), sets ticked / total.
- **Exercise block:** thumbnail, name (with "per side · rest after both" for unilateral), ⋯ menu: **Replace exercise** (today only; keeps row count, clears values, re-prefills), **Move up / down**, **Remove** (confirm if any set is ticked). Then the set table **SET · PREVIOUS · KG · REPS · ✓** (cardio: SET · PREVIOUS · MIN · KM/H · INCLINE % · ✓), then "+ Add Set".
- **Set number** tap → menu: Normal / Warm-up (shows **W**, excluded from set numbering and volume) / Drop (**D**). Swipe left on a row → Delete.
- **Set numbering (builder's call):** stored `setIndex` counts working sets only. After any type change, add or delete, normal and drop sets are renumbered 0…n−1 in row order (L/R pairs share an index) and warm-ups are numbered separately. A leading warm-up therefore never shifts "Set 1" prefill.
- **Folding** (replaced 2026-12-25 by `2026-12-25-one-open-exercise-design.md`: only one exercise is open at a time)**:** when every row of an exercise is ticked, it folds to one line ("Lat Pulldown 3/3 ✓"); tap to reopen. Folded exercises move to the top in their order so what's left sits beneath them and the screen auto-scrolls to the first unfinished exercise. (Builder may choose to keep folded blocks in place if moving them is jarring; the requirement is: unfinished work is easy to reach without scrolling past finished tables.)
- **"+ Add Exercise"** at the bottom → searchable sheet of the exercise library; adds a `WorkoutExercise` with the exercise's `defaultRestSeconds`, 3 sets (1 for cardio), prefilled.
- **Keyboard:** decimal pad for kg, number pad for reps; a keyboard toolbar with "Next" moves kg → reps → next row.
- **Finish:** confirmation ("Finish workout? N unticked sets will be discarded"). On confirm: delete unticked rows and exercises left with no sets, set `finishedAt`, `durationMinutes` (rounded), save, cancel any rest notification, show History detail of that workout. A workout with zero ticked sets offers "Discard" instead.
- **Resume bar:** while a workout is unfinished, a lime bar "Pull · 18:42 — Resume" sits above the tab bar on all tabs. `StartWorkoutBar` on the day detail becomes the real Start button (shows "Resume" if this day's workout is in progress).
- **Restore after kill:** on launch, if an unfinished workout exists, show the Resume bar (do not auto-open).

### Rest countdown (phone only)

- **Logic (`RestTimer`, in WorkoutCore, unit-tested):** value type holding `endsAt: Date`, `duration`, and the set it follows; `remaining(at:)`, `adding(seconds:)` (floor at 0), `isFinished(at:)`. No `Timer` in the logic — the UI drives it with `TimelineView`/periodic refresh.
- **Starts** when a row is ticked, with that exercise's `restSeconds`. For unilateral rows, ticking **L** starts nothing; ticking the **R** of the same set index starts the rest. A ticked warm-up uses the same rest; drop sets start **no** rest (Hevy behaviour). Ticking another set while resting restarts the timer for the new set. No timer for cardio or `restSeconds == 0`.
- **UI:** slim bar at the bottom of the active workout: "Rest 1:24 · next: Set 3 · Lat Pulldown", −15s, +15s, Skip. At zero: success haptic + bar flashes, then hides.
- **Locked / backgrounded:** schedule a local notification (`UNUserNotificationCenter`, time interval = remaining, default sound) on start; reschedule on ±15s; cancel on Skip, on the next tick, and on Finish. Ask for notification permission the first time a rest starts (not at launch). If denied, the in-app countdown still works.
- **Persist** `endsAt` (and the set id) in `UserDefaults` so a relaunch during rest restores the bar; drop it if already past.
- **Actual rest:** when the next set is ticked, the previous ticked set's `actualRestSeconds` = seconds between the two `completedAt`s, or nil if over 15 minutes.

### History tab

- List of finished workouts, newest first, loaded in pages as you scroll (fetch limit/offset). Card: title, date, duration, volume, a "MoveMate" tag for `source == .movemate`, and each exercise with its best set ("Lat Pulldown · 72.5 × 8"; cardio "15 min · 5.5 km/h").
- Tap → **detail**: header (date, time, duration, volume), then each exercise with its sets, read-only. ⋯ → **Edit** or **Delete** (confirm).
- **Edit** opens the active-workout screen in edit mode: all exercises open (no folding), no rest timer, plus editable date/start time and duration. **Every change saves immediately, the same as in the gym; there is no Cancel (user decision).** "Done" just closes the screen. Rows can be deleted by swipe (immediately); "+ Add Set" adds an already-ticked row (`completedAt` = the workout's start) so a finished workout never holds unticked rows. Unticking is not offered in edit mode.
- Empty state when no workouts.

### Loading `history.json` (`HistoryImporter`, in WorkoutCore)

- Bundled only when `data/seed/history.json` exists on the building Mac (`optional: true` in `project.yml`); the app builds and runs without it.
- Runs once, after the plan seed, guarded by a `historyLoaded` flag. Validates the whole file before inserting (same error style as `PlanImporter`).
- Per workout: `startedAt` = the date at 12:00 local time; `finishedAt` = startedAt + `durationMin`; `title`; `source` from the file; `planDay` matched by name (case-insensitive, trimmed) when non-null, else nil. Exercises matched by name; unknown names create a new `Exercise` (muscles empty, equipment "other", rest 90). Sets grouped into `WorkoutExercise`s in first-appearance order; `targetSets` = number of sets; `restSeconds` = the exercise's default. Cardio `inclineLevel` → `inclinePercent`. `completedAt` = startedAt. `side` stored when present.
- Same-file-twice safety: skip a workout whose `startedAt` + `title` already exist.

### Launch flags (slice 1 carry-over)

`@AppStorage`/`UserDefaults` booleans `planSeeded` and `historyLoaded` replace "no PlanDay rows". Upgrade path: if `planSeeded` is false but plan days exist, set it to true without seeding (the user's phone). Seeding logic in `PlanImporter` keeps its internal empty check as a second guard.

### Week strip

- `completedCount` = number of **distinct plan days** with a finished workout whose `startedAt` is in the current Monday–Sunday week; "N of 5 completed this week", capped at the plan-day count.
- Each weekday shows a tick if any workout (plan or ad hoc) finished on it.
- "Today" refreshes at midnight and when the app returns to the foreground (`.NSCalendarDayChanged` / scene phase).
- Counting logic lives in WorkoutCore (`WeekProgress`, unit-tested).

### Other slice 1 carry-overs

- Pass the migration plan to the container (covered above).
- `Exercise.kind`: compare "cardio" case-insensitively; trim names and muscles on import (plan and history).
- Thumbnails: decode once and cache (`NSCache` keyed by slug), not per view update — the active workout shows many.
- Plan cards: replace fixed 250 pt height with a minimum height so large Dynamic Type isn't clipped.
- Rows with a nil exercise show the fallback tile.
- Not done: inverse relationships from `Exercise` (nothing needs them yet).

## Testing

**Swift Testing in WorkoutCore** (in-memory container unless noted):
- Prefill: same setIndex match; side match and nil-side fallback; fewer previous sets → last set; ignores warm-ups and unfinished workouts; ad-hoc history counts; most recent session wins; cardio; no history → blank; PREVIOUS text.
- WorkoutStarter: rows per plan exercise, unilateral L/R pairs, cardio single row, targets copied, plan untouched; only one unfinished workout.
- Finish: unticked rows and empty exercises deleted, duration set.
- RestTimer: remaining, ±15s with floor, finished; unilateral L starts nothing, R starts; drop set starts nothing; actual-rest calculation incl. >15 min → nil.
- HistoryImporter: inline fixture in the same shape with **invented numbers** (the real file's lift numbers must not reach the public repo); a test that runs only when the real file exists checks 3 workouts / 65 sets; noon timestamps; planDay match; inclineLevel mapping; unknown exercise created; second run adds nothing; bad JSON names the field.
- WeekProgress: distinct plan days, week boundaries (Sunday night / Monday morning), ad hoc ticks day but not count.
- Migration: V1 on-disk store → V2 keeps plan data.
- Launch flags upgrade path.

**UI test** (existing `WorkoutUITests`): start Pull → tick first set → rest bar appears → Finish → workout in History.

**Manual test note** (simulator + iPhone 13): full Pull session in airplane mode; unilateral L/R and rest after R; lock phone during rest → notification sounds; kill app mid-workout → Resume restores ticks; swap and remove an exercise → plan day unchanged; edit and delete in History; week strip shows the tick; Muse history visible and prefilling; large Dynamic Type on plan cards; existing install upgrades without losing the plan.

## Acceptance

- `xcodegen`, then iOS simulator build, `swift test` and the UI test green.
- Installed on the iPhone 13 over the existing slice 1 install: plan intact, history loaded, a real workout logged.
- `git ls-files` shows no `history.json`, no `*.jpg` in `data/exercise-images`, no `Local.xcconfig`.
- Merged to `main`.

## Builder's calls already made

- `WorkoutExercise` model (rather than an order field on `WorkoutSet`), keeping `Workout.sets` too.
- Prefill matching by set index then nil side; fallback to the last set.
- `setIndex` renumbered over working sets after every change; warm-ups numbered separately.
- Warm-ups excluded from numbering, volume and prefill; drop sets start no rest.
- History noon timestamps; duplicate detection by start time + title.
- "Add exercise" defaults: 3 sets, the exercise's default rest.
- Only one unfinished workout at a time.
- Notification permission asked on first rest.

## Left to the builder

File and type names beyond those above; exact layout, spacing and colours (follow slice 1's `Theme`); page size for History; keyboard toolbar details; whether folded exercises move to the top or fold in place (see Folding).
