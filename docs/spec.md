# Workout app — build spec

Based on the spec written by Muse (`docs/spec-muse-original.md`, 21 Dec 2026), revised with Claude Code on 22 Dec 2026.

**Goal:** a personal MoveMate-style workout app for iPhone + Apple Watch that costs **$0** to build and run and keeps the master copy of all data **on the phone**. Headline features:

1. **One-tap exercise demos** — exercise names are never confusing.
2. **Play/rest control on Apple Watch** — always know when to start the next set.
3. **Set-by-set logging** — fast, offline, prefilled from last session.
4. **Workouts can be added by me or by Muse** (my AI coach) — Muse reads my training and sends plans through a private inbox; importing by hand works too.

Target devices: iPhone 13, Apple Watch SE 3.

## 0. Hard constraints

- **$0 running cost.** Free Apple ID (re-install every 7 days is accepted). No paid APIs, no in-app AI service — Muse is the coach. The one cloud piece, the Muse inbox, runs on Cloudflare's free plan with no card; any other must fit a free tier too.
- **Local-first.** All data lives on the phone (SwiftData), which holds the master copy. The app must work fully in airplane mode. Three exceptions, all the user's decision:
  1. Exercise demo videos stream from YouTube (section 6).
  2. **Shared data leaves the phone** while "Share with Muse" is on: finished workouts, notes, the plan with its exercise library, body weight and waist are copied to the user's own Cloudflare inbox. Muse reads them there and may remember them. No name or email is sent.
  3. **Backups go to iCloud Drive,** into a folder the user picks, once they have picked one: finished workouts, notes, the plan with its exercise library, body weight and waist, as plain files without a password.
- **Memory-light.** One demo video loaded at a time and released on close; no video files in the app. No on-device AI models, no heavy third-party SDKs — Apple frameworks first.

## 1. Mac setup checklist

- [x] Homebrew, git, Node, Claude Code, Superpowers plugin
- [x] `gh`, `xcodegen`, `xcbeautify`, `swiftformat` (Homebrew)
- [x] MCP servers in `.mcp.json`: **XcodeBuildMCP** (build/run/screenshot simulators & devices), **Context7** (current Apple docs)
- [x] **Xcode** (27.3 installed) from the Mac App Store, with iOS + watchOS platforms (~30–40 GB). Then `sudo xcode-select -s /Applications/Xcode.app` and `sudo xcodebuild -license accept`.
- [ ] `brew install swiftlint` (needs full Xcode first)
- [ ] `gh auth login`
- [x] Apple ID signed into Xcode (Settings → Accounts) — free "Personal Team" (app installed on the iPhone 13, 22 Dec 2026)
- [ ] Developer Mode on iPhone (Settings → Privacy & Security) and on Watch

For the Muse connection: a free Cloudflare account (setup in README, "Muse connection"). Not needed: Supabase, any paid account.

## 2. Architecture

1. **iPhone app — SwiftUI.** Plan days, create/edit workouts, active workout, set logging, one-tap demos, rest timer, history, progress, the Muse connection, import by hand.
2. **Watch app — watchOS SwiftUI.** Current set (weight and reps editable with the Crown), next set, tick button, rest countdown with −15 / Skip / +15. Syncs with the phone via WatchConnectivity; the phone holds the master copy, and the Watch keeps working out of reach and catches up later. **The device you tick on owns the rest's alert:** a set ticked on the Watch always buzzes the wrist (its own local notification); a set ticked on the phone alerts on the phone while it is in use, and iOS passes that alert to the Watch when the phone is locked.
3. **Storage — SwiftData on device.** Single source of truth. The inbox (item 6) only holds a copy.
4. **Muse → app: import by hand.** Besides the connector (item 6), the app imports workouts and plans in the JSON format in section 5, by pasting or by opening a `.json` file (share sheet / Files), always with a preview. Also accept CSV plan import later.
5. **HealthKit (parked, 25 Dec 2026).** Not needed while the user starts Apple's Workout app on the Watch themselves; a second saved workout would duplicate it. If it returns: write completed workouts (strength training; walking for the incline walk). Ask permission in context. The rest timer must not depend on HealthKit.
6. **Direct Muse connector (slice 8).** One Cloudflare Worker with a D1 database, `inbox/worker.js`, between the phone and Muse. The app syncs through `/app/…` with `APP_KEY`; Muse uses `/mcp` (an MCP server, bearer key) with `MUSE_KEY`. Each key opens only its own door.
   - **Phone → inbox:** the app compares fingerprints and sends only what differs, so edits and deletions reach the inbox too. It syncs when it is opened, a few seconds after a saved change, and when a workout is finished; not while sets are being ticked. Failures are silent and retried.
   - **Muse's tools:** `get_workouts`, `get_plan`, `get_body_measurements` and `send_plan`. Muse can't change or delete anything logged.
   - **Inbox → phone:** plans are checked again and **applied automatically**, but only while the app is open, no workout is unfinished and no other screen is up. One Undo restores the plan and library as they were before the last update. Removing a day always asks.
   - The switch pauses both directions and deletes nothing. The app keeps the address and its key in the Keychain.

