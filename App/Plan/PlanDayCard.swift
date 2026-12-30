import SwiftUI
import WorkoutCore

/// A small card for one plan day: its muscles, its name, and whether it is done this week or next.
struct PlanDayCard: View {
    enum Status {
        case done, next, later
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let day: PlanDay
    let status: Status
    /// Whether the "Next" card has its white line.
    var isOutlined = true

    var body: some View {
        // Removed by a plan import a moment ago: SwiftUI may render this card once more; read nothing from it.
        if day.isAlive {
            content
        }
    }

    private var content: some View {
        let parts = TrainedParts.parts(of: day, targets: BodyLibrary.targets)
        return VStack(spacing: 4) {
            BodyThumbnail(
                parts: parts, side: BodyCrop.side(for: parts), crop: .whole, tint: status == .done ? .accent : .white,
                size: CGSize(width: 48, height: 72))
            Text(day.name)
                .foregroundStyle(status == .done ? Theme.secondaryText : Theme.bright)
                .multilineTextAlignment(.center)
            Spacer(minLength: 0)
            // Kept without a status too, so the names of all cards are on one line.
            ZStack {
                Text("Next")
                    .foregroundStyle(Theme.bright)
                    .opacity(status == .next ? 1 : 0)
                if status == .done {
                    Image(systemName: "checkmark")
                        .fontWeight(.heavy)
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .font(.caption.bold())
        // At the normal sizes five cards share the width, and "Delts + Arms" just fits on one line.
        .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? 12 : 2)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(status == .next ? Theme.raised : Theme.surface, in: .rect(cornerRadius: 14))
        .overlay {
            if status == .next {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(Theme.bright, lineWidth: 2)
                    .opacity(isOutlined ? 1 : 0)
            }
        }
        .contentShape(.rect(cornerRadius: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
    }

    /// "Day 1 · Pull, done this week".
    private var spokenLabel: String {
        let name = String(localized: "Day \(day.sortOrder) · \(day.name)")
        return switch status {
        case .done: String(localized: "\(name), done this week")
        case .next: String(localized: "\(name), next")
        case .later: name
        }
    }
}

#Preview {
    HStack(spacing: 6) {
        PlanDayCard(day: PreviewPlan.day(named: "Pull"), status: .done)
        PlanDayCard(day: PreviewPlan.day(named: "Legs"), status: .next)
        PlanDayCard(day: PreviewPlan.day(named: "Delts + Arms"), status: .later)
    }
    .frame(width: 210, height: 130)
    .padding()
    .background(Theme.background)
}
