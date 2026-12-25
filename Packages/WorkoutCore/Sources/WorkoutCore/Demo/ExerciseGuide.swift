import Foundation

/// The demo video and tips for one exercise, as written in `data/exercise-guides.json`.
public struct ExerciseGuide: Decodable, Equatable, Sendable {
    public let exercise: String
    public let youtubeVideoID: String?
    public let doTips: [String]
    public let avoidTips: [String]

    private enum CodingKeys: String, CodingKey {
        case exercise, youtubeVideoID
        case doTips = "do"
        case avoidTips = "avoid"
    }
}

/// All the exercise guides, looked up by exercise name.
public struct ExerciseGuideLibrary: Sendable {
    public static let empty = ExerciseGuideLibrary(guides: [])

    private let guidesByKey: [String: ExerciseGuide]

    public init(data: Data) throws {
        self.init(guides: try JSONDecoder().decode(GuideFile.self, from: data).guides)
    }

    private init(guides: [ExerciseGuide]) {
        guidesByKey = Dictionary(guides.map { (NameKey.key($0.exercise), $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// The guide for this exercise, ignoring case and surrounding spaces.
    public func guide(for name: String) -> ExerciseGuide? {
        guidesByKey[NameKey.key(name)]
    }

    private struct GuideFile: Decodable {
        let guides: [ExerciseGuide]
    }
}
