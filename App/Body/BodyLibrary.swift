import CoreGraphics
import Foundation
import OSLog
import WorkoutCore

/// The bundled list of what each exercise trains, and the body drawing. Each is read once, when first needed.
enum BodyLibrary {
    /// Empty if the file is missing or broken: the names stored with each exercise are then used.
    static let targets: MuscleTargets = read("exercise-muscles", as: MuscleTargets.init(data:)) ?? .empty

    /// Nil if the file is missing or broken: no body is drawn then.
    static let drawing: BodyDrawing? = read("body-drawing", as: BodyDrawing.init(data:))

    /// What the exercise trains, in words. Nil when no muscle is known to be its target, so none is named by guess.
    @MainActor
    static func targetWords(for exercise: Exercise?) -> String? {
        guard let exercise, exercise.isAlive else { return nil }
        let target = targets.target(for: exercise)
        return target.parts.isEmpty ? nil : target.words
    }

    /// Lines already worked out. Few: one for each muscle a plan day trains.
    @MainActor private static var contours: [ContourKey: CGPath] = [:]

    private struct ContourKey: Hashable {
        let parts: Set<BodyPart>
        let side: BodySide
    }

    /// `BodyDrawing.contour`, worked out once for each muscle.
    @MainActor
    static func contour(of parts: Set<BodyPart>, on side: BodySide) -> CGPath? {
        let key = ContourKey(parts: parts, side: side)
        if let known = contours[key] { return known }
        let contour = drawing?.contour(of: parts, on: side)
        contours[key] = contour
        return contour
    }

    private static func read<Content>(_ name: String, as make: (Data) throws -> Content) -> Content? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json") else {
            Logger.workout.error("\(name, privacy: .public).json is missing from the app bundle")
            return nil
        }
        do {
            return try make(Data(contentsOf: url))
        } catch {
            Logger.workout.error("Reading \(name, privacy: .public).json failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }
}
