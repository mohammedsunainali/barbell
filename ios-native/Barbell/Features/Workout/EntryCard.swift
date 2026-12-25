import BarbellCore
import SwiftUI

/// One exercise in the running workout.
struct EntryCard: View {
    @Environment(AppStore.self) private var store
    let index: Int, entry: Entry, isCurrent: Bool, inSuperset: Bool, canDelete: Bool
    let present: (WorkoutSheet) -> Void
    /// The row being edited. Without a choice it is the next open one.
    @State private var picked: UUID?

    var body: some View {
        let lib = store.library, cfg = entry.config, mode = lib.mode(cfg)
        let open = entry.sets.first { !$0.done }?.id, focus = picked ?? open
        VStack(alignment: .leading, spacing: Space.l) {
            EntryHeader(index: index, entry: entry, inSuperset: inSuperset, present: present)
            EntryHints(entry: entry)
            VStack(spacing: Space.s) {
                ForEach(Array(entry.sets.enumerated()), id: \.element.id) { j, s in
                    SetRow(set: s, config: cfg, mode: s.mode(cfg), number: s.isWarmup ? nil : entry.sets[..<j].filter { !$0.isWarmup }.count + 1, isExpanded: focus == s.id, isNext: open == s.id,
                           place: (index, j), canDelete: entry.sets.count > 1, plates: lib.usesBar(entry.exercise) ? { present(.plates($0, entry.exercise)) } : nil) { picked = focus == s.id ? nil : s.id }
                }
            }
            HStack(spacing: Space.s) {
                Button { store.addSet(entry: index) } label: { Label("Set", systemImage: "plus") }.accessibilityLabel("Add set").accessibilityIdentifier("add-set-\(index)")
                if mode == .reps { Button { store.addWarmup(entry: index) } label: { Label("Warm-up", systemImage: "plus") }.accessibilityLabel("Add warm-up set") }
                Spacer(minLength: 0)
            }
            .buttonStyle(.secondaryCompact)
        }
        .onChange(of: open) { picked = nil }
        .simultaneousGesture(TapGesture().onEnded { if !isCurrent { store.go(to: index) } })
        .accessibilityElement(children: .contain)
    }
}

private struct EntryHeader: View {
    @Environment(AppStore.self) private var store
    let index: Int, entry: Entry, inSuperset: Bool
    let present: (WorkoutSheet) -> Void
    var body: some View {
        HStack(alignment: .top, spacing: Space.m) {
            Button { present(.detail(entry.exercise)) } label: { ExerciseThumb(exercise: store.library[entry.exercise], figure: store.state.body, size: 60) }.buttonStyle(.pressable).accessibilityLabel("How to do this exercise")
            VStack(alignment: .leading, spacing: 2) {
                if inSuperset { Label("Superset", systemImage: "link").style(.label, Palette.yellow) }
                Text(store.library.name(entry.exercise, entry: entry)).style(.title).minimumScaleFactor(0.75).lineLimit(3).accessibilityAddTraits(.isHeader).accessibilityIdentifier("exercise-name")
                if let t = entry.target { Text(store.library.line(t, unit: store.state.unit)).style(.callout, Palette.secondary) }
            }
            Spacer(minLength: 0)
            Menu("Exercise options", systemImage: "ellipsis") {
                Button("Swap exercise", systemImage: "arrow.left.arrow.right") { present(.swap(index)) }
                Button("How to do it", systemImage: "info.circle") { present(.detail(entry.exercise)) }
                Section {
                    Button("Move up", systemImage: "arrow.up") { store.moveExercise(at: index, up: true) }
                    Button("Move down", systemImage: "arrow.down") { store.moveExercise(at: index, up: false) }
                    if index > 0 { Button(isLinked ? "Leave superset" : "Superset with the one above", systemImage: "link") { store.toggleSuperset(at: index) } }
                }
                if store.library.mode(entry.config) == .reps { Toggle("Log each side", systemImage: "arrow.left.and.right", isOn: Binding { entry.sets.contains { $0.isPerSide } } set: { store.setPerSide($0, entry: index) }) }
                Button("Remove exercise", systemImage: "trash", role: .destructive) { store.removeExercise(at: index) }
            }
            .labelStyle(.iconOnly).font(.title3).foregroundStyle(Palette.secondary).frame(width: 44, height: 44).contentShape(.rect).accessibilityIdentifier("exercise-options-\(index)")
        }
    }
    private var isLinked: Bool { guard let g = entry.sg, let above = store.active?.entries[safe: index - 1] else { return false }; return above.sg == g }
}

