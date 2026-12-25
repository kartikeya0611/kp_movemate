# Workout app — build spec

Based on the spec written by Muse (`docs/spec-muse-original.md`, 21 Dec 2026), revised with Claude Code on 22 Dec 2026.

**Goal:** a personal MoveMate-style workout app for iPhone + Apple Watch that costs **$0** to build and run and keeps all data **on the phone**. Headline features:

1. **One-tap, high-quality exercise demos** — exercise names are never confusing.
2. **Play/rest control on Apple Watch** — always know when to start the next set.
3. **Set-by-set logging** — fast, offline, prefilled from last session.
4. **Workouts can be added by me or by Muse** (my AI coach) — Muse writes them, the app imports them.

Target devices: iPhone 13, Apple Watch SE 3.

## 0. Hard constraints

- **$0 running cost.** Free Apple ID (re-install every 7 days is accepted). No paid APIs, no in-app AI service — Muse is the coach. Any future cloud piece must fit a free tier with no card.
- **Local-first.** All data lives on the phone (SwiftData). The app must work fully in airplane mode.
- **Memory-light, but never at the cost of demo quality.** High-quality HEVC video loops (not GIFs), one demo loaded at a time and released on close. No on-device AI models, no heavy third-party SDKs — Apple frameworks first.

## 1. Mac setup checklist

- [x] Homebrew, git, Node, Claude Code, Superpowers plugin
- [x] `gh`, `xcodegen`, `xcbeautify`, `swiftformat` (Homebrew)
- [x] MCP servers in `.mcp.json`: **XcodeBuildMCP** (build/run/screenshot simulators & devices), **Context7** (current Apple docs)
- [x] **Xcode** (27.3 installed) from the Mac App Store, with iOS + watchOS platforms (~30–40 GB). Then `sudo xcode-select -s /Applications/Xcode.app` and `sudo xcodebuild -license accept`.
- [ ] `brew install swiftlint` (needs full Xcode first)
- [ ] `gh auth login`
- [x] Apple ID signed into Xcode (Settings → Accounts) — free "Personal Team" (app installed on the iPhone 13, 22 Dec 2026)
- [ ] Developer Mode on iPhone (Settings → Privacy & Security) and on Watch

Not needed now: Supabase, Cloudflare, any paid account.

## 2. Architecture

1. **iPhone app — SwiftUI.** Plan days, create/edit workouts, active workout, set logging, one-tap demos, rest timer, history, progress, import from Muse.
2. **Watch app — watchOS SwiftUI.** Current set (weight and reps editable with the Crown), next set, tick button, rest countdown with −15 / Skip / +15. Syncs with the phone via WatchConnectivity; the phone holds the master copy, and the Watch keeps working out of reach and catches up later. **The device you tick on owns the rest's alert:** a set ticked on the Watch always buzzes the wrist (its own local notification); a set ticked on the phone alerts on the phone while it is in use, and iOS passes that alert to the Watch when the phone is locked.
3. **Storage — SwiftData on device.** Single source of truth. No backend in v1.
4. **Muse → app: import.** Muse produces workouts/plans in the JSON format in section 5; the app imports via "Import from clipboard" or by opening a `.json` file (share sheet / Files). Also accept CSV plan import later.
5. **HealthKit (later slice).** Write completed workouts (strength training; walking for the incline walk). Ask permission in context. The rest timer must not depend on HealthKit.
6. **Optional later: direct Muse connector.** A tiny free-tier cloud "inbox" (Cloudflare Workers or Supabase free tier) Muse can write to / read from; the app pulls on open and stores locally. Only if copy/paste import becomes a chore. Requires confirming Muse's custom-connector format first.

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

**The plan will change over time.** Muse sends an updated `plan.json`; importing it matches plan days and exercises by name, shows a preview of what's added / changed / removed, and applies only after I confirm. Logged history is never touched by a plan import. I can also edit the plan by hand in the plan editor.

## 4. Screens (v1)

1. **Today / Plan** — the five days, next session highlighted, tap to start.
2. **Plan editor** — add/edit/reorder plan days and exercises, sets, rep range, rest. I can build any workout by hand.
3. **Active workout** — per set: weight, reps, big tick button. Last session prefilled ("Last: 70 kg × 10"). Ticking starts the rest timer with the planned rest. Add an ad-hoc exercise mid-workout.
4. **Exercise demo sheet** — one tap on any exercise name or ▶: high-quality looping video, target muscles, 2–3 form cues. Headline feature.
5. **Rest timer** — countdown on phone and watch, −15 / Skip / +15, haptic + sound at zero, "next: Set 2 · Lat Pulldown". Also on the Lock Screen (Live Activity) — later polish.
6. **Import** — paste or open Muse JSON, preview what will be added/changed, confirm.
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

Rules: exercises matched by name (case-insensitive); import shows a preview and never silently deletes; unknown fields ignored; a validation error names the field and line; importing the same file twice adds nothing twice.

## 6. Exercise demos

