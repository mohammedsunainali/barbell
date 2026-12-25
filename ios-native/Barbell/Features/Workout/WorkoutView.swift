import BarbellCore
import SwiftUI

/// The running workout. One exercise (or superset) at a time, with everything needed for the next set
/// at the bottom, where the thumb is.
struct WorkoutView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var sheet: WorkoutSheet?
    @State private var asksToFinish = false
    @State private var asksToDiscard = false

    var body: some View {
        NavigationStack {
            if let a = store.active {
                let units = SessionFlow.units(a.entries), unit = SessionFlow.unit(units, of: a.cur)
                Group {
                    if a.entries.isEmpty {
                        EmptyMessage(title: "Pick your first exercise", text: "Sets, weights and rest appear here as you add exercises.", symbol: "dumbbell") { Button { sheet = .add } label: { Label("Add exercise", systemImage: "plus") }.buttonStyle(.primaryCompact).accessibilityIdentifier("add-first") }
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: Space.xl) {
                                ExerciseStrip(active: a, units: units) { store.go(to: $0) }
                                ForEach(unit.filter { a.entries.indices.contains($0) }, id: \.self) { i in
                                    EntryCard(index: i, entry: a.entries[i], isCurrent: i == a.cur, inSuperset: unit.count > 1, canDelete: true) { sheet = $0 }.id(a.entries[i].id)
                                }
                                Button { sheet = .add } label: { Label("Add exercise", systemImage: "plus") }.buttonStyle(.secondary).accessibilityIdentifier("add-exercise")
                                WorkoutNote()
                            }
                            .padding(.horizontal, Space.page).padding(.top, Space.s).padding(.bottom, Space.l).column()
                            .animation(Motion.calm(Motion.standard, reduce), value: a.cur).animation(Motion.calm(Motion.standard, reduce), value: a.entries.map(\.sets.count))
                        }
                        .scrollDismissesKeyboard(.interactively)
                        .safeAreaInset(edge: .bottom, spacing: 0) { WorkoutDock(active: a) { asksToFinish = true } }
                    }
                }
                .page().navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Minimise", systemImage: "chevron.down") { store.isWorkoutOpen = false }.accessibilityHint("The workout keeps running").accessibilityIdentifier("minimise") }
                    ToolbarItem(placement: .principal) {
                        VStack(spacing: 0) {
                            Text(a.name).font(TextStyle.headline.font).lineLimit(1)
                            if let b = a.backfill { Text("\(Day(a.d)?.noon.formatted(.dateTime.day().month()) ?? "") · \(Int(b.durationMin)) min").style(.caption, Palette.muted) }
                            else { Text(timerInterval: a.startDate...a.startDate.addingTimeInterval(12 * 3600), countsDown: false).font(.caption.monospacedDigit()).foregroundStyle(Palette.muted) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Menu("Workout options", systemImage: "ellipsis") {
                            Button("All exercises", systemImage: "list.bullet") { sheet = .overview }
                            Button("Ask the coach", systemImage: "sparkles") { sheet = .coach }
                            Menu("Start a rest", systemImage: "timer") { ForEach([30, 60, 90, 120, 180], id: \.self) { s in Button(Format.clock(Double(s))) { store.startRest(Double(s)) } } }
                            Button("Finish workout", systemImage: "flag.checkered") { asksToFinish = true }
                            Button("Discard workout", systemImage: "trash", role: .destructive) { asksToDiscard = true }
                        }
                        .accessibilityIdentifier("workout-options")
                    }
                }
                .sheet(item: $sheet) { s in sheetView(s) }
                .confirmationDialog(finishTitle(a), isPresented: $asksToFinish, titleVisibility: .visible) {
                    if a.doneUnits > 0 { Button("Finish and save") { Task { await store.finishWorkout() } } } else { Button("Discard workout", role: .destructive) { store.discardWorkout() } }
                    Button("Keep training", role: .cancel) {}
                } message: { Text(finishText(a)) }
                .alert("Discard this workout?", isPresented: $asksToDiscard) { Button("Discard", role: .destructive) { store.discardWorkout() }; Button("Keep training", role: .cancel) {} } message: { Text(a.doneUnits == 0 ? "Nothing is logged yet." : "\(a.doneUnits) logged \(a.doneUnits == 1 ? "set" : "sets") will be deleted. This cannot be undone.") }
            }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = store.state.keepAwake }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
    private func finishTitle(_ a: ActiveWorkout) -> String { a.doneUnits == 0 ? "Nothing logged yet" : a.doneUnits < a.units ? "Finish early?" : "Finish workout?" }
    private func finishText(_ a: ActiveWorkout) -> String {
        a.doneUnits == 0 ? "Tick at least one set to save this workout, or discard it." : a.doneUnits < a.units ? "\(a.units - a.doneUnits) sets are not done. They are left out, and the \(a.doneUnits) you did are saved." : "All \(a.units) sets are done."
    }
    @ViewBuilder private func sheetView(_ s: WorkoutSheet) -> some View {
        switch s {
        case .add: ExercisePicker(title: "Add exercise") { store.addExercise($0) }
        case .swap(let i): ExercisePicker(title: "Swap exercise", similarTo: store.active?.entries[safe: i]?.exercise, excluding: Set(store.active?.entries.map(\.exercise) ?? [])) { store.swapExercise(at: i, with: $0) }
        case .detail(let id): NavigationStack { ExerciseDetailView(id: id).toolbar { ToolbarItem(placement: .cancellationAction) { DismissButton() } } }
        case .overview: WorkoutOverview()
        case .plates(let w, let id): PlateSheet(total: w, exercise: id).presentationDetents([.medium])
        case .coach: NavigationStack { CoachView().modifier(Routes()).toolbar { ToolbarItem(placement: .cancellationAction) { DismissButton() } } }
        }
    }
}
enum WorkoutSheet: Identifiable, Hashable { case add, swap(Int), detail(String), overview, plates(Double, String), coach; var id: Self { self } }
extension Collection { subscript(safe i: Index) -> Element? { indices.contains(i) ? self[i] : nil } }

