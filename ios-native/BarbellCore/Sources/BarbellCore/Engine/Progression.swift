import Foundation

// What to lift next. Everything is derived from the log each time it is needed: nothing is written
// into a finished workout and no counter can drift. A port of progression.js, checked against it.

public enum Policy: String, Sendable, CaseIterable, Identifiable {
    case off, linear, greyskull, double, time
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .off: "No automatic progression"; case .linear: "Linear progression"; case .greyskull: "Greyskull LP"
        case .double: "Double progression"; case .time: "Add time"
        }
    }
    public var summary: String {
        switch self {
        case .off: "Targets stay where you set them."
        case .linear: "Hit every rep in every set and the weight goes up. Repeated misses trigger a deload."
        case .greyskull: "Two straight sets, then one to failure. Beat the target on it and the weight goes up, twice as much if you double the reps. One failure resets 10%."
        case .double: "Work up through a rep range at the same weight. Reach the top in every set and the weight goes up, reps back to the bottom."
        case .time: "Hold every set for the full time and the target goes up."
        }
    }
    public static func allowed(_ mode: LogMode) -> [Policy] {
        switch mode { case .reps: [.off, .linear, .greyskull, .double]; case .time: [.off, .time]; case .cardio: [.off] }
    }
    var deloadAfter: Int { self == .greyskull ? 1 : 3 }
}

public enum Progression {
    public static let deloadFactor = 0.9
    static let maxBodyweightSets = 6
    static let secondsStep = 5.0

    static func validFactor(_ f: Double?) -> Double { if let f, f >= 0.5, f <= 0.95 { f } else { deloadFactor } }
    static func epley(_ w: Double, _ r: Double) -> Double? { w > 0 && r >= 1 ? round1(w * (1 + r / 30)) : nil }

    public static func snap(_ v: Double, _ step: Double) -> Double { step > 0 ? round1(jsRound(v / step) * step) : round1(v) }
    /// One step from where you are: on the grid it stays on the grid, off it the step is simply added.
    public static func addStep(_ v: Double, _ step: Double, grid inc: Double) -> Double {
        let onGrid = inc > 0 && abs(v - jsRound(v / inc) * inc) <= 0.1
        return max(0, onGrid ? snap(v + step, inc) : round1(v + step))
    }
    static func deload(_ cur: Double, _ step: Double) -> Double {
        var next = snap(cur * deloadFactor, step)
        if next >= cur { next = snap(cur - step, step) }
        return max(step, next)
    }

    /// Both bounds of a rep range, whole and in order; pairs for one-sided work.
    public static func repRange(_ reps: Double?, _ low: Double?, stride: Double = 1) -> (top: Double, bottom: Double) {
        func positive(_ v: Double?, _ d: Double) -> Double { if let v, v > 0 { max(1, jsRound(v)) } else { d } }
        func align(_ v: Double) -> Double { max(stride, (v / stride).rounded(.up) * stride) }
        let upper = align(positive(reps, 10)), lower = align(positive(low, max(1, upper - 2)))
        return lower >= upper ? (lower + stride, lower) : (upper, lower)
    }

