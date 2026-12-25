import SwiftData
import SwiftUI
import WorkoutCore

/// The day's name in a text box. Typing changes only a copy; the name is saved on Return, when the box
/// loses focus, and when the screen goes away. An empty or already used name is never saved: the reason
/// shows under the box, and leaving keeps the old name.
struct DayNameField: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let day: PlanDay
    @State private var text: String
    /// Why the typed name can't be used, or nil when it can.
    @State private var problem: String?
    @FocusState private var isFocused: Bool

    init(day: PlanDay) {
        self.day = day
        // SwiftUI can make this view again just after the day was deleted; read nothing from it then.
        _text = State(initialValue: day.isAlive ? day.name : "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Day name", text: $text)
                .focused($isFocused)
                .onSubmit(save)
            if let problem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .onChange(of: text, check)
        .onChange(of: isFocused) { _, focused in
            if !focused { save() }
        }
        .onDisappear(perform: save)
    }

    // MARK: - Actions

    /// Runs on every keystroke. Saves nothing.
    private func check() {
        guard day.isAlive else { return }
        do {
            _ = try PlanEditor.validName(text, for: day, in: modelContext)
            problem = nil
        } catch let error as PlanEditorError {
            problem = error.localizedDescription
        } catch {
            appState.report(error, while: "check the day's name")
        }
    }

    private func save() {
        // The screen can also be going away because the day was deleted.
        guard day.isAlive, text != day.name else { return }
        do {
            try PlanEditor.rename(day, to: text, in: modelContext)
            text = day.name   // without the spaces around it
            problem = nil
        } catch let error as PlanEditorError {
            problem = error.localizedDescription
        } catch {
            appState.report(error, while: "rename the day")
        }
    }
}

#Preview {
    List {
        DayNameField(day: PreviewPlan.day(named: "Pull"))
    }
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
}
