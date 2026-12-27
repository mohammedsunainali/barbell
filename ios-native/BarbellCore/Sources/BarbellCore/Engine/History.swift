import Foundation

// Reading the training log back. A port of the web app's history.js; GoldenTests holds the two together.

public struct LastTime: Sendable { public let d: String, sets: [WorkoutSet], target: ExerciseConfig? }

public extension Workout {
    /// Whether an entry stays out of progression: a planned deload, or a rehab block.
    func excluded(_ e: Entry) -> Bool { excludeFromProgression == true || e.noProg == true }
    var volume: Double { entries.reduce(0) { $0 + $1.sets.reduce(0) { $0 + ($1.isWarmup ? 0 : $1.volume) } } }
    var workSetsDone: Int { entries.reduce(0) { $0 + $1.doneWorkSets.count } }
}

public extension ExerciseLibrary {
    /// Best load of one entry's finished work sets; the least help on an assistance machine.
    func bestWeight(_ e: Entry) -> Double {
        let target = e.target
        let work = e.sets.filter { !$0.isWarmup }
        let reps = work.filter { $0.mode(target) == .reps && $0.done }
        let done = reps.isEmpty ? work.filter(\.done) : reps
        let helped = isAssisted(e.exercise)
        var best = 0.0, usable = false
        for s in done {
            guard let w = s.w, !(helped && w <= 0) else { continue }
            best = usable ? better(e.exercise, best, w) : w
            usable = true
        }
        if usable { return best }
        // Records from before warm-ups were marked may carry only the confirmed top weight.
        if let top = e.topW, (WorkoutSet.inferred(target) ?? .reps) == .reps, !work.contains(where: { $0.mode(target) != .reps }), !e.sets.contains(where: \.isWarmup),
           best <= 0 || (helped ? top > 0 && top < best : top > best) { best = top }
        return best
    }
    /// What an entry is measured by: reps before time before cardio.
    func metricMode(_ e: Entry) -> LogMode? {
        for m in [LogMode.reps, .time, .cardio] where !metricRows(e, m).isEmpty { return m }
        return nil
    }
    func metricRows(_ e: Entry, _ mode: LogMode) -> [WorkoutSet] { e.sets.filter { !$0.isWarmup && $0.done && $0.mode(e.target) == mode } }
}

public extension AppState {
    func lastEntry(_ id: String) -> LastTime? {
        for w in workouts.reversed() {
            guard let e = w.entries.first(where: { $0.exercise == id }), !w.excluded(e) else { continue }
            let done = e.doneWorkSets
            if !done.isEmpty { return LastTime(d: w.d, sets: done, target: e.target) }
        }
        return nil
    }
    func bestWeight(_ id: String) -> Double {
        let lib = library
        var best = 0.0
        for w in workouts { for e in w.entries where e.exercise == id {
            let v = lib.bestWeight(e)
            if v > 0 { best = best > 0 ? lib.better(id, best, v) : v }
        } }
        return best
    }
    /// The latest note the person pinned for next time.
    func pinnedNote(_ id: String) -> (note: String, d: String)? {
        for w in workouts.reversed() {
            if let e = w.entries.first(where: { $0.exercise == id }), e.notePin == true, let n = e.note?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty { return (n, w.d) }
        }
        return nil
    }

    // MARK: The week

    func routine(_ id: String?) -> Routine? { id.flatMap { id in routines.first { $0.id == id } } }
    func routines(on day: Day) -> [Routine] {
        if let set = dayPlan[day.iso] {
            if set == "rest" { return [] }
            if let r = routine(set) { return [r] }
        }
        return (week[day.weekday] ?? []).compactMap { routine($0) }
    }
    /// The first of the next six days without training, so moving a workout never replaces another one.
    func nextFreeDay(after day: Day) -> Day? { (1...6).map { day.adding($0) }.first { routines(on: $0).isEmpty } }
    func nextTraining(after day: Day) -> (day: Day, routines: [Routine])? {
        for i in 1...7 {
            let d = day.adding(i), list = routines(on: d)
            if list.contains(where: { !$0.ex.isEmpty }) { return (d, list) }
        }
        return nil
    }
    /// Weeks in a row with training. An empty current week does not break the run.
    func streakWeeks(today: Day = .today) -> Int {
        let weeks = Set(workouts.compactMap { Day($0.d)?.weekStart(weekStart) })
        var cur = today.weekStart(weekStart), n = 0
        if !weeks.contains(cur) { cur = cur.adding(-7) }
        while weeks.contains(cur) { n += 1; cur = cur.adding(-7) }
        return n
    }
    var latestBodyWeight: BodyWeight? { bodyweight.last }