## 3. Data model (SwiftData)

- `Exercise` — id, name, kind (strength / cardio — cardio when `primaryMuscles` contains "cardio"), primaryMuscles[], equipment, demoVideoName (nullable), formCues[], isUnilateral, defaultRestSeconds
- `PlanDay` — id, name (Pull / Push / Legs / Upper / Delts + Arms), sortOrder, notes (optional)
- `PlanExercise` — planDay, exercise, sortOrder, targetSets, repRangeLow (nullable — cardio), repRangeHigh (nullable), restSeconds, notes, supersetGroup (nullable)
- `Workout` — id, planDay (nullable for ad-hoc), title, startedAt, finishedAt, durationMinutes, source (app / museImport / movemate / dashboard), notes
- `WorkoutSet` — id, workout, exercise, setIndex, setType (normal / warmup / drop), weightKg (nullable for bodyweight), reps (nullable for cardio), side (left / right / nil), durationMinutes, speedKmh, inclinePercent (cardio only), completedAt, targetRestSeconds, actualRestSeconds

**Unilateral sets (decided with Muse):** left + right together count as **one set**. Log each side (two rows, same `setIndex`, `side` set), then start the planned rest **after both sides**. No rest timer between sides; an optional 30 s breather between sides is a later nice-to-have. Imported history without `side` is stored with `side = nil`.
- `BodyMetric` — id, measuredAt, weightKg, waistCm (optional in v1)

`supersetGroup` and `setType` are in the model from day one so supersets/drop/warm-up sets don't need a migration later, even if the UI comes later.

Seed data from Muse (22 Dec 2026), bundled in the app and loaded on first launch:
- `data/seed/plan.json` — 5 plan days, 36 exercises (each day ends with the 15-minute incline walk).
- `data/seed/history.json` — 3 logged sessions (18, 20, 21 Dec), so "Last:" numbers exist from the first workout. **Local only — git-ignored** (personal lift numbers stay off GitHub); the app must build and run without it.
  The 18 and 20 Dec sessions were from an earlier routine, so their `planDay` stays `null` (ad-hoc).

**"Last:" prefill** uses the most recent sets of the **same exercise in any workout** (plan day or ad-hoc), so history from old routines still counts.

**The plan will change over time.** Plan days and exercises are matched by name. A plan Muse sends through the connector applies by itself, with a list of what changed and Undo; a plan I paste or open shows a preview and applies only after I confirm. Logged history is never touched by a plan. I can also edit the plan by hand in the plan editor.

## 4. Screens (v1)

1. **Today / Plan** — the five days, next session highlighted, tap to start.
2. **Plan editor** — add/edit/reorder plan days and exercises, sets, rep range, rest. I can build any workout by hand.
3. **Active workout** — per set: weight, reps, big tick button. Last session prefilled ("Last: 70 kg × 10"). Ticking starts the rest timer with the planned rest. Add an ad-hoc exercise mid-workout.
4. **Exercise demo sheet** — one tap on any exercise (its muscle drawing, marked with an orange play mark; on some screens also its name or row. Closed rows in a workout have no play mark, and tapping the drawing there still opens it): a YouTube video, target muscles, 2 "do this" and 2 "avoid this" tips, and a "Find on YouTube" button. Headline feature.
5. **Rest timer** — countdown on phone and watch, −15 / Skip / +15, haptic + sound at zero, "next: Set 2 · Lat Pulldown". Also on the Lock Screen (Live Activity) — later polish.
6. **Muse** — the connection (address, key, on/off, last sent), Muse's last change with Undo, and import by hand: paste or open Muse JSON, preview what will be added/changed, confirm.
7. **History** — completed workouts, set by set, editable/deletable; loads gradually as you scroll.
8. **Progress** — styled like MoveMate's progress screens (top set per exercise over time, sessions per week, personal records). Swift Charts.

