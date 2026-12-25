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
        guard number(for: field) != nil else {
            return field == .weight ? "Bodyweight" : "Empty"
        }
        return textWithUnit(for: field)
    }

    /// Which set this is, for someone doing `slotID`: "Set 3 of 3" in the same exercise,
    /// "Set 1 · Seated Cable Row" in another.
    public func detail(after slotID: UUID?) -> String {
        slot.id == slotID ? title : nextLabel
    }

    /// The slot to give `detail(after:)` when `setID` was the last set done: this set's own slot if both belong
    /// to it, otherwise nil, so that the text names the exercise.
    public func slotID(ifContinuingFrom setID: UUID) -> UUID? {
        slot.rows.contains { $0.id == setID } ? slot.id : nil
    }

    /// The next set as one line, below a cardio set: "Next: 5 min · 4 km/h" in the same exercise,
    /// "Next: Cool-Down Walk · 5 min" or "Next: Seated Cable Row · 55 kg × 12" in another.
    /// The name comes first, so on a small screen the numbers are cut before it.
    public func line(after slotID: UUID?) -> String {
        if slot.id == slotID { return "Next: \(valuesText)" }
        let numbers = switch slot.kind {
        case .strength: valuesText
        case .cardio: textWithUnit(for: .minutes)
        }
        return "Next: \(slot.name) · \(numbers)"
    }

    /// "102.5 kg", "BW" or "– min".
    func textWithUnit(for field: ValueField) -> String {
        [text(for: field), unit(for: field)].compactMap(\.self).joined(separator: " ")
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
