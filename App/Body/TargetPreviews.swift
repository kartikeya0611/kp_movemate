#if DEBUG
import SwiftData
import SwiftUI
import WorkoutCore

/// All 37 exercises in the order of the approved pictures (`docs/superpowers/specs/slice-13-mockups/targets-*.png`)
/// and at their size, to compare the two.
private struct TargetGrid: View {
    let title: String
    let names: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.title.bold())
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 16, alignment: .top), count: 4), spacing: 16) {
                ForEach(names, id: \.self) { TargetCell(name: $0) }
            }
            Spacer(minLength: 0)
        }
        .padding(28)
        .background(Theme.background)
    }
}

private struct TargetCell: View {
    let name: String

    var body: some View {
        let target = BodyLibrary.targets.target(exercise: name, muscles: [])
        let crop = BodyCrop.best(for: target.parts)
        VStack(spacing: 4) {
            if target.parts.isEmpty {
                ExerciseTargetPicture(exercise: PreviewTargets.exercise(named: name), size: 210)
            } else {
                BodyThumbnail(
                    parts: target.parts,
                    side: BodyCrop.side(for: target.parts),
                    crop: crop,
                    size: CGSize(width: 210 * crop.rect.width / crop.rect.height, height: 210)
                )
            }
            Text(name)
                .font(.headline)
            Text(target.words ?? "No words")
                .font(.callout)
                .foregroundStyle(Theme.warm)
        }
        .multilineTextAlignment(.center)
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(Theme.surface, in: .rect(cornerRadius: 16))
    }
}

@MainActor
private enum PreviewTargets {
    static let pull = [
        "Lat Pulldown", "Single-Arm Cable Lat Pulldown", "Straight-Arm Pulldown", "Pull-Up",
        "Chest-Supported Dumbbell Row", "Cable Seated Row", "Machine Reverse Fly", "Cable Rope Face Pull",
        "Dumbbell Shrugs", "Incline Dumbbell Curl", "Cable Biceps Curl", "Preacher Curl (EZ Bar)",
        "Dumbbell Concentration Curls", "Dumbbell Hammer Curl",
    ]
    static let push = [
        "Dumbbell Incline Bench Press", "Incline Press Machine", "Low-to-High Cable Fly", "Machine Chest Press",
        "Pec Deck Fly", "Machine Shoulder Press", "Cable Lateral Raise", "Machine Lateral Raise",
        "Cable Overhead Triceps Extension", "Cable Rope Triceps Pushdown",
    ]
    static let legsAndCore = [
        "Machine Hack Squat", "Leg Press", "Seated Leg Extension", "Lying Leg Curl",
        "Smith Machine Hip Thrust", "Machine Hip Abduction (Seated)", "Machine Hip Adduction (Seated)",
        "Dumbbell Standing Calf Raise", "Machine Seated Calf Raise", "High Cable Kneeling Crunch",
        "Hanging Leg Raises", "Cable Wood Chop", "Treadmill Incline Walk",
    ]

    /// From the bundled plan, or made up when the plan doesn't have it.
    static func exercise(named name: String) -> Exercise {
        let context = PreviewPlan.container.mainContext
        let stored = try? context.fetch(FetchDescriptor<Exercise>()).first { $0.name == name }
        if let stored { return stored }
        let exercise = Exercise(
            name: name, primaryMuscles: [], equipment: "machine", formCues: [], isUnilateral: false, defaultRestSeconds: 90
        )
        context.insert(exercise)
        return exercise
    }
}

#Preview("Pull", traits: .fixedLayout(width: 1200, height: 1320)) {
    TargetGrid(title: "Pull", names: PreviewTargets.pull)
}

#Preview("Push", traits: .fixedLayout(width: 1200, height: 1300)) {
    TargetGrid(title: "Push", names: PreviewTargets.push)
}

#Preview("Legs and core", traits: .fixedLayout(width: 1200, height: 1320)) {
    TargetGrid(title: "Legs and core", names: PreviewTargets.legsAndCore)
}

#Preview("Tiles as in a list") {
    let names = PreviewTargets.pull + PreviewTargets.push + PreviewTargets.legsAndCore
    LazyVGrid(columns: Array(repeating: GridItem(.fixed(52)), count: 5), spacing: 12) {
        ForEach(names, id: \.self) { name in
            ExerciseTargetPicture(exercise: PreviewTargets.exercise(named: name))
        }
        ExerciseTargetPicture(exercise: nil)
        ExerciseTargetPicture(exercise: nil, size: 28)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.surface)
}
#endif
