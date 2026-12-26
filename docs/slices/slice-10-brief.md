# Slice 10 brief: cloud backup and restore

From the coordinator session, 2026-12-26. You are the worker for this slice. It runs **before** slice 9; the numbers stay as they are. Read this brief, then `CLAUDE.md`, `docs/roadmap.md`, `docs/slices/slice-8-handoff.md` and `docs/slices/slice-7-handoff.md` ("Suggested next").

## Goal

The user's data survives a lost, broken or new iPhone, and a deleted app:

1. **Backup:** the app saves a full copy to a folder the user picks once in iCloud Drive, by itself, and keeps the last few.
2. **Restore:** on a new or reinstalled app, "Restore from backup" brings back workouts, plan and body weight exactly as they were.

A backup that hasn't been restored and compared isn't finished. Restore is the half that matters.

## Decided by the user (don't re-open)

- They want a cloud backup, as its own slice, before the Plan tab changes (2026-12-26).
- $0 and the free Apple account. CloudKit and the app's own iCloud container need the paid account, so they are out.
- UI taste: clean screens, nothing that needs explaining, and a mockup approved before building.

## Step 1: prove the folder on the iPhone before designing the rest

Apple's documentation supports the idea, but it hasn't been tried in this app. With throwaway code and a small made-up file, check on the iPhone 13:

1. The user picks a folder in iCloud Drive, and the app writes a file there.
2. After the app is force-quit and reopened, and after the iPhone restarts, it can still write there without asking again.
3. It still can after the app is **renewed** (reinstalled over itself), which happens every week.
4. The file really reaches iCloud: it shows on another device or at icloud.com, not only on the phone.
5. In airplane mode the write works, and the file goes up later.

**If 1, 2 or 3 fails, stop and tell the user** before building anything else. The fallback to discuss is a "Save backup" button that opens the share sheet.

Remove the test code and the test file afterwards.

## Blockers and inputs

- **iCloud Drive must be switched on** on the iPhone, with some free space. Ask the user to check: Settings → their name → iCloud → iCloud Drive.
- No new tool, dependency, account or entitlement is expected. If Xcode asks for an iCloud capability, the approach has gone wrong: stop.

## What exists

- **Baseline:** 845 tests in `Packages/WorkoutCore` and 58 inbox tests pass (run by the coordinator on `3a9204a`; only documents have changed since). The slice 8 hand-off reports all 21 UI tests passing.
- **The data:** seven models in `WorkoutSchemaV2`: `Exercise`, `PlanDay`, `PlanExercise`, `Workout`, `WorkoutExercise`, `WorkoutSet`, `BodyMetric`. All have a `UUID` id.
- **No existing format is complete.** `PlanFile` and `HistoryFile` leave out notes, start times, set types, rests and body weight. What goes to Muse is made for reading, not for restoring. So this needs its own format, with a version number.
- **Reading the data safely:** `MuseExporter` copies the store in small slices on the main actor and encodes off it. Read its header comment before writing the backup.
- **Putting data back:** `PlanPicture` shows how the plan is restored with its ids and workout links. `Workout.planDay` has no inverse, so links must be set from the workout's side.
- **Outside the database:** `UserDefaults` holds the first-launch flags (`LaunchSetup`), the import Undo record, what the app remembers about Muse's plans, the running rest and the Watch's record. The Keychain holds the inbox address and key.
- **File picking:** `ImportSheet` already uses `.fileImporter`, for files only.

## Apple's rules for a picked folder

From Apple's "Providing access to directories" and the `NSFileCoordinator` page:

- Picking a folder gives access to everything in it. A saved bookmark keeps that access across launches, and can go stale: then make a new one.
- Every use sits between `startAccessingSecurityScopedResource()` and `stopAccessingSecurityScopedResource()`, and goes through a file coordinator.
- On iOS, a coordinated write gets background time by itself, which helps when the phone is locked right after Finish.
- The user can withdraw access in Settings at any time, so every step can fail.
- `ubiquitousItemIsUploadedKey` and `ubiquitousItemUploadingErrorKey` say whether a file has reached iCloud. Whether they work for a picked folder is part of step 1.

## Traps

