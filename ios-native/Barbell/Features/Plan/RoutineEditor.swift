import BarbellCore
import SwiftUI

struct RoutineEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var sheet: Sheet?
    @State private var name = ""
    @State private var asksToDelete = false
    enum Sheet: Identifiable, Hashable { case add, edit(Int), swap(Int), icon; var id: Self { self } }

    var body: some View {
        if let r = store.state.routine(id) {
            List {
                Section {
                    HStack(spacing: Space.m) {
                        Button { sheet = .icon } label: { IconTile(symbol: r.symbol, size: 52) }.buttonStyle(.plain).accessibilityLabel("Change icon")
                        TextField("Routine name", text: $name).font(TextStyle.heading.font).submitLabel(.done).accessibilityIdentifier("routine-name")
                    }
                    if !r.ex.isEmpty { Text("\(r.ex.count) exercises · about \(store.state.minutes([r])) min").style(.callout, Palette.muted) }
                }
                .listRowBackground(Palette.surface)
                Section {
                    ForEach(Array(r.ex.enumerated()), id: \.element.id) { i, e in
                        Button { sheet = .edit(i) } label: { RoutineExerciseRow(config: e, linked: e.sg != nil) }.accessibilityIdentifier("config-\(e.id)")
                            .swipeActions { Button("Remove", systemImage: "trash", role: .destructive) { change { $0.ex.remove(at: i) } } }
                            .contextMenu {
                                Button("Swap", systemImage: "arrow.left.arrow.right") { sheet = .swap(i) }
                                if i > 0 { Button(e.sg != nil && e.sg == r.ex[i - 1].sg ? "Leave superset" : "Superset with the one above", systemImage: "link") { link(i) } }
                                Button("Remove", systemImage: "trash", role: .destructive) { change { $0.ex.remove(at: i) } }
                            }
                    }
                    .onMove { from, to in change { $0.ex.move(fromOffsets: from, toOffset: to) } }
                    Button { sheet = .add } label: { Label("Add exercise", systemImage: "plus") }.style(.headline, Palette.yellow).frame(minHeight: 44).accessibilityIdentifier("routine-add")
                } header: { Text("Exercises").textCase(nil) } footer: { if r.ex.count > 1 { Text("Touch and hold an exercise to swap or link it. Use Edit to change the order.") } }
                .listRowBackground(Palette.surface)
                if !r.ex.isEmpty {
                    Section { BodyMapView(shades: BodyMapView.shades(store.state.load(r)), figure: store.state.body).frame(height: 200).frame(maxWidth: .infinity) } header: { Text("Muscles").textCase(nil) }.listRowBackground(Palette.surface)
                }
                Section {
                    Picker("Progression", selection: Binding { r.prog ?? "" } set: { v in change { $0.prog = v.isEmpty ? nil : v } }) { Text("Automatic").tag(""); ForEach(Policy.allCases) { Text($0.name).tag($0.rawValue) } }
                    Toggle("Leave out of progression", isOn: Binding { r.excludeFromProgression == true } set: { v in change { $0.excludeFromProgression = v ? true : nil } })
                } footer: { Text(r.prog.flatMap(Policy.init)?.summary ?? "Each exercise follows the rule that fits how it is logged.") }
                .listRowBackground(Palette.surface)
                Section { Button("Delete routine", role: .destructive) { asksToDelete = true } }.listRowBackground(Palette.surface)
            }
            .scrollContentBackground(.hidden).page().navigationTitle(r.name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if r.ex.count > 1 { ToolbarItem(placement: .primaryAction) { EditButton() } }
                ToolbarItem(placement: .primaryAction) { Button("Start") { store.start([id]) }.disabled(store.active != nil || r.ex.isEmpty) }
            }
            .onAppear { name = r.name }.onChange(of: name) { _, n in let t = n.trimmingCharacters(in: .whitespaces); if !t.isEmpty, t != r.name { change { $0.name = String(t.prefix(60)) } } }
            .sheet(item: $sheet) { s in
                switch s {
                case .add: ExercisePicker(title: "Add exercise", excluding: Set(r.ex.map(\.id))) { x in change { $0.ex.append(store.library.defaultConfig(x)) } }
                case .swap(let i): ExercisePicker(title: "Swap exercise", similarTo: r.ex[safe: i]?.id, excluding: Set(r.ex.map(\.id))) { x in change { r in var n = store.library.defaultConfig(x); if let o = r.ex[safe: i] { n.sets = o.sets; n.restSec = o.restSec; n.sg = o.sg; if n.mode == o.mode { n.reps = o.reps; n.repsMin = o.repsMin }; r.ex[i] = n } } }
                case .edit(let i): if let e = r.ex[safe: i] { ConfigEditor(config: e, routine: r) { new in change { r in if let j = r.ex.firstIndex(where: { $0.id == e.id }) { r.ex[j] = new } } } }
                case .icon: IconPicker(chosen: r.symbol) { s in change { $0.emoji = s } }.presentationDetents([.medium])
                }
            }
            .alert("Delete routine?", isPresented: $asksToDelete) { Button("Delete", role: .destructive) { dismiss(); store.update { $0.removeRoutine(id) } }; Button("Cancel", role: .cancel) {} } message: { Text("It leaves your plan. Logged workouts stay in your history.") }
        } else { EmptyMessage(title: "Routine not found", text: "It may have been deleted.", symbol: "questionmark").page() }
    }
    private func change(_ c: (inout Routine) -> Void) {
        store.update { s in
            guard let i = s.routines.firstIndex(where: { $0.id == id }) else { return }
            c(&s.routines[i])
            for (j, g) in SessionFlow.cleaned(s.routines[i].ex.map(\.sg)).enumerated() { s.routines[i].ex[j].sg = g }
        }
    }
    private func link(_ i: Int) {
        change { r in
            let g = r.ex.map(\.sg), on = g[i] != nil && g[i] == g[i - 1]
            for (j, id) in (on ? SessionFlow.unlinked(g, i) : SessionFlow.linked(g, above: i)).enumerated() { r.ex[j].sg = id }
        }
        store.feedback.play(.select)
    }
}
private struct RoutineExerciseRow: View {
    @Environment(AppStore.self) private var store
    let config: ExerciseConfig, linked: Bool
    var body: some View {
        HStack(spacing: Space.m) {
            ExerciseThumb(exercise: store.library[config.id], figure: store.state.body, size: 44)
            VStack(alignment: .leading, spacing: 2) { Text(store.library.name(config.id)).style(.headline).lineLimit(2); Text(store.library.line(config, unit: store.state.unit, places: store.state.wdec)).style(.callout, Palette.muted) }
            Spacer(minLength: 0); if linked { Image(systemName: "link").foregroundStyle(Palette.yellow).accessibilityLabel("Superset") }
        }
    }
}
private struct IconPicker: View {
    @Environment(\.dismiss) private var dismiss
    let chosen: String
    let pick: (String) -> Void
    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 60))], spacing: Space.m) {
                ForEach(Routine.symbols, id: \.self) { s in Button { pick(s); dismiss() } label: { IconTile(symbol: s, size: 60, tint: s == chosen ? Palette.yellow : Palette.secondary).overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(s == chosen ? Palette.yellow : .clear, lineWidth: 1.5) } }.buttonStyle(.pressable).accessibilityLabel(s.replacingOccurrences(of: ".", with: " ")) }
            }
            .padding(Space.xl)
        }
        .presentationDragIndicator(.visible)
    }
}

