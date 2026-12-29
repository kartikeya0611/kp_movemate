# Slice 10: Cloud Backup and Restore Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The app saves full backups by itself to a folder in iCloud Drive, and a new or reinstalled app restores everything exactly.

**Architecture:** WorkoutCore holds everything that can lose data: the format, reading, checking, restoring, proving, keeping and removing files, the schedule and what is remembered. It talks to files through a `BackupFolder` protocol. The app adds the real folder, a controller that follows saves and the app's opening and leaving, and the screens.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, CryptoKit, `NSFileCoordinator`, Swift Testing, XCTest.

**Spec:** `docs/superpowers/specs/2026-12-28-slice-10-backup-design.md` (approved). Trial: `docs/slices/slice-10-step-1-results.md`. Mockups: `.superpowers/brainstorm/33264-1798482088/content/backup-screens-v2.html` (git-ignored; the entry is option B, History).

## Global Constraints

- iOS 27.0, Apple frameworks only, $0. **No data-model change, no entitlement, no change to `project.yml`, `inbox/` or `Watch/`.** If Xcode asks for an iCloud capability, stop.
- **Every save and delete in the app's store is on the main actor.** Only a temporary in-memory store may be used off it.
- **An existing backup file is never overwritten.** Only files with this installation's own mark are ever removed.
- Finishing a workout never waits for a backup and never shows its error. No alerts or notifications about backups.
- Never in a backup: the inbox address or key, unfinished workouts.
- Logs hold no names, notes, numbers or file contents: only the kind of step, counts and error codes.
- **The repo is public:** made-up data only. Tests, UI tests and previews never use a real picked folder.
- **Never delete the app from the iPhone and never restore over the user's data.** The iPhone is used only in tasks 6 and 11, with the user.
- Texts are exactly as quoted here. Dates on screen through `MuseText.moment` / `MuseText.day`.
- After adding a file under `App/` or `UITests/` run `xcodegen`; never edit the `.pbxproj`.
- Package tests: `cd Packages/WorkoutCore && swift test` (845 passing at the start). Compile check: `set -o pipefail; xcodebuild build-for-testing -project Workout.xcodeproj -scheme Workout -destination 'generic/platform=iOS Simulator' | xcbeautify --quiet` (no new warnings). Simulators only for a named check; shut down straight after.
- Look Apple APIs up with `DocumentationSearch`. Skills: swiftdata-pro, swift-concurrency-pro, swiftui-pro, swift-testing-pro.
- Commit after every task, with the session's attribution line.

## Review Focus

1. **iCloud never takes the files, and the user trains every day:** each new backup must not restart the 3 days; the warning comes 3 days after the first file that is still waiting. (Task 5)
2. **The iPhone's clock was wrong or was set back:** the file just written looks old but is never the one removed. (Task 4)
3. **A note holds quotes, emoji, line breaks or the text `"data":`:** it comes back unchanged and the file still reads. (Task 1)
4. **The user chooses another folder although nothing changed:** a full backup is written there at once; the old folder is left alone. (Task 5)
5. **The user renamed or duplicated a backup in Files:** the app never removes it, and can still restore it if no other backup is there. (Tasks 4 and 7)

## File Structure

All in `Packages/WorkoutCore/Sources/WorkoutCore/Backup/` unless a path is given.

| File | Responsibility |
|---|---|
| `BackupData.swift`, `BackupDate.swift` | One plain row type per model; exact dates |
| `BackupFile.swift` | Bytes ↔ data, checksum, all checks |
| `BackupReader.swift` | Store → `BackupData`, consistent, in slices |
| `BackupRestorer.swift` | `BackupData` → store in one save; the proof |
| `BackupName.swift`, `BackupRetention.swift` | File names; what may be removed |
| `BackupFolder.swift` | The protocol, `UploadState`, `BackupProblem` |
| `BackupMemory.swift` | What survives a restart (`UserDefaults`) |
| `BackupRunner.swift` | One whole backup, refreshing the state, removing old files |
| `BackupSchedule.swift` | When to back up (no timers, no side effects) |
| `BackupStatus.swift` | What the screens and the Plan line say |
| `RestoreFinder.swift`, `RestoreSession.swift` | Finding a usable backup; restoring, cut-offs, Start new |
| `App/Backup/PickedBackupFolder.swift` | The real folder |
| `App/Backup/BackupController.swift`, `FakeBackupFolder.swift` (`#if DEBUG`) | Wiring; UI tests' folder |
| `App/Backup/BackupView.swift`, `BackupPlanLine.swift`, `WelcomeView.swift`, `RestoreView.swift` | Screens |

---

### Task 1: The file format

