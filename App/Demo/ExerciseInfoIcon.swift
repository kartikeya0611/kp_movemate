import SwiftUI

/// The picture of `ExerciseInfoButton` at the button's full size. A hidden copy keeps room for the button in a row.
struct ExerciseInfoIcon: View {
    var body: some View {
        Image(systemName: "info.circle")
            .font(.title3)
            .foregroundStyle(Theme.lime)
            // At least the 44-point touch area; the largest text sizes make it bigger.
            .frame(minWidth: 44, minHeight: 44)
    }
}

#Preview {
    ExerciseInfoIcon()
}