High-quality HEVC (`.mov`/`.mp4`) loops bundled in the app for every plan exercise, so demos work offline. Played with AVPlayer, one at a time, released when the sheet closes. Use an openly licensed source **or record my own clips**; record each clip's source and licence in `DATA_SOURCES.md`.

**Exercise thumbnails (decided 22 Dec 2026):** still images beside each exercise from wger drawings, with free-exercise-db photos filling the gaps. These sources are for personal use; some licences are unconfirmed, which the user accepted. Because this repo is **public**, the images are never committed: `scripts/fetch-exercise-images.sh` downloads them into git-ignored `data/exercise-images/`, the build bundles them, and `DATA_SOURCES.md` records each source. Videos stay in slice 5 (wger has CC BY-SA videos for 22 of the 36 exercises).

**Do not reuse the Workout Dashboard's demo clips** — Muse confirmed they came from web image search with unconfirmed licences. Until licensed clips exist, the demo sheet shows muscles + form cues with a placeholder.

## 7. Build order (each slice runs on the real iPhone before the next starts)

1. **Skeleton + seed data.** xcodegen project (iOS + watchOS targets), SwiftData model, seed five plan days, plan list screen. Watch target builds.
2. **Logging + plan editor.** Active workout, tick sets, prefill from last session (load `history.json` here), history. Create/edit workouts by hand. Usable in the gym from here.
   - *Slice 2 as built (22 Dec 2026):* logging shipped first. The hand-made plan editor is deferred to its own slice, "2b", and its timing is up to the user (before slice 3 or later). A phone-only rest countdown (with a notification) arrived early; slice 4 adds the Watch side.
   - *Slice 2b as built (25 Dec 2026):* the plan editor. Edit Plan (from the Plan tab) adds, renames, reorders and deletes days; Edit Day (from Edit Plan or a day) adds exercises from the library, removes and reorders them, and sets sets, rep range and rest. Every change saves at once (a day's name saves on Return or on leaving). Logged workouts are never changed; deleting a day only unlinks them. Design: `docs/superpowers/specs/2026-12-25-slice-2b-plan-editor-design.md`.
3. **Muse import.** Clipboard + file import with preview.
   - *Slice 3 as built (24 Dec 2026):* one Import screen on the Plan tab (Paste, Choose File, or a `.json` opened from Files / the share sheet) detects plan or history and previews it before saving. Plan days in the file replace that day; other days are kept unless "Also remove these days" is on. History skips duplicates, and the last history import can be undone. Design: `docs/superpowers/specs/2026-12-23-slice-3-import-design.md`.
4. **Rest timer + Watch.** Auto-start on tick, watch countdown + haptics, −15/Skip/+15. Test with phone locked in a pocket. (Moved ahead of demos — it's the most-missed feature, and licensed clips aren't sourced yet.)
   - *Slice 4 as built (25 Dec 2026):* the Watch app has a set screen and a rest screen, and syncs both ways with the phone. The phone no longer keeps its screen on during a workout. The Watch app is not yet embedded in the iPhone app, so the first check in section 8 is **pending registration** of the Watch (steps in `docs/slices/slice-4-handoff.md`). Design: `docs/superpowers/specs/2026-12-25-slice-4-rest-watch-design.md`.
5. **Demos.** Demo sheet with HD loops and cues on every plan exercise (placeholder + cues until licensed clips exist).
6. **HealthKit write.** Save completed workouts to Apple Health.
7. **Progress screens** in MoveMate's style, body metrics, Lock Screen rest timer.
8. **Optional: direct Muse connector** (free-tier cloud inbox).

Rules: one slice per branch/PR; unit tests for timer, import and prefill logic; manual test note for UI.

## 8. Acceptance checks

- Start Pull day, tick a set with the phone locked: watch counts down the planned rest and buzzes at zero.
- Kill the app mid-workout: reopening restores the session with ticked sets intact.
- Log a full workout in airplane mode: everything works, nothing lost.
- Paste a Muse plan: preview shows the changes; confirming adds them; bad JSON gives a clear error and changes nothing.
- Every plan exercise opens a sharp demo in one tap, offline.
- Memory: active workout with a demo open stays comfortably low in Xcode's memory gauge on the iPhone 13; no growth after opening/closing 20 demos.

## 9. Answers from Muse (22 Dec 2026)

1. **Import format:** section 5 works; nullable rep ranges and optional plan-day notes added.
2. **Plan:** exported → `data/seed/plan.json`.
3. **History:** exported → `data/seed/history.json`. MoveMate has no confirmed export, but Muse can regenerate this JSON from MoveMate any time.
4. **Demos:** dashboard clips are not licence-cleared — don't bundle them (section 6).
5. **Unilateral rest:** after both sides (section 3).
6. **Connector (slice 8):** Muse supports custom connectors as **REST API + API key** (kept in Muse's secure vault) or MCP servers. Plan: REST + bearer key, e.g. `GET /workouts/recent`, `GET /plan`, `POST /plan`.
