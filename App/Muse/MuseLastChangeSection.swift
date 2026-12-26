import SwiftUI
import WorkoutCore

/// "Last change from Muse" on the Muse sheet: an unanswered question, a plan that couldn't be used, and the last
/// update with Undo. Nothing when there is none of them.
struct MuseLastChangeSection: View {
    let status: MuseStatus
    @State private var failure: String?

    var body: some View {
        if status.removalQuestion != nil || status.planProblem != nil || status.update != nil {
            Section("Last change from Muse") {
                if let question = status.removalQuestion {
                    NavigationLink(MuseNotice.removal(days: question.days).text, value: MuseRoute.planChanges)
                }
                if let problem = status.planProblem {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(MuseNotice.unusable.text)
                            .foregroundStyle(Theme.softRed)
                        Text(problem.reason)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text("Your plan is unchanged. Ask Muse to send it again.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let update = status.update {
                    NavigationLink(value: MuseRoute.planChanges) {
                        LabeledContent(
                            MuseText.lastChange(days: update.days), value: MuseText.day(update.receivedAt, now: .now))
                    }
                    if status.isWorkoutUnfinished {
                        Text(MuseText.afterWorkout(canUndo: true, canAnswer: status.removalQuestion != nil))
                            .foregroundStyle(.secondary)
                    } else {
                        UndoPlanChangesButton(failure: $failure) {
                            Label("Undo", systemImage: "arrow.uturn.backward")
                        }
                        .foregroundStyle(.red)
                    }
                }
                if let failure {
                    Text(failure)
                        .foregroundStyle(Theme.softRed)
                }
            }
            .listRowBackground(Theme.surface)
        }
    }
}
