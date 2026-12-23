import Foundation
import SwiftData

extension HistoryImporter {
    /// Describes what importing `file` would do, without changing or saving anything.
    ///
    /// Throws an `ImportError` (with its line in the pasted text, using `source`) for a date that isn't
    /// `yyyy-MM-dd` or an empty exercise name.
    public static func preview(
        _ file: HistoryFile,
        source: ImportSource,
        context: ModelContext,
        calendar: Calendar = .current
    ) throws -> HistoryImportPreview {
        preview(of: try match(file, source: source, context: context, calendar: calendar))
    }

    /// The preview for a match that has already been made, so apply can describe exactly what it is about to do.
    static func preview(of match: HistoryMatch) -> HistoryImportPreview {
        func row(_ entry: HistoryMatch.Entry) -> HistoryImportPreview.Row {
            .init(
                date: entry.dto.date,
                title: NameKey.trimmed(entry.dto.title),
                setCount: entry.dto.sets.count,
                source: entry.source.rawValue)
        }
        return HistoryImportPreview(
            willAdd: match.willAdd.map(row),
            alreadyImported: match.alreadyImported.map(row),
            skipped: match.skipped,
            newExercises: match.newExercises,
            sameDayNotes: match.sameDayNotes)
    }
}