Watch screens (v1): current set (editable) + tick button + next set, and the rest countdown + next set. Nothing else.

## 5. Muse import format (confirmed with Muse; real example: `data/seed/plan.json`)

```json
{
  "version": 1,
  "exercises": [
    { "name": "Lat Pulldown", "primaryMuscles": ["lats"], "equipment": "cable",
      "isUnilateral": false, "defaultRestSeconds": 90,
      "formCues": ["elbows down to hips", "chest up"] }
  ],
  "planDays": [
    { "name": "Pull", "sortOrder": 1,
      "exercises": [
        { "exercise": "Lat Pulldown", "targetSets": 3, "repRangeLow": 8,
          "repRangeHigh": 12, "restSeconds": 90, "notes": "" }
      ] }
  ]
}
```

Plan days may also have an optional `"notes"`. `repRangeLow` / `repRangeHigh` may be `null` (cardio, e.g. the treadmill walk).

**History format** (real example: `data/seed/history.json`): `{ "version": 1, "workouts": [ { "date", "title", "planDay" (nullable), "durationMin", "source", "sets": [ … ] } ] }`. A strength set has `exercise, setIndex, weightKg (nullable), reps`; a cardio set has `exercise, setIndex, durationMin, speedKmh, inclineLevel`. Optional `side` on unilateral sets.

Plans sent through the connector use the same plan format plus an optional `removeDays` (names of days Muse suggests removing), and have limits on size and numbers (`MusePlan.swift`, `inbox/worker.js`).

Rules: exercises matched by name (case-insensitive); importing by hand shows a preview, and nothing is ever silently deleted; unknown fields ignored; a validation error names the field and line; importing the same file twice adds nothing twice.

## 6. Exercise demos

**Changed 25 Dec 2026 (user's decision):** demo videos stream from **YouTube** instead of being stored in the app. This keeps the app small and covers far more exercises than the openly licensed clips did. The trade-offs, accepted by the user: videos need internet, may show ads, and can be removed by their owners.

Each exercise's demo sheet has:

- **A YouTube video**, in YouTube's official embedded player. We choose it by view count and length, preferably from one channel for all exercises. Never downloaded or cached (YouTube's rules).
- **2 "Do this" and 2 "Avoid this" tips**, stored in the app (`data/exercise-guides.json`), so they work offline.
- **A "Find on YouTube" button** that searches for the exercise by name.

An exercise that isn't in the guide file (for example one Muse has just added) shows its form cues and the button. Whenever a new version of the app adds an exercise, we research it and add its tips and video.

**Exercise thumbnails (decided 22 Dec 2026):** still images of each exercise from wger drawings, with free-exercise-db photos filling the gaps. Since slice 13 the photo is only in the exercise sheet; rows show the muscle drawing. These sources are for personal use; some licences are unconfirmed, which the user accepted. Because this repo is **public**, the images are never committed: `scripts/fetch-exercise-images.sh` downloads them into git-ignored `data/exercise-images/`, the build bundles them, and `DATA_SOURCES.md` records each source.

**Do not reuse the Workout Dashboard's demo clips** — Muse confirmed they came from web image search with unconfirmed licences.

## 7. Build order (each slice runs on the real iPhone before the next starts)

