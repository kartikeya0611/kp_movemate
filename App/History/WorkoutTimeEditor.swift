import SwiftData
import SwiftUI
import WorkoutCore

/// Edit mode only: the workout's start date and time, and its duration in 5-minute steps.
/// Each change saves straight away: moving the start shifts the sets' times with it and keeps the
/// duration; changing the duration moves the finish (`WorkoutSession.setStart` / `setDuration`).
struct WorkoutTimeEditor: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let workout: Workout
    @State private var startedAt: Date
    @State private var minutes: Int

    init(workout: Workout) {
        self.workout = workout
        _startedAt = State(initialValue: workout.startedAt)
        _minutes = State(initialValue: HistoryFormat.minutes(workout))
    }

    var body: some View {
        VStack(spacing: 4) {
            DatePicker("Started", selection: $startedAt, in: ...Date.now)
            Stepper(value: $minutes, in: 0...1440, step: 5) {
                LabeledContent("Duration", value: HistoryFormat.duration(minutes: minutes))
            }
        }
        .padding(12)
        .background(Theme.surface.opacity(0.45), in: .rect(cornerRadius: 16))
        .onChange(of: startedAt) { _, newStart in
            do {
                try WorkoutSession.setStart(workout, to: newStart, in: modelContext)
            } catch {
                appState.report(error, while: "save the workout's start time")
            }
        }
        .onChange(of: minutes) { _, newMinutes in
            do {
                try WorkoutSession.setDuration(workout, minutes: newMinutes, in: modelContext)
            } catch {
                appState.report(error, while: "save the workout's duration")
            }
        }
    }
}
