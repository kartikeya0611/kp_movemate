import Foundation

/// What importing a history file would do, worded for the preview screen.
/// Nothing has been saved when you hold one of these.
public struct HistoryImportPreview: Equatable, Sendable {
    /// One workout from the file.
    public struct Row: Equatable, Sendable {
        /// `yyyy-MM-dd`, as written in the file.
        public var date: String
        public var title: String
        public var setCount: Int
        /// Where the workout is recorded as coming from, like `movemate` (`museImport` when the file's source is unknown).
        public var source: String

        public init(date: String, title: String, setCount: Int, source: String) {
            self.date = date
            self.title = title
            self.setCount = setCount
            self.source = source
        }
    }

    /// Workouts that would be added, in file order.
    public var willAdd: [Row]
    /// Workouts already on the phone (same day at noon, same title ignoring case, spaces and dash style).
    public var alreadyImported: [Row]
    /// Workouts left out, with the reason, like `"Pull on 2026-03-02 appears twice in this file"`.
    public var skipped: [String]
    /// Names of exercises the import would create, so a typo in the file is visible before it lands.
    public var newExercises: [String]
    /// Workouts that would be added on a day the phone already has a different workout,
    /// like `"You also logged Pull on 2 Mar in the app"` or, for an imported one,
    /// `"You already have Pull on 2 Mar"`. Both are kept.
    public var sameDayNotes: [String]

    public init(
        willAdd: [Row], alreadyImported: [Row], skipped: [String], newExercises: [String], sameDayNotes: [String]
    ) {
        self.willAdd = willAdd
        self.alreadyImported = alreadyImported
        self.skipped = skipped
        self.newExercises = newExercises
        self.sameDayNotes = sameDayNotes
    }

    /// Whether importing would add anything.
    public var hasChanges: Bool { !willAdd.isEmpty }
}

/// What a history import added, kept so the import can be undone.
public struct ImportReceipt: Equatable, Sendable {
    /// The workouts the import created.
    public var workoutIDs: [UUID]
    /// The exercises the import created (library entries that didn't exist before).
    public var createdExerciseIDs: [UUID]
    /// A short line for the confirmation and the Undo row, like `"3 workouts added, 1 new exercise"`.
    public var summary: String
}
