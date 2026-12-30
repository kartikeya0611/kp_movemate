import OSLog
import SwiftData
import SwiftUI
import WorkoutCore

/// The Progress tab: what got better, how often you train, and the way to every exercise and your body weight.
struct ProgressHomeView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var overview: ProgressOverview?
    @State private var hasFailed = false
    /// When the values were last read; decides which dates show their year.
    @State private var now = Date.now

    var body: some View {
        NavigationStack {
            ScrollView {
                if let overview {
                    ProgressOverviewView(overview: overview, now: now)
                }
            }
            .frame(maxWidth: .infinity)
            .overlay {
                if overview == nil, hasFailed {
                    ProgressFailedView()
                }
            }
            .background(Theme.background)
            .navigationTitle("Progress")
            .refreshingProgress(read)
            .resumeBarInset()
            .navigationDestination(for: ProgressRoute.self) { route in
                switch route {
                case .exercises: ProgressExercisesView()
                case .exercise(let id): ExerciseProgressView(exerciseID: id)
                case .bodyWeight: BodyWeightView()
                case .muscles: MuscleMapView()
                }
            }
        }
    }

    /// Earlier values stay on screen if reading fails.
    private func read() {
        now = .now
        do {
            overview = try ProgressReader.overview(now: now, in: modelContext)
            hasFailed = false
        } catch {
            Logger.workout.error("Couldn't load Progress: \(String(describing: error), privacy: .public)")
            hasFailed = true
        }
    }
}

#Preview {
    ProgressHomeView()
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}
