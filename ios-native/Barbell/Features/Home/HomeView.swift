import BarbellCore
import SwiftUI

struct HomeView: View {
    @Environment(AppStore.self) private var store
    @State private var path: [Route] = []
    @State private var sheet: HomeSheet?
    /// Rolls over at midnight and when the app returns the next morning.
    @State private var today = Day.today
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xl) {
                    HomeGreeting(name: store.state.personalization.displayName, status: status)
                    NextWorkoutCard(home: home, week: store.state.weekProgress(today), today: today, open: { path.append($0) }, present: { sheet = $0 })
                    WeekStrip(today: today) { sheet = .day($0) }
                    HomeTiles(open: { path.append($0) })
                    CoachCard { path.append(.coach) }
                    if let w = store.state.workouts.last { LastWorkoutCard(workout: w) { path.append(.workout(w.id)) } }
                }
                .padding(.horizontal, Space.page).padding(.top, Space.s).padding(.bottom, Space.xxl).column()
            }
            .page().modifier(Routes())
            .toolbar {
                BrandItem()
                ToolbarItem(placement: .primaryAction) { Button("Coach", systemImage: "sparkles") { path.append(.coach) }.accessibilityIdentifier("coach") }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .day(let d): DaySheet(day: d).presentationDetents([.medium, .large])
            case .extra: ExtraWorkoutSheet(today: today).presentationDetents([.medium, .large])
            case .weighIn(let ids): WeighInSheet { store.start(ids, bodyWeight: $0) }.presentationDetents([.height(320)])
            }
        }
        .onChange(of: phase) { _, p in if p == .active { today = .today } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in today = .today }
    }
    private var home: HomeState { store.state.home(today, active: store.active != nil) }
    private var status: String {
        let h = home
        return switch h.kind {
        case .active: "Your workout is still open."
        case .planned: "Your plan is ready."
        case .empty: "One step left before you train."
        case .done: "Today’s training is complete."
        case .rest: h.skipped ? "Your plan carries on from the next session." : "Recovery is part of the plan."
        case .unscheduled: "Give your routines a day."
        case .none: "Set up a plan when you’re ready."
        }
    }
}
enum HomeSheet: Identifiable, Hashable {
    case day(Day), extra, weighIn([String])
    var id: Self { self }
}

/// The mark is not a button, so it does not sit on glass like one.
private struct BrandItem: ToolbarContent {
    var body: some ToolbarContent {
        if #available(iOS 26, *) { ToolbarItem(placement: .topBarLeading) { BrandMark() }.sharedBackgroundVisibility(.hidden) }
        else { ToolbarItem(placement: .topBarLeading) { BrandMark() } }
    }
}
struct BrandMark: View {
    var body: some View {
        HStack(spacing: Space.s) { Image(.brandIcon).resizable().scaledToFit().frame(width: 28, height: 28); Text("BARBELL").font(.custom("Poppins-Bold", fixedSize: 16)).foregroundStyle(Palette.text) }
            .fixedSize().accessibilityElement(children: .ignore).accessibilityLabel("BARBELL")
    }
}
private struct HomeGreeting: View {
    let name: String, status: String
    var body: some View {
        let h = Calendar.current.component(.hour, from: Date())
        let hello = h < 5 || h >= 18 ? "Good evening" : h < 12 ? "Good morning" : "Good afternoon"
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(name.isEmpty ? hello : "\(hello), \(name)").style(.display).minimumScaleFactor(0.7).lineLimit(2).accessibilityAddTraits(.isHeader)
            Text(status).style(.body, Palette.secondary)
        }
    }
}

