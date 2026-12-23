import Foundation
import SwiftData

/// Loads a history file into SwiftData as finished workouts. Previewing is in `HistoryImporter+Preview`,
/// writing in `HistoryImporter+Apply`, and both share the matching in `HistoryImporter+Matching`.
@MainActor
public enum HistoryImporter {
    /// Imports every workout in the file and returns how many were added.
    /// A workout already in the store (same start time and title, compared loosely) is skipped, so importing twice
    /// adds nothing. Validates the whole file before inserting anything, and saves once. Used for the bundled
    /// first-launch load, which has no preview and no undo; `apply` is the same import with a receipt.
    @discardableResult
    public static func importHistory(
        context: ModelContext,
        data: Data,
        calendar: Calendar = .current
    ) throws -> Int {
        let file = try HistoryFile.decode(from: data)
        let source = ImportSource(json: String(decoding: data, as: UTF8.self), lineOffset: 0)
        do {
            return try apply(file, source: source, context: context, calendar: calendar).workoutIDs.count
        } catch let error as ImportError {
            // This path has no pasted text to point into, so problems keep the field-only form.
            throw PlanImportError.invalidFile(field: error.field ?? "(root)", reason: error.reason)
        }
    }

    /// 12:00 on the given `yyyy-MM-dd` day in `calendar`, or nil if the text isn't a real date.
    static func startOfWorkout(on text: String, calendar: Calendar) -> Date? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else { return nil }
        let components = DateComponents(year: year, month: month, day: day, hour: 12)
        guard let date = calendar.date(from: components) else { return nil }
        // calendar.date(from:) rolls invalid days over (Feb 30 -> Mar 2), so check it round-trips.
        let back = calendar.dateComponents([.year, .month, .day], from: date)
        guard back.year == year, back.month == month, back.day == day else { return nil }
        return date
    }
}
