import Foundation
import OSLog
import WorkoutCore

/// The bundled do's, don'ts and demo videos, read once when the first demo opens.
enum ExerciseGuides {
    /// Empty if the file is missing or broken: the demos then fall back to each exercise's form cues.
    static let library: ExerciseGuideLibrary = {
        guard let url = Bundle.main.url(forResource: "exercise-guides", withExtension: "json") else {
            Logger.workout.error("exercise-guides.json is missing from the app bundle")
            return .empty
        }
        do {
            return try ExerciseGuideLibrary(data: Data(contentsOf: url))
        } catch {
            Logger.workout.error("Reading the exercise guides failed: \(String(describing: error), privacy: .public)")
            return .empty
        }
    }()

    @MainActor
    static func demo(for exercise: Exercise) -> ExerciseDemo {
        ExerciseDemo(exercise: exercise, library: library)
    }
}
