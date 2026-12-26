import Foundation
import SwiftData

/// Applies plans from Muse, and undoes them. Nothing is previewed first, so Undo must always be right.
///
/// The plan is in the database and what is remembered about it in `MuseMemory`, and the two can't be saved
/// together. So everything goes through `carryOut`: it writes the whole step down first, then changes the plan,
/// then records the result. If the app is closed in between, `settleCutOff` either finishes that step or drops it.
@MainActor
public enum MusePlanUpdater {
    // MARK: Steps

    /// Finishes or drops a step that was cut off because the app was closed half way. Does nothing when none was.
    /// Call it at launch, before anything can be edited: it tells from the plan whether the step reached the store,
    /// and an edit made before it is called would look like the step. It works during an unfinished workout too.
    ///
    /// If it fails, the step stays written down and the next call tries again.
    public static func settleCutOff(in context: ModelContext, memory: MuseMemory) throws {
        guard let step = memory.unfinishedUpdate else { return }
        guard let planBefore = step.planBefore else {
            return try finish(step, in: context, memory: memory)
        }
        if try PlanPicture.take(in: context).withoutWorkouts == planBefore.withoutWorkouts {
            memory.unfinishedUpdate = nil   // it never happened, and nothing was recorded
        } else {
            try finish(step, in: context, memory: memory)
        }
    }

    /// Takes one step: `change` saves the plan once or not at all, and `record` is all there is to remember after it.
    /// If `change` fails, nothing is recorded.
    private static func carryOut(
        _ record: MuseRecord, planBefore: PlanPicture? = nil, needsPictureAfter: Bool = false,
        in context: ModelContext, memory: MuseMemory, change: () throws -> Void = {}
    ) throws {
        let step = MuseStep(planBefore: planBefore, needsPictureAfter: needsPictureAfter, record: record)
        memory.unfinishedUpdate = step
        do {
            try change()
        } catch {
            memory.unfinishedUpdate = nil
            throw error
        }
        try finish(step, in: context, memory: memory)
    }

    /// Records a step whose change is in the store. The step holds complete values, so doing this again is harmless.
    private static func finish(_ step: MuseStep, in context: ModelContext, memory: MuseMemory) throws {
        var record = step.record
        if step.needsPictureAfter { record.lastUpdate?.after = try PlanPicture.take(in: context) }
        memory.record = record
        memory.unfinishedUpdate = nil
    }

    /// The plan as it is now, with edits still waiting saved, so that a failing step can't lose them.
    private static func savedPlan(in context: ModelContext) throws -> PlanPicture {
        if context.hasChanges { try context.save() }
        return try PlanPicture.take(in: context)
    }

    // MARK: Applying

