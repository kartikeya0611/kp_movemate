import Foundation

/// Decides which device announces the end of a rest. The phone and the Watch share this rule.
///
/// The device the set was ticked on owns the rest and announces it. The other one steps in only when the owner
/// can't be reached and might miss it; two alerts are then possible, which is better than none.
public enum AlertPolicy {
    /// When `device` should announce the end of `rest`, or nil if it should stay silent.
    /// `hasUnconfirmedTimeChange` means `device` moved the rest's end and the other one hasn't confirmed it.
    public static func alertTime(
        on device: RestOwner, rest: RestTimer?, peerReachable: Bool, hasUnconfirmedTimeChange: Bool, now: Date
    ) -> Date? {
        guard let rest = ChangeRules.running(rest, at: now) else { return nil }
        if rest.owner == device { return rest.endsAt }
        if peerReachable { return nil }
        // The Watch always covers for a missing phone, whose alert can't reach the wrist.
        return device == .watch || hasUnconfirmedTimeChange ? rest.endsAt : nil
    }
}