    struct Candidate { var weight: Double, reps: Double, target: Double, factor: Double }
    /// The load and reps closest to a lighter estimated max that this exercise can really be loaded to.
    static func deloadCandidate(current: Double, targetWeight: Double?, targetReps: Double?, step: Double, factor: Double, repsMin: Double?, ranged: Bool, perSide: Bool) -> Candidate? {
        guard let baseWeight = targetWeight, let baseReps = targetReps else { return nil }
        let stride: Double = perSide ? 2 : 1
        let upper = max(stride, (baseReps / stride).rounded(.up) * stride)
        let range = ranged ? repRange(targetReps, repsMin, stride: stride) : nil
        let top = range.map { min($0.top, max($0.bottom, upper)) } ?? upper, bottom = range?.bottom ?? top
        let perLimb: (Double) -> Double = { perSide ? $0 / 2 : $0 }
        guard current > 0, step > 0, let base = epley(baseWeight, perLimb(upper)) else { return nil }
        let goal = round1(base * factor)
        struct Option { var w: Double, r: Double, error: Double, change: Double }
        var options: [Option] = []
        func add(_ w: Double, _ r: Double) { options.append(Option(w: w, r: r, error: abs((epley(w, perLimb(r)) ?? 0) - goal), change: abs(r - upper))) }
        for r in stride_(from: top, down: bottom, by: stride) {
            let ideal = goal / (1 + perLimb(r) / 30), allowCurrent = ranged && r < upper
            var grid: [Double] = []
            if ideal > 0 {
                for v in [(ideal / step).rounded(.down) * step, (ideal / step).rounded(.up) * step].map({ snap($0, step) }) where !grid.contains(v) && v > 0 && v <= current + 1e-9 && (allowCurrent || v < current - 1e-9) { grid.append(v) }
                grid.sort()
            }
            if allowCurrent, !grid.contains(current) { grid.append(current) }
            grid.forEach { add($0, r) }
        }
        // Nothing lighter can be loaded: hold the weight that was attempted.
        if options.isEmpty { for r in stride_(from: top, down: bottom, by: stride) { add(current, r) } }
        let best = options.min { a, b in
            if a.error != b.error { return a.error < b.error }
            if a.change != b.change { return a.change < b.change }
            return a.w != b.w ? a.w > b.w : a.r > b.r
        }
        return best.map { Candidate(weight: $0.w, reps: $0.r, target: goal, factor: factor) }
    }
    private static func stride_(from: Double, down to: Double, by: Double) -> [Double] { from < to ? [] : Array(stride(from: from, through: to, by: -by)) }
}

/// One past session of an exercise, reduced to what a policy judges.
public struct SessionRead: Sendable {
    public var d: String, mode: LogMode, target: ExerciseConfig
    public var goal: Double, weight: Double, ok: Bool
    var count = 0, low = 0.0, last = 0.0
}

public extension AppState {
    func defaultStep(_ id: String) -> Double {
        let heavy = ["upper legs", "lower legs", "back", "hips", "glutes"].contains(library[id]?.bp ?? "")
        return unit == "lb" ? (heavy ? 10 : 5) : (heavy ? 5 : 2.5)
    }
    func weightStep(_ cfg: ExerciseConfig) -> Double { if let inc = cfg.inc, inc > 0 { inc } else { defaultStep(cfg.id) } }
    /// The step for weight buttons; a timed exercise keeps the default because its own step is seconds.
    func loadStep(_ cfg: ExerciseConfig) -> Double { library.mode(cfg) == .reps ? weightStep(cfg) : defaultStep(cfg.id) }

    func policy(_ cfg: ExerciseConfig, _ routine: Routine?) -> Policy {
        let mode = library.mode(cfg)
        func filled(_ s: String?) -> String? { s?.isEmpty == false ? s : nil }
        let pick = filled(cfg.prog) ?? filled(routine?.prog) ?? (mode == .reps ? "linear" : "off")
        return Policy(rawValue: pick).flatMap { Policy.allowed(mode).contains($0) ? $0 : nil } ?? .off
    }

