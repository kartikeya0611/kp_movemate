import SwiftUI

/// Sticky "Start Workout" button. Disabled until logging arrives in slice 2.
struct StartWorkoutBar: View {
    var body: some View {
        VStack(spacing: 4) {
            Button("Start Workout", systemImage: "timer", action: {})
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Theme.lime, in: .rect(cornerRadius: 16))
                .foregroundStyle(.black)
                .disabled(true)
                .opacity(0.4)
            Text("Coming in slice 2")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .padding(.top, 8)
        .background(Theme.background.opacity(0.95))
    }
}
