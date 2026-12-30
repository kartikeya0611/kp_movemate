import SwiftUI
import WorkoutCore

/// The chips and rows of "All exercises". Tapping an exercise that has been done opens it.
struct ProgressExerciseList: View {
    let days: [ProgressDay]
    let selectedDay: ProgressDay.ID?
    let rows: [ProgressRow]
    let select: (ProgressDay.ID) -> Void

    var body: some View {
        VStack(spacing: 10) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(days) { day in
                            ProgressChip(title: day.name, isSelected: day.id == selectedDay) { select(day.id) }
                        }
                    }
                    .padding(.horizontal)
                }
                .scrollIndicators(.hidden)
                // The day chosen at first may be beyond the edge.
                .onChange(of: selectedDay, initial: true) {
                    if let selectedDay { proxy.scrollTo(selectedDay) }
                }
            }
            if !rows.isEmpty {
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { Divider() }
                        if let best = row.best {
                            NavigationLink(value: ProgressRoute.exercise(row.id)) {
                                ProgressLine {
                                    Text(row.name)
                                } detail: {
                                    Text(best)
                                }
                            }
                            .buttonStyle(.plain)
                        } else {
                            ProgressLine {
                                Text(row.name)
                            } detail: {
                                Text("Not done yet")
                                    .font(.footnote)
                                    .foregroundStyle(Theme.secondaryText)
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .background(Theme.surface, in: .rect(cornerRadius: 16))
                .padding(.horizontal)
            }
        }
        .padding(.bottom)
    }
}

#Preview {
    @Previewable @State var selectedDay: ProgressDay.ID? = PreviewProgress.days.first?.id
    NavigationStack {
        ScrollView {
            ProgressExerciseList(
                days: PreviewProgress.days, selectedDay: selectedDay, rows: PreviewProgress.rows
            ) { selectedDay = $0 }
        }
        .navigationTitle("All exercises")
    }
}
