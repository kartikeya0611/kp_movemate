import Foundation
import WorkoutCore

/// Text shared by the History cards and the workout detail.
@MainActor
enum HistoryFormat {
    /// "Mon 21 Dec" in the user's locale.
    static func date(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    /// Whole minutes from start to finish (0 for an unfinished workout).
    static func minutes(_ workout: Workout) -> Int {
        guard let finishedAt = workout.finishedAt else { return 0 }
        return max(0, Int((finishedAt.timeIntervalSince(workout.startedAt) / 60).rounded()))
    }

    /// "1 hr, 5 min" style duration.
    static func duration(minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    static func duration(_ workout: Workout) -> String {
        duration(minutes: minutes(workout))
    }

    /// "4200 kg" (ticked working sets, see `WorkoutSummary.volumeKg`).
    static func volume(_ workout: Workout) -> String {
        "\(WorkoutSummary.volumeKg(workout).formatted(.number.precision(.fractionLength(0)))) kg"
    }

    /// A logged row's values: "70 × 10", "BW × 10", or cardio "15 min · 5.5 km/h · 10%".
    static func values(of set: WorkoutSet, kind: ExerciseKind) -> String {
        switch kind {
        case .strength:
            let weight = set.weightKg.map(WorkoutSummary.formatWeight) ?? "BW"
            let reps = set.reps.map(String.init) ?? "—"
            return "\(weight) × \(reps)"
        case .cardio:
            var parts: [String] = []
            if let minutes = set.durationMinutes { parts.append("\(WorkoutSummary.formatWeight(minutes)) min") }
            if let speed = set.speedKmh { parts.append("\(WorkoutSummary.formatWeight(speed)) km/h") }
            if let incline = set.inclinePercent { parts.append("\(WorkoutSummary.formatWeight(incline))%") }
            return parts.isEmpty ? "—" : parts.joined(separator: " · ")
        }
    }
}
