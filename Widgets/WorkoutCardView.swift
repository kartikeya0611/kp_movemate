import SwiftUI
import WidgetKit
import WorkoutCore

/// The card: the countdown of a rest or a walk, what just ended, and what comes next.
struct WorkoutCardView: View {
    let card: WorkoutCard
    /// True once the rest has run out without the app updating the card.
    let isStale: Bool

    @Environment(\.activityFamily) private var family

    var body: some View {
        Group {
            if family == .small {
                WatchCard(card: card, isStale: isStale)
            } else {
                LockScreenCard(card: card, isStale: isStale)
            }
        }
        .foregroundStyle(.white)
    }
}

/// The time at the left, what comes next beside it, Skip at the right, and along the bottom edge a thin line that
/// fills while a countdown runs.
private struct LockScreenCard: View {
    let card: WorkoutCard
    let isStale: Bool

    var body: some View {
        HStack(spacing: 14) {
            if let rest = card.rest {
                time(rest)
            }
            CardMessage(card: card, labelLines: 2)
            if card.canSkip, !isStale {
                SkipRestButton()
            }
        }
        .padding()
        .overlay(alignment: .bottom) {
            // Once the card is stale the countdown is over.
            if let rest = card.rest, !isStale {
                CountdownLine(rest: rest)
            }
        }
        .fontWidth(.condensed)
        // The system gives the card 160 points at most: larger text would be cut off.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// A countdown takes all the width it gets. Hidden digits as long as its longest reading give it just that,
    /// and the message gets the rest.
    private func time(_ rest: WorkoutCard.Rest) -> some View {
        let seconds = rest.interval.upperBound.timeIntervalSince(rest.interval.lowerBound)
        let longest = seconds >= 3600 ? "0:00:00" : seconds >= 600 ? "00:00" : "0:00"
        return Text(longest)
            .lineLimit(1)
            .hidden()
            .overlay { RestCountdown(rest: rest) }
            .font(.largeTitle.bold().monospacedDigit())
            .fixedSize()
            .layoutPriority(1)
    }
}

/// Fills by itself from the start of the countdown to its end: the card gets no update for it.
private struct CountdownLine: View {
    let rest: WorkoutCard.Rest

    var body: some View {
        // A date-based progress view takes no custom style, and has labels of its own unless they are empty.
        ProgressView(timerInterval: rest.interval, countsDown: false) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.linear)
        .tint(Theme.accent)
        // The time above says the same.
        .accessibilityHidden(true)
    }
}

/// The same content for the Watch's Smart Stack, which gives it as little as 152 × 69.5 points (40 mm).
/// The space never grows, so the text sizes are fixed: the tallest state needs 65 points.
private struct WatchCard: View {
    let card: WorkoutCard
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let rest = card.rest {
                HStack(spacing: 6) {
                    RestCountdown(rest: rest)
                        .font(.system(size: 23, weight: .bold).monospacedDigit())
                    if card.canSkip, !isStale {
                        SkipRestButton(fontSize: 13, height: 28, sidePadding: 11, shape: AnyShape(.capsule))
                    }
                }
            }
            CardMessage(
                card: card, headingFont: .system(size: 15, weight: .bold), nextFont: .system(size: 11),
                valuesFont: .system(size: 13, weight: .semibold), labelFont: .system(size: 11)
            )
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }
}

/// The time left, "1:24". It counts down by itself and stops at 0:00.
struct RestCountdown: View {
    let rest: WorkoutCard.Rest

    var body: some View {
        // It takes all the width it gets, so the digits are kept to the left.
        Text(timerInterval: rest.interval, countsDown: true)
            .multilineTextAlignment(.leading)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// What to do next, or that everything is done. Above it goes what just ended ("Rest over"), if anything,
/// or else "Next" when no countdown is above. VoiceOver reads it in that order.
struct CardMessage: View {
    let card: WorkoutCard
    /// Nil for the Lock Screen's size, which follows the text size.
    var headingFont: Font?
    var nextFont = Font.caption
    var valuesFont = Font.headline
    var labelFont = Font.subheadline
    /// Beside the Lock Screen's countdown a long exercise name needs a second line.
    var labelLines = 1

    @ScaledMetric(relativeTo: .title2) private var headingSize = 23.0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let heading = card.heading {
                Text(heading)
                    .font(headingFont ?? .system(size: headingSize, weight: .bold))
                    .foregroundStyle(Theme.accent)
            }
            switch card.message {
            case .next(let values, let label):
                if card.rest == nil, card.heading == nil {
                    Text("Next")
                        .font(nextFont)
                        .foregroundStyle(Theme.secondaryText)
                }
                Text(values)
                    .font(valuesFont)
                Text(label)
                    .font(labelFont)
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(labelLines)
                    .fixedSize(horizontal: false, vertical: labelLines > 1)
            case .allDone:
                Text("All sets done")
                    .font(valuesFont)
            case .noExercises(let title):
                Text(title)
                    .font(valuesFont)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Ends the rest without opening the app.
struct SkipRestButton: View {
    var fontSize: CGFloat?
    var height: CGFloat = 44
    var sidePadding: CGFloat = 18
    var shape = AnyShape(.rect(cornerRadius: 44 / 3.5))

    var body: some View {
        Button(intent: SkipRestIntent()) {
            Text("Skip")
                .font(fontSize.map { .system(size: $0, weight: .semibold) } ?? .headline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Theme.onAccent)
                .padding(.horizontal, sidePadding)
                .frame(minHeight: height)
                .background(Theme.accent, in: shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Skip rest")
    }
}
