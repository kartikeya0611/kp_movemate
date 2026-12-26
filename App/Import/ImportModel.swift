import Foundation
import OSLog
import SwiftData
import WorkoutCore

/// What the Import sheet is showing, and the steps between screens: read a file, preview it,
/// import it, or undo the last history import. The reading and saving itself is done by WorkoutCore.
@Observable @MainActor
final class ImportModel {
    enum Phase {
        case empty
        case plan(PlanFile, PlanImportPreview)
        case history(HistoryFile, HistoryImportPreview)
        case failed(ImportError)
    }

    private(set) var phase: Phase
    /// The "Also remove these days" switch. Off again for every new file.
    var removeMissing = false
    /// The history import that can be undone, or nil.
    private(set) var undoRecord: ImportUndoRecord?
    /// "Removed 3 workouts.", shown after an undo.
    private(set) var undoMessage: String?
    /// The pasted text the preview came from; apply needs it to name a line if something is wrong.
    private var source: ImportSource?

    init(phase: Phase = .empty, undoRecord: ImportUndoRecord? = nil) {
        self.phase = phase
        self.undoRecord = undoRecord
    }

    // MARK: Reading

    /// Reads pasted text and shows its preview, or why it can't be imported. Saves nothing.
    func load(text: String, context: ModelContext) {
        show(context: context) { () throws(ImportError) in try ImportFile.read(text: text) }
    }

    /// Same as `load(text:context:)` for a picked or opened file.
    func load(data: Data, context: ModelContext) {
        show(context: context) { () throws(ImportError) in try ImportFile.read(data: data) }
    }

    private func show(
        context: ModelContext,
        reading read: () throws(ImportError) -> (file: ImportFile, source: ImportSource)
    ) {
        removeMissing = false
        undoMessage = nil
        do {
            let (file, source) = try read()
            self.source = source
            switch file {
            case .plan(let plan):
                phase = .plan(plan, try PlanImporter.preview(plan, source: source, context: context))
            case .history(let history):
                phase = .history(history, try HistoryImporter.preview(history, source: source, context: context))
            }
        } catch let error as ImportError {
            phase = .failed(error)
        } catch {
            fail(error)
        }
    }

    /// Shows the error screen.
    func fail(_ error: any Error) {
        if let error = error as? ImportError {
            phase = .failed(error)
        } else {
            Logger.workout.error("Import failed: \(String(describing: error), privacy: .public)")
            phase = .failed(ImportError(field: nil, line: nil, reason: error.localizedDescription))
        }
    }

    /// "Try another": back to the start screen.
    func reset() {
        phase = .empty
        source = nil
    }

    // MARK: Importing

    /// Imports the previewed file and returns the confirmation sentence, or nil when there is nothing to say.
    /// `defaults` is where a history import, and the last update from Muse, are remembered for Undo.
    func confirm(context: ModelContext, defaults: UserDefaults) throws -> String? {
        guard let source else { return nil }
        // A failed import rolls back everything unsaved, so save pending edits first.
        try context.save()
        let message: String
        switch phase {
        case .plan(let file, _):
            let memory = MuseMemory(defaults: defaults)
            // Usually done at launch already. Afterwards this plan would be taken for Muse's.
            try MusePlanUpdater.settleCutOff(in: context, memory: memory)
            message = try PlanImporter.apply(file, source: source, removingMissingDays: removeMissing, context: context)
            // The user has chosen this plan, so undoing an earlier update from Muse must not wipe it.
            memory.forgetUpdate()
        case .history(let file, _):
            let receipt = try HistoryImporter.apply(file, source: source, context: context)
            // An import that turned out to add nothing must not replace the Undo record of an earlier one.
            if !receipt.workoutIDs.isEmpty {
                ImportUndo.record(receipt, at: .now, defaults: defaults)
            }
            message = receipt.summary
        case .empty, .failed:
            return nil
        }
        // Leaves the preview, so a second tap while the sheet closes can't import twice.
        reset()
        return message.isEmpty ? nil : message
    }

    // MARK: Undo

    func loadUndoRecord(defaults: UserDefaults) {
        undoRecord = ImportUndo.load(defaults: defaults)
    }

    /// Removes what the last history import added.
    func undo(context: ModelContext, defaults: UserDefaults) throws {
        try context.save()
        let removed = try ImportUndo.undo(context: context, defaults: defaults)
        undoMessage = removed == 1 ? "Removed 1 workout." : "Removed \(removed) workouts."
        loadUndoRecord(defaults: defaults)
    }
}
