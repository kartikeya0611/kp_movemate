import Foundation
import Testing
@testable import WorkoutCore

struct AlertPolicyTests {
    struct Case: CustomTestStringConvertible {
        let device: RestOwner
        let owner: RestOwner
        let peerReachable: Bool
        let hasUnconfirmedTimeChange: Bool
        let alerts: Bool

        init(_ device: RestOwner, owner: RestOwner, reachable: Bool, unconfirmed: Bool, alerts: Bool) {
            self.device = device
            self.owner = owner
            self.peerReachable = reachable
            self.hasUnconfirmedTimeChange = unconfirmed
            self.alerts = alerts
        }

        var testDescription: String {
            "\(device), rest of the \(owner), other device \(peerReachable ? "reachable" : "gone"), "
                + "time change \(hasUnconfirmedTimeChange ? "unconfirmed" : "none") → \(alerts ? "alerts" : "silent")"
        }
    }

    private static let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    private func alertTime(_ item: Case, now: Date) -> Date? {
        let rest = RestTimer(setID: UUID(), startedAt: Self.t0, seconds: 90, nextLabel: "", owner: item.owner)
        return AlertPolicy.alertTime(
            on: item.device, rest: rest, peerReachable: item.peerReachable,
            hasUnconfirmedTimeChange: item.hasUnconfirmedTimeChange, now: now
        )
    }

    @Test(arguments: [
        // The owner always alerts.
        Case(.phone, owner: .phone, reachable: true, unconfirmed: false, alerts: true),
        Case(.phone, owner: .phone, reachable: false, unconfirmed: false, alerts: true),
        Case(.watch, owner: .watch, reachable: true, unconfirmed: false, alerts: true),
        Case(.watch, owner: .watch, reachable: false, unconfirmed: false, alerts: true),
        Case(.watch, owner: .watch, reachable: true, unconfirmed: true, alerts: true),
        Case(.watch, owner: .watch, reachable: false, unconfirmed: true, alerts: true),
        // The Watch covers for a phone it can't reach.
        Case(.watch, owner: .phone, reachable: true, unconfirmed: false, alerts: false),
        Case(.watch, owner: .phone, reachable: false, unconfirmed: false, alerts: true),
        Case(.watch, owner: .phone, reachable: true, unconfirmed: true, alerts: false),
        // The phone only covers for the Watch at a new time it could not pass on.
        Case(.phone, owner: .watch, reachable: true, unconfirmed: false, alerts: false),
        Case(.phone, owner: .watch, reachable: false, unconfirmed: false, alerts: false),
        Case(.phone, owner: .watch, reachable: false, unconfirmed: true, alerts: true),
        Case(.phone, owner: .watch, reachable: true, unconfirmed: true, alerts: false),
    ])
    func whichDeviceAlerts(_ item: Case) {
        let end = Self.t0.addingTimeInterval(90)
        #expect(alertTime(item, now: Self.t0) == (item.alerts ? end : nil))
        #expect(alertTime(item, now: end) == nil, "a rest that is over alerts nowhere")
    }

    @Test(arguments: [RestOwner.phone, .watch])
    func noRestNoAlert(on device: RestOwner) {
        let time = AlertPolicy.alertTime(
            on: device, rest: nil, peerReachable: false, hasUnconfirmedTimeChange: true, now: Self.t0
        )
        #expect(time == nil)
    }
}
