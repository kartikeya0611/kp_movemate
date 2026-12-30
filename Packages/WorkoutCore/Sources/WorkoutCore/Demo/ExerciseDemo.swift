import Foundation

/// What an exercise's demo sheet shows. A copy of plain values, so it stays usable if the exercise is deleted.
public struct ExerciseDemo: Identifiable, Equatable, Sendable {
    /// The exercise's own ID, to look up what is stored about it.
    public let exerciseID: UUID
    public let name: String
    public let equipment: String
    public let muscles: [String]
    public let doTips: [String]
    public let avoidTips: [String]
    public let isPerSide: Bool
    /// The YouTube video to play, or nil when there is none that is safe to use.
    public let videoID: String?

    public var id: String { name }

    /// Without a guide, the exercise's own form cues become the "do" tips.
    @MainActor
    public init(exercise: Exercise, library: ExerciseGuideLibrary) {
        let guide = library.guide(for: exercise.name)
        exerciseID = exercise.id
        name = exercise.name
        equipment = exercise.equipment
        muscles = exercise.primaryMuscles
        doTips = (guide?.doTips ?? exercise.formCues).compactMap(PlanSummary.displayNotes)
        avoidTips = (guide?.avoidTips ?? []).compactMap(PlanSummary.displayNotes)
        isPerSide = WorkoutSession.isPerSide(exercise)
        // The ID is placed in a web page, so anything but a well-formed one is dropped.
        videoID = guide?.youtubeVideoID.flatMap { $0.wholeMatch(of: /[A-Za-z0-9_-]{11}/) == nil ? nil : $0 }
    }

    /// A YouTube search for the exercise's name.
    public var searchURL: URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.youtube.com"
        components.path = "/results"
        components.queryItems = [URLQueryItem(name: "search_query", value: name)]
        // YouTube reads a bare "+" as a space, and URLComponents leaves it as it is.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url!
    }
}
