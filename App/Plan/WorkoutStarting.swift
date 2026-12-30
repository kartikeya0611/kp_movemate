import SwiftData
import SwiftUI
import WorkoutCore

/// What a Start button starts: a plan day, or an empty workout, which only UI tests start.
enum WorkoutStartTarget {
    case day(PlanDay)
    case empty

    /// How the dialog names it: "Pull", or "an empty workout".
    var name: String {
        switch self {
        case .day(let day): day.name
        case .empty: String(localized: "an empty workout")
        }
    }
}

/// A start that another unfinished workout got in the way of. The dialog asks what to do with `current`.
struct BlockedWorkoutStart {
    let current: Workout
    let target: WorkoutStartTarget
}

/// Starting a workout from the Plan screens, shared by `StartWorkoutButton` and the
/// Empty Workout button of UI tests. Only one workout can be unfinished; a start that is blocked by one comes back
/// as a `BlockedWorkoutStart` for `blockedWorkoutStartDialog`.
@MainActor
struct WorkoutStarter {
    let appState: AppState
    let context: ModelContext

    /// Starts `target` and opens it. Returns the unfinished workout that blocked it, if any
    /// (other errors are shown in the error alert and return nil).
    @discardableResult
    func start(_ target: WorkoutStartTarget) -> BlockedWorkoutStart? {
        do {
            appState.presentedWorkout = try makeWorkout(target)
        } catch WorkoutSessionError.alreadyInProgress {
            do {
                if let current = try WorkoutSession.unfinished(in: context) {
                    return BlockedWorkoutStart(current: current, target: target)
                }
            } catch {
                appState.report(error, while: "start the workout")
            }
        } catch {
            appState.report(error, while: "start the workout")
        }
        return nil
    }

    /// Finishes the blocking workout (or discards it when nothing was ticked), then starts the new one.
    /// A workout left unfinished overnight ends at its last ticked set (`WorkoutSession.finish`).
    func finishAndStart(_ blocked: BlockedWorkoutStart) {
        do {
            if try WorkoutSession.finishOrDiscard(blocked.current, at: .now, in: context) {
                appState.planWillShow(blocked.current)
            }
        } catch {
            // The workout goes on, and so do its rest and its walk.
            appState.report(error, while: "finish the workout")
            return
        }
        appState.rest.skip()
        appState.cardio.stop()
        start(blocked.target)
    }

    /// Deletes the blocking workout, then starts the new one.
    func discardAndStart(_ blocked: BlockedWorkoutStart) {
        do {
            try WorkoutSession.discard(blocked.current, in: context)
        } catch {
            // As in `finishAndStart`.
            appState.report(error, while: "discard the workout")
            return
        }
        appState.rest.skip()
        appState.cardio.stop()
        start(blocked.target)
    }

    private func makeWorkout(_ target: WorkoutStartTarget) throws -> Workout {
        switch target {
        case .day(let day): try WorkoutSession.start(day: day, at: .now, in: context)
        case .empty: try WorkoutSession.startEmpty(at: .now, in: context)
        }
    }
}

/// The "Pull is still in progress" dialog: Resume it, Finish it and start, or Discard it and start.
struct BlockedWorkoutStartDialog: ViewModifier {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Binding var blocked: BlockedWorkoutStart?
    /// The start waiting for the answer about an unlogged walk. The first dialog has cleared `blocked` by then.
    @State private var waiting: BlockedWorkoutStart?
    @State private var walkQuestion: CardioQuestion?

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "\(title(of: blocked)) is still in progress",
            isPresented: isPresented,
            titleVisibility: .visible,
            presenting: blocked
        ) { blocked in
            let starter = WorkoutStarter(appState: appState, context: modelContext)
            let title = title(of: blocked)
            Button("Resume \(title)") {
                appState.presentedWorkout = blocked.current
            }
            Button("Finish \(title) and start \(blocked.target.name)") {
                if let question = appState.unloggedCardioQuestion(for: blocked.current) {
                    waiting = blocked
                    walkQuestion = question
                } else {
                    starter.finishAndStart(blocked)
                }
            }
            Button("Discard it and start \(blocked.target.name)", role: .destructive) {
                starter.discardAndStart(blocked)
            }
            Button("Cancel", role: .cancel) {}
        }
        .cardioFinishQuestion(
            $walkQuestion, for: waiting?.current, finishLogged: finishWaiting, finishWithout: finishWaiting
        )
    }

    private func finishWaiting() {
        guard let waiting else { return }
        self.waiting = nil
        // It may have been deleted while the question was open.
        guard waiting.current.isAlive else { return }
        WorkoutStarter(appState: appState, context: modelContext).finishAndStart(waiting)
    }

    private var isPresented: Binding<Bool> {
        Binding(
            get: { blocked != nil },
            set: { if !$0 { blocked = nil } }
        )
    }

    /// The blocking workout's title; it may have just been finished or deleted, so check before reading.
    private func title(of blocked: BlockedWorkoutStart?) -> String {
        guard let current = blocked?.current, current.isAlive else { return String(localized: "Another workout") }
        return current.title
    }
}

extension View {
    /// Shows `BlockedWorkoutStartDialog` while `blocked` is set (by `WorkoutStarter.start`).
    func blockedWorkoutStartDialog(_ blocked: Binding<BlockedWorkoutStart?>) -> some View {
        modifier(BlockedWorkoutStartDialog(blocked: blocked))
    }
}
