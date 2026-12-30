import SwiftData
import SwiftUI
import WorkoutCore

/// The bar at the bottom of the live workout while a walk counts down: "12:31", the exercise and speed, and Stop,
/// filling up as the walk passes. At zero it plays a success haptic, shows "Walk done" on orange for a moment,
/// then hides itself.
struct CardioBar: View {
    @Environment(AppState.self) private var appState
    @Environment(\.scenePhase) private var scenePhase

    let workout: Workout

    /// How long the finished bar stays on screen before it hides.
    private static let flashDuration = Duration.seconds(1)

    var body: some View {
        Group {
            if let countdown = appState.cardio.countdown {
                TimelineView(.periodic(from: countdown.startedAt, by: 0.5)) { context in
                    bar(for: countdown, at: context.date)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: appState.cardio.countdown != nil)
        .onAppear(perform: dropStaleCountdown)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { dropStaleCountdown() }
        }
    }

    private func bar(for countdown: CardioCountdown, at date: Date) -> some View {
        let finished = countdown.isFinished(at: date)
        let remaining = countdown.remaining(at: date)
        return CountdownBar(
            share: countdown.fractionDone(at: date), isFinished: finished, startedAt: countdown.startedAt, glides: false
        ) {
            Text(finished ? countdown.doneTitle : Self.clock(remaining))
                .modifier(CountdownTimeStyle())
                .accessibilityLabel(finished ? countdown.doneTitle : Self.spoken(remaining, of: countdown))
                .accessibilityIdentifier("cardio-time")
            Text(details(of: countdown))
                .modifier(CountdownWordsStyle(isFinished: finished))
        } buttons: {
            CountdownButton(
                title: "Stop", isMain: true, isFinished: finished, minWidth: 92, action: appState.askToStopCardio
            )
            .disabled(finished)
            .accessibilityLabel("Stop the \(countdown.word.lowercased())")
            .accessibilityIdentifier("cardio-stop")
        }
        .sensoryFeedback(.success, trigger: finished) { _, nowFinished in nowFinished }
        // Hide after the flash, but only if this same countdown is still showing.
        .task(id: finished ? countdown : nil) {
            guard finished else { return }
            do {
                try await Task.sleep(for: Self.flashDuration)
            } catch {
                return // a newer countdown replaced this one
            }
            if appState.cardio.countdown == countdown {
                appState.cardio.clearEnded(at: .now)
            }
        }
    }

    /// "Treadmill Incline Walk · 5.5 km/h". The speed is the row's, which can change during the walk.
    private func details(of countdown: CardioCountdown) -> String {
        let row = workout.sets.first { $0.isAlive && $0.id == countdown.setID }
        guard let speed = row?.speedKmh else { return countdown.exerciseName }
        return "\(countdown.exerciseName) · \(WorkoutSummary.formatWeight(speed)) km/h"
    }

    /// One that ran out a while ago (the app was away or the screen was closed) is cleared quietly, with no flash.
    private func dropStaleCountdown() {
        let shortlyAfter = Date.now.addingTimeInterval(-2)
        if appState.cardio.countdown?.isFinished(at: shortlyAfter) == true {
            appState.cardio.clearEnded(at: .now)
        }
    }

    /// "12:31", or "1:02:05" from an hour on, rounding up so a 15 minute walk starts at 15:00.
    private static func clock(_ remaining: TimeInterval) -> String {
        let seconds = Int(remaining.rounded(.up))
        let pattern: Duration.TimeFormatStyle.Pattern = seconds >= 3600 ? .hourMinuteSecond : .minuteSecond
        return Duration.seconds(seconds).formatted(.time(pattern: pattern))
    }

    /// The time for VoiceOver: "Walk, 12 minutes, 31 seconds left".
    private static func spoken(_ remaining: TimeInterval, of countdown: CardioCountdown) -> String {
        let time = Duration.seconds(Int(remaining.rounded(.up)))
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
        return String(localized: "\(countdown.word), \(time) left")
    }
}

#Preview {
    let appState = AppState()
    let workout = PreviewPlan.startedWorkout()
    return CardioBar(workout: workout)
        .onAppear {
            if let walk = workout.sets.first(where: { $0.exercise?.kind == .cardio }) {
                walk.durationMinutes = 15
                walk.speedKmh = 5.5
                appState.cardio.start(walk, at: .now)
            }
        }
        .modelContainer(PreviewPlan.container)
        .environment(appState)
}
