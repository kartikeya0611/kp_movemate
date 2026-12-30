import Testing
@testable import WorkoutCore

struct FillScheduleTests {
    @Test func withoutMusclesThereIsNothingToFill() {
        #expect(FillSchedule(count: 0).end == 0)
    }

    @Test func oneMuscleFillsAtOnce() {
        let schedule = FillSchedule(count: 1)
        #expect(schedule.start(0) == 0)
        #expect(schedule.end == 0.85)
    }

    @Test func fewMusclesKeepTheUsualGap() {
        let schedule = FillSchedule(count: 5)
        for index in 0..<5 {
            #expect(abs(schedule.start(index) - Double(index) * 0.65) < 1e-9)
        }
        #expect(abs(schedule.end - 3.45) < 1e-9)
    }

    @Test func manyMusclesStartCloserTogetherAndEndInTime() {
        let schedule = FillSchedule(count: 18)
        let gap = schedule.start(1) - schedule.start(0)
        #expect(gap < 0.65)
        #expect(abs(schedule.start(17) - 17 * gap) < 1e-9)
        #expect(schedule.start(17) + FillSchedule.fill <= 4 + 1e-9)
        #expect(schedule.end <= 4)
        #expect(schedule.end > 3.999)
    }

    @Test func aMuscleIsEmptyBeforeItsTurnAndFullAfterIt() {
        let schedule = FillSchedule(count: 3)
        #expect(schedule.level(1, at: 0) == 0)
        #expect(schedule.level(1, at: schedule.start(1)) == 0)
        let early = schedule.level(1, at: schedule.start(1) + 0.2)
        let late = schedule.level(1, at: schedule.start(1) + 0.6)
        #expect(0 < early && early < late && late < 1)
        #expect(schedule.level(1, at: schedule.start(1) + FillSchedule.fill) > 0.999_999)
        #expect(schedule.level(1, at: 100) == 1)
    }

    @Test(arguments: [1, 5, 18])
    func atTheEndEveryMuscleIsFull(count: Int) {
        let schedule = FillSchedule(count: count)
        for index in 0..<count {
            #expect(schedule.level(index, at: schedule.end) > 0.999_999)
        }
    }

    @Test func aShorterGapStartsTheNextMuscleSooner() {
        let schedule = FillSchedule(count: 3, gap: 0.35)
        #expect(schedule.start(1) == 0.35)
        #expect(abs(schedule.end - (0.7 + FillSchedule.fill)) < 0.000_1)
        #expect(FillSchedule(count: 18, gap: 0.35).end <= FillSchedule.longest)
    }

    /// The first number of muscles that don't fit at the usual gap.
    @Test func sixMusclesStartALittleCloserTogether() {
        let schedule = FillSchedule(count: 6)
        #expect(abs(schedule.start(1) - 0.63) < 0.000_1)
        #expect(FillSchedule(count: 5).start(1) == FillSchedule.gap)
        #expect(abs(schedule.end - FillSchedule.longest) < 0.000_1)
    }
}
