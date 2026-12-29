import SwiftData
import SwiftUI
import WorkoutCore

/// One exercise of the active workout: thumbnail, name, ⋯ menu, the set table and "+ Add Set".
struct ExerciseBlockView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let item: WorkoutExercise
    let mode: ActiveWorkoutView.Mode
    /// The row that carries the `tick-0` identifier (first row of the first exercise), if it is in this block.
    let firstSetID: UUID?
    let focus: FocusState<SetFieldFocus?>.Binding
    /// Opens the exercise picker to replace this exercise (after any confirmation).
    let replace: () -> Void
    /// Shows how to do the exercise.
    let showDemo: (Exercise) -> Void

    /// Last time's completed sets of this exercise, loaded once per exercise for the PREVIOUS column.
    @State private var previous: [WorkoutSet] = []
    @State private var confirmingRemove = false
    @State private var confirmingReplace = false
    @State private var editingNote = false
    @State private var noteDraft = ""

    private var kind: ExerciseKind { item.exercise?.kind ?? .strength }

    var body: some View {
        // Removed or replaced a moment ago: SwiftUI may render this block once more; read nothing from it.
        if item.isAlive {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            columnHeader
            // Rows deleted a moment ago (swipe-delete takes the L/R partner too) are skipped.
            ForEach(item.sortedSets.filter(\.isAlive)) { set in
                SetRowView(
                    set: set,
                    kind: kind,
                    previousText: previousText(for: set),
                    mode: mode,
                    isFirstRow: set.id == firstSetID,
                    focus: focus
                )
                if set.id == startRowID {
                    StartCardioButton(set: set, focus: focus)
                }
            }
            Button("Add Set", systemImage: "plus", action: addSet)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(Theme.surface, in: .rect(cornerRadius: 8))
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(Theme.surface.opacity(0.45), in: .rect(cornerRadius: 16))
        .task(id: item.exercise?.persistentModelID) { loadPrevious() }
        .confirmationDialog(
            "Remove \(item.exercise?.name ?? "this exercise") from today's workout?",
            isPresented: $confirmingRemove,
            titleVisibility: .visible
        ) {
            Button("Remove", role: .destructive, action: remove)
        } message: {
            Text("Its ticked sets will be deleted. The plan is not changed.")
        }
        .alert(noteText == nil ? "Add Note" : "Edit Note", isPresented: $editingNote) {
            TextField("Note for today", text: $noteDraft, axis: .vertical)
            Button("Save", action: saveNote)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only for this workout. The plan is not changed.")
        }
        .confirmationDialog(
            "Replace \(item.exercise?.name ?? "this exercise")?",
            isPresented: $confirmingReplace,
            titleVisibility: .visible
        ) {
            Button("Choose Another Exercise", role: .destructive, action: replace)
        } message: {
            Text("Its ticked sets will be deleted. The plan is not changed.")
        }
    }

    // MARK: - Pieces

    /// The row "Start" goes below: the first unticked one of a cardio exercise in the live workout,
    /// while nothing is counting down. None if that row's own countdown has ended: it waits for its tick.
    private var startRowID: UUID? {
        guard mode == .live, kind == .cardio, appState.cardio.countdown == nil,
              let row = item.sortedSets.first(where: { $0.isAlive && !$0.isCompleted }),
              !appState.cardio.hasEnded(row)
        else { return nil }
        return row.id
    }

    private var header: some View {
        HStack(spacing: 10) {
            picture
            VStack(alignment: .leading, spacing: 1) {
                name
                    .font(.headline)
                // The plan's own note often says this already ("Per side; rest after both sides").
                if isPerSide && !(noteText?.localizedCaseInsensitiveContains("per side") ?? false) {
                    Text("per side · rest after both")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let noteText {
                    Text(noteText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            menu
        }
    }

    /// Tapping the picture or the name shows how to do the exercise. One deleted from the library isn't tappable.
    @ViewBuilder
    private var picture: some View {
        if let exercise = item.exercise {
            ExerciseDemoPicture(exercise: exercise, size: 32) { showDemo(exercise) }
                // VoiceOver needs only the name's button.
                .accessibilityHidden(true)
        } else {
            ExerciseImage(exercise: nil, size: 32)
        }
    }

    @ViewBuilder
    private var name: some View {
        if let exercise = item.exercise {
            Button {
                showDemo(exercise)
            } label: {
                Text(exercise.name)
                    .multilineTextAlignment(.leading)
                    // Makes the touch area at least 44 points high without moving anything.
                    .padding(.vertical, 12)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.vertical, -12)
            .accessibilityHint("Shows how to do it")
        } else {
            Text("Exercise")
        }
    }

    private var menu: some View {
        Menu {
            Button("Replace Exercise", systemImage: "arrow.triangle.2.circlepath") {
                if hasTickedRows { confirmingReplace = true } else { replace() }
            }
            Button(noteText == nil ? "Add Note" : "Edit Note", systemImage: "note.text") {
                noteDraft = item.notes
                editingNote = true
            }
            // Finished exercises sit at the top in the live workout, so moving it means nothing there.
            if !(mode == .live && WorkoutSummary.isComplete(item)) {
                Button("Move Up", systemImage: "arrow.up") { move(by: -1) }
                    .disabled(!canMove(by: -1))
                Button("Move Down", systemImage: "arrow.down") { move(by: 1) }
                    .disabled(!canMove(by: 1))
            }
            Divider()
            Button("Remove Exercise", systemImage: "trash", role: .destructive) {
                if hasTickedRows { confirmingRemove = true } else { remove() }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.headline)
                .frame(width: 44, height: 36)
                .contentShape(.rect)
        }
        .accessibilityLabel("Options for \(item.exercise?.name ?? "exercise")")
    }

    private var columnHeader: some View {
        HStack(spacing: SetColumns.spacing) {
            Text("Set").frame(width: SetColumns.set)
            Text("Previous").frame(maxWidth: .infinity)
            ForEach(SetField.fields(for: kind), id: \.self) { field in
                Text(Self.columnTitle(field)).frame(width: SetColumns.width(of: field))
            }
            Image(systemName: "checkmark").frame(width: SetColumns.tick)
        }
        .font(.caption2.weight(.semibold))
        .textCase(.uppercase)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
        .accessibilityHidden(true)
    }

    private static func columnTitle(_ field: SetField) -> LocalizedStringKey {
        switch field {
        case .weight: "kg"
        case .reps: "Reps"
        case .minutes: "Min"
        case .speed: "km/h"
        case .incline: "Incl %"
        }
    }

    /// Unilateral strength exercises log a left and a right row per set.
    private var isPerSide: Bool {
        item.exercise.map { $0.isUnilateral && $0.kind != .cardio } ?? false
    }

    /// The exercise's note for today (copied from the plan, or added in the workout), or nil when blank.
    private var noteText: String? {
        PlanSummary.displayNotes(item.notes)
    }

    /// In the live workout, finished exercises are at the top, so Move skips them: the exercise always
    /// visibly moves among the unfinished ones. Editing a finished workout shows everything in plan order.
    private func skipsInMove(_ other: WorkoutExercise) -> Bool {
        mode == .live && WorkoutSummary.isComplete(other)
    }

    private func canMove(by offset: Int) -> Bool {
        let items = item.workout?.sortedExercises ?? []
        guard let index = items.firstIndex(where: { $0 === item }) else { return false }
        let neighbours = offset < 0 ? Array(items[..<index]) : Array(items[(index + 1)...])
        return neighbours.contains { !skipsInMove($0) }
    }

    private var hasTickedRows: Bool {
        item.sets.contains(where: \.isCompleted)
    }

    private func previousText(for set: WorkoutSet) -> String {
        let values = Prefill.values(setIndex: set.setIndex, side: set.side, setType: set.setType, from: previous)
        return Prefill.previousText(values, kind: kind)
    }

    // MARK: - Actions

    private func loadPrevious() {
        guard let exercise = item.exercise else {
            previous = []
            return
        }
        do {
            // Editing a finished workout: last time means the sessions before it, never its own sets.
            let cutoff = mode == .edit ? item.workout?.startedAt : nil
            previous = try Prefill.previousSets(for: exercise, before: cutoff, in: modelContext)
        } catch {
            previous = []
            appState.report(error, while: "load last time's sets")
        }
    }

    private func addSet() {
        // In edit mode (a finished workout) new rows start ticked, at the workout's start time.
        let completedAt = mode == .edit ? item.workout?.startedAt : nil
        do {
            try WorkoutSession.addSet(to: item, completedAt: completedAt, in: modelContext)
        } catch {
            appState.report(error, while: "add a set")
        }
    }

    private func move(by offset: Int) {
        do {
            try WorkoutSession.move(item, by: offset, skipping: skipsInMove, in: modelContext)
        } catch {
            appState.report(error, while: "move the exercise")
        }
    }

    private func saveNote() {
        item.notes = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try modelContext.save()
        } catch {
            appState.report(error, while: "save the note")
        }
    }

    private func remove() {
        focus.wrappedValue = nil
        do {
            try WorkoutSession.remove(item, in: modelContext)
        } catch {
            appState.report(error, while: "remove the exercise")
        }
    }
}
