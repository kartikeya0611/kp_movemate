# Slice 13 Part A: New Look, Muscle Drawing and Plan Tab Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The app turns orange and condensed, every plan exercise has a checked muscle drawing, and the Plan tab shows what is done this week, what is next and a calendar.

**Architecture:** WorkoutCore holds everything that can be right or wrong: body parts, the exercise list, the name table, the drawing's shapes, the week's rules and the calendar's days. The app only draws. Large bodies are drawn live in a `Canvas`; small ones are rendered once per look into an `NSCache`. Nothing new is stored: done, next and trained are worked out from the workouts.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, CoreGraphics, Swift Testing, XCTest, xcodegen, Python 3 (one script that makes the drawing's data file).

**Spec:** `docs/superpowers/specs/2026-12-30-slice-13-new-look-design.md`. Pictures: `docs/superpowers/specs/slice-13-mockups/`.

## Global Constraints

- Work in `/Users/coditas/Desktop/kp_projects/kp_movemate`, branch `slice-13a-look-and-plan`. Never push. Never install anything on the real iPhone in this part.
- Simulator: **iPhone 17e** (`D360B071-8817-4BB4-988A-230D806C189C`), the iPhone 13's size. Shut it down after use if you booted it.
- $0, Apple frameworks only, no bundled fonts, airplane mode, dark and portrait only. No stored field, no backup format change. Don't touch `inbox/`, the plan and history file formats, `ActivityCardPresenter`, `RestController`, alert timing, or Watch embedding in `project.yml`.
- Edit `project.yml`, never `.pbxproj`; run `xcodegen` after adding or removing a file.
- **A wrong muscle must never be lit.** Only main targets, never helper muscles. Unknown names light nothing. Never guess from an exercise's name.
- Colours: background `#0D1014`, surface `#181D24`, control `#232B35`, raised `#2A323D`, accent `#FF6A3D`, text on accent `#1A0700`, warm text `#FFB08F`, secondary text `#9AA7B5`, bright `#E6EDF5`. Body: figure `#232B35`, muscles `#36414E`; on a card `#3A4654` and `#55636F`.
- At most one full-width orange button per screen. Destructive actions keep the system red.
- Never colour alone: a tick, "Next", a number or a name always says the same.
- The app's words stay ("Do this", "Previous"), except "Start Legs" for "Start Workout" and day cards without "Day 1 ·" on screen (VoiceOver still says it).
- Largest text: rows stack and pages scroll; nothing is cut off. Reduce Motion: no zoom.
- Every view that reads a stored model checks `isAlive` first, as the existing ones do. Every save and delete stays on the main actor.
- The repo is public: made-up data only. Never commit `Local.xcconfig`, `data/seed/history.json` or `data/exercise-images/*.jpg`.
- UI tests keep what they check; only the way there changes. Never weaken one.
- Compile check: `set -o pipefail; xcodebuild build-for-testing -project Workout.xcodeproj -scheme Workout -destination 'generic/platform=iOS Simulator' | xcbeautify --quiet` (succeeds, no new warnings).
- Package tests: `cd Packages/WorkoutCore && swift build --build-tests && (swift test --skip-build --skip MuseExportTests & swift test --skip-build --filter MuseExportTests & wait)`. Read both results.
- UI tests: run only the classes a task names, by `-only-testing:WorkoutUITests/<Class>`. The full set runs once, in Task 9.
- Check Apple APIs with the Xcode MCP's `DocumentationSearch`. Skills: swiftui-pro, swiftdata-pro, swift-testing-pro.
- Commit messages end with `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`.

## Review Focus

1. **Muse or the editor removes the day that is "Next" while Plan is on screen:** the following day becomes next, no crash. (Task 5)
2. **A workout runs from Sunday 23:30 into Monday:** it belongs to Sunday, in the week row, the calendar and "done". (Task 5)
3. **Muse sends muscle names in odd spelling (" Lats ", "GLUTES", "rhomboid stuff"):** known ones light, the rest is ignored. (Task 2)
4. **The iPhone's region starts weeks on Sunday:** week row and calendar still start on Monday, and the ticks sit under the right dates. (Task 5)
5. **Two plan days share a name, or a day has no exercises:** done and next go by the day itself; the empty day shows a grey body and can still be started. (Task 5, Task 7)

## File Structure

