# Slice 10 hand-off: cloud backup and restore

Written 2026-12-29 for the coordinator session. **Built, reviewed and installed on the iPhone; the first real backup is made, checked and in iCloud.**

Design: `docs/superpowers/specs/2026-12-28-slice-10-backup-design.md`. Plan: `docs/superpowers/plans/2026-12-29-slice-10-backup.md`.
What was tried on the iPhone first: `docs/slices/slice-10-step-1-results.md`. Setup, moving to a new phone and the manual test: README, "Backup".

## What shipped

- **Backups** to a folder the user picks once in iCloud Drive: after every finished workout, and on leaving the app after another change. One plain JSON file each; the newest 30 stay.
- **The Backup screen,** behind "Backup" on History: last backup, whether it is in iCloud, the folder, **Back up now**. If backups fail or wait for 3 days, one line on the Plan tab. No notifications.
- **Welcome** on a new or reinstalled app: **Restore from backup** or **Start new**. Older backups can be chosen, damaged ones are skipped and named.
- **Every backup is checked.** The file is read back after writing. The first one in a folder, and each "Back up now", is also restored into a temporary store and compared row by row.
- No data-model change, no new dependency, no iCloud entitlement. The inbox, the Watch app and `project.yml` are untouched.

## The user's decisions

- Restoring only in a new or reinstalled app, never over their own data.
- A readable file without a password. Muse's address and key are never in it.
- Backup lives on the History page.
- Less manual testing: checks are scripted or done from the Mac, and the user does only what needs a finger on the phone.

## Checked

- 1072 package tests, all 31 UI tests on the iPhone 17e simulator (iOS 27.3).
- A review of the whole branch asking "how could this lose the user's data?" found no way.
- **Update on a simulator, real store on disk:** from `main` to this version with made-up data, including an unfinished workout: every row the same, no Welcome. Also with the app's settings missing, and back to the older version.
- **The user's own data, on a copy on the Mac** (with their OK): it opens, no Welcome, no restore offered, and a backup of it comes back identical.
- The folder code on the iPhone 13 with made-up files: see `slice-10-step-1-results.md`.
- **On the iPhone, with the real data (29 Dec):** installed over the old version, all 7 tables identical before and after. The user chose a folder in iCloud Drive and tapped **Back up now**. Read from the Mac afterwards: the backup counts as uploaded, its checksum equals the one worked out separately from the phone's data, and the data is unchanged.
- 58 inbox tests (nothing changed there).

## Not checked

- Finishing a real workout and locking the phone at once: is there a new file? **Check it at the user's next gym session** (History > Backup, "Last backup").
- iCloud full; iCloud Drive off or signed out; a new phone, where the list of files is still arriving; a folder of another provider (Google Drive).
- A real restore on an iPhone. Never try it on the user's phone while it holds their data.
- VoiceOver, and the error screen's sentence about backups.

## Known limits, for the backlog

- **iCloud Drive off or signed out** probably shows as "Something went wrong" instead of naming the cause.
- If the iPhone's clock was once set forward, files dated in the future stop the clean-up, so more than 30 stay. Nothing is lost; they can be deleted in Files.
- After a reinstall the earlier installation's files stay for good (up to 30). The user can delete them in Files.
- A folder call that never returns holds up backups until the app is restarted. Never seen; the Plan line would come after 3 days.
- Workouts logged with a build without slice 10 are noticed when slice 10 is back. A plan change or body weight from such a build is backed up only with the next change.
- `RestoreModel` (which page follows which result) is tested by a few UI tests; its rarer pages were tried only by hand in the simulator.
- `testFinishedWorkoutIsBackedUp` (UI test) could fail on a slow computer: after the workout it doesn't wait for the new backup, only for "Today". Only the test is affected.
- If a full test run crashes with `_NSCoreDataException`, look first at the tests' `failingSave` contexts, which can outlive their folder.

## For the next slices

- **Merge slice 10 before anything else goes on the iPhone.** Slice 12's branch has no backup code: installing it alone would stop the backups while it is on the phone. Bring `main` into it first.
- **A new stored field or model must be added to `BackupData`, `BackupReader` and `BackupRestorer`;** a test fails until it is. Then the format needs a new version, and version 1 must stay readable. Never regenerate `Fixtures/backup-v1.json`.
- History's navigation path is now `[HistoryRoute]`, and the Plan tab's one-line notices share `PlanLine`.
- `RootView` shows either the tabs or the restore flow. Launch setup runs only after that choice.
- UI tests start past Welcome by themselves; `-uiTestWelcome` shows it. Backups in tests use `FakeBackupFolder`, never a real folder.

## Decisions made while building

With what each costs if it was wrong. Purely internal steps are left out.

- Nothing is ever removed unless the last backup's date is known and no own file is dated later. Cost: files can pile up past 30 after a wrong clock.
- Only the file for "other changes" of the same day is replaced; one from a finished workout or made by hand never is.
- A file that is missing from the folder is written again, whatever the checksum says.
- A finished workout is backed up even right after a failed try. Cost: one more failed try.
- If no properly named backup can be used, the app also tries other `.json` files in the folder, for renamed ones.
- A refused folder gets its own message and leaves the state of the old folder alone. "In iCloud" is empty while the folder has a problem.
- "Folder" keeps its name when backups have stopped (the mockup said "Not found"), so the user knows which one to choose.
- "Restore from backup" is offered on the Backup screen while the app holds only starter or just-restored data, with or without a chosen folder.
- A failed restore also offers "Older backups".
- A link to a deleted row would stop a backup. No delete in the app leaves one, and the user's real data has none. Cost: a careless delete in a later slice would show up there.
- One line outside the plan, in `WorkoutCardController.start`: it kept the test run from crashing at random. No effect in the app.
- After a restore that broke off, Muse gets nothing until it is settled (`MuseConnector`).

## Installing

Installed on 2026-12-29 from 14e1ee9 with `renew.py renew --this-branch`. The signing lasts until **Tue 5 Jan 2027, 12:21 India time**; renew before then.
