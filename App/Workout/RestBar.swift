import SwiftUI
import WorkoutCore

/// The bar at the bottom of the live workout: "1:24" and what's next, with −15s, Skip and +15s, filling up as
/// the rest passes. The time pulses in the last 5 seconds. At zero it plays a success haptic, turns orange for a
/// moment, then hides itself.
struct RestBar: View {
    @Environment(AppState.self) private var appState
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
        let remaining = timer.remaining(at: date)
        let time = Self.clock(remaining)
        // Larger for every other tick, so once a second, on the tick that already runs.
        let pulses = !reduceMotion && !finished && remaining <= 5 && Int(remaining * 2) % 2 == 1
        return CountdownBar(
            share: timer.fractionDone(at: date), isFinished: finished, startedAt: timer.startedAt, glides: true
        ) {
            Text(time)
                .modifier(CountdownTimeStyle())
                .animation(.easeInOut(duration: 0.5)) {
                    $0.scaleEffect(pulses ? 1.06 : 1, anchor: .leading)
                }
                .accessibilityLabel("Rest \(time)")
                .accessibilityIdentifier("rest-time")
            Text(timer.nextLabel.isEmpty ? "Rest" : "Rest, then \(timer.nextLabel)")
                .modifier(CountdownWordsStyle(isFinished: finished))
                .accessibilityLabel(timer.nextLabel)
                .accessibilityHidden(timer.nextLabel.isEmpty)
        } buttons: {
            // The same order as on the Watch.
            CountdownButton(title: "−15s", isFinished: finished) { appState.rest.adjust(by: -15) }
                .accessibilityIdentifier("rest-minus")
            CountdownButton(title: "Skip", isMain: true, isFinished: finished) { appState.rest.skip() }
                .accessibilityIdentifier("rest-skip")
            CountdownButton(title: "+15s", isFinished: finished) { appState.rest.adjust(by: 15) }
                .accessibilityIdentifier("rest-plus")
        }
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
