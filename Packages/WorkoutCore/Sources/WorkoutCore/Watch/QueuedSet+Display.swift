import Foundation

/// The texts for the Watch's value boxes and its "Next set" card.
extension QueuedSet {
    /// The numbers this set has, in on-screen order.
    public var fields: [ValueField] {
        switch slot.kind {
        case .strength: [.weight, .reps]
        case .cardio: [.minutes, .speed, .incline]
        }
    }

    /// The number without its unit: "102.5". No weight reads "BW" (bodyweight), another missing number "–".
    public func text(for field: ValueField) -> String {
        if let number = number(for: field) { return WorkoutSummary.formatWeight(number) }
        return field == .weight ? "BW" : "–"
    }

    /// The unit to show with `text(for:)`, or nil for bodyweight.
    public func unit(for field: ValueField) -> String? {
        switch field {
        case .weight: row.values.weightKg == nil ? nil : "kg"
        case .reps: "reps"
        case .minutes: "min"
        case .speed: "km/h"
        case .incline: "%"
        }
    }

    /// What VoiceOver reads for the number: "102.5 kg", "Bodyweight" or "Empty".
    public func spokenText(for field: ValueField) -> String {
        guard number(for: field) != nil, let unit = unit(for: field) else {
            return field == .weight ? "Bodyweight" : "Empty"
        }
        return "\(text(for: field)) \(unit)"
    }

    /// Which set this is, for someone doing `slotID`: "Set 3 of 3" in the same exercise,
    /// "Set 1 · Seated Cable Row" in another.
    public func detail(after slotID: UUID?) -> String {
        slot.id == slotID ? title : nextLabel
    }

    private func number(for field: ValueField) -> Double? {
        switch field {
        case .weight: row.values.weightKg
        case .reps: row.values.reps.map(Double.init)
        case .minutes: row.values.durationMinutes
        case .speed: row.values.speedKmh
        case .incline: row.values.inclinePercent
        }
    }
}