    /// Whether a plan may be applied: not while a workout is unfinished.
    public static func canApply(in context: ModelContext) throws -> Bool {
        try context.fetchCount(FetchDescriptor<Workout>(predicate: #Predicate { $0.finishedAt == nil })) == 0
    }

    /// Applies the plans that weren't handled before, oldest first, as one update with one Undo.
    /// Applies nothing while a workout is unfinished. A plan that can't be used is refused and the next one goes on.
    ///
    /// Any other error (such as a failing save) stops and is thrown; that plan and the ones after it stay unhandled.
    /// What was applied before it can be undone. The rest becomes an update of its own next time, because the
    /// plan may have been edited by then.
    public static func apply(_ plans: [WaitingPlan], in context: ModelContext, memory: MuseMemory) throws {
        try settleCutOff(in: context, memory: memory)
        guard try canApply(in: context) else { return }

        let oldestFirst = plans.enumerated()
            .sorted { ($0.element.receivedAt, $0.offset) < ($1.element.receivedAt, $1.offset) }
            .map(\.element)
        var batch = Batch(earlierQuestion: memory.removalQuestion, earlierProblem: memory.problem)
        for plan in oldestFirst where !memory.handledReceipts.contains(plan.receipt) {
            try handle(plan, batch: &batch, in: context, memory: memory)
        }
        if !plans.isEmpty { memory.batchHasChangedPlan = false }
    }

    /// What one call of `apply` keeps between its plans.
    private struct Batch {
        /// Open before this call. A question or problem from this call's own plans is treated differently.
        var earlierQuestion: RemovalQuestion?
        var earlierProblem: PlanProblem?
        /// Whether `lastUpdate` is from this call, so the next plan joins it.
        var hasUpdate = false
    }

    private static func handle(
        _ plan: WaitingPlan, batch: inout Batch, in context: ModelContext, memory: MuseMemory
    ) throws {
        var record = memory.record
        record.handledReceipts.append(plan.receipt)

        let read: (plan: MusePlan, source: ImportSource)
        let preview: PlanImportPreview
        do {
            read = try MusePlan.read(plan.json)
            preview = try PlanImporter.preview(read.plan.file, source: read.source, context: context)
        } catch let error as ImportError {
            record.refuse(plan, error)
            return try carryOut(record, in: context, memory: memory)
        }

        let hasChanges = preview.hasChanges(removingMissing: false)
        let removals = try days(named: read.plan.removeDays, in: context).map(\.name)
        if hasChanges {
            record.report(plan.receipt, .applied)
        } else if removals.isEmpty {
            record.report(plan.receipt, .unchanged)
        }
        record.closeQuestion(replacedBy: read.plan, asksAgain: !removals.isEmpty, earlier: batch.earlierQuestion)
        batch.earlierQuestion = nil
        if !removals.isEmpty {
            record.removalQuestion = RemovalQuestion(
                days: removals, receipt: plan.receipt, isWholePlan: !hasChanges, receivedAt: plan.receivedAt)
            record.lineIsSeen = false
        }
        // Muse has sent something usable since, so the old problem no longer matters.
        if hasChanges || !removals.isEmpty, record.problem == batch.earlierProblem { record.problem = nil }

        guard hasChanges else { return try carryOut(record, in: context, memory: memory) }

        let planBefore = try savedPlan(in: context)
        var update = (batch.hasUpdate ? record.lastUpdate : nil) ?? MusePlanUpdate(receivedAt: plan.receivedAt, plan: planBefore)
        update.add(preview)
        update.add(receipt: plan.receipt, receivedAt: plan.receivedAt)
        record.lastUpdate = update
        record.lineIsSeen = false
        record.batchHasChangedPlan = true
        record.problem?.planWasChanged = true   // if there still is one, it is from this batch
        try carryOut(record, planBefore: planBefore, needsPictureAfter: true, in: context, memory: memory) {
            try PlanImporter.apply(read.plan.file, source: read.source, removingMissingDays: false, context: context)
        }
        batch.hasUpdate = true
    }

    /// The phone's days with these names, in plan order.
    private static func days(named names: [String], in context: ModelContext) throws -> [PlanDay] {
        let keys = Set(names.map(NameKey.key))
        guard !keys.isEmpty else { return [] }
        return PlanImporter.inPlanOrder(try context.fetch(FetchDescriptor<PlanDay>()))
            .filter { keys.contains(NameKey.key($0.name)) }
    }

    // MARK: Removing days

    /// Answers the open question. Removing belongs to the update the question came with, so one Undo reverses both;
    /// when the plan contained only removals, it becomes an update of its own.
    public static func answerRemoval(remove: Bool, in context: ModelContext, memory: MuseMemory) throws {
        try settleCutOff(in: context, memory: memory)
        var record = memory.record
        guard let question = record.removalQuestion else { return }
        record.removalQuestion = nil
        if question.isWholePlan {
            let kept = question.days.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
            record.report(question.receipt, .applied, remove ? "" : "The user kept \(kept).")
        }

        let days = remove ? try days(named: question.days, in: context) : []
        // Nothing to change: kept, or the user already deleted them.
        guard !days.isEmpty else { return try carryOut(record, in: context, memory: memory) }

        let planBefore = try savedPlan(in: context)
        let workouts = try context.fetch(FetchDescriptor<Workout>())
        var update = (question.isWholePlan ? nil : record.lastUpdate)
            ?? MusePlanUpdate(receivedAt: question.receivedAt, plan: planBefore)
        for day in days { update.addChanges(to: day.name, lines: ["Day removed"]) }
        update.add(receipt: question.receipt, receivedAt: question.receivedAt)
        // Only the removed days are taken out, so edits made by hand since the update still count as such.
        let removedIDs = Set(days.map(\.id))
        update.after.days.removeAll { removedIDs.contains($0.id) }
        record.lastUpdate = update
        record.problem?.planWasChanged = true   // the question may have come together with it
        try carryOut(record, planBefore: planBefore, in: context, memory: memory) {
            try PlanEditor.saveOrRollback(in: context) {
                for day in days { PlanEditor.removeDay(day, workouts: workouts, in: context) }
            }
        }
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
        try settleCutOff(in: context, memory: memory)
        var record = memory.record
        guard let update = record.lastUpdate else { return }
        for receipt in update.receipts { record.report(receipt, .undone) }
        // An open question goes too, and a plan that contained nothing else has no other result.
        if let question = record.removalQuestion, question.isWholePlan { record.report(question.receipt, .undone) }
        record.removalQuestion = nil
        record.lastUpdate = nil
        try carryOut(record, planBefore: try savedPlan(in: context), in: context, memory: memory) {
            try update.before.restore(in: context)
        }
    }
}

// MARK: Recording

private extension MuseRecord {
    mutating func report(_ receipt: String, _ status: PlanResult.Status, _ detail: String = "") {
        unreported.append(PlanResult(receipt: receipt, status: status, detail: detail))
    }

    mutating func refuse(_ plan: WaitingPlan, _ error: ImportError) {
        // The reason first, for the user; the field helps Muse find it. No quote from the plan.
        let reason = error.field.map { "\(error.reason) (\($0))" } ?? error.reason
        problem = PlanProblem(receivedAt: plan.receivedAt, reason: reason, planWasChanged: batchHasChangedPlan)
        lineIsSeen = false
        report(plan.receipt, .rejected, reason)
    }

    /// Closes the open question when a newer plan replaces it: always the one from before this batch (`earlier`),
    /// and one from this batch when the plan asks its own question or contains all its days.
    mutating func closeQuestion(replacedBy plan: MusePlan, asksAgain: Bool, earlier: RemovalQuestion?) {
        guard var question = removalQuestion else { return }
        let planDays = Set(plan.file.planDays.map { NameKey.key($0.name) })
        let isReplaced = question == earlier || asksAgain
        question.days.removeAll { planDays.contains(NameKey.key($0)) }
        guard isReplaced || question.days.isEmpty else {
            removalQuestion = question
            return
        }
        if question.isWholePlan { report(question.receipt, .rejected, "Replaced by a newer plan") }
        removalQuestion = nil
    }
}

// MARK: Collecting what changed

/// Several plans can be collected in one update; the same line isn't listed twice for a day.
private extension MusePlanUpdate {
    /// An update that hasn't changed `plan` yet.
    init(receivedAt: Date, plan: PlanPicture) {
        self.init(
            receivedAt: receivedAt, receipts: [], addedDays: [], changedDays: [], unchangedDays: [],
            libraryLines: [], before: plan, after: plan)
    }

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
