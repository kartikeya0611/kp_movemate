import SwiftData
import SwiftUI
import WorkoutCore

/// A question about the walk: "Stop the walk?", or on the way to finishing, "Your walk isn't logged yet".
/// The countdown and the minutes are fixed when the question opens.
struct CardioQuestion: Equatable {
    let countdown: CardioCountdown
    /// The minutes "Log" puts in the row, or nil when it has run too briefly to log anything.
    let minutes: Double?
    /// On the way to finishing: the rows of the walks already answered with "Finish without the walk".
    var leftOut: Set<UUID> = []
}

extension AppState {
    /// Opens "Stop the walk?", unless the countdown has ended or there is none.
    func askToStopCardio() {
        let now = Date.now
        guard let countdown = cardio.countdown, !countdown.isFinished(at: now) else { return }
        cardioQuestion = CardioQuestion(countdown: countdown, minutes: countdown.minutesDone(at: now))
    }

    /// What to ask before finishing `workout`, or nil when it has no unlogged walk but those in `leftOut`.
    /// Each walk gets its own question, so ask again after every answer.
    func unloggedCardioQuestion(for workout: Workout, leavingOut leftOut: Set<UUID> = []) -> CardioQuestion? {
        guard workout.isAlive else { return nil }
        for countdown in cardio.unlogged(in: workout) where !leftOut.contains(countdown.setID) {
            guard let row = workout.sets.first(where: { $0.isAlive && $0.id == countdown.setID }) else { continue }
            // Zero typed into the row of an ended walk can't be logged.
            let minutes = cardio.minutesToLog(for: row, at: .now).flatMap { $0 > 0 ? $0 : nil }
            return CardioQuestion(countdown: countdown, minutes: minutes, leftOut: leftOut)
        }
        return nil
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
                Button("Cancel the timer", role: .destructive, action: appState.cardio.cancel)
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
            appState.cardio.cancel()
        } catch {
            appState.report(error, while: "log the \(countdown.word.lowercased())")
        }
    }
}

/// "Your walk isn't logged yet": log the minutes and finish, finish without the walk, or keep going.
/// Asked once for each unlogged walk; "Finish without the walk" answers for that walk only, "Keep going" stops it all.
/// Stays open when the countdown ends; closes when the countdown is gone (its row ticked or deleted elsewhere).
private struct CardioFinishQuestion: ViewModifier {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Binding var question: CardioQuestion?
    /// The workout being finished.
    let workout: Workout?
    let finishLogged: () -> Void
    let finishWithout: () -> Void
    /// The question about the next walk, waiting for the alert about this one to close.
    @State private var next: CardioQuestion?
    /// Like `CardioStopQuestion.lastWord`.
    @State private var lastWord = "Cardio"

    func body(content: Content) -> some View {
        content
            .alert(title, isPresented: $question.isAsked, presenting: question) { question in
                if let minutes = question.minutes {
                    Button("Log \(WorkoutSummary.formatWeight(minutes)) min and finish") {
                        log(minutes, for: question)
                    }
                }
                Button(question.countdown.finishWithoutTitle, role: .destructive) {
                    askAboutNext(leavingOut: question.leftOut.union([question.countdown.setID]), orElse: finishWithout)
                }
                Button("Keep going", role: .cancel) {}
            }
            .onChange(of: question?.countdown.word) { _, word in
                if let word { lastWord = word }
            }
            // `unticked`, not `countdown`: a walk that runs out is still unlogged.
            .onChange(of: appState.cardio.unticked, initial: true) { _, unticked in
                if let question, !unticked.contains(question.countdown) {
                    self.question = nil
                }
            }
            // Set here, not in the button: closing the alert clears `question`.
            .onChange(of: question == nil && next != nil) { _, isReady in
                guard isReady else { return }
                question = next
                next = nil
            }
    }

    private var title: Text {
        Text("Your \((question?.countdown.word ?? lastWord).lowercased()) isn't logged yet")
    }

    /// Asks about the next unlogged walk, or runs `finish` when there is none.
    private func askAboutNext(leavingOut leftOut: Set<UUID>, orElse finish: () -> Void) {
        next = workout.flatMap { appState.unloggedCardioQuestion(for: $0, leavingOut: leftOut) }
        if next == nil { finish() }
    }

    private func log(_ minutes: Double, for question: CardioQuestion) {
        let countdown = question.countdown
        guard let workout, workout.isAlive, appState.cardio.unlogged(in: workout).contains(countdown) else { return }
        do {
            try appState.cardio.log(countdown, in: workout, minutes: minutes, at: .now, context: modelContext)
            askAboutNext(leavingOut: question.leftOut, orElse: finishLogged)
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

    /// Asks about the unlogged walks of `workout`, one after another, once `question` is set (by
    /// `AppState.unloggedCardioQuestion`). After the last answer, `finishLogged` runs if that walk was logged,
    /// `finishWithout` if it wasn't.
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
