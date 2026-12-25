# Slice 5: Exercise Demos Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One tap on any exercise opens a sheet with offline do/avoid tips, a YouTube video that loads only when asked for, and a "Find on YouTube" button.

**Architecture:** WorkoutCore reads the guide file and turns an `Exercise` into a plain value, `ExerciseDemo`, so the sheet never holds a database object. The app target has the sheet and a `WKWebView` running YouTube's IFrame Player API. Each screen, not each row, owns its sheet.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, WebKit, Swift Testing (package), XCTest (UI tests), xcodegen.

**Spec:** `docs/superpowers/specs/2026-12-25-slice-5-demos-design.md`

## Global Constraints

- iOS 27.0 minimum. Apple frameworks only, no new dependency, $0.
- No data-model change. Leave `Exercise.demoVideoName` alone.
- Edit `project.yml`, never the `.pbxproj`; run `xcodegen` after changing it or adding a file. Watch embedding stays off.
- Tips never wait for the network. No clip is stored, cached or downloaded.
- YouTube's rules: player at least 200×200 points; nothing drawn over it; playback starts only when it is visible; no Picture in Picture; no background play.
- The page's base URL is `https://` + the lowercased bundle identifier, read from `Bundle.main`. Nothing else about the user is sent.
- Views that take a model guard with `isAlive`.
- UI tests launch with `-uiTestInMemory` and never tap "Play video" or "Find on YouTube".
- **Don't boot a simulator before Task 5.** Until then, compile with `xcodebuild build-for-testing -project Workout.xcodeproj -scheme Workout -destination 'generic/platform=iOS Simulator' | xcbeautify` ("compile check" below; expected: build succeeds, no new warnings).
- Package tests: `cd Packages/WorkoutCore && swift test` (501 passing at the start).
- Use the project skills in their area: swiftui-pro, swift-concurrency-pro, swift-testing-pro. Check Apple APIs with `DocumentationSearch`.
- Commit messages end with the session's attribution lines.

## Review Focus

1. **Exercise names with `+`, `&` or accents:** "Find on YouTube" must search for the whole name. (Test in Task 2.)
2. **An exercise Muse has just added, with no guide and blank form cues:** the sheet still opens, with no empty tip boxes. (Test in Task 2.)
3. **The exercise is removed or replaced while its sheet is open:** the sheet keeps showing what it had, without crashing. (Test in Task 2.)
4. **Opening the sheet with the keyboard up and a weight half-typed:** the typed value is kept. (UI test in Task 4.)
5. **A Muse file is opened from Files while the sheet is open on the day or History screen:** the sheet closes and the import preview appears. (Phone check in Task 5; the app target has no unit tests.)

## File Structure

| File | Responsibility |
|---|---|
| `Packages/WorkoutCore/Sources/WorkoutCore/Demo/VideoProblem.swift` | Why a video can't play; its message; whether retrying helps |
| `…/Demo/ExerciseGuide.swift` | One guide, and the library that finds it by name |
| `…/Demo/ExerciseDemo.swift` | What the sheet shows, copied from an `Exercise` and its guide |
| `App/Demo/YouTubePlayerView.swift` | The web view: loads the player, reports events, sends links out |
| `App/Demo/YouTubePlayerPage.swift` | The small HTML page for one video ID |
| `App/Demo/DemoVideoView.swift` | Play button, loading, player and error states |
| `App/Demo/ExerciseGuides.swift` | Loads the bundled guide file once |
| `App/Demo/ExerciseDemoSheet.swift` | The sheet, and the `.exerciseDemoSheet(_:)` modifier |
| `App/Demo/ExerciseInfoButton.swift` | The ⓘ button |

---

### Task 1: The video player, proven on the iPhone

**Files:**
- Create: `VideoProblem.swift`, `YouTubePlayerPage.swift`, `YouTubePlayerView.swift`, `DemoVideoView.swift` (paths above)
- Test: `Packages/WorkoutCore/Tests/WorkoutCoreTests/VideoProblemTests.swift`

