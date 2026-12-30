import SwiftData
import SwiftUI
import WorkoutCore

/// One exercise of the active workout: the drawing that fills with every set, name, target, ⋯ menu, the set table and
/// "+ Add Set". With very large text the name goes below the drawing.
struct ExerciseBlockView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let pictureSize: CGFloat = 88
    private static let menuSize: CGFloat = 44

    let item: WorkoutExercise
    let mode: ActiveWorkoutView.Mode
    /// The row that carries the `tick-0` identifier (first row of the first exercise), if it is in this block.
    let firstSetID: UUID?
    let focus: FocusState<SetFieldFocus?>.Binding
    /// Opens the exercise picker to replace this exercise (after any confirmation).
    let replace: () -> Void
    /// Shows how to do the exercise.
    let showDemo: (Exercise) -> Void

    /// Last time's completed sets of this exercise, loaded once per exercise for the Previous column.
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
        // Rows deleted a moment ago (swipe-delete takes the L/R partner too) are skipped.
        let rows = item.sortedSets.filter(\.isAlive)
        let nextRowID = nextRowID(in: rows)
        return VStack(alignment: .leading, spacing: 0) {
            header
            notes
                .padding(.top, 10)
            // With very large text each row names its boxes itself.
            if dynamicTypeSize.isAccessibilitySize {
                Spacer().frame(height: 12)
            } else {
                columnHeader
                    .padding(.top, 14)
                    .padding(.bottom, 6)
            }
            ForEach(rows) { set in
                Hairline()
                SetRowView(
                    set: set,
                    kind: kind,
                    previousText: previousText(for: set),
                    mode: mode,
                    isFirstRow: set.id == firstSetID,
                    isNext: set.id == nextRowID,
                    focus: focus
                )
                if set.id == startRowID {
                    StartCardioButton(set: set, focus: focus)
                        .padding(.bottom, 8)
                }
            }
            Hairline()
            Button(action: addSet) {
                Label("Add Set", systemImage: "plus")
                    .font(.headline)
                    .foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding([.top, .horizontal], 14)
        .padding(.bottom, 4)
        .background(Theme.surface, in: .rect(cornerRadius: 16))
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

    /// Tapping the drawing, the name or the play icon shows how to do the exercise. One deleted from the library
    /// isn't tappable. The menu lies on top, so it isn't inside the button.
    private var header: some View {
        Group {
            if let exercise {
                Button {
                    showDemo(exercise)
                } label: {
                    headerContent
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(exercise.name)
                .accessibilityValue([targetWords, setsLine].compactMap(\.self).joined(separator: ", "))
                .accessibilityHint("Shows how to do it")
            } else {
                headerContent
                    .accessibilityElement(children: .combine)
            }
        }
        .overlay(alignment: .topTrailing) { menu }
    }

    @ViewBuilder private var headerContent: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 0) {
                    picture
                    Spacer(minLength: 0)
                    playIcon
                }
                headerTexts
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                picture
                headerTexts
                playIcon
            }
        }
    }

    private var picture: some View {
        SetProgressPicture(
            exercise: exercise, share: WorkoutSummary.tickedShare(item), size: Self.pictureSize)
    }

    private var headerTexts: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(exercise?.name ?? String(localized: "Exercise"))
                .font(.title2.bold())
                .foregroundStyle(Theme.bright)
            if let targetWords {
                Text(targetWords)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.warm)
            }
            if let setsLine {
                Text(setsLine)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: Self.pictureSize, alignment: .leading)
    }

    /// Below the menu, and always as wide as it, so no text runs under the menu.
    private var playIcon: some View {
        Image(systemName: "play")
            .font(.headline)
            .foregroundStyle(Theme.bright)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .opacity(exercise == nil ? 0 : 1)
            .frame(width: Self.menuSize, height: Self.menuSize)
            .padding(.top, Self.menuSize)
            .accessibilityHidden(true)
    }

    /// The note, and how to do and rest an exercise that is done one side at a time.
    @ViewBuilder private var notes: some View {
        // The plan's own note often says this already ("Per side; rest after both sides").
        let saysPerSide = isPerSide && !(noteText?.localizedCaseInsensitiveContains("per side") ?? false)
        if saysPerSide || noteText != nil {
            VStack(alignment: .leading, spacing: 2) {
                if saysPerSide {
                    Text("per side · rest after both")
                }
                if let noteText {
                    Text(noteText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(.footnote)
            .foregroundStyle(Theme.secondaryText)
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
                .foregroundStyle(Theme.secondaryText)
                // Has to stay inside its own frame.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: Self.menuSize, height: Self.menuSize)
                .contentShape(.rect)
        }
        .accessibilityLabel("Options for \(item.exercise?.name ?? "exercise")")
    }

    private var columnHeader: some View {
        HStack(spacing: SetColumns.spacing) {
            Text("Set").frame(width: SetColumns.set, alignment: .leading)
            Text("Previous").frame(maxWidth: .infinity, alignment: .leading)
            ForEach(SetField.fields(for: kind), id: \.self) { field in
                Text(field.title).frame(width: SetColumns.width(of: field))
            }
            Color.clear.frame(width: SetColumns.tick, height: 1)
        }
        .font(.footnote)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(Theme.secondaryText)
        .accessibilityHidden(true)
    }

    /// Nil when it was deleted from the library.
    private var exercise: Exercise? {
        item.exercise.flatMap { $0.isAlive ? $0 : nil }
    }

    private var targetWords: String? { BodyLibrary.targetWords(for: exercise) }

    private var setsLine: String? { PlanSummary.setsLine(for: item) }

    /// The row to do next: the first unticked one after the last ticked one, or else the first unticked one, as in
    /// `SetQueue`. Only its look depends on it.
    private func nextRowID(in rows: [WorkoutSet]) -> UUID? {
        guard mode == .live else { return nil }
        let afterLastTick = rows.lastIndex(where: \.isCompleted).map { $0 + 1 } ?? 0
        return (rows[afterLastTick...].first { !$0.isCompleted } ?? rows.first { !$0.isCompleted })?.id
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
