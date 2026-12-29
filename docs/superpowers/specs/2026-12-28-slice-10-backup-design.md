# Slice 10 design: cloud backup and restore

2026-12-28. Brief: `docs/slices/slice-10-brief.md`. Trial on the iPhone: `docs/slices/slice-10-step-1-results.md` (the folder idea works).
Points marked **(my call)** were settled by Claude, not by the user. An independent reader checked this design against the code; its eight points are worked in.

## Why

The only full copy of the user's data is inside the app on one iPhone. After this slice their workouts, plan and body measurements
survive a lost, broken or new iPhone and a deleted app, without them having to think about it.

**Goals:** backups happen by themselves; restoring gives back everything exactly; when backups stop, it is visible.
**Not goals:** syncing devices, other cloud services, exporting for other apps, going back to an earlier day on a phone in use.
**It has failed if** the app deletes a good backup before enough newer ones are safely in iCloud, or deletes the one with the most workouts, a restore loses a field without saying so, the app says
"in iCloud" when it isn't, or a backup gets in the way of a workout.

## Decided by the user

- Restore only in a new or reinstalled app, never over data in use.
- A backup after every finished workout, always as a new file. After other changes: one when the app is left, sharing one file per day.
- The last 30 are kept ("Removing old files" says when more stay). An unfinished workout is left out.
- A plain, readable file, no password. It never holds the Muse address or key.
- Mockups approved, with Backup as a button on the **History** page.
- $0, free Apple account, Apple frameworks only, no data-model change.

## Approaches considered

1. **A readable JSON file listing everything. Chosen by the user.** It can be checked completely before restoring and read without the app.
   Cost: every new field must be added to the format; a test enforces that.
2. A copy of the database file. Complete by nature, but hard to check first, not readable, and a damaged database is copied as it is.
3. The Muse plan and history formats. Ruled out: they leave out notes, start times, set types, rests and body weight.

## Screens

Mockups: `.superpowers/brainstorm/33264-1798482088/content/backup-screens-v2.html` (local only; option B for the entry).

**Entry.** History has a text button "Backup" at the top right, also while the list is empty. It pushes the Backup screen.

**Backup screen**

| State | Shows |
|---|---|
| No folder yet | "Keep your workouts safe", what is saved, "Anyone who can open your iCloud Drive can read it.", **Choose folder**. A short line tells them to make a folder such as "Workout Backups" in the next screen |
| Normal | Last backup (day and time) · In iCloud: Yes · Folder, tap to change · **Back up now** |
| Not uploaded yet | In iCloud: "Waiting", with "Low Power Mode is on" or "No internet" when that is so. Nothing red |
| Stopped | Red "No backup since 20 Dec" (or "No backup yet"), the reason and what to do, **Choose folder** when that helps |

While the app still holds only its starter data, the screen also offers **Restore from backup** (see "New app").

**The one warning.** A line on the Plan tab, in the style of the Muse line and below it: "Backups have stopped · Fix", or "Backups aren't
reaching iCloud · See" **(my call: two texts)**. It shows when backups have been failing, or the last one has waited for upload, for 3 days.
The state is refreshed before the line is shown, so a file that went up meanwhile doesn't cause it. It opens the Backup screen. It goes when
the problem goes. No alerts, no notifications. If no folder was ever chosen there is no line, with one exception under "New app".

**New app.** Before anything is loaded: "Welcome", **Restore from backup**, **Start new**.

1. Restore opens Apple's folder picker. The user picks the folder, not a file.
2. The newest usable backup is shown: day and time, workouts, last workout, plan days, body weights; **Restore** and **Older backups**.
   If a newer one was skipped, it says which and why. If an older one holds more workouts, a line says so **(my call)**.
3. "Everything is back" with the counts, and "To use Muse, connect it again." The folder is now also the backup folder.

Start new loads the starter plan and bundled history, as today. If restoring isn't possible (no backup in the folder, no internet, all damaged)
the screen says why and nothing has changed; the user can pick another folder or start new.

**The list may still be arriving** from iCloud on a new phone. The screen first says "Looking for backups…", keeps refreshing while it is open, and has
a line "Not the date you expect? Give iCloud a few minutes." An empty folder says the same instead of only "no backup".

**A folder outside iCloud Drive** is accepted for restoring, not for backing up. Then the last screen asks to choose a backup folder. If that is
skipped, the Plan line shows after 3 days, the one case where it appears without a folder **(my call)**.

