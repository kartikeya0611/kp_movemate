# Slice 10, step 1: does a picked iCloud Drive folder work?

**Yes.** Tried on the user's iPhone 13 on 2026-12-26 with a separate throwaway app ("Backup Test", same free signing, no iCloud
entitlement) and made-up 320 KB files. The Workout app and its data weren't touched. The times below are from the test app's own log.

| Check | Result |
|---|---|
| 1. Pick a folder in iCloud Drive and write there | Passed. Every write took under 0.2 s, and reading back gave the same bytes |
| 2a. Write after a force-quit, without asking again | Passed |
| 2b. Write after an iPhone restart, without asking again | Passed (restarted 19:10, written 19:39 India time) |
| 3. Write after a renewal (new signing file, installed over itself) | Passed (new expiry date seen by the app; folder picked once only) |
| 4. The file reaches iCloud | Passed. Seen at icloud.com by the user: the first 7 within a minute or so, the later ones once Low Power Mode was off (below) |
| 5. Airplane mode: write works, upload follows | Passed. Uploaded within about 40 s of being back online |
| Extra: write as the phone locks or the app is left | Passed, 3 of 3 |

2b and 3 were proved by the same launch: the first one after both the restart and the renewal.

## Learned for the design

- The saved bookmark never went stale, but the app must still handle it.
- `ubiquitousItemIsUploadedKey`, `ubiquitousItemIsUploadingKey` and `ubiquitousItemUploadingErrorKey` all work for a picked folder.
- Being offline shows up as an upload error (`NSCocoaErrorDomain` 4355, then `NSFileProviderErrorDomain` -1004) and clears by itself.
  It must not be shown as "backups stopped".
- **In Low Power Mode, uploads can wait, with no error.** They don't always: in task 6 (below) they took seconds with the mode on.
  Here, 14 files written over 9 minutes stayed "uploading" until the user was asked to turn the mode off; then they reached icloud.com.
  Files written a few minutes later waited again, and the app then measured the mode as on (`isLowPowerModeEnabled`). Not a controlled
  test: the mode wasn't measured during the first wait or while files went up, so something else may have held them up.
- So "saved" and "in iCloud" are two different states, and a wait can be normal: warn only after days.
- Changes made at icloud.com can also reach the phone late: files the user deleted there were still listed on the phone.
- The app can delete its files from the folder (28 to 0, still 0 after reopening), which keeping only the newest backups needs.

## Not tried in step 1

Access withdrawn in Settings, the folder deleted, iCloud full, a file that is only a placeholder on the phone, and a new phone.
Most of these were tried in task 6, below.

The test app was removed from the iPhone and its files deleted on 2026-12-26. None of its code is in the repo.

# Task 6: the real folder

Tried on the user's iPhone 13 (iOS 27.0.1) on 2026-12-29 with the app's own folder code (`App/Backup/PickedBackupFolder.swift`)
inside the throwaway app, and made-up 320 KB files.

| Tried | Result |
|---|---|
| Write, list, read, remove | Passed, about 10 to 80 ms each. A second write under the same name is refused (Cocoa 516) |
| Upload | Seen as uploaded within seconds, with Low Power Mode on the whole time |
| A file taken off the phone | Listed under its real name, still "uploaded", 0 bytes on the phone. Listing doesn't download it. Reading does, in 1.5 s, with the same bytes |
| Airplane mode | Listing and writing work, and so does reading a file on the phone. A new file is "waiting" (Cocoa 4355). Reading a file that isn't on the phone fails within a second (`NSFileProviderErrorDomain` -1004): "offline" |
| Access switched off in Settings | The bookmark no longer finds the folder (Cocoa 257). The app then disappears from Settings > Files & Folders, so access can't be switched on again there. Choosing the folder again works at once |
| Folder in Recently Deleted | The bookmark follows it there and it can still be opened, but both signs show where it is: the system's own answer, and ".Trash" in its path. Every call says "folder missing" |
| Folder deleted for good (a subfolder, deleted by the test app) | The bookmark finds nothing (`NSFileProviderErrorDomain` -1005): "folder missing" |
| Folder only on the phone (the test app's own) | Listing works, writing is refused: "not in iCloud Drive" |

## Learned for the code

- Cocoa 257 and 513 about the folder itself now mean "access withdrawn". The first version called them "something went wrong". Corrected
  after the trial, and checked on the Mac only.
- The message for withdrawn access has to say "choose the folder again", never "switch it on in Settings".
- The listing alone is enough to know what is in iCloud, also for files that aren't on the phone.

## Not tried in task 6

iCloud full, iCloud Drive off or signed out, a folder under "On My iPhone" chosen in the picker, a folder recovered from Recently Deleted,
a call that never comes back, and a new phone.

The test app was removed from the iPhone. None of its code is in the repo.
