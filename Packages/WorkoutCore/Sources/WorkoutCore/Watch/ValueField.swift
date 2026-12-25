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
        case .reps: reps = reps.map { Self.stepped($0, by: direction, limit: 100) } ?? repRangeLow ?? 8
        case .minutes: durationMinutes = Self.stepped(durationMinutes, by: Double(direction))
        case .speed: speedKmh = Self.stepped(speedKmh, by: 0.1 * Double(direction))
        case .incline: inclinePercent = Self.stepped(inclinePercent, by: 0.5 * Double(direction))
        }
    }

    /// Weight moves by 0.5 kg up to 500. Below 0 is nil: bodyweight. Rounded like the cardio numbers.
    private static func steppedWeight(_ weight: Double?, by direction: Int) -> Double? {
        guard let weight else { return direction > 0 ? 0 : nil }
        if weight <= 0, direction < 0 { return nil }
        return roundedToHundredths(stepped(weight, by: 0.5 * Double(direction), limit: 500))
    }

    /// A cardio number after one step, never below 0. A blank one counts up from 0.
    /// Rounded to hundredths, because adding 0.1 again and again would drift away from 5.6.
    private static func stepped(_ value: Double?, by step: Double) -> Double? {
        if value == nil, step < 0 { return nil }
        return roundedToHundredths(stepped(value ?? 0, by: step, limit: .infinity))
    }

    private static func roundedToHundredths(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }

    /// `value` after one step, never below 0. The limit only stops it going up:
    /// a number typed above it on the phone stays as it is, or turns down.
    private static func stepped<Number: SignedNumeric & Comparable>(
        _ value: Number, by step: Number, limit: Number
    ) -> Number {
        if step > 0 { return max(value, min(value + step, limit)) }
        return max(value + step, 0)
    }
}
