import SwiftData
import SwiftUI
import WorkoutCore

/// Edit mode only: the workout's start date and time, and its duration in 5-minute steps.
/// Each change saves straight away and keeps `finishedAt = startedAt + duration`.
struct WorkoutTimeEditor: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Bindable var workout: Workout
    @State private var minutes: Int

    init(workout: Workout) {
        self.workout = workout
        _minutes = State(initialValue: HistoryFormat.minutes(workout))
    }

    var body: some View {
        VStack(spacing: 4) {
            DatePicker("Started", selection: $workout.startedAt)
            Stepper(value: $minutes, in: 0...1440, step: 5) {
                LabeledContent("Duration", value: HistoryFormat.duration(minutes: minutes))
            }
        }
        .padding(12)
        .background(Theme.surface.opacity(0.45), in: .rect(cornerRadius: 16))
        .onChange(of: workout.startedAt) { applyTimes() }
        .onChange(of: minutes) { applyTimes() }
    }

    private func applyTimes() {
        workout.finishedAt = workout.startedAt.addingTimeInterval(TimeInterval(minutes * 60))
        workout.durationMinutes = minutes
        do {
            try modelContext.save()
        } catch {
            appState.report(error, while: "save the workout's time")
        }
    }
}
