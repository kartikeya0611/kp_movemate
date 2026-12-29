import SwiftUI
import WorkoutCore

/// The bar at the bottom of the live workout: "Rest 1:24" and what's next, with −15s, Skip and +15s below.
/// At zero it plays a success haptic, flashes orange for a moment, then hides itself.
struct RestBar: View {
    @Environment(AppState.self) private var appState
    @Environment(\.scenePhase) private var scenePhase

    /// How long the finished bar stays on screen before it hides.
    private static let flashDuration = Duration.seconds(1)

    var body: some View {
        Group {
            if let timer = appState.rest.timer {
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    bar(for: timer, at: context.date)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: appState.rest.timer != nil)
        .onAppear(perform: dropStaleTimer)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { dropStaleTimer() }
        }
    }

    private func bar(for timer: RestTimer, at date: Date) -> some View {
        let finished = timer.isFinished(at: date)
        return VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("Rest \(Self.clock(timer.remaining(at: date)))")
                    .font(.title2.bold().monospacedDigit())
                    .accessibilityIdentifier("rest-time")
                Spacer(minLength: 0)
                if !timer.nextLabel.isEmpty {
                    Text(timer.nextLabel)
                        .font(.caption)
                        .lineLimit(1)
                        .opacity(0.7)
                }
            }
            // The same order as on the Watch.
            HStack(spacing: 8) {
                button("−15s", finished: finished) { appState.rest.adjust(by: -15) }
                    .accessibilityIdentifier("rest-minus")
                button("Skip", finished: finished) { appState.rest.skip() }
                    .accessibilityIdentifier("rest-skip")
                button("+15s", finished: finished) { appState.rest.adjust(by: 15) }
                    .accessibilityIdentifier("rest-plus")
            }
        }
        .padding(12)
        .foregroundStyle(finished ? Theme.onAccent : .white)
        .background(finished ? Theme.accent : Theme.surface, in: .rect(cornerRadius: 14))
        .animation(.easeOut(duration: 0.2), value: finished)
        .padding(.horizontal)
        .padding(.bottom, 6)
        .sensoryFeedback(.success, trigger: finished) { _, nowFinished in nowFinished }
        // Hide after the flash, but only if this same rest is still showing (a new tick may have restarted it).
        .task(id: finished ? timer : nil) {
            guard let finishedTimer = finished ? timer : nil else { return }
            do {
                try await Task.sleep(for: Self.flashDuration)
            } catch {
                return // a newer rest replaced this one
            }
            if appState.rest.timer == finishedTimer {
                appState.rest.clearEnded()
            }
        }
    }

    /// Large enough to hit mid-workout without aiming: a third of the bar wide and 48 points tall.
    private func button(_ title: LocalizedStringKey, finished: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background((finished ? Theme.onAccent : .white).opacity(0.12), in: .rect(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    /// A rest that ended a while ago (the app was away or the screen was closed) is dropped quietly, with no flash.
    private func dropStaleTimer() {
        guard let timer = appState.rest.timer else { return }
        if timer.isFinished(at: .now.addingTimeInterval(-2)) {
            appState.rest.clearEnded()
        }
    }

    /// "m:ss", rounding up so the bar reads 2:30 for the first half second of a 150 s rest.
    private static func clock(_ remaining: TimeInterval) -> String {
        let total = Int(remaining.rounded(.up))
        return "\(total / 60):\(String(format: "%02d", total % 60))"
    }
}
