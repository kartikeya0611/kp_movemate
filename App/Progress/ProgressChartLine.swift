import WorkoutCore

/// What the line of an exercise's chart follows: one of its two buttons.
enum ProgressChartLine: Hashable {
    case strength, weight, totalReps, bestSet

    /// The first is selected at first.
    static func choices(for measure: ProgressMeasure) -> [ProgressChartLine] {
        switch measure {
        case .weight: [.strength, .weight]
        case .totalReps: [.totalReps, .bestSet]
        }
    }

    var title: String {
        switch self {
        case .strength: "Strength"
        case .weight: "Weight"
        case .totalReps: "Total reps"
        case .bestSet: "Best set"
        }
    }

    var caption: String {
        switch self {
        case .strength: "Goes up when you lift more or do more reps."
        case .weight: "Your heaviest set each time, in kg."
        case .totalReps: "All your reps in one workout."
        case .bestSet: "The most reps in one set."
        }
    }

    /// Where the point is drawn. For `strength` it is an estimate: never show or speak it.
    func height(of session: ExerciseProgress.Session) -> Double {
        switch self {
        case .strength: session.strength
        case .weight: session.bestSet.weightKg
        case .totalReps: Double(session.totalReps)
        case .bestSet: Double(session.bestSet.reps)
        }
    }

    /// What was really done: "55 kg × 11", or "24 reps".
    func result(of session: ExerciseProgress.Session, in progress: ExerciseProgress) -> String {
        switch self {
        case .strength, .weight, .totalReps: progress.resultText(session)
        case .bestSet: session.bestSet.reps == 1 ? "1 rep" : "\(session.bestSet.reps) reps"
        }
    }
}
