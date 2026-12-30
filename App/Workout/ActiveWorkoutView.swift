import SwiftData
import SwiftUI
import WorkoutCore

/// The gym screen: one scrolling list of exercises. In live mode only one is open with its set table; the others
/// are closed to one line, finished ones at the top. Finishing the open exercise opens the next.
/// Every change saves straight away (the session survives the app being killed).
struct ActiveWorkoutView: View {
    enum Mode {
        /// The workout in progress.
        case live
        /// Editing a finished workout from the Plan or History tab (every exercise open, no rest timer, no unticking).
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let workout: Workout
    let mode: Mode

    /// The one open exercise in live mode, or nil when every set is ticked.
    @State private var openID: UUID?
    @State private var pickerTarget: PickerTarget?
    /// The exercise demo open over this screen, or nil. Kept here, not in a row: a row can close while it is open.
    @State private var demo: ExerciseDemo?
    @State private var confirmingFinish = false
    @State private var showingNothingLogged = false
    /// Set by Finish while a walk isn't logged.
    @State private var walkQuestion: CardioQuestion?
    /// The exercises whose drawings are bright for a moment, because a tick has just finished them.
    @State private var flashing: Set<UUID> = []
    @FocusState private var focus: SetFieldFocus?

    init(workout: Workout, mode: Mode) {
        self.workout = workout
        self.mode = mode
        // Set before the first frame, so the open exercise doesn't pop open. SwiftUI keeps only the first value.
        _openID = State(initialValue: mode == .live && workout.isAlive ? OpenExercise.current(in: workout) : nil)
    }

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
                    .padding(.bottom, 24)
                }
                // Not padding: `scrollTo` could then line a card up with the screen's edge, shifting the list sideways.
                .contentMargins(.horizontal, 16, for: .scrollContent)
                .swipeActionsContainer()
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: SetProgress(workout)) { old, new in
                    progressChanged(old: old, new: new)
                }
                .onAppear {
                    if let openID { proxy.scrollTo(openID) }
                }
                .onChange(of: openPlace) { _, place in
                    guard let place else { return }
                    // Scrolls only as far as needed to show the whole open exercise.
                    withAnimation { proxy.scrollTo(place.id) }
                }
            }
            .background(Theme.background)
            // Room for the floating "Next" and "Done". The first time the keyboard opens, the system leaves none, and
            // they would cover the row being typed in. A rest or walk bar makes that room by itself.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if focus != nil, !showsBar {
                    Color.clear
                        .frame(height: 52)
                        .allowsHitTesting(false)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if mode == .live {
                    VStack(spacing: 0) {
                        CardioBar(workout: workout)
                        // A rest started on the Watch during a walk stays behind the walk's bar.
                        if appState.cardio.countdown == nil {
                            RestBar()
                        }
                    }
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
        // While the demo sheet is open, it shows the alert itself.
        .workoutErrorAlert(isActive: demo == nil)
        .cardioStopQuestion()
        .cardioFinishQuestion(
            $walkQuestion, for: workout, finishLogged: finishAfterLogging, finishWithout: confirmFinish
        )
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
        if isOpen(item) {
            block(item)
        } else {
            ClosedExerciseRow(
                item: item, flashes: flashing.contains(item.id), open: { open(item) }, showDemo: showDemo)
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
        Button {
            pickerTarget = .add
        } label: {
            Label("Add Exercise", systemImage: "plus")
                .font(.headline)
                .foregroundStyle(Theme.bright)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Theme.surface, in: .rect(cornerRadius: 16))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Close", systemImage: "chevron.down", action: close)
                .tint(Theme.bright)
        }
        ToolbarItem(placement: .confirmationAction) {
            switch mode {
            case .live:
                // The colour is on the text: a toolbar ignores one set on the button.
                Button(action: askToFinish) {
                    Text("Finish")
                        .foregroundStyle(Theme.background)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.bright)
            case .edit:
                Button("Done", action: close)
                    .tint(Theme.bright)
            }
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Next", action: focusNextField)
                .tint(Theme.bright)
            Button("Done") { focus = nil }
                .tint(Theme.bright)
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

    /// Live mode: finished exercises first, then the rest in workout order. Edit mode: workout order.
    private var orderedExercises: [WorkoutExercise] {
        // Skips an exercise removed a moment ago that the relationship may still list.
        let items = workout.sortedExercises.filter(\.isAlive)
        guard mode == .live else { return items }
        return items.filter(WorkoutSummary.isComplete) + items.filter { !WorkoutSummary.isComplete($0) }
    }

    /// The open exercise and where it is in the list. It can move while open: finished exercises go to the top.
    private struct OpenPlace: Equatable {
        var id: UUID
        var index: Int
    }

    private var openPlace: OpenPlace? {
        guard let openID, let index = orderedExercises.firstIndex(where: { $0.id == openID }) else { return nil }
        return OpenPlace(id: openID, index: index)
    }

    /// Whether a countdown's bar is at the bottom.
    private var showsBar: Bool {
        mode == .live && (appState.rest.timer != nil || appState.cardio.countdown != nil)
    }

    private var firstSetID: UUID? {
        workout.sortedExercises.first(where: \.isAlive)?.sortedSets.first(where: \.isAlive)?.id
    }

    /// Finish needs at least one ticked row (the same rule as `WorkoutSession.finish`).
    private var hasTickedSet: Bool {
        workout.sets.contains(where: \.isCompleted)
    }

    private func isOpen(_ item: WorkoutExercise) -> Bool {
        mode == .edit || item.id == openID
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

    /// Opens an exercise the user tapped; the one that was open closes. What was typed there is saved
    /// first, because its boxes disappear before they could do it themselves.
    private func open(_ item: WorkoutExercise) {
        saveTypedValues()
        withAnimation { openID = item.id }
    }

    /// Opens the next exercise when the open one is finished (here or on the Watch) or removed.
    private func progressChanged(old: SetProgress, new: SetProgress) {
        guard mode == .live else { return }
        flashFinished(since: old, now: new)
        // A set ticked in the middle of an exercise doesn't change which one is open.
        guard old.all != new.all || old.completed != new.completed else { return }
        let justCompleted = new.completed.subtracting(old.completed)
        withAnimation { openID = OpenExercise.afterChange(open: openID, justCompleted: justCompleted, in: workout) }
    }

    /// Brightens the drawing of an exercise that a tick has finished, once its card has closed. By then it may have
    /// been unticked or removed, or the app may have been away, so what was found is checked again.
    private func flashFinished(since old: SetProgress, now new: SetProgress) {
        let finished = new.finishedByTick(since: old, at: .now, reduceMotion: reduceMotion)
        guard !finished.isEmpty else { return }
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            let stillFinished = SetProgress(workout)
                .finishedByTick(since: old, at: .now, reduceMotion: reduceMotion)
                .intersection(finished)
            flashing.formUnion(stillFinished)
            try? await Task.sleep(for: .seconds(0.12))
            flashing.subtract(stillFinished)
        }
    }

    /// "Next" on the keyboard: kg → reps → the next row's kg, through the open exercises; past the last box it
    /// closes the keyboard.
    private func focusNextField() {
        guard let current = focus else { return }
        let order = orderedExercises
            .filter(isOpen)
            .flatMap { item in
                let fields = SetField.fields(for: item.exercise?.kind ?? .strength)
                return item.sortedSets.filter(\.isAlive).flatMap { set in fields.map { SetFieldFocus(setID: set.id, field: $0) } }
            }
            // The minutes of a counting row are locked.
            .filter { $0.field != .minutes || $0.setID != appState.cardio.countdown?.setID }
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

    /// An unlogged walk is asked about first: logging it can make the workout finishable.
    private func askToFinish() {
        focus = nil
        if let question = appState.unloggedCardioQuestion(for: workout) {
            walkQuestion = question
        } else {
            confirmFinish()
        }
    }

    /// Finishes at once after the walk was logged, unless other rows are still unticked.
    private func finishAfterLogging() {
        if workout.sets.contains(where: { $0.isAlive && !$0.isCompleted }) {
            confirmingFinish = true
        } else {
            finish()
        }
    }

    private func confirmFinish() {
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
        appState.cardio.stop()
        appState.pendingEnd = how
        appState.presentedWorkout = nil
        dismiss()
    }

    private func add(_ exercise: Exercise) {
        let completedAt = mode == .edit ? workout.startedAt : nil
        do {
            try WorkoutSession.addExercise(exercise, to: workout, completedAt: completedAt, in: modelContext)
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