**Interfaces:**
- Produces: `public enum VideoProblem: Equatable, Sendable { case needsInternet, unavailable, cantPlay }` with `init(youTubeErrorCode: Int)`, `var message: String`, `var canRetry: Bool`
- Produces: `struct DemoVideoView: View { let videoID: String }`

- [ ] **Step 1: Write the failing tests**

```swift
@Test(arguments: [2, 100, 101, 150]) func removedOrBlockedVideosAreUnavailable(code: Int) {
    #expect(VideoProblem(youTubeErrorCode: code) == .unavailable)
}
@Test(arguments: [5, 153, 999]) func otherCodesCantPlay(code: Int) {
    #expect(VideoProblem(youTubeErrorCode: code) == .cantPlay)
}
@Test func messagesAndRetry() {
    #expect(VideoProblem.needsInternet.message == "This video needs internet.")
    #expect(VideoProblem.unavailable.message == "This video isn't available any more.")
    #expect(VideoProblem.cantPlay.message == "This video can't play right now.")
    #expect(VideoProblem.needsInternet.canRetry && VideoProblem.cantPlay.canRetry && !VideoProblem.unavailable.canRetry)
}
```

- [ ] **Step 2: Run `swift test --filter VideoProblemTests`.** Expected: fails to compile, `VideoProblem` not found.
- [ ] **Step 3: Implement `VideoProblem`,** then run the filter again. Expected: PASS.
- [ ] **Step 4: Write `YouTubePlayerPage.html(videoID: String, origin: String) -> String`.** A black, margin-free page with a full-size `<div id="player">` that loads `https://www.youtube.com/iframe_api` and creates `YT.Player` with `playerVars` `playsinline: 1, rel: 0, origin: origin`. It posts JSON-compatible dictionaries to a message handler named `player`:

| JavaScript event | Message |
|---|---|
| API script's `onerror` | `{type: "offline"}` |
| `onReady` (first calls `mute()`, then `playVideo()`) | `{type: "ready"}` |
| `onError` | `{type: "error", code: event.data}` |

  Autoplay being blocked needs no message: YouTube's own play button is then showing.

- [ ] **Step 5: Write `struct YouTubePlayerView: UIViewRepresentable { let videoID: String; let onReady: () -> Void; let onProblem: (VideoProblem) -> Void }`:**
  - Configuration: `allowsInlineMediaPlayback = true`, `mediaTypesRequiringUserActionForPlayback = []`, `allowsPictureInPictureMediaPlayback = false`, `websiteDataStore = .nonPersistent()`.
  - Not opaque, clear background, scrolling off, so a spinner behind it shows through until the page paints.
  - Loads with `loadHTMLString(_:baseURL:)` and the base URL from Global Constraints; `origin` is the same address.
  - Navigation: subframes load freely. In the main frame only our own page loads. Any other `http(s)` address, and any new-window request, opens through `UIApplication.shared.open` if the user tapped it, and is cancelled either way.
  - `webViewWebContentProcessDidTerminate` reports `.cantPlay`.
  - The user content controller holds its handler strongly, so register a small object with a weak link to the coordinator. `dismantleUIView` removes the handler, clears the delegates, stops loading and loads an empty page.
- [ ] **Step 6: Write `DemoVideoView`** with states idle, loading, ready and failed(`VideoProblem`), in a 16:9 area:
  - Idle: "Play video" button (`play.fill`) and "Needs internet" below it. No web view exists.
  - Loading: `ProgressView` **behind** the player, never on top. After 10 seconds without `ready`, failed(`.needsInternet`). The timer is a `.task(id:)`, so closing the sheet cancels it.
  - Failed: the message, "The tips above still work.", and "Try again" when `canRetry`. The web view is gone. Trying again makes a new one.
  - When `scenePhase` becomes `.background`, return to idle, which frees the player.
