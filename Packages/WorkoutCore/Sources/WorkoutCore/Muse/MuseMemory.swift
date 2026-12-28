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
    /// Whether a plan that came with this one changed the plan. Nil when that isn't known: stored by an older version.
    public var planWasChanged: Bool?

    public init(receivedAt: Date, reason: String, planWasChanged: Bool?) {
        self.receivedAt = receivedAt
        self.reason = reason
        self.planWasChanged = planWasChanged
    }
}

/// Everything the user and the inbox are told about plans from Muse.
struct MuseRecord: Codable, Equatable, Sendable {
    var lastUpdate: MusePlanUpdate?
    var removalQuestion: RemovalQuestion?
    var problem: PlanProblem?
    var lineIsSeen: Bool
    var handledReceipts: [String]
    var unreported: [PlanResult]
    /// `MuseMemory.batchHasChangedPlan`. Nil only in a step stored by an older version; that counts as true.
    var batchHasChangedPlan: Bool?
}

/// One step of `MusePlanUpdater`, written down before it is taken: how to tell whether it reached the store,
/// and all there is to remember once it has.
public struct MuseStep: Codable, Equatable, Sendable {
    /// The plan just before the step. Nil when the step doesn't change the plan.
    var planBefore: PlanPicture?
    /// Whether `record.lastUpdate.after` is still to be taken from the store. The rows a plan adds get
    /// their ids only when it is applied, so it can't be known before.
    var needsPictureAfter: Bool
    var record: MuseRecord
}

/// What the app remembers about plans from Muse and about syncing, kept in `UserDefaults` like `ImportUndo`, so the database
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
        case batchHasChangedPlan = "museBatchHasChangedPlan"
        case wasConnected = "museWasConnected"
        case isOn = "museIsOn"
        case lastSentAt = "museLastSentAt"
        // The older name, from when any failure counted as something unsent.
        case failingSince = "museUnsentSince"
        case unsentSince = "museChangesUnsentSince"
        case keyIsRefused = "museKeyIsRefused"
        case lastSentFingerprint = "museLastSentFingerprint"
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

    /// The step being taken: set before it changes anything and cleared when all of it is done. Still being
    /// here later means the app was closed half way; `MusePlanUpdater.settleCutOff` sorts that out.
    public var unfinishedUpdate: MuseStep? {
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

    /// Whether the plans being applied together have changed the plan so far. Still true later means that not all
    /// of them were handled, because the app was closed or a save failed, so the next ones belong to them.
    var batchHasChangedPlan: Bool {
        get { defaults.bool(forKey: Key.batchHasChangedPlan.rawValue) }
        set { defaults.set(newValue, forKey: Key.batchHasChangedPlan.rawValue) }
    }

    // MARK: Syncing

    // These are `MuseSync`'s and aren't part of the record. Switching off keeps them all.

    /// Whether an inbox was ever connected since the app was installed. See `connectionState`.
    public var wasConnected: Bool {
        get { defaults.bool(forKey: Key.wasConnected.rawValue) }
        set { defaults.set(newValue, forKey: Key.wasConnected.rawValue) }
    }

    /// Whether the user shares with Muse. While off, no request is made.
    public var isOn: Bool {
        get { defaults.bool(forKey: Key.isOn.rawValue) }
        set { defaults.set(newValue, forKey: Key.isOn.rawValue) }
    }

    /// When the inbox was last completely up to date.
    public var lastSentAt: Date? {
        get { value(.lastSentAt) }
        set { set(newValue, .lastSentAt) }
    }

    /// When the first sync since then failed. While it is set, syncing is tried again.
    public var failingSince: Date? {
        get { value(.failingSince) }
        set { set(newValue, .failingSince) }
    }

    /// Since when something is known to be unsent: a failed sync found that the inbox doesn't have everything, or
    /// there were results to report. Nil when only the connection fails.
    public var unsentSince: Date? {
        get { value(.unsentSince) }
        set { set(newValue, .unsentSince) }
    }

    /// Set when the inbox refuses the key; cleared by a sync that succeeds, or when the key is replaced.
    public var keyIsRefused: Bool {
        get { defaults.bool(forKey: Key.keyIsRefused.rawValue) }
        set { defaults.set(newValue, forKey: Key.keyIsRefused.rawValue) }
    }

    /// `ShareChecklist.overall` of what the inbox last confirmed it has. Nil when it lacks something.
    public var lastSentFingerprint: String? {
        get { value(.lastSentFingerprint) }
        set { set(newValue, .lastSentFingerprint) }
    }

    /// All of it except the unfinished step.
    var record: MuseRecord {
        get {
            MuseRecord(
                lastUpdate: lastUpdate, removalQuestion: removalQuestion, problem: problem, lineIsSeen: lineIsSeen,
                handledReceipts: handledReceipts, unreported: unreported, batchHasChangedPlan: batchHasChangedPlan)
        }
        set {
            lastUpdate = newValue.lastUpdate
            removalQuestion = newValue.removalQuestion
            problem = newValue.problem
            lineIsSeen = newValue.lineIsSeen
            handledReceipts = newValue.handledReceipts
            unreported = newValue.unreported
            batchHasChangedPlan = newValue.batchHasChangedPlan ?? true
        }
    }

    /// The user has chosen a plan of their own, so an old Undo must not wipe it. This also forgets a step
    /// that was cut off, which would bring one back.
    public func forgetUpdate() {
        unfinishedUpdate = nil
        lastUpdate = nil
    }

    /// The whole store was replaced by a backup, so nothing about earlier updates fits the plan any more. What was sent
    /// is compared afresh too. The connection, the plans already handled and the results not yet reported stay.
    public func forgetPlanUpdates() {
        forgetUpdate()
        removalQuestion = nil
        problem = nil
        batchHasChangedPlan = false
        lastSentFingerprint = nil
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
