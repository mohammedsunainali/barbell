import BarbellCore
import Charts
import SwiftUI

struct ProgressTab: View {
    @Environment(AppStore.self) private var store
    @State private var path: [Route] = []
    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.state.workouts.isEmpty {
                    EmptyMessage(title: "Nothing to show yet", text: "Finish your first workout and your progress starts here.", symbol: "chart.bar") { Button("Go to Home") { store.tab = .home }.buttonStyle(.secondaryCompact) }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: Space.xl) {
                            ProgressOverview()
                            WeeklyChart()
                            RecoveryCard { path.append(.muscles) }
                            StrengthCard(open: { path.append(.exercise($0)) }, all: { path.append(.records) })
                            if store.state.effortScale != nil { EffortCard() }
                            VStack(spacing: Space.s) {
                                link("Body weight", "scalemass.fill", .bodyWeight); link("Workout history", "clock.arrow.circlepath", .history)
                            }
                        }
                        .padding(.horizontal, Space.page).padding(.vertical, Space.l)
                    }
                }
            }
            .page().navigationTitle("Progress").modifier(Routes())
        }
    }
    private func link(_ t: LocalizedStringKey, _ symbol: String, _ r: Route) -> some View {
        Button { path.append(r) } label: { HStack(spacing: Space.m) { IconTile(symbol: symbol, size: 40); Text(t).style(.headline); Spacer(); Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted) }.card(padding: Space.m) }.buttonStyle(.pressable)
    }
}

private struct ProgressOverview: View {
    @Environment(AppStore.self) private var store
    var body: some View {
        let s = store.state, month = s.workouts(inLast: 28), before = s.workouts(inLast: 56).count - month.count, streak = s.streakWeeks()
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(spacing: Space.s) {
                StatTile(label: "Streak", value: "\(streak)", unit: streak == 1 ? "week" : "weeks", icon: "flame.fill")
                StatTile(label: "Last 28 days", value: "\(month.count)", unit: month.count == 1 ? "workout" : "workouts", icon: "calendar")
            }
            if before > 0 || month.count > 0 {
                let d = month.count - before
                Label(d == 0 ? "The same as the 28 days before." : "\(abs(d)) \(d > 0 ? "more" : "fewer") than the 28 days before.", systemImage: d > 0 ? "arrow.up.right" : d < 0 ? "arrow.down.right" : "equal").style(.callout, Palette.secondary)
            }
        }
    }
}

private struct WeeklyChart: View {
    enum Metric: String, CaseIterable, Identifiable { case workouts = "Workouts", volume = "Volume", sets = "Sets", minutes = "Minutes"; var id: String { rawValue } }
    @Environment(AppStore.self) private var store
    @State private var metric = Metric.workouts
    @State private var bars: [WeekBar] = []
    @State private var picked: Date?
    private func value(_ b: WeekBar) -> Double { switch metric { case .workouts: Double(b.workouts); case .volume: b.volume; case .sets: Double(b.sets); case .minutes: b.minutes } }
    var body: some View {
        let hit = picked.flatMap { d in bars.last { $0.start.noon.addingTimeInterval(-43200) <= d } }
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle("12 weeks")
                if let b = hit ?? bars.last { Text("\(value(b).formatted(.number.precision(.fractionLength(0))))\(metric == .volume ? " " + store.state.unit : metric == .minutes ? " min" : "")").font(.metric(17, .body)).foregroundStyle(Palette.yellow).contentTransition(.numericText()); Text(hit == nil ? "this week" : "week of \(b.start.noon.formatted(.dateTime.day().month()))").style(.caption, Palette.muted) }
            }
            Picker("Show", selection: $metric) { ForEach(Metric.allCases) { Text(LocalizedStringKey($0.rawValue)).tag($0) } }.pickerStyle(.segmented)
            Chart(bars) { b in
                BarMark(x: .value("Week", b.start.noon, unit: .weekOfYear), y: .value(metric.rawValue, value(b)), width: .ratio(0.6)).cornerRadius(4).foregroundStyle(b.id == (hit ?? bars.last)?.id ? Palette.yellow : Palette.yellow.opacity(0.35))
            }
            .chartXSelection(value: $picked)
            .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { AxisGridLine().foregroundStyle(Palette.border); AxisValueLabel().foregroundStyle(Palette.muted) } }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(Palette.muted) } }
            .frame(height: 170).sensoryFeedback(.selection, trigger: hit?.id).animation(Motion.standard, value: metric)
        }
        .card().task(id: store.state.workouts.count) { bars = store.state.weekBars(12) }
    }
}