- [ ] **Step 7: Run `xcodegen`, then the compile check.**
- [ ] **Step 8: Commit** ("Slice 5: YouTube player").
- [ ] **Step 9: Prove it on the iPhone. The coordinating session does this with the user, not a subagent.** Put `DemoVideoView(videoID: "EUIri47Epcg")` on the Progress tab temporarily, without committing, and run it on the phone through the Xcode MCP. With music playing, check:
  - the video starts, muted and inside the app, and the music keeps going;
  - YouTube's sound and full-screen buttons work, and full screen comes back cleanly;
  - tapping the YouTube logo leaves the app instead of loading a page in the player;
  - in airplane mode the message and "Try again" appear, and "Try again" works once back online;
  - after the video ends, the phone locks by itself.

  Undo the temporary edit (`git status` is clean). **If the video can't play inside the app, stop and go back to the user.**

### Task 2: Guides, and what the sheet shows

**Files:**
- Create: `ExerciseGuide.swift`, `ExerciseDemo.swift`
- Test: `Packages/WorkoutCore/Tests/WorkoutCoreTests/ExerciseGuideTests.swift`, `ExerciseDemoTests.swift`
- Modify: `Packages/WorkoutCore/Tests/WorkoutCoreTests/TestSupport.swift` (add `exerciseGuidesData() throws -> Data`, like `seedPlanData()`)

**Interfaces:**
- Produces: `public struct ExerciseGuide: Decodable, Equatable, Sendable { exercise: String, youtubeVideoID: String?, doTips: [String], avoidTips: [String] }` (JSON keys `do` and `avoid`)
- Produces: `public struct ExerciseGuideLibrary: Sendable { init(data: Data) throws; static let empty; func guide(for name: String) -> ExerciseGuide? }`. The first guide wins if a name appears twice.
- Produces: `public struct ExerciseDemo: Identifiable, Equatable, Sendable { name, equipment: String; muscles, doTips, avoidTips: [String]; isPerSide: Bool; videoID: String?; var id: String { name }; init(exercise: Exercise, library: ExerciseGuideLibrary); var searchURL: URL }`

- [ ] **Step 1: Write the failing tests**

```swift
// ExerciseGuideTests
@Test func everyPlanExerciseHasACompleteGuide() throws {
    let library = try ExerciseGuideLibrary(data: exerciseGuidesData())
    // for each exercise name in seedPlanData(), decoded with PlanFile:
    let guide = try #require(library.guide(for: name), "\(name) has no guide")
    #expect(guide.doTips.count == 2 && guide.avoidTips.count == 2)
    #expect(guide.youtubeVideoID?.wholeMatch(of: /[A-Za-z0-9_-]{11}/) != nil)
}
@Test func lookupIgnoresCaseAndOuterSpaces()   // " lat PULLDOWN " finds "Lat Pulldown"
@Test func unknownNameHasNoGuide()             // guide(for: "Sled Push") == nil
@Test func brokenFileThrows()                  // init(data: Data("{".utf8)) throws

// ExerciseDemoTests
@Test func guideTipsReplaceFormCues()          // tips and video come from the guide, not from formCues
@Test func withoutAGuideFormCuesAreTheDoTips() // avoidTips == [], videoID == nil
@Test func blankFormCuesAreDropped()           // formCues ["", "  ", " Chest up "] -> doTips == ["Chest up"]
@Test func badVideoIDIsDropped()               // a guide with ID "\"><script>" -> videoID == nil
@Test func perSideIsForStrengthOnly()          // unilateral strength true; unilateral cardio false
@Test func demoOutlivesItsExercise()           // delete the exercise and save; the demo still equals a copy taken before
@Test(arguments: [
    ("Lat Pulldown", "https://www.youtube.com/results?search_query=Lat%20Pulldown"),
    ("Curl + Press & Hold", "https://www.youtube.com/results?search_query=Curl%20%2B%20Press%20%26%20Hold"),
    ("Développé", "https://www.youtube.com/results?search_query=D%C3%A9velopp%C3%A9")
]) func searchLink(name: String, expected: String)   // demo.searchURL.absoluteString == expected
```

