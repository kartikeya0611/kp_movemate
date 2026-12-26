import SwiftUI
import WorkoutCore

/// Undoes Muse's last update after asking. The label is up to the caller.
struct UndoPlanChangesButton<Label: View>: View {
    @Environment(MuseConnector.self) private var museConnector: MuseConnector?

    /// Set to a message when it failed, and to nil when it worked.
    @Binding var failure: String?
    var undone: () -> Void = {}
    @ViewBuilder let label: Label

    @State private var isAsking = false
    @State private var hasHandEdits = false

    var body: some View {
        Button(role: .destructive, action: ask) { label }
            .confirmationDialog("Undo Muse's changes?", isPresented: $isAsking, titleVisibility: .visible) {
                Button("Undo Changes", role: .destructive, action: undo)
            } message: {
                Text(MuseText.undoQuestion(hasHandEdits: hasHandEdits))
            }
    }

    private func ask() {
        hasHandEdits = museConnector?.hasHandEdits() ?? false
        isAsking = true
    }

    private func undo() {
        do {
            try museConnector?.undo()
            failure = nil
            undone()
        } catch {
            failure = "Couldn't undo the changes. Your plan is as it was. Try again."
        }
    }
}
