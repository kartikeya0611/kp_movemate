import Foundation
import SwiftData
import Synchronization
import Testing
@testable import WorkoutCore

@MainActor
struct MuseExportTests {
    // MARK: Fixture

    /// Noon (or `hour`) on a made-up day, in the phone's time zone.
    private func date(_ day: Int, hour: Int = 12, minute: Int = 0) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return try #require(calendar.date(from: DateComponents(
            year: 2026, month: 3, day: day, hour: hour, minute: minute)))
    }

    private func uuid(_ number: Int) throws -> UUID {
        try #require(UUID(uuidString: "00000000-0000-0000-0000-\(String(format: "%012d", number))"))
    }

    private func exercise(
        _ name: String, muscles: [String] = ["chest"], unilateral: Bool = false, in ctx: ModelContext
    ) -> Exercise {
        let exercise = Exercise(
            name: name, primaryMuscles: muscles, equipment: "cable",
            formCues: ["Slow down"], isUnilateral: unilateral, defaultRestSeconds: 90)
        ctx.insert(exercise)
        return exercise
    }

    private func workout(
        _ number: Int, title: String = "Pull", on start: Date, finished: Bool = true,
        day: PlanDay? = nil, notes: String? = nil, in ctx: ModelContext
    ) throws -> Workout {
        let workout = Workout(
            planDay: nil, title: title, startedAt: start,
            finishedAt: finished ? start.addingTimeInterval(3000) : nil,
            durationMinutes: finished ? 50 : nil, source: .app, notes: notes)
        workout.id = try uuid(number)
        ctx.insert(workout)
        workout.planDay = day
        return workout
    }

    @discardableResult
    private func slot(
        _ exercise: Exercise, order: Int, notes: String = "", in workout: Workout, _ ctx: ModelContext
    ) -> WorkoutExercise {
        let slot = WorkoutExercise(
            exercise: exercise, sortOrder: order, targetSets: 3,
            repRangeLow: 8, repRangeHigh: 10, restSeconds: 90, notes: notes)
        ctx.insert(slot)
        slot.workout = workout
        return slot
    }

    /// Adds a row to `slot`, ticked unless `ticked` is false.
    @discardableResult
    private func row(
        _ order: Int, in slot: WorkoutExercise, _ ctx: ModelContext, setIndex: Int? = nil, type: SetType = .normal,
        kg: Double? = nil, reps: Int? = 10, side: Side? = nil, minutes: Double? = nil, speed: Double? = nil,
        incline: Double? = nil, ticked: Bool = true, rest: Int? = nil
    ) -> WorkoutSet {
        let set = WorkoutSet(
            exercise: slot.exercise, setIndex: setIndex ?? order, setType: type, weightKg: kg, reps: reps, side: side,
            durationMinutes: minutes, speedKmh: speed, inclinePercent: incline,
            completedAt: ticked ? slot.workout?.startedAt : nil, targetRestSeconds: 120, actualRestSeconds: rest)
        set.rowOrder = order
        ctx.insert(set)
        set.workout = slot.workout
        set.workoutExercise = slot
        return set
    }

    /// A small library, plan, two workouts and body entries, inserted forwards or backwards.
    private func fill(_ ctx: ModelContext, reversed: Bool = false) throws {
        func ordered<T>(_ items: [T]) -> [T] { reversed ? items.reversed() : items }

        var library: [String: Exercise] = [:]
        for name in ordered(["Cable Row", "Face Pull", "Leg Press", "Spare Curl"]) {
            library[name] = exercise(name, in: ctx)
        }
        let row1 = try #require(library["Cable Row"])
        let row2 = try #require(library["Face Pull"])
        let legs = try #require(library["Leg Press"])

        var days: [String: PlanDay] = [:]
        for (order, name) in ordered([(0, "Pull"), (1, "Legs")]) {
            let day = PlanDay(name: name, sortOrder: order, notes: name == "Pull" ? "Warm up first" : nil)
            ctx.insert(day)
            days[name] = day
        }
        for (order, item) in ordered([(0, row1), (1, row2)]) {
            let planned = PlanExercise(
                exercise: item, sortOrder: order, targetSets: 3, repRangeLow: 8, repRangeHigh: 12,
                restSeconds: 90, notes: order == 0 ? "Elbows in" : "")
            ctx.insert(planned)
            planned.planDay = days["Pull"]
        }
        let press = PlanExercise(
            exercise: legs, sortOrder: 0, targetSets: 4, repRangeLow: nil, repRangeHigh: nil,
            restSeconds: 120, notes: "", supersetGroup: 1)
        ctx.insert(press)
        press.planDay = days["Legs"]

        for number in ordered([1, 2]) {
            let session = try workout(
                number, title: number == 1 ? "Pull" : "Legs", on: try date(number),
                day: days[number == 1 ? "Pull" : "Legs"], notes: "Felt good", in: ctx)
            let parts = number == 1 ? [(0, row1, "Keep still"), (1, row2, "")] : [(0, legs, "Deep")]
            for (order, item, note) in ordered(parts) {
                let part = slot(item, order: order, notes: note, in: session, ctx)
                for index in ordered([0, 1, 2]) {
                    row(index, in: part, ctx, kg: 40 + Double(index), reps: 10 - index)
                }
                // Two rows that share a position: only what they hold can put them in order.
                for reps in ordered([5, 6]) { row(3, in: part, ctx, reps: reps) }
            }
        }

        // Two entries on one day, one of them at the very same moment as a third.
        let entries: [(Int, Double, Double?)] = [(1, 81, nil), (2, 80.5, 90), (2, 80.2, nil), (2, 80.2, 88)]
        for (day, kg, waist) in ordered(entries) {
            ctx.insert(BodyMetric(measuredAt: try date(day, hour: 8), weightKg: kg, waistCm: waist))
        }
        try ctx.save()
    }

    // MARK: Reading the output

    private func object(_ json: String) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    private func sets(_ json: String) throws -> [[String: Any]] {
        try #require(try object(json)["sets"] as? [[String: Any]])
    }

    /// The one workout's JSON after `build` has filled a fresh store.
    private func exportedWorkout(_ build: (ModelContext, Workout) throws -> Void) async throws -> String {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let ctx = ModelContext(container)
        let session = try workout(1, on: try date(5), in: ctx)
        try build(ctx, session)
        try ctx.save()
        let items = try await MuseExporter(modelContainer: container).workouts(ids: [session.id.uuidString])
        return try #require(items.first).json
    }

    private func allJSON(_ exporter: MuseExporter) async throws -> [String: String] {
        let ids = try await exporter.checklist().workouts.map(\.id)
        var result: [String: String] = [:]
        for item in try await exporter.workouts(ids: ids) { result[item.id] = item.json }
        for name in SharedDocument.allCases { result[name.rawValue] = try await exporter.document(name).json }
        return result
    }

    private func withStore(onDisk: Bool, _ body: (ModelContainer) async throws -> Void) async throws {
        guard onDisk else { return try await body(try WorkoutStore.makeContainer(inMemory: true)) }
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await body(try WorkoutStore.makeContainer(url: folder.appending(path: "test.store")))
    }

    // MARK: Workouts

    @Test func workoutHasTheHistoryFieldsInKeyOrder() async throws {
        let json = try await exportedWorkout { ctx, session in
            let day = PlanDay(name: "Pull", sortOrder: 0, notes: nil)
            ctx.insert(day)
            session.planDay = day
            session.notes = "Felt good"
            let part = slot(exercise("Cable Row", in: ctx), order: 0, notes: "Elbows in", in: session, ctx)
            row(0, in: part, ctx, kg: 42.5, reps: 8, rest: 75)
        }
        #expect(json == #"{"date":"2026-03-05","durationMin":50,"exerciseNotes":[{"exercise":"Cable Row","text":"Elbows in"}],"#
            + #""notes":"Felt good","planDay":"Pull","sets":[{"exercise":"Cable Row","reps":8,"restSeconds":75,"#
            + #""setIndex":0,"weightKg":42.5}],"source":"app","title":"Pull"}"#)
        // Still the history format: the importer's reader takes it.
        let file = try HistoryFile.decode(from: Data(#"{"version":1,"workouts":[\#(json)]}"#.utf8))
        #expect(file.workouts.first?.sets.first?.weightKg == 42.5)
    }

    @Test func absentValuesAreLeftOut() async throws {
        let json = try await exportedWorkout { ctx, session in
            session.durationMinutes = nil
            session.notes = "  \n"
            row(0, in: slot(exercise("Cable Row", in: ctx), order: 0, notes: " ", in: session, ctx), ctx, kg: 20)
        }
        let top = try object(json)
        #expect(Set(top.keys) == ["date", "sets", "source", "title"])
        #expect(Set(try #require(try sets(json).first).keys) == ["exercise", "reps", "setIndex", "weightKg"])
    }

    @Test func theDateIsTheLocalDay() async throws {
        let late = try date(7, hour: 23, minute: 50)
        let early = try date(8, hour: 0, minute: 10)
        for (start, day) in [(late, "2026-03-07"), (early, "2026-03-08")] {
            let json = try await exportedWorkout { _, session in session.startedAt = start }
            #expect(try object(json)["date"] as? String == day)
        }
    }

    @Test func bodyweightIsNull() async throws {
        let json = try await exportedWorkout { ctx, session in
            row(0, in: slot(exercise("Pull-Up", in: ctx), order: 0, in: session, ctx), ctx, kg: nil)
        }
        #expect(json.contains(#""weightKg":null"#))
    }

    @Test func weightsAreRoundedToThreeDecimals() async throws {
        let json = try await exportedWorkout { ctx, session in
            row(0, in: slot(exercise("Cable Row", in: ctx), order: 0, in: session, ctx), ctx, kg: 0.1 + 0.2)
        }
        #expect(json.contains(#""weightKg":0.3}"#))
    }

    @Test func oneSidedRowsKeepSideAndShareTheSetIndex() async throws {
        let json = try await exportedWorkout { ctx, session in
            let part = slot(exercise("One-Arm Row", unilateral: true, in: ctx), order: 0, in: session, ctx)
            row(1, in: part, ctx, setIndex: 0, kg: 20, side: .right)
            row(0, in: part, ctx, setIndex: 0, kg: 20, side: .left)
        }
        #expect(try sets(json).map { $0["side"] as? String } == ["left", "right"])
        #expect(try sets(json).map { $0["setIndex"] as? Int } == [0, 0])
    }

    @Test func cardioWritesItsOwnFields() async throws {
        let json = try await exportedWorkout { ctx, session in
            let walk = exercise("Treadmill Walk", muscles: ["cardio"], in: ctx)
            row(0, in: slot(walk, order: 0, in: session, ctx), ctx, reps: nil, minutes: 15, speed: 5.5, incline: 8)
        }
        #expect(json.contains(
            #""sets":[{"durationMin":15,"exercise":"Treadmill Walk","inclineLevel":8,"setIndex":0,"speedKmh":5.5}]"#))
    }

    @Test func setTypeIsOnlyWrittenForWarmupAndDropSets() async throws {
        let json = try await exportedWorkout { ctx, session in
            let part = slot(exercise("Cable Row", in: ctx), order: 0, in: session, ctx)
            row(0, in: part, ctx, type: .warmup)
            row(1, in: part, ctx)
            row(2, in: part, ctx, type: .drop)
        }
        #expect(try sets(json).map { $0["setType"] as? String } == ["warmup", nil, "drop"])
    }

    @Test func restSecondsIsTheRestTaken() async throws {
        let json = try await exportedWorkout { ctx, session in
            let part = slot(exercise("Cable Row", in: ctx), order: 0, in: session, ctx)
            row(0, in: part, ctx, rest: 75)
            row(1, in: part, ctx, rest: nil)
        }
        #expect(try sets(json).map { $0["restSeconds"] as? Int } == [75, nil])
    }

    @Test func setsFollowExerciseOrderThenRowOrder() async throws {
        let json = try await exportedWorkout { ctx, session in
            let second = slot(exercise("Curl", in: ctx), order: 1, notes: "B", in: session, ctx)
            let first = slot(exercise("Row", in: ctx), order: 0, notes: "A", in: session, ctx)
            row(1, in: second, ctx, reps: 4)
            row(1, in: first, ctx, reps: 2)
            row(0, in: second, ctx, reps: 3)
            row(0, in: first, ctx, reps: 1)
        }
        #expect(try sets(json).map { $0["reps"] as? Int } == [1, 2, 3, 4])
        let notes = try #require(try object(json)["exerciseNotes"] as? [[String: String]])
        #expect(notes == [["exercise": "Row", "text": "A"], ["exercise": "Curl", "text": "B"]])
    }

    @Test func aWorkoutFingerprintCoversItsStartTime() async throws {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let ctx = ModelContext(container)
        let session = try workout(1, on: Date(timeIntervalSince1970: 1_772_712_000), in: ctx)
        try ctx.save()
        let item = try #require(try await MuseExporter(modelContainer: container)
            .workouts(ids: [session.id.uuidString]).first)
        #expect(item.fingerprint == ShareFormat.fingerprint(of: "1772712000\n" + item.json))
    }

    @Test(arguments: [false, true])
    func onlyTickedSetsOfFinishedWorkoutsAreShared(onDisk: Bool) async throws {
        try await withStore(onDisk: onDisk) { container in
            let ctx = ModelContext(container)
            let rowing = exercise("Cable Row", in: ctx)
            let done = try workout(1, on: try date(1), in: ctx)
            let part = slot(rowing, order: 0, in: done, ctx)
            row(0, in: part, ctx, reps: 8)
            row(1, in: part, ctx, reps: 99, ticked: false)
            let open = try workout(2, on: try date(2), finished: false, in: ctx)
            row(0, in: slot(rowing, order: 0, in: open, ctx), ctx)
            let empty = try workout(3, on: try date(3), in: ctx)
            row(0, in: slot(rowing, order: 0, in: empty, ctx), ctx, ticked: false)
            try ctx.save()

            let exporter = MuseExporter(modelContainer: container)
            let checklist = try await exporter.checklist()
            #expect(checklist.workouts.map(\.id) == [done.id.uuidString, empty.id.uuidString])

            let items = try await exporter.workouts(
                ids: [empty.id.uuidString, open.id.uuidString, UUID().uuidString, "not an id", done.id.uuidString])
            #expect(items.map(\.id) == [empty.id.uuidString, done.id.uuidString])
            #expect(try sets(items[0].json).isEmpty)
            #expect(try sets(items[1].json).map { $0["reps"] as? Int } == [8])
            #expect(items.map(\.startedAt) == [Int(try date(3).timeIntervalSince1970), Int(try date(1).timeIntervalSince1970)])
            #expect(items.map(\.fingerprint) == [checklist.workouts[1].fingerprint, checklist.workouts[0].fingerprint])
        }
    }

    // MARK: Documents

    @Test func bodyIsNewestFirstWithNullForMissingValues() async throws {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let ctx = ModelContext(container)
        ctx.insert(BodyMetric(measuredAt: try date(1), weightKg: 81, waistCm: 90.5))
        ctx.insert(BodyMetric(measuredAt: try date(2), weightKg: 80.12345))
        try ctx.save()

        let item = try await MuseExporter(modelContainer: container).document(.body)
        #expect(item.id == "body")
        #expect(item.startedAt == 0)
        #expect(item.json == #"[{"date":"2026-03-02","waistCm":null,"weightKg":80.123},"#
            + #"{"date":"2026-03-01","waistCm":90.5,"weightKg":81}]"#)
    }

    @Test(arguments: [false, true])
    func planRoundTrip(onDisk: Bool) async throws {
        try await withStore(onDisk: onDisk) { container in
            let ctx = ModelContext(container)
            try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
            _ = exercise("Spare Curl", in: ctx)
            try ctx.save()

            let exporter = MuseExporter(modelContainer: container)
            let item = try await exporter.document(.plan)
            #expect(item.id == "plan")
            #expect(item.startedAt == 0)
            #expect(try await exporter.checklist().planFingerprint == item.fingerprint)

            let read = try ImportFile.read(text: item.json)
            guard case let .plan(plan) = read.file else {
                Issue.record("Expected a plan")
                return
            }
            #expect(plan.version == 1)
            #expect(plan.exercises.contains { $0.name == "Spare Curl" })
            #expect(plan.exercises.count == (try ctx.fetchCount(FetchDescriptor<Exercise>())))
            let preview = try PlanImporter.preview(plan, source: read.source, context: ctx)
            #expect(!preview.hasChanges(removingMissing: true))
            #expect(preview.skipped.isEmpty)
        }
    }

    // MARK: Fingerprints

    @Test func fingerprintIsTheHashOfTheVersionAndTheJSON() async throws {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let item = try await MuseExporter(modelContainer: container).document(.body)
        #expect(item.json == "[]")
        // printf '1\n[]' | shasum -a 256
        #expect(item.fingerprint == "e3b2dafa57530e68811acd7b74eb6926b98e5ff7440c72afb3176826875fb4e5")
    }

    @Test func sameContentSameFingerprint() async throws {
        try await withStore(onDisk: false) { first in
            try await withStore(onDisk: true) { second in
                try fill(ModelContext(first))
                try fill(ModelContext(second), reversed: true)
                let one = MuseExporter(modelContainer: first)
                let two = MuseExporter(modelContainer: second)

                #expect(try await allJSON(one) == allJSON(two))
                let checklist = try await one.checklist()
                #expect(try await two.checklist() == checklist)
                #expect(try await two.checklist().overall == checklist.overall)
                #expect(checklist.workouts.count == 2)
                #expect(checklist.workouts.map(\.id) == checklist.workouts.map(\.id).sorted())
            }
        }
    }

    enum Edit: String, CaseIterable {
        case rep, note, exerciseNote, title, date, startTime, exerciseName, bodyWeight
    }

    @Test(arguments: Edit.allCases)
    func anEditChangesOnlyWhatItIsIn(edit: Edit) async throws {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let ctx = ModelContext(container)
        try fill(ctx)
        let exporter = MuseExporter(modelContainer: container)
        let before = try await exporter.checklist()

        let firstID = try uuid(1)
        let session = try #require(try ctx.fetch(FetchDescriptor<Workout>()).first { $0.id == firstID })
        let part = try #require(session.sortedExercises.first)
        switch edit {
        case .rep: try #require(part.sortedSets.first).reps = 3
        case .note: session.notes = "Tired"
        case .exerciseNote: part.notes = "Slower"
        case .title: session.title = "Back"
        case .date: session.startedAt = try date(9)
        case .startTime: session.startedAt = try date(1, hour: 18)   // the same day, so the JSON is the same
        case .exerciseName: try #require(part.exercise).name = "Seated Row"
        case .bodyWeight: ctx.insert(BodyMetric(measuredAt: try date(3), weightKg: 79))
        }
        try ctx.save()
        let after = try await exporter.checklist()

        let changed = zip(before.workouts, after.workouts).filter { $0 != $1 }.map(\.0.id)
        #expect(changed == (edit == .bodyWeight ? [] : [firstID.uuidString]))
        #expect((before.planFingerprint != after.planFingerprint) == (edit == .exerciseName))
        #expect((before.bodyFingerprint != after.bodyFingerprint) == (edit == .bodyWeight))
        #expect(before.overall != after.overall)
    }

    @Test func privateFieldsStayPrivate() async throws {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        try fill(ModelContext(container))
        let documents = try await allJSON(MuseExporter(modelContainer: container))
        #expect(documents.count == 4)
        let uuidPattern = /[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}/
        for json in documents.values {
            #expect(!json.contains(uuidPattern))
            #expect(!json.contains(#""id""#))
        }
    }

    // MARK: Slices and threads

    private struct Seen: Sendable {
        var readWorkouts: [Int] = []
        var readsOnMain: [Bool] = []
        var freshContexts: [Bool] = []
        var encodesOnMain: [Bool] = []
        var sliceTimes: [Duration] = []
    }

    /// Runs `body` and records what the exporter read, where it encoded and how long each slice took.
    private func watch(during body: nonisolated(nonsending) () async throws -> Void) async throws -> Seen {
        let log = Mutex(Seen())
        try await MuseExporter.$onRead.withValue({ context, workouts in
            let fresh = context.author == nil
            context.author = "seen"
            log.withLock {
                $0.readWorkouts.append(workouts)
                $0.readsOnMain.append(pthread_main_np() != 0)
                $0.freshContexts.append(fresh)
            }
        }, operation: {
            try await MuseExporter.$onEncode.withValue({
                log.withLock { $0.encodesOnMain.append(pthread_main_np() != 0) }
            }, operation: {
                try await MuseExporter.$onSliceEnd.withValue({ time in
                    log.withLock { $0.sliceTimes.append(time) }
                }, operation: body)
            })
        })
        return log.withLock { $0 }
    }

    /// 500 workouts of 25 sets, the plan from the repo and 500 body entries.
    private func fillLargeStore(_ ctx: ModelContext) throws {
        ctx.autosaveEnabled = false
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        let library = try ctx.fetch(FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.name)]))
        let days = try ctx.fetch(FetchDescriptor<PlanDay>())
        for number in 1...500 {
            let start = try date(1).addingTimeInterval(Double(number) * 86_400)
            let session = try workout(number, on: start, day: days[number % days.count], in: ctx)
            for order in 0..<5 {
                let part = slot(library[(number + order) % library.count], order: order, in: session, ctx)
                for index in 0..<5 { row(index, in: part, ctx, kg: 40, reps: number % 20 + 1) }
            }
            ctx.insert(BodyMetric(measuredAt: start, weightKg: 80, waistCm: 90))
        }
        try ctx.save()
    }

    @Test func largeHistoryIsReadInSlicesOnTheMainThreadAndEncodedOffIt() async throws {
        try await withStore(onDisk: true) { container in
            try fillLargeStore(ModelContext(container))
            let exporter = MuseExporter(modelContainer: container)
            let ids = try (1...500).map { try uuid($0).uuidString }

            let clock = ContinuousClock()
            var checklist: ShareChecklist?
            var seen = Seen()
            let taken = try await clock.measure {
                seen = try await watch { checklist = try await exporter.checklist() }
            }
            #expect(checklist?.workouts.map(\.id) == ids)
            let workoutSlices = seen.readWorkouts.filter { $0 > 0 }
            #expect(workoutSlices == Array(repeating: MuseExporter.sliceSize, count: 500 / MuseExporter.sliceSize))
            #expect(seen.readsOnMain.allSatisfy { $0 })
            #expect(seen.freshContexts.allSatisfy { $0 })
            #expect(seen.encodesOnMain.count == 502)
            #expect(seen.encodesOnMain.allSatisfy { !$0 })
            // The ids come first, then the workouts, then the plan and the body.
            #expect(seen.sliceTimes.count == workoutSlices.count + 3)
            let onMain = seen.sliceTimes.reduce(.zero, +)
            let workoutTimes = seen.sliceTimes.dropFirst().dropLast(2)
            print("""
                500 workouts, slices of \(MuseExporter.sliceSize): total \(taken), main \(onMain), \
                id slice \(seen.sliceTimes[0]), longest workout slice \(workoutTimes.max() ?? .zero), \
                plan \(seen.sliceTimes[seen.sliceTimes.count - 2]), body \(seen.sliceTimes[seen.sliceTimes.count - 1])
                """)

            let wanted = Array(ids.prefix(12).reversed())
            var items: [SharedItem] = []
            let fetched = try await watch { items = try await exporter.workouts(ids: wanted) }
            #expect(items.map(\.id) == wanted)
            #expect(fetched.readWorkouts == [0] + Array(repeating: MuseExporter.sliceSize, count: 12 / MuseExporter.sliceSize))
            #expect(fetched.readsOnMain.allSatisfy { $0 })
            #expect(fetched.encodesOnMain.allSatisfy { !$0 })
        }
    }

    @Test(arguments: SharedDocument.allCases)
    func documentsAreReadOnTheMainThreadAndEncodedOffIt(name: SharedDocument) async throws {
        let exporter = MuseExporter(modelContainer: try WorkoutStore.makeContainer(inMemory: true))
        let seen = try await watch { _ = try await exporter.document(name) }
        #expect(seen.readsOnMain == [true])
        #expect(seen.encodesOnMain == [false])
    }

    enum Change: CaseIterable {
        case delete, moveLater, moveEarlier
    }

    /// Changes a workout that has been read, and one that hasn't, after the first slice of workouts.
    @Test(arguments: Change.allCases)
    func aChangeBetweenSlicesSkipsAndRepeatsNothing(change: Change) async throws {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let ctx = ModelContext(container)
        let rowing = exercise("Cable Row", in: ctx)
        var sessions: [Workout] = []
        for number in 1...12 {
            let session = try workout(number, on: try date(number), in: ctx)
            row(0, in: slot(rowing, order: 0, in: session, ctx), ctx)
            sessions.append(session)
        }
        try ctx.save()

        let targets = [sessions[0], sessions[8]]
        let newStart = try date(change == .moveLater ? 25 : 1, hour: 6)
        var slices = 0
        let exporter = MuseExporter(modelContainer: container)
        let checklist = try await MuseExporter.$onSliceEnd.withValue({ _ in
            slices += 1
            guard slices == 2 else { return }   // the ids, then the first workouts
            for target in targets {
                if change == .delete { ctx.delete(target) } else { target.startedAt = newStart }
            }
            #expect(throws: Never.self) { try ctx.save() }
        }, operation: { try await exporter.checklist() })

        // The deleted one that was already read stays until the next sync.
        let expected = (1...12).filter { change != .delete || $0 != 9 }
        #expect(checklist.workouts.map(\.id) == (try expected.map { try uuid($0).uuidString }))
    }
}
