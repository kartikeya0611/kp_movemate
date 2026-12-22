import Foundation
import SwiftData

/// A body measurement (weight now, waist optional).
@Model
public final class BodyMetric {
    public var id: UUID = UUID()
    public var measuredAt: Date
    public var weightKg: Double
    public var waistCm: Double?

    public init(measuredAt: Date, weightKg: Double, waistCm: Double? = nil) {
        self.measuredAt = measuredAt
        self.weightKg = weightKg
        self.waistCm = waistCm
    }
}
