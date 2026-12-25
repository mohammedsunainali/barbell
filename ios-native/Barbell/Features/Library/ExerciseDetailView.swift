import BarbellCore
import Charts
import SwiftUI

struct ExerciseDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let id: String
    /// Offered when the exercise was opened from a place that can use it.
    var add: (() -> Void)?
    @State private var history: ExerciseHistory?
    @State private var isEditing = false
    @State private var isDeleting = false

    var body: some View {
        let exercise = store.library[id]
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                if let exercise {
                    ExerciseHeader(exercise: exercise, figure: store.state.body)
                    if let h = history, !h.sessions.isEmpty { ExerciseHistorySection(history: h, id: id, unit: store.state.unit) }
                    ExerciseSteps(steps: store.library.steps(for: id), description: exercise.desc)
                    ExerciseNote(id: id)
                } else { EmptyMessage(title: "Exercise not found", text: "It may have been deleted.", symbol: "questionmark") }
            }
            .padding(.horizontal, Space.page).padding(.vertical, Space.l)
        }
        .page().navigationTitle(exercise?.name ?? "").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if let add { Button("Add to workout", action: add).buttonStyle(.primary).padding(.horizontal, Space.page).padding(.vertical, Space.s).background(.bar) }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                let on = store.state.favEx.contains(id)
                Button(on ? "Remove from favourites" : "Add to favourites", systemImage: on ? "star.fill" : "star") {
                    store.update { s in if on { s.favEx.removeAll { $0 == id } } else { s.favEx.append(id) } }
                    store.feedback.play(.select)
                }
                .contentTransition(.symbolEffect(.replace))
            }
            if exercise?.isCustom == true {
                ToolbarItem(placement: .primaryAction) {
                    Menu("More", systemImage: "ellipsis") {
                        Button("Edit", systemImage: "pencil") { isEditing = true }
                        Button("Delete", systemImage: "trash", role: .destructive) { isDeleting = true }
                    }
                }
            }
        }
        .task(id: store.state.workouts.count) { let (s, id) = (store.state, id); history = await Task.detached { s.history(id) }.value }
        .sheet(isPresented: $isEditing) { CustomExerciseEditor(existing: exercise) { _ in } }
        .confirmationDialog("Delete this exercise?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Delete exercise", role: .destructive) { if store.deleteCustomExercise(id) { dismiss() } }
        } message: { Text(store.active?.entries.contains { $0.exercise == id } == true ? "It is part of the workout you are doing. Finish that first." : "It leaves your routines. Workouts you already logged keep their sets.") }
    }
}

