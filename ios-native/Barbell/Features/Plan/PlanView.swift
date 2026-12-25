import BarbellCore
import SwiftUI

struct PlanView: View {
    @Environment(AppStore.self) private var store
    @State private var path: [Route] = []
    @State private var isBuilding = false
    @State private var picksStarter = false
    @State private var editsDay: Weekday?
    struct Weekday: Identifiable { let id: Int }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xl) {
                    if store.state.routines.isEmpty {
                        VStack(spacing: Space.s) {
                            EmptyMessage(title: "No plan yet", text: "Answer a few questions and get a week that fits, or start from a classic.", symbol: "calendar.badge.plus")
                            Button("Build my plan") { isBuilding = true }.buttonStyle(.primary).accessibilityIdentifier("build-plan")
                            Button("Start from a classic plan") { picksStarter = true }.buttonStyle(.secondary)
                            Button("Create a routine") { create() }.buttonStyle(.secondary).accessibilityIdentifier("create-routine")
                        }
                    } else {
                        WeekPlan { editsDay = Weekday(id: $0) }
                        RoutineCards(open: { path.append(.routine($0)) }, create: create)
                    }
                }
                .padding(.horizontal, Space.page).padding(.vertical, Space.l).column()
            }
            .page().navigationTitle("Plan").modifier(Routes())
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("Add", systemImage: "plus") {
                        Button("New routine", systemImage: "square.and.pencil") { create() }
                        Button("Build a new plan", systemImage: "wand.and.stars") { isBuilding = true }
                        Button("Classic plans", systemImage: "books.vertical") { picksStarter = true }
                        Button("Exercises", systemImage: "list.bullet") { path.append(.library) }
                    }
                    .accessibilityIdentifier("plan-add")
                }
            }
            .fullScreenCover(isPresented: $isBuilding) { OnboardingView(rebuild: true) { isBuilding = false } }
            .sheet(isPresented: $picksStarter) { StarterPlansSheet() }
            .sheet(item: $editsDay) { DayRoutinesSheet(weekday: $0.id).presentationDetents([.medium, .large]) }
        }
    }
    private func create() {
        let r = Routine(name: "New routine", emoji: "dumbbell.fill")
        store.update { $0.routines.append(r) }; path.append(.routine(r.id))
    }
}