**Files:** Create `BackupData.swift`, `BackupDate.swift`, `BackupFile.swift`; tests `BackupFileTests.swift`, `Fixtures/backup-v1.json`

**Produces:**

```swift
public struct BackupData: Codable, Equatable, Sendable {
    var exercises: [ExerciseRow]; var planDays: [PlanDayRow]; var planExercises: [PlanExerciseRow]
    var workouts: [WorkoutRow]; var workoutExercises: [WorkoutExerciseRow]
    var workoutSets: [WorkoutSetRow]; var bodyMetrics: [BodyMetricRow]
    var counts: BackupCounts { get }
    func sorted() -> BackupData                 // every list by id
}
// Each row has the model's stored properties under the same names and types. Links are ids under the model's
// property name: PlanExerciseRow.planDay/.exercise, WorkoutRow.planDay, WorkoutExerciseRow.workout/.exercise,
// WorkoutSetRow.workout/.workoutExercise/.exercise, all `UUID?`.
public struct BackupCounts: Codable, Equatable, Sendable { public var workouts, planDays, bodyMetrics: Int }
public struct BackupHeader: Codable, Equatable, Sendable {
    var format: String; var version: Int; public var createdAt: Date
    var appVersion, install: String; public var counts: BackupCounts; public var checksum: String }
public enum BackupFileError: Error, Equatable, Sendable { case notABackup, newerVersion, damaged; public var message: String { get } }
public struct EncodedBackup: Sendable { public let bytes: Data; public let header: BackupHeader }
public enum BackupFile {
    static let format = "workout-backup"; static let version = 1
    static func encode(_ data: BackupData, createdAt: Date, appVersion: String, install: String) throws -> EncodedBackup
    static func checksum(of data: BackupData) throws -> String
    static func read(_ bytes: Data) throws(BackupFileError) -> (header: BackupHeader, data: BackupData) }
enum BackupDate { static func text(_ date: Date) -> String; static func date(_ text: String) -> Date? }
```

Decisions:
- File = `{"header":<one line>,` + `\n"data":` + data bytes + `}`. `read` splits at the **first** `\n"data":` and drops the last `}`; the checksum is SHA-256 (lowercase hex) of the bytes between. Encoder: `.sortedKeys`, `.withoutEscapingSlashes`; `encode` sorts the rows first.
- `BackupDate`: UTC `2026-12-28T14:10:05Z`, or nine decimals when the seconds aren't whole. Work with `timeIntervalSinceReferenceDate`: format whole seconds and fraction apart, and add them again when reading, so the same `Double` comes back.
- Messages: `notABackup` "This isn't a backup from this app."; `newerVersion` "This backup was made by a newer version of the app. Update the app first."; `damaged` "This backup is damaged."
- Order of checks as in the spec, "Checking a file". A cut-off file is `damaged` if its header reads, otherwise `notABackup`.