/// Why today's numbers are what they are, what happened last time, and notes to self.
private struct EntryHints: View {
    @Environment(AppStore.self) private var store
    let entry: Entry
    var body: some View {
        let last = store.state.lastEntry(entry.exercise), note = store.state.exNotes[entry.exercise]
        if entry.plan?.reason != nil || last != nil || note != nil {
            VStack(alignment: .leading, spacing: Space.s) {
                if let r = entry.plan?.reason { hint(r, entry.plan?.kind == .up ? "arrow.up.right" : entry.plan?.kind == .deload ? "arrow.down.right" : "equal", Palette.yellow) }
                if let last { hint("Last time: " + last.sets.filter { !$0.isWarmup && $0.done }.prefix(5).map { short($0, last.target ?? entry.config) }.joined(separator: ", "), "clock.arrow.circlepath", Palette.muted) }
                if let note { hint(note, "note.text", Palette.info) }
            }
        }
    }
    private func hint(_ text: String, _ symbol: String, _ tint: Color) -> some View {
        Label { Text(text).style(.callout, Palette.secondary).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: symbol).font(.footnote.weight(.semibold)).foregroundStyle(tint) }
    }
    private func short(_ s: WorkoutSet, _ c: ExerciseConfig) -> String {
        switch s.mode(c) { case .cardio: "\(Format.number(s.min ?? 0)) min"; case .time: Format.clock(s.sec ?? 0); case .reps: (s.w ?? 0) > 0 ? "\(Format.number(s.w ?? 0, places: store.state.wdec))×\(Format.number(s.r ?? 0))" : Format.number(s.r ?? 0) }
    }
}

struct SetRow: View {
    @Environment(AppStore.self) private var store
    let set: WorkoutSet, config: ExerciseConfig, mode: LogMode, number: Int?, isExpanded: Bool, isNext: Bool
    let place: (entry: Int, set: Int), canDelete: Bool
    let plates: ((Double) -> Void)?
    let focus: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(spacing: Space.m) {
                Menu { SetMenu(set: set, mode: mode, place: place, canDelete: canDelete, plates: plates) } label: {
                    Text(number.map(String.init) ?? "W").font(.metric(16, .body)).foregroundStyle(number == nil ? Palette.info : Palette.secondary).frame(width: 36, height: 44).contentShape(.rect)
                }
                .accessibilityLabel(number.map { "Set \($0) options" } ?? "Warm-up options").accessibilityIdentifier("set-menu-\(place.entry)-\(place.set)")
                Button(action: focus) {
                    Text(set.done ? SetText.logged(set, config, store.state, store.library) : SetText.target(set, config, store.state, store.library))
                        .font(TextStyle.headline.font).monospacedDigit().foregroundStyle(set.done ? Palette.text : isNext ? Palette.text : Palette.secondary).multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityHint(isExpanded ? "Closes the editor" : "Edits this set").accessibilityIdentifier("set-\(place.entry)-\(place.set)")
                CheckButton(isDone: set.done, partly: set.hasWork && !set.done) { store.toggleSet(entry: place.entry, set: place.set) }
                    .accessibilityLabel(number.map { "Set \($0)" } ?? "Warm-up").accessibilityIdentifier("check-\(place.entry)-\(place.set)")
            }
            if isExpanded { SetEditor(set: set, config: config, mode: mode, place: place).transition(.opacity) }
        }
        .padding(.horizontal, Space.m).padding(.vertical, isExpanded ? Space.m : 2)
        .background(isExpanded ? Palette.elevated : Palette.surface, in: .rect(cornerRadius: Radius.card))
        .overlay { RoundedRectangle(cornerRadius: Radius.card).strokeBorder(isNext ? Palette.yellow : Palette.border, lineWidth: isNext ? 1.5 : 1) }
        .animation(Motion.standard, value: isExpanded)
    }
}
struct CheckButton: View {
    let isDone: Bool
    var partly = false
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 9).fill(isDone ? Palette.yellow : .clear)
                RoundedRectangle(cornerRadius: 9).strokeBorder(isDone ? .clear : partly ? Palette.yellow : Palette.muted, lineWidth: 1.5)
                Image(systemName: partly ? "circle.lefthalf.filled" : "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(partly ? Palette.yellow : Palette.ink).opacity(isDone || partly ? 1 : 0).scaleEffect(isDone || partly || reduce ? 1 : 0.6)
            }
            .frame(width: 34, height: 34).frame(width: 48, height: 48).contentShape(.rect)
        }
        .buttonStyle(.pressable).animation(Motion.calm(.spring(duration: 0.25, bounce: 0.3), reduce), value: isDone)
        .accessibilityValue(isDone ? "Done" : "Not done").accessibilityAddTraits(isDone ? .isSelected : [])
    }
}
private struct SetMenu: View {
    @Environment(AppStore.self) private var store
    let set: WorkoutSet, mode: LogMode, place: (entry: Int, set: Int), canDelete: Bool
    let plates: ((Double) -> Void)?
    var body: some View {
        Button(set.isWarmup ? "Make it a working set" : "Make it a warm-up", systemImage: "flame") { store.editSet(entry: place.entry, set: place.set) { $0.phase = $0.isWarmup ? nil : "warmup"; $0.warmup = nil } }
        if mode == .reps, !set.isWarmup {
            Section {
                if set.kind != .restpause { Button("Add drop", systemImage: "arrow.down.right") { store.editSet(entry: place.entry, set: place.set) { $0.addDrop() } } }
                if set.kind != .dropset { Button("Add rest-pause burst", systemImage: "pause") { store.editSet(entry: place.entry, set: place.set) { $0.addBurst(restSec: store.state.restPauseSec) } } }
                if set.kind != .straight { Button("Remove last extra", systemImage: "minus") { store.editSet(entry: place.entry, set: place.set) { $0.removeLastExtra() } } }
            }
        }
        if let plates, let w = set.w, w > 0 { Button("Plates to load", systemImage: "circle.circle") { plates(w) } }
        if canDelete { Button("Delete set", systemImage: "trash", role: .destructive) { store.removeSet(entry: place.entry, set: place.set) } }
    }
}

