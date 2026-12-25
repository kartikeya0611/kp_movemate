import SwiftUI
import WorkoutCore

/// "Since last month": the exercises that improved most, one number each. Tapping one opens it.
struct ImprovementsCard: View {
    let improvements: [ProgressOverview.Improvement]

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Since last month")
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(improvements) { improvement in
                    if improvement.id != improvements.first?.id { Divider() }
                    NavigationLink(value: ProgressRoute.exercise(improvement.id)) {
                        ProgressLine {
                            Text(improvement.name)
                        } detail: {
                            ProgressTag(text: improvement.gain)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(Theme.surface, in: .rect(cornerRadius: 16))
        }
    }
}
