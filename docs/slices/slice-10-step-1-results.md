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
- **In Low Power Mode, uploads wait, with no error.** 14 files written over 9 minutes stayed "uploading" until the user was asked to turn the
  mode off; then they reached icloud.com. Files written a few minutes later waited again, and the app then measured the mode as on
  (`isLowPowerModeEnabled`). Strong evidence, not a controlled test: the mode wasn't measured during the first wait or while files went up.
- So "saved" and "in iCloud" are two different states, and a wait can be normal: warn only after days.
- Changes made at icloud.com can also reach the phone late: files the user deleted there were still listed on the phone.
- The app can delete its files from the folder (28 to 0, still 0 after reopening), which keeping only the newest backups needs.

## Not tried

Access withdrawn in Settings, the folder deleted, iCloud full, a file that is only a placeholder on the phone, and a new phone.

The test app was removed from the iPhone and its files deleted on 2026-12-26. None of its code is in the repo.
