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

    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .largeTitle) private var digitSize = 46.0
    /// Whether the system sends the Crown's turns to this screen.
    @FocusState private var hasCrown: Bool
    /// False just after the screen appears, so a turn meant for a number on the set screen doesn't change the rest.
    @State private var acceptsTurns = false
    /// How many clicks the Crown has been turned in total. Only the change matters, as on the set screen.
    @State private var crownClicks = 0

    /// Seconds of rest per Crown click.
    private static let crownStep = 5

    var body: some View {
        TimelineView(RestSchedule(endsAt: rest.endsAt)) { context in
            // Always `context.date` and not the time now: with the wrist down the system draws ahead.
            screen(at: context.date, showsSeconds: context.cadence < .minutes)
        }
        .focusable()
        .focused($hasCrown)
        .focusEffectDisabled() // the whole screen has the Crown, so an outline would say nothing
        .digitalCrownRotation(
            detent: $crownClicks, from: -100_000, through: 100_000, by: 1, sensitivity: .medium
        )
        // The system's bar would show a place between those two made-up limits, on top of the edge line.
        .digitalCrownAccessory(.hidden)
        .onChange(of: crownClicks) { oldClicks, newClicks in
            guard acceptsTurns else { return }
            change(by: (newClicks - oldClicks) * Self.crownStep)
        }
        .task { await takeCrown() }
    }

    private func screen(at date: Date, showsSeconds: Bool) -> some View {
        let remaining = rest.remaining(at: date)
        // Scrolls only when the text is too large for the screen.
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
            Spacer(minLength: 4)
            buttons
            Spacer(minLength: 6)
            if let next {
                NextSetCard(next: next, currentSlotID: currentSlotID(next: next))
            }
        }
        // Clear of the edge line and its glow.
        .padding([.horizontal, .bottom], 10)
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
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(WatchTheme.button, in: .capsule)
        }
        .buttonStyle(.plain)
    }

    /// The exercise that was just done, if `next` continues it. Otherwise nil, and the card names the next one.
    private func currentSlotID(next: QueuedSet) -> UUID? {
        next.slot.rows.contains { $0.id == rest.setID } ? next.slot.id : nil
    }

    /// Shown at once. `WatchRootView` sends it 1 s after the last change.
    private func change(by seconds: Int) {
        store.changeRest(by: seconds, now: .now)
    }

    /// Waits for a turn begun on the set screen to end, then takes the Crown without a tap.
    private func takeCrown() async {
        do {
            try await Task.sleep(for: .seconds(0.5))
        } catch {
            return // the screen has gone
        }
        acceptsTurns = true
        hasCrown = true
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
