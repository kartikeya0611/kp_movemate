import SwiftUI
import WorkoutCore

/// "2 new records": each exercise that got better in the workout, its result and by how much.
struct NewBestsCard: View {
    let records: [ProgressOverview.NewRecord]
    /// From 0, the records before, to 1, the new ones. Nil shows the new ones without counting.
    let progress: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(records.count == 1 ? "1 new record" : "\(records.count) new records")
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            ForEach(records) { record in
                NewBestRow(record: record, progress: progress)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: .rect(cornerRadius: 16))
    }
}

private struct NewBestRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let record: ProgressOverview.NewRecord
    let progress: Double?

    var body: some View {
        ProgressLine {
            Text(record.name)
        } detail: {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                if let progress, let count = record.count {
                    CountingText(
                        count: count, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing,
                        progress: progress)
                } else {
                    Text(record.result)
                }
                Text(record.gain)
                    .foregroundStyle(Theme.warm)
            }
        }
    }
}

/// Follows an animation of `progress` number by number.
@Animatable
private struct CountingText: View {
    @AnimatableIgnored var count: RecordCount
    @AnimatableIgnored var alignment: Alignment
    var progress: Double

    var body: some View {
        // As wide as the wider end, so that nothing beside it moves.
        ZStack(alignment: alignment) {
            Text(count.text(at: 0)).hidden()
            Text(count.text(at: 1)).hidden()
            Text(count.text(at: progress))
        }
    }
}
