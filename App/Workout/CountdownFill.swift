import SwiftUI

/// The background of a countdown bar, filling from the left as time passes.
///
/// It moves only when `share` does (the bar's half-second tick), so it needs no timer of its own. Give it a new
/// identity for a new countdown, or it slides back from where the old one was.
struct CountdownFill: View {
    /// From 0, nothing filled, to 1.
    let share: Double
    /// Whether it slides between ticks or steps with them. A walk steps: over many minutes a tick moves it too
    /// little to see, and sliding would redraw the screen the whole time.
    let glides: Bool

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// False from leaving the app until the first tick after coming back, so that tick jumps to the right share
    /// instead of sliding there.
    @State private var followsTicks = true

    var body: some View {
        Theme.control
            .overlay {
                Theme.countdownFill
                    .scaleEffect(x: share, y: 1, anchor: .leading)
                    .animation(glides && followsTicks && !reduceMotion ? .linear(duration: 0.5) : nil, value: share)
            }
            .onChange(of: share) {
                followsTicks = scenePhase == .active
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { followsTicks = false }
            }
    }
}

/// The frame the rest and walk bars share: the full width at the bottom edge, the time and its words at the left,
/// buttons at the right (below them at accessibility sizes), over the fill. Once finished it is all orange.
struct CountdownBar<Reading: View, Buttons: View>: View {
    let share: Double
    let isFinished: Bool
    /// When this countdown started: a new one fills from nothing.
    let startedAt: Date
    /// See `CountdownFill`.
    let glides: Bool
    @ViewBuilder let reading: Reading
    @ViewBuilder let buttons: Buttons

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 0) {
                reading
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                buttons
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .foregroundStyle(isFinished ? Theme.onAccent : .white)
        .background {
            ZStack {
                CountdownFill(share: share, glides: glides)
                    .id(startedAt)
                    .transition(.identity)
                Theme.accent
                    .opacity(isFinished ? 1 : 0)
            }
            // Down to the screen's edge, but not under the keyboard.
            .ignoresSafeArea(.container, edges: .bottom)
        }
        .animation(.easeOut(duration: 0.2), value: isFinished)
    }
}

/// A button on a countdown bar: easy to hit mid-workout without aiming.
struct CountdownButton: View {
    let title: LocalizedStringKey
    /// The main one is orange.
    var isMain = false
    var isFinished: Bool
    var minWidth: CGFloat = 62
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 6)
                .frame(minWidth: minWidth, maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, minHeight: 54)
                .foregroundStyle(isFinished || isMain ? Theme.onAccent : .white)
                .background(background, in: .rect(cornerRadius: 12))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var background: Color {
        if isFinished { return Theme.onAccent.opacity(0.12) }
        return isMain ? Theme.accent : Theme.background
    }
}

/// The large time on a countdown bar, readable from the floor. It still follows the text size.
struct CountdownTimeStyle: ViewModifier {
    @ScaledMetric(relativeTo: .largeTitle) private var size = 48

    func body(content: Content) -> some View {
        content
            .font(.system(size: size, weight: .bold).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

/// The words under the time: what's next, or the exercise. Cut short only below the accessibility sizes.
struct CountdownWordsStyle: ViewModifier {
    let isFinished: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content
            .font(.footnote.weight(.semibold))
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
            .foregroundStyle(isFinished ? Theme.onAccent : Theme.bright)
    }
}

#Preview {
    VStack {
        ForEach([0, 0.5, 0.95], id: \.self) { share in
            CountdownBar(share: share, isFinished: false, startedAt: .now, glides: true) {
                Text("1:24").modifier(CountdownTimeStyle())
                Text("Rest, then Set 3 · Lat Pulldown").modifier(CountdownWordsStyle(isFinished: false))
            } buttons: {
                CountdownButton(title: "−15s", isFinished: false) {}
                CountdownButton(title: "Skip", isMain: true, isFinished: false) {}
                CountdownButton(title: "+15s", isFinished: false) {}
            }
        }
    }
    .fontWidth(.condensed)
    .preferredColorScheme(.dark)
}
