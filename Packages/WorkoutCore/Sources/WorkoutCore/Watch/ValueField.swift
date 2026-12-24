import Foundation

/// A number the Digital Crown can change.
public enum ValueField: Sendable {
    case weight, reps, minutes, speed, incline
}

extension SetValues {
    /// These numbers after turning the Crown by `steps` (negative turns down), one step at a time.
    /// Blank reps start at `repRangeLow`, or 8.
    func turning(_ field: ValueField, steps: Int, repRangeLow: Int?) -> SetValues {
        var values = self
        for _ in 0..<abs(steps) {
            values.step(field, by: steps.signum(), repRangeLow: repRangeLow)
        }
        return values
    }

    /// Moves one number a single step up (`direction` 1) or down (-1).
    private mutating func step(_ field: ValueField, by direction: Int, repRangeLow: Int?) {
        switch field {
        case .weight: weightKg = Self.steppedWeight(weightKg, by: direction)
        case .reps: reps = reps.map { min(max($0 + direction, 0), 100) } ?? repRangeLow ?? 8
        case .minutes: durationMinutes = Self.stepped(durationMinutes, by: direction, stepsPerUnit: 1)
        case .speed: speedKmh = Self.stepped(speedKmh, by: direction, stepsPerUnit: 10)
        case .incline: inclinePercent = Self.stepped(inclinePercent, by: direction, stepsPerUnit: 2)
        }
    }

    /// Weight moves by 0.5 kg up to 500. Below 0 is nil: bodyweight.
    private static func steppedWeight(_ weight: Double?, by direction: Int) -> Double? {
        guard let weight else { return direction > 0 ? 0 : nil }
        if weight <= 0, direction < 0 { return nil }
        return min(max(weight + 0.5 * Double(direction), 0), 500)
    }

    /// A cardio number after one step, never below 0. A blank one counts up from 0.
    /// Counting in whole steps keeps 5.5 + 0.1 at exactly 5.6, where adding 0.1 again and again would drift.
    private static func stepped(_ value: Double?, by direction: Int, stepsPerUnit: Double) -> Double? {
        if value == nil, direction < 0 { return nil }
        let steps = ((value ?? 0) * stepsPerUnit + Double(direction)).rounded()
        return max(steps, 0) / stepsPerUnit
    }
}
