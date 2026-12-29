import SwiftUI
import WorkoutCore

/// One exercise in a day, on a card: what it trains as a drawing and in words, name, "per side" tag, sets line and
/// notes. Tap it to see how to do the exercise. With very large text the drawing goes above the words.
struct ExerciseRow: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let item: PlanExercise

    var body: some View {
        // Replaced by a plan import a moment ago: SwiftUI may render this row once more; read nothing from it.
        if item.isAlive {
            if let exercise = item.exercise {
                Button {
                    appState.demo = ExerciseGuides.demo(for: exercise)
                } label: {
                    content
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows how to do it")
            } else {
                content
            }
        }
    }

    private var content: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        ExerciseTargetPicture(exercise: item.exercise)
                        Spacer()
                        playIcon
                    }
                    texts
                }
            } else {
                HStack(spacing: 12) {
                    ExerciseTargetPicture(exercise: item.exercise)
                    texts
                    playIcon
                }
            }
        }
        .multilineTextAlignment(.leading)
        .padding(12)
        .background(Theme.surface, in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 3) {
            // The tag goes under a name that leaves no room beside it.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    name.lineLimit(1)
                    perSideTag
                }
                VStack(alignment: .leading, spacing: 3) {
                    name
                    perSideTag
                }
            }
            if let words = targetWords {
                Text(words)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.warm)
            }
            Text(PlanSummary.setsLine(for: item))
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            if item.exercise?.kind != .cardio, let notes = PlanSummary.displayNotes(item.notes) {
                Text(notes)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var name: some View {
        Text(item.exercise?.name ?? "Unknown exercise")
            .font(.headline)
            .foregroundStyle(Theme.bright)
    }

    @ViewBuilder private var perSideTag: some View {
        if item.exercise?.isUnilateral == true {
            PerSideTag()
        }
    }

    /// Nil when no muscle is known to be its target, so the row never names one by guess.
    private var targetWords: String? {
        guard let exercise = item.exercise, exercise.isAlive else { return nil }
        let target = BodyLibrary.targets.target(for: exercise)
        return target.parts.isEmpty ? nil : target.words
    }

    /// Only when a tap opens something: an exercise deleted from the library has no demo.
    @ViewBuilder private var playIcon: some View {
        if item.exercise != nil {
            Image(systemName: "play")
                .font(.headline)
                .foregroundStyle(Theme.bright)
                .accessibilityHidden(true)
        }
    }
}
