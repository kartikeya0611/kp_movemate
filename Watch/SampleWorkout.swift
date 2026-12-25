import Foundation
import WorkoutCore

/// Where a sample workout starts. Each case is a launch argument, for screenshots and layout checks without a phone.
enum SampleStart: String, CaseIterable {
    /// Lat Pulldown, set 2 of 3.
    case set = "-sampleWorkout"
    /// The rest before that set.
    case rest = "-sampleRest"
    /// The last 10 seconds of that rest.
    case restEnding = "-sampleRestEnding"
    /// A rest after the last set of an exercise.
    case restNextExercise = "-sampleRestNextExercise"
    /// A rest with every set ticked.
    case restNoNext = "-sampleRestNoNext"
    /// The same as `rest`, with the phone out of reach.
    case restOffline = "-sampleRestOffline"
    /// The left side of the first one-sided set.
    case oneSided = "-sampleOneSided"
    /// The first of the two walks at the end.
    case cardio = "-sampleCardio"
    /// A bodyweight set with no reps yet, so it can't be ticked.
    case bodyweight = "-sampleBodyweight"
    /// The only set left, at 102.5 kg.
    case lastSet = "-sampleLastSet"
    /// The same as `set`, with the phone out of reach.
    case offline = "-sampleOffline"

    /// The one asked for at launch, or nil for the real app.
    static var requested: SampleStart? {
        allCases.first { ProcessInfo.processInfo.arguments.contains($0.rawValue) }
    }
}

/// A made-up Pull day. All numbers are invented.
enum SampleWorkout {
    @MainActor
    static func makeStore(_ start: SampleStart) -> WatchStore {
        // A new file each time, so every launch starts the same and the real one is never touched.
        let file = URL.temporaryDirectory.appending(path: "sample-\(UUID().uuidString).json")
        let sender = SilentSender(isPhoneReachable: start != .offline && start != .restOffline)
        let store = WatchStore(fileURL: file, sender: sender, alerts: SilentAlerts())
        store.receive(snapshot(start, at: .now), now: .now)
        return store
    }

    static func snapshot(_ start: SampleStart, at date: Date) -> WorkoutSnapshot {
        var pulldown = slot("Lat Pulldown", order: 0, reps: 8...12, restSeconds: 120, rows: (0..<3).map { index in
            row(set: index, of: 3, order: index, values: SetValues(weightKg: 40, reps: 10), rest: 120)
        })
        var oneSided = slot(
            "Single-Arm Cable Lat Pulldown", order: 1, reps: 10...15, restSeconds: 90,
            rows: (0..<2).flatMap { index in
                let values = SetValues(weightKg: 12.5, reps: 12)
                return [
                    row(set: index, of: 2, order: index * 2, side: .left, values: values, rest: nil),
                    row(set: index, of: 2, order: index * 2 + 1, side: .right, values: values, rest: 90),
                ]
            }
        )
        var walk = slot("Incline Walk", kind: .cardio, order: 2, reps: nil, restSeconds: 0, rows: [
            row(
                set: 0, of: 1, order: 0,
                values: SetValues(durationMinutes: 15, speedKmh: 5.5, inclinePercent: 6), rest: nil
            ),
        ])
        var coolDown = slot("Cool-Down Walk", kind: .cardio, order: 3, reps: nil, restSeconds: 0, rows: [
            row(
                set: 0, of: 1, order: 0,
                values: SetValues(durationMinutes: 5, speedKmh: 4, inclinePercent: 0), rest: nil
            ),
        ])

        // Tick everything before the starting point.
        let lastTick = date.addingTimeInterval(start == .restEnding ? -112 : -40)
        switch start {
        case .set, .offline, .rest, .restEnding, .restOffline:
            pulldown.rows[0].completedAt = lastTick
        case .oneSided, .restNextExercise:
            tickAll(&pulldown, at: lastTick)
        case .cardio:
            tickAll(&pulldown, at: lastTick.addingTimeInterval(-600))
            tickAll(&oneSided, at: lastTick)
        case .restNoNext:
            let earlier = lastTick.addingTimeInterval(-600)
            tickAll(&oneSided, at: earlier)
            tickAll(&walk, at: earlier)
            tickAll(&coolDown, at: earlier)
            tickAll(&pulldown, at: lastTick)
        case .bodyweight:
            pulldown.name = "Pull-Up"
            for index in pulldown.rows.indices {
                pulldown.rows[index].values = .empty
            }
        case .lastSet:
            let earlier = lastTick.addingTimeInterval(-600)
            tickAll(&oneSided, at: earlier)
            tickAll(&walk, at: earlier)
            tickAll(&coolDown, at: earlier)
            tickAll(&pulldown, at: lastTick)
            pulldown.rows[2].completedAt = nil
            pulldown.rows[2].values = SetValues(weightKg: 102.5, reps: 12)
        }

        // The 2-minute rest after the Lat Pulldown set ticked last. It needs no label: samples have no alert.
        let rest: RestTimer? = switch start {
        case .rest, .restEnding, .restOffline:
            RestTimer(setID: pulldown.rows[0].id, startedAt: lastTick, seconds: 120, nextLabel: "", owner: .watch)
        case .restNextExercise, .restNoNext:
            RestTimer(setID: pulldown.rows[2].id, startedAt: lastTick, seconds: 120, nextLabel: "", owner: .watch)
        case .set, .oneSided, .cardio, .bodyweight, .lastSet, .offline:
            nil
        }
        return WorkoutSnapshot(
            revision: 1,
            workout: WorkoutSnapshot.Info(
                id: UUID(), title: "Pull", planDayID: nil, startedAt: date.addingTimeInterval(-1200),
                exercises: [pulldown, oneSided, walk, coolDown]
            ),
            rest: rest
        )
    }

    private static func tickAll(_ slot: inout WorkoutSnapshot.Slot, at date: Date) {
        for index in slot.rows.indices {
            slot.rows[index].completedAt = date
        }
    }

    private static func slot(
        _ name: String, kind: ExerciseKind = .strength, order: Int, reps: ClosedRange<Int>?, restSeconds: Int,
        rows: [WorkoutSnapshot.Row]
    ) -> WorkoutSnapshot.Slot {
        WorkoutSnapshot.Slot(
            id: UUID(), exerciseID: nil, name: name, kind: kind, sortOrder: order,
            targetSets: rows.first?.setCount ?? 0, repRangeLow: reps?.lowerBound, repRangeHigh: reps?.upperBound,
            restSeconds: restSeconds, notes: "", rows: rows
        )
    }

    /// `set` counts from 0. `rest` is the seconds of rest after ticking this row, nil for none.
    private static func row(
        set: Int, of setCount: Int, order: Int, side: Side? = nil, values: SetValues, rest: Int?
    ) -> WorkoutSnapshot.Row {
        WorkoutSnapshot.Row(
            id: UUID(), number: set + 1, setCount: setCount, setIndex: set, rowOrder: order, type: .normal,
            side: side, values: values, restAfterTick: rest
        )
    }
}

/// Sends nothing.
private final class SilentSender: CommandSending {
    let isPhoneReachable: Bool

    init(isPhoneReachable: Bool) {
        self.isPhoneReachable = isPhoneReachable
    }

    func send(_ commands: [WatchCommand]) {}
}

/// Schedules nothing.
private final class SilentAlerts: RestAlerting {
    func schedule(at date: Date, body: String) {}
    func cancel() {}
}