    // MARK: Building rows

    static var maxWarmups: Int { 5 }

    /// The rows a planned exercise starts with: warm-ups the plan asks for, then the work sets.
    func buildSets(_ cfg: ExerciseConfig, step: Double = 2.5, preferLast: Bool = false, useTarget: Bool = false) -> [WorkoutSet] {
        var rows = workRows(cfg, preferLast: preferLast, useTarget: useTarget)
        for _ in 0..<min(Self.maxWarmups, max(0, cfg.warmupSets ?? 0)) { rows = Self.addingWarmup(rows, mode: library.mode(cfg), target: cfg, step: step) }
        return rows
    }
    private func workRows(_ cfg: ExerciseConfig, preferLast: Bool, useTarget: Bool) -> [WorkoutSet] {
        let last = lastEntry(cfg.id), n = max(1, cfg.sets ?? 1)
        func regular(_ i: Int) -> WorkoutSet? { last.map { i < $0.sets.count ? $0.sets[i] : $0.sets[$0.sets.count - 1] } }
        func previous(_ i: Int) -> WorkoutSet? { useTarget ? nil : regular(i) }
        func or(_ v: Double?, _ d: Double) -> Double { (v ?? 0) == 0 ? d : v! }
        switch library.mode(cfg) {
        case .cardio:
            return (0..<n).map { i in
                let p = previous(i)
                return WorkoutSet(min: p != nil ? p!.min : or(cfg.min, 20), speed: p != nil ? p!.speed : or(cfg.speed, 8))
            }
        case .time:
            return (0..<n).map { i in
                let p = previous(i).flatMap { ($0.sec ?? 0) > 0 ? $0 : nil }
                return WorkoutSet(w: p != nil ? p!.w ?? 0 : cfg.weight ?? 0, sec: p?.sec ?? or(cfg.sec, 45))
            }
        case .reps:
            let known = exWeights[cfg.id]?.w ?? 0
            return (0..<n).map { i in
                let used = previous(i).flatMap { ($0.r ?? 0) > 0 ? $0 : nil }, reg = regular(i)
                let w: Double? = useTarget ? ((cfg.weight ?? 0) > 0 ? cfg.weight : (reg?.r ?? 0) > 0 ? reg?.w : cfg.weight)
                    : preferLast && used != nil ? used?.w : known > 0 ? known : used != nil ? used?.w : cfg.weight
                let row = WorkoutSet(w: w, r: used != nil ? used?.r : cfg.reps)
                guard cfg.side == true else { return row }
                var split = row.split()
                if let s = used?.sides { split.sides = Limbs(L: LimbSet(w: s.L.w, r: s.L.r), R: LimbSet(w: s.R.w, r: s.R.r)); split = split.synced() }
                return split
            }
        }
    }

