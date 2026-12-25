import Foundation
import OSLog
import SwiftData
import SwiftUI
import WorkoutCore

/// One exercise: your best, a chart, and every time it was done.
struct ExerciseProgressView: View {
    private enum Phase {
        case reading, failed, removed
        case loaded(ExerciseProgress)
    }

    @Environment(\.modelContext) private var modelContext
    @State private var phase = Phase.reading
    /// When the values were last read; decides which dates show their year.
    @State private var now = Date.now

    let exerciseID: UUID

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
            .refreshingProgress(read)
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .reading:
            Color.clear
        case .failed:
            ProgressFailedView()
        case .removed:
            ContentUnavailableView("Exercise Removed", systemImage: "trash")
        case .loaded(let progress):
            ScrollView {
                ExerciseProgressDetails(progress: progress, now: now)
            }
            .navigationTitle(progress.name)
        }
    }

    /// An earlier result stays on screen if reading fails.
    private func read() {
        now = .now
        do {
            phase = try ProgressReader.exercise(id: exerciseID, in: modelContext).map(Phase.loaded) ?? .removed
        } catch {
            Logger.workout.error("Couldn't load the exercise's progress: \(String(describing: error), privacy: .public)")
            if case .reading = phase { phase = .failed }
        }
    }
}
