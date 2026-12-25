import Foundation

/// Turns an intent into an answer with the same engine that runs the rest of the app: real history,
/// real exercises, and changes that are only ever proposed.
public struct Coach {
    public let state: AppState, active: ActiveWorkout?, today: Day, now: Date
    let library: ExerciseLibrary
    public init(_ state: AppState, active: ActiveWorkout? = nil, today: Day = .today, now: Date = Date()) {
        self.state = state; self.active = active; self.today = today; self.now = now; library = state.library
    }

    /// The answer to a typed message. Fixed safety rules come first and nothing overrides them; then
    /// the reading rules; the model, where there is one, decides only what those were unsure about.
    public func reply(to message: String, model: CoachReading? = nil) -> CoachReply {
        if let s = CoachSafety.check(message) { return safety(s, message) }
        var (intent, sure) = CoachReader(state, active: active, today: today).read(message)
        if !sure, let model {
            guard case .intent(let kind) = model else {
                return CoachReply("If something hurts or you feel unwell, stop training and ask a doctor or physiotherapist what is safe for you. If this is about something else, tell me a little more.", suggestions: ["Skip today", "How am I doing?"], safety: .medical)
            }
            intent.kind = kind
        }
        var r = reply(to: intent, question: message)
        if sure, model == .health { r.text += "\n\nIf something hurts or you feel unwell, stop and ask a doctor first." }
        return r
    }
    public func safety(_ s: CoachReply.Safety, _ message: String) -> CoachReply {
        var r = CoachSafety.reply(s)
        guard s == .pain else { return r }
        // Offer to leave the painful movement out today; never a "safe" replacement for an injury.
        if case .planned = state.home(today, active: active != nil).kind { r.suggestions = ["Skip today", "Move today’s workout to tomorrow"] }
        if let area = CoachSafety.area(message), !state.personalization.limits.contains(area) {
            r.text += " You can also tell BARBELL to leave out exercises that load your \(area == "impact" ? "joints with jumping" : area), in Profile."
        }
        return r
    }

    public func reply(to i: CoachIntent, question: String = "") -> CoachReply {
        switch i.kind {
        case .swap: swap(i)
        case .shorten: shorten(i)
        case .workout: workout(i)
        case .plan: plan(i)
        case .explain: explain(i)
        case .progress: progress(i)
        case .target: target(i)
        case .recovery: recovery()
        case .move: move()
        case .skip: skip()
        case .knowledge: knowledge(question)
        case .help: help()
        }
    }
    private var home: HomeState { state.home(today, active: active != nil) }
    private func list(_ a: [String]) -> String { a.count < 2 ? a.first ?? "" : a.dropLast().joined(separator: ", ") + " and " + a.last! }
    private func plural(_ n: Int, _ one: String) -> String { "\(n) \(one)\(n == 1 ? "" : "s")" }
    private static let logSource = CoachSource(id: "log", title: "Your training log", detail: "Workouts you logged on this iPhone")
    private static let engineSource = CoachSource(id: "engine", title: "BARBELL progression rules", detail: "The rule chosen for each exercise, applied to your log")

    public func help() -> CoachReply {
        CoachReply("I can swap an exercise, make today shorter, build a workout or a new plan, explain a movement, and tell you how your training is going. Ask in your own words.", suggestions: starters)
    }
    /// Openers that make sense right now.
    public var starters: [String] {
        if active != nil { return ["Swap this exercise", "Why this weight?", "How long should I rest?"] }
        switch home.kind {
        case .planned: return ["I only have 20 minutes", "What is recovered?", "How am I doing?", "Swap an exercise"]
        case .none: return ["Make me a plan", "20 minute full body workout", "How often should I train?"]
        default: return ["How am I doing?", "What is recovered?", "20 minute core workout", "Make me a new plan"]
        }
    }

    // MARK: Changes

