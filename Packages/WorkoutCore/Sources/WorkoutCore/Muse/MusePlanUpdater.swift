import Foundation
import SwiftData

/// Applies plans from Muse, and undoes them. Nothing is previewed first, so what is needed to go back is
/// written to `MuseMemory` before the plan is touched.
///
/// The database and the memory can't be saved in one step, so the steps are ordered so that the app can be
/// closed between any two of them: doing the same plan again ends the same way.
@MainActor
public enum MusePlanUpdater {
    /// Whether a plan may be applied: not while a workout is unfinished.
    public static func canApply(in context: ModelContext) throws -> Bool {
        try context.fetchCount(FetchDescriptor<Workout>(predicate: #Predicate { $0.finishedAt == nil })) == 0
    }

    // MARK: Applying

    /// Applies the plans that weren't handled before, oldest first, as one update with one Undo.
    /// Does nothing while a workout is unfinished. A plan that can't be used is refused and the next one goes on.
    ///
    /// Any other error (such as a failing save) stops and is thrown; that plan and the ones after it stay unhandled.
    /// What was applied before it can be undone, and trying again continues the same update.
    ///
    /// Call it with no plans too: it finishes an update that was cut off.
    public static func apply(_ plans: [WaitingPlan], in context: ModelContext, memory: MuseMemory) throws {
        guard try canApply(in: context) else { return }
        // A failed import rolls back everything unsaved, so save pending edits first.
        if context.hasChanges { try context.save() }

        let oldestFirst = plans.enumerated()
            .sorted { ($0.element.receivedAt, $0.offset) < ($1.element.receivedAt, $1.offset) }
            .map(\.element)
        var batch = Batch(earlierQuestion: memory.removalQuestion, earlierProblem: memory.problem)
        do {
            for plan in oldestFirst where !memory.handledReceipts.contains(plan.receipt) {
                try handle(plan, batch: &batch, in: context, memory: memory)
            }
        } catch {
            // Kept as unfinished as well, so the next try still knows where the update began.
            if let update = memory.unfinishedUpdate { try? record(update, in: context, memory: memory) }
            throw error
        }
        if let update = memory.unfinishedUpdate {
            try record(update, in: context, memory: memory)
            memory.unfinishedUpdate = nil
        }
    }

    /// What was open before this call. A question or problem from this call's own plans is treated differently.
    private struct Batch {
        var earlierQuestion: RemovalQuestion?
        var earlierProblem: PlanProblem?
    }

    private static func handle(
        _ plan: WaitingPlan, batch: inout Batch, in context: ModelContext, memory: MuseMemory
    ) throws {
        let read: (plan: MusePlan, source: ImportSource)
        let preview: PlanImportPreview
        do {
            read = try MusePlan.read(plan.json)
            preview = try PlanImporter.preview(read.plan.file, source: read.source, context: context)
        } catch let error as ImportError {
            refuse(plan, error, memory: memory)
            return
        }

        // Cut off after the plan was applied but before it was handled: there is nothing left to change,
        // but the plan did change something.
        let wasCutOff = memory.unfinishedUpdate?.receipts.contains(plan.receipt) == true
        let hasChanges = preview.hasChanges(removingMissing: false)
        if hasChanges {
            try change(plan, read.plan.file, read.source, preview, in: context, memory: memory)
        }

        let removals = try daysToRemove(read.plan, in: context)
        let isWholePlan = !hasChanges && !wasCutOff
        if !isWholePlan {
            report(plan.receipt, .applied, memory: memory)
        } else if removals.isEmpty {
            report(plan.receipt, .unchanged, memory: memory)
        }
        updateQuestion(
            removals.isEmpty ? nil : RemovalQuestion(
                days: removals, receipt: plan.receipt, isWholePlan: isWholePlan, receivedAt: plan.receivedAt),
            after: read.plan, receipt: plan.receipt, batch: &batch, memory: memory)
        if !isWholePlan || !removals.isEmpty {
            // Muse has sent something usable since, so the old problem no longer matters.
            if let problem = batch.earlierProblem, memory.problem == problem { memory.problem = nil }
        }
        markHandled(plan.receipt, memory: memory)
    }

    /// Notes what the plan will change, then changes it. On failure the note is as before.
    private static func change(
        _ plan: WaitingPlan, _ file: PlanFile, _ source: ImportSource, _ preview: PlanImportPreview,
        in context: ModelContext, memory: MuseMemory
    ) throws {
        let previous = memory.unfinishedUpdate
        var update = try previous ?? newUpdate(receivedAt: plan.receivedAt, in: context)
        update.add(preview)
        update.add(receipt: plan.receipt, receivedAt: plan.receivedAt)
        memory.unfinishedUpdate = update
        do {
            try PlanImporter.apply(file, source: source, removingMissingDays: false, context: context)
        } catch {
            memory.unfinishedUpdate = previous
            throw error
        }
    }

    private static func refuse(_ plan: WaitingPlan, _ error: ImportError, memory: MuseMemory) {
        // The reason first, for the user; the field helps Muse find it. No quote from the plan.
        let reason = error.field.map { "\(error.reason) (\($0))" } ?? error.reason
        memory.problem = PlanProblem(receivedAt: plan.receivedAt, reason: reason)
        memory.lineIsSeen = false
        report(plan.receipt, .rejected, reason, memory: memory)
        markHandled(plan.receipt, memory: memory)
    }

    private static func newUpdate(receivedAt: Date, in context: ModelContext) throws -> MusePlanUpdate {
        let picture = try PlanPicture.take(in: context)
        return MusePlanUpdate(
            receivedAt: receivedAt, receipts: [], addedDays: [], changedDays: [], unchangedDays: [],
            libraryLines: [], before: picture, after: picture)
    }

    /// Makes `update` the one that can be undone, with the plan as it is now. An update that was cut off before
    /// it changed anything is dropped, so the earlier Undo stays.
    private static func record(_ update: MusePlanUpdate, in context: ModelContext, memory: MuseMemory) throws {
        var update = update
        update.after = try PlanPicture.take(in: context)
        guard update.after != update.before else { return }
        memory.lastUpdate = update
        memory.lineIsSeen = false
    }

    // MARK: Removing days

    /// The days on the phone that the plan wants gone, as the phone spells them.
    private static func daysToRemove(_ plan: MusePlan, in context: ModelContext) throws -> [String] {
        let keys = Set(plan.removeDays.map(NameKey.key))
        guard !keys.isEmpty else { return [] }
        return PlanImporter.inPlanOrder(try context.fetch(FetchDescriptor<PlanDay>()))
            .map(\.name)
            .filter { keys.contains(NameKey.key($0)) }
    }

    /// Puts up `new`, and closes the question that was open when a newer plan replaces it: always one from before
    /// this batch, and one from this batch when the plan brings its own question or contains all its days.
    private static func updateQuestion(
        _ new: RemovalQuestion?, after plan: MusePlan, receipt: String, batch: inout Batch, memory: MuseMemory
    ) {
        if var open = memory.removalQuestion, open.receipt != receipt {
            let planDays = Set(plan.file.planDays.map { NameKey.key($0.name) })
            open.days.removeAll { planDays.contains(NameKey.key($0)) }
            let isEarlier = memory.removalQuestion == batch.earlierQuestion
            if isEarlier || new != nil || open.days.isEmpty {
                if open.isWholePlan { report(open.receipt, .rejected, "Replaced by a newer plan", memory: memory) }
                memory.removalQuestion = nil
            } else {
                memory.removalQuestion = open
            }
        }
        batch.earlierQuestion = nil
        if let new {
            memory.removalQuestion = new
            memory.lineIsSeen = false
        }
    }

    /// Answers the open question. Removing belongs to the update the question came with, so one Undo reverses both;
    /// when the plan contained only removals, it becomes an update of its own.
    public static func answerRemoval(remove: Bool, in context: ModelContext, memory: MuseMemory) throws {
        guard let question = memory.removalQuestion else { return }
        if remove { try removeDays(of: question, in: context, memory: memory) }
        if question.isWholePlan {
            let kept = question.days.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
            report(question.receipt, .applied, remove ? "" : "The user kept \(kept).", memory: memory)
        }
        markHandled(question.receipt, memory: memory)
        memory.removalQuestion = nil
    }

    private static func removeDays(of question: RemovalQuestion, in context: ModelContext, memory: MuseMemory) throws {
        if context.hasChanges { try context.save() }
        let keys = Set(question.days.map(NameKey.key))
        let days = PlanImporter.inPlanOrder(try context.fetch(FetchDescriptor<PlanDay>()))
            .filter { keys.contains(NameKey.key($0.name)) }
        let workouts = try context.fetch(FetchDescriptor<Workout>())

        // An unfinished update means the app was closed half way, maybe while removing these same days.
        let previous = memory.unfinishedUpdate
        guard previous != nil || !days.isEmpty else { return }   // the user already deleted them
        let ownUpdate = question.isWholePlan ? nil : memory.lastUpdate
        var update = try previous ?? ownUpdate ?? newUpdate(receivedAt: question.receivedAt, in: context)
        for day in days { update.addChanges(to: day.name, lines: ["Day removed"]) }
        update.add(receipt: question.receipt, receivedAt: question.receivedAt)
        memory.unfinishedUpdate = update
        do {
            try PlanEditor.saveOrRollback(in: context) {
                for day in days { PlanEditor.removeDay(day, workouts: workouts, in: context) }
            }
        } catch {
            memory.unfinishedUpdate = previous
            throw error
        }
        let wasSeen = memory.lineIsSeen
        try record(update, in: context, memory: memory)
        memory.lineIsSeen = wasSeen   // the user is looking at it
        memory.unfinishedUpdate = nil
    }

    // MARK: Undo

    /// Whether the plan was edited by hand since the last update, so Undo would lose those edits too.
    public static func hasHandEdits(in context: ModelContext, memory: MuseMemory) throws -> Bool {
        guard let update = memory.lastUpdate else { return false }
        return try !update.after.hasSamePlan(as: PlanPicture.take(in: context))
    }

    /// Puts the plan and the library back as they were before the last update. Does nothing without one.
    /// If it fails, nothing has changed and it can be tried again.
    public static func undo(in context: ModelContext, memory: MuseMemory) throws {
        guard let update = memory.lastUpdate else { return }
        try update.before.restore(in: context)

        var receipts = update.receipts
        // Restoring also undid what a later update did before it was cut off. A plan of it that wasn't handled
        // yet is still waiting, and will be used as usual.
        let handled = memory.handledReceipts
        receipts += (memory.unfinishedUpdate?.receipts ?? []).filter { handled.contains($0) && !receipts.contains($0) }
        // An open question goes too, and its plan has no other result.
        if let question = memory.removalQuestion, question.isWholePlan, !receipts.contains(question.receipt) {
            receipts.append(question.receipt)
        }
        for receipt in receipts { report(receipt, .undone, memory: memory) }
        memory.removalQuestion = nil
        memory.unfinishedUpdate = nil
        memory.lastUpdate = nil
    }

    // MARK: Helpers

    /// Queues a result for the inbox. Repeating a step that was cut off doesn't queue it twice.
    private static func report(
        _ receipt: String, _ status: PlanResult.Status, _ detail: String = "", memory: MuseMemory
    ) {
        let result = PlanResult(receipt: receipt, status: status, detail: detail)
        if !memory.unreported.contains(result) { memory.unreported.append(result) }
    }

    private static func markHandled(_ receipt: String, memory: MuseMemory) {
        if !memory.handledReceipts.contains(receipt) { memory.handledReceipts.append(receipt) }
    }
}

// MARK: Collecting what changed

/// Adding the same thing twice changes nothing, because a plan that was cut off is gone through again.
private extension MusePlanUpdate {
    mutating func add(receipt: String, receivedAt: Date) {
        if !receipts.contains(receipt) { receipts.append(receipt) }
        self.receivedAt = max(self.receivedAt, receivedAt)
    }

    mutating func add(_ preview: PlanImportPreview) {
        for day in preview.addedDays where !isListed(day.name) {
            addedDays.append(day)
        }
        for day in preview.changedDays { addChanges(to: day.name, lines: day.lines) }
        for name in preview.unchangedDays where !isListed(name) && !unchangedDays.contains(name) {
            unchangedDays.append(name)
        }
        unchangedDays.removeAll(where: isListed)
        for line in preview.libraryLines where !libraryLines.contains(line) {
            libraryLines.append(line)
        }
    }

    /// A day has one entry, however many plans change it.
    mutating func addChanges(to name: String, lines: [String]) {
        if let index = addedDays.firstIndex(where: { $0.name == name }) {
            addedDays[index].lines += lines.filter { !addedDays[index].lines.contains($0) }
        } else if let index = changedDays.firstIndex(where: { $0.name == name }) {
            changedDays[index].lines += lines.filter { !changedDays[index].lines.contains($0) }
        } else {
            changedDays.append(.init(name: name, lines: lines))
        }
        unchangedDays.removeAll { $0 == name }
    }

    func isListed(_ name: String) -> Bool {
        addedDays.contains { $0.name == name } || changedDays.contains { $0.name == name }
    }
}
