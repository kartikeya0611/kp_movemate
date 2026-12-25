import Foundation

/// A plan from Muse as the inbox hands it over.
public struct WaitingPlan: Codable, Sendable, Equatable {
    public let receipt: String
    public let receivedAt: Date
    public let json: String

    public init(receipt: String, receivedAt: Date, json: String) {
        self.receipt = receipt
        self.receivedAt = receivedAt
        self.json = json
    }
}

/// What happened to a plan, to be told to the inbox.
public struct PlanResult: Codable, Sendable, Equatable {
    public enum Status: String, Codable, Sendable {
        case applied, unchanged, rejected, undone
    }

    public let receipt: String
    public let status: Status
    /// A short reason Muse can read. Empty when there is nothing to add.
    public let detail: String

    public init(receipt: String, status: Status, detail: String = "") {
        self.receipt = receipt
        self.status = status
        self.detail = detail
    }
}

/// What one update from Muse changed, and the plan before and after it. It can cover several plans.
public struct MusePlanUpdate: Codable, Equatable, Sendable {
    /// When the newest of its plans reached the inbox.
    public var receivedAt: Date
    /// The plans that changed something.
    public var receipts: [String]
    public var addedDays: [PlanImportPreview.Day]
    public var changedDays: [PlanImportPreview.Day]
    public var unchangedDays: [String]
    public var libraryLines: [String]
    public var before: PlanPicture
    public var after: PlanPicture

    public init(
        receivedAt: Date, receipts: [String], addedDays: [PlanImportPreview.Day],
        changedDays: [PlanImportPreview.Day], unchangedDays: [String], libraryLines: [String],
        before: PlanPicture, after: PlanPicture
    ) {
        self.receivedAt = receivedAt
        self.receipts = receipts
        self.addedDays = addedDays
        self.changedDays = changedDays
        self.unchangedDays = unchangedDays
        self.libraryLines = libraryLines
        self.before = before
        self.after = after
    }
}

/// Days Muse suggests removing, waiting for the user's answer.
public struct RemovalQuestion: Codable, Equatable, Sendable {
    /// The names as the phone spells them.
    public var days: [String]
    public var receipt: String
    /// True when the plan changed nothing else, so its result is only known once this is answered.
    public var isWholePlan: Bool
    public var receivedAt: Date

    public init(days: [String], receipt: String, isWholePlan: Bool, receivedAt: Date) {
        self.days = days
        self.receipt = receipt
        self.isWholePlan = isWholePlan
        self.receivedAt = receivedAt
    }
}

/// A plan from Muse that couldn't be used, and why.
public struct PlanProblem: Codable, Equatable, Sendable {
    public var receivedAt: Date
    public var reason: String

    public init(receivedAt: Date, reason: String) {
        self.receivedAt = receivedAt
        self.reason = reason
    }
}

/// What the app remembers about plans from Muse, kept in `UserDefaults` like `ImportUndo`, so the database
/// schema stays as it is. Nothing is cached, so every instance with the same defaults agrees.
/// A stored value that can't be read any more counts as absent.
@MainActor
public final class MuseMemory {
    enum Key: String, CaseIterable {
        case lastUpdate = "museLastUpdate"
        case unfinishedUpdate = "museUnfinishedUpdate"
        case removalQuestion = "museRemovalQuestion"
        case problem = "musePlanProblem"
        case lineIsSeen = "musePlanLineIsSeen"
        case handledReceipts = "museHandledReceipts"
        case unreported = "museUnreportedResults"
    }

    private static let receiptsKept = 50

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The update that can be undone.
    public var lastUpdate: MusePlanUpdate? {
        get { value(.lastUpdate) }
        set { set(newValue, .lastUpdate) }
    }

    /// The update being made: set before the first change and cleared after the last. Still being here later
    /// means the app was closed half way, and its `before` is the plan to go back to.
    public var unfinishedUpdate: MusePlanUpdate? {
        get { value(.unfinishedUpdate) }
        set { set(newValue, .unfinishedUpdate) }
    }

    public var removalQuestion: RemovalQuestion? {
        get { value(.removalQuestion) }
        set { set(newValue, .removalQuestion) }
    }

    /// The last plan that couldn't be used, until a later one is.
    public var problem: PlanProblem? {
        get { value(.problem) }
        set { set(newValue, .problem) }
    }

    /// Whether the user has opened what the Plan tab's line is about. False again for everything new.
    public var lineIsSeen: Bool {
        get { defaults.bool(forKey: Key.lineIsSeen.rawValue) }
        set { defaults.set(newValue, forKey: Key.lineIsSeen.rawValue) }
    }

    /// Plans that are never used again, oldest first. Only the latest 50 are kept; the inbox keeps 20.
    public var handledReceipts: [String] {
        get { value(.handledReceipts) ?? [] }
        set { set(Array(newValue.suffix(Self.receiptsKept)), .handledReceipts) }
    }

    /// Results the inbox hasn't been told yet, oldest first. A receipt can be in it twice (applied, then undone).
    public var unreported: [PlanResult] {
        get { value(.unreported) ?? [] }
        set { set(newValue, .unreported) }
    }

    /// The user has chosen a plan of their own, so an old Undo must not wipe it. This also forgets an update
    /// that was cut off, whose `before` would do the same.
    public func forgetUpdate() {
        unfinishedUpdate = nil
        lastUpdate = nil
    }

    // MARK: Storing

    private func value<Value: Decodable>(_ key: Key) -> Value? {
        guard let data = defaults.data(forKey: key.rawValue) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private func set<Value: Encodable>(_ value: Value?, _ key: Key) {
        if let value, let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key.rawValue)
        } else {
            defaults.removeObject(forKey: key.rawValue)
        }
    }
}