private struct ExerciseHeader: View {
    let exercise: Exercise, figure: String
    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            BodyMapView(shades: exercise.muscles, figure: figure).frame(height: 230).frame(maxWidth: .infinity).padding(.vertical, Space.s).card(padding: Space.m)
            VStack(alignment: .leading, spacing: Space.s) {
                Text(exercise.name).style(.title).accessibilityAddTraits(.isHeader)
                Text([Format.title(exercise.bp), Format.title(exercise.eq)].filter { !$0.isEmpty }.joined(separator: " · ")).style(.callout, Palette.muted)
            }
            VStack(alignment: .leading, spacing: Space.s) {
                MuscleLine(title: "Main muscles", muscles: exercise.primaryMuscles, tint: Palette.yellow)
                MuscleLine(title: "Also working", muscles: exercise.secondaryMuscles, tint: Palette.yellowDeep.opacity(0.6))
            }
        }
    }
}
private struct MuscleLine: View {
    let title: LocalizedStringKey, muscles: [Muscle], tint: Color
    var body: some View {
        if !muscles.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                Circle().fill(tint).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(title).style(.callout, Palette.muted)
                Text(muscles.map(\.name).formatted(.list(type: .and, width: .narrow))).style(.callout)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
private struct ExerciseSteps: View {
    let steps: [String], description: String?
    var body: some View {
        if let description, !description.isEmpty { VStack(alignment: .leading, spacing: Space.s) { SectionTitle("Notes"); Text(description).style(.body, Palette.secondary) } }
        if !steps.isEmpty {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle("How to do it")
                ForEach(Array(steps.enumerated()), id: \.offset) { i, text in
                    HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                        Text("\(i + 1)").font(.metric(15, .body)).foregroundStyle(Palette.yellow).frame(minWidth: 18, alignment: .leading)
                        Text(text).style(.body, Palette.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
/// A note that comes back every time the exercise does.
private struct ExerciseNote: View {
    @Environment(AppStore.self) private var store
    let id: String
    @State private var text = ""
    @FocusState private var focused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionTitle("Your note")
            TextField("Seat height, grip, cues…", text: $text, axis: .vertical).lineLimit(2...6).font(TextStyle.body.font).focused($focused).padding(Space.m).background(Palette.surface, in: .rect(cornerRadius: Radius.card)).overlay { RoundedRectangle(cornerRadius: Radius.card).strokeBorder(focused ? Palette.yellow : Palette.border) }
        }
        .onAppear { text = store.state.exNotes[id] ?? "" }
        .onChange(of: focused) { _, on in if !on { save() } }
        .onDisappear(perform: save)
    }
    private func save() {
        let t = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        if t != store.state.exNotes[id] ?? "" { store.update { $0.exNotes[id] = t.isEmpty ? nil : t } }
    }
}

private struct ExerciseHistorySection: View {
    let history: ExerciseHistory, id: String, unit: String
    @State private var shows1RM = false
    private var points: [SeriesPoint] { shows1RM ? history.estimates : history.points }
    private var suffix: String { shows1RM || history.metric == .weight ? unit : history.metric == .reps ? "reps" : history.metric == .sec ? "s" : "min" }
    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle("Your progress")
            HStack(spacing: Space.s) {
                StatTile(label: "Best", value: Format.number(history.best), unit: history.metric == .weight ? unit : history.metric == .reps ? "reps" : history.metric == .sec ? "s" : "min")
                if let e = history.estimates.map(\.value).max() { StatTile(label: "Est. 1-rep max", value: Format.number(e), unit: unit) }
                StatTile(label: "Sessions", value: "\(history.sessions.count)")
            }
            if history.points.count > 1 {
                VStack(alignment: .leading, spacing: Space.s) {
                    if history.estimates.count > 1 {
                        Picker("Chart", selection: $shows1RM) { Text("Best set").tag(false); Text("Est. 1-rep max").tag(true) }.pickerStyle(.segmented)
                    }
                    LineSeries(points: points, unit: suffix, title: shows1RM ? "Estimated one-rep max" : "Best set").frame(height: 180)
                }
                .card()
            }
        }
    }
}

/// One value over time: a line, its dots, and the value under the finger.
struct LineSeries: View {
    let points: [SeriesPoint], unit: String, title: String
    var goal: Double?
    @State private var picked: Date?
    var body: some View {
        let near = picked.flatMap { d in points.min { abs($0.date.timeIntervalSince(d)) < abs($1.date.timeIntervalSince(d)) } }
        let values = points.map(\.value) + [goal].compactMap { $0 }, low = values.min() ?? 0, high = values.max() ?? 1, pad = max((high - low) * 0.15, 1)
        Chart {
            if let goal { RuleMark(y: .value("Goal", goal)).foregroundStyle(Palette.info).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4])).annotation(position: .top, alignment: .leading) { Text("Goal").style(.caption, Palette.info) } }
            ForEach(points) { p in
                LineMark(x: .value("Date", p.date), y: .value(title, p.value)).foregroundStyle(Palette.yellow).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                if points.count < 40 { PointMark(x: .value("Date", p.date), y: .value(title, p.value)).foregroundStyle(Palette.yellow).symbolSize(18) }
            }
            if let near {
                RuleMark(x: .value("Date", near.date)).foregroundStyle(Palette.border)
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        VStack(spacing: 0) { Text("\(Format.number(near.value)) \(unit)").font(.metric(15, .body)).foregroundStyle(Palette.text); Text(near.date, format: .dateTime.day().month().year()).style(.caption, Palette.muted) }
                            .padding(Space.s).background(Palette.elevated, in: .rect(cornerRadius: Radius.small))
                    }
                PointMark(x: .value("Date", near.date), y: .value(title, near.value)).foregroundStyle(Palette.text).symbolSize(60)
            }
        }
        .chartYScale(domain: (low - pad)...(high + pad)).chartXSelection(value: $picked)
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { AxisGridLine().foregroundStyle(Palette.border); AxisValueLabel().foregroundStyle(Palette.muted) } }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(Palette.muted) } }
        .sensoryFeedback(.selection, trigger: near?.date)
        .accessibilityLabel(title)
    }
}
