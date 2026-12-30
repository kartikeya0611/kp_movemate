import Foundation

/// What an exercise is judged by: its best set, or total reps in a workout when it was never done with weight.
public enum ProgressMeasure: Sendable {
    case weight, totalReps
}

/// One exercise over time, as plain values, so a screen never holds a model that may be deleted.
public struct ExerciseProgress: Hashable, Sendable {
    /// One workout's result, however many slots the exercise had in it.
    public struct Session: Identifiable, Hashable, Sendable {
        /// The workout's id.
        public let id: UUID
        /// The workout's start.
        public let date: Date
        public let bestSet: BestSet
        public let totalReps: Int
        /// The highest of the workout's sets; for drawing only.
        public let strength: Double
        public let isRecord: Bool
    }

    public let exerciseID: UUID
    public let name: String
    public let measure: ProgressMeasure
    /// Oldest first.
    public let sessions: [Session]
    /// The first session that reached the best.
    public let best: Session?

    /// `workouts` come in any order, each with its counted sets.
    public init(exerciseID: UUID, name: String, workouts: [(id: UUID, date: Date, sets: [BestSet])]) {
        let measure: ProgressMeasure = workouts.contains { $0.sets.contains { $0.weightKg > 0 } }
            ? .weight : .totalReps
        // By start time, not by order of saving; the id keeps equal times stable.
        let ordered = workouts.sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }

        var sessions: [Session] = []
        var best: Session?
        for workout in ordered {
            guard let first = workout.sets.first else { continue }
            let bestSet = workout.sets.dropFirst().reduce(first) { $1.isBetter(than: $0) ? $1 : $0 }
            let totalReps = workout.sets.reduce(0) { $0 + $1.reps }
            let beatsBest = best.map {
                Self.beats((bestSet, totalReps), ($0.bestSet, $0.totalReps), by: measure)
            }
            let session = Session(
                id: workout.id,
                date: workout.date,
                bestSet: bestSet,
                totalReps: totalReps,
                strength: workout.sets.map(\.strength).max() ?? 0,
                // Never the first time, and never without weight once the exercise is judged by weight.
                isRecord: beatsBest == true && (measure == .totalReps || bestSet.weightKg > 0)
            )
            sessions.append(session)
            if beatsBest != false { best = session }
        }

        self.exerciseID = exerciseID
        self.name = name
        self.measure = measure
        self.sessions = sessions
        self.best = best
    }

    /// The latest 30; judged by weight, only those with weight.
    public var chartSessions: [Session] {
        let shown = measure == .weight ? sessions.filter { $0.bestSet.weightKg > 0 } : sessions
        return Array(shown.suffix(30))
    }

    /// "55 kg × 11", or in total reps "24 reps".
    public func resultText(_ session: Session) -> String {
        switch measure {
        case .weight: session.bestSet.text
        case .totalReps: Self.repsText(session.totalReps)
        }
    }

    /// Strictly better, by this exercise's measure.
    func isBetter(_ new: Session, than old: Session) -> Bool {
        Self.beats((new.bestSet, new.totalReps), (old.bestSet, old.totalReps), by: measure)
    }

    /// The best of some of the sessions.
    func best(of sessions: some Sequence<Session>) -> Session? {
        sessions.max { isBetter($1, than: $0) }
    }

    /// How much better `new` is than `old`: "+2.5 kg" when the weight changed, else "+2 reps".
    func gain(from old: Session, to new: Session) -> String {
        switch measure {
        case .totalReps:
            return "+" + Self.repsText(new.totalReps - old.totalReps)
        case .weight:
            let kg = new.bestSet.weightKg - old.bestSet.weightKg
            guard kg == 0 else { return "+\(WorkoutSummary.formatWeight(kg)) kg" }
            return "+" + Self.repsText(new.bestSet.reps - old.bestSet.reps)
        }
    }

    /// The number that `gain` names, counting up from `old` to `new`.
    func count(from old: Session, to new: Session) -> RecordCount {
        switch measure {
        case .totalReps: RecordCount(.totalReps, from: Double(old.totalReps), to: Double(new.totalReps))
        case .weight where old.bestSet.weightKg == new.bestSet.weightKg:
            RecordCount(
                .reps(weightKg: new.bestSet.weightKg), from: Double(old.bestSet.reps), to: Double(new.bestSet.reps))
        case .weight:
            RecordCount(.weight(reps: new.bestSet.reps), from: old.bestSet.weightKg, to: new.bestSet.weightKg)
        }
    }

    static func repsText(_ reps: Int) -> String {
        reps == 1 ? "1 rep" : "\(reps) reps"
    }

    private static func beats(
        _ new: (set: BestSet, totalReps: Int),
        _ old: (set: BestSet, totalReps: Int),
        by measure: ProgressMeasure
    ) -> Bool {
        switch measure {
        case .weight: new.set.isBetter(than: old.set)
        case .totalReps: new.totalReps > old.totalReps
        }
    }
}
