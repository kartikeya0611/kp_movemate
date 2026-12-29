import SwiftData
import SwiftUI
import WorkoutCore

/// Edits the list of plan days: add, delete, reorder, or tap one to edit it.
/// Tapping a row pushes a `PlanDay`; the navigation stack it sits in decides what that opens.
struct PlanDaysEditorView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    /// Unsorted, and may still hold a day deleted a moment ago; the list shows `days`.
    @Query private var storedDays: [PlanDay]

    @State private var addingDay = false
    @State private var confirmingDelete = false
    /// The day the delete dialog asks about. Kept after the dialog closes, so its text doesn't change on the way out.
    @State private var deletion: Deletion?

    /// What the delete dialog shows, copied from the day, because the day may be gone while the dialog closes.
    private struct Deletion {
        let day: PlanDay
        let name: String
        let exerciseCount: Int
        let workoutCount: Int

        /// "Its 10 exercises leave the plan. Your 6 logged workouts stay in History."
        var message: String {
            let exercises = switch exerciseCount {
            case 0: "It has no exercises."
            case 1: "Its 1 exercise leaves the plan."
            default: "Its \(exerciseCount) exercises leave the plan."
            }
            return switch workoutCount {
            case 0: exercises
            case 1: "\(exercises) Your 1 logged workout stays in History."
            default: "\(exercises) Your \(workoutCount) logged workouts stay in History."
            }
        }
    }

    var body: some View {
        List {
            Section {
                ForEach(days) { day in
                    row(day)
                }
                .onMove(perform: move)
                Button("Add Day", systemImage: "plus") {
                    addingDay = true
                }
            }
            .listRowBackground(Theme.surface)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Edit Plan")
        .navigationBarTitleDisplayMode(.inline)
        .addDayAlert(isPresented: $addingDay)
        .confirmationDialog(
            "Delete \(deletion?.name ?? "")?", isPresented: $confirmingDelete, titleVisibility: .visible,
            presenting: deletion
        ) { deletion in
            Button("Delete", role: .destructive) {
                delete(deletion.day)
            }
            Button("Cancel", role: .cancel) {}
        } message: { deletion in
            Text(deletion.message)
        }
    }

    private func row(_ day: PlanDay) -> some View {
        NavigationLink(value: day) {
            VStack(alignment: .leading, spacing: 3) {
                // SwiftUI can re-run a row on its own, without `days`' check, after Delete has removed the day.
                if day.isAlive {
                    Text("Day \(day.sortOrder) · \(day.name)")
                        .font(.headline)
                    Text("^[\(day.livingExercises.count) exercise](inflect: true)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .swipeActions {
            // Red by tint, not by the destructive role: that role slides the row away before the dialog is answered.
            Button("Delete", systemImage: "trash") {
                askToDelete(day)
            }
            .tint(.red)
        }
    }

    /// The days in plan order. Deleted ones are dropped before sorting, because sorting reads them.
    private var days: [PlanDay] {
        PlanImporter.inPlanOrder(storedDays.filter(\.isAlive))
    }

    // MARK: - Actions

    private func move(from source: IndexSet, to destination: Int) {
        var reordered = days
        reordered.move(fromOffsets: source, toOffset: destination)
        do {
            try PlanEditor.setDayOrder(reordered, in: modelContext)
        } catch {
            appState.report(error, while: "reorder the days")
        }
    }

    private func askToDelete(_ day: PlanDay) {
        guard day.isAlive else { return }
        do {
            deletion = Deletion(
                day: day,
                name: day.name,
                exerciseCount: day.livingExercises.count,
                workoutCount: try PlanEditor.linkedWorkoutCount(day, in: modelContext)
            )
            confirmingDelete = true
        } catch {
            appState.report(error, while: "count the day's workouts")
        }
    }

    private func delete(_ day: PlanDay) {
        guard day.isAlive else { return }
        do {
            try PlanEditor.deleteDay(day, in: modelContext)
            // The Plan tab must not keep a screen open for a day that is gone. `===` reads nothing from the day.
            appState.planPath.removeAll { route in
                guard case .day(let shown) = route else { return false }
                return shown === day
            }
        } catch {
            appState.report(error, while: "delete the day")
        }
    }
}

#Preview {
    NavigationStack {
        PlanDaysEditorView()
            .navigationDestination(for: PlanDay.self) { day in
                DayEditorView(day: day)
            }
    }
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
}
