import SwiftUI
import WorkoutCore

/// The Muse sheet before a file is read: the connection, Muse's last change, Paste, Choose File, and Undo for the
/// last history import.
struct ImportStartView: View {
    @Environment(MuseConnector.self) private var museConnector: MuseConnector?
    @Environment(\.dismiss) private var dismiss

    /// Nil when there is no connector. Then only importing by hand is offered.
    let museStatus: MuseStatus?
    let undoRecord: ImportUndoRecord?
    let undoMessage: String?
    let paste: (String) -> Void
    let chooseFile: () -> Void
    let undo: () -> Void

    @State private var confirmingUndo = false
    @State private var addressEntry = MuseAddressEntry()

    var body: some View {
        List {
            if let museStatus {
                if museStatus.state == .notSetUp {
                    MuseAddressForm(
                        entry: $addressEntry, isConnecting: museStatus.isConnecting, title: "Connect to Muse",
                        explanation: "Muse will be able to read your workouts, notes, plan, body weight and waist. They are stored in your Cloudflare inbox, and Muse may remember them.")
                } else {
                    MuseConnectionSection(status: museStatus) { museConnector?.setOn($0) }
                }
                MuseLastChangeSection(status: museStatus)
            }

            Section {
                PasteButton(payloadType: String.self) { strings in
                    // The system may call this off the main thread.
                    Task { @MainActor in
                        if let text = strings.first { paste(text) }
                    }
                }
                // The system draws its text white, which is hard to read on the accent.
                .tint(Theme.control)
                Button("Choose File", systemImage: "folder", action: chooseFile)
            } header: {
                SectionTitle("Import by hand")
            } footer: {
                Text("Ask Muse for your plan or workout history, then paste its reply here or choose the .json file. You'll see what changes before anything is saved.")
                    .foregroundStyle(Theme.secondaryText)
            }
            .cardRows()

            if let undoRecord {
                Section {
                    Text(summary(of: undoRecord))
                    Button("Undo", systemImage: "arrow.uturn.backward", role: .destructive) {
                        confirmingUndo = true
                    }
                    .foregroundStyle(.red)
                    .confirmationDialog("Undo last import?", isPresented: $confirmingUndo, titleVisibility: .visible) {
                        Button("Undo Import", role: .destructive, action: undo)
                    } message: {
                        Text(question(for: undoRecord))
                    }
                }
                .cardRows()
            }

            if let undoMessage {
                Section {
                    Label(undoMessage, systemImage: "checkmark.circle")
                }
                .cardRows()
            }
        }
        .scrollContentBackground(.hidden)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done", action: dismiss.callAsFunction)
                    .tint(Theme.bright)
            }
        }
        .onDisappear { addressEntry.key = "" }
    }

    /// "Last import: 3 workouts on 23 Dec", with the year when it isn't this year. `now` is read as the sheet opens.
    private func summary(of record: ImportUndoRecord) -> String {
        let count = record.workoutIDs.count
        let day = ProgressFormat.day(record.date, now: .now)
        return "Last import: \(count) \(count == 1 ? "workout" : "workouts") on \(day)"
    }

    private func question(for record: ImportUndoRecord) -> String {
        let count = record.workoutIDs.count
        let what = count == 1
            ? "the workout this import added, including any edits you made to it"
            : "the \(count) workouts this import added, including any edits you made to them"
        return "Remove \(what)? Workouts you logged in the app are not affected."
    }
}
