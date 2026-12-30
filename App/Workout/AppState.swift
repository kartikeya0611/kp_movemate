import OSLog
import SwiftData
import SwiftUI
import WorkoutCore

/// App-wide UI state shared through the environment: which workout is on screen, the selected tab,
/// the rest countdown, and the last error to show.
@Observable @MainActor
final class AppState {
    /// Whether the store held the user's data at launch, or they must first choose between restoring and starting new.
    /// `WorkoutApp` settles it before anything else; the screens set it to ready once the choice is carried out.
    var launch = RestoreSession.Launch.ready
    /// Whether the screens for restoring are open over an app that is already in use.
    var isRestoring = false
    /// The workout shown full screen (the active workout), or nil when the cover is closed.
    var presentedWorkout: Workout?
    var selectedTab: AppTab = .plan
    /// The screens pushed on the Plan tab. Kept here so opening a file can go back to the top.
    var planPath: [PlanRoute] = []
    /// What History should open: a workout after "See workout", or the Backup screen. History opens it and clears this.
    var historyFocus: HistoryRoute?
    /// The finished workout open in the edit sheet, or nil.
    var editingWorkout: Workout?
    /// Set to show the plan editor sheet; nil when it is closed.
    var planEditor: PlanEditorTarget?
    /// Whether the empty Plan screen is asking for a day's name.
    var isAddingFirstDay = false
    /// Set to show the body weight form; nil when it is closed.
    var bodyWeightForm: BodyWeightFormTarget?
    /// The exercise demo open over the day screen or History, or nil. Screens that cover those show their own.
    var demo: ExerciseDemo?
    let rest = AppState.makeRestController()
    /// The walk's countdown. Made in `init`, because it ends the rest when it starts.
    let cardio: CardioController
    /// The question open about the running walk, or nil.
    var cardioQuestion: CardioQuestion?
    /// Whether "Plan changes" is open over the Plan tab. The Muse sheet shows its own.
    var planChangesAreOpen = false
    /// Set to show the Muse sheet; nil when it is closed.
    var importRequest: ImportRequest?
    /// The sentence shown after an import, like "Plan updated: 1 day changed", or nil.
    var importMessage: String?
    /// A file opened while a workout screen, the plan editor, the body weight form, an exercise demo or Muse's plan
    /// changes or the finish screen were up, waiting for it to close; nil when none is waiting.
    private(set) var pendingImportData: Data?
    /// Where the last history import is remembered for Undo. The first-launch work, Muse and backups use it too.
    let importDefaults = AppState.makeImportDefaults()
    /// The message of the error alert, or nil when no error is showing.
    var errorMessage: String?
    /// Finish or Discard chosen on the active-workout screen, carried out once that screen has closed:
    /// both delete rows the screen is showing, and a view reading a deleted model crashes.
    /// RootView calls `completePendingEnd(in:)` from the cover's `onDismiss`.
    var pendingEnd: PendingWorkoutEnd?
    /// The workout just finished, while the finish screen shows it; nil when that is closed. Plain values, made once
    /// the workout is saved.
    private(set) var finished: FinishSummary?
    /// The workouts finished since Plan was last seen: it shows what they added. In memory only.
    private(set) var finishedSincePlan: Set<UUID> = []

    init() {
        cardio = Self.makeCardioController(rest: rest)
    }

    /// UI tests (`-uiTestInMemory`) get throwaway storage, so they never touch the real Undo record.
    private static func makeImportDefaults() -> UserDefaults {
        guard ProcessInfo.processInfo.arguments.contains("-uiTestInMemory") else { return .standard }
        return UserDefaults(suiteName: UUID().uuidString) ?? .standard
    }

    /// UI tests (`-uiTestInMemory`) get throwaway storage and no notifications, so they never touch the real ones.
    private static func makeRestController() -> RestController {
        guard ProcessInfo.processInfo.arguments.contains("-uiTestInMemory") else {
            return RestController(notifications: SystemRestNotifications(identifier: "rest"))
        }
        let defaults = UserDefaults(suiteName: UUID().uuidString) ?? .standard
        return RestController(defaults: defaults, notifications: SilentRestNotifications())
    }