    private func replacement(for from: ExerciseConfig, with id: String) -> ExerciseConfig {
        var c = library.defaultConfig(id)
        let sided = PlanPool.rows.values.joined().first { $0.id == id }?.side == true
        guard library.mode(from) == .reps, library.mode(c) == .reps else { c.sets = library.mode(c) == .cardio ? 1 : from.sets ?? c.sets; c.restSec = from.restSec; return c }
        let was: Double = from.side == true ? 2 : 1, per: Double = sided ? 2 : 1
        c.sets = from.sets; c.reps = (from.reps ?? 10) / was * per; c.repsMin = from.repsMin.map { $0 / was * per }
        c.prog = from.prog; c.restSec = from.restSec; if sided { c.side = true }
        return c
    }
    private func swap(_ i: CoachIntent) -> CoachReply {
        let running = active?.entries.map(\.exercise) ?? [], today = home.routines.flatMap { $0.ex.map(\.id) }
        let current = active.flatMap { a in a.entries.indices.contains(a.cur) ? a.entries[a.cur].exercise : nil }
        guard let from = i.exercise ?? current else {
            let choices = running.isEmpty ? today : running
            guard !choices.isEmpty else { return CoachReply("Which exercise would you like to change? Type its name.") }
            return CoachReply("Which exercise would you like to change?", suggestions: choices.prefix(5).map { "Swap \(library.name($0))" })
        }
        let name = library.name(from)
        let place = home.routines.first { $0.ex.contains { $0.id == from } } ?? state.routines.first { $0.ex.contains { $0.id == from } }
        let taken = Set(running.contains(from) ? running : place?.ex.map(\.id) ?? [])
        let options = library.similar(to: from, in: state, limit: 16).map(\.id).filter { !taken.contains($0) }
        let wanted = i.replacement.flatMap { library[$0] != nil && !taken.contains($0) ? $0 : nil }
        guard let to = wanted ?? options.first else {
            return CoachReply("I found nothing close to \(name) with the equipment you have. You can look through the library, or change your equipment in Profile.")
        }
        let more = options.filter { $0 != to }.prefix(3).map { "Swap \(name) for \(library.name($0))" }
        let shared = library[to].map { e in library[from].map { f in f.primaryMuscles.filter { (e.muscles[$0] ?? 0) >= 1 } } ?? [] } ?? []
        let why = shared.isEmpty ? "" : " It trains your \(list(shared.prefix(2).map { $0.name.lowercased() })) too."
        if let a = active, let e = a.entries.first(where: { $0.exercise == from }) {
            if e.sets.contains(where: \.done) { return CoachReply("You already logged sets of \(name), so I left it in this workout. Add \(library.name(to)) as an extra exercise if you want a change.") }
            return CoachReply("\(library.name(to)) works in its place.\(why) This changes the workout you are doing, not your plan.", card: .changes(CoachProposal(title: "Swap for this workout", changes: [.swapNow(from: from, to: to)])), suggestions: Array(more))
        }
        guard let place, let cfg = place.ex.first(where: { $0.id == from }) else {
            return CoachReply("\(name) is not in your plan. If you do it elsewhere, \(library.name(to)) trains much the same muscles.", card: .exercise(to), suggestions: ["How do I do \(library.name(to))?"])
        }
        let new = replacement(for: cfg, with: to)
        return CoachReply("\(library.name(to)) works in its place.\(why) The weight starts empty unless you have trained it before.", card: .changes(CoachProposal(title: "Change \(place.name)", changes: [.swap(routine: place.id, from: from, to: new)])), suggestions: Array(more))
    }

