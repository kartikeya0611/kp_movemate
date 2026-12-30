import SwiftData
import SwiftUI
import WorkoutCore

extension View {
    /// Keeps `parts` equal to what `workout` trained. They are worked out when the view appears and again after a
    /// save (an edit, or an Undo), never just because the view is drawn again.
    func readingTrainedParts(of workout: Workout, into parts: Binding<Set<BodyPart>?>) -> some View {
        func read() {
            parts.wrappedValue = TrainedParts.parts(in: [workout], targets: BodyLibrary.targets)
        }
        return onAppear(perform: read)
            // Every save is on the main actor, so this arrives there too.
            .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in read() }
    }
}
