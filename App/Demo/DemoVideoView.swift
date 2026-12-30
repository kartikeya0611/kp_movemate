import SwiftUI
import WorkoutCore

/// The video area of an exercise demo. YouTube's player exists only after a tap on "Play video", and is freed when
/// the video fails, the app goes to the background, this view goes away or it is scrolled out of sight while loading.
struct DemoVideoView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var phase = Phase.idle
    /// Counts the players made so far, so a late event from an earlier player can be told apart and ignored.
    @State private var attempt = 0

    let videoID: String
    /// Called on "Play video" and "Try again", so the screen can scroll the whole video into view:
    /// YouTube doesn't allow it to start off screen.
    var onPlay: () -> Void = {}

    private enum Phase: Equatable {
        case idle, loading, ready
        case failed(VideoProblem)
    }

    /// How long to wait for the player before deciding there is no usable connection.
    private static let loadingLimit = Duration.seconds(10)

    var body: some View {
        ZStack {
            // Holds the video's shape. The text states can grow taller than this at the largest text sizes.
            videoArea
            switch phase {
            case .idle: idle
            case .loading, .ready: player
            case let .failed(problem): failure(problem)
            }
        }
        .frame(maxWidth: .infinity)
        .background(Theme.control, in: .rect(cornerRadius: 14))
        // Stops when the player is ready or has failed, and when the view goes away.
        .task(id: phase == .loading ? attempt : nil) {
            guard phase == .loading else { return }
            let current = attempt
            do {
                try await Task.sleep(for: Self.loadingLimit)
            } catch {
                return // no longer loading
            }
            // The player may have become ready in the same instant; then it stays.
            if phase == .loading { fail(.needsInternet, attempt: current) }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background { phase = .idle }
        }
        // YouTube doesn't allow a video to start off screen, so scrolling away while it loads calls it off.
        // Only "no longer visible" matters here: the call made when the view first appears changes nothing.
        .onScrollVisibilityChange(threshold: 0.5) { isVisible in
            if !isVisible, phase == .loading { phase = .idle }
        }
        // The player loads its video once, so a different video starts over from the button.
        .onChange(of: videoID) { phase = .idle }
    }

    /// 16:9, but never under 200 points high, the least YouTube allows: on a narrow screen it is a little taller than 16:9.
    private var videoArea: some View {
        Color.clear
            .aspectRatio(16 / 9, contentMode: .fit)
            .frame(minHeight: 200)
    }

    private var idle: some View {
        VStack(spacing: 8) {
            // A round button with only the triangle; its name is still "Play video".
            Button(action: play) {
                Label("Play video", systemImage: "play.fill")
                    .labelStyle(.iconOnly)
                    .font(.title)
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: 64, height: 64)
                    .background(Theme.accent, in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            // The circle is a fixed size, so the triangle stops growing where it would fill it.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            Text("Needs internet")
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText)
        }
        .padding()
    }

    /// The same view while loading and when ready, so the player isn't made again in between.
    private var player: some View {
        let current = attempt
        return videoArea
            .overlay {
                ZStack {
                    // Behind the player: YouTube allows nothing on top of it.
                    if phase == .loading {
                        ProgressView()
                            .accessibilityLabel("Loading video")
                    }
                    YouTubePlayerView(
                        videoID: videoID,
                        onReady: { ready(attempt: current) },
                        onProblem: { fail($0, attempt: current) }
                    )
                    .id(current)
                }
            }
    }

    private func failure(_ problem: VideoProblem) -> some View {
        VStack(spacing: 8) {
            Text(problem.message)
                .font(.headline)
            Text("The tips below still work.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            if problem.canRetry {
                Button("Try again", systemImage: "arrow.clockwise", action: play)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .tint(Theme.accent)
            }
        }
        .multilineTextAlignment(.center)
        .padding()
    }

    private func play() {
        attempt += 1
        phase = .loading
        onPlay()
    }

    private func ready(attempt: Int) {
        guard attempt == self.attempt, phase == .loading else { return }
        phase = .ready
    }

    private func fail(_ problem: VideoProblem, attempt: Int) {
        guard attempt == self.attempt, phase == .loading || phase == .ready else { return }
        phase = .failed(problem)
        // VoiceOver doesn't notice by itself that the player was replaced by a message.
        AccessibilityNotification.Announcement(problem.message).post()
    }
}

#Preview {
    DemoVideoView(videoID: "EUIri47Epcg")
        .padding()
}
