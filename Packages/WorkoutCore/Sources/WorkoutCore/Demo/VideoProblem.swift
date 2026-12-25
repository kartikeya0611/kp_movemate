/// Why a demo video can't play. The message is a sentence that can be shown to the user.
public enum VideoProblem: Equatable, Sendable {
    case needsInternet
    /// Removed, private, or not allowed to play outside YouTube.
    case unavailable
    case cantPlay

    /// Codes from the `onError` event of YouTube's IFrame Player API.
    public init(youTubeErrorCode: Int) {
        switch youTubeErrorCode {
        case 2, 100, 101, 150: self = .unavailable
        default: self = .cantPlay
        }
    }

    public var message: String {
        switch self {
        case .needsInternet: "This video needs internet."
        case .unavailable: "This video isn't available any more."
        case .cantPlay: "This video can't play right now."
        }
    }

    /// Whether trying the same video again could help.
    public var canRetry: Bool {
        self != .unavailable
    }
}