| File | Responsibility |
|---|---|
| `App/Theme.swift`, `App/CondensedBars.swift` | Colours; the condensed font in navigation and tab bars |
| `App/AccentButton.swift`, `App/AccentTextButton.swift` | The former `Lime…` buttons |
| `Packages/WorkoutCore/Sources/WorkoutCore/Body/BodyPart.swift` | Parts, muscles, sides |
| `…/Body/MuscleNames.swift`, `MuscleTargets.swift` | Names to parts; the exercise list |
| `…/Body/BodyDrawing.swift`, `PathReader.swift` | The shapes |
| `…/Body/BodyCrop.swift` | Which side and which area a small drawing shows |
| `…/Body/TrainedParts.swift` | Parts trained by workouts, or targeted by a day |
| `…/Display/PlanWeek.swift`, `CalendarMonth.swift` | Done and next; months, days and marks |
| `data/exercise-muscles.json`, `data/body-drawing.json`, `data/body-drawing-LICENSE.txt` | The data |
| `scripts/make-body-drawing.py` | Makes `body-drawing.json` from the saved source files |
| `App/Body/` | `BodyLibrary`, `BodyView`, `BodyThumbnail`, `BodyPalette`, `ExerciseTargetPicture` |
| `App/Calendar/` | `CalendarView`, `CalendarMonthView`, `CalendarDayCell`, `CalendarWorkoutRow` |
| `App/Plan/` | `PlanRoute`, `PlanWeekView`, `WeekRow`, `BodyLegend`, `PlanDayCard`, `DayCardRow`, `StartWorkoutButton`; `PlanGreetingView`, `WeekStripView`, `WeekDayView` go |

---

### Task 1: Orange and condensed

**Files:** Modify `App/Theme.swift`, `App/RootView.swift`, `App/Resources/Assets.xcassets/AccentColor.colorset/Contents.json`, and every file that uses `Theme.lime` or black text on it (about 45, `App/` and `Widgets/`). Rename `App/Backup/LimeButton.swift` → `App/AccentButton.swift`, `LimeTextButton.swift` → `App/AccentTextButton.swift`. Create `App/CondensedBars.swift`.

**Produces:** `Theme.accent`, `.onAccent`, `.warm`, `.secondaryText`, `.bright`, `.background`, `.surface`, `.control`, `.raised`, `.softRed` (all `static let … : Color`); `AccentButton`, `AccentTextButton` (same parameters as before); `CondensedBars.install()`.

- [ ] Replace the values in `Theme` with the Global Constraints' colours and rename `lime` to `accent` everywhere. `.foregroundStyle(.black)` or `.tint(.black)` on an accent background becomes `Theme.onAccent`; `PlayMark` included. Set `AccentColor` to `#FF6A3D`. `Theme.cardGradient` and its tints stay only until Task 8 removes the last use. The Watch's colours are part B.
- [ ] Put `.fontWidth(.condensed)` on `RootView`'s outermost view and on `StoreErrorView`. `CondensedBars.install()`, called first in `WorkoutApp.init`, sets the title, large title, button and tab item fonts of `UINavigationBar`, `UIBarButtonItem` and `UITabBarItem` to the condensed width of the same text styles, scaled with `UIFontMetrics`. It must not change the bars' backgrounds. Check that sheets and the full-screen cover are condensed too; put the modifier on their content if not.
- [ ] `grep -rnE 'lime|Lime' App Widgets Shared '--include=*.swift'` prints nothing.
- [ ] Compile check. Boot the simulator, run `LoggingUITests` and `BackupUITests`, and look at pictures of Plan, a workout, History, Progress and Muse: no lime, no black text left on orange by mistake, nothing newly cut off.
- [ ] Commit: "Slice 13a: orange accent, new surfaces and the condensed system font".

### Task 2: Which part each exercise trains

**Files:** Create `Body/BodyPart.swift`, `Body/MuscleNames.swift`, `Body/MuscleTargets.swift`, `data/exercise-muscles.json`. Modify `project.yml` (bundle the JSON beside `exercise-guides.json`), `Tests/…/TestSupport.swift` (`exerciseMusclesData()`, like `exerciseGuidesData()`). Test: create `MuscleTargetsTests.swift`, `MuscleNamesTests.swift`.

**Produces:**