    /// Like `makeRestController`.
    private static func makeCardioController(rest: RestController) -> CardioController {
        guard ProcessInfo.processInfo.arguments.contains("-uiTestInMemory") else {
            return CardioController(notifications: SystemRestNotifications(identifier: "cardio"), rest: rest)
        }
        let defaults = UserDefaults(suiteName: UUID().uuidString) ?? .standard
        return CardioController(defaults: defaults, notifications: SilentRestNotifications(), rest: rest)
    }

    /// What the app remembers about backups.
    var backupMemory: BackupMemory { BackupMemory(defaults: importDefaults) }

    /// For everything about restoring and starting new.
    func restoreSession(in context: ModelContext) -> RestoreSession {
        RestoreSession(context: context, memory: backupMemory, defaults: importDefaults)
    }

    /// Whether what is in the store is the user's and stays there: they have made their choice, and aren't restoring.
    var holdsUserData: Bool { launch == .ready && !isRestoring }

    /// Lets go of every workout and plan day, and of what was open: the whole store was replaced. A file that waits
    /// to be opened stays.
    func closeEverything() {
        pendingEnd = nil
        finished = nil
        finishedSincePlan = []
        presentedWorkout = nil
        editingWorkout = nil
        historyFocus = nil
        planPath = []
        planEditor = nil
        isAddingFirstDay = false
        bodyWeightForm = nil
        demo = nil
        cardioQuestion = nil
        planChangesAreOpen = false
        importRequest = nil
        importMessage = nil
    }

    /// Finishes or discards the workout in `pendingEnd`, if any. A finished workout is shown on the finish screen.
    /// Discard is only offered when nothing is ticked, so if a set has arrived from the Watch since,
    /// the workout is finished instead.
    func completePendingEnd(in context: ModelContext) {
        guard let end = pendingEnd else { return }
        pendingEnd = nil
        switch end {
        case .finish(let workout, _):
            do {
                try WorkoutSession.finish(workout, at: end.date, in: context)
                showFinished(workout, in: context)
            } catch {
                report(error, while: "finish the workout")
            }
        case .discard(let workout):
            do {
                if try WorkoutSession.finishOrDiscard(workout, at: end.date, in: context) {
                    showFinished(workout, in: context)
                }
            } catch {
                report(error, while: "discard the workout")
            }
        }
    }

    /// Whether the finish screen covers the tabs. From the tap on Finish, so that it is there when the workout screen
    /// slides away; if saving then fails, it goes. A discard shows it only once it has turned into a finish.
    var finishCoversTabs: Bool {
        if case .finish = pendingEnd { return true }
        return finished != nil
    }

    /// The workout is saved by now. If its new records can't be read, that is only logged and the screen leaves them out.
    private func showFinished(_ workout: Workout, in context: ModelContext) {
        planWillShow(workout)
        var records: [ProgressOverview.NewRecord] = []
        do {
            records = try ProgressReader.records(of: workout, in: context)
        } catch {
            let error = error as NSError
            let code = "\(error.domain) \(error.code)"
            Logger.workout.error("Reading the new records failed: \(code, privacy: .public)")
        }
        finished = FinishSummary(workout: workout, records: records, targets: BodyLibrary.targets)
    }

    /// Plan plays its animation for this finished workout the next time it is seen.
    func planWillShow(_ workout: Workout) {
        finishedSincePlan.insert(workout.id)
    }

    /// Plan is seen and plays it now, so it won't again.
    func planShowsFinished() {
        // Only if it changes something, or every look at Plan would redraw it.
        if !finishedSincePlan.isEmpty { finishedSincePlan = [] }
    }

    /// "Done" on the finish screen: shows the Plan tab at its top level.
    func closeFinished() {
        finished = nil
        openPlan()
        openPendingImportIfAny()
    }