private struct WeekPlan: View {
    @Environment(\.dynamicTypeSize) private var size
    @Environment(AppStore.self) private var store
    let edit: (Int) -> Void
    var body: some View {
        let s = store.state, today = Day.today.weekday
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle("Your week")
            VStack(spacing: 0) {
                ForEach(Array(Day.order(s.weekStart).enumerated()), id: \.element) { i, d in
                    let list = (s.week[d] ?? []).compactMap { s.routine($0) }
                    if i > 0 { Divider().overlay(Palette.border) }
                    Button { edit(d) } label: {
                        HStack(spacing: Space.m) {
                            Text(Day.names[d].prefix(3)).style(.headline, d == today ? Palette.yellow : Palette.secondary).lineLimit(1).fixedSize().frame(minWidth: size.isAccessibilitySize ? 88 : 48, alignment: .leading)
                            Text(list.isEmpty ? "Rest" : list.map(\.name).joined(separator: " + ")).style(.body, list.isEmpty ? Palette.muted : Palette.text).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            if !list.isEmpty, !size.isAccessibilitySize { Text("\(s.minutes(list)) min").style(.caption, Palette.muted) }
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted).accessibilityHidden(true)
                        }
                        .frame(minHeight: 52).contentShape(.rect)
                    }
                    .buttonStyle(.pressable).accessibilityElement(children: .combine).accessibilityLabel("\(Day.names[d]), \(list.isEmpty ? "rest" : list.map(\.name).joined(separator: " and "))").accessibilityAddTraits(.isButton)
                }
            }
            .padding(.horizontal, Space.l).padding(.vertical, Space.xs).background(Palette.surface, in: .rect(cornerRadius: Radius.card)).overlay { RoundedRectangle(cornerRadius: Radius.card).strokeBorder(Palette.border) }
        }
    }
}
private struct RoutineCards: View {
    @Environment(AppStore.self) private var store
    let open: (String) -> Void, create: () -> Void
    @State private var deleting: Routine?
    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle("Routines")
            ForEach(store.state.routines) { r in
                Button { open(r.id) } label: {
                    HStack(spacing: Space.m) {
                        IconTile(symbol: r.symbol)
                        VStack(alignment: .leading, spacing: 2) { Text(r.name).style(.headline).multilineTextAlignment(.leading); Text(r.ex.isEmpty ? "No exercises yet" : "\(r.ex.count) exercises · about \(store.state.minutes([r])) min").style(.callout, Palette.muted) }
                        Spacer(minLength: 0); Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
                    }
                    .card(padding: Space.m)
                }
                .buttonStyle(.pressable).accessibilityIdentifier("routine-\(r.name)")
                .contextMenu {
                    Button("Start", systemImage: "play") { store.start([r.id]) }.disabled(store.active != nil || r.ex.isEmpty)
                    Button("Duplicate", systemImage: "plus.square.on.square") { store.update { s in if let i = s.routines.firstIndex(where: { $0.id == r.id }) { var c = r; c.id = newID(); c.gen = nil; c.name = "\(r.name) copy"; s.routines.insert(c, at: i + 1) } } }
                    Button("Delete", systemImage: "trash", role: .destructive) { deleting = r }
                }
            }
            Button(action: create) { Label("New routine", systemImage: "plus") }.buttonStyle(.secondary)
        }
        .alert("Delete routine?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }, presenting: deleting) { r in Button("Delete", role: .destructive) { store.update { $0.removeRoutine(r.id) } }; Button("Cancel", role: .cancel) {} } message: { Text("“\($0.name)” leaves your plan. Logged workouts stay in your history.") }
    }
}
/// Which routines a weekday holds, every week.
private struct DayRoutinesSheet: View {
    @Environment(AppStore.self) private var store
    let weekday: Int
    var body: some View {
        let chosen = store.state.week[weekday] ?? []
        NavigationStack {
            List {
                Section {
                    ForEach(store.state.routines) { r in
                        let on = chosen.contains(r.id)
                        Button { toggle(r.id, on) } label: { HStack(spacing: Space.m) { Image(systemName: r.symbol).foregroundStyle(Palette.yellow).frame(width: 28); Text(r.name).style(.headline); Spacer(); if on { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Palette.yellow) } } }.accessibilityAddTraits(on ? .isSelected : [])
                    }
                } footer: { Text("Nothing chosen means rest. You can pick more than one.") }.listRowBackground(Palette.surface)
            }
            .scrollContentBackground(.hidden).navigationTitle("Every \(Day.names[weekday])").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { DismissButton() } }
        }
        .presentationDragIndicator(.visible)
        .onDisappear { Task { await store.alerts.syncReminders(store.state) } }
    }
    private func toggle(_ id: String, _ on: Bool) {
        store.update { s in let list = (s.week[weekday] ?? []).filter { $0 != id } + (on ? [] : [id]); s.week[weekday] = list.isEmpty ? nil : list }
        store.feedback.play(.select)
    }
}
private struct StarterPlansSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: StarterPlan?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Space.s) {
                    ForEach(StarterPlan.all) { p in OptionRow(option: Option(id: p.id, title: p.name, detail: "\(p.days) days. \(p.summary)"), selected: chosen?.id == p.id) { chosen = p } }
                }
                .padding(Space.page).column()
            }
            .page().navigationTitle("Classic plans").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { DismissButton(title: "Cancel") } }
            .safeAreaInset(edge: .bottom) {
                if let chosen {
                    VStack(spacing: Space.s) {
                        Button("Add and plan my week") { add(chosen, true) }.buttonStyle(.primary)
                        if !store.state.week.isEmpty { Button("Add, keep days already planned") { add(chosen, false) }.buttonStyle(.secondary) }
                    }
                    .padding(Space.page).column().background(.bar)
                }
            }
        }
    }
    private func add(_ p: StarterPlan, _ replace: Bool) { store.update { $0.apply(p, replaceWeek: replace) }; store.feedback.play(.commit); dismiss() }
}
