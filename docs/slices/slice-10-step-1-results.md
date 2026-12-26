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
- **Low Power Mode holds uploads back.** With the battery at 14% and the mode on, 14 files written over 9 minutes stayed "uploading",
  with no error. Minutes after the user was asked to plug in and turn the mode off, all of them reached icloud.com (the likely cause,
  not isolated from the charger). A new empty folder did go up meanwhile, over the
  same Wi-Fi. So "saved" and "in iCloud" are two different states, and waiting for hours can be normal: warn only after days.

## Not tried

Access withdrawn in Settings, the folder deleted, iCloud full, a file that is only a placeholder on the phone, and a new phone.
