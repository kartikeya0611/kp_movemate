import OSLog
import SwiftData
import SwiftUI
import WorkoutCore

/// The muscle map: how many sets each muscle got, this week or a week on average over four. A page inside the Plan
/// or the Progress tab. The totals are read when it opens and again when something is saved or a new day starts.
struct MuscleMapView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var range = MuscleSets.Range.thisWeek
    /// Nil until read.
    @State private var totals: MuscleTotals?
    @State private var hasFailed = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 6) {
                    Picker("Range", selection: $range) {
                        Text("This week").tag(MuscleSets.Range.thisWeek)
                        Text("4 weeks").tag(MuscleSets.Range.fourWeeks)
                    }
                    .pickerStyle(.segmented)
                    if range == .fourWeeks {
                        Text("Average sets a week")
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondaryText)
                            .multilineTextAlignment(.center)
                    }
                }
                if let totals {
                    MuscleMapContent(totals: totals)
                }
            }
            .padding()
        }
        .overlay {
            if totals == nil, hasFailed {
                ProgressFailedView()
            }
        }
        .background(Theme.background)
        .navigationTitle("Muscles")
        .navigationBarTitleDisplayMode(.inline)
        .refreshingProgress(read)
        .onChange(of: range, read)
    }

    /// Fetches only the range's workouts. If reading fails, earlier totals of this range stay on screen.
    private func read() {
        let now = Date.now
        let interval = MuscleSets.interval(range, now: now)
        let start = interval.start
        let end = interval.end
        do {
            let workouts = try modelContext.fetch(FetchDescriptor<Workout>(predicate: #Predicate {
                $0.finishedAt != nil && $0.startedAt >= start && $0.startedAt < end
            }))
            let days = try modelContext.fetch(FetchDescriptor<PlanDay>())
            totals = MuscleTotals(
                range: range,
                sets: MuscleSets(range: range, workouts: workouts, days: days, now: now, targets: BodyLibrary.targets),
                hasWorkouts: workouts.contains { $0.isAlive })
            hasFailed = false
        } catch {
            Logger.workout.error("Couldn't load the muscle map: \(String(describing: error), privacy: .public)")
            // Another range's numbers must not stay under this one.
            if totals?.range != range { totals = nil }
            hasFailed = true
        }
    }
}

/// What was read for one range. Plain values, so nothing here can outlive a deleted workout.
private struct MuscleTotals {
    let range: MuscleSets.Range
    let sets: MuscleSets
    let hasWorkouts: Bool
}

/// Everything under the segmented control.
private struct MuscleMapContent: View {
    let totals: MuscleTotals

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        MuscleMapBody(perPart: totals.sets.perPart, spoken: spokenBody, showsLegend: totals.hasWorkouts)
        if totals.hasWorkouts {
            let columns = Array(
                repeating: GridItem(.flexible(), spacing: 26, alignment: .top),
                count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(totals.sets.rows) { row in
                    MuscleSetRow(row: row, isAverage: totals.range == .fourWeeks)
                }
            }
            if !totals.sets.notTrained.isEmpty {
                notTrained
            }
        } else {
            Text("Finished workouts appear here.")
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
        }
    }

    /// "Trained this week: chest, lats".
    private var spokenBody: String {
        let parts = Set(totals.sets.perPart.keys)
        let done = parts.isEmpty ? String(localized: "nothing yet") : Muscle.words(for: parts)
        return switch totals.range {
        case .thisWeek: String(localized: "Trained this week: \(done)")
        case .fourWeeks: String(localized: "Trained in 4 weeks: \(done)")
        }
    }

    /// The muscles the plan trains that got no set, as one sentence: "Quads, glutes".
    private var notTrained: some View {
        let names = Muscle.words(for: Set(totals.sets.notTrained.flatMap(\.parts)))
        return VStack(alignment: .leading, spacing: 2) {
            Text(totals.range == .thisWeek ? "Not trained yet this week" : "Not trained in 4 weeks")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            Text(names.firstCapitalised)
                .font(.headline)
                .foregroundStyle(Theme.bright)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.surface, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        MuscleMapView()
    }
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
    .task { _ = PreviewPlan.finishedWorkout() }
}
