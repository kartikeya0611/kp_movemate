import SwiftData

public extension PersistentModel {
    /// False once the model has been deleted (or was never in a context). SwiftUI can still be holding
    /// a deleted model for a moment after Remove, Replace or a swipe-delete; reading its properties then
    /// can crash, so lists filter on this and views show nothing for a model that is gone.
    var isAlive: Bool {
        !isDeleted && modelContext != nil
    }
}