- [ ] **Step 1: Failing tests**, with a helper `makeBackupData()` that fills every field with a distinct made-up value:
  - `roundTrip`: `read(encode(x)).data == x.sorted()`; encoding rows in another order gives the same checksum
  - `dates`: for 10,000 seeded random dates between 1970 and 2100, whole seconds, one day before 2001, and `Date.now`: `BackupDate.date(BackupDate.text(d)) == d`; `BackupDate.text(Date(timeIntervalSinceReferenceDate: 0)) == "2001-01-01T00:00:00Z"`
  - **Review Focus 3** `awkwardText`: notes with `"`, `\`, 🏋️, a line break and `\n"data":` come back unchanged
  - `isPlainJSON`: `JSONSerialization` reads the whole file, with keys `header` and `data`
  - `refused`, one case each: empty, `{}`, a Muse plan file → `notABackup`; version 2 → `newerVersion`, also when its data has an unknown shape; every cut of the file after the header at 20 places, one changed digit in the data, changed counts → `damaged`
  - `badLinks` (checksum valid): duplicate id in each of the seven lists, a link to a missing row for each of the eight links, an unknown set type → `damaged`
  - `fixture`: `Fixtures/backup-v1.json` reads and equals values written out in the test
- [ ] **Step 2:** `swift test --filter BackupFileTests` → fails to compile.
- [ ] **Step 3:** Implement. Make the fixture once with `encode`, with a comment in the test: never regenerate it.
- [ ] **Step 4:** Same command → PASS. **Step 5:** Commit "Slice 10: backup file format".

---

### Task 2: Reading the store

**Files:** Create `BackupReader.swift`; test `BackupReaderTests.swift`

**Consumes:** Task 1. **Produces:**

```swift
public struct BackupReader: Sendable {
    public init(modelContainer: ModelContainer)
    @concurrent public func read() async throws -> BackupData
    /// Everything in one go, for the proof, restoring and launch. Must run where `context` belongs.
    static func readAll(in context: ModelContext) throws -> BackupData
}
```

Decisions: slices as in `MuseExporter` (read its header comment first): ids first, then 2 workouts per slice, with their slots and sets; library, plan and body are one slice each. Rows without a parent (a set with neither workout nor slot, a slot without a workout, a plan row without a day) are fetched too. Left out: unfinished workouts and every slot or set belonging to one. `read()` counts `ModelContext.didSave` for this container during the read; if one came between the first and last slice it starts over, and after 3 tries calls `readAll` in one main-actor slice. Reading saves nothing.

- [ ] **Step 1: Failing tests:** `everyField` (a store built from `makeBackupData()` reads back equal; build it by hand in the test, not with the restorer); `readAllMatchesRead`; `unfinishedLeftOut` with its slots, sets and no dangling link, while its exercise stays; `rowsWithoutParents` are kept; `saveInTheMiddle`: a workout and its plan day deleted between two slices → the result has neither and passes `BackupFile.read(encode(…))`; `saveInEverySlice` → still ends, consistent; `nothingSaved`: no context has changes afterwards.
- [ ] **Step 2:** `swift test --filter BackupReaderTests` → FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit "Slice 10: read the store for a backup".

---

### Task 3: Restoring and the proof

**Files:** Create `BackupRestorer.swift`; tests `BackupRestorerTests.swift`, `BackupCompletenessTests.swift`

**Consumes:** Tasks 1, 2. **Produces:**

```swift
enum BackupRestorer {
    /// Replaces everything in the store with `data` in one save. On any error the store is as it was.
    static func replaceAll(in context: ModelContext, with data: BackupData) throws
    static func removeAll(in context: ModelContext) throws        // one save, or nothing
    /// Restores into a temporary in-memory store off the main actor and compares. False: a difference.
    @concurrent static func proves(_ data: BackupData) async throws -> Bool }
```

Decisions: pending edits are saved first, as `PlanEditor.saveOrRollback` does. Load all rows and their relationships before the first change: SwiftData stops the app in `rollback()` otherwise (see the comment in `PlanPicture.write`). Delete object by object, not with the batch delete, so `rollback()` covers it. Set `Workout.planDay` from the workout's side.

- [ ] **Step 1: Failing tests:**
  - `intoEmpty`, `overStarterData` (seeded with `plan.json`), `twice` (same backup again, then another one): `readAll == data.sorted()`; number of rows of each model is the backup's
  - `everyLink`: from `Exercise`, `PlanDay` and `Workout`, the relationships lead to the right objects, also after reopening a store on disk
  - `failingSave` (read-only store on disk, as in the existing tests) → throws, and `readAll` equals what was there before
  - `proves`: true for `makeBackupData()`
  - `completeness`: for each entity in `Schema(versionedSchema: WorkoutSchemaV2.self)`, the names of its stored attributes and relationships equal the coding keys of its row type, apart from a written-out list of the list-side relationships (`PlanDay.exercises`, `Workout.sets`, `Workout.exercises`, `WorkoutExercise.sets`). Seven entities exactly. Prove once by hand that it fails when a key is taken away
- [ ] **Step 2:** `swift test --filter "BackupRestorerTests|BackupCompletenessTests"` → FAIL. **Step 3:** Implement. **Step 4:** PASS, then the whole package. **Step 5:** Commit "Slice 10: restore a backup, and prove one".

---

### Task 4: Names, and what may be removed

**Files:** Create `BackupName.swift`, `BackupFolder.swift`, `BackupRetention.swift`; tests `BackupRetentionTests.swift`

**Produces:**

```swift
public enum BackupKind: String, Codable, Sendable { case finished, changes, manual }
public struct BackupName: Equatable, Sendable {
    public var date: Date; public var workouts: Int; public var kind: BackupKind; public var install: String
    public init?(fileName: String); public var fileName: String { get } }   // whole seconds, UTC
public enum UploadState: Codable, Equatable, Sendable { case uploaded, waiting, iCloudFull, unknown }
public struct StoredFile: Equatable, Sendable { public var fileName: String; public var upload: UploadState }
public enum BackupProblem: Error, Codable, Equatable, Sendable {
    case folderMissing, accessWithdrawn, notInICloudDrive, iCloudOff, iCloudFull, phoneFull, offline, proofFailed, other(String) }