- [ ] **Step 2: Run `swift test --filter "ExerciseGuideTests|ExerciseDemoTests"`.** Expected: fails to compile.
- [ ] **Step 3: Implement both files.** Look names up with `NameKey.key`. Check the video ID (11 characters from `A–Z a–z 0–9 _ -`) in `ExerciseDemo.init`, because it is placed in a web page. `URLComponents` leaves `+` as it is and YouTube reads that as a space, so encode it as `%2B`.
- [ ] **Step 4: Run all package tests.** Expected: PASS, none of the original 501 broken.
- [ ] **Step 5: Commit** ("Slice 5: read exercise guides").

### Task 3: The sheet, opened from the day screen and History

**Files:**
- Create: `ExerciseGuides.swift`, `ExerciseDemoSheet.swift`
- Modify: `project.yml` (add `data/exercise-guides.json` to the Workout target, `buildPhase: resources`, like `plan.json`)
- Modify: `App/Plan/ExerciseImage.swift`, `App/Plan/ExerciseRow.swift`, `App/Plan/DayDetailView.swift`, `App/History/WorkoutDetailView.swift`, `App/Workout/AppState.swift`, `App/RootView.swift`
- Test: Create `UITests/ExerciseDemoUITests.swift`

**Interfaces:**
- Consumes: `DemoVideoView` (Task 1), `ExerciseDemo`, `ExerciseGuideLibrary` (Task 2)
- Produces: `enum ExerciseGuides { static let library: ExerciseGuideLibrary; static func demo(for: Exercise) -> ExerciseDemo }`. If the file is missing or broken it logs an error and uses `.empty`.
- Produces: `extension View { func exerciseDemoSheet(_ demo: Binding<ExerciseDemo?>, onDismiss: (() -> Void)? = nil) -> some View }`
- Produces: `AppState.demo: ExerciseDemo?`, used by the screens with nothing covering them (day screen and History)
- Produces: `ExerciseImage(name: String, equipment: String, size: CGFloat)`; the existing `ExerciseImage(exercise:size:)` keeps working

- [ ] **Step 1: Write the UI test `testDaySheetShowsTips`.** Open Day 1, tap Lat Pulldown, then assert that these exist: "Do this", "Drive elbows down toward hips", "Chest up, slight lean back", "Avoid this", "Leaning far back or swinging", "Shrugging shoulders as you pull", and the buttons "Play video" and "Find on YouTube". Tap "Close"; the day screen is back.
- [ ] **Step 2: Build the sheet** in the approved order: picture (64 pt), name, muscles (capitalised, joined with ", ") and the "per side" tag; "Do this" (lime, checkmarks); "Avoid this" (red, crosses); video; "Find on YouTube". It scrolls, uses the large detent, has a "Close" button, and uses `Theme`. A section with nothing in it is left out. Each tip box reads well in VoiceOver, with its title as a header. "Find on YouTube" uses `openURL` with `demo.searchURL`.
- [ ] **Step 3: Open it from the day screen and History.** The whole `ExerciseRow` becomes a plain-style button on the day screen, keeping its combined VoiceOver label and adding the hint "Shows how to do it". In `WorkoutDetailView` the exercise name becomes a button with the same hint. With no exercise (deleted from the library) neither is tappable. Both set `appState.demo`; `RootView` presents it.
- [ ] **Step 4: Handle a Muse file arriving while it's open.** In `AppState.openImport`, if `demo != nil`: store the data in `pendingImportData`, set `demo = nil` and return. `RootView`'s demo sheet has `onDismiss: appState.openPendingImportIfAny`. Add `appState.demo == nil` to the root error alert's `isActive`.
- [ ] **Step 5: Fix UI-test helpers affected by the row now being a button** (`dayScreenRow` in `PlanEditorUITests`, and "Lat Pulldown" in `PlanScreensUITests`), without weakening what they check.
- [ ] **Step 6: `xcodegen`, compile check, and check the built app contains `exercise-guides.json`.** Render the sheet's previews (with a guide; without a guide; largest text size).
- [ ] **Step 7: Commit** ("Slice 5: exercise demo sheet").

### Task 4: The workout, the picker and the plan editor