/// Every exercise as a segment: filled as its sets are done, tapped to jump.
private struct ExerciseStrip: View {
    let active: ActiveWorkout, units: [[Int]]
    let go: (Int) -> Void
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Array(units.enumerated()), id: \.offset) { n, unit in
                        let list = unit.compactMap { active.entries[safe: $0] }, total = list.reduce(0) { $0 + $1.units }, done = list.reduce(0) { $0 + $1.doneUnits }, on = unit.contains(active.cur)
                        Button { go(unit.first { active.entries[$0].hasOpenSet } ?? unit[0]) } label: {
                            ZStack {
                                ProgressRing(value: total == 0 ? 0 : Double(done) / Double(total), line: 3)
                                if done == total, total > 0 { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Palette.yellow) } else { Text("\(n + 1)").font(.metric(15, .body, weight: .semibold)).foregroundStyle(on ? Palette.text : Palette.muted) }
                            }
                            .frame(width: 38, height: 38).padding(4).background(on ? Palette.elevated : .clear, in: .circle)
                        }
                        .buttonStyle(.pressable).id(n).accessibilityLabel("Exercise \(n + 1)").accessibilityValue("\(done) of \(total) sets done").accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
            .onChange(of: active.cur) { withAnimation(Motion.standard) { proxy.scrollTo(units.firstIndex { $0.contains(active.cur) } ?? 0, anchor: .center) } }
        }
    }
}

private struct WorkoutNote: View {
    @Environment(AppStore.self) private var store
    @State private var text = ""
    @FocusState private var focused: Bool
    var body: some View {
        TextField("Note for this workout", text: $text, axis: .vertical).lineLimit(1...5).font(TextStyle.callout.font).focused($focused).padding(Space.m).background(Palette.surface, in: .rect(cornerRadius: Radius.card))
            .onAppear { text = store.active?.note ?? "" }
            .onChange(of: focused) { _, on in if !on { store.updateActive { $0.note = text.isEmpty ? nil : String(text.prefix(1000)) } } }
    }
}

