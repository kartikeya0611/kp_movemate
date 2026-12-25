import Foundation
import Testing
@testable import WorkoutCore

struct PhoneReachabilityTests {
    @Test func reachableUntilActivated() {
        #expect(PhoneReachability(lastKnown: nil).isReachable)
        #expect(PhoneReachability(lastKnown: false).isReachable, "launching never shows offline")
    }

    @Test(arguments: [true, false])
    func foregroundLaunchBelievesTheSession(sessionReachable: Bool) {
        for lastKnown in [nil, true, false] {
            var phone = PhoneReachability(lastKnown: lastKnown)
            phone.activated(sessionReachable: sessionReachable, inBackground: false)
            #expect(phone.isReachable == sessionReachable)
        }
    }

    /// In the background the session always says no, so what was last known counts.
    @Test func backgroundLaunchKeepsWhatWasLastKnown() {
        for (lastKnown, expected) in [(nil, true), (true, true), (false, false)] as [(Bool?, Bool)] {
            var phone = PhoneReachability(lastKnown: lastKnown)
            phone.activated(sessionReachable: false, inBackground: true)
            #expect(phone.isReachable == expected)
        }
    }

    @Test func sessionIsIgnoredInTheBackground() {
        var phone = PhoneReachability(lastKnown: nil)
        phone.activated(sessionReachable: true, inBackground: false)
        phone.sessionChanged(sessionReachable: false, inBackground: true)
        #expect(phone.isReachable)
        phone.sessionChanged(sessionReachable: false, inBackground: false)
        #expect(phone.isReachable == false)
    }

    @Test func newSnapshotInTheBackgroundMeansThePhoneIsNear() {
        var phone = PhoneReachability(lastKnown: false)
        phone.activated(sessionReachable: false, inBackground: true)
        phone.snapshotArrived(inBackground: false)
        #expect(phone.isReachable == false, "on screen, the session knows better")
        phone.snapshotArrived(inBackground: true)
        #expect(phone.isReachable)
    }
}