**Files:**
- Create: `ExerciseInfoButton.swift`
- Modify: `App/Workout/ActiveWorkoutView.swift`, `ExerciseBlockView.swift`, `FoldedExerciseRow.swift`, `ExercisePickerSheet.swift`, `App/Plan/Editor/DayEditorView.swift`
- Test: `UITests/ExerciseDemoUITests.swift`

**Interfaces:**
- Consumes: `ExerciseGuides.demo(for:)`, `.exerciseDemoSheet(_:onDismiss:)` (Task 3)
- Produces: `struct ExerciseInfoButton: View { let name: String; let action: () -> Void }`: `info.circle`, lime, at least 44×44 pt touch area, `.borderless` so it works inside list rows, VoiceOver label "How to do \(name)"

- [ ] **Step 1: Write the UI tests:**
  - `testWorkoutSheetKeepsTypedWeight`: start Pull, type 70 in "Kilograms, set 1", tap the exercise's name with the keyboard still up, see "Do this", close; the field still reads 70.
  - `testFoldedRowInfoButton`: tick every Lat Pulldown set so it folds, tap "How to do Lat Pulldown", see "Do this", close; the row is still folded, and tapping the row still unfolds it.
  - `testPickerInfoButtonDoesNotPick`: in Add Exercise tap "How to do Lat Pulldown", see "Do this", close; the picker is still open. Then tap the row; the exercise is added.
  - `testEditDayInfoButton`: the same button in Edit Day opens the sheet, and tapping the row still opens its sets and rest.
- [ ] **Step 2: Implement.** Each of the three screens has its own `@State private var demo: ExerciseDemo?` and one `.exerciseDemoSheet($demo)`; rows only call a closure. In `ActiveWorkoutView`, set `focus = nil` before opening. In `ExerciseBlockView` only the picture and name are the button; the notes and ⋯ menu stay outside it. In `FoldedExerciseRow` the ⓘ sits beside the fold button, never inside it. The rest of the row must still toggle, and the row should not grow visibly taller.
- [ ] **Step 3: Compile check,** and render the folded row and picker previews.
- [ ] **Step 4: Commit** ("Slice 5: demos in the workout, picker and plan editor").

### Task 5: Checks, docs and hand-off (coordinating session, with the user)

**Files:**
- Modify: `README.md`, `docs/spec.md` (§7 item 5), `DATA_SOURCES.md` and `data/exercise-guides.json` if a video is replaced
- Create: `docs/slices/slice-5-handoff.md` (after the merge)

- [ ] **Step 1: README.** Add "Adding an exercise's tips and video" (the fields in `data/exercise-guides.json`, exactly 2 + 2 tips, how to choose a video, update `DATA_SOURCES.md`, run `swift test`) and "Manual test — slice 5" with the checks in Step 4 as unticked boxes. Add "Slice 5 as built" to the spec. Commit.
- [ ] **Step 2: Agree a time with the user, then run all UI tests on one simulator** (nothing may be copied on the Mac meanwhile). Shut it down straight after. Expected: all pass.
- [ ] **Step 3: Whole-branch review;** fix what it finds.
- [ ] **Step 4: On the iPhone, with the user:**
  - All 36 videos play, show the right exercise and agree with the tips. Look hardest at Treadmill Incline Walk, Cable Lateral Raise and Hanging Leg Raises. Replace any that fail and record why.
  - In airplane mode, the tips show everywhere and the video says it needs internet.
  - Music keeps playing when the sheet opens and when a video plays.
  - The phone locks by itself after the video ends, after a pause, and after the sheet closes.
  - A rest that runs out behind the open sheet still alerts, and the rest bar is right afterwards.
  - "Find on YouTube" opens the right search, also for an exercise with no guide.
  - Opening a Muse file from Files while the sheet is open shows the import preview.
  - Memory in Xcode's gauge doesn't keep growing over 20 opens, plays and closes.
  - VoiceOver and the largest text size work on the sheet and the ⓘ buttons.
- [ ] **Step 5: superpowers:finishing-a-development-branch:** merge to `main`; ask before pushing. Then write and commit the hand-off note (don't edit `docs/roadmap.md`).
