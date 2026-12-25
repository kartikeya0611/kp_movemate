import SwiftUI

extension View {
    /// Lets the Digital Crown change something on this view, and reports how many clicks it was turned:
    /// above 0 for up, below 0 for down.
    /// - Parameters:
    ///   - isEnabled: Whether the view can have the Crown at all.
    ///   - hasCrown: Whether the system sends the Crown's turns to this view now. Set it to true to ask for them.
    func onCrownClicks(
        isEnabled: Bool = true, hasCrown: FocusState<Bool>.Binding, perform action: @escaping (Int) -> Void
    ) -> some View {
        modifier(CrownClicks(isEnabled: isEnabled, hasCrown: hasCrown, action: action))
    }
}

private struct CrownClicks: ViewModifier {
    let isEnabled: Bool
    let hasCrown: FocusState<Bool>.Binding
    let action: (Int) -> Void

    /// How many clicks the Crown has been turned in total. Only the change matters, never the number itself:
    /// it isn't a weight or a time, so a value that changes elsewhere, or stops at its limit, can't make it jump.
    @State private var clicks = 0

    func body(content: Content) -> some View {
        content
            .focusable(isEnabled)
            .focused(hasCrown)
            .focusEffectDisabled() // the screens show it in their own way
            .digitalCrownRotation(
                detent: $clicks, from: -100_000, through: 100_000, by: 1, sensitivity: .medium
            )
            // The system's bar would show a place between those two made-up limits.
            .digitalCrownAccessory(.hidden)
            .onChange(of: clicks) { oldClicks, newClicks in
                action(newClicks - oldClicks)
            }
    }
}