private struct RecoveryCard: View {
    @Environment(AppStore.self) private var store
    let open: () -> Void
    @State private var fatigue: [Muscle: Double] = [:]
    var body: some View {
        let tired = Muscle.allCases.filter { Recovery.state(fatigue[$0] ?? 0) == .fatigued }.sorted { fatigue[$0]! > fatigue[$1]! }
        Button(action: open) {
            VStack(alignment: .leading, spacing: Space.m) {
                HStack { Text("Recovery").style(.heading); Spacer(); Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted) }
                HStack(spacing: Space.l) {
                    BodyMapView(shades: fatigue, figure: store.state.body).frame(width: 150, height: 130)
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(tired.isEmpty ? "Ready to train" : "Still tired").style(.headline)
                        Text(tired.isEmpty ? "Nothing is held back by your last sessions." : tired.prefix(4).map(\.name).formatted(.list(type: .and))).style(.callout, Palette.secondary).multilineTextAlignment(.leading)
                    }
                }
            }
            .card()
        }
        .buttonStyle(.pressable).task(id: store.state.workouts.count) { fatigue = store.state.fatigue() }
    }
}
private struct StrengthCard: View {
    @Environment(AppStore.self) private var store
    let open: (String) -> Void, all: () -> Void
    @State private var rows: [StrengthRow] = []
    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack { SectionTitle("Strength"); if rows.count > 5 { Button("See all", action: all).style(.callout, Palette.yellow).frame(minHeight: 44) } }
            if rows.isEmpty { Text("Log weight and reps, and your estimated one-rep maxes appear here.").style(.callout, Palette.muted) }
            ForEach(rows.prefix(5)) { r in Button { open(r.id) } label: { StrengthRowView(row: r, unit: store.state.unit) }.buttonStyle(.pressable) }
            if !rows.isEmpty { Text("Estimated one-rep max from sets of 12 reps or fewer.").style(.caption, Palette.muted) }
        }
        .card().task(id: store.state.workouts.count) { let s = store.state; rows = await Task.detached { s.strengthRows() }.value }
    }
}
struct StrengthRowView: View {
    let row: StrengthRow, unit: String
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) { Text(row.name).style(.callout).lineLimit(2).multilineTextAlignment(.leading); Text(Day(row.date)?.noon.formatted(.dateTime.day().month().year()) ?? "").style(.caption, Palette.muted) }
            Spacer(); Text("\(Format.number(row.estimate)) \(unit)").font(.metric(17, .body)).foregroundStyle(Palette.text)
        }
        .frame(minHeight: 44).contentShape(.rect).accessibilityElement(children: .combine)
    }
}
private struct EffortCard: View {
    @Environment(AppStore.self) private var store
    var body: some View {
        let e = store.state.effortSummary(inLast: 28)
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle("Effort, last 28 days")
            HStack(spacing: Space.s) { StatTile(label: "Rated sets", value: "\(e.rated)", unit: "of \(e.done)"); StatTile(label: "Hard sets", value: "\(e.hard)"); StatTile(label: "Average RIR", value: e.averageRIR.map { Format.number($0) } ?? "—") }
        }
    }
}

struct RecordsView: View {
    @Environment(AppStore.self) private var store
    @State private var rows: [StrengthRow]?
    var body: some View {
        List { ForEach(rows ?? []) { r in NavigationLink(value: Route.exercise(r.id)) { StrengthRowView(row: r, unit: store.state.unit) }.listRowBackground(Palette.black).listRowSeparatorTint(Palette.border) } }
            .listStyle(.plain).scrollContentBackground(.hidden).page().navigationTitle("Strength").navigationBarTitleDisplayMode(.inline)
            .overlay { if rows?.isEmpty == true { EmptyMessage(title: "No estimates yet", text: "Log weight and reps to see them.", symbol: "trophy") } }
            .task { let s = store.state; rows = await Task.detached { s.strengthRows() }.value }
    }
}