    func read(_ e: Entry, d: String, fallback: ExerciseConfig) -> SessionRead {
        let lib = library
        var target = e.target ?? fallback
        target.id = e.exercise
        let mode = lib.mode(target), logged = e.workSets
        let planned = (target.sets ?? 0) == 0 ? logged.count : target.sets!
        let enough = logged.count >= planned
        let sets = Array(logged.prefix(max(1, planned)))   // extra sets are extra: they never move the plan
        let loads = sets.filter(\.done).map { $0.w ?? 0 }
        let weight = lib.isAssisted(e.exercise) ? loads.filter { $0 > 0 }.min() ?? 0 : max(0, loads.max() ?? 0)
        if mode == .time {
            let goal = target.sec ?? 0, held = sets.map { $0.done ? $0.sec ?? 0 : 0 }
            return SessionRead(d: d, mode: mode, target: target, goal: goal, weight: weight, ok: goal > 0 && enough && !held.isEmpty && held.allSatisfy { $0 >= goal })
        }
        let goal = target.reps ?? 0, reps = sets.map { $0.done ? $0.r ?? 0 : 0 }
        return SessionRead(d: d, mode: mode, target: target, goal: goal, weight: weight, ok: goal > 0 && enough && !reps.isEmpty && reps.allSatisfy { $0 >= goal },
                           count: reps.count, low: reps.min() ?? 0, last: reps.last ?? 0)
    }
    func sessions(_ id: String, fallback: ExerciseConfig) -> [SessionRead] {
        workouts.compactMap { w in
            guard let e = w.entries.first(where: { $0.exercise == id }), !w.excluded(e), !e.doneWorkSets.isEmpty else { return nil }
            return read(e, d: w.d, fallback: fallback)
        }
    }
    /// Misses in a row at the present weight. Under double progression, beating your best at that weight is progress.
    static func stalls(_ s: [SessionRead], _ policy: Policy) -> Int {
        var n = 0
        for i in s.indices.reversed() {
            if s[i].ok { break }
            if i < s.count - 1, s[i].weight != s[i + 1].weight { break }
            if policy == .double {
                let run = s[..<i].reversed().prefix { $0.weight == s[i].weight }.map(\.low)
                if let best = run.max(), s[i].low > best { break }
            }
            n += 1
        }
        return n
    }