    private func shorten(_ i: CoachIntent) -> CoachReply {
        if let a = active {
            let left = a.entries.filter { $0.sets.contains { !$0.done && !$0.isWarmup } }
            guard left.count > 1 else { return CoachReply("You are nearly done. Finish what you can and save it. A shorter session still counts.") }
            let keep = left.prefix(2).map { library.name($0.exercise) }
            return CoachReply("Do \(list(keep)) next, then finish. Sets you do not tick are left out, and your progress is saved.")
        }
        let h = home
        guard h.kind == .planned else {
            var w = i; w.minutes = i.minutes ?? 20
            var r = workout(w); r.text = "Nothing is planned today, so here is a short one-off. " + r.text; return r
        }
        let want = max(8, i.minutes ?? [15, 20, 30, 45].last { $0 <= h.minutes * 2 / 3 } ?? 15)
        if h.minutes <= want { return CoachReply("Today is about \(h.minutes) minutes, so it already fits in \(want).") }
        var ex = h.routines.flatMap(\.ex)
        var seen = Set<String>(); ex = ex.filter { seen.insert($0.id).inserted }
        func time() -> Int { PlanTime.minutes(ex, rest: state.restSec) }
        // Extra sets go first, then the exercises at the end: the main lifts are at the start.
        while time() > want, let k = ex.indices.filter({ (ex[$0].sets ?? 1) > 2 }).last { ex[k].sets! -= 1 }
        while time() > want, ex.count > 2 { ex.removeLast() }
        while time() > want, let k = ex.indices.filter({ (ex[$0].sets ?? 1) > 1 }).last { ex[k].sets! -= 1 }
        for k in ex.indices { ex[k].sg = nil }
        if time() > want + 2 { return CoachReply("\(want) minutes is too short for these exercises. Try a different one-off session, or move today to tomorrow.", suggestions: ["\(want) minute core workout", "Move today’s workout to tomorrow"]) }
        let dropped = h.exercises - ex.count
        let name = AppState.sessionName(h.routines.map(\.name)) ?? "Today"
        return CoachReply("This keeps the main lifts of \(name)" + (dropped > 0 ? " and leaves out the last \(plural(dropped, "exercise"))" : " with fewer sets") + ". Your plan stays as it is.",
                          card: .session(PlannedSession(key: "once", name: "\(name), short", emoji: h.routines[0].emoji ?? "barbell", minutes: time(), ex: ex)))
    }

    static let slots: [String: [Slot]] = [
        "chest": [.chest, .triceps], "back": [.row, .pull, .rear], "shoulders": [.press, .side, .rear], "biceps": [.biceps], "triceps": [.triceps], "arms": [.biceps, .triceps],
        "legs": [.squat, .hinge, .lunge, .quads, .hams, .calves], "glutes": [.hinge, .lunge, .squat], "core": [.core], "calves": [.calves],
        "upper": [.chest, .row, .press, .pull, .side, .triceps, .biceps], "lower": [.squat, .hinge, .lunge, .quads, .hams, .calves],
        "full": [.squat, .chest, .row, .hinge, .press, .core, .pull, .lunge], "push": [.chest, .press, .side, .triceps], "pull": [.row, .pull, .rear, .biceps],
    ]
    private static let titles = ["chest": "Chest", "back": "Back", "shoulders": "Shoulders", "biceps": "Biceps", "triceps": "Triceps", "arms": "Arms", "legs": "Legs", "glutes": "Glutes", "core": "Core", "calves": "Calves", "upper": "Upper body", "lower": "Lower body", "full": "Full body", "push": "Push", "pull": "Pull"]
    private func workout(_ i: CoachIntent) -> CoachReply {
        var p = state.personalization
        let minutes = min(120, max(10, i.minutes ?? p.duration ?? 45))
        if let k = i.kit {
            let own = p.equipment ?? PlanChoices.kit(for: p.environment)
            // "With dumbbells" still allows the bench that is known to be there.
            p.equipment = k + (k.isEmpty ? [] : own.filter { ["bench", "bar"].contains($0) })
        }
        let muscles = i.muscles.filter { Self.slots[$0] != nil }
        let names = muscles.isEmpty ? ["full"] : Array(muscles.prefix(3))
        // Take turns, so "chest and back" gets both even when time is short.
        let lists = names.map { Self.slots[$0]! }
        let order = (0..<(lists.map(\.count).max() ?? 0)).flatMap { n in lists.compactMap { $0.indices.contains(n) ? $0[n] : nil } }
        let title = list(names.enumerated().map { $0.offset == 0 ? Self.titles[$0.element]! : Self.titles[$0.element]!.lowercased() })
        let icon = ["chest": "barbell", "upper": "barbell", "push": "barbell", "back": "pullup", "pull": "pullup", "legs": "legs", "lower": "legs", "glutes": "legs", "calves": "legs", "core": "stretch"][names[0]] ?? "dumbbell"
        guard let s = PlanBuilder(library: library).session(order, name: title, icon: icon, profile: p, minutes: minutes) else {
            return CoachReply("I could not fill \(minutes) minutes with that equipment. Try more time, other muscles or more equipment.", suggestions: ["\(max(20, minutes)) minute full body workout with no equipment"])
        }
        var text = "\(plural(s.ex.count, "exercise")), about \(s.minutes) minutes. It is a one-off, so your plan stays as it is."
        if let tired = tired(in: Set(names.flatMap { n in s.ex.isEmpty ? [] : [n] }), ex: s.ex) { text += " Your \(tired) worked recently, so take it easier there." }
        if active != nil { text += " Finish your current workout before you start it." }
        return CoachReply(text, card: .session(s))
    }
    private func tired(in _: Set<String>, ex: [ExerciseConfig]) -> String? {
        let f = state.fatigue(now: now), used = Set(ex.flatMap { library[$0.id]?.primaryMuscles ?? [] })
        let t = Muscle.allCases.filter { used.contains($0) && Recovery.state(f[$0] ?? 0) == .fatigued }
        return t.isEmpty ? nil : list(t.prefix(2).map { $0.name.lowercased() })
    }

