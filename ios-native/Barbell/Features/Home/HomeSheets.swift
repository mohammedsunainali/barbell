import BarbellCore
import SwiftUI

/// What a single day holds. Changes here touch that date only, never the weekly plan.
struct DaySheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let day: Day
    var body: some View {
        let set = store.state.dayPlan[day.iso], weekly = store.state.week[day.weekday]?.compactMap { store.state.routine($0)?.name } ?? []
        let logged = store.state.workouts.filter { $0.d == day.iso }
        NavigationStack {
            List {
                if !logged.isEmpty { Section("Trained") { ForEach(logged) { w in WorkoutRow(workout: w, chevron: false) } }.listRowBackground(Palette.surface) }
                if day >= .today {
                    Section {
                        choice(weekly.isEmpty ? "Rest, as planned" : AppState.sessionName(weekly) ?? "", "Weekly plan", "calendar", on: set == nil) { $0.dayPlan[day.iso] = nil }
                        if !weekly.isEmpty { choice("Rest day", "Skip training on this day", "moon.fill", on: set == "rest") { $0.dayPlan[day.iso] = "rest" } }
                    }
                    .listRowBackground(Palette.surface)
                    if !store.state.routines.isEmpty {
                        Section("Do another routine") { ForEach(store.state.routines) { r in choice(r.name, "\(r.ex.count) exercises", r.symbol, on: set == r.id) { $0.dayPlan[day.iso] = r.id } } }.listRowBackground(Palette.surface)
                    }
                    if let (routine, free) = movable {
                        Section { Button { move(routine, to: free) } label: { Label(free == day.adding(1) ? "Move to tomorrow" : "Move to \(Day.names[free.weekday])", systemImage: "arrow.turn.up.right") } }
                            footer: { if free != day.adding(1) { Text("Tomorrow already has training.") } }.listRowBackground(Palette.surface)
                    }
                } else if logged.isEmpty { Text("No workout logged.").style(.body, Palette.muted).listRowBackground(Palette.surface) }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(day.noon.formatted(.dateTime.weekday(.wide).day().month(.wide))).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { DismissButton() } }
        }
        .presentationDragIndicator(.visible)
    }
    private func choice(_ title: String, _ detail: String, _ symbol: String, on: Bool, _ change: @escaping (inout AppState) -> Void) -> some View {
        Button {
            store.update(change); store.feedback.play(.select); Task { await store.alerts.syncReminders(store.state) }; dismiss()
        } label: {
            HStack(spacing: Space.m) {
                Image(systemName: symbol).foregroundStyle(Palette.yellow).frame(width: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) { Text(title).style(.headline); Text(detail).style(.callout, Palette.muted) }
                Spacer(); if on { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Palette.yellow) }
            }
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
    /// What is left of today, and the next day it fits on. A day set by hand holds one routine, so two are moved one at a time.
    private var movable: (Routine, Day)? {
        let home = store.state.home(day, active: store.active != nil)
        guard day == .today, home.kind == .planned, home.routines.count == 1, let free = store.state.nextFreeDay(after: day) else { return nil }
        return (home.routines[0], free)
    }
    private func move(_ r: Routine, to free: Day) {
        store.update { $0.dayPlan[day.iso] = "rest"; $0.dayPlan[free.iso] = r.id }
        store.feedback.play(.commit); Task { await store.alerts.syncReminders(store.state) }; dismiss()
    }
}

/// A session on top of the plan.
struct ExtraWorkoutSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let today: Day
    var body: some View {
        let planned = store.state.home(today, active: false).routines.map(\.id), others = store.state.routines.filter { !planned.contains($0.id) && !$0.ex.isEmpty }
        NavigationStack {
            List {
                Section { row("Freestyle workout", "Start now and pick exercises as you go", "shuffle") { store.start([]) } }.listRowBackground(Palette.surface)
                if !others.isEmpty {
                    Section("Start one of your routines") { ForEach(others) { r in row(r.name, "\(r.ex.count) exercises · about \(store.state.minutes([r])) min", r.symbol) { store.start([r.id]) } } }.listRowBackground(Palette.surface)
                    if !planned.isEmpty { Section("Train it together with today’s session") { ForEach(others) { r in row(r.name, "Adds \(r.ex.count) exercises", "plus") { store.start(planned + [r.id]) } } }.listRowBackground(Palette.surface) }
                }
            }
            .scrollContentBackground(.hidden).navigationTitle("Add extra workout").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { DismissButton(title: "Cancel") } }
        }
        .presentationDragIndicator(.visible)
    }
    private func row(_ title: String, _ detail: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button { dismiss(); action() } label: {
            HStack(spacing: Space.m) { Image(systemName: symbol).foregroundStyle(Palette.yellow).frame(width: 28).accessibilityHidden(true); VStack(alignment: .leading, spacing: 0) { Text(title).style(.headline); Text(detail).style(.callout, Palette.muted) } }
        }
    }
}

struct WeighInSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let start: (Double?) -> Void
    @State private var weight: Double?
    var body: some View {
        VStack(spacing: Space.l) {
            Text("What do you weigh today?").style(.heading)
            WeightStepper(value: $weight, unit: store.state.unit)
            Button("Save and start") { store.logBodyWeight(weight); dismiss(); start(weight) }.buttonStyle(.primary).disabled(weight == nil)
            Button("Skip") { dismiss(); start(nil) }.style(.callout, Palette.secondary).buttonStyle(.quietWide)
        }
        .padding(Space.xl).onAppear { weight = store.state.latestBodyWeight?.w }.presentationDragIndicator(.visible)
    }
}
/// A big number with plus and minus, for body weight.
struct WeightStepper: View {
    @Binding var value: Double?
    let unit: String
    var step = 0.1
    var body: some View {
        HStack(spacing: Space.l) {
            RepeatButton(symbol: "minus", label: "Less") { value = max(0, (((value ?? 70) - step) * 10).rounded() / 10) }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                TextField("—", value: $value, format: .number.precision(.fractionLength(0...1))).keyboardType(.decimalPad).multilineTextAlignment(.center).font(.metric(44, .largeTitle)).fixedSize().contentTransition(.numericText()).accessibilityIdentifier("weight-value")
                Text(unit).style(.heading, Palette.muted)
            }
            .frame(maxWidth: .infinity)
            RepeatButton(symbol: "plus", label: "More") { value = (((value ?? 70) + step) * 10).rounded() / 10 }
        }
    }
}
/// Steps once on a tap and keeps going while held, faster after a second.
struct RepeatButton: View {
    let symbol: String, label: LocalizedStringKey
    var size: CGFloat = 52
    let action: () -> Void
    @State private var count = 0
    var body: some View {
        Button { action(); count += 1 } label: { Image(systemName: symbol).font(.title3.weight(.semibold)).foregroundStyle(Palette.text).frame(width: size, height: size).background(Palette.elevated, in: .rect(cornerRadius: Radius.card)).overlay { RoundedRectangle(cornerRadius: Radius.card).strokeBorder(Palette.border) } }
            .buttonStyle(.pressable).buttonRepeatBehavior(.enabled).sensoryFeedback(.selection, trigger: count).accessibilityLabel(label)
    }
}
