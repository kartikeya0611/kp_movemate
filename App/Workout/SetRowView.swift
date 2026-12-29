import SwiftData
import SwiftUI
import WorkoutCore

/// One row of the set table: set label (tap for Normal / Warm-up / Drop), last time's values,
/// the number boxes (kg + reps, or min + km/h + incline for cardio) and the ✓ button. Swipe left to delete.
///
/// Each keystroke that forms a valid number is written to the model straight away (so a row that closes
/// or disappears never loses it), but the context is saved only when the row loses focus, on Return,
/// on ✓, and when the workout screen closes or the app leaves the foreground.
/// A row can be ticked only once it has reps (strength) or minutes (cardio).
struct SetRowView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let set: WorkoutSet
    let kind: ExerciseKind
    let previousText: String
    let mode: ActiveWorkoutView.Mode
    /// The first row of the first exercise carries the `tick-0` identifier for UI tests.
    let isFirstRow: Bool
    let focus: FocusState<SetFieldFocus?>.Binding

    @State private var texts: [SetField: String]

    init(
        set: WorkoutSet,
        kind: ExerciseKind,
        previousText: String,
        mode: ActiveWorkoutView.Mode,
        isFirstRow: Bool,
        focus: FocusState<SetFieldFocus?>.Binding
    ) {
        self.set = set
        self.kind = kind
        self.previousText = previousText
        self.mode = mode
        self.isFirstRow = isFirstRow
        self.focus = focus
        _texts = State(initialValue: set.isAlive ? Self.texts(for: set, kind: kind) : [:])
    }

    var body: some View {
        // Deleted a moment ago (its exercise removed or replaced, or its L/R partner swiped away):
        // SwiftUI may render this row once more; read nothing from it.
        if !isGone {
            row
        }
    }

    private var row: some View {
        let label = WorkoutSession.setLabel(set)
        return HStack(spacing: SetColumns.spacing) {
            typeMenu(label: label)
            Text(previousText)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Previous \(previousText)")
            ForEach(SetField.fields(for: kind), id: \.self) { field in
                numberBox(field, setLabel: label)
            }
            tickButton(label: label)
        }
        .padding(.vertical, 3)
        .padding(.horizontal, 4)
        .background(set.isCompleted ? Theme.accent.opacity(0.14) : Color.clear, in: .rect(cornerRadius: 8))
        .background(Theme.surface, in: .rect(cornerRadius: 8))
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button("Delete", systemImage: "trash", role: .destructive, action: deleteSet)
        }
        .onChange(of: focus.wrappedValue) { old, new in
            // Leaving one of this row's boxes commits what was typed.
            if old?.setID == set.id, old != new {
                commitEdits()
            }
        }
        .onChange(of: Self.values(of: set)) {
            refreshTexts()
        }
    }

    // MARK: - Pieces

    private func typeMenu(label: String) -> some View {
        Menu {
            typeButton("Normal", type: .normal)
            typeButton("Warm-up", type: .warmup)
            typeButton("Drop set", type: .drop)
        } label: {
            Text(label)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(labelColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: SetColumns.set, height: 32)
                .contentShape(.rect)
        }
        .accessibilityLabel("Set \(label)")
        .accessibilityHint("Changes the set type")
    }

    private func typeButton(_ title: LocalizedStringKey, type: SetType) -> some View {
        Button {
            change(to: type)
        } label: {
            if set.setType == type {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    private func numberBox(_ field: SetField, setLabel: String) -> some View {
        // The countdown runs on these minutes.
        let isLocked = field == .minutes && isCounting
        return TextField(text: textBinding(field), prompt: Text("–")) {
            Text(Self.name(of: field))
        }
        .keyboardType(field == .reps ? .numberPad : .decimalPad)
        .multilineTextAlignment(.center)
        .font(.body.weight(.semibold).monospacedDigit())
        .foregroundStyle(set.isCompleted ? Color.primary : Color.secondary)
        .focused(focus, equals: SetFieldFocus(setID: set.id, field: field))
        .disabled(isLocked)
        .onSubmit(commitEdits)
        .frame(width: SetColumns.width(of: field), height: 32)
        .background(set.isCompleted || isLocked ? Color.clear : Theme.background.opacity(0.6), in: .rect(cornerRadius: 7))
        .accessibilityLabel("\(Self.name(of: field)), set \(setLabel)")
        .accessibilityHint(isLocked ? "Locked while the countdown runs" : "")
    }

    private func textBinding(_ field: SetField) -> Binding<String> {
        Binding(
            get: { texts[field] ?? "" },
            set: { newText in
                // The box can hand back the text it already shows. The Watch may have changed the number since,
                // so only real typing is written.
                guard newText != texts[field] else { return }
                texts[field] = newText
                write(field)
            }
        )
    }

    private func tickButton(label: String) -> some View {
        // Unticking is always allowed; ticking needs reps (or minutes for cardio).
        let canToggle = set.isCompleted || WorkoutSession.canTick(set)
        return Button(action: toggleTick) {
            Image(systemName: "checkmark")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(set.isCompleted ? Theme.onAccent : Color.secondary)
                .frame(width: 30, height: 30)
                .background(set.isCompleted ? Theme.accent : Theme.background.opacity(0.6), in: .rect(cornerRadius: 8))
                .frame(width: SetColumns.tick, height: 40)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // A finished workout never holds unticked rows, so edit mode can't untick.
        .disabled(mode == .edit || !canToggle)
        .opacity(canToggle ? 1 : 0.35)
        .accessibilityLabel("Tick set \(label)")
        .accessibilityValue(set.isCompleted ? "Done" : "Not done")
        .accessibilityHint(canToggle ? "" : (kind == .cardio ? "Enter minutes first" : "Enter reps first"))
        .accessibilityIdentifier(isFirstRow ? "tick-0" : "")
    }

    private var labelColor: Color {
        switch set.setType {
        case .warmup: .orange
        case .drop: .purple
        case .normal: .primary
        }
    }

    // MARK: - Actions

    private func toggleTick() {
        guard !isGone else { return }
        revertInvalidTexts()
        let wasCompleted = set.isCompleted
        // Ticking while its countdown runs asks first, so the whole goal is never logged after part of it.
        if !wasCompleted, isCounting, appState.cardio.isRunning(at: .now) {
            focus.wrappedValue = nil
            appState.askToStopCardio()
            return
        }
        do {
            if wasCompleted {
                try WorkoutSession.untick(set, in: modelContext)
            } else if let seconds = try WorkoutSession.tick(set, at: .now, in: modelContext),
                      mode == .live, !appState.cardio.isRunning(at: .now), let workout = set.workout {
                appState.rest.start(seconds: seconds, setID: set.id, label: WorkoutSummary.nextUpLabel(workout) ?? "")
            }
        } catch {
            appState.report(error, while: wasCompleted ? "untick the set" : "tick the set")
        }
    }

    private func change(to type: SetType) {
        do {
            try WorkoutSession.setType(type, for: set, in: modelContext)
        } catch {
            appState.report(error, while: "change the set type")
        }
    }

    private func deleteSet() {
        if focus.wrappedValue?.setID == set.id {
            focus.wrappedValue = nil
        }
        do {
            try WorkoutSession.deleteSet(set, in: modelContext)
        } catch {
            appState.report(error, while: "delete the set")
        }
    }

    /// True while a countdown is on this row.
    private var isCounting: Bool {
        appState.cardio.countdown?.setID == set.id
    }

    /// True once the row's set has been deleted (the row was swiped away, its exercise removed or replaced):
    /// it must not be read or written any more.
    private var isGone: Bool {
        !self.set.isAlive
    }

    /// Saves what was typed (it is already in the model) and puts back any box that isn't a number.
    /// The box just left then shows the stored value: the Watch may have changed it while the box was in use.
    private func commitEdits() {
        guard !isGone else { return }
        revertInvalidTexts()
        do {
            try modelContext.save()
        } catch {
            appState.report(error, while: "save the set")
        }
        refreshTexts()
    }

    /// Copies one box into the model when it holds a number (or is empty); no save.
    /// Half-typed text that isn't a number yet is left alone.
    private func write(_ field: SetField) {
        guard !isGone else { return }
        let text = (texts[field] ?? "").trimmingCharacters(in: .whitespaces)
        if field == .reps {
            if let parsed = Self.parseInt(text), set.reps != parsed.value {
                set.reps = parsed.value
            }
        } else if let keyPath = Self.keyPath(for: field),
                  let parsed = Self.parseDouble(text), set[keyPath: keyPath] != parsed.value {
            set[keyPath: keyPath] = parsed.value
        }
    }

    /// Boxes whose text isn't a number show the stored value again.
    private func revertInvalidTexts() {
        for field in SetField.fields(for: kind) {
            let text = (texts[field] ?? "").trimmingCharacters(in: .whitespaces)
            let valid = field == .reps ? Self.parseInt(text) != nil : Self.parseDouble(text) != nil
            if !valid {
                texts[field] = Self.text(for: field, of: set)
            }
        }
    }

    /// Shows the model's values again, except in the box being typed in.
    private func refreshTexts() {
        guard !isGone else { return }
        for field in SetField.fields(for: kind) where focus.wrappedValue != SetFieldFocus(setID: set.id, field: field) {
            texts[field] = Self.text(for: field, of: set)
        }
    }

    // MARK: - Formatting and parsing (locale-aware: "72,5" where the comma is the decimal mark)

    /// A parsed box: `value` is nil when the box was emptied. The whole result is nil when the text isn't a number.
    private struct Parsed<Value> {
        let value: Value?
    }

    private static func parseDouble(_ text: String) -> Parsed<Double>? {
        if text.isEmpty { return Parsed(value: nil) }
        guard let value = try? Double(text, format: .number), value >= 0 else { return nil }
        return Parsed(value: value)
    }

    private static func parseInt(_ text: String) -> Parsed<Int>? {
        if text.isEmpty { return Parsed(value: nil) }
        guard let value = try? Int(text, format: .number), value >= 0 else { return nil }
        return Parsed(value: value)
    }

    private static func keyPath(for field: SetField) -> ReferenceWritableKeyPath<WorkoutSet, Double?>? {
        switch field {
        case .weight: \.weightKg
        case .minutes: \.durationMinutes
        case .speed: \.speedKmh
        case .incline: \.inclinePercent
        case .reps: nil
        }
    }

    private static func text(for field: SetField, of set: WorkoutSet) -> String {
        if field == .reps {
            return set.reps.map { $0.formatted(.number.grouping(.never)) } ?? ""
        }
        guard let keyPath = keyPath(for: field), let value = set[keyPath: keyPath] else { return "" }
        return value.formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
    }

    private static func texts(for set: WorkoutSet, kind: ExerciseKind) -> [SetField: String] {
        Dictionary(uniqueKeysWithValues: SetField.fields(for: kind).map { ($0, text(for: $0, of: set)) })
    }

    private static func values(of set: WorkoutSet) -> SetValues {
        SetValues(
            weightKg: set.weightKg,
            reps: set.reps,
            durationMinutes: set.durationMinutes,
            speedKmh: set.speedKmh,
            inclinePercent: set.inclinePercent
        )
    }

    private static func name(of field: SetField) -> String {
        switch field {
        case .weight: String(localized: "Kilograms")
        case .reps: String(localized: "Reps")
        case .minutes: String(localized: "Minutes")
        case .speed: String(localized: "Speed, km/h")
        case .incline: String(localized: "Incline, percent")
        }
    }
}
