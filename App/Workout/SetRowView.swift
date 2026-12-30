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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let set: WorkoutSet
    let kind: ExerciseKind
    let previousText: String
    let mode: ActiveWorkoutView.Mode
    /// The first row of the first exercise carries the `tick-0` identifier for UI tests.
    let isFirstRow: Bool
    /// The row to do next stands out a little.
    let isNext: Bool
    let focus: FocusState<SetFieldFocus?>.Binding

    @State private var texts: [SetField: String]

    init(
        set: WorkoutSet,
        kind: ExerciseKind,
        previousText: String,
        mode: ActiveWorkoutView.Mode,
        isFirstRow: Bool,
        isNext: Bool,
        focus: FocusState<SetFieldFocus?>.Binding
    ) {
        self.set = set
        self.kind = kind
        self.previousText = previousText
        self.mode = mode
        self.isFirstRow = isFirstRow
        self.isNext = isNext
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
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                stackedRow(label: label)
            } else {
                HStack(spacing: SetColumns.spacing) {
                    typeMenu(label: label)
                    previous
                    ForEach(SetField.fields(for: kind), id: \.self) { field in
                        numberBox(field, setLabel: label)
                            .frame(width: SetColumns.width(of: field), height: 40)
                            .background(boxColor(field), in: .rect(cornerRadius: 9))
                    }
                    tickButton(label: label)
                }
            }
        }
        // The swipe works in the gaps too.
        .contentShape(.rect)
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

    /// For very large text: the boxes go below, each under its own heading.
    private func stackedRow(label: String) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                typeMenu(label: label)
                previous
                tickButton(label: label)
            }
            HStack(spacing: 8) {
                ForEach(SetField.fields(for: kind), id: \.self) { field in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(field.title)
                            .font(.footnote)
                            .foregroundStyle(Theme.secondaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .accessibilityHidden(true)
                        numberBox(field, setLabel: label)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(boxColor(field), in: .rect(cornerRadius: 9))
                    }
                }
            }
        }
        .padding(.vertical, 8)
    }

    private var previous: some View {
        Text(previousText)
            // Cardio has three boxes, which leave less room.
            .font((kind == .cardio ? Font.caption : .subheadline).monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel("Previous \(previousText)")
    }

    private func typeMenu(label: String) -> some View {
        Menu {
            typeButton("Normal", type: .normal)
            typeButton("Warm-up", type: .warmup)
            typeButton("Drop set", type: .drop)
        } label: {
            Text(label)
                .font(.headline.monospacedDigit())
                .foregroundStyle(labelColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(
                    minWidth: SetColumns.set, maxWidth: dynamicTypeSize.isAccessibilitySize ? nil : SetColumns.set,
                    minHeight: SetColumns.rowHeight, alignment: .leading
                )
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
        let isLocked = isLocked(field)
        return TextField(text: textBinding(field), prompt: Text("–")) {
            Text(Self.name(of: field))
        }
        .keyboardType(field == .reps ? .numberPad : .decimalPad)
        .multilineTextAlignment(.center)
        .font(.title3.bold().monospacedDigit())
        .minimumScaleFactor(0.5)
        .foregroundStyle(Theme.bright)
        .focused(focus, equals: SetFieldFocus(setID: set.id, field: field))
        .disabled(isLocked)
        .onSubmit(commitEdits)
        .accessibilityLabel("\(Self.name(of: field)), set \(setLabel)")
        .accessibilityHint(isLocked ? "Locked while the countdown runs" : "")
    }

    /// The countdown runs on these minutes.
    private func isLocked(_ field: SetField) -> Bool {
        field == .minutes && isCounting
    }

    /// A box still to fill in stands out from the card; a done or locked one doesn't.
    private func boxColor(_ field: SetField) -> Color {
        set.isCompleted || isLocked(field) ? .clear : Theme.raised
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
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(set.isCompleted ? Theme.onAccent : ringColor)
                .frame(width: 34, height: 34)
                .background {
                    if set.isCompleted {
                        Circle().fill(Theme.accent)
                    } else {
                        Circle().strokeBorder(ringColor, lineWidth: 1.5)
                    }
                }
                // The touch area is the row's whole height.
                .frame(width: SetColumns.tick, height: SetColumns.rowHeight, alignment: .trailing)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // A finished workout never holds unticked rows, so edit mode can't untick.
        .disabled(mode == .edit || !canToggle)
        .opacity(canToggle ? 1 : 0.35)
        .accessibilityLabel("Tick set \(label)")
        .accessibilityValue(set.isCompleted ? "Done" : "Not done")
        .accessibilityHint(tickHint(canToggle: canToggle))
        .accessibilityIdentifier(isFirstRow ? "tick-0" : "")
    }

    /// What VoiceOver adds: that this is the set to do next, which only colour shows, and what is missing for a tick.
    private func tickHint(canToggle: Bool) -> String {
        let next = isNext ? "Next set" : nil
        let missing = canToggle ? nil : (kind == .cardio ? "Enter minutes first" : "Enter reps first")
        return [next, missing].compactMap(\.self).joined(separator: ". ")
    }

    private var labelColor: Color {
        switch set.setType {
        case .warmup: Theme.warm
        case .drop: .purple
        case .normal: set.isCompleted || isNext ? Theme.accent : Theme.secondaryText
        }
    }

    private var ringColor: Color {
        isNext ? Theme.bright : Theme.secondaryText.opacity(0.6)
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
