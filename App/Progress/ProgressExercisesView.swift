import OSLog
import SwiftData
import SwiftUI
import WorkoutCore

/// "All exercises": a chip per plan day, and the best of each of that day's exercises.
struct ProgressExercisesView: View {
    @Environment(\.modelContext) private var modelContext
    /// Nil until read, and while there is no day to show.
    @State private var selectedDay: ProgressDay.ID?
    @State private var days: [ProgressDay] = []
    @State private var rows: [ProgressRow] = []
    @State private var hasRead = false
    @State private var hasFailed = false

    var body: some View {
        ScrollView {
            ProgressExerciseList(days: days, selectedDay: selectedDay, rows: rows, select: select)
        }
        .overlay {
            if !hasRead, hasFailed {
                ProgressFailedView()
            }
        }
        .background(Theme.background)
        .navigationTitle("All exercises")
        .refreshingProgress(read)
    }

    /// Keeps the chosen day while it exists. Everything is read before anything changes on screen.
    private func read() {
        load {
            let days = try ProgressReader.days(in: modelContext)
            var day = selectedDay
            if !days.contains(where: { $0.id == day }) {
                day = try ProgressReader.suggestedDay(in: modelContext)
            }
            let rows = try day.map { try ProgressReader.rows(for: $0, in: modelContext) } ?? []
            self.days = days
            self.rows = rows
            selectedDay = day
        }
    }

    private func select(_ day: ProgressDay.ID) {
        load {
            rows = try ProgressReader.rows(for: day, in: modelContext)
            selectedDay = day
        }
    }

    /// Earlier values stay on screen if reading fails.
    private func load(_ readValues: () throws -> Void) {
        do {
            try readValues()
            hasRead = true
            hasFailed = false
        } catch {
            Logger.workout.error("Couldn't load the exercises' progress: \(String(describing: error), privacy: .public)")
            hasFailed = true
        }
    }
}