1. **A fresh install must never destroy good backups.** After a reinstall the app holds only the starter plan. If it then backs up and drops the oldest files, the real data is gone after a few launches. Settle this first in the design, and test it.
2. **Restore is all or nothing.** Check the whole file before touching anything. A bad, cut-off or newer-version file changes nothing and says why. If saving fails halfway, the old data is still there.
3. **Restoring over existing data** replaces it. Say clearly what will be lost, and keep a safety copy first.
4. **Order with Muse.** The inbox follows the phone: connecting before restoring empties the inbox to match (README, "After reinstalling the app"). Restore must also not leave Muse's old Undo, a waiting question or an import Undo pointing at things that no longer match. Keep the ids, so the next sync sees the same workouts.
5. **No key in the backup.** Leave out the inbox address and key. The user connects again on a new phone.
6. **The first-launch setup** seeds the plan on a new install. It must not run again after a restore, or add a second plan.
7. **The folder permission doesn't move to a new phone.** The user picks the file there, then the folder again.
8. **Files may not be on the phone.** iCloud can keep only a placeholder, so a restore may have to download first, or say that there is no internet.
9. **Silent failure is the worst outcome.** iCloud full, folder deleted, permission withdrawn: the user must be able to see that backups stopped, without being nagged.
10. **Finishing a workout never waits** for the backup, and a failed backup never affects the workout.
11. **An unfinished workout.** Decide whether it goes into the backup. No restore during a workout, and Muse's plans wait while the restore screen is open (`AppState.isQuiet`).
12. **Later versions of the app** must read old backups. Keep a small made-up backup file as a test fixture from the start.
13. **Tests and previews** never write to the real folder.

## Decisions the user still has to make (brainstorm these; don't assume)

- **When to back up:** after every finished workout only, or also after corrections, plan changes and body weight? (Recommended: after any of them, at most one file a day beyond finished workouts.)
- **How many to keep** (recommended: enough to go back several weeks; the files are small).
- **Where it lives in the app,** and what it shows (recommended: "Last backup: today", plus one quiet line on a main screen only when backups have stopped working).
- **Restore over existing data:** allowed with a warning, or only into an empty app?
- **When the database can't be opened** (`StoreErrorView`): should that screen offer a restore?
- **Privacy:** the file is readable by anyone who can open the user's iCloud Drive. It holds workouts, notes, body weight and waist. Say this plainly and let them decide.

## Constraints and lessons from earlier slices

- **Rules:** everything in `CLAUDE.md`. Apple frameworks only. The app works fully in airplane mode.
- **No data-model change is expected.** If one is needed, ask first.
- **Every save and delete stays on the main actor.** The Muse export relies on it. Writing the file must not block the screen.
- **Put the format, the restore and the "how many to keep" rule in WorkoutCore,** with unit tests.
- **Work location:** this folder, branch `slice-10-backup`, not a separate worktree.
- **Commits** use the GitHub no-reply address already set for this repo. The repo is public: no real backup file, ever, in the repo, tests, screenshots or docs.
- **Simulators:** no need to ask before booting them. Shut them down straight after.
- **iPhone:** install over the existing app with the skill `renewing-the-iphone-app` or the Xcode MCP. **Never delete the app, and never test a restore over the user's real data,** until a backup has been proved good.
- **Don't change:** the inbox (`inbox/worker.js`), the Watch app, or Watch embedding in `project.yml`.

## Process and skills (use them)

1. Step 1 above.
2. `superpowers:brainstorming`, with mockups; design doc in `docs/superpowers/specs/`.
3. `superpowers:writing-plans`: plan in `docs/superpowers/plans/`.
4. `superpowers:subagent-driven-development`: a reviewer after every task, then a whole-branch review that asks "how could this lose the user's data?"
5. Project skills: **swiftdata-pro**, **swift-concurrency-pro**, **swiftui-pro**, **swift-testing-pro**.
6. Apple's documentation (Xcode MCP) and Context7 for file access. Don't rely on memory.
7. `superpowers:finishing-a-development-branch`: merge to `main`, and ask before pushing.

## Done means

- Step 1's results are written down, including the weekly renewal.
- After a finished workout, a new backup appears in the user's folder without them doing anything, also when the phone is locked at once.
- **A backup restored into an empty app gives back every field of every model, and every link between them.** An automatic test compares all of it, and fails if a field is later added to a model but not to the backup.
- **The user's real backup is proved good without touching their data.** For example, the app restores it into a temporary in-memory store on the iPhone and compares the two.
- A restore into a freshly installed app works in the simulator, with made-up data: workouts, plan, body weight and Progress all match, and the plan isn't there twice.
- A fresh install pointed at a folder with good backups doesn't remove any of them.
- A damaged file, a cut-off file and a file from a newer version each change nothing and give a clear message.
- When the folder is gone or access is withdrawn, the app says so, and everything else keeps working.
- Unit and UI tests pass.
- README has exact steps for setting up the backup and for moving to a new phone (install, restore, then connect Muse), and "Manual test — slice 10".
- `CLAUDE.md` ("Local-first") and `docs/spec.md` describe the backup as built.
- `docs/slices/slice-10-handoff.md` is written.

## Out of scope (don't pull in)

- Syncing between devices, CloudKit, and Google Drive or other services.
- Backing up to the Muse inbox.
- Exporting for other apps (CSV and the like).
- The Plan tab (slice 9), the known issues (slice 11) and the rest of the backlog.