public protocol BackupFolder: Sendable {
    /// All .json files. `StoredFile.fileName` is the real name, also of a file not yet on the phone.
    func files() async throws(BackupProblem) -> [StoredFile]
    /// Never replaces a file. Reads it back and compares.
    func write(_ bytes: Data, as fileName: String) async throws(BackupProblem)
    /// Downloads first if needed.
    func read(_ fileName: String) async throws(BackupProblem) -> Data
    func remove(_ fileName: String) async throws(BackupProblem) }
enum BackupRetention {
    static let kept = 30
    static func removable(_ files: [StoredFile], install: String, last: String?, replaceable: Set<String>) -> [String] }
```

File name: `Workout backup 2026-12-28 14.10.05Z - 48 workouts - finished - 3f9a2c1b.json` (also "1 workouts"); `install` is 8 lowercase hex digits. Anything else doesn't parse.

`removable` looks only at files that parse, carry `install` and are `.uploaded`, newest first. It returns those after the 30th, and any in `replaceable` with a newer one before it. Never `last`, and never the newest of those with the most workouts.

- [ ] **Step 1: Failing tests:** `nameRoundTrip` with the exact name above; `keepsThirty`: 35 uploaded → the 5 oldest; `nothingWhileWaiting`: 100 files `.waiting`, `.iCloudFull` or `.unknown` → none; 30 uploaded + 5 waiting → none; `otherInstallations`: 30 files of another mark plus 40 own → only own; `fullestStays`: an old file with 48 workouts, then 40 with 2 → it stays; `replaceable`: goes only if a newer own file is uploaded; **Review Focus 2** `clockSetBack`: `last` has the oldest date of 35 → not returned; **Review Focus 5** `renamed`: "… 2.json", "My backup.json" → never returned.
- [ ] **Step 2:** `swift test --filter BackupRetentionTests` → FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit "Slice 10: backup names and the keep-30 rule".

---

### Task 5: Making a backup: memory, runner, schedule, status

**Files:** Create `BackupMemory.swift`, `BackupRunner.swift`, `BackupSchedule.swift`, `BackupStatus.swift`; tests `BackupRunnerTests.swift`, `BackupScheduleTests.swift`, `BackupStatusTests.swift`, `MemoryBackupFolder.swift` (a fake with settable problems, upload states and a log of calls)

**Consumes:** Tasks 1–4. **Produces:**

```swift
public struct LastBackup: Codable, Equatable, Sendable {
    public var fileName: String; public var date: Date; public var checksum: String
    public var counts: BackupCounts; public var kind: BackupKind; public var upload: UploadState }
@MainActor public final class BackupMemory {            // UserDefaults, like MuseMemory; keys start with "backup"
    public init(defaults: UserDefaults)
    public var bookmark: Data?; public var folderName: String?
    public var install: String { get }                  // made on first use
    public func renewInstall()
    public var last: LastBackup?; public var hasChanges: Bool; public var finishedCount: Int?
    public var problem: BackupProblem?; public var failingSince: Date?; public var waitingSince: Date?
    public var replaceable: Set<String>
    public var untouchedChecksum: String?               // of the starter or just restored data
    public var noFolderSince: Date?                     // restored from a folder outside iCloud Drive
    public var startIsChosen: Bool; public var restore: RestoreRecord?   // Task 7
    public func folderChosen(bookmark: Data, name: String)               // forgets last, problem, all dates and `replaceable`
}
@MainActor public final class BackupRunner {
    public init(container: ModelContainer, memory: BackupMemory, appVersion: String)
    public var folder: (any BackupFolder)?
    public enum Outcome: Equatable, Sendable { case written, upToDate, failed }
    public func run(_ kind: BackupKind, now: Date) async -> Outcome
    public func refresh(now: Date) async                                 // upload state, missing file
    public func removeOldFiles() async }
public struct BackupSchedule: Sendable {
    public init()
    public mutating func opened(needsBackup: Bool, isHeldBack: Bool) -> BackupKind?
    public mutating func saved(finishedRose: Bool, isHeldBack: Bool) -> BackupKind?
    public mutating func left(hasChanges: Bool, isHeldBack: Bool, workoutIsEnding: Bool) -> (start: BackupKind?, needsBackgroundTime: Bool)
    public mutating func workoutEndingIsOver() -> Bool                   // true: give the time back
    public mutating func manual() -> BackupKind?
    public mutating func ended(succeeded: Bool, hasChanges: Bool, isHeldBack: Bool) -> (next: BackupKind?, isIdle: Bool)
    public static func isHeldBack(unfinishedSince: Date?, now: Date) -> Bool }   // under 12 hours