    private func plan(_ i: CoachIntent) -> CoachReply {
        var p = state.personalization
        if let d = i.days { p.choose(days: d) }
        if let m = i.minutes { p.duration = PlanChoices.minutes.min { abs($0 - m) < abs($1 - m) } }
        if let k = i.kit { p.equipment = k + (k.isEmpty ? [] : (p.equipment ?? []).filter { ["bench", "bar"].contains($0) }) }
        let b = PlanBuilder(library: library)
        if case .success(let same) = b.build(p, weekStart: state.weekStart), state.routines.contains(where: { $0.gen == same.id }) { p.planVariant = (p.planVariant ?? 0) + 1 }
        switch b.build(p, weekStart: state.weekStart) {
        case .success(let plan):
            return CoachReply("\(plural(plan.schedule.count, "session")) a week, up to \(plan.minutes) minutes each. \(plan.reasons.first ?? "") Look through it before you use it. Your logged workouts are not touched.",
                              sources: [CoachSource(id: "plan", title: "BARBELL plan rules", detail: "Fixed rules applied to your goals, time and equipment")], card: .plan(plan, p))
        case .failure(let e): return CoachReply(e.message)
        }
    }

    private func move() -> CoachReply {
        let h = home
        if active != nil { return CoachReply("A workout is running. Finish or discard it first.") }
        guard h.kind == .planned, let r = h.routines.first else { return CoachReply("Nothing is planned for today, so there is nothing to move.", suggestions: starters) }
        guard h.routines.count == 1 else { return CoachReply("Today has more than one routine. Move them one at a time from the week on Home.") }
        guard let day = (1...6).map({ today.adding($0) }).first(where: { state.routines(on: $0).isEmpty }) else {
            return CoachReply("Every day this week already has training. You can skip today, or change a day from the week on Home.", suggestions: ["Skip today"])
        }
        let n = day.number - today.number, name = n == 1 ? "tomorrow" : Day.names[day.weekday]
        return CoachReply(n == 1 ? "Tomorrow is free, so \(r.name) fits there." : "Tomorrow already has training. \(name) is the next free day.",
                          card: .changes(CoachProposal(title: "Move \(r.name) to \(name)", changes: [.day(date: today.iso, routine: "rest"), .day(date: day.iso, routine: r.id)])))
    }
    private func skip() -> CoachReply {
        if active != nil { return CoachReply("A workout is running. Finish or discard it first.") }
        guard home.kind == .planned else { return CoachReply("Nothing is planned for today. Enjoy the rest.") }
        return CoachReply("One missed session does not set you back. Your weights stay where they are.", card: .changes(CoachProposal(title: "Rest today", changes: [.day(date: today.iso, routine: "rest")])), suggestions: ["Move today’s workout to tomorrow"])
    }

    // MARK: Answers

    private func explain(_ i: CoachIntent) -> CoachReply {
        guard let id = i.exercise, let e = library[id] else { return knowledge("good form technique") }
        let steps = library.steps(for: id), m = e.primaryMuscles.map { $0.name.lowercased() }
        let what = m.isEmpty ? "" : "\(e.name) mainly trains your \(list(Array(m.prefix(3)))). "
        return CoachReply(what + (steps.isEmpty ? "I have no written steps for it." : "Start light and learn the movement first. The steps are below."),
                          sources: steps.isEmpty ? [] : [CoachSource(id: "ex-" + id, title: e.name, detail: "Exercise library, instructions from exercises-dataset (MIT)")], card: .exercise(id))
    }

