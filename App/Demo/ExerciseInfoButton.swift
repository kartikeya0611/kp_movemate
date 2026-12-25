import SwiftUI

/// The ⓘ that opens an exercise's demo from a row whose own tap does something else.
/// Put it beside the row's button or link, not inside its label.
struct ExerciseInfoButton: View {
    let name: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ExerciseInfoIcon()
                .contentShape(.rect)
        }
        // In a list row, this keeps its tap and the row's tap apart.
        .buttonStyle(.borderless)
        .accessibilityLabel("How to do \(name)")
    }
}

#Preview {
    ExerciseInfoButton(name: "Lat Pulldown") {}
}
