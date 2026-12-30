import SwiftUI
import WorkoutCore

/// The last finished workout and what got better in it. Tapping a record opens the exercise.
struct LastWorkoutCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let workout: ProgressOverview.LastWorkout
    let now: Date

    @State private var showsAll = false

    var body: some View {
        let records = workout.records
        let shown = showsAll ? records : Array(records.prefix(3))
        VStack(alignment: .leading, spacing: 2) {
            Text("Last workout · \(workout.title), \(ProgressFormat.weekday(workout.date, now: now))")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            Text(headline)
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
            if records.isEmpty {
                Text(exercisesDone)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
            }
            ForEach(shown) { record in
                Divider()
                NavigationLink(value: ProgressRoute.exercise(record.id)) {
                    ProgressLine {
                        Text(record.name)
                    } detail: {
                        let layout = dynamicTypeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading))
                            : AnyLayout(HStackLayout(spacing: 16))
                        layout {
                            Text(record.result)
                                .foregroundStyle(Theme.secondaryText)
                            Text(record.gain)
                                .fontWeight(.bold)
                                .foregroundStyle(Theme.warm)
                        }
                        // Stays on one line beside the name, which wraps instead.
                        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
                    }
                }
                .buttonStyle(.plain)
            }
            if shown.count < records.count {
                Divider()
                Button(action: showAll) {
                    Text("Show all")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: .rect(cornerRadius: 16))
    }

    private var headline: String {
        switch workout.records.count {
        case 0: "No new records"
        case 1: "1 new record"
        case let count: "\(count) new records"
        }
    }

    private var exercisesDone: String {
        workout.exerciseCount == 1 ? "1 exercise done" : "\(workout.exerciseCount) exercises done"
    }

    private func showAll() {
        showsAll = true
    }
}
