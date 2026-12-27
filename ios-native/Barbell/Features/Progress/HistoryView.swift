import BarbellCore
import SwiftUI

struct HistoryView: View {
    @Environment(AppStore.self) private var store
    @State private var logsPast = false
    private struct Month: Identifiable { let id: String, title: String, workouts: [Workout] }
    private var months: [Month] {
        Dictionary(grouping: store.state.workouts) { String($0.d.prefix(7)) }.sorted { $0.key > $1.key }.map { key, list in
            Month(id: key, title: Day(key + "-01")?.noon.formatted(.dateTime.month(.wide).year()) ?? key, workouts: list.sorted { $0.time > $1.time })
        }
    }
    var body: some View {
        List {
            ForEach(months) { m in
                Section { ForEach(m.workouts) { w in NavigationLink(value: Route.workout(w.id)) { WorkoutRow(workout: w, chevron: false) }.accessibilityIdentifier("workout-\(w.id)").alignmentGuide(.listRowSeparatorLeading) { _ in 0 } } } header: { HStack { Text(m.title); Spacer(); Text("\(m.workouts.count)") }.textCase(nil) }
                    .listRowBackground(Palette.black).listRowSeparatorTint(Palette.border)
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden).page().navigationTitle("History").navigationBarTitleDisplayMode(.inline)
        .overlay { if store.state.workouts.isEmpty { EmptyMessage(title: "No workouts yet", text: "Every session you finish is kept here.", symbol: "clock") } }
        .toolbar { ToolbarItem(placement: .primaryAction) { Button("Log a past workout", systemImage: "plus") { logsPast = true }.disabled(store.active != nil) } }
        .sheet(isPresented: $logsPast) { PastWorkoutSheet() }
    }
}

struct WorkoutDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var asksToDelete = false
    var body: some View {
        if let w = store.state.workouts.first(where: { $0.id == id }) {
            let unit = store.state.unit
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xl) {
                    VStack(alignment: .leading, spacing: Space.xs) { Text(w.name ?? "Workout").style(.title); Text(w.date.formatted(.dateTime.weekday(.wide).day().month(.wide).year())).style(.callout, Palette.secondary) }
                    Row { StatTile(label: "Time", value: w.duration.map(Format.duration) ?? "—"); StatTile(label: "Sets", value: "\(w.workSetsDone)"); StatTile(label: "Volume", value: w.volume.formatted(.number.precision(.fractionLength(0))), unit: unit) }
                    ReturnButton(workout: w)
                    ForEach(w.entries) { e in LoggedEntry(entry: e, isRecord: w.prs?.contains(e.exercise) == true) }
                    if let n = w.note, !n.isEmpty { VStack(alignment: .leading, spacing: Space.s) { SectionTitle("Note"); Text(n).style(.body, Palette.secondary) } }
                    VStack(alignment: .leading, spacing: Space.m) { SectionTitle("Muscles trained"); BodyMapView(shades: BodyMapView.shades(store.state.load([w])), figure: store.state.body).frame(height: 220).frame(maxWidth: .infinity) }.card()
                }
                .padding(Space.page).column()
            }
            .page().navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("Workout options", systemImage: "ellipsis") {
                        Button("Do it again", systemImage: "arrow.clockwise") { store.repeatWorkout(w) }.disabled(store.active != nil)
                        Button("Edit sets", systemImage: "pencil") { store.editWorkout(w) }.disabled(store.active != nil)
                        ShareLink("Share as text", item: store.text(for: w))
                        Button("Delete", systemImage: "trash", role: .destructive) { asksToDelete = true }
                    }
                }
            }
            .alert("Delete this workout?", isPresented: $asksToDelete) { Button("Delete", role: .destructive) { dismiss(); store.update { $0.workouts.removeAll { $0.id == id } } }; Button("Cancel", role: .cancel) {} } message: { Text("Its sets leave your history and statistics. This cannot be undone.") }
        } else { EmptyMessage(title: "Workout not found", text: "It may have been deleted.", symbol: "questionmark").page() }
    }
}
private struct LoggedEntry: View {
    @Environment(AppStore.self) private var store
    let entry: Entry, isRecord: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            NavigationLink(value: Route.exercise(entry.exercise)) {
                HStack(spacing: Space.m) { ExerciseThumb(exercise: store.library[entry.exercise], figure: store.state.body, size: 40); Text(store.library.name(entry.exercise, entry: entry)).style(.headline).multilineTextAlignment(.leading); Spacer(minLength: 0); if isRecord { Image(systemName: "trophy.fill").foregroundStyle(Palette.yellow).accessibilityLabel("Record") } }
            }
            .buttonStyle(.pressable)
            ForEach(Array(entry.sets.enumerated()), id: \.element.id) { i, s in
                if s.hasWork { HStack(spacing: Space.m) { Text(s.isWarmup ? "W" : "\(entry.sets[..<i].filter { !$0.isWarmup }.count + 1)").font(.metric(14, .body)).foregroundStyle(s.isWarmup ? Palette.info : Palette.muted).frame(width: 24); Text(SetText.logged(s, entry.config, store.state, store.library)).style(.callout, s.isWarmup ? Palette.muted : Palette.text) }.accessibilityElement(children: .combine) }
            }
            if let n = entry.note, !n.isEmpty { Text(n).style(.callout, Palette.muted) }
        }
        .card(padding: Space.m)
    }
}
extension AppStore {
    /// The same exercises again, with today's targets.
    func repeatWorkout(_ w: Workout) {
        guard active == nil else { return }
        let known = (w.routineIds ?? []).filter { state.routine($0) != nil }
        start(known)
        if known.isEmpty { updateActive { a in a.name = w.name ?? a.name; a.entries = w.entries.filter { library[$0.exercise] != nil }.map { state.freestyleEntry($0.exercise) }; a.cur = 0 } }
    }
    /// Reopens a filed workout for correction. Saving replaces it; discarding leaves it as it was.
    func editWorkout(_ w: Workout) {
        guard active == nil else { return }
        var a = ActiveWorkout(d: w.d, start: w.time, routineIds: w.routineIds ?? [], name: w.name ?? "Workout", bw: w.bw, entries: w.entries)
        a.note = w.note; a.origin = w.origin; a.backfill = Backfill(durationMin: max(1, (w.duration ?? 3600) / 60), replaceId: w.id)
        setActive(a); isWorkoutOpen = true
    }
    func text(for w: Workout) -> String {
        ([w.name ?? "Workout", w.date.formatted(date: .long, time: .omitted), ""] + w.entries.flatMap { e in
            [library.name(e.exercise, entry: e)] + e.sets.filter(\.hasWork).map { "  " + ($0.isWarmup ? "Warm-up " : "") + SetText.logged($0, e.config, state, library) }
        }).joined(separator: "\n")
    }
}
