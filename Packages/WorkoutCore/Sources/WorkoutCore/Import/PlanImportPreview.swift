import Foundation

/// What importing a plan file would change on the phone, worded for the preview screen.
/// Nothing has been saved when you hold one of these.
public struct PlanImportPreview: Equatable, Sendable {
    /// A day with the lines that describe it, like `"+ Cable Fly 3×10–12"`.
    public struct Day: Codable, Equatable, Sendable {
        public var name: String
        public var lines: [String]

        public init(name: String, lines: [String]) {
            self.name = name
            self.lines = lines
        }
    }

    /// A day on the phone that the file doesn't mention, and how many past workouts point at it.
    public struct MissingDay: Equatable, Sendable {
        public var name: String
        public var linkedWorkouts: Int

        public init(name: String, linkedWorkouts: Int) {
            self.name = name
            self.linkedWorkouts = linkedWorkouts
        }
    }

    /// Days the phone doesn't have yet.
    public var addedDays: [Day]
    /// Days the file changes, each with a line per difference.
    public var changedDays: [Day]
    /// Names of days that already match the file exactly.
    public var unchangedDays: [String]
    /// Days on the phone that aren't in the file. They are only removed if the user asks.
    public var missingDays: [MissingDay]
    /// Exercise library changes: `"New: Cable Fly"`, `"Lat Pulldown: rest 150→120 s"`.
    public var libraryLines: [String]
    /// Things in the file that are ignored, like `"Second 'Pull' in the file"`.
    public var skipped: [String]
    /// Set when exactly one day is added and one is missing, which usually means a rename.
    public var renameHint: String?
    /// The day names in their new order, or nil when the order doesn't change.
    public var dayOrder: [String]?

    public init(
        addedDays: [Day], changedDays: [Day], unchangedDays: [String], missingDays: [MissingDay],
        libraryLines: [String], skipped: [String], renameHint: String?, dayOrder: [String]?
    ) {
        self.addedDays = addedDays
        self.changedDays = changedDays
        self.unchangedDays = unchangedDays
        self.missingDays = missingDays
        self.libraryLines = libraryLines
        self.skipped = skipped
        self.renameHint = renameHint
        self.dayOrder = dayOrder
    }

    /// Whether importing would change anything. Missing days only count when they will be removed.
    public func hasChanges(removingMissing: Bool) -> Bool {
        !addedDays.isEmpty
            || !changedDays.isEmpty
            || !libraryLines.isEmpty
            || dayOrder != nil
            || (removingMissing && !missingDays.isEmpty)
    }
}