/// Large steppers for the set in hand. Tap a number to type it.
private struct SetEditor: View {
    @Environment(AppStore.self) private var store
    let set: WorkoutSet, config: ExerciseConfig, mode: LogMode, place: (entry: Int, set: Int)
    var body: some View {
        let step = store.state.loadStep(config)
        VStack(spacing: Space.m) {
            switch mode {
            case .cardio:
                ValueStepper(label: "Minutes", value: set.min ?? 0, step: 1, places: 1) { v in edit { $0.min = v } }
                ValueStepper(label: "Speed, km/h", value: set.speed ?? 0, step: 0.5, places: 1) { v in edit { $0.speed = v } }
            case .time:
                ValueStepper(label: "Seconds", value: set.sec ?? 0, step: 5, places: 0) { v in edit { $0.sec = v } }
                ValueStepper(label: "Weight, \(store.state.unit)", value: set.w ?? 0, step: step, places: 2) { v in edit { $0.w = v } }
            case .reps:
                if let both = set.sides {
                    ForEach(Side.allCases, id: \.self) { side in
                        VStack(alignment: .leading, spacing: Space.s) {
                            HStack { Text(side == .left ? "Left" : "Right").style(.headline); Spacer(); CheckButton(isDone: both[side].done) { store.toggleSet(entry: place.entry, set: place.set, side: side) }.accessibilityLabel(side == .left ? "Left side" : "Right side") }
                            ValueStepper(label: "Weight, \(store.state.unit)", value: both[side].w, step: step, places: 2) { v in edit { $0.edit(side) { $0.w = v } } }
                            ValueStepper(label: "Reps", value: both[side].r, step: 1, places: 0) { v in edit { $0.edit(side) { $0.r = v } } }
                        }
                    }
                } else {
                    ValueStepper(label: store.library.isAssisted(config) ? "Help, \(store.state.unit)" : store.library.isBodyweight(config) ? "Added, \(store.state.unit)" : "Weight, \(store.state.unit)", value: set.w ?? 0, step: step, places: 2) { v in edit { $0.w = v } }
                    ValueStepper(label: "Reps", value: set.r ?? 0, step: 1, places: 0) { v in edit { $0.r = v } }
                    ForEach(Array(set.dropList.enumerated()), id: \.offset) { k, d in
                        ValueStepper(label: "Drop \(k + 1), \(store.state.unit)", value: d.w, step: step, places: 2) { v in edit { $0.drops?[k].w = v } }
                        ValueStepper(label: "Drop \(k + 1), reps", value: d.r, step: 1, places: 0) { v in edit { $0.drops?[k].r = v } }
                    }
                    ForEach(Array(set.burstList.enumerated()), id: \.offset) { k, b in ValueStepper(label: "Burst \(k + 1), reps", value: b.r, step: 1, places: 0) { v in edit { s in s.r = max(0, (s.r ?? 0) - (s.clusters?[k].r ?? 0) + v); s.clusters?[k].r = v } } }
                }
            }
            if let scale = store.state.effortScale, !set.isWarmup { EffortRow(scale: scale, value: scale == .rir ? set.rir : set.rpe) { v in edit { if scale == .rir { $0.rir = v } else { $0.rpe = v } } } }
        }
    }
    private func edit(_ change: (inout WorkoutSet) -> Void) { store.editSet(entry: place.entry, set: place.set, change) }
}
private struct EffortRow: View {
    let scale: EffortScale, value: Double?
    let change: (Double?) -> Void
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) { Text(scale == .rir ? "Reps left" : "Effort").style(.callout, Palette.secondary); Text(scale.name).style(.caption, Palette.muted) }
            Spacer()
            RepeatButton(symbol: "minus", label: "Less", size: 48) { change(scale.step(value, up: false)) }
            Text(value.map { Format.number($0) } ?? "—").font(.metric(22, .title2)).foregroundStyle(Palette.text).frame(minWidth: 84)
            RepeatButton(symbol: "plus", label: "More", size: 48) { change(scale.step(value, up: true)) }
        }
    }
}

