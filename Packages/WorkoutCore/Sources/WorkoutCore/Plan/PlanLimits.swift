import Foundation

/// The ranges the plan editor offers. Plans written by Muse and imported are not held to them.
public enum PlanLimits {
    public static let sets = 1...10
    public static let reps = 1...50
    public static let restSeconds = 0...600
    /// How far one tap on the rest stepper moves.
    public static let restStep = 15
    /// What a newly added strength exercise starts with.
    public static let defaultSets = 3
    public static let defaultReps = 8...12
}
