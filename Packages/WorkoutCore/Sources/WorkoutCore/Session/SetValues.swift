import Foundation

/// The numbers a set row can hold: weight and reps for strength, duration / speed / incline for cardio.
public struct SetValues: Codable, Equatable, Sendable {
    public var weightKg: Double?
    public var reps: Int?
    public var durationMinutes: Double?
    public var speedKmh: Double?
    public var inclinePercent: Double?

    public init(
        weightKg: Double? = nil,
        reps: Int? = nil,
        durationMinutes: Double? = nil,
        speedKmh: Double? = nil,
        inclinePercent: Double? = nil
    ) {
        self.weightKg = weightKg
        self.reps = reps
        self.durationMinutes = durationMinutes
        self.speedKmh = speedKmh
        self.inclinePercent = inclinePercent
    }

    /// No values at all (no history to copy from).
    public static let empty = SetValues()

    /// Whether these are enough to tick a set: reps for strength (no weight = bodyweight), minutes for cardio.
    public func canTick(as kind: ExerciseKind) -> Bool {
        switch kind {
        case .strength: reps != nil
        case .cardio: durationMinutes != nil
        }
    }
}

extension WorkoutSet {
    /// The row's numbers, all together.
    var values: SetValues {
        get {
            SetValues(
                weightKg: weightKg,
                reps: reps,
                durationMinutes: durationMinutes,
                speedKmh: speedKmh,
                inclinePercent: inclinePercent
            )
        }
        set {
            weightKg = newValue.weightKg
            reps = newValue.reps
            durationMinutes = newValue.durationMinutes
            speedKmh = newValue.speedKmh
            inclinePercent = newValue.inclinePercent
        }
    }
}
