import SwiftUI
import WorkoutCore

/// One number of the set, with its unit. Tapping it gives it the Digital Crown.
struct ValueBox: View {
    let current: QueuedSet
    let field: ValueField
    /// Whether the Crown changes this number now.
    let hasCrown: Bool
    let select: () -> Void
    /// Changes the number by this many Crown steps. Used by VoiceOver.
    let turn: (Int) -> Void

    var body: some View {
        Button(action: select) {
            VStack(spacing: 0) {
                Text(current.text(for: field))
                    .font(.title2.scaled(by: 0.9))
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(hasCrown ? WatchTheme.accent : .white)
                    .minimumScaleFactor(0.5)
                // The space keeps the box as tall as the others when there is no unit.
                Text(current.unit(for: field) ?? " ")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .minimumScaleFactor(0.7)
            }
            .lineLimit(1)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(WatchTheme.card, in: .rect(cornerRadius: 12))
            .overlay {
                if hasCrown {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(WatchTheme.accent, lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(current.spokenText(for: field))
        .accessibilityAddTraits(hasCrown ? .isSelected : [])
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: turn(1)
            case .decrement: turn(-1)
            @unknown default: break
            }
        }
    }

    private var label: LocalizedStringKey {
        switch field {
        case .weight: "Weight"
        case .reps: "Reps"
        case .minutes: "Minutes"
        case .speed: "Speed"
        case .incline: "Incline"
        }
    }
}
