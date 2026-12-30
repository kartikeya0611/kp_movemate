import SwiftUI
import WorkoutCore

/// "Since last month": the exercises that improved most, one number each. Tapping one opens it.
struct ImprovementsCard: View {
    let improvements: [ProgressOverview.Improvement]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Since last month")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(improvements) { improvement in
                Divider()
                NavigationLink(value: ProgressRoute.exercise(improvement.id)) {
                    ProgressLine {
                        Text(improvement.name)
                    } detail: {
                        Text(improvement.gain)
                            .fontWeight(.bold)
                            .foregroundStyle(Theme.warm)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 6)
        .background(Theme.surface, in: .rect(cornerRadius: 16))
    }
}