    func next(_ cfg: ExerciseConfig, _ routine: Routine? = nil) -> Prescription {
        let lib = library, mode = lib.mode(cfg), policy = policy(cfg, routine)
        let inc = mode == .time ? ((cfg.inc ?? 0) > 0 ? cfg.inc! : Progression.secondsStep) : weightStep(cfg)
        func out(_ kind: Prescription.Kind, weight: Double? = nil, reps: Double? = nil, sec: Double? = nil, sets: Int? = nil, _ template: String, _ args: JSONValue...) -> Prescription {
            Prescription(policy: policy.rawValue, kind: kind, weight: weight, reps: reps, sec: sec, sets: sets, why: [.string(template)] + args)
        }
        if policy == .off { return Prescription(policy: "off", kind: .off) }
        let helped = lib.isAssisted(cfg)
        let harder: (Double, Double) -> Double = { w, step in helped ? max(0, Progression.addStep(w, -step, grid: inc)) : Progression.addStep(w, step, grid: inc) }
        let easier: (Double) -> Double = { helped ? Progression.addStep($0, inc, grid: inc) : Progression.deload($0, inc) }

        let past = sessions(cfg.id, fallback: cfg).filter { $0.mode == mode }
        guard let last = past.last else { return out(.first, "Nothing logged yet — this session sets the baseline.") }
        let stalls = Self.stalls(past, policy), limit = policy.deloadAfter
        let n = JSONValue.number, unitText = JSONValue.string(unit)

        if mode == .time {
            let goal = last.goal > 0 ? last.goal : cfg.sec ?? 0
            if last.ok { return out(.up, sec: goal + inc, "Held every set for the full time — target up by {0}s.", n(inc)) }
            if stalls >= limit {
                let sec = Progression.deload(goal, 5)
                return out(.deload, sec: sec, "Short {0} sessions in a row — back off to {1}s and build up again.", n(Double(stalls)), n(sec))
            }
            return out(.hold, sec: last.goal > 0 ? last.goal : cfg.sec, "Last time came up short — same target again.")
        }

        let w = last.weight, repStep: Double = cfg.side == true ? 2 : 1
        if w <= 0 {
            // No load to change: progress in reps, then in sets.
            let goal = last.goal > 0 ? last.goal : cfg.reps ?? 0
            if !last.ok || goal <= 0 { return out(.hold, weight: 0, reps: goal > 0 ? goal : nil, "Bodyweight — same target again until every set is clean.") }
            let top = max(0, cfg.repsMax ?? 0)
            if top > 0, goal >= top {
                let sets = max(1, (cfg.sets ?? 0) > 0 ? cfg.sets! : last.count > 0 ? last.count : 1) + 1
                let bottom = max(1, min((cfg.reps ?? 0) > 0 ? cfg.reps! : top, top))
                if sets <= Progression.maxBodyweightSets { return out(.up, weight: 0, reps: bottom, sets: sets, "{0} reps in every set — add a set and go back to {1}.", n(goal), n(bottom)) }
                return out(.hold, weight: 0, reps: goal, "{0} sets of {1} — time to add weight or move to a harder variation.", n(Double(sets - 1)), n(goal))
            }
            return out(.up, weight: 0, reps: goal + repStep, "Bodyweight — every rep last time, so go for {0} this time.", n(goal + repStep))
        }

        func epleyDeload() -> Prescription? {
            guard !helped, mode == .reps, policy == .linear || policy == .double else { return nil }
            let was = last.target
            var t = cfg
            t.weight = was.weight ?? cfg.weight; t.reps = was.reps ?? cfg.reps; t.repsMin = was.repsMin ?? cfg.repsMin; t.sets = was.sets ?? cfg.sets
            t.bodyweight = was.bodyweight ?? cfg.bodyweight; t.side = was.side ?? cfg.side; t.intensifier = was.intensifier ?? cfg.intensifier
            if lib.isBodyweight(t) || t.intensifier?.type == .restpause { return nil }
            let ranged = policy == .double && t.repsMin != nil
            guard let c = Progression.deloadCandidate(current: w, targetWeight: t.weight, targetReps: t.reps, step: inc, factor: Progression.validFactor(cfg.deloadFactor), repsMin: t.repsMin, ranged: ranged, perSide: t.side == true) else { return nil }
            var p = c.weight >= w
                ? out(.deload, weight: c.weight, reps: c.reps, sets: t.sets, "Stalled {0} sessions — hold {1} {2} and use {3} reps.", n(Double(stalls)), n(c.weight), unitText, n(c.reps))
                : out(.deload, weight: c.weight, reps: c.reps, sets: t.sets, "Stalled {0} sessions — Epley deload to {1} {2} for {3} reps.", n(Double(stalls)), n(c.weight), unitText, n(c.reps))
            p.target1RM = c.target; p.deloadFactor = c.factor
            return p
        }

        if policy == .double {
            let range = Progression.repRange((cfg.reps ?? 0) > 0 ? cfg.reps : last.goal > 0 ? last.goal : 10, cfg.repsMin, stride: repStep)
            if last.ok {
                return out(.up, weight: harder(w, inc), reps: range.bottom, helped ? "Top of the rep range in every set — {0} {1} less help, back to {2} reps." : "Top of the rep range in every set — {0} {1} more, back to {2} reps.", n(inc), unitText, n(range.bottom))
            }
            if stalls >= limit {
                if let p = epleyDeload() { return p }
                let d = easier(w)
                return out(.deload, weight: d, reps: range.bottom, helped ? "Stalled {0} sessions — back to {1} {2} of help and build up again." : "Stalled {0} sessions — deload to {1} {2}.", n(Double(stalls)), n(d), unitText)
            }
            let aim = min(range.top, max(range.bottom, last.low + repStep))
            return out(.hold, weight: w, reps: aim, "Same weight — aim for {0} reps this time.", n(aim))
        }

        if last.ok {
            let twice = policy == .greyskull && last.goal > 0 && last.last >= last.goal * 2, step = twice ? inc * 2 : inc
            if twice { return out(.up, weight: harder(w, step), "Last set hit {0} reps — twice the target, so take a double jump of {1} {2}.", n(last.last), n(step), unitText) }
            return out(.up, weight: harder(w, step), helped ? "Every rep last time — {0} {1} less help." : "Every rep last time — {0} {1} more.", n(step), unitText)
        }
        if stalls >= limit {
            if let p = epleyDeload() { return p }
            let d = easier(w)
            if helped { return out(.deload, weight: d, "Missed reps — {0} {1} of help while you build back up.", n(d), unitText) }
            return stalls > 1 ? out(.deload, weight: d, "Missed reps {0} sessions running — reset to {1} {2} and work back up.", n(Double(stalls)), n(d), unitText)
                : out(.deload, weight: d, "Missed reps — reset to {0} {1} and work back up.", n(d), unitText)
        }
        return out(.hold, weight: w, "Missed reps last time — same weight again ({0} of {1} to go).", n(Double(limit - stalls)), n(Double(limit)))
    }