**Error screen** (`StoreErrorView`, the database can't be opened): if a folder was set up, one added sentence: "Your backups in iCloud Drive are
not affected." No restore there **(my call, told to the user)**. It must not advise deleting the app.

## The file

Valid JSON with sorted keys, one file per backup:

```json
{"header":{"format":"workout-backup","version":1,"createdAt":"…","appVersion":"0.1.0","install":"3f9a2c1b","counts":{"workouts":48,"planDays":5,"bodyMetrics":12},"checksum":"…"},
"data":{ "exercises": [], "planDays": [], "planExercises": [], "workouts": [], "workoutExercises": [], "workoutSets": [], "bodyMetrics": [] }}
```

- **The checksum is the SHA-256 of the bytes of `data` exactly as they stand in the file.** The header is one line; `data` starts after the first
  `\n"data":` and ends before the file's last `}`. It is never computed by encoding again, so a later iOS or app version can't make old files look damaged.
- **Flat lists, linked by `id`.** Every stored property and every link of all seven models is written, also rows whose link is empty (a plan row
  without a day, a set without a slot), so nothing depends on nesting. Links are written on the side that owns them: `workout.planDay`,
  `planExercise.planDay` and `.exercise`, `workoutExercise.workout` and `.exercise`, `workoutSet.workout`, `.workoutExercise` and `.exercise`.
- Left out: unfinished workouts with their slots and sets. An exercise only they use stays in the library.
- **Dates are exact.** Text in UTC, with nine decimals when the seconds aren't whole; reading one back gives the identical `Date`. Numbers aren't rounded.
- Rows are sorted by `id`, so the same data always gives the same `data` and the same checksum.
- **Name:** `Workout backup 2026-12-28 14.10.05Z - 48 workouts - finished - 3f9a2c1b.json`. UTC time, count, kind (`finished`, `changes` or `manual`)
  and the installation. The restore list is made from names alone, so files don't have to be downloaded for it.
- **Reading old versions:** a reader exists for every version ever shipped. A made-up version 1 file is a test fixture from the start and is
  never regenerated.

**Checking a file**, in this order, before anything is touched: the header reads and names this format; the version is known (a higher one gives "made by a newer
version of the app; update the app first"); the checksum matches; the data decodes; the counts match; ids are unique; every link points to a row in the file; numbers are finite.
Any failure gives one plain sentence and changes nothing.

## Backing up

**Reading.** As `MuseExporter` does: small synchronous slices on the main actor, each with a fresh context, copying plain values; encoding and
file work off the main actor. A backup needs one consistent moment, so the reader watches for saves: if one happened between its first and last
slice it starts again; after 3 tries it reads everything in one slice **(my call)**.

**When** (a small state machine without UI, like `MuseSchedule`). `ModelContext.didSave` on the main context marks the data as changed; the mark is
stored, so a change survives the app being killed.

- The number of finished workouts rose (Finish, or an import): back up now, kind `finished`.
- Any other change: when the app is left, kind `changes`. It replaces this installation's `changes` file of the same local day: the new file is written
  and checked first, and the old one goes only under the rules of "Removing old files".
- While a workout is unfinished nothing is backed up by itself; what changed meanwhile goes when it ends. After 12 hours unfinished it no longer holds
  backups back **(my call)**. "Back up now" always works, without the unfinished workout.
- When the app opens with a change not yet backed up, or after a failure: try once.
- Same checksum as the last backup, and that file is still in the folder: no new file. "Back up now" then proves the existing file again and says it is up to date.
- One backup at a time. A change during one leads to another afterwards.

**Phone locked right after Finish.** Finishing is carried out as the workout screen closes, so the app may already be leaving. It asks iOS for background
time at once and holds it until the workout is saved and the backup written, the same way `MuseConnector` does. If time still runs out, the stored mark
makes the next opening do it.

**Writing.** Resolve the bookmark (make a new one if stale), start access, coordinated write of a new file, read it back and compare, stop access.
Existing files are never overwritten. Only a folder in iCloud Drive is accepted: "On My iPhone" would be lost with the phone **(my call)**.

**Proof.** The first backup into a folder and every manual one also get the full proof: the file is read from the folder, restored into a temporary
in-memory store with the real restore code, read out again and compared row by row. A difference counts as a failed backup. The result is logged
without personal data. This is how the user's real backup is proved good without touching their data.

**Removing old files.** A separate step, run when the app opens and after a backup. All of these must hold:

- **Nothing is removed before its replacement is in iCloud.** Only files iOS reports as uploaded count towards the 30, so an old file goes once 30 newer
  ones are in iCloud. The same holds for the same-day `changes` file. With iCloud full or in Low Power Mode, files pile up for a while instead.
- **The file with the most workouts always stays,** also beyond the 30 **(my call)**. A same-day `changes` file isn't replaced if workouts, plan days or
  body weights became fewer. So deleting things by mistake doesn't take the good backup with it.
- **An installation only ever deletes files that carry its own mark**, a random value made on first use. After a reinstall or restore the mark is new,
  so earlier files are never deleted by the app. Cost: up to 30 small files stay behind per installation; the user can delete them in Files.
- Files with other names are never touched. Nothing is deleted when writing failed or the upload state can't be read.
- An app that still holds only its starter data makes no automatic backup, so a poor backup doesn't become the newest one.

**Is the last backup still there?** Checked each time the app opens. If the file is gone, a new one is written whatever the checksum says. A folder in
Recently Deleted counts as missing, even if writing there still works. This gets an early try on the iPhone, because step 1 didn't cover it.

**Is it in iCloud?** Asked when the app opens, when the Backup screen is open, and shortly after a backup. "Yes" only if iOS says uploaded. Being offline
appears as an upload error and counts as waiting. iCloud full counts as stopped, with its own text.

**Problems told apart:** folder missing, access withdrawn, iCloud Drive off or signed out, iCloud full, phone full, anything else. Finishing a workout
never waits for a backup and never shows its error.

## Restoring

**When it is offered.** Welcome shows only if the store is empty and neither setup nor a choice has been recorded. The user's current app already has its
setup recorded and never shows it. After Start new, the app remembers the checksum of the starter data, and after a restore that of the restored
data. While the data still matches and no workout is unfinished, nothing of the user's can be lost, so the Backup screen offers Restore; choosing the wrong
backup can be put right the same way **(my call)**. It then closes the tabs and shows the same Welcome flow, so no screen holds a model that
is about to be deleted. Going back from there changes nothing.

**How**

1. Get the file: a coordinated read, which downloads it if only a placeholder is on the phone. Shows progress, can be cancelled, and says when there is no internet.
2. Check it, then run the proof above on it. Nothing real has been touched yet.
3. Record that a restore has begun, with the file's checksum. On the main context: delete all rows, insert the file's rows with their ids, set the
   links, **one save**. If anything throws, roll back, clear the record and say so: the old data is still there.
4. Read the store again and compare with the file.
5. Settle what lives outside the database: mark the starter plan and history as loaded; forget the import Undo, Muse's last update, unfinished step,
   question and problem, the running rest and the Watch's record; keep the Muse connection if there is one. Remember the folder (if it is in iCloud Drive);
   use a new installation mark; the restored data counts as already backed up.
6. Clear the record.

**If it is cut off.** While the record exists, `LaunchSetup` never runs. The next launch settles it first of all in `WorkoutApp.init`, before
`settleMusePlan`, the Watch link and every screen:

| Found in the store | Then |
|---|---|
| The same data as the file (by checksum) | Finish steps 5 and 6 |
| Anything else: empty, starter data, or a mismatch in step 4 | Welcome again, saying the restore didn't finish. Restore replaces what is there; Start new clears it first, then loads the starter data |

Both are safe: a restore only ever begins over data that isn't the user's, and the backup files are never changed by it.

During a restore Muse applies nothing (`AppState.isQuiet`), and an opened file waits.

**Order with Muse:** install, restore, connect. Ids are kept, so the inbox recognises the same workouts.

## Where the code goes

- `Packages/WorkoutCore/Sources/WorkoutCore/Backup/`: format and dates, reader, checker, restorer, proof, schedule, names and the keep-30 rule, memory
  (`UserDefaults`), status and its texts, and a `BackupFolder` protocol.
- `App/Backup/`: the real folder (bookmark, coordinator, upload state), the controller made in `WorkoutApp.init`, the screens.
- `RootView` shows Welcome or the tabs and runs `LaunchSetup` only after the choice. History's navigation path gets a second destination.
- Folder and file problems stay behind `BackupFolder`. Tests, UI tests and previews use a fake one in memory or a temporary directory, never the real folder.

Unchanged: the inbox, the Watch app, `project.yml` (no entitlement), the data model.

## Tests

- **Completeness:** compares the stored properties and links SwiftData reports for `WorkoutSchemaV2` with the list the backup knows. A field added to a
  model but not to the backup fails it.
- **Round trip:** every field of every model filled with a distinct value, every link, every enum case, empty links, odd dates; restored into an empty and
  into a starter store; everything compared. Backing up the result gives the same checksum.
- **Good backups survive:** a fresh installation with a folder of 30 good files, run through many backups, deletes none of them. With uploads stuck, 100
  backups delete nothing. After most workouts are deleted, the fullest backup is still there.
- Damaged, cut off, newer version, wrong counts, duplicate id, dangling link: nothing changes, and the right message.
- A failing save during restore leaves the old data; a kill at each step ends in a sensible state at the next launch.
- Schedule: finish and lock, change then leave, unfinished workout, change during a backup, killed before writing, failure and retry, day change.
- Keep-30, same-day replacement, the 3-day rule, status texts, saves in the middle of reading.
- Restore and Undo state: no import Undo, Muse Undo or question left; the next Muse checklist lists the same workouts.
- UI tests with made-up data: set up a backup, see it stopped, restore from Welcome, plan present only once.
- On the iPhone, over the existing app: choose the folder, finish and lock, the proof on the real backup, a folder taken away, a folder in Recently Deleted, and a file that is only a placeholder. Restoring is tried in the
  simulator with made-up data, never over the user's data.

## Documents

README: set up the backup, moving to a new phone (install, restore, connect Muse), "Manual test — slice 10"; the "After reinstalling" warning in the Muse section
now points to restore. `CLAUDE.md` and `docs/spec.md`: the backup as a third exception to "local-first". `docs/slices/slice-10-handoff.md`.

## Known limits

- iOS decides when a file goes up. In Low Power Mode it can wait for hours; until then the newest backup exists only on the phone.
- Losing the phone in the middle of a workout loses that workout.
- There is no "turn backups off" button; access can be withdrawn in iPhone Settings **(my call)**.

## Left to the builder

Type and file names, exact wording within the approved screens, how the fake folder works, retry timing beyond the rules above, splitting into tasks.
