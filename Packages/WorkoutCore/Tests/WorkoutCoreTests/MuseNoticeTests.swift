import Foundation
import Testing
@testable import WorkoutCore

struct MuseNoticeTests {
    private static let received = Date(timeIntervalSince1970: 1_780_000_000)
    private static let nothing = PlanPicture(days: [], exercises: [])

    private static func update(added: [String] = [], changed: [String] = [], library: [String] = []) -> MusePlanUpdate {
        MusePlanUpdate(
            receivedAt: received, receipts: ["a"], addedDays: added.map { .init(name: $0, lines: []) },
            changedDays: changed.map { .init(name: $0, lines: ["Order changed"]) }, unchangedDays: [],
            libraryLines: library, before: nothing, after: nothing)
    }

    private static func question(_ days: String...) -> RemovalQuestion {
        RemovalQuestion(days: days, receipt: "a", isWholePlan: false, receivedAt: received)
    }

    private func notice(
        isWaitingForWorkout: Bool = false, removalQuestion: RemovalQuestion? = nil, problem: PlanProblem? = nil,
        update: MusePlanUpdate? = nil, isSeen: Bool = false
    ) -> MuseNotice? {
        MuseNotice(
            isWaitingForWorkout: isWaitingForWorkout, removalQuestion: removalQuestion, problem: problem,
            update: update, isSeen: isSeen)
    }

    // MARK: Which one

    @Test func onlyTheMostImportantIsShown() {
        let question = Self.question("Upper")
        let problem = PlanProblem(receivedAt: Self.received, reason: "No days.", planWasChanged: false)
        let update = Self.update(changed: ["Pull"])

        #expect(notice(isWaitingForWorkout: true, removalQuestion: question, problem: problem, update: update) == .heldBack)
        #expect(notice(removalQuestion: question, problem: problem, update: update) == .removal(days: ["Upper"]))
        #expect(notice(problem: problem, update: update) == .unusable)
        #expect(notice(update: update) == .updated(days: ["Pull"]))
        #expect(notice() == nil)
    }

    @Test func whatWasSeenGoesButAQuestionAndAHeldBackPlanStay() {
        let problem = PlanProblem(receivedAt: Self.received, reason: "No days.", planWasChanged: false)
        #expect(notice(problem: problem, update: Self.update(changed: ["Pull"]), isSeen: true) == nil)
        #expect(notice(removalQuestion: Self.question("Upper"), isSeen: true) == .removal(days: ["Upper"]))
        #expect(notice(isWaitingForWorkout: true, isSeen: true) == .heldBack)
    }

    // MARK: Wording

    @Test func anUpdateNamesOneDayAndCountsMore() {
        #expect(notice(update: Self.update(changed: ["Pull"]))?.text == "Muse updated Pull")
        #expect(notice(update: Self.update(added: ["Arms"]))?.text == "Muse updated Arms")
        #expect(notice(update: Self.update(added: ["Arms"], changed: ["Pull", "Legs"]))?.text == "Muse updated 3 days")
        #expect(notice(update: Self.update(library: ["New: Cable Curl"]))?.text == "Muse updated your exercises")
        #expect(MuseNotice.updated(days: ["Pull"]).action == "See changes")
    }

    @Test func aRemovalNamesEveryDay() {
        #expect(MuseNotice.removal(days: ["Upper"]).text == "Muse suggests removing Upper")
        #expect(MuseNotice.removal(days: ["Upper", "Legs", "Arms"]).text == "Muse suggests removing Upper, Legs and Arms")
        #expect(MuseNotice.removal(days: ["Upper"]).action == "Review")
    }

    @Test func theOthersHaveFixedWords() {
        #expect(MuseNotice.heldBack.text == "Muse's new plan is ready after this workout")
        #expect(MuseNotice.heldBack.action == nil)
        #expect(MuseNotice.unusable.text == "Muse's plan couldn't be used")
        #expect(MuseNotice.unusable.action == "See why")
    }
}