```swift
public enum BodySide: String, Sendable, CaseIterable { case front, back }

public enum Muscle: String, CaseIterable, Sendable {   // `name` in the spec's words, in this order
    case chest, frontShoulder, sideShoulder, rearShoulder, biceps, triceps, forearms, lats, upperBack,
         upperTraps, lowerBack, abs, sideAbs, quads, hamstrings, glutes, innerThighs, calves
    public var name: String { get }                    // "Chest", "Front shoulder", … "Inner thighs", "Calves"
    public var parts: [BodyPart] { get }
}

public enum BodyPart: String, CaseIterable, Codable, Sendable {
    case upperChest, lowerChest, frontShoulder, sideShoulder, rearShoulder, bicepsLong, bicepsShort, upperForearm,
         tricepsLong, tricepsRest, lats, upperBack, upperTraps, lowerBack, upperAbs, lowerAbs, sideAbs,
         outerQuad, innerQuad, middleQuad, hamstrings, mainGlutes, upperGlutes, sideGlutes, innerThighs,
         upperCalf, lowerCalf
    public var muscle: Muscle { get }
    /// The side a small drawing shows it on.
    public var mainSide: BodySide { get }
}

public struct MuscleTarget: Equatable, Sendable { public let parts: Set<BodyPart>; public let words: String? }

public enum MuscleNames { public static func target(for names: [String]) -> MuscleTarget }

public struct MuscleTargets: Sendable {
    public static let empty: MuscleTargets
    public init(data: Data) throws
    /// The list first, by name, ignoring case and outer spaces; otherwise `MuscleNames`.
    public func target(exercise name: String, muscles: [String]) -> MuscleTarget
    @MainActor public func target(for exercise: Exercise?) -> MuscleTarget      // nil: no parts, no words
}
```

`mainSide` is `.back` for rear shoulder, both triceps, lats, upper back, upper traps, lower back, hamstrings, all glutes and both calves; `.front` for the rest.

**The list:** `{"version": 1, "exercises": [{"exercise", "parts", "words", "basis", "source"}]}`. Parts, basis and sources come from the spec's two passages; `source` is empty for `usual` and `choice`. The words, exactly as in the approved pictures:

| Words | Exercises |
|---|---|
| Lats | Lat Pulldown, Single-Arm Cable Lat Pulldown, Straight-Arm Pulldown, Pull-Up |
| Upper back + lats | Chest-Supported Dumbbell Row, Cable Seated Row |
| Rear shoulder / Rear shoulder + upper back | Machine Reverse Fly / Cable Rope Face Pull |
| Upper traps | Dumbbell Shrugs |
| Biceps, long head (outer) | Incline Dumbbell Curl |
| Biceps, short head (inner) | Preacher Curl (EZ Bar), Dumbbell Concentration Curls |
| Whole biceps / Biceps + upper forearm | Cable Biceps Curl / Dumbbell Hammer Curl |
| Upper chest | Dumbbell Incline Bench Press, Incline Press Machine, Low-to-High Cable Fly |
| Whole chest | Machine Chest Press, Pec Deck Fly |
| Front + side shoulder / Side shoulder | Machine Shoulder Press / Cable Lateral Raise, Machine Lateral Raise |
| Triceps, long head / Whole triceps | Cable Overhead Triceps Extension / Cable Rope Triceps Pushdown |
| Outer + inner quads, glutes | Machine Hack Squat, Leg Press |
| Middle quad / Hamstrings / Glutes | Seated Leg Extension / Lying Leg Curl / Smith Machine Hip Thrust |
| Side + upper glutes / Inner thighs | Machine Hip Abduction (Seated) / Machine Hip Adduction (Seated) |
| Upper calf / Lower calf | Dumbbell Standing Calf Raise / Machine Seated Calf Raise |
| Upper abs / Lower abs / Side abs | High Cable Kneeling Crunch / Hanging Leg Raises / Cable Wood Chop |
| Cardio | Treadmill Incline Walk (no parts) |

**The name table** (matched with `NameKey.key`; words in brackets, several joined with ", ", only the first with a capital):

- chest, pecs, pectorals → both chest parts (Chest); upper chest; lower chest
- front, side and rear: "delts", "delt", "deltoid", "deltoids", "shoulder", "shoulders", also "anterior", "lateral"/"middle"/"medial" and "posterior" for the three (Front / Side / Rear shoulder); delts, deltoids, shoulders → all three (Shoulders)
- biceps, bicep; triceps, tricep; brachioradialis (Upper forearm); forearms, forearm → upper forearm (Forearms)
- lats, lat, latissimus dorsi; upper back, mid back, middle back, rhomboids, middle traps, mid traps → upper back; back → lats and upper back (Back); traps, trapezius, upper traps (Upper traps); lower back, erector spinae, spinal erectors
- abs, abdominals, core → both (Abs); upper abs; lower abs; obliques, side abs (Side abs)
- quads, quadriceps → all three (Quads); hamstrings, hams; glutes, gluteus maximus → main and upper (Glutes); glute medius, gluteus medius, abductors, hip abductors → side glutes (Side glutes); adductors, hip adductors, inner thighs, inner thigh (Inner thighs)
- calves, calf → both (Calves); gastrocnemius (Upper calf); soleus (Lower calf)
- cardio → nothing, no words. Anything else, "lower traps" included → ignored

- [ ] Write the failing tests:

```swift
@Test func everyPlanAndGuideExerciseIsInTheList()      // names of plan.json ∪ exercise-guides.json == names in the list, both ways; 37
@Test func everyEntryIsComplete()                      // valid parts, words not blank, basis is studied/usual/choice; studied has a source
@Test func onlyTheWalkLightsNothing()
@Test(arguments: [("Dumbbell Incline Bench Press", [.upperChest], "Upper chest"), ("Leg Press", [.outerQuad, .innerQuad, .mainGlutes, .upperGlutes], "Outer + inner quads, glutes"), ("Cable Rope Triceps Pushdown", [.tricepsLong, .tricepsRest], "Whole triceps"), ("Machine Seated Calf Raise", [.lowerCalf], "Lower calf")])
func approvedTargets(…)
@Test func listWinsOverStoredMuscles()                 // " LEG press ", ["biceps"] → the list's quads and glutes
@Test func all20SeedNamesAreKnown()                    // every primaryMuscles value in plan.json except "cardio" gives parts
@Test func oddSpellingsAndUnknownNames()               // [" Lats ", "GLUTES", "rhomboid stuff"] → lats, main and upper glutes; words "Lats, glutes"
@Test func unknownOnlyLightsNothing()                  // ["neck"], [] → no parts, words nil
@Test func neverGuessesFromTheName()                   // "Biceps Blaster", [] → no parts
@Test func everyPartBelongsToOneMuscle()               // Muscle.allCases.flatMap(\.parts) has each BodyPart exactly once
```

- [ ] Run them (fail), implement, run the package tests (pass), run `xcodegen`, compile check.
- [ ] Commit: "Slice 13a: the checked list of what each exercise trains".

### Task 3: The body's shapes

**Files:** Create `scripts/make-body-drawing.py`, `data/body-drawing.json`, `data/body-drawing-LICENSE.txt` (copy of `slice-13-mockups/MuscleMap-LICENSE.txt`), `Body/PathReader.swift`, `Body/BodyDrawing.swift`, `Body/BodyCrop.swift`. Modify `project.yml`, `TestSupport.swift` (`bodyDrawingData()`). Test: create `BodyDrawingTests.swift`, `BodyCropTests.swift`.

**Produces:**

```swift
public struct BodyDrawing: Sendable {
    public struct Shape: Sendable { public let part: BodyPart?; public let path: CGPath }   // nil: drawn, never lit
    public static let size = CGSize(width: 1024, height: 1536)
    public init(data: Data) throws
    public func outline(_ side: BodySide) -> CGPath
    public func shapes(_ side: BodySide) -> [Shape]
}
public enum PathReader { public static func path(_ text: String) throws -> CGPath }        // M, L, C, Z, absolute, repeated numbers allowed
public enum BodyCrop: Hashable, Sendable {
    case whole, torso, core, legs
    public var rect: CGRect { get }          // whole: the full size; torso (200,190,624,570); core (260,300,504,460); legs (290,620,444,740)
    public static func best(for parts: Set<BodyPart>) -> BodyCrop
    public static func side(for parts: Set<BodyPart>) -> BodySide
}
```

- `side`: the `mainSide` most parts have; a tie or no parts is front.
- `best`: no parts → whole; only abs and side abs → core; only quads, hamstrings, glutes, inner thighs, calves → legs; only other parts → torso; a mix of legs with anything else → whole; abs with other upper parts → torso.

**The script** reads the two files in `slice-13-mockups/body-source/`, splits each shape into pieces at every `M`, gives each piece the part from the spec's table (position in `MUSCLES`, then piece, both from 0), and writes `{"version": 1, "front": {"outline", "shapes": [{"part", "d"}]}, "back": …}`. A split shape gets `"cut"`, `"inside"` and `"outside"` instead of `"part"`; `BodyDrawing` turns it into two real shapes with `CGPath.intersection` and `.subtracting` when it loads. The cuts, for the half with small x (mirror for the other half: x → 1023.5 − x):

