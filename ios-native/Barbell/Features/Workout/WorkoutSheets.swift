import BarbellCore
import SwiftUI

/// The whole session at a glance: jump, reorder, link, remove.
struct WorkoutOverview: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                if let a = store.active {
                    Section {
                        ForEach(Array(a.entries.enumerated()), id: \.element.id) { i, e in
                            Button { store.go(to: i); dismiss() } label: {
                                HStack(spacing: Space.m) {
                                    ExerciseThumb(exercise: store.library[e.exercise], figure: store.state.body, size: 44)
                                    VStack(alignment: .leading, spacing: 2) { Text(store.library.name(e.exercise, entry: e)).style(.headline).lineLimit(2); Text("\(e.doneUnits) of \(e.units) sets" + (e.sg == nil ? "" : " · superset")).style(.callout, Palette.muted) }
                                    Spacer(); if !e.hasOpenSet { Image(systemName: "checkmark").foregroundStyle(Palette.yellow) }
                                }
                            }
                            .listRowBackground(i == a.cur ? Palette.elevated : Palette.surface)
                            .swipeActions { Button("Remove", systemImage: "trash", role: .destructive) { store.removeExercise(at: i) } }
                            .contextMenu {
                                Button("Move up", systemImage: "arrow.up") { store.moveExercise(at: i, up: true) }
                                Button("Move down", systemImage: "arrow.down") { store.moveExercise(at: i, up: false) }
                                if i > 0 { Button("Superset with the one above", systemImage: "link") { store.toggleSuperset(at: i) } }
                                Button("Remove", systemImage: "trash", role: .destructive) { store.removeExercise(at: i) }
                            }
                        }
                    } footer: { Text("Volume so far: \(a.volume.formatted(.number.precision(.fractionLength(0)))) \(store.state.unit). Touch and hold an exercise to move it.") }
                }
            }
            .scrollContentBackground(.hidden).navigationTitle("All exercises").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { DismissButton() } }
        }
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }
}

struct PlateSheet: View {
    @Environment(AppStore.self) private var store
    let total: Double, exercise: String
    var body: some View {
        let unit = store.state.unit, bar = store.state.bar(exercise) ?? 0, side = ExerciseLibrary.perSide(total: total, bar: bar), load = side.map { ExerciseLibrary.plates(perSide: $0, unit: unit) }
        VStack(spacing: Space.xl) {
            VStack(spacing: Space.xs) { Text("\(Format.number(total, places: 2)) \(unit)").font(.metric(40, .largeTitle)); Text("Bar \(Format.number(bar)) \(unit), then on each side").style(.callout, Palette.secondary) }
            if let load, !load.plates.isEmpty {
                HStack(spacing: 4) {
                    Capsule().fill(Palette.muted).frame(width: 40, height: 10)
                    ForEach(Array(load.plates.enumerated()), id: \.offset) { _, p in
                        Text(Format.number(p, places: 2)).font(.metric(13, .caption)).foregroundStyle(Palette.ink).minimumScaleFactor(0.5).lineLimit(1).frame(width: 36, height: 60 + 70 * min(1, p / (unit == "lb" ? 45 : 25))).background(Palette.yellow, in: .rect(cornerRadius: 6))
                    }
                    Capsule().fill(Palette.muted).frame(width: 18, height: 10)
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(load.plates.map { Format.number($0, places: 2) }.joined(separator: ", "))
                if load.rest > 0 { Text("\(Format.number(load.rest, places: 2)) \(unit) per side cannot be loaded with standard plates.").style(.callout, Palette.muted).multilineTextAlignment(.center) }
            } else { Text("Just the bar.").style(.body, Palette.secondary) }
            Stepper("Bar weight: \(Format.number(bar)) \(unit)", value: Binding { bar } set: { v in store.update { $0.barWeights[exercise] = v } }, in: 0...60, step: unit == "lb" ? 5 : 2.5).font(TextStyle.body.font)
        }
        .padding(Space.xl).presentationDragIndicator(.visible)
    }
}

/// What the session added up to. Shown once, right after it is saved.
struct FinishSummaryView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    let summary: AppStore.Summary
    @State private var isShown = false
    var body: some View {
        let w = summary.finished.workout, unit = store.state.unit
        ScrollView {
            VStack(spacing: Space.xl) {
                VStack(spacing: Space.m) {
                    Image(systemName: "checkmark").font(.system(size: 32, weight: .bold)).foregroundStyle(Palette.ink).frame(width: 76, height: 76).background(Palette.yellow, in: .circle).scaleEffect(isShown || reduce ? 1 : 0.7).opacity(isShown ? 1 : 0).accessibilityHidden(true)
                    Text("Workout saved").style(.display).accessibilityAddTraits(.isHeader).accessibilityIdentifier("summary-title")
                    Text("\(w.name ?? "Workout"). Training day \(summary.day) this week.").style(.body, Palette.secondary).multilineTextAlignment(.center)
                }
                Row {
                    StatTile(label: "Time", value: w.duration.map(Format.duration) ?? "—")
                    StatTile(label: "Sets", value: "\(w.workSetsDone)")
                    StatTile(label: "Volume", value: w.volume.formatted(.number.precision(.fractionLength(0))), unit: unit)
                }
                ReturnButton(workout: w) { dismiss() }
                if !records.isEmpty {
                    VStack(alignment: .leading, spacing: Space.m) {
                        SectionTitle("New records")
                        ForEach(records, id: \.0) { r in Label { VStack(alignment: .leading, spacing: 0) { Text(r.1).style(.headline); Text(r.2).style(.callout, Palette.muted) } } icon: { Image(systemName: "trophy.fill").foregroundStyle(Palette.yellow) } }
                    }
                    .card()
                }
                VStack(alignment: .leading, spacing: Space.m) { SectionTitle("Muscles trained"); BodyMapView(shades: BodyMapView.shades(store.state.load([w])), figure: store.state.body).frame(height: 220).frame(maxWidth: .infinity) }.card()
                Button("Done") { dismiss() }.buttonStyle(.primary).accessibilityIdentifier("summary-done")
            }
            .padding(Space.xl).column()
        }
        .page().presentationDragIndicator(.visible)
        .onAppear { withAnimation(Motion.calm(.spring(duration: 0.45, bounce: 0.3).delay(0.1), reduce)) { isShown = true } }
    }
    private var records: [(String, String, String)] {
        let f = summary.finished, lib = store.library, unit = store.state.unit
        return f.weightRecords.map { id in (id, lib.name(id), "Heaviest yet: \(Format.number(f.workout.entries.filter { $0.exercise == id }.map(lib.bestWeight).max() ?? 0)) \(unit)") }
            + f.estimateRecords.filter { !f.weightRecords.contains($0.id) }.map { ($0.id, lib.name($0.id), "Estimated one-rep max: \(Format.number($0.est)) \(unit), up from \(Format.number($0.previous))") }
    }
}