public struct BackupStatus: Equatable, Sendable {
    public enum Upload: Equatable, Sendable { case uploaded, waiting(reason: String?) }
    public var folderName: String?                      // nil: not set up
    public var lastBackup: String; public var upload: Upload?   // nil without a backup
    public var problem: (title: String, advice: String)?         // as a small Equatable struct
    public var offersFolder: Bool }
public enum BackupNotice: Equatable, Sendable { case stopped, notReachingICloud
    public init?(failingSince: Date?, waitingSince: Date?, noFolderSince: Date?, now: Date)
    public var text: String; public var action: String }
```

`run`, in order: clear `hasChanges` **before** reading and set it again if anything fails; read; checksum. Automatic and equal to `untouchedChecksum` → `.upToDate`, nothing written. Equal to `last.checksum` and that file is in the folder → `.upToDate`; for `manual` that file is proved again first. Otherwise write a new name (one second later while the name is taken), then for `manual` and the first in a folder read it from the folder, check it and call `proves`. Then: set `last`; clear `problem`, `failingSince`; if the previous backup was `changes` on the same local day, this one is too and no count is lower, add its name to `replaceable`; `removeOldFiles()`. A failure sets `problem` and, if nil, `failingSince`. `waitingSince` is set by a success if nil and cleared only when `last` is seen uploaded. A proof that fails leaves the file and counts as `proofFailed`.

`refresh`: `last` not among the files → `hasChanges = true` and `last.checksum` no longer suppresses a new file; upload `.iCloudFull` → `problem = .iCloudFull`, cleared once uploaded.

Status texts:

| When | Text |
|---|---|
| Rows | "Last backup" · `MuseText.moment`, or "Not yet"; "In iCloud" · "Yes" / "Waiting"; "Folder" · its name |
| Reason under "Waiting" | "Low Power Mode is on", else "No internet", else none |
| Problem title | "No backup since 20 Dec" (`MuseText.day` of `last`, lowercase for today and yesterday), or "No backup yet" |
| `folderMissing` | "The folder can't be found. Choose it again." |
| `accessWithdrawn` | "The app may not open the folder any more. Choose it again." |
| `notInICloudDrive` | "Choose a folder in iCloud Drive. One on the iPhone would be lost with it." |
| `iCloudOff` | "iCloud Drive is off. Turn it on in Settings, under your name." |
| `iCloudFull` | "Your iCloud storage is full. The backup is only on this iPhone." |
| `phoneFull` | "The iPhone has no space left." |
| `proofFailed` | "The backup didn't match your data. The app will try again." |
| `offline`, `other` | "Something went wrong. The app will try again." |
| Notice | `.stopped`: "Backups have stopped", "Fix"; `.notReachingICloud`: "Backups aren't reaching iCloud", "See" |

**Choose folder** is offered for the first three. The notice comes at 3 × 24 hours; `.stopped` wins; `noFolderSince` counts as stopped.

- [ ] **Step 1: Failing tests.** Runner: first backup writes one valid file and proves it; unchanged data writes nothing; `last` file gone → written again; **Review Focus 4** a new folder with unchanged data gets a file and the old folder no call; a save during `run` leaves `hasChanges` true; each problem sets `failingSince` once and a later success clears it; untouched data: automatic writes nothing, manual writes; a second `changes` the same day replaces the first only after its upload, and not if a body weight was deleted; a broken `write` never leads to `remove`; the name is never taken twice. **Review Focus 1** 5 daily backups all waiting: `waitingSince` is the first one's date, the notice is there on day 4 and gone after the last is uploaded. Good backups survive: a new installation in a folder with 30 foreign files, 100 backups → all 30 still there.
  Schedule: Finish → `.finished` at once; other change → only on leaving; both while held back → nothing, then `.finished` when it ends; left with Finish pending → background time, then `.finished` on the save, idle only after `ended`; change during a backup → another after it; failure → not again before the next opening; 11:59 held back, 12:00 not; `manual` works while held back and not while one runs.
  Status: one test per row of the table, with fixed `now`, calendar and locale.
- [ ] **Step 2:** `swift test --filter "BackupRunner|BackupSchedule|BackupStatus"` → FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit "Slice 10: make backups by themselves".

---

### Task 6: The real folder, tried on the iPhone

**Files:** Create `App/Backup/PickedBackupFolder.swift`; update `docs/slices/slice-10-step-1-results.md`

**Consumes:** `BackupFolder`. **Produces:**

```swift
struct PickedBackupFolder: BackupFolder {
    init(bookmark: Data, onNewBookmark: @escaping @Sendable (Data) -> Void)
    /// Reads what a folder from the picker is, and makes its bookmark.
    static func describe(_ url: URL) throws(BackupProblem) -> (bookmark: Data, name: String, isInICloudDrive: Bool) }
