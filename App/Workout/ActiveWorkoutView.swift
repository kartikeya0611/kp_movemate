import SwiftData
import SwiftUI
import WorkoutCore

/// The gym screen: one scrolling list of exercises with their set tables. Finished exercises fold to
/// one line at the top (live mode), so what's left to do is always near the top.
/// Every change saves straight away (the session survives the app being killed).
struct ActiveWorkoutView: View {
    enum Mode {
        /// The workout in progress.
        case live
        /// Editing a finished workout from History (no folding, no rest timer, no unticking).
        case edit
    }

    /// What the exercise picker is open for.
    private enum PickerTarget: Identifiable {
        case add
        case replace(WorkoutExercise)

        var id: String {
            switch self {
            case .add: "add"
            case .replace(let item): "replace-\(item.id)"
            }
        }
    }

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    let workout: Workout
    let mode: Mode

    /// Finished exercises the user tapped open again.
    @State private var expanded: Set<UUID> = []
    @State private var pickerTarget: PickerTarget?
    /// The exercise demo open over this screen, or nil. Kept here, not in a row: a row can fold while it is open.
    @State private var demo: ExerciseDemo?
    @State private var confirmingFinish = false
    @State private var showingNothingLogged = false
    @FocusState private var focus: SetFieldFocus?

