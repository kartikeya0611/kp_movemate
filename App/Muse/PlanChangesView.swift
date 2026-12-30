import SwiftUI
import WorkoutCore

/// What Muse's last update changed, with Undo, and the days it suggests removing.
/// Shown in `PlanChangesSheet`, and pushed on the Muse sheet.
struct PlanChangesView: View {
    @Environment(MuseConnector.self) private var museConnector: MuseConnector?
    @Environment(\.dismiss) private var dismiss

    /// Only for previews; otherwise the connector's.
    var previewStatus: MuseStatus?
    // Each is shown at the button it is about.
    @State private var answerFailure: String?
    @State private var undoFailure: String?

    var body: some View {
        let status = previewStatus ?? museConnector?.status ?? MuseStatus()
        List {
            if let question = status.removalQuestion {
                RemovalQuestionSection(
                    question: question, canAnswer: !status.isWorkoutUnfinished, failure: answerFailure, answer: answer)
            }
            if let update = status.update {
                // Not a second time when both came together.
                PlanUpdateSections(update: update, showsDate: update.receivedAt != status.removalQuestion?.receivedAt)
            }
        }
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .safeAreaBar(edge: .bottom) {
            if status.isWorkoutUnfinished {
                Text(MuseText.afterWorkout(canUndo: status.update != nil, canAnswer: status.removalQuestion != nil))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding()
            } else if status.update != nil {
                VStack(spacing: 8) {
                    if let undoFailure {
                        Text(undoFailure)
                            .font(.subheadline)
                            .foregroundStyle(Theme.softRed)
                            .multilineTextAlignment(.center)
                    }
                    UndoPlanChangesButton(failure: $undoFailure, undone: dismiss.callAsFunction) {
                        Text("Undo these changes")
                            .font(.headline)
                            .multilineTextAlignment(.center)
                            .padding(8)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Theme.control, in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
        }
        .navigationTitle("Plan changes")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { museConnector?.planChangesOpened() }
    }

    private func answer(remove: Bool) {
        guard let museConnector else { return }
        do {
            try museConnector.answerRemoval(remove: remove)
            answerFailure = nil
            undoFailure = nil
            // Kept, and nothing else to show.
            if museConnector.update == nil { dismiss() }
        } catch {
            answerFailure = "Couldn't save your answer. Your plan is as it was. Try again."
        }
    }
}
