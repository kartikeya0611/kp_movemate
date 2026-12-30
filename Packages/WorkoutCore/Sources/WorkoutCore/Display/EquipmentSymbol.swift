import Foundation

/// SF Symbol shown in place of an exercise picture when the image file is missing.
public enum EquipmentSymbol {
    public static func name(for equipment: String) -> String {
        switch equipment.lowercased() {
        case "cable": "cable.connector"
        case "machine": "gearshape.fill"
        case "bodyweight": "figure.strengthtraining.traditional"
        case "treadmill": "figure.walk"
        default: "dumbbell.fill" // dumbbell, ez bar, smith machine and anything unknown
        }
    }

    /// For a workout without a muscle to show: its first exercise that isn't cardio, or else its first one.
    /// A walk before the weights doesn't make it a walk. Only for a workout that is alive.
    @MainActor
    public static func name(for workout: Workout) -> String {
        let exercises = workout.sortedExercises.compactMap { $0.isAlive ? $0.exercise : nil }.filter(\.isAlive)
        let exercise = exercises.first { $0.kind != .cardio } ?? exercises.first
        return name(for: exercise?.equipment ?? "")
    }
}