    /// Puts a prescription on rows that are not logged yet. Warm-ups and finished sets are never rewritten.
    static func apply(_ p: Prescription, to sets: [WorkoutSet], step: Double) -> [WorkoutSet] {
        if p.kind == .off || p.kind == .first { return sets }
        var out = sets.map { s -> WorkoutSet in
            if s.done || s.isWarmup { return s }
            var s = s
            if var both = s.sides {
                for side in Side.allCases where !both[side].done {
                    if let w = p.weight { both[side].w = w }
                    if let r = p.reps { both[side].r = r / 2 }
                }
                s.sides = both
                return s.synced()
            }
            if let w = p.weight { s.w = w }
            if let r = p.reps { s.r = r }
            if let sec = p.sec { s.sec = sec }
            return s
        }
        if let want = p.sets, let seed = out.last(where: { !$0.isWarmup }) {
            for _ in 0..<max(0, want - out.filter { !$0.isWarmup }.count) {
                if seed.isPerSide { out.append(WorkoutSet(w: p.weight ?? seed.w, r: p.reps ?? seed.r).split()); continue }
                var row = seed.copy()
                row.done = false; row.drops = nil; row.clusters = nil
                out.append(row)
            }
        }
        return reramp(out, step: step)
    }

    // MARK: Starting a session

    func entries(for routine: Routine) -> [Entry] {
        let lib = library, noProg = routine.excludeFromProgression == true
        return routine.ex.map { cfg in
            let plan = noProg ? Prescription(policy: "off", kind: .off) : next(cfg, routine)
            let step = loadStep(cfg)
            let sets = applyIntensifier(Self.apply(plan, to: buildSets(cfg, step: step, useTarget: plan.kind == .off), step: step), cfg)
            var target = cfg
            if let v = plan.weight { target.weight = v }
            if let v = plan.reps { target.reps = v }
            if let v = plan.sec { target.sec = v }
            if let v = plan.sets { target.sets = v }
            var e = Entry(exercise: cfg.id, sets: sets, target: target, plan: plan, sg: cfg.sg)
            if noProg { e.noProg = true }
            _ = lib
            return e
        }
    }
    /// A session from one or more routines, in order; each entry remembers where it came from.
    func session(routineIds: [String], day: Day = .today, start: Date = Date(), bodyWeight: Double? = nil) -> ActiveWorkout {
        var seen = Set<String>()
        let list = routineIds.filter { seen.insert($0).inserted }.compactMap { routine($0) }
        let all = list.flatMap { r in entries(for: r).map { e in var e = e; e.rid = r.id; return e } }
        return ActiveWorkout(d: day.iso, start: (start.timeIntervalSince1970 * 1000).rounded(), routineIds: list.map(\.id), name: Self.sessionName(list.map(\.name)) ?? "Freestyle", bw: bodyWeight, entries: all)
    }
    static func sessionName(_ names: [String]) -> String? {
        if names.isEmpty { return nil }
        return names.count <= 3 ? names.joined(separator: " + ") : "\(names[0]) + \(names[1]) + \(names.count - 2) more"
    }
    /// An exercise added during a workout: shaped like last time, or like its default.
    func freestyleEntry(_ id: String) -> Entry {
        var cfg = library.defaultConfig(id)
        if let last = lastEntry(id) { if let t = last.target { cfg = t; cfg.id = id; cfg.sg = nil }; cfg.sets = max(1, last.sets.count) }
        return Entry(exercise: id, sets: buildSets(cfg, step: loadStep(cfg), preferLast: true), target: cfg)
    }
}
