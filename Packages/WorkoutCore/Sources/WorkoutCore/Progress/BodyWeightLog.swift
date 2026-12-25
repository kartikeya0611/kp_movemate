import Foundation
import SwiftData

/// One body weight entry as a plain value, so a screen never holds a model that may be deleted.
public struct BodyWeightEntry: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let date: Date
    public let weightKg: Double
    public let waistCm: Double?

    public init(id: UUID, date: Date, weightKg: Double, waistCm: Double?) {
        self.id = id
        self.date = date
        self.weightKg = weightKg
        self.waistCm = waistCm
    }
}

/// Why an entry wasn't saved. The form prevents the first two.
public enum BodyWeightError: Error, Equatable, LocalizedError {
    case outOfRange, futureDate, entryGone

    public var errorDescription: String? {
        switch self {
        case .outOfRange: "The weight or waist is out of range."
        case .futureDate: "The date is in the future."
        case .entryGone: "This entry has been deleted."
        }
    }
}

/// Reads and changes the body weight entries.
@MainActor
public enum BodyWeightLog {
    public static let weightRange = 20.0...300.0
    public static let waistRange = 30.0...200.0

    /// Newest first; the id keeps equal times in a fixed order.
    static let newestFirst = [SortDescriptor(\BodyMetric.measuredAt, order: .reverse), SortDescriptor(\BodyMetric.id)]

    /// Newest first.
    public static func entries(in context: ModelContext) throws -> [BodyWeightEntry] {
        try context.fetch(FetchDescriptor<BodyMetric>(sortBy: newestFirst)).map {
            BodyWeightEntry(id: $0.id, date: $0.measuredAt, weightKg: $0.weightKg, waistCm: $0.waistCm)
        }
    }

    /// Adds an entry, or changes the one with `id`. Throws, and saves nothing, when a value is out of range,
    /// the date is after `now`, or the entry to change is gone.
    public static func save(
        id: UUID?, date: Date, weightKg: Double, waistCm: Double?, now: Date, in context: ModelContext
    ) throws {
        guard weightRange.contains(weightKg), waistCm.map(waistRange.contains) ?? true else {
            throw BodyWeightError.outOfRange
        }
        guard date <= now else { throw BodyWeightError.futureDate }
        try PlanEditor.saveOrRollback(in: context) {
            if let id {
                guard let metric = try metric(id, in: context) else { throw BodyWeightError.entryGone }
                metric.measuredAt = date
                metric.weightKg = weightKg
                metric.waistCm = waistCm
            } else {
                context.insert(BodyMetric(measuredAt: date, weightKg: weightKg, waistCm: waistCm))
            }
        }
    }

    /// Nothing happens if it is already gone.
    public static func delete(id: UUID, in context: ModelContext) throws {
        try PlanEditor.saveOrRollback(in: context) {
            if let metric = try metric(id, in: context) { context.delete(metric) }
        }
    }

    /// A typed number, in the locale's digits. Nil when the text isn't a number. A comma and a point both count as
    /// the decimal mark: no value here needs a thousands separator, and "80,4" must never be read as 80 or 804.
    public nonisolated static func number(from text: String, locale: Locale = .current) -> Double? {
        let mark = locale.decimalSeparator ?? "."
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacing(mark, with: ".")
            .replacing(",", with: ".")
            .split(separator: ".", omittingEmptySubsequences: false)
        // Parsing stops at the first strange character and keeps what came before, so none may get that far.
        guard parts.count <= 2, parts.joined().unicodeScalars.allSatisfy({ $0.properties.numericType == .decimal })
        else { return nil }
        let style = FloatingPointFormatStyle<Double>(locale: locale).grouping(.never)
        return try? Double(parts.joined(separator: mark), format: style)
    }

    private static func metric(_ id: UUID, in context: ModelContext) throws -> BodyMetric? {
        var descriptor = FetchDescriptor<BodyMetric>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}
