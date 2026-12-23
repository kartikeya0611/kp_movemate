import SwiftData
import SwiftUI
import UniformTypeIdentifiers
import WorkoutCore

/// Imports a file from Muse: paste or choose it, check the preview, then Import or Cancel.
/// Nothing is saved until Import is tapped.
struct ImportSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var model: ImportModel
    @State private var choosingFile = false
    private let request: ImportRequest

    init(request: ImportRequest, model: ImportModel = ImportModel()) {
        self.request = request
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            content
                .background(Theme.background)
                .navigationTitle("Import from Muse")
                .navigationBarTitleDisplayMode(.inline)
        }
        .tint(Theme.lime)
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.json]) { result in
            read(result)
        }
        // The app's error alert can't appear over a sheet, so the sheet shows its own.
        .workoutErrorAlert()
        .task {
            model.loadUndoRecord(defaults: appState.importDefaults)
            if let data = request.data {
                model.load(data: data, context: modelContext)
            }
        }
    }

    @ViewBuilder private var content: some View {
        @Bindable var model = model
        switch model.phase {
        case .empty:
            ImportStartView(
                undoRecord: model.undoRecord,
                undoMessage: model.undoMessage,
                paste: { model.load(text: $0, context: modelContext) },
                chooseFile: { choosingFile = true },
                undo: undo
            )
            .safeAreaBar(edge: .bottom) {
                ImportActionBar(title: "Cancel", action: dismiss.callAsFunction)
            }
        case .plan(let file, let preview):
            PlanPreviewList(dayCount: file.planDays.count, preview: preview, removeMissing: $model.removeMissing)
                .safeAreaBar(edge: .bottom) {
                    ImportActionBar(
                        canImport: preview.hasChanges(removingMissing: model.removeMissing),
                        importFile: confirm,
                        title: "Cancel",
                        action: dismiss.callAsFunction
                    )
                }
        case .history(let file, let preview):
            HistoryPreviewList(workoutCount: file.workouts.count, preview: preview)
                .safeAreaBar(edge: .bottom) {
                    ImportActionBar(
                        canImport: preview.hasChanges,
                        importFile: confirm,
                        title: "Cancel",
                        action: dismiss.callAsFunction
                    )
                }
        case .failed(let error):
            ContentUnavailableView {
                Label("Can't import this", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error.description)
            } actions: {
                Button("Try another", action: model.reset)
                    .buttonStyle(.bordered)
            }
            .safeAreaBar(edge: .bottom) {
                ImportActionBar(title: "Cancel", action: dismiss.callAsFunction)
            }
        }
    }

    // MARK: - Actions

    /// Reads a file picked in Files. Such a file is outside the app's sandbox,
    /// so access has to be opened before reading and closed afterwards.
    private func read(_ result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            let accessing = url.startAccessingSecurityScopedResource()
            defer {
                if accessing { url.stopAccessingSecurityScopedResource() }
            }
            model.load(data: try Data(contentsOf: url), context: modelContext)
        } catch {
            model.fail(error)
        }
    }

    private func confirm() {
        do {
            appState.importMessage = try model.confirm(context: modelContext, defaults: appState.importDefaults)
            dismiss()
        } catch let error as ImportError {
            model.fail(error)
        } catch {
            appState.report(error, while: "import the file")
        }
    }

    private func undo() {
        do {
            try model.undo(context: modelContext, defaults: appState.importDefaults)
        } catch {
            appState.report(error, while: "undo the import")
        }
    }
}

#if DEBUG
// The file types can only be made by reading JSON.
private func emptyPlanFile() -> PlanFile {
    do {
        return try PlanFile.decode(from: Data(#"{"version": 1, "exercises": [], "planDays": []}"#.utf8))
    } catch {
        fatalError("Preview plan file failed: \(error)")
    }
}

private func emptyHistoryFile() -> HistoryFile {
    do {
        return try HistoryFile.decode(from: Data(#"{"version": 1, "workouts": []}"#.utf8))
    } catch {
        fatalError("Preview history file failed: \(error)")
    }
}

#Preview("Start with Undo") {
    ImportSheet(
        request: ImportRequest(),
        model: ImportModel(undoRecord: ImportUndoRecord(
            date: .now, workoutIDs: [UUID(), UUID(), UUID()], createdExerciseIDs: [], summary: "3 workouts added"))
    )
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
}

#Preview("Plan preview") {
    let preview = PlanImportPreview(
        addedDays: [.init(name: "Arms", lines: ["+ Cable Curl 3×10–12"])],
        changedDays: [.init(name: "Pull", lines: ["+ Cable Fly 3×10–12", "− Pec Deck", "Lat Pulldown: 3→4 sets"])],
        unchangedDays: ["Push", "Legs"],
        missingDays: [.init(name: "Full Body", linkedWorkouts: 3)],
        libraryLines: ["New: Cable Curl"],
        skipped: ["Second 'Pull' in the file"],
        renameHint: nil,
        dayOrder: nil
    )
    ImportSheet(
        request: ImportRequest(),
        model: ImportModel(phase: .plan(emptyPlanFile(), preview))
    )
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
}

#Preview("History preview") {
    let preview = HistoryImportPreview(
        willAdd: [.init(date: "2026-03-02", title: "Pull", setCount: 12, source: "movemate")],
        alreadyImported: [.init(date: "2026-03-01", title: "Push", setCount: 9, source: "movemate")],
        skipped: ["Pull on 2026-03-02 appears twice in this file"],
        newExercises: ["Cable Curl"],
        sameDayNotes: ["You also logged Legs on 2 Mar in the app"]
    )
    ImportSheet(
        request: ImportRequest(),
        model: ImportModel(phase: .history(emptyHistoryFile(), preview))
    )
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
}

#Preview("Error") {
    ImportSheet(
        request: ImportRequest(),
        model: ImportModel(phase: .failed(ImportError(
            field: "planDays[0].exercises[0].targetSets", line: 9, reason: "expected a whole number")))
    )
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
}
#endif
