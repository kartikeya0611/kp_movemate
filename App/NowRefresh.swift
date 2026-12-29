import Combine
import SwiftUI

/// Sets a screen's "today" again at midnight and when the app comes back to the foreground.
private struct NowRefresh: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @Binding var now: Date

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                now = .now
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { now = .now }
            }
    }
}

extension View {
    /// Keeps `now` on the right day while the screen stays open.
    func refreshesNow(_ now: Binding<Date>) -> some View {
        modifier(NowRefresh(now: now))
    }
}
