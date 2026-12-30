import SwiftData
import SwiftUI
import WorkoutCore

/// Adds or corrects one body weight entry. Nothing is saved until Save.
struct BodyWeightForm: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Nil for a new entry.
    private let entryID: UUID?
    @State private var date: Date
    @State private var weightText: String
    @State private var waistText: String

    init(target: BodyWeightFormTarget) {
        entryID = target.id
        switch target {
        case .add(let latestWeightKg):
            _date = State(initialValue: .now)
            _weightText = State(initialValue: Self.text(latestWeightKg))
            _waistText = State(initialValue: "")
        case .edit(let entry):
            _date = State(initialValue: entry.date)
            _weightText = State(initialValue: Self.text(entry.weightKg))
            _waistText = State(initialValue: Self.text(entry.waistCm))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                    numberRow(
                        "Weight", text: $weightText, unit: "kg", spokenUnit: "kilograms",
                        hint: Self.isBlank(weightText) || weight != nil
                            ? nil : Self.hint(BodyWeightLog.weightRange, "kg")
                    )
                    numberRow(
                        "Waist (optional)", text: $waistText, unit: "cm", spokenUnit: "centimetres",
                        hint: isWaistValid ? nil : Self.hint(BodyWeightLog.waistRange, "cm")
                    )
                }
                .listRowBackground(Theme.surface)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Body weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: dismiss.callAsFunction)
                        .tint(Theme.bright)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .tint(Theme.bright)
                        .disabled(weight == nil || !isWaistValid)
                }
            }
        }
        .tint(Theme.accent)
        // The app's error alert can't appear over a sheet, so the sheet shows its own.
        .workoutErrorAlert()
    }

    private func numberRow(
        _ title: String, text: Binding<String>, unit: String, spokenUnit: String, hint: String?
    ) -> some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 10))
        return VStack(alignment: .leading, spacing: 4) {
            layout {
                Text(title)
                    .accessibilityHidden(true)
                HStack(spacing: 6) {
                    TextField(title, text: text, prompt: Text(verbatim: ""))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(isStacked ? .leading : .trailing)
                        .frame(minHeight: 44)
                        .accessibilityLabel("\(title), \(spokenUnit)")
                    Text(unit)
                        .foregroundStyle(Theme.secondaryText)
                        .accessibilityHidden(true)
                }
            }
            if let hint {
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(Theme.softRed)
            }
        }
    }

    // MARK: - Values

    /// Nil while the text isn't an accepted weight.
    private var weight: Double? {
        BodyWeightLog.number(from: weightText).flatMap { BodyWeightLog.weightRange.contains($0) ? $0 : nil }
    }

    /// Nil when empty, and while the text isn't an accepted waist.
    private var waist: Double? {
        BodyWeightLog.number(from: waistText).flatMap { BodyWeightLog.waistRange.contains($0) ? $0 : nil }
    }

    private var isWaistValid: Bool {
        Self.isBlank(waistText) || waist != nil
    }

    /// "20 to 300 kg".
    private static func hint(_ range: ClosedRange<Double>, _ unit: String) -> String {
        "\(WorkoutSummary.formatWeight(range.lowerBound)) to \(WorkoutSummary.formatWeight(range.upperBound)) \(unit)"
    }

    private static func isBlank(_ text: String) -> Bool {
        text.allSatisfy(\.isWhitespace)
    }

    /// With the decimal mark of the user's keyboard.
    private static func text(_ value: Double?) -> String {
        value?.formatted(.number.grouping(.never).precision(.fractionLength(0...2))) ?? ""
    }

    private func save() {
        guard let weight, isWaistValid else { return }
        let now = Date.now
        do {
            try BodyWeightLog.save(
                id: entryID,
                // The picker chooses a day and keeps the entry's time, which may still be to come today.
                date: min(date, now),
                weightKg: weight, waistCm: waist, now: now, in: modelContext
            )
            dismiss()
        } catch {
            appState.report(error, while: "save your body weight")
        }
    }
}

#Preview("Add") {
    BodyWeightForm(target: .add(latestWeightKg: 80.4))
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}

#Preview("Edit") {
    BodyWeightForm(target: .edit(PreviewProgress.bodyWeights[0]))
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}