struct ValueStepper: View {
    let label: String, value: Double, step: Double, places: Int
    var minimum = 0.0
    let change: (Double) -> Void
    @State private var text = ""
    @FocusState private var typing: Bool
    var body: some View {
        Row {
            Text(label).style(.callout, Palette.secondary).lineLimit(2).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
            HStack(spacing: Space.s) {
            RepeatButton(symbol: "minus", label: "Less", size: 48) { set(Progression.addStep(value, -step, grid: step)) }.accessibilityLabel("Less \(label)").accessibilityIdentifier("less-\(label)")
            TextField("", text: $text).keyboardType(places == 0 ? .numberPad : .decimalPad).multilineTextAlignment(.center).font(.metric(22, .title2)).foregroundStyle(typing ? Palette.yellow : Palette.text).focused($typing)
                .minimumScaleFactor(0.6).frame(width: 84).frame(minHeight: 48).background(Palette.black.opacity(0.4), in: .rect(cornerRadius: Radius.small))
                .accessibilityLabel(label).accessibilityIdentifier("value-\(label)")
            RepeatButton(symbol: "plus", label: "More", size: 48) { set(Progression.addStep(value, step, grid: step)) }.accessibilityLabel("More \(label)").accessibilityIdentifier("more-\(label)")
            }
        }
        .onAppear { text = shown }
        .onChange(of: value) { if !typing { text = shown } }
        .onChange(of: typing) { _, on in
            if on { DispatchQueue.main.async { UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil) } } else { commit() }
        }
        .onDisappear { if typing { commit() } }
        .toolbar { if typing { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { typing = false }.fontWeight(.semibold) } } }
    }
    private var shown: String { Format.number(value, places: places) }
    private func set(_ v: Double) { change(min(9999, max(minimum, v))) }
    /// Something that is not a number leaves the value as it was.
    private func commit() { if let v = NumberField.parse(text), v >= minimum, v < 10_000 { let r = places == 0 ? v.rounded() : (v * 100).rounded() / 100; if r != value { set(r) } }; text = shown }
}

extension AppStore {
    func setPerSide(_ on: Bool, entry i: Int) {
        updateActive { a in
            guard a.entries.indices.contains(i) else { return }
            for j in a.entries[i].sets.indices where !a.entries[i].sets[j].hasWork {
                if on, !a.entries[i].sets[j].isPerSide { a.entries[i].sets[j] = a.entries[i].sets[j].split() }
                else if !on, a.entries[i].sets[j].isPerSide { a.entries[i].sets[j].sides = nil }
            }
        }
        feedback.play(.select)
    }
}
