import Foundation

/// File-name form of an exercise name, shared with `scripts/fetch-exercise-images.sh`.
/// Lowercase; every run of characters other than a–z and 0–9 becomes "-"; leading and trailing "-" removed.
public enum ExerciseSlug {
    public static func slug(_ name: String) -> String {
        var result = ""
        var pendingDash = false
        for scalar in name.lowercased().unicodeScalars {
            if ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar) {
                if pendingDash && !result.isEmpty { result.append("-") }
                pendingDash = false
                result.unicodeScalars.append(scalar)
            } else {
                pendingDash = true
            }
        }
        return result
    }
}
