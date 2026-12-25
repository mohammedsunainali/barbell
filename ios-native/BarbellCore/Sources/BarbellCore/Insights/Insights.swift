import Foundation

public struct SeriesPoint: Hashable, Sendable, Identifiable {
    public var date: Date, value: Double
    public var id: Date { date }
    public init(date: Date, value: Double) { self.date = date; self.value = value }
}
public struct WeekBar: Hashable, Sendable, Identifiable { public var start: Day, workouts: Int, minutes: Double, volume: Double, sets: Int; public var id: Int { start.number } }
public struct ExerciseSession: Sendable, Identifiable {
    public var id: String, d: String, date: Date, mode: LogMode, target: ExerciseConfig?, sets: [WorkoutSet], value: Double?, estimate: Double?, volume: Double?, record: Bool
}
public struct ExerciseHistory: Sendable {
    public enum Metric: String, Sendable { case weight, reps, sec, min }
    public var mode: LogMode, metric: Metric, best: Double, sessions: [ExerciseSession], points: [SeriesPoint], estimates: [SeriesPoint]
}
public struct StrengthRow: Hashable, Sendable, Identifiable { public var id: String, name: String, estimate: Double, date: String, current: Double, muscle: Muscle? }
public struct EffortSummary: Hashable, Sendable { public var done: Int, rated: Int, hard: Int, averageRIR: Double?, histogram: [Int] }

public extension AppState {
    /// Sets per muscle. A supporting muscle counts 0.4; warm-ups do not count.
    func load(_ list: [Workout], only pick: ((WorkoutSet) -> Bool)? = nil) -> [Muscle: Double] {
        let lib = library
        return list.reduce(into: [:]) { out, w in
            for e in w.entries {
                let n = Double(e.doneWorkSets.filter { pick?($0) ?? true }.count)
                if n > 0 { for (m, share) in lib[e.exercise]?.muscles ?? e.loggedMuscles { out[m, default: 0] += share * n } }
            }
        }
    }
    func load(_ r: Routine) -> [Muscle: Double] {
        let lib = library
        return r.ex.reduce(into: [:]) { out, c in for (m, share) in lib[c.id]?.muscles ?? [:] { out[m, default: 0] += share * Double(max(1, c.sets ?? 1)) } }
    }
    /// Trained hardest first, then what was not trained, head to toe.
    static func rank(_ load: [Muscle: Double]) -> (worked: [Muscle], missed: [Muscle]) {
        let order = Dictionary(uniqueKeysWithValues: Muscle.allCases.enumerated().map { ($1, $0) })
        let worked = Muscle.allCases.filter { (load[$0] ?? 0) > 0 }.sorted { load[$0]! != load[$1]! ? load[$0]! > load[$1]! : order[$0]! < order[$1]! }
        return (worked, Muscle.allCases.filter { (load[$0] ?? 0) <= 0 })
    }
    /// Workouts in a window: 7 is this calendar week, 0 is everything.
    func workouts(inLast days: Int, today: Day = .today) -> [Workout] {
        if days == 0 { return workouts }
        if days == 7 { let s = today.weekStart(weekStart); return workouts.filter { Day($0.d)?.weekStart(weekStart) == s } }
        return workouts.filter { (Day($0.d)?.number ?? 0) > today.number - days }
    }
    func weekBars(_ count: Int, today: Day = .today) -> [WeekBar] {
        let first = today.weekStart(weekStart).adding(-7 * (count - 1))
        var bars = (0..<count).map { WeekBar(start: first.adding(7 * $0), workouts: 0, minutes: 0, volume: 0, sets: 0) }
        for w in workouts {
            guard let day = Day(w.d), day >= first, day <= today else { continue }
            let i = (day.number - first.number) / 7
            guard bars.indices.contains(i) else { continue }
            bars[i].workouts += 1; bars[i].minutes += (w.duration ?? 0) / 60; bars[i].volume += w.vol ?? w.volume; bars[i].sets += w.workSetsDone
        }
        return bars
    }

