import SwiftUI
import WorkoutCore

/// The cards of one exercise's screen. Done once, there is only the first.
struct ExerciseProgressDetails: View {
    let progress: ExerciseProgress
    let now: Date

    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                if let best = progress.best {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(progress.sessions.count == 1 ? "First time" : "Your best")
                            .font(.footnote)
                            .foregroundStyle(Theme.secondaryText)
                        Text(progress.resultText(best))
                            .font(.title.bold())
                        Text(dateText(best, measure: progress.measure))
                            .font(.footnote)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    // Its only workout was deleted while this screen was open.
                    Text("Not done yet")
                        .foregroundStyle(Theme.secondaryText)
                }
                if progress.chartSessions.count > 1 {
                    ExerciseProgressChart(progress: progress, now: now)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: .rect(cornerRadius: 16))

            if progress.sessions.count > 1 {
                LazyVStack(spacing: 0) {
                    ForEach(progress.sessions.reversed()) { session in
                        VStack(spacing: 0) {
                            if session.id != progress.sessions.last?.id { Divider() }
                            ProgressLine {
                                HStack(spacing: 8) {
                                    Text(ProgressFormat.day(session.date, now: now))
                                    if session.isRecord { ProgressTag(text: "Record") }
                                }
                            } detail: {
                                Text(progress.resultText(session))
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .background(Theme.surface, in: .rect(cornerRadius: 16))
            }
        }
        .padding()
    }

    /// "24 Dec", or for total reps "in one workout, 24 Dec".
    private func dateText(_ session: ExerciseProgress.Session, measure: ProgressMeasure) -> String {
        let day = ProgressFormat.day(session.date, now: now)
        return switch measure {
        case .weight: day
        case .totalReps: "in one workout, \(day)"
        }
    }
}

#Preview("With weight") {
    NavigationStack {
        ScrollView { ExerciseProgressDetails(progress: PreviewProgress.withWeight, now: .now) }
            .navigationTitle(PreviewProgress.withWeight.name)
    }
}

#Preview("Without weight") {
    NavigationStack {
        ScrollView { ExerciseProgressDetails(progress: PreviewProgress.withoutWeight, now: .now) }
            .navigationTitle(PreviewProgress.withoutWeight.name)
    }
}

#Preview("Done once") {
    NavigationStack {
        ScrollView { ExerciseProgressDetails(progress: PreviewProgress.once, now: .now) }
            .navigationTitle(PreviewProgress.once.name)
    }
}