/// The bottom of the screen: rest while resting, and the one button for the next set.
private struct WorkoutDock: View {
    @Environment(AppStore.self) private var store
    let active: ActiveWorkout
    let finish: () -> Void
    /// While the keyboard is up the set being typed needs the room.
    @State private var isTyping = false
    /// A phone on its side has no height to spare: rest and the button share a row.
    @Environment(\.verticalSizeClass) private var height
    var body: some View {
        ZStack { if !isTyping { dock } }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in isTyping = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in isTyping = false }
    }
    private var dock: some View {
        (height == .compact ? AnyLayout(HStackLayout(spacing: Space.l)) : AnyLayout(VStackLayout(spacing: Space.s))) {
            if let r = active.rest { RestBar(rest: r) }
            if let n = next {
                Button { complete(n) } label: { Text(title(n)).lineLimit(1).minimumScaleFactor(0.7) }.buttonStyle(.primary).accessibilityIdentifier("complete-set")
            } else { Button("Finish workout", action: finish).buttonStyle(.primary).accessibilityIdentifier("finish") }
        }
        .padding(.horizontal, Space.page).padding(.top, Space.m).padding(.bottom, Space.s).column()
        .background { Rectangle().fill(.bar).ignoresSafeArea() }.overlay(alignment: .top) { Divider().overlay(Palette.border) }
    }
    private struct Next { let entry: Int, set: Int, side: Side? }
    private var next: Next? {
        func open(_ i: Int) -> Next? {
            guard let e = active.entries[safe: i], let j = e.sets.firstIndex(where: { !$0.done }) else { return nil }
            return Next(entry: i, set: j, side: e.sets[j].sides.map { $0.L.done ? .right : .left })
        }
        return open(active.cur) ?? SessionFlow.nextUnfinished(active.entries, from: active.cur)?.lazy.compactMap(open).first
    }
    private func title(_ n: Next) -> String {
        let e = active.entries[n.entry], s = e.sets[n.set]
        let what = s.isWarmup ? "warm-up" : "set \(e.sets[..<n.set].filter { !$0.isWarmup }.count + 1)", side = n.side.map { $0 == .left ? ", left" : ", right" } ?? ""
        return n.entry == active.cur ? "Complete \(what)\(side)" : "Next: \(store.library.name(e.exercise))"
    }
    private func complete(_ n: Next) { if n.entry == active.cur { store.toggleSet(entry: n.entry, set: n.set, side: n.side) } else { store.go(to: n.entry) } }
}

private struct RestBar: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var size
    let rest: RestTimer
    var body: some View {
        Row {
            TimelineView(.animation(minimumInterval: 0.25)) { t in
                let left = max(0, rest.endsAt.timeIntervalSince(t.date))
                HStack(spacing: Space.m) {
                    ProgressRing(value: rest.total > 0 ? left / rest.total : 0, line: 4).frame(width: 36, height: 36)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Format.clock(left.rounded(.up))).font(.metric(24, .title2)).foregroundStyle(Palette.text).lineLimit(1).fixedSize().accessibilityIdentifier("rest-clock")
                        Text("Rest").style(.caption, Palette.muted)
                    }
                }
            }
            if !size.isAccessibilitySize { Spacer(minLength: 0) }
            HStack(spacing: Space.s) {
            Button("−15") { store.addRest(-15) }.accessibilityLabel("15 seconds less")
            Button("+15") { store.addRest(15) }.accessibilityLabel("15 seconds more")
            Button("Skip") { store.skipRest() }.accessibilityLabel("Skip rest").accessibilityIdentifier("skip-rest")
            }
            .lineLimit(1).minimumScaleFactor(0.6)
        }
        .buttonStyle(.secondaryCompact)
        .task(id: rest.endsAt) {
            let wait = rest.endsAt.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            if !Task.isCancelled { store.restFinished() }
        }
    }
}