    /// Everything the exercise page shows about the past, in one pass.
    func history(_ id: String) -> ExerciseHistory {
        let lib = library
        struct Row { var w: Workout, e: Entry, mode: LogMode, sets: [WorkoutSet] }
        let rows = workouts.compactMap { w -> Row? in
            guard let e = w.entries.first(where: { $0.exercise == id }), let mode = lib.metricMode(e) else { return nil }
            return Row(w: w, e: e, mode: mode, sets: lib.metricRows(e, mode))
        }.sorted { $0.w.time < $1.w.time }
        guard let mode = rows.last?.mode else { return ExerciseHistory(mode: lib.mode(ExerciseConfig(id: id)), metric: .weight, best: 0, sessions: [], points: [], estimates: []) }
        let loaded = rows.contains { $0.mode == .reps && lib.bestWeight($0.e) > 0 }
        let metric: ExerciseHistory.Metric = mode == .cardio ? .min : mode == .time ? .sec : loaded ? .weight : .reps
        var best = 0.0, record: String?, points: [SeriesPoint] = [], estimates: [SeriesPoint] = [], out: [ExerciseSession] = []
        for r in rows {
            var value: Double?
            if r.mode == mode {
                value = switch metric {
                case .min: r.sets.reduce(0) { $0 + ($1.min ?? 0) }
                case .sec: r.sets.compactMap(\.sec).max() ?? 0
                case .reps: r.sets.compactMap(\.r).max() ?? 0
                case .weight: lib.bestWeight(r.e)
                }
            }
            let est = r.mode == .reps ? lib.bestSet(r.e)?.est : nil
            if let v = value, v > 0 {
                points.append(SeriesPoint(date: r.w.date, value: v))
                if best <= 0 || (metric == .weight && lib.isAssisted(id) ? v < best : v > best) { best = v; record = r.w.id }
            }
            if let est { estimates.append(SeriesPoint(date: r.w.date, value: est)) }
            out.append(ExerciseSession(id: r.w.id, d: r.w.d, date: r.w.date, mode: r.mode, target: r.e.target, sets: r.sets, value: value, estimate: est, volume: r.mode == .reps ? r.sets.reduce(0) { $0 + $1.volume } : nil, record: false))
        }
        for i in out.indices { out[i].record = out[i].id == record }
        return ExerciseHistory(mode: mode, metric: metric, best: best, sessions: out.reversed(), points: points, estimates: estimates)
    }

    /// Best estimated max for every exercise, and what is likely left of it after time away.
    func strengthRows(now: Date = Date()) -> [StrengthRow] {
        let lib = library, t = now.timeIntervalSince1970 * 1000
        var best: [String: (est: Double, d: String)] = [:], last: [String: Double] = [:], entry: [String: Entry] = [:]
        for w in workouts { for e in w.entries {
            entry[e.exercise] = entry[e.exercise] ?? e
            if !e.doneWorkSets.isEmpty { last[e.exercise] = max(last[e.exercise] ?? 0, w.time) }
            if let b = lib.bestSet(e), b.est > best[e.exercise]?.est ?? 0 { best[e.exercise] = (b.est, w.d) }
        } }
        return best.map { id, b in
            let m = lib[id]?.muscles ?? entry[id]?.loggedMuscles ?? [:]
            return StrengthRow(id: id, name: lib.name(id, entry: entry[id]), estimate: b.est, date: b.d, current: round1(b.est * Recovery.kept(t - (last[id] ?? 0))), muscle: Muscle.allCases.max { (m[$0] ?? 0, 0) < (m[$1] ?? 0, 0) })
        }.sorted { $0.current != $1.current ? $0.current > $1.current : $0.name < $1.name }
    }

    func effortSummary(inLast days: Int, today: Day = .today) -> EffortSummary {
        var done = 0, rated: [Double] = []
        for w in workouts(inLast: days, today: today) { for e in w.entries { for s in e.doneWorkSets { done += 1; if let r = s.reserve { rated.append(r) } } } }
        var bins = [0, 0, 0, 0, 0]
        for r in rated { bins[min(4, max(0, Int(r)))] += 1 }
        return EffortSummary(done: done, rated: rated.count, hard: rated.filter { $0 <= 3 }.count, averageRIR: rated.count >= 5 ? rated.reduce(0, +) / Double(rated.count) : nil, histogram: bins)
    }
}
public extension WorkoutSet {
    /// Effort as reps in reserve, whichever scale it was logged on. nil when it was not rated.
    var reserve: Double? { rir ?? rpe.map { 10 - $0 } }
}
