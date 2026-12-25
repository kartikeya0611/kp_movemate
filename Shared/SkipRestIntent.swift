import AppIntents

/// The card's Skip button. The extension only draws the button; tapping it runs `perform` in the app,
/// in the background, launching the app first if needed.
struct SkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip Rest"
    /// Only for the card, so it isn't offered in Shortcuts or Siri.
    static let isDiscoverable = false
    /// Never opens the app. Stated because Apple's guides disagree on what a `LiveActivityIntent` does by default.
    static let supportedModes: IntentModes = .background
    /// The rest lives in the app, so the extension can't skip it.
    static let allowedExecutionTargets: IntentExecutionTargets = .main

    /// Set by `WorkoutApp.init`. Nil in the extension and in UI tests: the button then does nothing.
    @MainActor static var skip: (() async -> Void)?

    @MainActor
    func perform() async throws -> some IntentResult {
        await Self.skip?()
        return .result()
    }
}