    /// Adds a warm-up at the end of the warm-up block, halfway between the one before and the first work set.
    static func addingWarmup(_ rows: [WorkoutSet], mode: LogMode, target: ExerciseConfig, step: Double = 2.5) -> [WorkoutSet] {
        let first = rows.firstIndex { !$0.isWarmup }
        let at = first ?? rows.count
        let prev = at > 0 ? rows[at - 1] : nil, work = first.map { rows[$0] }
        func ramp(_ to: Double) -> Double {
            let from = prev?.w ?? 0
            if to <= 0 { return 0 }
            if to <= from { return to }
            return max(0, min(to, ((from + (to - from) / 2) / step).rounded(.down) * step))
        }
        func or(_ v: Double?, _ d: Double) -> Double { (v ?? 0) == 0 ? d : v! }
        var warm: WorkoutSet
        let load = ramp(work != nil ? work!.w ?? 0 : target.weight ?? 0)
        switch mode {
        case .cardio: warm = WorkoutSet(min: prev != nil ? prev!.min : work != nil ? work!.min : or(target.min, 20), speed: prev != nil ? prev!.speed : work != nil ? work!.speed : or(target.speed, 8))
        case .time: warm = WorkoutSet(w: load, sec: prev != nil ? prev!.sec : work != nil ? work!.sec : or(target.sec, 45))
        case .reps: warm = WorkoutSet(w: load, r: work != nil ? work!.r : prev != nil ? prev!.r : target.reps)
        }
        warm.phase = "warmup"; warm.warmup = true
        var out = rows
        out.insert(warm, at: at)
        return out
    }
    /// Aims the warm-ups at what the work sets now weigh. Warm-ups already done keep their weight.
    static func reramp(_ rows: [WorkoutSet], step: Double = 2.5) -> [WorkoutSet] {
        guard let first = rows.firstIndex(where: { !$0.isWarmup }), first > 0, let target = rows[first].w, target > 0 else { return rows }
        var out = rows, from = 0.0
        for i in 0..<first {
            if out[i].done { from = out[i].w ?? 0; continue }
            let w = target > from ? max(0, min(target, ((from + (target - from) / 2) / step).rounded(.down) * step)) : target
            out[i].w = w; from = w
        }
        return out
    }
    /// Lays the planned drops or bursts onto rows whose weight is already final.
    func applyIntensifier(_ sets: [WorkoutSet], _ cfg: ExerciseConfig) -> [WorkoutSet] {
        guard let x = cfg.intensifier, x.type != .straight else { return sets }
        if x.type == .dropset {
            let count = Int(max(1, jsRound(x.count ?? 1) == 0 ? 1 : jsRound(x.count ?? 1)))
            func chain(_ w: Double, _ r: Double) -> [Drop] {
                var w = w
                return (0..<count).map { _ in w = WorkoutSet.nextDrop(w, pct: x.pct); return Drop(w: w, r: r) }
            }
            return sets.map { s in
                if s.isWarmup { return s }
                var s = s
                if var both = s.sides {
                    for side in Side.allCases { both[side].type = .dropset; both[side].drops = chain(both[side].w, both[side].r) }
                    s.sides = both
                    return s.synced()
                }
                s.type = .dropset; s.drops = chain(s.w ?? 0, s.r ?? 0)
                return s
            }
        }
        let rest = max(5, (x.restSec ?? 0) == 0 ? 15 : x.restSec!), total = max(1, jsRound(x.totalReps ?? 1) == 0 ? 1 : jsRound(x.totalReps ?? 1))
        let source = sets.first { !$0.isWarmup }
        let w = (source ?? sets.first)?.w ?? 0
        var warm = WorkoutSet(w: w, r: max(1, jsRound(cfg.reps ?? 1)))
        warm.phase = "warmup"
        var work = WorkoutSet(w: w, r: total)
        work.type = .restpause
        if cfg.side == true {
            func limb(_ side: Side, _ reps: Double) -> LimbSet {
                var l = LimbSet(w: source?.sides?[side].w ?? w, r: reps)
                l.type = .restpause; l.clusters = WorkoutSet.splitBursts(reps).map { Burst(r: $0, restSec: rest) }
                return l
            }
            work.sides = Limbs(L: limb(.left, (total / 2).rounded(.up)), R: limb(.right, (total / 2).rounded(.down)))
            return [warm, work.synced()]
        }
        work.clusters = WorkoutSet.splitBursts(total).map { Burst(r: $0, restSec: rest) }
        return [warm, work]
    }
}

/// Effort scales. RIR counts the reps left in the tank; RPE reads the same thing from 10 down.
public enum EffortScale: String, Sendable, CaseIterable {
    case rir, rpe
    public var name: String { rawValue.uppercased() }
    public var range: ClosedRange<Double> { self == .rir ? 0...10 : 6...10 }
    /// One tap. Empty is not zero: minus on an empty value leaves it empty, plus starts at the bottom.
    public func step(_ cur: Double?, up: Bool) -> Double? {
        guard let cur else { return up ? range.lowerBound : nil }
        let n = jsRound((cur + (up ? 0.5 : -0.5)) * 100) / 100
        if !up, n < range.lowerBound { return nil }
        return up ? min(range.upperBound, n) : n
    }
}
public extension AppState { var effortScale: EffortScale? { effort.flatMap(EffortScale.init) } }