```

Decisions: every call resolves the bookmark, starts access, works inside `NSFileCoordinator` off the main actor, and stops access. `write` goes to a new name with `.withoutOverwriting`. `files()` and `write` throw `folderMissing` when the folder isn't there or is in Recently Deleted. Codes: `NSFileProviderError.insufficientQuota` and Cocoa 4354 → iCloud full; Cocoa 4355 and `NSFileProviderError.serverUnreachable` → offline (as an upload error: `.waiting`); `NSFileWriteOutOfSpaceError` → phone full; `startAccessing…` false → `accessWithdrawn`; the rest → `other("domain code")`. `read` can be cancelled.

- [ ] **Step 1:** Implement; compile check passes.
- [ ] **Step 2: Try it on the iPhone, with the user,** in a throwaway "Backup Test" app kept outside the repo that contains this file and made-up data. Write down what each does and which code comes: write, list, read, remove; folder moved to Recently Deleted; folder deleted completely; access switched off in Settings; a file taken off the phone (`evictUbiquitousItem`, or "Remove Download" in Files), then listed and read, online and in airplane mode; a folder under "On My iPhone".
- [ ] **Step 3:** Correct the code to what was seen. If a folder in Recently Deleted can't be recognised, or an undownloaded file can't be listed under its real name, stop and tell the user before Task 7.
- [ ] **Step 4:** Add the results to the step 1 document; remove the test app and its files. **Step 5:** Commit "Slice 10: the folder in iCloud Drive".

---

### Task 7: Restoring as a whole

**Files:** Create `RestoreFinder.swift`, `RestoreSession.swift`; modify `Muse/MuseMemory.swift`, `Watch/PhoneSync.swift`, `Import/LaunchSetup.swift`; tests `RestoreFinderTests.swift`, `RestoreSessionTests.swift`

**Consumes:** Tasks 1–5. **Produces:**

```swift
public struct RestoreCandidate: Sendable {
    public let fileName: String; public let header: BackupHeader; let data: BackupData
    public let lastWorkout: (title: String, date: Date)?
    public let skipped: [(date: Date?, message: String)]                 // newer ones that can't be used
    public let fullerDate: Date? }                                       // an older one with more workouts
public enum RestoreFinder {
    public static func backups(in files: [StoredFile]) -> [BackupName]   // newest first, for "Older backups"
    /// The newest usable one, or `fileName`. Nil: none usable; `skipped` says why. `.offline` is thrown.
    public static func find(_ fileName: String?, in folder: any BackupFolder)
        async throws(BackupProblem) -> (candidate: RestoreCandidate?, skipped: [(date: Date?, message: String)]) }
public struct RestoreRecord: Codable, Equatable, Sendable {
    var last: LastBackup; var bookmark: Data?; var folderName: String? } // nil: outside iCloud Drive
@MainActor public struct RestoreSession {
    public init(context: ModelContext, memory: BackupMemory, defaults: UserDefaults)
    public enum Launch: Equatable, Sendable { case ready, welcome, welcomeAfterCutOff }
    public func settleAtLaunch(now: Date) throws -> Launch               // first of all in WorkoutApp.init
    public func restore(_ candidate: RestoreCandidate, bookmark: Data?, folderName: String?, now: Date) async throws
    public func startNew() throws                                        // before LaunchSetup
    public func setupFinished() throws                                   // after LaunchSetup: notes untouchedChecksum
    public func canStillRestore() throws -> Bool }
