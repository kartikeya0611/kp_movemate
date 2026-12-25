# Slice 8: Direct Muse Connector Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Muse reads the user's workouts, plan and body measurements from a private inbox, and plans it sends are applied in the app automatically, with Undo.

**Architecture:** One Cloudflare Worker with a D1 database has two doors: `/app/*` for the iPhone and `/mcp` for Muse, each with its own key. The phone is the master copy: it sends a list of fingerprints, then only the items the inbox lacks. WorkoutCore holds the export, sync and plan logic; the app adds the network, Keychain, triggers and screens.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, CryptoKit, URLSession, Keychain, Swift Testing, XCTest; plain JavaScript on Cloudflare Workers + D1; Node's built-in `node:test` and `node:sqlite` for the inbox tests.

**Spec:** `docs/superpowers/specs/2026-12-26-slice-8-muse-connector-design.md` (approved). Screens: `.superpowers/brainstorm/41706-1798233564/content/muse-connector.html` (git-ignored mockup; the Plan tab uses version B). MCP reference: `inbox/spike/worker.js`.

## Global Constraints

- iOS 27.0. Apple frameworks only in the app; no npm packages in the inbox. $0. **No data-model change.** Watch embedding stays off.
- The app works fully offline and with the connector off. No network problem ever shows an alert or blocks a screen.
- **The repo is public.** No real key, inbox address, account id or personal number in code, tests, docs, logs or commits. Tests use made-up data, `https://inbox.example` and keys such as `app-key-for-tests-0000000000000000`.
- Neither side logs keys, addresses, workouts, plans or measurements.
- Names are matched as `NameKey.key` does: trimmed, lowercased. The Worker does the same.
- **Limits for plans from Muse, the same on both sides:** format `version` 1; 1–14 days (0 allowed only when `removeDays` isn't empty); 1–30 exercises a day; names 1–100 characters after trimming; notes and each form cue up to 1,000; sets 1–20; reps null or 1–200, low ≤ high; rest (row and library) 0–1,800 s; no day name twice; no day in both `planDays` and `removeDays`; 200 KB in all. Pasted files keep today's rules.
- UI tests and previews never create a real connector. Weights in kg; reps are integers.
- After adding a file under `App/` or `UITests/` run `xcodegen`; never edit the `.pbxproj`.
- **Don't boot a simulator** without a time agreed with the user. Compile check: `set -o pipefail; xcodebuild build-for-testing -project Workout.xcodeproj -scheme Workout -destination 'generic/platform=iOS Simulator' | xcbeautify --quiet` (succeeds, no new warnings).
- Package tests: `cd Packages/WorkoutCore && swift test` (646 passing at the start). Inbox tests: `node --test inbox/` from the repo root.
- Check Apple APIs with `DocumentationSearch`, Cloudflare with Context7. Skills: swift-concurrency-pro, swiftdata-pro, swiftui-pro, swift-testing-pro.
- Commit messages end with the session's attribution line.

## Review Focus

1. **A malformed or half-received checklist reaches the inbox:** it is refused and nothing is deleted. Only a well-formed empty list empties the inbox. (Task 1)
2. **Muse writes a known exercise or day with other capitals, spaces or an emoji in a note:** it matches the existing one and nothing is duplicated or garbled. (Tasks 2, 4)
3. **A workout was logged from a day or exercise that Muse added, then the update is undone:** the workout keeps its title, sets and exercise. (Task 4)
4. **The address is pasted with spaces, a trailing slash or `/mcp`, or the key with a line break or "Bearer " in front:** it is cleaned up and works; `http://` is refused with a plain message. (Task 5)
5. **The app is deleted and installed again:** the Keychain may still hold the old address and key, but nothing is sent until the user connects again. (Task 6)

## File Structure

| File | Responsibility |
|---|---|
| `inbox/worker.js` | The whole inbox, pasteable into Cloudflare's editor |
| `inbox/worker.test.js`, `inbox/fake-d1.js` | Tests, and D1's small API on top of `node:sqlite` |
| `Packages/WorkoutCore/Sources/WorkoutCore/Muse/SharedData.swift` | The JSON shapes Muse reads, and fingerprints |
| `…/Muse/MuseExporter.swift` | Reads the store off the main thread and makes that JSON |
| `…/Muse/MusePlan.swift` | A plan from Muse: reading and limits |
| `…/Muse/PlanPicture.swift` | A copy of plan and library; taking and restoring it |
| `…/Muse/MusePlanUpdater.swift` | Applying waiting plans, removals, Undo |
| `…/Muse/MuseMemory.swift` | What must survive a restart (UserDefaults) |
| `…/Muse/InboxClient.swift` | Requests and answers, over a transport the app supplies |
| `…/Muse/MuseSync.swift` | One sync at a time |
| `…/Muse/InboxAddress.swift` | Cleaning up the pasted address and key |
| `App/Muse/InboxKeychain.swift`, `URLSessionInboxTransport.swift`, `MuseConnector.swift` | Keychain, network, and when to sync or apply |
| `App/Muse/MuseConnectionSection.swift`, `MuseAddressForm.swift`, `MusePlanLine.swift`, `PlanChangesSheet.swift` | Screens |
| `App/Muse/FakeInbox.swift` (`#if DEBUG`) | The UI test's inbox |

## The wire format (Tasks 1 and 5)

All requests are `POST` with JSON and `Authorization: Bearer <APP_KEY>`. `json` fields are strings holding JSON, stored exactly as sent.

```
/app/sync          → {"workouts":[{"id","fingerprint"}], "documents":{"plan":"<fp>","body":"<fp>"}}
                   ← {"needWorkouts":["id"], "needDocuments":["plan"], "plans":[{"receipt","receivedAt","json"}]}
/app/items         → {"workouts":[{"id","startedAt":1767600000,"fingerprint","json"}], "documents":[{"name","fingerprint","json"}]}
                   ← {"stored":3}
/app/plans/result  → {"receipt","status":"applied|unchanged|rejected|undone","detail":""}
                   ← {"ok":true}    (404 when the receipt is unknown)
```

`plans` lists only `waiting` ones, oldest first. `receivedAt` is ISO 8601 UTC.

---

### Task 1: The inbox and the app's door

**Files:** Create `inbox/worker.js`, `inbox/worker.test.js`, `inbox/fake-d1.js`

**Interfaces, produces:** `export default { fetch(request, env) }` with `env = { DB, APP_KEY, MUSE_KEY }`; the wire format above; helpers for Task 2: `json(value, status)`, `isKey(request, key)`, `ensureTables(db)`. `fake-d1.js` exports `makeD1()` with `prepare().bind().all()/first()/run()`, `batch()` (one transaction) and `exec()`.

Tables, created with `CREATE TABLE IF NOT EXISTS`:

```sql
workouts(id TEXT PRIMARY KEY, started_at INTEGER NOT NULL, fingerprint TEXT NOT NULL, json TEXT NOT NULL)
documents(name TEXT PRIMARY KEY, fingerprint TEXT NOT NULL, json TEXT NOT NULL)
plans(receipt TEXT PRIMARY KEY, received_at TEXT NOT NULL, content_hash TEXT NOT NULL, json TEXT NOT NULL, status TEXT NOT NULL, detail TEXT NOT NULL)
state(key TEXT PRIMARY KEY, value TEXT NOT NULL)
```

- [ ] **Step 1: Write `fake-d1.js` and the failing tests.** `node` has no `crypto.subtle.timingSafeEqual`; the test file adds it from `node:crypto`. Tests:
  - `setup`: a missing `DB` or secret, a secret under 32 characters, or equal secrets → 500 with "Setup not finished"
  - `keys`: on `/app/sync`, no key, a wrong key and `MUSE_KEY` → 401; a foreign `Origin` → 403; `GET` → 405; unknown path with a valid key → 404
  - `first sync asks for everything`, then after `/app/items` the same sync asks for nothing and sets `last_synced_at`; a sync that still needs items leaves `last_synced_at` alone
  - `an edited workout is asked for again`; `a deleted workout is removed`
  - `a well-formed empty list empties workouts`
  - **Review Focus 1:** `{}`, `{"workouts":null}`, a list with an entry lacking `id` or `fingerprint`, missing `documents`, and cut-off JSON → 400, and the stored rows are unchanged
  - `items twice` stores one row; more than 25 workouts, a body over 1 MB, or a document name other than `plan`/`body` → 400/413, nothing stored
  - `plans/result` updates status and detail; unknown receipt → 404; unknown status → 400
  - `logs`: capture `console.log` over all of the above; no key, title, note or `json` content appears
- [ ] **Step 2: Run** `node --test inbox/`. Expected: FAIL, `worker.js` missing.
- [ ] **Step 3: Implement.** Keys: hash both sides with SHA-256, compare with `timingSafeEqual` (as in the spike). The checklist stays in SQL, which keeps computing time low and avoids the 100-parameter limit; the deletion and the queries run in one `DB.batch`:

```sql
DELETE FROM workouts WHERE id NOT IN (SELECT value->>'id' FROM json_each(?1));
SELECT c.value->>'id' AS id FROM json_each(?1) c LEFT JOIN workouts w ON w.id = c.value->>'id'
 WHERE w.fingerprint IS NULL OR w.fingerprint <> c.value->>'fingerprint';
```

- [ ] **Step 4: Run** `node --test inbox/`. Expected: PASS.
- [ ] **Step 5: Commit** "Slice 8: inbox with the app's door".

---

### Task 2: Muse's door

**Files:** Modify `inbox/worker.js`, `inbox/worker.test.js`

**Interfaces, consumes:** Task 1's tables and helpers. **Produces:** `/mcp` with four tools. Readers are `const READERS = [{ name: "Muse", secret: "MUSE_KEY" }]`.

Tool results are one text item holding JSON:

```
get_workouts {limit?, from?, to?}   ← {lastSyncedAt, version:1, workouts:[…], hasOlder}   newest first
get_plan {}                         ← {lastSyncedAt, plan:{…}|null, plansYouSent:[{receipt, receivedAt, status, detail}]}   latest 5
get_body_measurements {}            ← {lastSyncedAt, measurements:[…]}   newest first
send_plan {version, exercises, planDays, removeDays?}   ← {received:true, receipt, note}
```

- [ ] **Step 1: Write the failing tests.** Carry over the spike's MCP cases (both styles, header mismatch, unknown method and tool, notification → 202, `GET` → 405), then:
  - `APP_KEY` on `/mcp` → 401
  - `tools/list` returns the four names in the order above; the three `get_` tools have `readOnlyHint: true`
  - `get_workouts`: default 10; `limit` 1–50; `from`/`to` (`yyyy-MM-dd`, both included) compare with the workout's own `date`; `hasOlder` right on both sides of the boundary; bad `limit` or date → `isError: true` naming the field
  - before the first sync: `lastSyncedAt: null`, empty lists, `plan: null`, no error
  - `send_plan` stores a `waiting` plan that `/app/sync` returns, with `removeDays` and emoji intact
  - one test per limit in Global Constraints → `isError: true` with the field path, e.g. `planDays[0].exercises[2].targetSets`, and nothing stored
  - unknown exercise → error saying to list it in `exercises`; accepted when it is in the plan's list, the synced library, or a waiting plan. **Review Focus 2:** `" lat PULLDOWN "` matches `Lat Pulldown`
  - repeated send within 10 minutes → same receipt, one row, for `waiting`, `applied`, `unchanged`; a new row for `undone`, `rejected`, or after 10 minutes (the clock is `env.now?.() ?? Date.now()`)
  - with 20 plans waiting → refused; otherwise only the newest 20 rows are kept and a waiting one is never dropped
- [ ] **Step 2: Run** `node --test inbox/`. Expected: the new tests FAIL.
- [ ] **Step 3: Implement.** Server name `workout-inbox`, version `1.0.0`. Descriptions must say: kg; `weightKg` null is bodyweight; left and right rows with the same `setIndex` are one set; an exercise note may be the plan's instruction, the sets show what was done; read `get_plan` before `send_plan`; a day replaces that whole day; days left out stay; reuse exercise names from the library and list new ones in `exercises`; `removeDays` only asks the user; the plan is used when the user next opens the app.
- [ ] **Step 4: Run** `node --test inbox/`. Expected: PASS.
- [ ] **Step 5: Commit** "Slice 8: inbox speaks MCP to Muse".

---

### Task 3: What is shared

**Files:** Create `Muse/SharedData.swift`, `Muse/MuseExporter.swift`; Test `MuseExportTests.swift`

**Interfaces, produces:**

```swift
public struct SharedItem: Sendable, Equatable { public let id: String; public let startedAt: Int; public let fingerprint: String; public let json: String }
public struct ShareChecklist: Sendable, Equatable {
    public let workouts: [Entry]            // Entry: Codable { id, fingerprint }, sorted by id
    public let planFingerprint: String
    public let bodyFingerprint: String
    public var overall: String              // one fingerprint of all of the above
}
public enum SharedDocument: String, Sendable, CaseIterable { case plan, body }

@ModelActor public actor MuseExporter {
    public func checklist() throws -> ShareChecklist
    public func workouts(ids: [String]) throws -> [SharedItem]     // ids that are gone are left out
    public func document(_ name: SharedDocument) throws -> SharedItem  // startedAt 0
}
```

JSON keys as in the spec's "What is shared". `JSONEncoder` with `.sortedKeys, .withoutEscapingSlashes`. Fingerprint: lowercase hex SHA-256 of `"1\n"` + the JSON.

- [ ] **Step 1: Write the failing tests**, on in-memory and on-disk stores:
  - `bodyweightIsNull`: the JSON contains `"weightKg":null`
  - one-sided rows keep `side` and share `setIndex`; cardio writes `durationMin`, `speedKmh`, `inclineLevel` and no `reps`; `setType` appears only for `warmup` and `drop`; `restSeconds` is `actualRestSeconds`
  - unticked sets, unfinished workouts and workouts with no ticked set: the first two are left out; the last is shared with an empty `sets`
  - exercise notes in `exerciseNotes`, blank ones left out; sets follow `sortedExercises`, then `rowOrder`
  - `planRoundTrip`: the exported plan, read by `ImportFile.read(text:)` and previewed, has `hasChanges(removingMissing: true) == false`; library exercises no day uses are included
  - `sameContentSameFingerprint` across two containers built in a different insertion order; one changed rep, note, title, date, or renamed exercise changes exactly the fingerprints of the workouts it is in
  - `privateFieldsStayPrivate`: no UUID appears in any `json`
  - `manyWorkouts`: 500 workouts of 25 sets; the checklist is right and memory-friendly batches are used (`fetchLimit`/`fetchOffset` of 50, a fresh context per batch)
- [ ] **Step 2: Run** `swift test --filter MuseExportTests`. Expected: FAIL to compile.
- [ ] **Step 3: Implement.** `date` is the local calendar day of `startedAt`, formatted with a fixed Gregorian `en_US_POSIX` style. Round weights to 3 decimals so equal values print equally.
- [ ] **Step 4: Run** `swift test`. Expected: PASS.
- [ ] **Step 5: Commit** "Slice 8: export workouts, plan and body measurements".

---

### Task 4: Plans from Muse, and Undo

**Files:** Create `Muse/MusePlan.swift`, `Muse/PlanPicture.swift`, `Muse/MusePlanUpdater.swift`, `Muse/MuseMemory.swift`; Modify `Import/PlanImportPreview.swift` (`Day: Codable`), `App/Import/ImportModel.swift` (`confirm`, plan case: `MuseMemory(defaults:).forgetUpdate()`); Test `MusePlanTests.swift`, `PlanPictureTests.swift`, `MusePlanUpdaterTests.swift`

**Interfaces, produces:**

```swift
public struct WaitingPlan: Codable, Sendable, Equatable { public let receipt: String; public let receivedAt: Date; public let json: String }
public struct PlanResult: Codable, Sendable, Equatable { public enum Status: String, Codable, Sendable { case applied, unchanged, rejected, undone }
    public let receipt: String; public let status: Status; public let detail: String }

public struct MusePlan: Sendable { public let file: PlanFile; public let removeDays: [String]
    public static func read(_ json: String) throws(ImportError) -> (plan: MusePlan, source: ImportSource) }

public struct PlanPicture: Codable, Equatable, Sendable {       // days with rows and linked workout ids; every library exercise
    @MainActor public static func take(in context: ModelContext) throws -> PlanPicture
    @MainActor public func restore(in context: ModelContext) throws }

public struct MusePlanUpdate: Codable, Equatable, Sendable {
    public var receivedAt: Date; public var receipts: [String]
    public var addedDays: [PlanImportPreview.Day]; public var changedDays: [PlanImportPreview.Day]
    public var unchangedDays: [String]; public var libraryLines: [String]
    public var before: PlanPicture; public var after: PlanPicture }

@MainActor public final class MuseMemory {
    public init(defaults: UserDefaults)
    public var lastUpdate: MusePlanUpdate?
    public var unfinishedUpdate: MusePlanUpdate?            // set before the first change, cleared after the last
    public var removalQuestion: RemovalQuestion?            // Codable { days, receipt, isWholePlan }
    public var problem: PlanProblem?                        // Codable { receivedAt, reason }
    public var lineIsSeen: Bool
    public var handledReceipts: [String]                    // latest 50
    public var unreported: [PlanResult]
    public func forgetUpdate() }                            // clears lastUpdate, so an old Undo can't wipe a pasted plan

@MainActor public enum MusePlanUpdater {
    public static func canApply(in context: ModelContext) throws -> Bool   // no unfinished workout
    public static func apply(_ plans: [WaitingPlan], in context: ModelContext, memory: MuseMemory) throws
    public static func answerRemoval(remove: Bool, in context: ModelContext, memory: MuseMemory) throws
    public static func hasHandEdits(in context: ModelContext, memory: MuseMemory) throws -> Bool
    public static func undo(in context: ModelContext, memory: MuseMemory) throws }
```

Rules the signatures don't settle:
- `apply` saves pending edits first (`PlanImporter.apply` rolls back on failure), skips handled receipts, and goes oldest first. An `ImportError` means that plan is `rejected`, becomes `problem`, and the next one goes on. Any other error stops, stays unhandled, and is thrown.
- `before` is `unfinishedUpdate?.before` when there is one (the app was killed half way), else a new picture. Each plan's preview lines are added to `unfinishedUpdate` before that plan is applied; a day changed twice keeps one entry with both plans' lines.
- A plan whose preview has no changes and no removals is `unchanged`. If all are, `lastUpdate` and `lineIsSeen` stay as they were.
- `removeDays` that match a day on the phone become `removalQuestion`, minus days a later plan in the batch contains. A removal-only plan is handled at once but reported only when answered; an unanswered one replaced by a newer plan is reported `rejected`, "Replaced by a newer plan".
- `answerRemoval(remove: true)` uses `PlanEditor.removeDay`. If the question came with changes, `lastUpdate.after` is refreshed; for a removal-only plan a new `lastUpdate` is made from a picture taken just before.
- `restore` updates days and exercises in place by `id`, recreates missing ones with the same `id`, relinks the listed workouts that still exist, deletes days not in the picture with `PlanEditor.removeDay`, deletes added exercises nothing uses (as `ImportUndo` does), and saves once or rolls back.
- `undo` appends an `undone` result for each receipt and clears `lastUpdate` and `removalQuestion`.

- [ ] **Step 1: Write the failing tests:**
  - `MusePlanTests`: each limit has an accepted edge and a refused value with its field; fenced or chatty text isn't needed but does no harm; empty `planDays` accepted only with `removeDays`
  - `PlanPictureTests`: take, change everything (rename, reorder, delete a day, new day, new exercise, changed library entry), restore → `take == original`; workouts' links return; workouts, sets and `demoVideoName` untouched; repeated on an on-disk store
  - `MusePlanUpdaterTests`: one plan applied, with result, lines and handled receipt; Pull then Legs → both, one Undo reverses both; the same day twice → the newest wins; bad plan in the middle; the same receipt twice; unchanged keeps the earlier Undo; killed between apply and record (call again with `unfinishedUpdate` set) → Undo still returns to the true start; a finished workout never changes; removal with changes, removal only, keep, unknown day name, replaced question; `hasHandEdits` false right after, true after a stepper change; a pasted import clears `lastUpdate`
  - **Review Focus 2:** day `" pull "` and exercise `"LAT pulldown"` update the existing ones; counts of days and exercises don't grow
  - **Review Focus 3:** log a workout from a day and an exercise Muse added, undo → the workout keeps its title, sets and exercise, and that exercise stays in the library
- [ ] **Step 2: Run** `swift test --filter "MusePlan|PlanPicture"`. Expected: FAIL to compile.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `swift test` and the compile check. Expected: PASS.
- [ ] **Step 5: Commit** "Slice 8: apply plans from Muse, with Undo".

---

### Task 5: The sync

**Files:** Create `Muse/InboxClient.swift`, `Muse/MuseSync.swift`, `Muse/InboxAddress.swift`; Modify `Muse/MuseMemory.swift`; Test `InboxAddressTests.swift`, `MuseSyncTests.swift` (with an in-memory fake inbox that follows the wire format)

**Interfaces, consumes:** Tasks 3 and 4. **Produces:**

```swift
public struct InboxAddress: Codable, Equatable, Sendable { public let url: URL; public let key: String
    public init(address: String, key: String) throws(InboxAddressError) }   // .notHTTPS, .notAnAddress, .keyTooShort, each with a plain message
public enum InboxError: Error, Equatable { case refusedKey, notFound, unavailable }
public protocol InboxTransport: Sendable { func post(_ path: String, body: Data) async throws(InboxError) -> Data }

// added to MuseMemory
public var isOn: Bool; public var lastSentAt: Date?; public var unsentSince: Date?
public var keyIsRefused: Bool; public var lastSentFingerprint: String?

@Observable @MainActor public final class MuseSync {
    public enum Reason: Sendable { case opened, changed }
    public init(exporter: MuseExporter, memory: MuseMemory, now: @escaping () -> Date = { .now })
    public var transport: (any InboxTransport)?
    public private(set) var waitingPlans: [WaitingPlan]     // not yet handled
    @discardableResult public func sync(_ reason: Reason) async -> Bool }   // false when it failed
```

One sync: send `unreported` results (a 404 counts as sent) → `checklist()` → `/app/sync` → needed items, 25 workouts at a time → a fresh checklist and `/app/sync` again. After two rounds that still ask for items, it has failed.

- [ ] **Step 1: Write the failing tests:**
  - **Review Focus 4:** `" https://inbox.example/ "`, `"https://inbox.example/mcp"` and `"inbox.example"` give `https://inbox.example`; `"Bearer abc…\n"` gives the bare key; `http://`, empty text, an address with a user name or a query, and a 31-character key are refused
  - first sync sends all; a second `.opened` makes one request and sends no items; `.changed` with nothing changed makes none, unless results are unreported
  - edit, delete and add → the fake inbox ends equal to a fresh export; 60 workouts → 3 batches
  - failing at each step in turn, then succeeding → the inbox ends right, and `unsentSince` is set at the first failure and cleared on success
  - 401 sets `keyIsRefused`; success clears it
  - a change while a sync is running → exactly one more sync; five calls at once → at most two syncs
  - switched off, or no transport → no request; switched off during a sync → no further request
  - `waitingPlans` leaves out handled receipts; a result that failed to send goes out next time, before the checklist
- [ ] **Step 2: Run** `swift test --filter "MuseSync|InboxAddress"`. Expected: FAIL to compile.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `swift test`. Expected: PASS.
- [ ] **Step 5: Commit** "Slice 8: sync with the inbox".

---

### Task 6: Connecting the app

**Files:** Create `App/Muse/InboxKeychain.swift`, `App/Muse/URLSessionInboxTransport.swift`, `App/Muse/MuseConnector.swift`, `App/Muse/FakeInbox.swift`; Modify `App/WorkoutApp.swift`, `App/RootView.swift`, `App/Workout/AppState.swift`

**Interfaces, consumes:** Tasks 4 and 5. **Produces:**

```swift
@Observable @MainActor final class MuseConnector {
    enum State { case notSetUp, on, off }
    var state: State
    var isWaitingForWorkout: Bool               // a plan is here and an unfinished workout holds it back
    var update: MusePlanUpdate?; var removalQuestion: RemovalQuestion?; var problem: PlanProblem?
    var lineIsSeen: Bool; var lastSentAt: Date?; var sendingProblem: SendingProblem?   // .keyRefused at once, .notSent(since:) after 24 h
    func connect(_ address: InboxAddress) async -> SendingProblem?   // saves only if the inbox accepted the key
    func setOn(_ on: Bool)
    func appBecameActive(); func appLeft(); func applyIfPossible()
    func answerRemoval(remove: Bool) throws; func undo() throws; func markLineSeen() }
```

- `AppState.isQuiet: Bool`: true when every sheet, cover, editor, demo, alert message and `pendingEnd` is nil and `planPath` is empty. `applyIfPossible()` needs `isQuiet` and `MusePlanUpdater.canApply`. RootView calls it when either becomes true, and after a sync.
- Triggers: `appBecameActive` → `.opened`; `ModelContext.didSave` from the main context, 3 seconds after the last one → `.changed`; after a failure, again every 60 seconds while active; after applying, answering or undoing → `.changed`. `appLeft` wraps a running sync in `beginBackgroundTask`.
- Transport: ephemeral `URLSessionConfiguration`, no cookies or cache, 15-second timeout, redirects refused in the delegate. 401 → `.refusedKey`, 404 → `.notFound`, everything else but 200 → `.unavailable`.
- Keychain: one generic-password item holding the encoded `InboxAddress`, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, not synchronised.
- **Review Focus 5:** `state` is `.notSetUp` unless `MuseMemory` (which goes when the app is deleted) says it was connected; a leftover Keychain item is deleted at launch then.
- With `-uiTestInMemory` the connector is nil. With `-uiTestMusePlan` as well, it uses `FakeInbox` (one waiting plan: Pull with Lat Pulldown 4×8–12, rest 150) and never the Keychain.

- [ ] **Step 1: Move the leftover-Keychain rule into a tested function**, `MuseMemory.connectionState(hasSavedAddress: Bool) -> (state, deleteSavedAddress: Bool)`, with tests for all combinations. Run: FAIL, implement, PASS.
- [ ] **Step 2: Implement the files above.** Check `didSave`, `beginBackgroundTask` and the Keychain calls in Apple's documentation.
- [ ] **Step 3: Run** `xcodegen`, the compile check and `swift test`. Expected: PASS, no new warnings.
- [ ] **Step 4: Commit** "Slice 8: connect the app to the inbox".

---

### Task 7: The screens

**Files:** Create `App/Muse/MusePlanLine.swift`, `PlanChangesSheet.swift`, `MuseConnectionSection.swift`, `MuseAddressForm.swift`, `UITests/MuseUITests.swift`; Modify `App/Import/ImportStartView.swift`, `ImportSheet.swift`, `App/Plan/PlanHomeView.swift`, `App/RootView.swift`, `App/Workout/AppState.swift` (`planChangesAreOpen`, included in `isQuiet`, `openImport` and `openActiveWorkout`), `UITests/ImportUITests.swift` and any other test that taps the renamed button

**Interfaces, consumes:** `MuseConnector`. Follow the mockup; the wording here is exact.

| Where | Text |
|---|---|
| Toolbar button and sheet title | "Muse" (the title stays "Import from Muse" while a file is previewed) |
| Line: updated | "Muse updated Pull" / "Muse updated 3 days" / "Muse updated your exercises" (library only) + "See changes" |
| Line: removal | "Muse suggests removing Upper" + "Review" |
| Line: held back | "Muse's new plan is ready after this workout" (no button) |
| Line: unusable | "Muse's plan couldn't be used" + "See why" |
| Not set up | Section "Connect to Muse": Address, Key, **Connect**; "Muse will be able to read your workouts, notes, plan, body weight and waist. They are stored in your Cloudflare inbox, and Muse may remember them." |
| Connected | "Share with Muse" switch, "Last sent", "Address and key" |
| Problems | "The inbox refused the key" / "Nothing sent since Monday" |
| Undo question | "Undo Muse's changes?" + "Your plan goes back to how it was before this update." and, with hand edits, "Changes you made to the plan since then will be lost too." |

One line at a time, in this order: held back, removal, unusable, updated. Opening a line's sheet marks it seen, and so does starting a workout; a removal stays until answered. "See why" opens the Muse sheet. The key field is a `SecureField` and never shows a saved key.

- [ ] **Step 1: Write the failing UI test** `testMusePlanIsAppliedAndUndone`: launch with `-uiTestInMemory -uiTestMusePlan`; "Muse updated Pull" appears; "See changes" shows "Lat Pulldown: 3→4 sets"; Undo and confirm; the Pull day shows Lat Pulldown with 3 sets; the line is gone.
- [ ] **Step 2: Implement the screens**, with previews for every row of the table. Touch targets at least 44 pt; the largest text size must not cut anything off; VoiceOver reads the line and its button as one.
- [ ] **Step 3: Run** `xcodegen`, the compile check and `swift test`. Expected: PASS.
- [ ] **Step 4: Render the previews** (`RenderPreview`) and compare them with the mockup.
- [ ] **Step 5: Agree a simulator time with the user, run all UI tests, shut the simulator down.** Expected: PASS, the new test included.
- [ ] **Step 6: Commit** "Slice 8: Muse screen, plan line and changes".

---

### Task 8: Documents, security review and the real thing

**Files:** Modify `README.md`, `CLAUDE.md`, `docs/spec.md` (§0, §2, §7); Create `docs/slices/slice-8-handoff.md`; Delete `inbox/spike/` (its results move into the hand-off)

- [ ] **Step 1: README, exact steps:** create a D1 database and bind it as `DB`; paste `inbox/worker.js`; make and add `APP_KEY` as a **Secret**; enter address and key in the app; the message to send Muse, saying the test data is over and which tools exist; replacing either key; deleting the data (and the 7 days D1 keeps); what leaves the phone and who reads it; "Manual test, slice 8" covering every line of the brief's "Done means". Addresses are written `https://YOUR-ADDRESS`.
- [ ] **Step 2: Update `CLAUDE.md` and `docs/spec.md`:** the connector as built, automatic plans with Undo, and shared data as the second exception to local-first.
- [ ] **Step 3: Check for secrets:** search the branch's whole diff and history for `workers.dev`, long hex strings and account ids. Expected: none.
- [ ] **Step 4: Whole-branch review, then `/security-review`.** Fix what they find, with tests.
- [ ] **Step 5: With the user:** set up the inbox, install on the iPhone (skill `renewing-the-iphone-app`; never delete the app), reconnect Muse, and go through the manual test. Record what was and wasn't checked.
- [ ] **Step 6: Write the hand-off**, saying exactly how Muse was connected, and commit "Slice 8: documents and hand-off".
- [ ] **Step 7:** `superpowers:finishing-a-development-branch`: merge to `main`; ask before pushing.
