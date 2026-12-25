import Testing
@testable import WorkoutCore

struct VideoProblemTests {
    @Test(arguments: [2, 100, 101, 150]) func removedOrBlockedVideosAreUnavailable(code: Int) {
        #expect(VideoProblem(youTubeErrorCode: code) == .unavailable)
    }

    @Test(arguments: [5, 153, 999]) func otherCodesCantPlay(code: Int) {
        #expect(VideoProblem(youTubeErrorCode: code) == .cantPlay)
    }

    @Test func messagesAndRetry() {
        #expect(VideoProblem.needsInternet.message == "This video needs internet.")
        #expect(VideoProblem.unavailable.message == "This video isn't available any more.")
        #expect(VideoProblem.cantPlay.message == "This video can't play right now.")
        #expect(VideoProblem.needsInternet.canRetry && VideoProblem.cantPlay.canRetry && !VideoProblem.unavailable.canRetry)
    }
}
