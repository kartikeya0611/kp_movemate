import SwiftUI

/// Room below the list for the floating "Next" and "Done". The first time the keyboard opens, the system leaves none,
/// and they would cover the row being typed in. A rest or walk bar makes that room by itself.
/// A view of its own, so that −15s and +15s while a box is in use don't draw the whole list again.
struct KeyboardButtonsRoom: View {
    @Environment(AppState.self) private var appState

    /// The measured height of the system's floating bar with "Next" and "Done" (iOS 27.3 simulator).
    private static let buttonsHeight: CGFloat = 52

    let mode: ActiveWorkoutView.Mode
    let focus: FocusState<SetFieldFocus?>.Binding

    var body: some View {
        if focus.wrappedValue != nil, !showsBar {
            Color.clear
                .frame(height: Self.buttonsHeight)
                .allowsHitTesting(false)
        }
    }

    /// Whether a countdown's bar is at the bottom.
    private var showsBar: Bool {
        mode == .live && (appState.rest.timer != nil || appState.cardio.countdown != nil)
    }
}