    /// "See workout" on the finish screen: shows the workout in History.
    func openFinishedInHistory(in context: ModelContext) {
        guard let id = finished?.id else { return }
        finished = nil
        do {
            var descriptor = FetchDescriptor<Workout>(predicate: #Predicate { $0.id == id })
            descriptor.fetchLimit = 1
            historyFocus = try context.fetch(descriptor).first.map(HistoryRoute.workout)
        } catch {
            report(error, while: "open the workout")
        }
        selectedTab = .history
        openPendingImportIfAny()
    }

    /// At once: the screens on top of Plan would otherwise be seen sliding away.
    private func openPlan() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            planPath = []
            selectedTab = .plan
        }
    }

    /// True while the tabs are there with no other screen or alert over them, the finish screen included, or still
    /// sliding away after Finish or Discard.
    private var nothingIsOpen: Bool {
        holdsUserData && presentedWorkout == nil && editingWorkout == nil && importRequest == nil && planEditor == nil
            && !isAddingFirstDay && bodyWeightForm == nil && demo == nil && !planChangesAreOpen && pendingEnd == nil
            && finished == nil && importMessage == nil && errorMessage == nil
    }

    /// Whether the plan may change by itself without disturbing the user: nothing is open or about to open,
    /// and the Plan tab is at its top level.
    var isQuiet: Bool {
        nothingIsOpen && pendingImportData == nil && planPath.isEmpty
    }

    /// Whether the user sees the Plan tab's top level, with nothing over it.
    var planIsInView: Bool { isQuiet && selectedTab == .plan }

    /// Shows the Backup screen, from the line on the Plan tab.
    func openBackup() {
        historyFocus = .backup
        selectedTab = .history
    }

    /// Shows the unfinished workout after a tap on the Lock Screen card. If another screen or an alert is up,
    /// nothing is interrupted: the app just opens there.
    func openActiveWorkout(in context: ModelContext) {
        guard nothingIsOpen else { return }
        do {
            presentedWorkout = try WorkoutSession.unfinished(in: context)
        } catch {
            report(error, while: "open the workout")
        }
    }

    /// Shows the Import sheet for a file opened from outside the app. A live workout, an edit of a finished one,
    /// a plan edit, the body weight form or the finish screen is never interrupted: the file is held (a newer one
    /// replaces it) until that screen has closed.
    /// An exercise demo and Muse's plan changes have nothing to lose, so they are closed for the user; the file is
    /// held only while they slide away.
    func openImport(_ data: Data) {
        // `pendingEnd` is set while the workout screen is still sliding away after Finish or Discard.
        // Until the user has chosen between restoring and starting new, and while they restore, it would be lost.
        guard holdsUserData, presentedWorkout == nil, editingWorkout == nil, planEditor == nil, bodyWeightForm == nil,
              pendingEnd == nil, finished == nil else {
            pendingImportData = data
            return
        }
        guard demo == nil, !planChangesAreOpen else {
            pendingImportData = data
            demo = nil
            planChangesAreOpen = false
            return
        }
        // This file is newer than one still held while such a sheet slides away, which would otherwise replace it.
        pendingImportData = nil
        selectedTab = .plan
        planPath = []
        importRequest = ImportRequest(data: data)
    }

    /// Opens the held file, if there is one. Called when the workout screen, the edit of a finished one,
    /// the plan editor, the body weight form, an exercise demo, Muse's plan changes or the finish screen close, and
    /// once the app is set up or restored.
    func openPendingImportIfAny() {
        guard let data = pendingImportData else { return }
        pendingImportData = nil
        openImport(data)
    }

    /// Logs a failed data operation and shows it in an alert. `action` reads like "tick the set".
    func report(_ error: any Error, while action: String) {
        Logger.workout.error("Couldn't \(action, privacy: .public): \(String(describing: error), privacy: .public)")
        errorMessage = "Couldn't \(action). \(error.localizedDescription)"
    }
}