extension MuseMemory { public func forgetPlanUpdates() }
extension PhoneSync { public func forgetWorkouts() }                     // keeps the revision, so the Watch follows
```

Decisions:
- `find`: names that parse, newest first; only if none does, every other `.json`, by the date in its header. It downloads one file at a time and stops at the first usable one. Usable: `BackupFile.read` and `proves`.
- `restore`: set `memory.restore` → `replaceAll` → `readAll` equals the data → settle → clear `memory.restore`. A throw in `replaceAll` clears the record and is passed on. A difference afterwards keeps the record and throws.
- Settle: `planSeededKey` and `historyLoadedKey` true; remove `ImportUndo.key`, the stored rest and the Watch's record; `forgetPlanUpdates()` (last update, unfinished step, question, problem and `lastSentFingerprint` go; connection, handled receipts and unreported results stay); `renewInstall()`; `last` = the restored file; `untouchedChecksum` = its checksum; `hasChanges` false; `startIsChosen` true; folder, or `noFolderSince = now`.
- `settleAtLaunch`: with a record: store checksum equals `record.last.checksum` → settle, `.ready`; else `.welcomeAfterCutOff`. Without: `.welcome` only if the store has no row at all and neither `planSeededKey` nor `startIsChosen` is set; else `.ready`.
- `startNew`: with a record, `removeAll` first; then clear the record and both setup flags, set `startIsChosen`.
- `canStillRestore`: the store's checksum equals `untouchedChecksum` and no workout is unfinished.

- [ ] **Step 1: Failing tests:**
  - Finder: newest first; a damaged newest is skipped with its date and message; newer version skipped with its own; none usable; `fullerDate`; offline thrown; only the files needed are read; **Review Focus 5** a renamed file is found when no other is there
  - `restoreIntoNewApp`: everything equal, plan present once, `LaunchSetup` afterwards adds nothing, import Undo and Muse Undo gone, the inbox checklist (`MuseExporter.checklist`) lists the same workout ids and fingerprints as before
  - `cutOff`: run `restore` with `InMemoryDefaults.onWrite` recording a copy of the defaults and the store's state at every write; for each copy `settleAtLaunch` gives `.ready` with the whole backup, or a Welcome from which both `restore` and `startNew` + `LaunchSetup` end well
  - `failingSave`: old data there, no record left; `existingUser`: a store with `planSeededKey` set → `.ready`, also when every workout was deleted
  - `wrongBackup`: restore A, `canStillRestore` true, restore B → exactly B; after a body weight is added → false; after Start new → true until something changes
- [ ] **Step 2:** `swift test --filter "RestoreFinder|RestoreSession"` → FAIL. **Step 3:** Implement. **Step 4:** Whole package → PASS. **Step 5:** Commit "Slice 10: restore in a new app, safe at every step".

---

### Task 8: The controller

**Files:** Create `App/Backup/BackupController.swift`, `App/Backup/FakeBackupFolder.swift`; modify `App/WorkoutApp.swift`, `App/RootView.swift`, `App/Workout/AppState.swift`, `App/Logger+App.swift`, `App/StoreErrorView.swift`

**Produces:** `@Observable @MainActor final class BackupController` with `status: BackupStatus`, `notice: BackupNotice?`, `isRunning`, `canRestore`; `appBecameActive()`, `appLeft()`, `workoutEndingIsOver()`, `chooseFolder(_ url: URL) async`, `backUpNow() async`, `refresh() async`. `AppState.launch: RestoreSession.Launch`, `AppState.isRestoring` (part of `isQuiet`; `openImport` holds the file while it, or a Welcome, is up).

Decisions:
- In `WorkoutApp.init` `settleAtLaunch` comes right after the store opens, before `settleMusePlan`, the rest, the card, the Watch link and Muse. If it throws: `.welcomeAfterCutOff` when a record exists, else `.ready`.
- The controller follows the pattern of `MuseConnector`: observes `didSave` on the main context; finished count by `fetchCount`; asks for its **own** background task before starting, ends it when idle. `RootView` calls it beside the connector's calls, only once set up. Upload state is looked at again 5, 30 and 120 seconds after a backup while the app is open.
- No controller in previews and UI tests, except with `-uiTestBackup`, which uses `FakeBackupFolder`; there "Choose folder" picks the fake without Apple's picker. `-uiTestBackupStopped`: its folder is missing, since 4 days. `-uiTestWelcome`: starts at Welcome, with two made-up backups in the fake, the newest damaged.
- `StoreErrorView` gets "Your backups in iCloud Drive are not affected." when a folder was set up.
- One log line per step, for example `backup finished: 48 workouts, proof ok`.

- [ ] **Step 1:** Implement; compile check and package tests pass. **Step 2:** Check by reading: no path lets a backup error reach `appState.report`, and Finish awaits nothing. **Step 3:** Commit "Slice 10: back up after a workout and on leaving".

---

### Task 9: The Backup screen, the button and the Plan line

**Files:** Create `App/Backup/BackupView.swift`, `BackupPlanLine.swift`; modify `App/History/HistoryView.swift`, `HistoryList.swift`, `App/Plan/PlanHomeView.swift`, `App/Muse/MusePlanLine.swift`; test `UITests/BackupUITests.swift`

Decisions: History's path becomes `[HistoryRoute]` with `enum HistoryRoute: Hashable { case workout(Workout), backup }`; Finish still opens the workout. The toolbar button is the text "Backup". `MusePlanLine`'s look moves into a shared `PlanLine(text:action:open:)`; the backup line stands below Muse's. "Fix" switches to History with `[.backup]`. Before setup: title "Keep your workouts safe"; "The app saves a copy of your workouts, notes, plan and body measurements to a folder in iCloud Drive."; "Anyone who can open your iCloud Drive can read it."; "In the next screen, make a folder such as Workout Backups, then open it."; **Choose folder**. "Restore from backup" below, only while `canRestore`. The "Folder" row opens the picker, to change it. While a backup runs, "Back up now" reads "Backing up…" and is off; when nothing had changed it reads "Up to date" for 2 seconds. Colours, rows and large text as on the Muse and Progress screens; VoiceOver reads each row as one.

- [ ] **Step 1: Failing UI tests:** `testSetUpAndBackUp` (History → Backup → Choose folder → "Last backup" shows today; Back up now works); `testStoppedLine` (Plan shows "Backups have stopped" → Fix → the reason and Choose folder; choosing clears the line).
- [ ] **Step 2:** Implement, with a preview for each of the four states. **Step 3:** Run both on one iPhone 17e simulator → PASS, screenshots at the default and the largest text size compared with the mockups; shut it down. **Step 4:** Commit "Slice 10: Backup screen on History".

---

### Task 10: Welcome and Restore

**Files:** Create `App/Backup/WelcomeView.swift`, `RestoreView.swift`; modify `App/RootView.swift`; test `UITests/RestoreUITests.swift`

Decisions: `RootView` shows either the tabs or Welcome, so no tab holds a model while the store is replaced; `runLaunchSetup` runs only at `.ready` or after Start new, followed by `setupFinished()`. "Restore from backup" on the Backup screen sets `isRestoring` and shows the same flow with **Cancel** back to the tabs. Texts:
- Welcome: "Welcome", "Used Workout before? Bring everything back from your backup.", **Restore from backup**, **Start new**. After a cut-off, above it: "Restoring didn't finish. Your backup is unchanged, so you can try again."
- Looking: "Looking for backups…", refreshed every 3 seconds while the screen is open; "Not the date you expect? Give iCloud a few minutes." None: "No backup in this folder yet", with the same line and **Choose another folder**.
- Preview as in the mockup, rows "Newest backup" (or "Backup"), "Workouts", "Last workout", "Plan days", "Body weights". Skipped: "The backup from 26 Dec can't be used. This backup is damaged." Fuller: "The backup from 20 Dec has more workouts."
- The preview on screen isn't swapped by a refresh; a newer file adds the line "A newer backup has arrived." with **Show**.
- Offline: "No internet. The backup has to be downloaded first.", **Try again**. While restoring: "Restoring…", no buttons.
- Done: "Everything is back", "48 workouts, 5 plan days and 12 body weights." (singular forms right), "To use Muse, connect it again." (left out if connected), **Done**. Outside iCloud Drive, also **Choose backup folder**.

- [ ] **Step 1: Failing UI tests** with `-uiTestWelcome`: `testRestore` (the damaged one is named, the good one restored; History, Plan with each day once, body weight on Progress); `testStartNewThenRestore` (starter plan, then Backup → Restore from backup); `testCancel` changes nothing.
- [ ] **Step 2:** Implement with previews. **Step 3:** Run on one simulator → PASS; then all UI tests; shut it down. A failure of `testRefusedDayNameAsksAgain` alone is known: run it once more. **Step 4:** Commit "Slice 10: Welcome and restore".

---

### Task 11: On the iPhone, documents, hand-off

**Files:** Modify `README.md`, `CLAUDE.md`, `docs/spec.md`; create `docs/slices/slice-10-handoff.md`

- [ ] **Step 1:** Simulator check of a real first install: delete the app **in the simulator**, install, Welcome appears before anything loads, Start new gives the plan once; an earlier version (`main`) with made-up data updated to this one shows no Welcome and keeps everything.
- [ ] **Step 2:** Whole-branch review by a fresh reviewer: "How could this lose the user's data?" Fix what it finds.
- [ ] **Step 3:** README: "Backup" (set up, what is saved, who can read it, Low Power Mode, a warning that backups aren't there until the folder is chosen); "Moving to a new phone" (install, restore, then connect Muse); correct "After reinstalling the app"; "Manual test — slice 10" with every iPhone check of the spec. `CLAUDE.md` "Local-first" and `docs/spec.md`: the third exception.
- [ ] **Step 4:** Ask the user, then install with the skill `renewing-the-iphone-app` (`renew --this-branch`), over the existing app. With the user: choose the folder; the log says `proof ok` with their number of workouts; finish a workout and lock at once → a new file; take the folder away → the reason shows, everything else works.
- [ ] **Step 5:** Hand-off as in slice 8: what shipped, checked, not checked, known limits, rulings. All package, UI and inbox tests pass; note the numbers.
- [ ] **Step 6:** Commit. Then `superpowers:finishing-a-development-branch`: merge to `main`; ask before pushing.
