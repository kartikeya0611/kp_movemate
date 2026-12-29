#if DEBUG
import SwiftData
import SwiftUI
import WorkoutCore

// The two Muse sheets in every state. In a file of their own, because Xcode 27's previews fail to compile some of
// the files these views are in, such as those with a button in a toolbar.

#Preview("Muse: not set up") {
    ImportSheet(request: ImportRequest(), previewStatus: MuseStatus())
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}

#Preview("Muse: connected") {
    ImportSheet(request: ImportRequest(), previewStatus: PreviewMuse.updated)
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}

#Preview("Muse: key refused, plan unusable") {
    ImportSheet(request: ImportRequest(), previewStatus: PreviewMuse.keyRefused)
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}

#Preview("Muse: nothing sent") {
    ImportSheet(request: ImportRequest(), previewStatus: PreviewMuse.notSent)
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}

#Preview("Muse: off") {
    ImportSheet(request: ImportRequest(), previewStatus: PreviewMuse.off)
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}

#Preview("Muse: during a workout") {
    ImportSheet(request: ImportRequest(), previewStatus: PreviewMuse.duringWorkout)
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}

#Preview("Address and key") {
    NavigationStack {
        MuseAddressView(inboxURL: PreviewMuse.connected.inboxURL, isConnecting: false, isSharingOff: false)
    }
    .tint(Theme.accent)
}

#Preview("Address and key: off") {
    NavigationStack {
        MuseAddressView(inboxURL: PreviewMuse.off.inboxURL, isConnecting: false, isSharingOff: true)
    }
    .tint(Theme.accent)
}

#Preview("Form: key refused, connecting") {
    List {
        MuseAddressForm(
            entry: .constant(MuseAddressEntry(
                address: "https://inbox.example", key: "made-up", problem: ConnectProblem(SendingProblem.keyRefused))),
            isConnecting: false, title: "Refused", explanation: "")
        MuseAddressForm(
            entry: .constant(MuseAddressEntry(address: "https://inbox.example", key: "made-up")),
            isConnecting: true, title: "Connecting", explanation: "")
        MuseAddressForm(
            entry: .constant(MuseAddressEntry(problem: ConnectProblem(SendingProblem.addressNotSaved))),
            isConnecting: false, title: "Not saved", explanation: "")
    }
    .scrollContentBackground(.hidden)
    .background(Theme.background)
}

#Preview("Changes") {
    PlanChangesSheet(previewStatus: PreviewMuse.updated)
        .environment(AppState())
}

#Preview("Changes and a removal") {
    PlanChangesSheet(previewStatus: PreviewMuse.updatedWithRemoval)
        .environment(AppState())
}

#Preview("Only a removal") {
    PlanChangesSheet(previewStatus: PreviewMuse.removal)
        .environment(AppState())
}

#Preview("During a workout") {
    PlanChangesSheet(previewStatus: PreviewMuse.duringWorkout)
        .environment(AppState())
}
#endif
