import Foundation

/// What the finish screen says about a workout, as plain values: it holds no stored model.
public struct FinishSummary: Identifiable, Hashable, Sendable {
    /// The workout's id.
    public let id: UUID
    public let title: String
    public let minutes: Int
    /// Ticked sets as the workout screen counts them (`WorkoutSummary.setCounts`): warm-ups and cardio included.
    public let setCount: Int
    /// The trained muscles, in the order they were first ticked.
    public let muscles: [Muscle]
    /// The trained parts of each of `muscles`.
    public let parts: [Muscle: Set<BodyPart>]
    public let records: [ProgressOverview.NewRecord]

    /// `records` are the workout's own (`ProgressReader.records(of:in:)`).
    @MainActor
    public init(workout: Workout, records: [ProgressOverview.NewRecord], targets: MuscleTargets) {
        let sets = CountedSet.all(in: workout)
        var muscles: [Muscle] = []
        var parts: [Muscle: Set<BodyPart>] = [:]
        for set in sets {
            let trained = set.parts(targets: targets)
            // `allCases` gives the muscles of one set a fixed order.
            for muscle in Muscle.allCases {
                let own = trained.filter { $0.muscle == muscle }
                guard !own.isEmpty else { continue }
                if parts[muscle] == nil { muscles.append(muscle) }
                parts[muscle, default: []].formUnion(own)
            }
        }

        id = workout.id
        title = workout.title
        minutes = workout.durationMinutes ?? 0
        setCount = WorkoutSummary.setCounts(workout).done
        self.muscles = muscles
        self.parts = parts
        self.records = records
    }
}
