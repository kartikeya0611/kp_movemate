import SwiftData
import SwiftUI
import WorkoutCore

/// What is being asked about the running walk. The countdown and the minutes are fixed when the question opens.
struct CardioQuestion: Equatable {
    enum Reason { case stop }

    let reason: Reason
    let countdown: CardioCountdown
    /// The minutes "Log" puts in the row, or nil when it has run too briefly to log anything.
    let minutes: Double?
}

extension AppState {
    /// Opens "Stop the walk?", unless the countdown has ended or there is none.
    func askToStopCardio() {
        let now = Date.now
        guard let countdown = cardio.countdown, !countdown.isFinished(at: now) else { return }
        cardioQuestion = CardioQuestion(reason: .stop, countdown: countdown, minutes: countdown.minutesDone(at: now))
    }

    fileprivate var isAskingAboutCardio: Bool {
        get { cardioQuestion != nil }
        set { if !newValue { cardioQuestion = nil } }
    }
}

/// "Stop the walk?": log the minutes walked, keep walking, or cancel the timer.
/// Closes by itself when the countdown ends, or when its row is ticked or deleted elsewhere.
private struct CardioStopQuestion: ViewModifier {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    /// The word of the last question asked, so the title doesn't change while its alert closes.
    @State private var lastWord = "Cardio"

    func body(content: Content) -> some View {
        @Bindable var appState = appState
        content
            .alert(title, isPresented: $appState.isAskingAboutCardio, presenting: appState.cardioQuestion) { question in
                if let minutes = question.minutes {
                    Button("Log \(WorkoutSummary.formatWeight(minutes)) min") { log(minutes, for: question.countdown) }
                }
                Button(question.countdown.keepGoingTitle, role: .cancel) {}
                Button("Cancel the timer", role: .destructive, action: appState.cardio.stop)
            }
            .onChange(of: appState.cardioQuestion?.countdown.word) { _, word in
                if let word { lastWord = word }
            }
            // The countdown was stopped or cleared. Also checked on appear, for a question left from before.
            .onChange(of: appState.cardio.countdown, initial: true) { _, countdown in
                if let question = appState.cardioQuestion, question.countdown != countdown {
                    appState.cardioQuestion = nil
                }
            }
            .task(id: appState.cardioQuestion) {
                guard let countdown = appState.cardioQuestion?.countdown else { return }
                do {
                    try await Task.sleep(for: .seconds(countdown.remaining(at: .now)))
                } catch {
                    return // the question was closed
                }
                appState.cardioQuestion = nil
            }
    }

    private var title: Text {
        Text("Stop the \((appState.cardioQuestion?.countdown.word ?? lastWord).lowercased())?")
    }

    /// Ticks the counted row with `minutes`, then ends the countdown.
    private func log(_ minutes: Double, for countdown: CardioCountdown) {
        let id = countdown.setID
        do {
            let rows = try modelContext.fetch(FetchDescriptor<WorkoutSet>(predicate: #Predicate { $0.id == id }))
            guard let row = rows.first, row.isAlive, !row.isCompleted else { return }
            try WorkoutSession.tickCardio(row, minutes: minutes, at: .now, in: modelContext)
            appState.cardio.stop()
        } catch {
            appState.report(error, while: "log the \(countdown.word.lowercased())")
        }
    }
}

extension View {
    func cardioStopQuestion() -> some View {
        modifier(CardioStopQuestion())
    }
}