    private func target(_ i: CoachIntent) -> CoachReply {
        let entries: [(id: String, plan: Prescription?)]
        if let a = active { entries = a.entries.map { ($0.exercise, $0.plan) } }
        else { entries = home.routines.flatMap { r in state.entries(for: r).map { ($0.exercise, $0.plan) } } }
        let current = active.flatMap { a in a.entries.indices.contains(a.cur) ? a.entries[a.cur].exercise : nil }
        let id = i.exercise ?? current
        if let id, let routine = state.routines.first(where: { $0.ex.contains { $0.id == id } }), let cfg = routine.ex.first(where: { $0.id == id }) {
            let p = entries.first { $0.id == id }?.plan ?? state.next(cfg, routine)
            return CoachReply("\(library.name(id)): \(p.reason ?? "There is nothing logged yet, so you choose the weight. Pick one that leaves two or three good reps.")", sources: [Self.engineSource, Self.logSource])
        }
        if let id { 
            guard let last = state.lastEntry(id) else { return CoachReply("You have not logged \(library.name(id)) yet. Pick a weight that leaves two or three good reps, and BARBELL works out the next one from there.", sources: [Self.engineSource]) }
            let sets = last.sets.filter(\.done).prefix(5).map { "\(Format.number($0.w ?? 0))×\(Format.number($0.r ?? 0))" }
            return CoachReply("\(library.name(id)) is not in your plan. Last time you did \(list(Array(sets))) \(state.unit). Start there.", sources: [Self.logSource])
        }
        let lines = entries.compactMap { e in e.plan?.reason.map { "\(library.name(e.id)): \($0)" } }.prefix(4)
        if lines.isEmpty { return CoachReply("Which exercise do you mean? BARBELL sets each target from your last sessions.", sources: [Self.engineSource]) }
        return CoachReply("Each target comes from your last sessions.\n\n" + lines.joined(separator: "\n"), sources: [Self.engineSource, Self.logSource])
    }

    private func recovery() -> CoachReply {
        let f = state.fatigue(now: now), h = home
        guard !state.workouts.isEmpty else { return CoachReply("There is nothing in your log yet, so everything counts as fresh.", suggestions: starters) }
        let shown = Muscle.allCases.filter { ![.serratus, .hipFlexors, .tibialis, .forearm].contains($0) }
        let tired = shown.filter { Recovery.state(f[$0] ?? 0) == .fatigued }.sorted { f[$0]! > f[$1]! }, mending = shown.filter { Recovery.state(f[$0] ?? 0) == .recovering }
        let fresh = shown.filter { Recovery.state(f[$0] ?? 0) == .ready }
        var text = tired.isEmpty && mending.isEmpty ? "Everything looks recovered." : (tired.isEmpty ? "" : "Still tired: \(list(tired.prefix(4).map { $0.name.lowercased() })). ") + (mending.isEmpty ? "" : "Nearly there: \(list(mending.prefix(4).map { $0.name.lowercased() })). ") + (fresh.isEmpty ? "" : "Fresh: \(list(fresh.prefix(5).map { $0.name.lowercased() })).")
        var next: [String] = []
        if h.kind == .planned, let r = h.routines.first {
            let load = state.load(r), hits = tired.filter { (load[$0] ?? 0) > 0 && (load[$0] ?? 0) >= (load.values.max() ?? 0) * 0.5 }
            text += hits.isEmpty ? "\n\n\(r.name) is a good fit today." : "\n\n\(r.name) uses \(list(hits.prefix(3).map { $0.name.lowercased() })). You can train it with a rep or two more in hand, or move it."
            next = hits.isEmpty ? ["I only have 20 minutes"] : ["Move today’s workout to tomorrow"]
        } else if h.kind != .active { text += "\n\nNothing is planned today."; next = [suggestion(f)] }
        return CoachReply(text.trimmingCharacters(in: .whitespaces) + "\n\nThis is an estimate from your logged sets. How you feel counts for more.", sources: [Self.logSource], suggestions: next)
    }
    private func suggestion(_ f: [Muscle: Double]) -> String {
        func load(_ m: [Muscle]) -> Double { m.reduce(0) { $0 + (f[$1] ?? 0) } / Double(m.count) }
        let groups = [("chest and triceps", load([.chest, .triceps])), ("back and biceps", load([.upperBack, .biceps])), ("legs", load([.quadriceps, .gluteal, .hamstring]))]
        return "30 minute \(groups.min { $0.1 < $1.1 }!.0) workout"
    }

