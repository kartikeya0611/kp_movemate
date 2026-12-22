import Foundation

public enum ExerciseKind: String, Codable, Sendable {
    case strength, cardio
}

public enum WorkoutSource: String, Codable, Sendable {
    case app, museImport, movemate, dashboard
}

public enum SetType: String, Codable, Sendable {
    case normal, warmup, drop
}

public enum Side: String, Codable, Sendable {
    case left, right
}
