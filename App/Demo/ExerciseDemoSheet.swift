import OSLog
import SwiftData
import SwiftUI
import WorkoutCore

/// How to do one exercise: a video on request, what it trains and your best in it, what to do and what to avoid.
/// Only the video needs internet.
struct ExerciseDemoSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.modelContext) private var modelContext

    /// Read once, when the sheet opens.
    @State private var target: MuscleTarget?
    @State private var best: String?

    let demo: ExerciseDemo

    /// Marks the video area, so the sheet can scroll to it.
    private static let videoAreaID = "video"

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        header
                        if let videoID = demo.videoID {
                            // YouTube only allows a video to start while it can be seen. No animation, so it is
                            // in view before the player can start.
                            DemoVideoView(videoID: videoID) { proxy.scrollTo(Self.videoAreaID) }
                                .id(Self.videoAreaID)
                        }
                        TargetCard(target: target, best: best)
                        if !demo.doTips.isEmpty {
                            TipsBox(title: "Do this", tips: demo.doTips, systemImage: "checkmark", color: Theme.accent)
                        }
                        if !demo.avoidTips.isEmpty {
                            TipsBox(title: "Avoid this", tips: demo.avoidTips, systemImage: "minus", color: Theme.secondaryText)
                        }
                        findButton
                    }
                    // At most 16 at the sides: the video is then a true 16:9 on a 390-point-wide iPhone.
                    .padding(16)
                }
            }
            .background(Theme.background)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .tint(Theme.bright)
                        // For UI tests: the workout screen under this sheet has a Close button too.
                        .accessibilityIdentifier("demo-close")
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        // The screens below can't show an alert over a sheet, so the sheet shows its own.
        .workoutErrorAlert()
        .onAppear(perform: readStored)
    }

    /// The exercise's target and best. Looked up by name, which is all the demo carries of the exercise.
    /// When it can't be read the sheet leaves them out.
    private func readStored() {
        let name = demo.name
        var descriptor = FetchDescriptor<Exercise>(predicate: #Predicate { $0.name == name })
        descriptor.fetchLimit = 1
        do {
            guard let exercise = try modelContext.fetch(descriptor).first else { return }
            target = BodyLibrary.targets.target(for: exercise)
            best = try ProgressReader.bestText(exerciseID: exercise.id, in: modelContext)
        } catch {
            Logger.workout.error("Reading the demo's exercise failed: \(String(describing: error), privacy: .public)")
        }
    }

    private var header: some View {
        // Beside the picture, the largest text sizes would have to split words.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            ExerciseImage(name: demo.name, equipment: demo.equipment, size: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text(demo.name)
                    .font(.title2.bold())
                // The card below names the target; without words for it, the names stored with the exercise stay.
                if target?.words == nil, !demo.muscles.isEmpty {
                    Text(demo.muscles.map(\.capitalized).joined(separator: ", "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if demo.isPerSide {
                    PerSideTag()
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
        .padding(.bottom, 4)
    }

    private var findButton: some View {
        Button {
            openURL(demo.searchURL)
        } label: {
            Label("Find on YouTube", systemImage: "arrow.up.right")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        // Plain, so "Play video" stays the one orange button.
        .tint(.primary)
        .controlSize(.large)
    }
}

extension View {
    /// Shows the demo sheet while `demo` is set. Attach it to the screen, not to a row that can disappear.
    func exerciseDemoSheet(_ demo: Binding<ExerciseDemo?>, onDismiss: (() -> Void)? = nil) -> some View {
        sheet(item: demo, onDismiss: onDismiss, content: ExerciseDemoSheet.init)
    }
}

#Preview("With a guide") {
    ExerciseDemoSheet(demo: ExerciseGuides.demo(for: PreviewPlan.day(named: "Pull").sortedExercises[1].exercise!))
        .environment(AppState())
        .modelContainer(PreviewPlan.container)
        .fontWidth(.condensed)
}

#Preview("Without a guide") {
    ExerciseDemoSheet(demo: ExerciseDemo(
        exercise: PreviewPlan.day(named: "Pull").sortedExercises[0].exercise!,
        library: .empty
    ))
    .environment(AppState())
    .modelContainer(PreviewPlan.container)
    .fontWidth(.condensed)
}

#Preview("Largest text") {
    ExerciseDemoSheet(demo: ExerciseGuides.demo(for: PreviewPlan.day(named: "Pull").sortedExercises[1].exercise!))
        .dynamicTypeSize(.accessibility5)
        .environment(AppState())
        .modelContainer(PreviewPlan.container)
        .fontWidth(.condensed)
}
