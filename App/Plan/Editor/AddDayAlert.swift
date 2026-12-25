import SwiftData
import SwiftUI
import WorkoutCore

/// Asks for a new day's name and adds the day at the end of the plan. When the name can't be used, the alert
/// comes back with the reason and the typed text. Used by Edit Plan and by the empty Plan screen.
struct AddDayAlert: ViewModifier {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Binding var isPresented: Bool
    @State private var name = ""
    /// Why the last name couldn't be used, or nil when nothing has been refused.
    @State private var problem: String?
    /// True from a refused name until the alert is back on screen.
    @State private var mustAskAgain = false

    func body(content: Content) -> some View {
        content
            .alert("Add Day", isPresented: $isPresented) {
                TextField("Day name", text: $name)
                Button("Add", action: add)
                Button("Cancel", role: .cancel, action: reset)
            } message: {
                if let problem {
                    Text(problem)
                }
            }
            // Every alert button closes the alert, so a refused name has to open it again. That only works
            // once SwiftUI has seen it closed; a task starts just after that update.
            .task(id: mustAskAgain && !isPresented) {
                guard mustAskAgain, !isPresented else { return }
                mustAskAgain = false
                isPresented = true
            }
    }

    // MARK: - Actions

    private func add() {
        do {
            try PlanEditor.addDay(named: name, in: modelContext)
            reset()
        } catch let error as PlanEditorError {
            problem = error.localizedDescription
            mustAskAgain = true
        } catch {
            reset()
            appState.report(error, while: "add the day")
        }
    }

    /// The next Add Day starts with an empty box.
    private func reset() {
        name = ""
        problem = nil
    }
}

extension View {
    /// Shows `AddDayAlert` while `isPresented` is true.
    func addDayAlert(isPresented: Binding<Bool>) -> some View {
        modifier(AddDayAlert(isPresented: isPresented))
    }
}