/// Targets for one exercise in a routine.
struct ConfigEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var c: ExerciseConfig
    let routine: Routine
    let save: (ExerciseConfig) -> Void
    init(config: ExerciseConfig, routine: Routine, save: @escaping (ExerciseConfig) -> Void) { _c = State(initialValue: config); self.routine = routine; self.save = save }

    var body: some View {
        let lib = store.library, mode = lib.mode(c), unit = store.state.unit, step = store.state.loadStep(c), policy = store.state.policy(c, routine)
        NavigationStack {
            Form {
                Group {
                Section {
                    ValueStepper(label: "Sets", value: Double(c.sets ?? 3), step: 1, places: 0, minimum: 1) { c.sets = Int($0) }
                    switch mode {
                    case .reps:
                        ValueStepper(label: policy == .double ? "Reps, top" : "Reps", value: c.reps ?? 10, step: 1, places: 0, minimum: 1) { c.reps = $0; if let low = c.repsMin, low > $0 { c.repsMin = $0 } }
                        if policy == .double { ValueStepper(label: "Reps, bottom", value: c.repsMin ?? max(1, (c.reps ?? 10) - 2), step: 1, places: 0, minimum: 1) { c.repsMin = min($0, c.reps ?? 10) } }
                        ValueStepper(label: lib.isBodyweight(c) ? "Added, \(unit)" : "Weight, \(unit)", value: c.weight ?? 0, step: step, places: 2) { c.weight = $0 }
                    case .time:
                        ValueStepper(label: "Seconds", value: c.sec ?? 45, step: 5, places: 0, minimum: 5) { c.sec = $0 }
                        ValueStepper(label: "Weight, \(unit)", value: c.weight ?? 0, step: step, places: 2) { c.weight = $0 }
                    case .cardio:
                        ValueStepper(label: "Minutes", value: c.min ?? 20, step: 1, places: 0, minimum: 1) { c.min = $0 }
                        ValueStepper(label: "Speed, km/h", value: c.speed ?? 8, step: 0.5, places: 1) { c.speed = $0 }
                    }
                } footer: { if mode == .reps, !lib.isBodyweight(c), (c.weight ?? 0) == 0 { Text("No starting weight yet. Log one in your first session and BARBELL builds from it.") } }
                Section("Rest") {
                    Toggle("Use the standard rest (\(Format.clock(store.state.restSec)))", isOn: Binding { c.restSec == nil } set: { c.restSec = $0 ? nil : store.state.restSec })
                    if let r = c.restSec { ValueStepper(label: "Seconds", value: r, step: 15, places: 0) { c.restSec = $0 } }
                }
                Section {
                    if mode == .reps {
                        ValueStepper(label: "Warm-up sets", value: Double(c.warmupSets ?? 0), step: 1, places: 0) { c.warmupSets = $0 == 0 ? nil : min(5, Int($0)) }
                        Toggle("Log each side", isOn: Binding { c.side == true } set: { c.side = $0 ? true : nil })
                    }
                    Picker("Log as", selection: Binding { mode } set: { m in var n = lib.defaultConfig(c.id, mode: m); n.sets = c.sets; n.restSec = c.restSec; n.sg = c.sg; n.note = c.note; c = n }) { Text("Weight and reps").tag(LogMode.reps); Text("Time").tag(LogMode.time); Text("Cardio").tag(LogMode.cardio) }
                }
                if mode != .cardio {
                    Section {
                        Picker("Progression", selection: Binding { c.prog ?? "" } set: { c.prog = $0.isEmpty ? nil : $0 }) { Text("Same as routine").tag(""); ForEach(Policy.allowed(mode)) { Text($0.name).tag($0.rawValue) } }
                        if policy != .off, mode == .reps { ValueStepper(label: "Step, \(unit)", value: store.state.weightStep(c), step: 0.5, places: 2) { c.inc = $0 > 0 ? $0 : nil } }
                    } footer: { Text(policy.summary) }
                }
                if mode == .reps {
                    Section {
                        Picker("Last set", selection: Binding { c.intensifier?.type ?? .straight } set: { t in c.intensifier = t == .straight ? nil : t == .dropset ? Intensifier(type: .dropset, count: 2, pct: 20) : Intensifier(type: .restpause, restSec: store.state.restPauseSec, totalReps: (c.reps ?? 10) * 2) }) { Text("Normal").tag(SetKind.straight); Text("Drop set").tag(SetKind.dropset); Text("Rest-pause").tag(SetKind.restpause) }
                    }
                }
                Section("Note") { TextField("Cues for this routine", text: Binding { c.note ?? "" } set: { c.note = $0.isEmpty ? nil : String($0.prefix(300)) }, axis: .vertical).lineLimit(1...4) }
                }
                .listRowBackground(Palette.surface)
            }
            .scrollContentBackground(.hidden).page().navigationTitle(lib.name(c.id)).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil); DispatchQueue.main.async { save(c); store.feedback.play(.commit); dismiss() } } }
            }
        }
    }
}
