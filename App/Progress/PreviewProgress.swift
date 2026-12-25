#if DEBUG
import Foundation
import WorkoutCore

/// Made-up values for the Progress previews.
enum PreviewProgress {
    static let empty = ProgressOverview(
        lastWorkout: nil, improvements: [], weeks: weeks([0, 0, 0, 0, 0, 0, 0, 0]),
        hasExercises: true, latestWeightKg: nil
    )

    static let firstWeeks = ProgressOverview(
        lastWorkout: .init(title: "Legs", date: daysAgo(1), exerciseCount: 9, records: []),
        improvements: [],
        weeks: weeks([0, 0, 0, 0, 0, 0, 4, 1]),
        hasExercises: true,
        latestWeightKg: nil
    )

    static let months = ProgressOverview(
        lastWorkout: .init(title: "Pull", date: daysAgo(1), exerciseCount: 7, records: [
            .init(id: UUID(), name: "Lat Pulldown", result: "55 kg × 11", gain: "+2.5 kg"),
            .init(id: UUID(), name: "Hammer Curl", result: "14 kg × 12", gain: "+2 reps"),
            .init(id: UUID(), name: "Pull-Up", result: "24 reps", gain: "+3 reps"),
            .init(id: UUID(), name: "Dumbbell Row", result: "26 kg × 10", gain: "+2 kg")
        ]),
        improvements: [
            .init(id: UUID(), name: "Lat Pulldown", gain: "+5 kg"),
            .init(id: UUID(), name: "Leg Press", gain: "+10 kg"),
            .init(id: UUID(), name: "Pull-Up", gain: "+7 reps")
        ],
        weeks: weeks([3, 4, 4, 5, 5, 4, 5, 3]),
        hasExercises: true,
        latestWeightKg: 80.4
    )

    static let days = ["Pull", "Push", "Legs", "Upper", "Arms"].map {
        ProgressDay(id: .planDay(UUID()), name: $0)
    } + [ProgressDay(id: .other, name: "Other")]

    static let rows = [
        ProgressRow(id: UUID(), name: "Lat Pulldown", best: "55 kg × 11"),
        ProgressRow(id: UUID(), name: "Dumbbell Row", best: "26 kg × 10"),
        ProgressRow(id: UUID(), name: "Pull-Up", best: "24 reps"),
        ProgressRow(id: UUID(), name: "Cable Crunch", best: nil)
    ]

    static let withWeight = exercise("Lat Pulldown", [
        [(47.5, 10)], [(47.5, 12)], [(50, 10)], [(50, 12)], [(50, 11)], [(52.5, 10)], [(52.5, 12)], [(55, 11)]
    ])

    static let withoutWeight = exercise("Pull-Up", [
        [(0, 6), (0, 5), (0, 4)], [(0, 7), (0, 6), (0, 4)], [(0, 7), (0, 6), (0, 6)],
        [(0, 9), (0, 7), (0, 5)], [(0, 9), (0, 8), (0, 7)]
    ])

    static let once = exercise("Hammer Curl", [[(14, 12), (14, 10)]])

    /// Newest first.
    static let bodyWeights = [(80.4, 85.0), (80.9, nil), (81.2, nil), (82, 86.5)].enumerated().map { index, values in
        BodyWeightEntry(id: UUID(), date: daysAgo(1 + 7 * index), weightKg: values.0, waistCm: values.1)
    }

    /// One workout a week, the last one yesterday.
    private static func exercise(_ name: String, _ workouts: [[(kg: Double, reps: Int)]]) -> ExerciseProgress {
        ExerciseProgress(exerciseID: UUID(), name: name, workouts: workouts.enumerated().map { index, sets in
            (
                id: UUID(),
                date: daysAgo(1 + 7 * (workouts.count - 1 - index)),
                sets: sets.compactMap { BestSet(weightKg: $0.kg, reps: $0.reps) }
            )
        })
    }

    private static func weeks(_ counts: [Int]) -> [ProgressOverview.Week] {
        let monday = CalendarWeek.days(containing: .now).first ?? .now
        return counts.enumerated().map { index, count in
            .init(start: day(monday, plus: 7 * (index + 1 - counts.count)), workoutCount: count)
        }
    }

    private static func daysAgo(_ days: Int) -> Date {
        day(.now, plus: -days)
    }

    private static func day(_ date: Date, plus days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: date) ?? date
    }
}
#endif
