import SwiftData
import SwiftUI
import WorkoutCore

/// A question about the walk: "Stop the walk?", or on the way to finishing, "Your walk isn't logged yet".
/// The countdown and the minutes are fixed when the question opens.
struct CardioQuestion: Equatable {
    let countdown: CardioCountdown
    /// The minutes "Log" puts in the row, or nil when it has run too briefly to log anything.
    let minutes: Double?
}

extension AppState {
    /// Opens "Stop the walk?", unless the countdown has ended or there is none.
    func askToStopCardio() {
        let now = Date.now
        guard let countdown = cardio.countdown, !countdown.isFinished(at: now) else { return }
        cardioQuestion = CardioQuestion(countdown: countdown, minutes: countdown.minutesDone(at: now))
    }

    /// What to ask before finishing `workout`, or nil when it has no unlogged walk.
    func unloggedCardioQuestion(for workout: Workout) -> CardioQuestion? {
        guard workout.isAlive, let countdown = cardio.unlogged(in: workout),
              let row = workout.sets.first(where: { $0.isAlive && $0.id == countdown.setID })
        else { return nil }
        // Zero typed into the row of an ended walk can't be logged.
        let minutes = cardio.minutesToLog(for: row, at: .now).flatMap { $0 > 0 ? $0 : nil }
        return CardioQuestion(countdown: countdown, minutes: minutes)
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

/// "Your walk isn't logged yet": log the minutes and finish, finish without the walk, or keep going.
/// Stays open when the countdown ends; closes when the countdown is gone (its row ticked or deleted elsewhere).
private struct CardioFinishQuestion: ViewModifier {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Binding var question: CardioQuestion?
    /// The workout being finished.
    let workout: Workout?
    let finishLogged: () -> Void
    let finishWithout: () -> Void
    /// Like `CardioStopQuestion.lastWord`.
    @State private var lastWord = "Cardio"

    func body(content: Content) -> some View {
        content
            .alert(title, isPresented: $question.isAsked, presenting: question) { question in
                if let minutes = question.minutes {
                    Button("Log \(WorkoutSummary.formatWeight(minutes)) min and finish") {
                        log(minutes, for: question.countdown)
                    }
                }
                Button(question.countdown.finishWithoutTitle, role: .destructive, action: finishWithout)
                Button("Keep going", role: .cancel) {}
            }
            .onChange(of: question?.countdown.word) { _, word in
                if let word { lastWord = word }
            }
            // `latest`, not `countdown`: a walk that runs out is still unlogged.
            .onChange(of: appState.cardio.latest, initial: true) { _, latest in
                if let question, question.countdown != latest {
                    self.question = nil
                }
            }
    }

    private var title: Text {
        Text("Your \((question?.countdown.word ?? lastWord).lowercased()) isn't logged yet")
    }

    private func log(_ minutes: Double, for countdown: CardioCountdown) {
        guard let workout, workout.isAlive, appState.cardio.unlogged(in: workout) == countdown else { return }
        do {
            try appState.cardio.logUnlogged(in: workout, minutes: minutes, at: .now, context: modelContext)
            finishLogged()
        } catch {
            appState.report(error, while: "log the \(countdown.word.lowercased())")
        }
    }
}

private extension Optional where Wrapped == CardioQuestion {
    var isAsked: Bool {
        get { self != nil }
        set { if !newValue { self = nil } }
    }
}

extension View {
    func cardioStopQuestion() -> some View {
        modifier(CardioStopQuestion())
    }

    /// Asks about the unlogged walk of `workout` while `question` is set (by `AppState.unloggedCardioQuestion`).
    /// `finishLogged` runs once the walk has been logged.
    func cardioFinishQuestion(
        _ question: Binding<CardioQuestion?>,
        for workout: Workout?,
        finishLogged: @escaping () -> Void,
        finishWithout: @escaping () -> Void
    ) -> some View {
        modifier(CardioFinishQuestion(
            question: question, workout: workout, finishLogged: finishLogged, finishWithout: finishWithout
        ))
    }
}
