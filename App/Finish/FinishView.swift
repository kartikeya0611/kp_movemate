import SwiftUI
import WorkoutCore

/// Shown over the tabs after Finish: the trained muscles fill up, then the workout in short and its new records.
/// The workout is saved by the time there is a `summary`; until then only the background shows.
///
/// A tap anywhere shows the end. It shows at once with Reduce Motion or VoiceOver, and after the app was left.
struct FinishView: View {
    /// In the order they come. `ended` stands still.
    private enum Stage: Comparable {
        case waiting, filling(since: Date), filled, summary, ended
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverIsOn
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase

    let summary: FinishSummary?
    let done: () -> Void
    let seeWorkout: () -> Void

    @State private var stage = Stage.waiting
    /// The muscle whose turn it is.
    @State private var named: Muscle?
    /// How far the new records have counted, from 0 to 1.
    @State private var counted = 0.0
    /// By a tap, or by leaving the app.
    @State private var isSkipped = false

    var body: some View {
        ZStack {
            Theme.background
                .ignoresSafeArea()
            if let summary {
                page(summary)
                if shownStage(of: summary) < .summary { skipButton }
            }
        }
        .contentShape(.rect)
        .onTapGesture {
            // Until there is something to see, a tap is still meant for the workout screen.
            if summary != nil { skip() }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: named) { _, _ in !isStill }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .background { skip() }
        }
        // Starts again when `isStill` changes, which ends the waiting inside.
        .task(id: Run(workout: summary?.id, isStill: isStill), play)
    }

    // MARK: - Pieces

    private func page(_ summary: FinishSummary) -> some View {
        let stage = shownStage(of: summary)
        let showsSummary = stage >= .summary
        return ScrollView {
            VStack(spacing: 14) {
                if summary.muscles.isEmpty {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 88))
                        .foregroundStyle(Theme.onAccent, Theme.accent)
                        .padding(.top, 96)
                        .padding(.bottom, 10)
                        .accessibilityHidden(true)
                } else {
                    FinishBody(summary: summary, filling: filling(at: stage))
                        .frame(height: dynamicTypeSize.isAccessibilitySize ? 240 : 340)
                }
                // The names stand where the title comes, so nothing moves.
                ZStack(alignment: .top) {
                    if !showsSummary, let named {
                        Text(named.name)
                            .font(.title.bold())
                            .foregroundStyle(Theme.warm)
                            .multilineTextAlignment(.center)
                            // Gone at once: it would show through the title fading in.
                            .transition(.identity)
                    }
                    VStack(spacing: 14) {
                        headline(summary)
                        if !summary.records.isEmpty {
                            NewBestsCard(records: summary.records, progress: stage == .ended ? nil : counted)
                        }
                    }
                    .opacity(showsSummary ? 1 : 0)
                    .offset(y: showsSummary ? 0 : 14)
                    .accessibilityHidden(!showsSummary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                AccentButton(title: "Done", action: done)
                AccentTextButton(title: "See workout", action: seeWorkout)
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .opacity(showsSummary ? 1 : 0)
            .disabled(!showsSummary)
            .accessibilityHidden(!showsSummary)
            .background(Theme.background)
        }
    }

    private func headline(_ summary: FinishSummary) -> some View {
        VStack(spacing: 4) {
            Text("\(summary.title) done")
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
            Text(details(of: summary))
                .font(.headline.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
            if !summary.muscles.isEmpty {
                Text(muscleNames(of: summary))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.warm)
            }
        }
        .multilineTextAlignment(.center)
    }

    /// For assistive technologies: the tap anywhere works without it.
    private var skipButton: some View {
        Button(action: skip) {
            Color.clear
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Skip")
    }

    /// "58 min · 21 sets", as in the calendar.
    private func details(of summary: FinishSummary) -> String {
        let duration = HistoryFormat.duration(minutes: summary.minutes)
        if summary.isCardioOnly { return duration }
        return duration + " · " + (summary.setCount == 1 ? "1 set" : "\(summary.setCount) sets")
    }

    /// "Chest, front shoulder, triceps", in the order they filled.
    private func muscleNames(of summary: FinishSummary) -> String {
        let names = summary.muscles.map(\.name)
        return (names.prefix(1) + names.dropFirst().map { $0.lowercased() }).joined(separator: ", ")
    }

    // MARK: - The order

    private struct Run: Equatable {
        let workout: UUID?
        let isStill: Bool
    }

    /// Whether to show the end without moving.
    private var isStill: Bool { isSkipped || reduceMotion || voiceOverIsOn }

    /// What is on screen, already in the first frame: `stage` follows a moment later.
    private func shownStage(of summary: FinishSummary) -> Stage {
        if isStill { return .ended }
        return summary.muscles.isEmpty ? max(stage, .summary) : stage
    }

    private func filling(at stage: Stage) -> FinishBody.Filling {
        switch stage {
        case .waiting: .empty
        case .filling(let start): .since(start)
        case .filled, .summary, .ended: .full
        }
    }

    private func skip() {
        isSkipped = true
    }

    /// At half the speed of the demo in docs/superpowers/specs/slice-13-mockups. The workout is already saved: nothing
    /// waits for this.
    private func play() async {
        guard let summary else { return }
        // Then it never plays again, even if Reduce Motion or VoiceOver is switched off meanwhile.
        if isStill { stage = .ended }
        guard stage == .waiting else { return }
        do {
            if !summary.muscles.isEmpty { try await fill(summary.muscles) }
            withAnimation(.easeOut(duration: 0.35)) { stage = .summary }
            if !summary.records.isEmpty {
                try await Task.sleep(for: .seconds(0.5))
                withAnimation(.easeOut(duration: 1)) { counted = 1 }
                try await Task.sleep(for: .seconds(1))
            }
            stage = .ended
        } catch {
            // Skipped, or the screen is gone.
        }
    }

    private func fill(_ muscles: [Muscle]) async throws {
        // The workout screen has only just slid away.
        try await Task.sleep(for: .seconds(0.4))
        let schedule = FillSchedule(count: muscles.count)
        let start = Date.now
        stage = .filling(since: start)
        for (index, muscle) in muscles.enumerated() {
            try await Task.sleep(for: .seconds(schedule.start(index) - Date.now.timeIntervalSince(start)))
            named = muscle
        }
        try await Task.sleep(for: .seconds(schedule.end - Date.now.timeIntervalSince(start)))
        stage = .filled
        try await Task.sleep(for: .seconds(0.3))
    }
}

#Preview {
    FinishView(
        summary: FinishSummary(
            workout: PreviewPlan.finishedWorkout(),
            records: [
                .init(id: UUID(), name: "Lat Pulldown", result: "62.5 kg × 10", gain: "+2.5 kg"),
                .init(id: UUID(), name: "Machine Reverse Fly", result: "35 kg × 14", gain: "+2 reps"),
            ],
            targets: BodyLibrary.targets),
        done: {}, seeWorkout: {})
        .modelContainer(PreviewPlan.container)
}
