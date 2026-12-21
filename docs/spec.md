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
- [ ] **Xcode** from the Mac App Store, with iOS + watchOS platforms (~30–40 GB). Then `sudo xcode-select -s /Applications/Xcode.app` and `sudo xcodebuild -license accept`.
- [ ] `brew install swiftlint` (needs full Xcode first)
- [ ] `gh auth login`
- [ ] Apple ID signed into Xcode (Settings → Accounts) — free "Personal Team"
- [ ] Developer Mode on iPhone (Settings → Privacy & Security) and on Watch

Not needed now: Supabase, Cloudflare, any paid account.

## 2. Architecture

1. **iPhone app — SwiftUI.** Plan days, create/edit workouts, active workout, set logging, one-tap demos, rest timer, history, progress, import from Muse.
2. **Watch app — watchOS SwiftUI.** Current exercise/set, tick a set, rest countdown with haptics, pause/skip/+30s. Syncs with the phone via WatchConnectivity. **The Watch owns its rest timer** (stores the end time, schedules a local notification) so it keeps counting and buzzes with the phone locked in a pocket.
3. **Storage — SwiftData on device.** Single source of truth. No backend in v1.
4. **Muse → app: import.** Muse produces workouts/plans in the JSON format in section 5; the app imports via "Import from clipboard" or by opening a `.json` file (share sheet / Files). Also accept CSV plan import later.
5. **HealthKit (later slice).** Write completed workouts (strength training; walking for the incline walk). Ask permission in context. The rest timer must not depend on HealthKit.
6. **Optional later: direct Muse connector.** A tiny free-tier cloud "inbox" (Cloudflare Workers or Supabase free tier) Muse can write to / read from; the app pulls on open and stores locally. Only if copy/paste import becomes a chore. Requires confirming Muse's custom-connector format first.

## 3. Data model (SwiftData)

- `Exercise` — id, name, primaryMuscles[], equipment, demoVideoName, formCues[], isUnilateral, defaultRestSeconds
- `PlanDay` — id, name (Pull / Push / Legs / Upper / Delts + Arms), sortOrder
- `PlanExercise` — planDay, exercise, sortOrder, targetSets, repRangeLow, repRangeHigh, restSeconds, notes, supersetGroup (nullable)
- `Workout` — id, planDay (nullable for ad-hoc), startedAt, finishedAt, source (app / museImport / historyImport), notes
- `WorkoutSet` — id, workout, exercise, setIndex, setType (normal / warmup / drop), weightKg (nullable for bodyweight), reps, side (left / right / nil), completedAt, targetRestSeconds, actualRestSeconds
- `BodyMetric` — id, measuredAt, weightKg, waistCm (optional in v1)

`supersetGroup` and `setType` are in the model from day one so supersets/drop/warm-up sets don't need a migration later, even if the UI comes later.

Seed the five plan days from the current split (each ending with the 15-minute incline walk) using Muse's JSON export.

## 4. Screens (v1)

1. **Today / Plan** — the five days, next session highlighted, tap to start.
2. **Plan editor** — add/edit/reorder plan days and exercises, sets, rep range, rest. I can build any workout by hand.
3. **Active workout** — per set: weight, reps, big tick button. Last session prefilled ("Last: 70 kg × 10"). Ticking starts the rest timer with the planned rest. Add an ad-hoc exercise mid-workout.
4. **Exercise demo sheet** — one tap on any exercise name or ▶: high-quality looping video, target muscles, 2–3 form cues. Headline feature.
5. **Rest timer** — full-width countdown on phone and watch, +30s / pause / skip, haptic + sound at zero, "next: Set 2 · Lat Pulldown". Also on the Lock Screen (Live Activity) — later polish.
6. **Import** — paste or open Muse JSON, preview what will be added/changed, confirm.
7. **History** — completed workouts, set by set, editable/deletable; loads gradually as you scroll.
8. **Progress** — styled like MoveMate's progress screens (top set per exercise over time, sessions per week, personal records). Swift Charts.

Watch screens (v1): current exercise + set, tick button, rest countdown. Nothing else.

## 5. Muse import format (draft — confirm with Muse)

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

Rules: exercises matched by name (case-insensitive); import shows a preview and never silently deletes; unknown fields ignored; a validation error names the field and line.

## 6. Exercise demos

High-quality HEVC (`.mov`/`.mp4`) loops bundled in the app for every plan exercise, so demos work offline. Played with AVPlayer, one at a time, released when the sheet closes. Use an openly licensed source; record each clip's source and licence in `DATA_SOURCES.md`.

## 7. Build order (each slice runs on the real iPhone before the next starts)

1. **Skeleton + seed data.** xcodegen project (iOS + watchOS targets), SwiftData model, seed five plan days, plan list screen. Watch target builds.
2. **Logging + plan editor.** Active workout, tick sets, prefill from last session, history. Create/edit workouts by hand. Usable in the gym from here.
3. **Muse import.** Clipboard + file import with preview.
4. **Demos.** Demo sheet with HD loops and cues on every plan exercise.
5. **Rest timer + Watch.** Auto-start on tick, watch countdown + haptics, +30s/pause/skip. Test with phone locked in a pocket.
6. **HealthKit write + history import** (from Muse's dashboard / MoveMate export if available).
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

## 9. Open questions for Muse

1. What exact format can you produce reliably for import? Example workout in JSON (see section 5).
2. Export my 5-day plan as JSON in that format.
3. Export my logged history from the Workout Dashboard (JSON/CSV, set by set). Does MoveMate have an export?
4. Which demo animations does the dashboard use, and what licence?
5. Unilateral exercises: rest after each side, or after both sides?
6. (For slice 8) Custom connector format: MCP server URL or REST + OpenAPI? Which auth methods?
