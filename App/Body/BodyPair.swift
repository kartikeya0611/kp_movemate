import SwiftUI
import WorkoutCore

/// The large body from both sides, as on the Plan tab and the muscle map.
struct BodyPair: View {
    var lit: Set<BodyPart> = []
    var outlined: Set<BodyPart> = []
    var colours: [BodyPart: Color] = [:]
    var motion: BodyMotion?

    var body: some View {
        // The drawings have empty margins. They overlap here and reach past the page, so that the figures get the room.
        HStack(spacing: -56) {
            BodyView(side: .front, lit: lit, outlined: outlined, colours: colours, motion: motion)
            BodyView(side: .back, lit: lit, outlined: outlined, colours: colours, motion: motion)
        }
        .frame(height: 330)
        .padding(.horizontal, -40)
        .padding(.top, -16)
        .padding(.bottom, -23)
    }
}

#Preview {
    BodyPair(lit: [.lats, .upperChest], outlined: [.outerQuad])
        .padding()
        .background(Theme.background)
}
