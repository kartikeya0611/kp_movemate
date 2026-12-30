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
}
