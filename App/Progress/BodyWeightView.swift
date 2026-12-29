import OSLog
import SwiftData
import SwiftUI
import WorkoutCore

/// Body weight: the latest, a chart and every entry, with a form to add or correct one.
struct BodyWeightView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    /// Newest first; nil until read.
    @State private var entries: [BodyWeightEntry]?
    @State private var hasFailed = false
    /// When the entries were last read; decides which dates show their year.
    @State private var now = Date.now

    var body: some View {
        @Bindable var appState = appState
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
            .navigationTitle("Body weight")
            .toolbar {
                Button("Add", systemImage: "plus", action: add)
                    .tint(Theme.bright)
            }
            .refreshingProgress(read)
            .sheet(item: $appState.bodyWeightForm, onDismiss: appState.openPendingImportIfAny) { target in
                BodyWeightForm(target: target)
                    .environment(appState)
            }
    }

    @ViewBuilder private var content: some View {
        if let entries {
            if entries.isEmpty {
                ContentUnavailableView {
                    Label("No Body Weight Yet", systemImage: "scalemass")
                } actions: {
                    Button(action: add) {
                        Text("Add")
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                }
            } else {
                ScrollView {
                    BodyWeightDetails(entries: entries, now: now, edit: edit, delete: delete)
                }
                .swipeActionsContainer()
            }
        } else if hasFailed {
            ProgressFailedView()
        } else {
            Color.clear
        }
    }

    private func add() {
        appState.bodyWeightForm = .add(latestWeightKg: entries?.first?.weightKg)
    }

    private func edit(_ entry: BodyWeightEntry) {
        appState.bodyWeightForm = .edit(entry)
    }

    private func delete(_ entry: BodyWeightEntry) {
        do {
            try BodyWeightLog.delete(id: entry.id, in: modelContext)
        } catch {
            appState.report(error, while: "delete the body weight")
        }
    }

    /// Earlier entries stay on screen if reading fails.
    private func read() {
        now = .now
        do {
            entries = try BodyWeightLog.entries(in: modelContext)
            hasFailed = false
        } catch {
            Logger.workout.error("Couldn't load the body weights: \(String(describing: error), privacy: .public)")
            hasFailed = true
        }
    }
}

#Preview {
    NavigationStack {
        BodyWeightView()
    }
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
}
