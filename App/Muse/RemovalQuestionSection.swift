import SwiftUI
import WorkoutCore

/// "Muse suggests removing Upper", with Remove and Keep unless a workout is unfinished.
struct RemovalQuestionSection: View {
    let question: RemovalQuestion
    let canAnswer: Bool
    let answer: (_ remove: Bool) -> Void

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 2) {
                Text(MuseNotice.removal(days: question.days).text)
                Text("Your logged workouts keep their sets either way.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            if canAnswer {
                Button("Remove", role: .destructive) { answer(true) }
                    .foregroundStyle(.red)
                Button("Keep") { answer(false) }
            }
        } header: {
            Text(MuseText.received(question.receivedAt, now: .now))
                .textCase(nil)
        }
        .listRowBackground(Theme.surface)
    }
}