/// How worked each muscle is, and how fresh it is now.
struct MusclesView: View {
    @Environment(AppStore.self) private var store
    enum Mode: Hashable { case balance, recovery }
    @State private var mode = Mode.recovery
    @State private var days = 7
    var body: some View {
        let fatigue = mode == .recovery ? store.state.fatigue() : [:], load = mode == .balance ? store.state.load(store.state.workouts(inLast: days)) : [:], rank = AppState.rank(load)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                Picker("Show", selection: $mode) { Text("Recovery").tag(Mode.recovery); Text("Balance").tag(Mode.balance) }.pickerStyle(.segmented)
                BodyMapView(shades: mode == .recovery ? fatigue : BodyMapView.shades(load), figure: store.state.body).frame(height: 300).frame(maxWidth: .infinity).card()
                if mode == .balance {
                    Picker("Period", selection: $days) { Text("7 days").tag(7); Text("28 days").tag(28); Text("90 days").tag(90) }.pickerStyle(.segmented)
                    rows(rank.worked.map { ($0, load[$0] ?? 0) }, top: load.values.max() ?? 1) { "\(Format.number($0)) sets" }
                    if !rank.missed.isEmpty { VStack(alignment: .leading, spacing: Space.s) { SectionTitle("Not trained"); Text(rank.missed.map(\.name).formatted(.list(type: .and))).style(.body, Palette.secondary) } }
                    Text("A set counts fully for the main muscles and partly for the ones helping.").style(.caption, Palette.muted)
                } else {
                    rows(Muscle.allCases.filter { (fatigue[$0] ?? 0) > 0.02 }.sorted { fatigue[$0]! > fatigue[$1]! }.map { ($0, fatigue[$0]!) }, top: 1) { switch Recovery.state($0) { case .ready: "Ready"; case .recovering: "Recovering"; case .fatigued: "Tired" } }
                    Text("An estimate from your logged sets and the time since. How you feel counts more.").style(.caption, Palette.muted)
                }
            }
            .padding(Space.page).animation(Motion.fade, value: mode)
        }
        .page().navigationTitle("Muscles").navigationBarTitleDisplayMode(.inline)
    }
    private func rows(_ list: [(Muscle, Double)], top: Double, _ text: @escaping (Double) -> String) -> some View {
        VStack(spacing: Space.m) {
            ForEach(list, id: \.0) { m, v in
                VStack(spacing: 6) {
                    HStack { Text(m.name).style(.callout); Spacer(); Text(text(v)).style(.callout, Palette.muted) }
                    Capsule().fill(Palette.elevated).frame(height: 6).overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(Palette.yellow).frame(width: g.size.width * min(1, max(0, v / max(top, 0.0001)))) } }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct BodyWeightView: View {
    @Environment(AppStore.self) private var store
    @State private var weight: Double?
    @State private var date = Date()
    @State private var editsGoal = false
    @State private var goal: Double?
    var body: some View {
        let s = store.state, list = s.bodyweight
        List {
            Section {
                VStack(spacing: Space.l) {
                    WeightStepper(value: $weight, unit: s.unit)
                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date).font(TextStyle.callout.font)
                    Button("Save") { store.logBodyWeight(weight, on: Day(date)); store.feedback.play(.commit) }.buttonStyle(.primary).disabled(weight == nil || weight == 0).accessibilityIdentifier("save-weight")
                }
                .padding(.vertical, Space.s)
            }
            .listRowBackground(Palette.surface)
            if list.count > 1 { Section { LineSeries(points: list.suffix(120).compactMap { b in Day(b.d).map { SeriesPoint(date: $0.noon, value: b.w) } }, unit: s.unit, title: "Body weight", goal: s.targetW).frame(height: 200).padding(.vertical, Space.s) }.listRowBackground(Palette.surface) }
            Section {
                Button { goal = s.targetW ?? s.latestBodyWeight?.w; editsGoal = true } label: { LabeledContent("Goal", value: s.targetW.map { "\(Format.number($0)) \(s.unit)" } ?? "Not set") }.foregroundStyle(Palette.text)
                if let t = s.targetW, let now = s.latestBodyWeight?.w { LabeledContent("Still to go", value: abs(t - now) < 0.05 ? "Reached" : "\(Format.number(abs(t - now))) \(s.unit)") }
            }
            .listRowBackground(Palette.surface)
            if !list.isEmpty {
                Section("Entries") {
                    ForEach(list.reversed()) { b in LabeledContent(Day(b.d)?.noon.formatted(.dateTime.weekday().day().month().year()) ?? b.d, value: "\(Format.number(b.w)) \(s.unit)").swipeActions { Button("Delete", systemImage: "trash", role: .destructive) { store.logBodyWeight(nil, on: Day(b.d) ?? .today) } } }
                }
                .listRowBackground(Palette.surface)
            }
        }
        .scrollContentBackground(.hidden).page().navigationTitle("Body weight").navigationBarTitleDisplayMode(.inline)
        .onAppear { if weight == nil { weight = s.latestBodyWeight?.w } }
        .sheet(isPresented: $editsGoal) {
            VStack(spacing: Space.l) {
                Text("Goal weight").style(.heading); WeightStepper(value: $goal, unit: s.unit, step: 0.5)
                Button("Save") { store.update { $0.targetW = goal }; editsGoal = false }.buttonStyle(.primary)
                if s.targetW != nil { Button("Remove goal", role: .destructive) { store.update { $0.targetW = nil }; editsGoal = false }.frame(minHeight: 44) }
            }
            .padding(Space.xl).presentationDetents([.height(320)]).presentationDragIndicator(.visible)
        }
    }
}
