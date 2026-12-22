import SwiftUI

/// Shows `AppState.errorMessage` in a simple alert. `isActive` is false on a screen that is covered
/// by another one (the active workout), so only the top screen tries to show the alert.
struct WorkoutErrorAlert: ViewModifier {
    @Environment(AppState.self) private var appState
    let isActive: Bool

    func body(content: Content) -> some View {
        content.alert("Something went wrong", isPresented: isShowing) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(appState.errorMessage ?? "")
        }
    }

    private var isShowing: Binding<Bool> {
        Binding(
            get: { isActive && appState.errorMessage != nil },
            set: { if !$0 { appState.errorMessage = nil } }
        )
    }
}

extension View {
    func workoutErrorAlert(isActive: Bool = true) -> some View {
        modifier(WorkoutErrorAlert(isActive: isActive))
    }
}