- Chest (2, and 3 mirrored): inside `upperChest`, outside `lowerChest`, cut `M340 300 L512 300 L512 350 C470 352 420 372 385 405 L340 420 Z`
- Biceps (11, and 6 mirrored): inside `bicepsLong`, outside `bicepsShort`, cut `M240 340 L360.6 340 L290.1 600 L240 600 Z` (the spec's line, made longer at both ends)

It stops with an error if a command other than M, L, C, Z appears, or a number in the table has no shape.

- [ ] Write the failing tests:

```swift
@Test func everyPartIsDrawn()                          // each BodyPart has a non-empty shape on its mainSide
@Test func partsAreOnBothHalves()                      // union bounds of each part reach both sides of x = 511.75
@Test func upperChestIsAboveLowerChest()               // midY; and their intersection is empty (area < 1)
@Test func longHeadIsTheOuterHalfOfTheBiceps()         // left half: bicepsLong.midX < bicepsShort.midX; mirrored on the right
@Test func kneecapsAndShinsBelongToNoPart()            // the pieces of front 19, 20, 24 and 25 the table doesn't name have part nil
@Test func shapesStayInsideTheDrawing()
@Test func readerHandlesRepeatedCurvesAndRejectsOthers()  // "M0 0C1 1 2 2 3 3 4 4 5 5 6 6Z" ok; "M0 0Q1 1 2 2" throws
@Test func cropsAndSides()                             // Leg Press front/legs; Cable Rope Face Pull back/torso; calf back/legs; Hanging Leg Raises front/core; upperChest+hamstrings whole; [] front/whole
```

- [ ] Run them (fail), write the script, run it, implement, run the package tests (pass), `xcodegen`, compile check.
- [ ] Commit: "Slice 13a: the body drawing, matched to our own parts".

### Task 4: Drawing the body in the app

**Files:** Create `App/Body/BodyLibrary.swift`, `BodyPalette.swift`, `BodyView.swift`, `BodyThumbnail.swift`, `ExerciseTargetPicture.swift`, `App/Body/TargetPreviews.swift` (`#if DEBUG`).

**Consumes:** Tasks 2 and 3. **Produces:**

```swift
enum BodyLibrary {                                     // read once, like ExerciseGuides; .empty / nil and a log line if broken
    static let targets: MuscleTargets
    static let drawing: BodyDrawing?
}
enum BodyPalette: Hashable { case onBackground, onCard }
struct BodyView: View {                                // live, for large bodies
    let side: BodySide; var lit: Set<BodyPart> = []; var outlined: Set<BodyPart> = []; var palette = BodyPalette.onBackground
}
struct BodyThumbnail: View {                           // from the store of finished pictures
    enum Tint: Hashable { case accent, white }
    let parts: Set<BodyPart>; let side: BodySide; let crop: BodyCrop; var tint = Tint.accent; let size: CGSize
}
struct ExerciseTargetPicture: View { let exercise: Exercise?; var size: CGFloat = 52 }
```

- `BodyView` keeps the drawing's proportions, fills lit parts with accent, and strokes outlined ones in `Theme.bright` (2 pt) on top, so a part that is both shows both.
- `BodyThumbnail` renders with `UIGraphicsImageRenderer` at the screen's scale into one `NSCache` with a `countLimit` of 150, emptied on `UIApplication.didReceiveMemoryWarningNotification`. Key: every property plus the scale.
- `ExerciseTargetPicture`: a rounded tile (`Theme.control`, corner `size * 12 / 52`) with the exercise's crop and side; no parts → `EquipmentSymbol` in `Theme.secondaryText`; nil → question mark. Hidden from VoiceOver.
- [ ] Implement. `TargetPreviews` shows all 37 exercises with their words in a grid, 210 pt high, in the order of the approved pictures, one preview each for pull, push, legs and core.
- [ ] Render the three previews (`RenderPreview`) and compare **every one of the 37** with `targets-1-pull.png`, `targets-2-push.png`, `targets-3-legs-core.png`. Write the result per exercise in the task report. A difference is a bug, except the one side shown where the approved picture shows two.
- [ ] Commit: "Slice 13a: large and small body drawings".

### Task 5: Done, next, trained and the calendar's days

**Files:** Create `Body/TrainedParts.swift`, `Display/PlanWeek.swift`, `Display/CalendarMonth.swift`. Modify `Display/CalendarWeek.swift`, `Display/WeekProgress.swift`, `Display/PlanSummary.swift`. Test: create `TrainedPartsTests.swift`, `PlanWeekTests.swift`, `CalendarMonthTests.swift`; extend `CalendarWeekTests.swift`, `DisplayTests.swift`.

**Produces:**

```swift
extension CalendarWeek { public static func interval(containing: Date, calendar: Calendar = .current) -> DateInterval }   // Monday 0:00 to the next

@MainActor public enum TrainedParts {
    /// Ticked sets, no warm-ups; a set whose exercise was deleted counts for nothing.
    public static func parts(in workouts: [Workout], targets: MuscleTargets) -> Set<BodyPart>
    public static func parts(of day: PlanDay, targets: MuscleTargets) -> Set<BodyPart>
}

@MainActor public struct PlanWeek {
    public let done: Set<PersistentIdentifier>         // of plan days
    public let next: PlanDay?                          // nil when all are done or there are no days
    public let isAllDone: Bool                         // false without days
    public let trained: Set<BodyPart>
    public let workoutDates: Set<Date>                 // starts of days
    /// `days` in plan order; `workouts` may hold other weeks and unfinished ones, which are ignored. Deleted models are skipped.
    public init(days: [PlanDay], workouts: [Workout], now: Date, targets: MuscleTargets, calendar: Calendar = .current)
}

public struct CalendarMonth: Hashable, Sendable {
    public let start: Date
    public init(containing date: Date, calendar: Calendar = .current)
    public func interval(calendar: Calendar = .current) -> DateInterval
    public func weeks(calendar: Calendar = .current) -> [[Date?]]       // seven a row, Monday first, nil outside the month
    public func adding(months: Int, calendar: Calendar = .current) -> CalendarMonth
}
@MainActor public enum CalendarDays {
    /// Finished workouts by the start of the day they started on, each list in order of start.
    public static func byDay(_ workouts: [Workout], calendar: Calendar = .current) -> [Date: [Workout]]
}
extension PlanSummary { public static func setCount(for day: PlanDay) -> Int }              // targetSets of everything but cardio
```

- [ ] Write the failing tests (Asia/Kolkata calendar, as in `WeekProgressTests`):

```swift
// PlanWeek
@Test func noHistoryStartsWithTheFirstDay()
@Test func skippedDaysComeBack()                       // Pull, Push, Legs; Pull and Legs done → next is Push
@Test func twiceCountsOnce()
@Test func mondayStartsAgain()                         // all done last week → first day, nothing done
@Test func allDone()                                   // next nil, isAllDone true
@Test func noDays()                                    // next nil, isAllDone false
@Test func renamedAndReorderedDaysFollow()             // same day stays done after both
@Test func removedNextDayGivesWay()                    // delete next → the following day; reading it doesn't crash
@Test func daysWithTheSameNameAreSeparate()
@Test func workoutWithoutADayTicksItsDateAndTrainsMuscles()  // nothing done
@Test func sundayNightBelongsToSunday()                // 23:30 to Monday 0:30
@Test func unfinishedCountsForNothing()
@Test func sundayFirstRegionStillStartsOnMonday()      // calendar.firstWeekday = 1
// TrainedParts
@Test func onlyTickedWorkingSetsCount()                // warm-up and unticked rows light nothing
@Test func cardioAndDeletedExercisesCountForNothing()
@Test func dayTargetsAreTheUnionOfItsExercises()
// CalendarMonth
@Test func monthsStartOnMondayWithBlanks()             // October 2026: first row nil, nil, nil, 1, 2, 3, 4; 31 dates
@Test func februaryOf2027HasFourFullRows()             // Monday 1 to Sunday 28
@Test func monthsCrossTheYear()                        // December 2026 + 1 = January 2027
@Test func twoWorkoutsOnOneDayKeepTheirOrder()
// PlanSummary
@Test func setCountLeavesOutCardio()
```

- [ ] Run them (fail), implement, run the package tests (pass). `WeekProgress.completedPlanDayCount` and its tests go once Task 7 has removed its last use; `daysWithWorkouts` is used by `PlanWeek`.
- [ ] Commit: "Slice 13a: what is done, what is next and the calendar's days".

### Task 6: The calendar, reachable from two tabs

**Files:** Create `App/Plan/PlanRoute.swift`, the four files in `App/Calendar/`, `App/ManyWorkouts.swift` (`#if DEBUG`), `UITests/CalendarUITests.swift`. Modify `App/Workout/AppState.swift`, `App/RootView.swift`, `App/WorkoutApp.swift`, `App/History/HistoryView.swift`, `HistoryRoute.swift`, `App/Plan/PlanHomeView.swift`, `App/Plan/Editor/PlanDaysEditorView.swift`.

**Produces:** `enum PlanRoute: Hashable { case day(PlanDay), calendar, workout(Workout) }`; `AppState.planPath: [PlanRoute]`; `HistoryRoute.calendar`; `CalendarView(open: @escaping (Workout) -> Void)`; launch argument `-uiTestManyWorkouts`.

- `isQuiet`, `closeEverything` and `openImport` keep working on `planPath` as they are, so the calendar counts as "in the way" and an arriving file closes it.
- **The Edit sheet** (`editingWorkout`, with its `onDismiss` and environment) moves unchanged from `HistoryView` to `RootView`, so Edit works from both tabs.
- **History** gets a "Calendar" toolbar button (`calendar`), before "Backup". Plan opens the calendar from the week row (Task 7).
- **Removing a day** in the editor drops `.day` routes whose day is that very object.
- **CalendarView:** month title with "Previous month" and "Next month" buttons, weekday letters, the grid, then the selected day and its workouts. It fetches one month at a time (`CalendarMonthView` with a `@Query` made in `init`), and the first month from one workout (`fetchLimit` 1, oldest first). Range: the first workout's month to the current one; without workouts only the current one, with the line "Finished workouts appear here." Opening a month selects its latest day with a workout.
- **CalendarDayCell:** as in `screens-3`: orange circle with `Theme.onAccent` digits and the workout's title below, or "2 done"; today has a bright ring; future dates dim and not tappable; days without a workout not tappable. Text stops growing at `.xxxLarge`, as in the week strip; the list below doesn't. VoiceOver: "Wednesday 14 October, Push, Treadmill Walk", "today", selected.
- **CalendarWorkoutRow:** `BodyThumbnail` of the workout's trained parts, title, and "8:10 AM · 58 min · 21 sets" from `HistoryFormat` and `WorkoutSummary.setCounts`; cardio-only workouts leave the sets out.
- **ManyWorkouts:** only with `-uiTestInMemory`, called after the starter plan is loaded: three years of made-up finished workouts, four a week from the seed plan's days, every set ticked, round weights, plus a second workout on the latest workout day. Dates count back from yesterday.

- [ ] Write `CalendarUITests`: with `-uiTestManyWorkouts`, open History → Calendar, see the current or previous month, tap the day with "2 done", see two rows, open one, More → Edit opens the workout screen, close it, Back returns to the calendar. "Next month" is disabled on the current month.
- [ ] Run it (fails), implement, `xcodegen`, compile check. Run `CalendarUITests`, `LoggingUITests`, `PlanEditorUITests`, `ImportUITests`, `MuseUITests` (pass). Compare with `screens-3-history-calendar.png`.
- [ ] Commit: "Slice 13a: calendar, and editing a workout from any tab".

### Task 7: The Plan tab

**Files:** Create `App/Plan/PlanWeekView.swift`, `WeekRow.swift`, `BodyLegend.swift`, `DayCardRow.swift`, `StartWorkoutButton.swift`, `UITests/PlanWeekUITests.swift`. Rewrite `PlanHomeView.swift`, `PlanDayCard.swift`, `StartWorkoutBar.swift`. Modify `PlanLine.swift`, `WorkoutStarting.swift` (comments), `BackupPlanLine.swift`, `MusePlanLine.swift` (previews), and the UI tests that name "Workouts", "Start Workout" or "Empty Workout". Delete `PlanGreetingView.swift`, `WeekStripView.swift`, `WeekDayView.swift`, `WeekProgress.completedPlanDayCount` with its tests.

**Consumes:** Tasks 4 to 6. **Produces:** `StartWorkoutButton(day: PlanDay, isProminent: Bool = true)`, used by the Plan tab and by `StartWorkoutBar` on the Day screen.

- **PlanHomeView** keeps the stack, the notices, the editor, `EmptyPlanView`, midnight and foreground refresh. Title "This week" (large); toolbar: "Edit Plan" (pencil) and "Muse" as a word. `PlanWeekView(days:now:)` holds a `@Query` of finished workouts limited to `CalendarWeek.interval(containing: now)`, made in `init`, and builds one `PlanWeek` per `body`.
- **WeekRow:** letter, date, and an orange tick, a dot for today, or nothing. All of it is one button that opens the calendar; label "This week, workouts on Monday 12, Wednesday 14" or "This week, no workouts yet", hint "Opens the calendar", identifier `week-row`.
- **The body:** front and back `BodyView` side by side, about 300 pt high, `lit: week.trained`, `outlined:` the next day's parts. One VoiceOver element: "Trained this week: chest, side shoulder. Next: quads, glutes", using `Muscle.name` in the order of `Muscle.allCases`. It can't be tapped before part C.
- **BodyLegend:** "Trained" and "Next: Legs"; when all are done, "Trained" and **"Week done"**.
- **PlanDayCard:** `BodyThumbnail` (whole figure, `BodyCrop.side`; accent when done, white otherwise), name, then a tick, "Next" or nothing; the next one has a bright outline and a raised background. VoiceOver: "Day 1 · Pull, done this week" / "…, next". A day without targets shows a grey body.
- **DayCardRow:** up to five cards share the width; more than five, or accessibility text sizes, scroll sideways with cards at least 96 pt wide. A tapped card pushes `.day` with the system's zoom (`matchedTransitionSource`, `navigationTransition(.zoom)`), without it under Reduce Motion.
- **At the bottom**, pinned above the tab bar:

| Unfinished workout | Shown |
|---|---|
| None | orange "Start Legs" with "60 min"; nothing when the week is done |
| Of the next day | today's Resume bar only |
| Another one | the Resume bar in orange, and "Start Legs" with a `Theme.control` background; tapping it asks the existing question |

- **StartWorkoutButton:** label "Start Legs", value "60 minutes"; "Resume" when this day's workout is unfinished; the blocked-start dialog as today.
- **"Empty Workout"** leaves the toolbar. With both `-uiTestInMemory` and `-uiTestEmptyWorkout` a toolbar button of that name runs the same code. `CardioUITests` passes the argument.

- [ ] Write `PlanWeekUITests`: (1) "Start Pull" on Plan, tick one set, Finish, back on Plan: the Pull card says "done this week", "Start Push" shows; (2) with Push running, "Start …" isn't offered twice and `resume-bar` opens the workout; (3) `week-row` opens the calendar, its workout opens, Back twice returns to Plan; (4) without the launch argument there is no "Empty Workout" button.
- [ ] Run it (fails), implement, `xcodegen`, compile check.
- [ ] Update the other UI tests: `staticTexts["Workouts"]` in `PlanScreensUITests` becomes `navigationBars["This week"]`; "Start Workout" becomes "Start Pull" or "Start Core". Run `PlanWeekUITests`, `PlanScreensUITests`, `PlanEditorUITests`, `CardioUITests`, `LoggingUITests`, `ExerciseDemoUITests`, `ProgressUITests` (pass).
- [ ] Compare with `screens-1-plan-day-workout.png` at normal text: everything fits on the iPhone 17e without scrolling with five days. Then the largest text and Reduce Motion, a six-day plan, an empty day, all days done, and an empty plan.
- [ ] Commit: "Slice 13a: the Plan tab shows what is done and what is next".

### Task 8: The Day screen

**Files:** Rewrite `App/Plan/DayDetailHeader.swift`, `ExerciseRow.swift`. Modify `DayDetailView.swift`, `PerSideTag.swift`, `Theme.swift` (remove `cardGradient` and its tints). Delete `DayOverviewText.swift`, and `PlanSummary.topMuscleGroups` with its tests if nothing uses it.

- **Header:** front and back `BodyView` with the whole day's parts lit, beside "Exercises", "Sets" (`PlanSummary.setCount`) and "Time" ("60 min"). At accessibility sizes the numbers go below. VoiceOver: "Day 3 · Legs. Trains quads, glutes, calves", then each number.
- **Muse's notes for the day** follow the header, when there are any.
- **ExerciseRow:** a card with `ExerciseTargetPicture`, name, "per side" tag, target words in `Theme.warm`, `PlanSummary.setsLine`, notes, and a play icon at the end. The whole row stays one button that opens the demo, and its label still starts with the exercise's name. A row without a target shows no words.
- "Edit Day", "No exercises yet" and the Start button stay.

- [ ] Implement, compile check, run `PlanScreensUITests`, `ExerciseDemoUITests`, `PlanEditorUITests`, `ImportUITests` (pass).
- [ ] Compare with `screens-1-plan-day-workout.png`: every seed day at normal text, Legs at the largest. `grep -rn cardGradient App` prints nothing.
- [ ] Commit: "Slice 13a: the Day screen shows the muscles it trains".

### Task 9: Speed, documents and the last checks

**Files:** Modify `README.md`, `DATA_SOURCES.md`, `CLAUDE.md`, `docs/spec.md` (section 7), `docs/roadmap.md`. Create `docs/slices/slice-13a-handoff.md`.

- [ ] **Memory and speed.** On the simulator with `-uiTestInMemory -uiTestManyWorkouts`, note `footprint -p <pid>` after opening Plan, a day, the calendar (six months back) and History (scrolled 60 cards). Do the same on `main` for Plan, a day and History, in a separate worktree with the same made-up data added there for the measurement only. The branch must not be clearly higher (more than 10 MB). Scrolling the Day screen and the calendar must not render a drawing twice: count the renders in a debug log line, then remove it.
- [ ] **README:** "speech bubble" becomes "**Muse** button"; a "Manual test — slice 13, part A" of at most eight things to notice during a normal gym workout; "Start Workout" becomes "Start" with the day's name.
- [ ] **DATA_SOURCES.md:** the body drawing (repository, commit `170cfac`, MIT, what was changed, the script) and the sources of the exercise list. **CLAUDE.md:** when adding an exercise, also add it to `data/exercise-muscles.json`; parts and their numbers live in `scripts/make-body-drawing.py`.
- [ ] All package tests, all UI tests, the inbox tests (`node --test "inbox/*.test.js"`) and the Watch build (`-scheme WorkoutWatch -destination 'generic/platform=watchOS Simulator'`) pass. Write the counts in the hand-off, with the pictures' and memory results and anything left open for part B.
- [ ] Shut down the simulator. Commit: "Slice 13a: documents, measurements and hand-off".

Then a review of the whole branch, fixes, and `superpowers:finishing-a-development-branch`: merge to `main`, ask before pushing.