1. **Skeleton + seed data.** xcodegen project (iOS + watchOS targets), SwiftData model, seed five plan days, plan list screen. Watch target builds.
2. **Logging + plan editor.** Active workout, tick sets, prefill from last session (load `history.json` here), history. Create/edit workouts by hand. Usable in the gym from here.
   - *Slice 2 as built (22 Dec 2026):* logging shipped first. The hand-made plan editor is deferred to its own slice, "2b", and its timing is up to the user (before slice 3 or later). A phone-only rest countdown (with a notification) arrived early; slice 4 adds the Watch side.
   - *Slice 2b as built (25 Dec 2026):* the plan editor. Edit Plan (from the Plan tab) adds, renames, reorders and deletes days; Edit Day (from Edit Plan or a day) adds exercises from the library, removes and reorders them, and sets sets, rep range and rest. Every change saves at once (a day's name saves on Return or on leaving). Logged workouts are never changed; deleting a day only unlinks them. Design: `docs/superpowers/specs/2026-12-25-slice-2b-plan-editor-design.md`.
3. **Muse import.** Clipboard + file import with preview.
   - *Slice 3 as built (24 Dec 2026):* one Import screen on the Plan tab (Paste, Choose File, or a `.json` opened from Files / the share sheet) detects plan or history and previews it before saving. Plan days in the file replace that day; other days are kept unless "Also remove these days" is on. History skips duplicates, and the last history import can be undone. Design: `docs/superpowers/specs/2026-12-23-slice-3-import-design.md`.
4. **Rest timer + Watch.** Auto-start on tick, watch countdown + haptics, −15/Skip/+15. Test with phone locked in a pocket. (Moved ahead of demos — it's the most-missed feature, and licensed clips aren't sourced yet.)
   - *Slice 4 as built (25 Dec 2026):* the Watch app has a set screen and a rest screen, and syncs both ways with the phone. The phone no longer keeps its screen on during a workout. The Watch app is not yet embedded in the iPhone app, so the first check in section 8 is **pending registration** of the Watch (steps in `docs/slices/slice-4-handoff.md`). Design: `docs/superpowers/specs/2026-12-25-slice-4-rest-watch-design.md`.
5. **Demos.** Demo sheet on every exercise: a YouTube video, 2 + 2 tips that work offline, and "Find on YouTube" (section 6).
   - *Slice 5 as built (25 Dec 2026):* the sheet shows the tips first; YouTube's player loads only when "Play video" is tapped, starts muted and plays once. It opens from the day screen, the workout, the exercise picker, the plan editor and History. An exercise with no guide shows its form cues and no video. The workout screen now keeps one exercise open at a time (design: `docs/superpowers/specs/2026-12-25-one-open-exercise-design.md`). Checked in the simulator and on the iPhone 13, except the unticked items in README, "Manual test — slice 5". Design: `docs/superpowers/specs/2026-12-25-slice-5-demos-design.md`.
6. **HealthKit write.** Save completed workouts to Apple Health. *Parked by the user, 25 Dec 2026; slice 7 follows slice 5.*
7. **Lock Screen rest timer** (Live Activity) first, then **progress screens** in MoveMate's style and body metrics.
   - *Slice 7a as built (25 Dec 2026):* a live card on the Lock Screen for the whole workout, with the rest countdown, the next set and Skip as its only button. It also shows in the Watch's Smart Stack without our Watch app. "Rest over" was still the only alert, and with the phone locked the card stayed on 0:00 (both changed in slice 12). Working on the iPhone 13; the checks still open are in README, "Manual test — slice 7". Design: `docs/superpowers/specs/2026-12-25-slice-7a-lock-screen-timer-design.md`.
   - *Slice 7b as built (26 Dec 2026):* the Progress tab. The last workout and its new records, what improved since last month, workouts per week for 8 weeks, all exercises by plan day, one exercise over time (a chart and every time it was done), and body weight with an optional waist. Everything is worked out from the logged sets when a screen is shown; nothing new is stored. History's best set now follows the same rule: rows without reps don't count, and 0 kg reads "BW". All unit and UI tests pass. The user's checks on the iPhone are still open; they are in README, "Manual test — slice 7, Progress". Design: `docs/superpowers/specs/2026-12-26-slice-7b-progress-design.md`.
8. **Direct Muse connector** (free-tier cloud inbox).
   - *Slice 8 as built (26 Dec 2026):* section 2, item 6. The Import screen became the Muse screen (speech bubble on the Plan tab), with the connection, Muse's last change with Undo, and importing by hand. One line on the Plan tab says when Muse changed the plan, suggests removing a day, or has a plan waiting. The connection itself was tried with a throwaway Worker and made-up data; the checks of the finished connector on the iPhone and with Muse are in README, "Manual test — slice 8". Design: `docs/superpowers/specs/2026-12-26-slice-8-muse-connector-design.md`.
9. **Plan tab.** Remove the "+" (Empty Workout), an understandable Muse button, completed days and the next workout, and a calendar behind the week tile. Asked for by the user on 26 Dec 2026; mockups first. *Folded into slice 13; see "Slice 13 as built".*
10. **Cloud backup and restore.** The app saves a full copy to a folder the user picks in iCloud Drive, and can restore it on a new phone. *Built before slice 9 (user, 26 Dec 2026).* Design: `docs/superpowers/specs/2026-12-28-slice-10-backup-design.md`. Setup and manual test: README, "Backup".
11. **Known issues.** *Built last.* The defects and missing tests in the backlog of `docs/roadmap.md`.
12. **Gym fixes.** One notice when a rest ends, a countdown for cardio, fewer touches on the Watch. *After slice 10.*
   - *Slice 12 as built (29 Dec 2026):* when a rest ends, the Lock Screen card itself changes to "Rest over" with the next set and gives the one alert, even if the app was closed. A notification comes only when the card can't be used. A cardio row has a "Start 15 min" button: the time counts down on the workout screen and the card, the end says "Walk done", and Stop or Finish offers to log the minutes really done. Nothing is logged by itself. The best Watch settings are in README; the Watch app is unchanged. No data-model change. Checked in the simulators only; the check on the iPhone and Watch is the user's next workout (README, "Manual test — slice 12"). Hand-off: `docs/slices/slice-12-handoff.md`. Design: `docs/superpowers/specs/2026-12-29-slice-12-gym-fixes-design.md`.
13. **New look,** with a map of the muscles trained that day. *After slice 12, together with slice 9.*
   - *Slice 13 as built (30 Dec 2026), with slice 9:* one look on every screen (orange, the system font condensed, new app icons, orange on the Watch and the Lock Screen card). A body drawing with our own checked list of each exercise's main target. The Plan tab shows this week, the body, the days done and the next one, and starts it; the "+" is gone and Muse has a word button. A calendar. An exercise's drawing fills with each ticked set, and rest and walk bars fill with time. The exercise sheet shows the target and your best; History shows each workout's muscles. A muscle map for this week and the average of four, from Plan and Progress. After Finish, a screen fills the trained muscles and shows time, sets and new records, with "Done" to Plan and "See workout" to History. TODO-CHECK The first time Plan shows afterwards, the new muscles fill and the next day's outline draws itself. TODO-CHECK A project skill adds exercises. No data-model change, no new dependency, nothing changed in the inbox. Checked in the simulators; the iPhone check is the user's normal workouts (README, "Manual test — slice 13"). Hand-off: `docs/slices/slice-13-handoff.md`. Design: `docs/superpowers/specs/2026-12-30-slice-13-new-look-design.md`.
14. **More exercises, and showing how each one is done,** with the target muscles highlighted. *After slice 13.* Notes: `docs/slices/slice-14-movement-notes.md`.

Rules: one slice per branch/PR; unit tests for timer, import and prefill logic; manual test note for UI.

## 8. Acceptance checks

- Start Pull day, tick a set with the phone locked: watch counts down the planned rest and buzzes at zero.
- Kill the app mid-workout: reopening restores the session with ticked sets intact.
- Log a full workout in airplane mode: everything works, nothing lost.
- Paste a Muse plan: preview shows the changes; confirming adds them; bad JSON gives a clear error and changes nothing.
- Every plan exercise opens its demo sheet in one tap: the video plays with internet, and the tips show without it.
- Memory: on the iPhone 13, with an active workout, open, play and close a demo 20 times while watching Workout and the `com.apple.WebKit.WebContent` processes in Instruments' Activity Monitor. Memory stays comfortably low, and the process count and memory level off after closing. (Xcode's memory gauge shows only the app's own process, not the web processes that play the video.)

## 9. Answers from Muse (22 Dec 2026)

1. **Import format:** section 5 works; nullable rep ranges and optional plan-day notes added.
2. **Plan:** exported → `data/seed/plan.json`.
3. **History:** exported → `data/seed/history.json`. MoveMate has no confirmed export, but Muse can regenerate this JSON from MoveMate any time.
4. **Demos:** dashboard clips are not licence-cleared — don't bundle them (section 6).
5. **Unilateral rest:** after both sides (section 3).
6. **Connector (slice 8):** Muse supports custom connectors as **REST API + API key** (kept in Muse's secure vault) or MCP servers. Both worked in the test on 26 Dec 2026; the user chose **MCP only** (section 2, item 6).
