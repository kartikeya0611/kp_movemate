import SwiftUI

/// The greeting at the top of the home screen.
struct PlanGreetingView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Hi!")
                .font(.title3.bold())
            Text("Let's make your move")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