    private func progress(_ i: CoachIntent) -> CoachReply {
        if state.workouts.isEmpty { return CoachReply("There is nothing logged yet. After your first workouts I can tell you what is moving and what is not.", suggestions: starters) }
        if let id = i.exercise {
            let e = state.estimates(id)
            guard let last = e.last, let best = state.bestEstimate(id) else { return CoachReply("You have no weighted sets of \(library.name(id)) with 12 reps or fewer, so there is no strength trend to show.", sources: [Self.logSource]) }
            let past = e.last { Day($0.d).map { $0.number <= today.number - 28 } ?? false }
            var text = "\(library.name(id)): your last sets suggest a one-rep max of about \(Format.number(last.est)) \(state.unit). Your best is \(Format.number(best.est)) \(state.unit)."
            if let past { let d = last.est - past.est; text += abs(d) < past.est * 0.01 ? " That is about the same as four weeks ago." : " That is \(Format.number(abs(d))) \(state.unit) \(d > 0 ? "more" : "less") than four weeks ago." }
            return CoachReply(text, sources: [Self.logSource], card: .exercise(id))
        }
        var lines: [String] = []
        let bars = state.weekBars(4, today: today), done = bars.reduce(0) { $0 + $1.workouts }, planned = state.weekProgress(today).planned
        lines.append("\(plural(done, "workout")) in the last four weeks" + (planned > 0 ? ", with \(planned) planned a week." : "."))
        let streak = state.streakWeeks(today: today)
        if streak > 1 { lines.append("You have trained \(streak) weeks in a row.") }
        var gains: [(name: String, by: Double, id: String)] = []
        for r in state.strengthRows(now: now).prefix(24) {
            let e = state.estimates(r.id)
            guard let last = e.last, let d = Day(last.d), d.number > today.number - 21, let past = e.last(where: { Day($0.d).map { $0.number <= today.number - 28 } ?? false }), past.est > 0 else { continue }
            gains.append((r.name, (last.est - past.est) / past.est, r.id))
        }
        let up = gains.filter { $0.by >= 0.02 }.sorted { $0.by > $1.by }.prefix(3)
        if !up.isEmpty { lines.append("Up over four weeks: " + list(up.map { "\($0.name) (\(Int(($0.by * 100).rounded()))% )".replacingOccurrences(of: "% )", with: "%)") }) + ".") }
        let stuck = stalled()
        if !stuck.isEmpty { lines.append("Not moving: \(list(stuck.prefix(3).map { library.name($0) })). See the tips on plateaus, or try a different exercise.") }
        let load = state.load(state.workouts(inLast: 28, today: today)), missed = AppState.rank(load).missed.filter { ![.serratus, .hipFlexors, .tibialis, .forearm, .adductors].contains($0) }
        if done >= 4, !missed.isEmpty { lines.append("Little or no work for your \(list(missed.prefix(3).map { $0.name.lowercased() })) in that time.") }
        return CoachReply(lines.joined(separator: "\n"), sources: [Self.logSource], suggestions: stuck.isEmpty ? ["What is recovered?"] : ["What do I do about a plateau?", "Swap \(library.name(stuck[0]))"])
    }
    /// Planned lifts whose last three sessions all missed at the same weight.
    func stalled() -> [String] {
        var seen = Set<String>()
        return state.routines.flatMap { r in r.ex.compactMap { c -> String? in
            guard seen.insert(c.id).inserted, library.mode(c) == .reps, state.policy(c, r) != .off else { return nil }
            return AppState.stalls(state.sessions(c.id, fallback: c), state.policy(c, r)) >= 3 ? c.id : nil
        } }
    }

    private func knowledge(_ q: String) -> CoachReply {
        let hits = Knowledge.search(q, limit: 2)
        guard let top = hits.first else { return help() }
        let also = hits.dropFirst().first.map { $0.score > top.score * 0.75 ? $0.note : nil } ?? nil
        return CoachReply(top.note.text, sources: [top.note.source], suggestions: also.map { [$0.title] } ?? [])
    }
}
