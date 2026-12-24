import Foundation

/// One thing done on the Watch, sent to the phone. Plain values, encoded as JSON.
public struct WatchCommand: Codable, Equatable, Identifiable, Sendable {
    /// Lets the phone say which commands it has applied, and ignore one sent twice.
    public let id: UUID
    public let workoutID: UUID
    /// When it was done on the Watch.
    public let madeAt: Date
    public let action: Action

    public init(id: UUID, workoutID: UUID, madeAt: Date, action: Action) {
        self.id = id
        self.workoutID = workoutID
        self.madeAt = madeAt
        self.action = action
    }

    public enum Action: Codable, Equatable, Sendable {
        /// Tick a set. `valuesChangedAt` is when the numbers were last changed on the Watch,
        /// or nil if they were only shown.
        case tick(setID: UUID, values: SetValues, valuesChangedAt: Date?)
        /// Change a set's numbers.
        case edit(setID: UUID, values: SetValues)
        /// Move the end of the rest that began after ticking `setID`. An absolute time, so twice is harmless.
        case setRestEnd(setID: UUID, endsAt: Date)
        /// End the rest that began after ticking `setID`.
        case skipRest(setID: UUID)
    }
}
