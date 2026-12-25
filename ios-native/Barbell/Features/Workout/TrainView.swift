import BarbellCore
import SwiftUI

/// Where training starts: today's session, any routine, an empty one, or a workout from the past.
struct TrainView: View {
    @Environment(AppStore.self) private var store
    @State private var path: [Route] = []
    @State private var logsPast = false
    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xl) {
                    if let a = store.active {
                        VStack(alignment: .leading, spacing: Space.l) {
                            HStack(spacing: Space.l) {
                                ProgressRing(value: a.units == 0 ? 0 : Double(a.doneUnits) / Double(a.units)).frame(width: 56, height: 56)
                                VStack(alignment: .leading, spacing: 2) { Text(a.name).style(.title).lineLimit(2).minimumScaleFactor(0.7); Text("\(a.doneUnits) of \(a.units) sets done").style(.callout, Palette.secondary) }
                            }
                            Button { store.isWorkoutOpen = true } label: { Label("Continue workout", systemImage: "play.fill") }.buttonStyle(.primary)
                        }
                        .card()
                    } else {
                        VStack(spacing: Space.s) {
                            Button { store.start([]) } label: { Label("Start empty workout", systemImage: "plus") }.buttonStyle(.primary).accessibilityIdentifier("empty-workout")
                            Row {
                                Button { logsPast = true } label: { Label("Log past", systemImage: "clock.arrow.circlepath") }.buttonStyle(.secondary)
                                Button { path.append(.library) } label: { Label("Exercises", systemImage: "list.bullet") }.buttonStyle(.secondary).accessibilityIdentifier("library")
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: Space.m) {
                        SectionTitle("Your routines")
                        if store.state.routines.isEmpty {
                            EmptyMessage(title: "No routines yet", text: "Build a plan and your sessions appear here, ready to start.", symbol: "dumbbell") { Button("Build my plan") { store.tab = .plan }.buttonStyle(.secondaryCompact) }.card()
                        }
                        ForEach(store.state.routines) { r in RoutineStartRow(routine: r, minutes: store.state.minutes([r]), last: last(r.id), canStart: store.active == nil && !r.ex.isEmpty, open: { path.append(.routine(r.id)) }) { store.start([r.id]) } }
                    }
                }
                .padding(.horizontal, Space.page).padding(.vertical, Space.l).column()
            }
            .page().navigationTitle("Workout").modifier(Routes())
            .sheet(isPresented: $logsPast) { PastWorkoutSheet() }
        }
    }
    private func last(_ id: String) -> Day? { store.state.workouts.last { ($0.routineIds ?? [$0.routineId].compactMap { $0 }).contains(id) }.flatMap { Day($0.d) } }
}
private struct RoutineStartRow: View {
    let routine: Routine, minutes: Int, last: Day?, canStart: Bool
    let open: () -> Void, start: () -> Void
    var body: some View {
        Row(spacing: Space.m) {
            Button(action: open) {
                HStack(spacing: Space.m) {
                    IconTile(symbol: routine.symbol)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(routine.name).style(.headline).multilineTextAlignment(.leading)
                        Text(routine.ex.isEmpty ? "No exercises yet" : "\(routine.ex.count) exercises · \(minutes) min").style(.callout, Palette.muted)
                        if let last { Text("Last trained \(last.noon.formatted(.relative(presentation: .named)))").style(.caption, Palette.muted) }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.pressable)
            Button("Start", action: start).buttonStyle(.primaryCompact).disabled(!canStart).fixedSize().accessibilityLabel("Start \(routine.name)")
        }
        .card(padding: Space.m)
    }
}
/// A workout done without the phone. It is filed on its own date and claims no records.
struct PastWorkoutSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var date = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
    @State private var minutes = 60
    @State private var routine: String?
    var body: some View {
        NavigationStack {
            Form {
                Group {
                DatePicker("When", selection: $date, in: ...Date())
                Stepper("\(minutes) minutes", value: $minutes, in: 5...300, step: 5)
                Picker("Routine", selection: $routine) { Text("None").tag(String?.none); ForEach(store.state.routines) { Text($0.name).tag(String?.some($0.id)) } }
                }
                .listRowBackground(Palette.surface)
            }
            .scrollContentBackground(.hidden).navigationTitle("Log a past workout").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Continue") { dismiss(); store.startPast([routine].compactMap { $0 }, day: Day(date), at: date, minutes: Double(minutes)) } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
