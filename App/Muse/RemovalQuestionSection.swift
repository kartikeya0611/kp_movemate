import SwiftUI
import WorkoutCore

/// "Muse suggests removing Upper", with Remove and Keep unless a workout is unfinished.
struct RemovalQuestionSection: View {
    let question: RemovalQuestion
    let canAnswer: Bool
    /// Why the last answer didn't work.
    let failure: String?
    let answer: (_ remove: Bool) -> Void

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 2) {
                Text(MuseNotice.removal(days: question.days).text)
                Text("Your logged workouts keep their sets either way.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
            }
            .accessibilityElement(children: .combine)
            if canAnswer {
                Button("Remove", role: .destructive) { answer(true) }
                    .foregroundStyle(.red)
                Button("Keep") { answer(false) }
                if let failure {
                    Text(failure)
                        .foregroundStyle(Theme.softRed)
                }
            }
        } header: {
            Text(MuseText.received(question.receivedAt, now: .now))
                .textCase(nil)
                .foregroundStyle(Theme.secondaryText)
        }
        .cardRows()
    }
}
