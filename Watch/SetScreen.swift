import SwiftUI
import WorkoutCore

/// The set to do now: its numbers, the tick button and the set after it.
///
/// Give it the set's id with `.id(_:)`, so each new set starts afresh, with no box selected.
struct SetScreen: View {
    let store: WatchStore
    let current: QueuedSet
    let next: QueuedSet?

    @Environment(\.dynamicTypeSize) private var textSize
    /// The box tapped last. The Crown does nothing while this is nil.
    @State private var selectedField: ValueField?
    /// Whether the system sends the Crown's turns to the boxes.
    @FocusState private var boxesHaveCrown: Bool
    /// How many clicks the Crown has been turned in total. Only the change matters, never the number itself:
    /// it isn't a weight or a rep count, so a value that changes elsewhere, or stops at its limit, can't make it jump.
    @State private var crownClicks = 0

    var body: some View {
        // Scrolls only when the text is too large for the screen.
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        // The boxes can only take the Crown once one is selected, so ask for it after that change.
        .onChange(of: selectedField) {
            boxesHaveCrown = selectedField != nil
        }
        .onChange(of: crownClicks) { oldClicks, newClicks in
            guard let selectedField else { return }
            store.turn(selectedField, steps: newClicks - oldClicks, for: current.row.id, now: .now)
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(current.slot.name)
                    .font(.headline)
                    .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                numbersAndTick
            }
            Spacer(minLength: 6)
            nextSet
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private var numbersAndTick: some View {
        if hasWideTick {
            VStack(spacing: 6) {
                boxes
                tickButton
            }
        } else {
            HStack(spacing: 4) {
                boxes
                tickButton
            }
        }
    }

    /// Three cardio boxes, or very large text, leave no room for the tick beside them.
    private var hasWideTick: Bool {
        current.slot.kind == .cardio || textSize.isAccessibilitySize
    }

    /// The boxes share one Crown reader, so moving between them doesn't hand the Crown over.
    private var boxes: some View {
        HStack(spacing: 4) {
            ForEach(current.fields, id: \.self) { field in
                let box = ValueBox(
                    current: current, field: field, hasCrown: boxesHaveCrown && selectedField == field,
                    select: { select(field) },
                    turn: { store.turn(field, steps: $0, for: current.row.id, now: .now) }
                )
                if field == .reps, !hasWideTick {
                    // Narrower, so a weight like 102.5 gets the room it needs.
                    box.containerRelativeFrame(.horizontal) { width, _ in width * 0.26 }
                } else {
                    box
                }
            }
        }
        .focusable(selectedField != nil)
        .focused($boxesHaveCrown)
        .focusEffectDisabled() // the selected box has its own outline
        .digitalCrownRotation(
            detent: $crownClicks, from: -100_000, through: 100_000, by: 1, sensitivity: .medium
        )
        // The system's bar would show a place between those two made-up limits.
        .digitalCrownAccessory(.hidden)
    }

    /// Gives the Crown to `field`, or takes it away if it already has it.
    private func select(_ field: ValueField) {
        if boxesHaveCrown, selectedField == field {
            selectedField = nil
        } else {
            selectedField = field
            // Needed when the box was selected already but the system had moved the Crown elsewhere.
            boxesHaveCrown = true
        }
    }

    /// Double Tap (thumb and finger pinched twice) presses this button too.
    private var tickButton: some View {
        Button {
            store.tick(current.row.id, now: .now)
        } label: {
            Image(systemName: "checkmark")
                .font(.title3.bold())
                .foregroundStyle(store.canTick ? .black : .gray)
                .frame(maxWidth: hasWideTick ? .infinity : 50, minHeight: hasWideTick ? 40 : 50)
                .background(store.canTick ? WatchTheme.lime : WatchTheme.card, in: .capsule)
        }
        .buttonStyle(.plain)
        .clipShape(.capsule) // the shape Double Tap highlights
        .disabled(!store.canTick)
        .handGestureShortcut(.primaryAction, isEnabled: store.canTick)
        .accessibilityLabel("Tick set")
    }

    @ViewBuilder
    private var nextSet: some View {
        if let next {
            if current.slot.kind == .cardio {
                Text(next.line(after: current.slot.id))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(0.8)
            } else {
                NextSetCard(next: next, currentSlotID: current.slot.id)
            }
        }
    }
}

// Choose the 40 mm or 44 mm Apple Watch SE 3 in the canvas's device picker; each shows its own default text size.

#Preview("Normal set") {
    WatchRootView(store: SampleWorkout.makeStore(.set))
}

#Preview("One-sided, long name") {
    WatchRootView(store: SampleWorkout.makeStore(.oneSided))
}

#Preview("Bodyweight, blank reps") {
    WatchRootView(store: SampleWorkout.makeStore(.bodyweight))
}

#Preview("Cardio") {
    WatchRootView(store: SampleWorkout.makeStore(.cardio))
}

#Preview("Last set, 102.5 kg") {
    WatchRootView(store: SampleWorkout.makeStore(.lastSet))
}

#Preview("Offline") {
    WatchRootView(store: SampleWorkout.makeStore(.offline))
}