struct NextWorkoutCard: View {
    @Environment(AppStore.self) private var store
    let home: HomeState, week: (done: Int, planned: Int), today: Day
    let open: (Route) -> Void, present: (HomeSheet) -> Void
    @State private var showsExercises = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack {
                Text(label).style(.label, Palette.yellow)
                Spacer()
                if week.planned > 0 { Text("\(week.done) of \(week.planned) this week").style(.caption, Palette.muted) }
            }
            HStack(spacing: Space.l) {
                IconTile(symbol: symbol, size: 60)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).style(.title).minimumScaleFactor(0.7).lineLimit(3).accessibilityIdentifier("home-title")
                    if let subtitle { Text(subtitle).style(.callout, Palette.secondary) }
                }
            }
            .accessibilityElement(children: .combine)
            actions
            if showsExercises, home.kind == .planned { HomeExercises(list: home.routines.flatMap(\.ex)) { open(.exercise($0)) } }
        }
        .card().animation(Motion.standard, value: showsExercises)
    }
    @ViewBuilder private var actions: some View {
        switch home.kind {
        case .active:
            Button { store.isWorkoutOpen = true } label: { Label("Continue workout", systemImage: "play.fill") }.buttonStyle(.primary).accessibilityIdentifier("continue-workout")
        case .planned:
            VStack(spacing: Space.s) {
                Button { store.state.weighIn && !weighed ? present(.weighIn(ids)) : store.start(ids) } label: { Label("Start workout", systemImage: "play.fill") }.buttonStyle(.primary).accessibilityIdentifier("start-workout")
                Row {
                    Button(showsExercises ? "Hide exercises" : "View exercises") { showsExercises.toggle() }.buttonStyle(.secondary)
                    Button("Move or skip") { present(.day(today)) }.buttonStyle(.secondary)
                }
            }
        case .empty: Button { open(.routine(ids[0])) } label: { Label("Add exercises", systemImage: "plus") }.buttonStyle(.primary)
        case .rest:
            if home.skipped { Button("Undo skip") { store.update { $0.dayPlan[today.iso] = nil } }.buttonStyle(.secondary) }
            else if let next = home.next { Button("Do it today instead") { store.start(next.routines.map(\.id)) }.buttonStyle(.secondary) }
        case .unscheduled: Button("Plan your week") { store.tab = .plan }.buttonStyle(.primary)
        case .none: Button("Build my plan") { store.tab = .plan }.buttonStyle(.primary)
        case .done: EmptyView()
        }
        if home.kind != .active { Button { present(.extra) } label: { Label("Add extra workout", systemImage: "plus") }.style(.callout, Palette.secondary).buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("extra-workout") }
    }
    private var ids: [String] { home.routines.map(\.id) }
    private var weighed: Bool { store.state.bodyweight.contains { $0.d == today.iso } }
    private var names: String { AppState.sessionName(home.routines.map(\.name)) ?? "Workout" }
    private var next: String? { home.next.map { "Next: \(AppState.sessionName($0.routines.map(\.name)) ?? ""), \(Day.names[$0.day.weekday])" } }
    private var label: LocalizedStringKey {
        switch home.kind { case .active: "In progress"; case .planned: home.doneToday == nil ? "Today’s workout" : "Also today"; case .empty: "Today’s workout"; case .unscheduled: "Your week"; case .none: "Your plan"; default: "Today" }
    }
    private var title: String {
        switch home.kind {
        case .active: store.active?.name ?? "Workout"
        case .planned, .empty: names
        case .done: home.doneToday?.name.map { "\($0), done" } ?? "Workout done"
        case .rest: home.skipped ? "Skipped today" : "Rest day"
        case .unscheduled: "No days planned"
        case .none: "Let’s build your plan"
        }
    }
    private var subtitle: String? {
        switch home.kind {
        case .active: store.active.map { "\($0.doneUnits) of \($0.units) sets done" }
        case .planned: "\(home.exercises) exercises · about \(home.minutes) min" + (home.moved ? " · rescheduled" : "")
        case .empty: "This routine has no exercises yet."
        case .done, .rest: next
        case .unscheduled: "You have routines, but none on a day."
        case .none: "A few questions, and you get a week that fits."
        }
    }
    private var symbol: String {
        switch home.kind { case .active: "timer"; case .planned, .empty: home.routines.first?.symbol ?? "dumbbell.fill"; case .done: "checkmark"; case .rest: "moon.fill"; case .unscheduled: "calendar"; case .none: "sparkles" }
    }
}
private struct HomeExercises: View {
    @Environment(AppStore.self) private var store
    let list: [ExerciseConfig]
    let open: (String) -> Void
    var body: some View {
        VStack(spacing: Space.m) {
            ForEach(Array(list.enumerated()), id: \.offset) { _, e in
                Button { open(e.id) } label: {
                    HStack(spacing: Space.m) {
                        ExerciseThumb(exercise: store.library[e.id], figure: store.state.body, size: 40)
                        VStack(alignment: .leading, spacing: 0) { Text(store.library.name(e.id)).style(.callout); Text(store.library.line(e, unit: store.state.unit)).style(.caption, Palette.muted) }
                        Spacer(minLength: 0); Image(systemName: "chevron.right").font(.caption).foregroundStyle(Palette.muted)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.pressable)
            }
        }
        .transition(.opacity)
    }
}

/// Seven days with what happened and what is planned. Tapping one moves or skips it.
struct WeekStrip: View {
    @Environment(AppStore.self) private var store
    let today: Day
    let pick: (Day) -> Void
    @State private var offset = 0
    var body: some View {
        let start = today.weekStart(store.state.weekStart).adding(offset * 7), done = Set(store.state.workouts.suffix(200).map(\.d))
        VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text(offset == 0 ? "This week" : "\(start.noon.formatted(.dateTime.day().month())) – \(start.adding(6).noon.formatted(.dateTime.day().month()))").style(.heading).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Previous week", systemImage: "chevron.left") { offset -= 1 }.frame(width: 44, height: 44)
                Button("Next week", systemImage: "chevron.right") { offset += 1 }.frame(width: 44, height: 44)
            }
            .labelStyle(.iconOnly).font(.body.weight(.semibold)).foregroundStyle(Palette.secondary)
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { i in
                    let day = start.adding(i)
                    DayDot(day: day, isToday: day == today, isDone: done.contains(day.iso), isPlanned: !store.state.routines(on: day).isEmpty) { pick(day) }
                }
            }
        }
    }
}
private struct DayDot: View {
    let day: Day, isToday: Bool, isDone: Bool, isPlanned: Bool
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        Button(action: action) {
            VStack(spacing: Space.s) {
                Text(Day.names[day.weekday].prefix(size.isAccessibilitySize ? 1 : 3)).style(.caption, isToday ? Palette.yellow : Palette.muted).lineLimit(1).minimumScaleFactor(0.6)
                ZStack {
                    Circle().fill(isDone ? Palette.yellow : isPlanned ? Palette.elevated : .clear)
                    Circle().strokeBorder(isToday && !isDone ? Palette.yellow : isPlanned || isDone ? .clear : Palette.border, lineWidth: 1.5)
                    if isDone { Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Palette.ink) } else { Text("\(day.parts.day)").font(.metric(15, .body, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(isPlanned ? Palette.text : Palette.muted).minimumScaleFactor(0.6) }
                }
                .frame(maxWidth: 42).aspectRatio(1, contentMode: .fit)
            }
            .frame(maxWidth: .infinity).contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel(day.noon.formatted(.dateTime.weekday(.wide).day().month(.wide)) + (isToday ? ", today" : "")).accessibilityValue(isDone ? "Trained" : isPlanned ? "Training planned" : "Rest")
    }
}

private struct HomeTiles: View {
    @Environment(AppStore.self) private var store
    let open: (Route) -> Void
    var body: some View {
        let s = store.state, streak = s.streakWeeks()
        Row {
            Button { open(.history) } label: { StatTile(label: "Workouts", value: "\(s.workouts.count)", icon: "dumbbell.fill") }
            Button { open(.bodyWeight) } label: { StatTile(label: "Weight", value: s.latestBodyWeight.map { Format.number($0.w) } ?? "—", unit: s.latestBodyWeight == nil ? nil : s.unit, icon: "scalemass.fill") }.accessibilityIdentifier("tile-weight")
            Button { store.tab = .progress } label: { StatTile(label: "Streak", value: "\(streak)", unit: streak == 1 ? "week" : "weeks", icon: "flame.fill") }
        }
        .buttonStyle(.pressable)
    }
}
private struct CoachCard: View {
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            HStack(spacing: Space.m) {
                IconTile(symbol: "sparkles")
                VStack(alignment: .leading, spacing: 2) { Text("Ask your coach").style(.headline); Text("Swap an exercise, fit a short session, understand your week.").style(.callout, Palette.muted).multilineTextAlignment(.leading) }
                Spacer(minLength: 0); Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
            }
            .card()
        }
        .buttonStyle(.pressable)
    }
}
private struct LastWorkoutCard: View {
    let workout: Workout
    let open: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) { SectionTitle("Last workout"); Button(action: open) { WorkoutRow(workout: workout).card() }.buttonStyle(.pressable) }
    }
}
struct WorkoutRow: View {
    @Environment(AppStore.self) private var store
    let workout: Workout
    /// Off inside a list, which draws its own.
    var chevron = true
    var body: some View {
        HStack(spacing: Space.m) {
            VStack(spacing: 0) { Text(workout.date, format: .dateTime.day()).font(.metric(20, .title3)).foregroundStyle(Palette.text); Text(workout.date, format: .dateTime.month(.abbreviated)).style(.caption, Palette.muted) }.frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.name ?? "Workout").style(.headline).lineLimit(1)
                Text([workout.duration.map(Format.duration), "\(workout.workSetsDone) sets", workout.volume > 0 ? "\(workout.volume.formatted(.number.precision(.fractionLength(0)))) \(store.state.unit)" : nil].compactMap { $0 }.joined(separator: " · ")).style(.callout, Palette.muted).lineLimit(2)
            }
            Spacer(minLength: 0)
            if let n = workout.prs?.count, n > 0 { Label("\(n)", systemImage: "trophy.fill").font(TextStyle.label.font).foregroundStyle(Palette.yellow).accessibilityLabel(n == 1 ? "1 record" : "\(n) records") }
            if chevron { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted).accessibilityHidden(true) }
        }
        .contentShape(.rect).accessibilityElement(children: .combine)
    }
}
