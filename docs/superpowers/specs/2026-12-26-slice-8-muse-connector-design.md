# Slice 8: direct Muse connector (design)

Date: 2026-12-26 · Brief: `docs/slices/slice-8-brief.md` · Connection test: `docs/slices/slice-8-handoff.md` · Branch: `slice-8-muse-connector`

Status: **approved by the user, 2026-12-26.**

## Intent

Muse (Meta's AI agent) is the user's coach. Today its plans reach the app by copy and paste, and it can't see logged workouts at all. After this slice, Muse reads the user's training from a small private "inbox" on Cloudflare's free plan and sends plans back through it. The user agrees a plan with Muse in the evening, opens the app once, and the plan is there at the gym.

The phone stays the master copy. The inbox holds a copy for Muse to read, plus plans on their way to the phone.

## Goals

1. Muse can read, correctly and set by set: all finished workouts, the current plan, body weight and waist, and workout notes.
2. A corrected or deleted workout is corrected or gone the next time Muse reads, once the phone has synced.
3. A plan sent by Muse is applied by itself the next time the app is open with a connection. The user sees what changed and can undo it.
4. The app works fully with no connection and with the connector off. Nothing waits for the network.
5. Other AI apps that speak MCP and accept a bearer key can be added later without changing the iPhone app.

## Non-goals

- Cloud backup or restore. The inbox is not a backup: it is made to match the phone, even if the phone is empty.
- Muse adding, changing or deleting workouts or body measurements.
- OAuth sign-in (so no ChatGPT), or setting up a second AI app now.
- A plain web API for Muse. It worked in the connection test; the user chose MCP only.
- Checking for plans while the app is closed, or notifications about new plans.
- Any change to the data model, HealthKit, or the Watch app.

## Anti-goals

- A plan changing while a workout is unfinished.
- A plan update that can't be undone, or an undo that touches logged workouts.
- A key, the inbox address or personal data in the repo, logs, screenshots or tests.
- A network problem that interrupts the user or shows an alert.
- An old copy quietly passing as current. Every reply to Muse says when the phone last synced.

## Decided with the user

| Decision | Choice |
|---|---|
| Connection | MCP only (Streamable HTTP, bearer key) |
| What Muse may read | Everything: workouts, notes, plan, body weight, waist, full history |
| Plans from Muse | Applied automatically, with Undo. **Replaces** the brief's "always shows a preview". Pasted and opened files keep the preview |
| Removing a whole day | Still asks the user first |
| Off switch | Pauses sending and receiving. Data in the inbox stays, and Muse can still read it. No delete button in the app; the README explains how to delete the data |
| Telling the user a plan changed | One line on the Plan tab (mockup B) |
| Muse screen | Replaces the "Import from Muse" sheet (approved mockup) |
| Storage and sync | Compare fingerprints, send only what differs. No data-model change |

Mockups (local only): `.superpowers/brainstorm/41706-1798233564/content/muse-connector.html`.

## Approaches considered

- **A. Send a full copy every time.** Simplest, and can't miss an edit. The copy grows by about 0.5 MB a year, and the free plan allows 10 ms of computing per request, so it would start failing as history grows.
- **B. Compare lists, send what differs. Chosen.** Slightly more code. Uploads stay small, deletions are caught, and any missed or broken sync is repaired by the next one.
- **C. Send only the last three months.** Simple and small, but Muse couldn't see older progress.

For spotting changes, timestamps were rejected (no such field today, and they miss deletions). SwiftData History was rejected because it logs single sets, needs a model change to identify deleted workouts, and needs a full comparison as a fallback anyway.

## How it fits together

```
iPhone app  --APP_KEY-->   /app/...   \
                                        Worker + D1 database
Muse        --MUSE_KEY-->  /mcp       /
```

One Cloudflare Worker, written as one plain JavaScript file with no packages, so it can be pasted into Cloudflare's editor. It lives in `inbox/worker.js`, with its tests beside it. The spike folder is deleted at the end; its results move into the hand-off.

The existing `inbox-test` Worker is reused, so the address and Muse's key stay the same. It needs a D1 database bound as `DB` and a second secret, `APP_KEY`.

## The inbox

### Keys

- `/app/*` accepts only `APP_KEY`; `/mcp` accepts only `MUSE_KEY`. Either key on the other door is refused with 401.
- Both are compared in constant time. The Worker refuses to run (500, "Setup not finished") if a secret is missing, shorter than 32 characters, or if both are the same.
- Readers of `/mcp` are a small list in the code: a name and its secret. Muse is the only entry. Adding an AI app later means one entry and one secret.
- A request with an `Origin` header from another site is refused (403).

### Tables

| Table | Columns | Holds |
|---|---|---|
| `workouts` | `id` (primary key), `started_at`, `fingerprint`, `json` | One row per finished workout |
| `documents` | `name` (primary key), `fingerprint`, `json` | `plan` and `body` |
| `plans` | `receipt` (primary key), `received_at`, `content_hash`, `json`, `status`, `detail` | Plans from Muse |
| `state` | `key` (primary key), `value` | `last_synced_at` |

`plans.status` is `waiting`, `applied`, `unchanged`, `rejected` or `undone`. The newest 20 plans are kept. The Worker creates missing tables itself, so the user never runs SQL.

### The app's door

1. `POST /app/sync` with the full checklist: every workout's id and fingerprint, and the fingerprints of `plan` and `body`. In one all-or-nothing step the inbox deletes workouts that aren't on the list. It answers with the ids it lacks or holds in an older version, which documents it needs, and the waiting plans, oldest first.
2. `POST /app/items` with up to 25 workouts and/or documents. Repeating it is harmless.
3. `POST /app/plans/result` with a receipt, a status and a short reason.

When nothing is missing, step 1 is the whole sync and sets `last_synced_at`. Otherwise the app sends the items and repeats step 1, which must then ask for nothing. If it still asks after two rounds, the sync counts as failed. The inbox stores fingerprints as given and never works them out itself.

### Muse's tools

| Tool | Does |
|---|---|
| `get_workouts` | Finished workouts, newest first. Optional `limit` (default 10, at most 50), `from` and `to` dates, and `exercise` (only the workouts with it, showing only its sets and notes, for progress on one exercise). Says whether there are older ones |
| `get_plan` | The current plan in the plan format, including the whole exercise library, and what happened to the last plans Muse sent |
| `get_body_measurements` | Body weight and waist entries, newest first |
| `send_plan` | Drops off a plan. Returns a receipt |

- Every read includes `lastSyncedAt`, so Muse can say "as of last night".
- Descriptions explain kg, bodyweight (`weightKg` null), left and right rows, that a day in a plan replaces that whole day, that other days are left alone, and that names should be reused from the library.
- `send_plan` takes the existing plan format plus an optional `removeDays` (day names). It checks shape and limits (below) and answers a bad plan with the field and reason, so Muse can fix it at once. It also refuses an exercise that is in none of: the plan itself, the last synced library, or a plan still waiting. The reply says to list it in `exercises`, which always works, even before the first sync.
- **A repeated send:** the same content as the newest plan, within 10 minutes, returns the same receipt and adds nothing, if that plan is `waiting`, `applied` or `unchanged`. After an Undo or a rejection, sending it again counts as a new plan.
- Both MCP styles from the spike are kept: the older one Muse uses (`2025-11-25` and earlier) and the July 2026 one.

### Logs

The Worker logs only the route, tool name, status and client name. Never keys, plans, workouts or measurements.

## What is shared

All JSON keys are sorted, so the same content always gives the same bytes. The fingerprint is the SHA-256 of those bytes plus an export version number, so a later format change re-sends everything.

- **Workouts:** the history format Muse already knows, plus additions. Only finished workouts, and only ticked sets.
  - Workout: `date`, `title`, `planDay`, `durationMin`, `source`, `notes`, and `exerciseNotes` (exercise and text). The app stores the note a user types during a workout here, in the same field that starts as a copy of the plan's note, and can't tell the two apart. So all of them are shared, and the tool description says a note may be the plan's instruction and that the sets show what was really done.
  - Set: `exercise`, `setIndex`, `setType` (only for warm-up and drop sets), `weightKg`, `reps`, `side`, `restSeconds` (the rest actually taken, when known), and for cardio `durationMin`, `speedKmh`, `inclineLevel`.
  - `weightKg` is written as `null` for bodyweight, not left out.
- **Plan:** the plan format, with every library exercise in `exercises`.
- **Body:** a list of `date`, `weightKg`, `waistCm`.

No name, email, device details or internal ids are shared, apart from the workout's random id, which Muse never sees.

`PlanFile` and `HistoryFile` are only readable today. Exporting is new code in WorkoutCore, tested by reading an exported plan back in and getting "nothing to change".

## The app

### Syncing

- **When:** the app becomes active; a few seconds after saved changes while it is open; after a workout is finished; and when switched on. Several triggers together cause one sync, and only one runs at a time. A change made during a sync causes another one after it.
- **Skipping:** becoming active always asks the inbox, because a plan may be waiting. After a saved change, if the overall fingerprint equals the last successful one, nothing is sent.
- **Leaving the app:** a running sync asks iOS for a little extra time. If it is cut off, the next activation repairs it.
- **Failure:** silent. It retries on the next trigger, and about once a minute while the app is open.
- **Speed:** building fingerprints must not make the screen stutter. The store is read on the main actor in small slices, each with its own fresh `ModelContext`, and copied to plain values, with the main actor free between slices. JSON and hashing run off the main thread. (Reading in the background could crash: all saves and deletes are on the main actor, so only a slice there can't overlap a delete.)
- **Network rules:** `https` only, no redirects followed, no cookies or cache, 15-second timeout.
- UI tests and previews never create the connector.

### Applying a plan from Muse

A waiting plan is applied only when nothing can be disturbed: no unfinished workout exists, no sheet, editor, demo or alert is open, and the Plan tab is at its top level. Otherwise it waits and is applied when that becomes true. If an unfinished workout is the reason, the Plan tab says so.

1. **Check.** It goes through the same reading and matching as a pasted file, then the limits below. If it fails, nothing changes, the inbox is told `rejected` with the reason, and the app shows it.
2. **Remember.** Save a full picture of the plan and the exercise library as they are now, for Undo.
3. **Apply** with the existing `PlanImporter.apply`, never removing missing days.
4. **Report** `applied`, or `unchanged` if it made no difference. `unchanged` shows nothing and keeps the earlier Undo.

**Several waiting plans** are applied oldest first, as one update with one Undo. The brief said "the newest wins", but Muse may send Pull and then Legs separately, and keeping only the newest would lose Pull. For the same day, the newest still wins. One bad plan doesn't stop the others.

**Never twice.** The app remembers the receipts it has handled, so a plan isn't applied again if reporting failed.

**Limits for plans from Muse** (new; pasted files keep today's rules): 1–14 days (or none, if `removeDays` names at least one), 1–30 exercises a day, names up to 100 characters, notes and form cues up to 1,000, sets 1–20, reps 1–200 with low not above high, rest 0–1,800 seconds, 200 KB in all.

### Removing a day

A plan can't remove a day by leaving it out. If Muse wants a day gone, it names it in `removeDays`. The app applies the rest and asks about that day on the "Plan changes" screen: "Muse suggests removing Upper", with **Remove** and **Keep**. Logged workouts keep their sets either way.

- A plan may contain only `removeDays`. It is `applied` once the user has answered, and until then it counts as handled, so it isn't fetched again.
- Names that match no day are ignored. A day that is in both `planDays` and `removeDays` is a bad plan.
- **Remove** belongs to the same update, so one Undo reverses the changes and the removal together. If the plan contained only removals, the picture for Undo is taken when **Remove** is tapped, and replaces the earlier one. **Keep** changes nothing.
- A newer plan from Muse replaces an unanswered question.

### Undo

- Undo puts the plan and the library back as they were before the last update. Only the last update can be undone.
- It restores the whole picture, not just Muse's part. A day added by hand since the update goes, and one deleted by hand comes back.
- Days are restored in place, so workouts keep their link to them. A removed day comes back with its links. Days that weren't in the picture are deleted. Exercises added since are deleted only if nothing uses them.
- Workouts and sets are never touched, except the link to a plan day.
- Undo always asks to confirm. If the plan was edited by hand since the update, the question says those edits will go too.
- Importing a pasted or opened plan file clears the record: the user has chosen a new plan, and an old Undo must not wipe it.
- Afterwards the inbox is told `undone`, and Muse sees the restored plan after the next sync.
- The record is kept outside the database, like `ImportUndo`.

### Screens

**Plan tab.** One line under the greeting, only when there is something to say:

| Situation | Line |
|---|---|
| Updated | "Muse updated Pull · See changes" ("Muse updated 3 days" for more) |
| A day to remove | "Muse suggests removing Upper · Review" |
| Waiting for a workout to end | "Muse's new plan is ready after this workout" (nothing to tap) |
| Unusable plan | "Muse's plan couldn't be used · See why" |

The line goes away once its screen has been opened, or when a workout is started. "A day to remove" stays until answered, and the waiting line until the plan is applied.

**Plan changes** (from the line or the Muse screen): when it arrived, the change list in today's preview wording, unchanged days in one sentence, the remove question if there is one, and "Undo these changes".

**Muse screen** (replaces the Import sheet and its toolbar button):
- *Not set up:* address, key, **Connect**, and what Muse will be able to read and where it is stored.
- *Connected:* "Share with Muse" switch, "Last sent", "Address and key"; "Last change from Muse" with Undo; and Paste, Choose File and the history-import Undo as today.
- *Problem:* shown only here. A refused key at once; other failures only when changes have been unsent for a day.
- Pasting, choosing or opening a file leads to today's preview, unchanged.

**Address and key** are kept together in the Keychain, readable only on this device. The key is never shown again after saving, only replaced. Switching off keeps both.

**Off:** no requests at all. On: a normal sync, which also picks up waiting plans.

## Privacy and security

- Shared data leaves the phone. It is stored unencrypted from Cloudflare's point of view and read by Meta's AI, which may remember it after the connector is removed. The Muse screen, README, `CLAUDE.md` and `docs/spec.md` say so.
- D1 can restore a database to any point in the last 7 days, so deleted data can survive that long.
- If Muse's key leaks, someone can read the training data and drop off plans until the key is replaced. They can't change workouts, and plans can be undone.
- Anyone who knows the address can use up the day's free requests with bad ones. The app then syncs the next day. Accepted.
- `/security-review` runs before merging.

## Testing

- **WorkoutCore (Swift Testing, made-up numbers):** export of bodyweight, one-sided, cardio, warm-up and drop sets and notes; unticked sets and unfinished workouts left out; the plan read back unchanged; a fingerprint stays the same for the same content and changes for each edit; sync logic against a fake inbox (new, edited, deleted, cut off half way, refused key, change during a sync, off); plan limits; apply, several plans, bad plan in the middle, never twice, crash between steps; undo for changed, added and removed days, links, library, hand edits since.
- **Inbox (Node's built-in test runner and SQLite, no packages):** each key on each door, no key, wrong key, short or equal secrets; both MCP styles; sync, including an empty checklist; repeated sends; size limits; bad plans; logs contain no data.
- **UI test:** with a fake inbox inside the app, a waiting plan updates the Plan tab, "See changes" opens, Undo restores it.
- **On the iPhone, with Muse:** the brief's "Done means" list, as a manual test note in the README.

## Hand-over documents

README: exact setup steps (Cloudflare, app, Muse), replacing a key, deleting the data, and the manual test note. `CLAUDE.md` and `docs/spec.md` §0, §2, §7 updated. `docs/slices/slice-8-handoff.md` written. None contains a real address or key.

## Calls made while writing (the user should check these)

1. Several waiting plans are all applied in order, instead of only the newest.
2. Muse must name a day to suggest removing it (`removeDays`).
3. The app doesn't check for plans while closed. iOS decides when that would run, so it couldn't be relied on.
4. While the user is on a plan day's screen, an update waits until they go back.
5. The Plan tab line goes away once opened or when a workout starts.
6. The test Worker `inbox-test` becomes the real one, so Muse keeps its address and key.
7. Set times are not shared; rest taken is.
8. Undo restores the whole plan, including anything changed by hand since. It warns first. Importing a pasted plan ends the chance to undo Muse's earlier update.
9. A removal and the update it came with are undone together.
10. While a workout is unfinished, the Plan tab says a new plan is waiting. This line was not in the mockups.
11. Exercise notes are shared even when they only repeat the plan's note.

## Left to the builder

Type, file and function names; how the export runs off the main thread; the exact limits on batch size; the wording of errors; how the UI test provides its fake inbox.