    var body: some View {
        let ordered = orderedExercises
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        if mode == .edit {
                            WorkoutTimeEditor(workout: workout)
                        }
                        ForEach(ordered) { item in
                            exerciseView(item)
                                .id(item.id)
                        }
                        addExerciseButton
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 24)
                }
                .swipeActionsContainer()
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: completedIDs) { old, new in
                    exercisesCompleted(old: old, new: new, proxy: proxy)
                }
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom) {
                if mode == .live {
                    RestBar()
                }
            }
            .safeAreaBar(edge: .top) {
                VStack(spacing: 0) {
                    if appState.pendingImportData != nil {
                        PendingImportBanner()
                    }
                    WorkoutStatsHeader(workout: workout)
                }
            }
            .navigationTitle(workout.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .sheet(item: $pickerTarget) { target in
                pickerSheet(for: target)
            }
            .exerciseDemoSheet($demo)
            .confirmationDialog("Finish workout?", isPresented: $confirmingFinish, titleVisibility: .visible) {
                Button("Finish", action: finish)
                Button("Keep Going", role: .cancel) {}
            } message: {
                finishMessage
            }
            .alert("Nothing logged yet", isPresented: $showingNothingLogged) {
                Button("Discard", role: .destructive, action: discard)
                Button("Keep Going", role: .cancel) {}
            } message: {
                Text("Tick at least one set to finish. Discarding deletes this workout.")
            }
        }
        // An alert can't appear over the demo sheet, so it waits until that closes.
        .workoutErrorAlert(isActive: demo == nil)
        .onChange(of: scenePhase) { _, phase in
            // Typed values are already in the model; make sure they reach the disk before a possible kill.
            if phase != .active {
                saveTypedValues()
            }
        }
    }

    // MARK: - Pieces

    @ViewBuilder
    private func exerciseView(_ item: WorkoutExercise) -> some View {
        if isFolded(item) {
            let isOpen = expanded.contains(item.id)
            VStack(spacing: 8) {
                FoldedExerciseRow(
                    item: item,
                    isExpanded: isOpen,
                    toggle: { withAnimation { toggleExpanded(item) } },
                    showDemo: showDemo
                )
                if isOpen {
                    block(item)
                }
            }
        } else {
            block(item)
        }
    }

    private func block(_ item: WorkoutExercise) -> some View {
        ExerciseBlockView(
            item: item,
            mode: mode,
            firstSetID: firstSetID,
            focus: $focus,
            replace: { pickerTarget = .replace(item) },
            showDemo: showDemo
        )
    }

    private var addExerciseButton: some View {
        Button("Add Exercise", systemImage: "plus") {
            pickerTarget = .add
        }
        .font(.headline)
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(Theme.surface, in: .rect(cornerRadius: 14))
        .buttonStyle(.plain)
        .foregroundStyle(Theme.lime)
        .padding(.top, 4)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Close", systemImage: "chevron.down", action: close)
        }
        ToolbarItem(placement: .confirmationAction) {
            switch mode {
            case .live:
                Button("Finish", action: askToFinish)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.lime)
                    .foregroundStyle(.black)
            case .edit:
                Button("Done", action: close)
            }
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Next", action: focusNextField)
            Button("Done") { focus = nil }
        }
    }

    private func pickerSheet(for target: PickerTarget) -> some View {
        switch target {
        case .add:
            ExercisePickerSheet(title: "Add Exercise") { exercise in
                add(exercise)
            }
        case .replace(let item):
            ExercisePickerSheet(title: "Replace Exercise") { exercise in
                replace(item, with: exercise)
            }
        }
    }

    // MARK: - Derived

    /// Live mode: finished exercises first (they fold), then the rest in workout order. Edit mode: workout order.
    private var orderedExercises: [WorkoutExercise] {
        // Skips an exercise removed a moment ago that the relationship may still list.
        let items = workout.sortedExercises.filter(\.isAlive)
        guard mode == .live else { return items }
        return items.filter(WorkoutSummary.isComplete) + items.filter { !WorkoutSummary.isComplete($0) }
    }

    private var completedIDs: Set<UUID> {
        Set(workout.exercises.filter { $0.isAlive && WorkoutSummary.isComplete($0) }.map(\.id))
    }

    private var firstSetID: UUID? {
        workout.sortedExercises.first(where: \.isAlive)?.sortedSets.first(where: \.isAlive)?.id
    }

    /// Finish needs at least one ticked row (the same rule as `WorkoutSession.finish`).
    private var hasTickedSet: Bool {
        workout.sets.contains(where: \.isCompleted)
    }

    private func isFolded(_ item: WorkoutExercise) -> Bool {
        mode == .live && WorkoutSummary.isComplete(item)
    }

    private var finishMessage: Text {
        let counts = WorkoutSummary.setCounts(workout)
        let unticked = counts.total - counts.done
        if unticked == 0 { return Text("Every set is ticked.") }
        return Text("^[\(unticked) unticked set](inflect: true) will be discarded.")
    }

    // MARK: - Actions

    /// Closes the keyboard first, which also saves what was typed.
    private func showDemo(_ exercise: Exercise) {
        focus = nil
        demo = ExerciseGuides.demo(for: exercise)
    }

    private func toggleExpanded(_ item: WorkoutExercise) {
        if expanded.contains(item.id) {
            expanded.remove(item.id)
        } else {
            expanded.insert(item.id)
        }
    }

    /// When a tick completes an exercise it folds; scroll to the first exercise still to do.
    private func exercisesCompleted(old: Set<UUID>, new: Set<UUID>, proxy: ScrollViewProxy) {
        let justCompleted = new.subtracting(old)
        // Only finished exercises can be open-after-folding; a newly finished one starts folded.
        expanded = expanded.intersection(new).subtracting(justCompleted)
        guard mode == .live, !justCompleted.isEmpty,
              let next = orderedExercises.first(where: { !WorkoutSummary.isComplete($0) }) else { return }
        withAnimation {
            proxy.scrollTo(next.id, anchor: .top)
        }
    }

    /// "Next" on the keyboard: kg → reps → the next row's kg, across exercises; past the last box it closes the keyboard.
    private func focusNextField() {
        guard let current = focus else { return }
        let order = orderedExercises
            .filter { !isFolded($0) || expanded.contains($0.id) }
            .flatMap { item in
                let fields = SetField.fields(for: item.exercise?.kind ?? .strength)
                return item.sortedSets.filter(\.isAlive).flatMap { set in fields.map { SetFieldFocus(setID: set.id, field: $0) } }
            }
        guard let index = order.firstIndex(of: current), order.indices.contains(index + 1) else {
            focus = nil
            return
        }
        focus = order[index + 1]
    }

    /// Closes the screen (the workout keeps running), saving anything typed first.
    private func close() {
        saveTypedValues()
        dismiss()
    }

    /// Drops the keyboard and saves the context, so values typed but not yet saved are kept.
    private func saveTypedValues() {
        focus = nil
        do {
            try modelContext.save()
        } catch {
            appState.report(error, while: "save your changes")
        }
    }

    private func askToFinish() {
        focus = nil
        if !hasTickedSet {
            showingNothingLogged = true
        } else {
            confirmingFinish = true
        }
    }

    /// Closes the screen and lets RootView finish the workout once it has closed (finishing deletes the
    /// unticked rows this screen shows). The workout then opens in History.
    private func finish() {
        guard hasTickedSet else {
            showingNothingLogged = true
            return
        }
        end(.finish(workout, at: .now))
    }

    /// Closes the screen and lets RootView delete the workout once it has closed,
    /// or finish it if a set ticked on the Watch has arrived by then.
    private func discard() {
        end(.discard(workout))
    }

    private func end(_ how: PendingWorkoutEnd) {
        focus = nil
        appState.rest.skip()
        appState.pendingEnd = how
        appState.presentedWorkout = nil
        dismiss()
    }

    private func add(_ exercise: Exercise) {
        let completedAt = mode == .edit ? workout.startedAt : nil
        do {
            let item = try WorkoutSession.addExercise(exercise, to: workout, completedAt: completedAt, in: modelContext)
            expanded.remove(item.id)
        } catch {
            appState.report(error, while: "add the exercise")
        }
    }

    private func replace(_ item: WorkoutExercise, with exercise: Exercise) {
        focus = nil
        let completedAt = mode == .edit ? workout.startedAt : nil
        do {
            try WorkoutSession.replaceExercise(item, with: exercise, completedAt: completedAt, in: modelContext)
        } catch {
            appState.report(error, while: "replace the exercise")
        }
    }
}

#Preview("Pull, started") {
    ActiveWorkoutView(workout: PreviewPlan.startedWorkout(), mode: .live)
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}
