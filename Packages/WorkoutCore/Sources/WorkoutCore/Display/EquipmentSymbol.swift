import Foundation

/// SF Symbol shown in place of an exercise picture when the image file is missing.
public enum EquipmentSymbol {
    public static func name(for equipment: String) -> String {
        switch equipment.lowercased() {
        case "cable": "cable.connector"
        case "machine": "gearshape.fill"
        case "bodyweight": "figure.strengthtraining.traditional"
        case "treadmill": "figure.walk"
        default: "dumbbell.fill" // dumbbell, ez bar, smith machine and anything unknown
        }
    }
}
