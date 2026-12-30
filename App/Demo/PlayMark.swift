import SwiftUI

extension View {
    /// Puts a small orange play mark on the bottom right corner of an exercise's picture: "tap for tips and a video".
    func playMark(pictureSize: CGFloat) -> some View {
        overlay(alignment: .bottomTrailing) {
            let size = max(16, pictureSize * 0.4)
            Image(systemName: "play.fill")
                .font(.system(size: size * 0.5))
                .foregroundStyle(Theme.onAccent)
                .frame(width: size, height: size)
                .background(Theme.accent, in: .circle)
                // A dark ring, so the mark stands out from any picture.
                .padding(1.5)
                .background(Theme.background, in: .circle)
                .offset(x: 5, y: 5)
                .accessibilityHidden(true)
        }
    }
}

#Preview {
    HStack(spacing: 24) {
        ForEach([28.0, 32, 40, 52], id: \.self) { size in
            ExerciseTargetPicture(exercise: PreviewPlan.day(named: "Pull").sortedExercises.first?.exercise, size: size)
                .playMark(pictureSize: size)
        }
    }
    .padding()
    .modelContainer(PreviewPlan.container)
}
