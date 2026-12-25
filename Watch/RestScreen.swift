import SwiftUI
import WorkoutCore

/// The running rest: the time left, the buttons that change it and the set after it.
///
/// `WatchRootView` switches back to the set screen when the rest ends; this screen only draws the time.
/// Give it the rest's set id with `.id(_:)`, so each new rest starts afresh.
struct RestScreen: View {
    let store: WatchStore
    let rest: RestTimer
    /// The set to do after this rest.
    let next: QueuedSet?

    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .largeTitle) private var digitSize = 43.0
    /// Whether the system sends the Crown's turns to this screen.
    @FocusState private var hasCrown: Bool
    /// False until the Crown has been still for a moment, so a turn begun on the set screen doesn't change the rest.
    /// Then true for as long as this rest runs.
    @State private var acceptsTurns = false
    /// Turns ignored while `acceptsTurns` was false. Each one starts the wait for a still Crown again.
    @State private var ignoredTurns = 0

    /// Seconds of rest per Crown click.
    private static let crownStep = 5

    var body: some View {
        TimelineView(RestSchedule(endsAt: rest.endsAt)) { context in
            // Always `context.date` and not the time now: with the wrist down the system draws ahead.
            screen(at: context.date, showsSeconds: context.cadence < .minutes)
        }
        .onCrownClicks(hasCrown: $hasCrown, perform: crownTurned)
        // Asks for the Crown at once, without a tap, and again each time the wrist is raised.
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active { hasCrown = true }
        }
        .task(id: hasCrown) { await askForCrownAgain() }
        // Without the Crown a turn can't be seen, so the wait only counts while this screen has it.
        .task(id: hasCrown ? ignoredTurns : nil) { await acceptTurnsOnceStill() }
    }

    private func screen(at date: Date, showsSeconds: Bool) -> some View {
        let remaining = rest.remaining(at: date)
        // Scrolls only when the text is too large for the screen. At the default text sizes it must fit:
        // a scroll view takes the Crown for itself, and the Crown then can't change the rest.
        return ViewThatFits(in: .vertical) {
            content(remaining: remaining, showsSeconds: showsSeconds)
            ScrollView { content(remaining: remaining, showsSeconds: showsSeconds) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The content keeps its own distance from the bottom edge, which is smaller than the system's.
        .ignoresSafeArea(edges: .bottom)
        .overlay {
            RestEdgeLine(fractionLeft: rest.fractionLeft(at: date), isEnding: RestDisplay.isEnding(remaining))
                .ignoresSafeArea()
        }
    }

    private func content(remaining: TimeInterval, showsSeconds: Bool) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            digits(remaining: remaining, showsSeconds: showsSeconds)
            Spacer(minLength: 3)
            buttons
            Spacer(minLength: 4)
            if let next {
                NextSetCard(next: next, currentSlotID: next.slotID(ifContinuingFrom: rest.setID))
            }
        }
        // Keeps the card's corners clear of the edge line and its glow.
        .padding([.horizontal, .bottom], 14)
    }

    private func digits(remaining: TimeInterval, showsSeconds: Bool) -> some View {
        Text(RestDisplay.clock(remaining, showsSeconds: showsSeconds))
            .font(.system(size: digitSize, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .fixedSize(horizontal: false, vertical: true)
            // Digits don't reach below the line, so the empty space there is given to the rest of the screen.
            .frame(height: digitSize * 0.85)
            .accessibilityLabel(RestDisplay.spoken(remaining, showsSeconds: showsSeconds))
            .accessibilityAddTraits(.updatesFrequently)
    }

    private var buttons: some View {
        HStack(spacing: 5) {
            button("−15") { change(by: -15) }
                .accessibilityLabel("15 seconds less")
            button("Skip") { store.skipRest(now: .now) }
            button("+15") { change(by: 15) }
                .accessibilityLabel("15 seconds more")
        }
    }

    private func button(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.footnote)
                .fontWeight(.semibold)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 3)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(WatchTheme.button, in: .capsule)
        }
        .buttonStyle(.plain)
    }

    /// Shown at once. `WatchRootView` sends it 1 s after the last change.
    private func change(by seconds: Int) {
        store.changeRest(by: seconds, now: .now)
    }

    private func crownTurned(clicks: Int) {
        if acceptsTurns {
            change(by: clicks * Self.crownStep)
        } else {
            ignoredTurns += 1
        }
    }

    /// Runs again from the start after every ignored turn, so it only gets to the end once the Crown is still.
    private func acceptTurnsOnceStill() async {
        guard hasCrown, !acceptsTurns else { return }
        do {
            try await Task.sleep(for: .seconds(0.5))
        } catch {
            return // turned again, or the screen has gone
        }
        acceptsTurns = true
    }

    /// For when the system gives the Crown to something else, or didn't give it the first time.
    private func askForCrownAgain() async {
        guard !hasCrown else { return }
        do {
            // Not at once: if the system refuses, this must not ask in a tight loop.
            try await Task.sleep(for: .seconds(0.5))
        } catch {
            return // this screen has the Crown again, or has gone
        }
        if scenePhase == .active { hasCrown = true }
    }
}

// Choose the 40 mm or 44 mm Apple Watch SE 3 in the canvas's device picker; each shows its own default text size.

#Preview("Mid-rest") {
    WatchRootView(store: SampleWorkout.makeStore(.rest))
}

#Preview("Last 10 seconds") {
    WatchRootView(store: SampleWorkout.makeStore(.restEnding))
}

#Preview("Next set from another exercise") {
    WatchRootView(store: SampleWorkout.makeStore(.restNextExercise))
}

#Preview("No next set") {
    WatchRootView(store: SampleWorkout.makeStore(.restNoNext))
}

#Preview("Offline") {
    WatchRootView(store: SampleWorkout.makeStore(.restOffline))
}

#Preview("Dimmed") {
    WatchRootView(store: SampleWorkout.makeStore(.rest))
        .environment(\.isLuminanceReduced, true)
}
