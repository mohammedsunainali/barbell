import Foundation

/// Estimated one-rep max (Epley). Above 12 reps an estimate says more about endurance, so none is made.
public struct Estimate: Hashable, Sendable { public var est: Double, w: Double, r: Double }
public struct EstimatePoint: Hashable, Sendable, Identifiable {
    public var t: Double, d: String, est: Double, w: Double, r: Double
    public var id: Double { t }
}

public enum OneRepMax {
    public static let repCap = 12.0
    public static func estimate(_ w: Double?, _ r: Double?) -> Double? {
        guard let w, let r, w > 0, r >= 1, r <= repCap else { return nil }
        return round1(r == 1 ? w : w * (1 + jsRound(r) / 30))
    }
}

public extension ExerciseLibrary {
    func bestSet(_ e: Entry) -> Estimate? {
        if isAssisted(e.exercise) { return nil }
        var best: Estimate?
        for s in e.doneWorkSets { if let est = OneRepMax.estimate(s.w, s.r), est > best?.est ?? 0 { best = Estimate(est: est, w: s.w ?? 0, r: jsRound(s.r ?? 0)) } }
        return best
    }
}

public struct FinishedWorkout: Sendable {
    public var workout: Workout
    /// Exercises with a heavier top set than ever, and those with only a better estimate.
    public var weightRecords: [String], estimateRecords: [(id: String, est: Double, previous: Double)]
}
public extension FinishedWorkout {
    /// One that was filed earlier, to show it again. Better estimates are only known at the moment of finishing.
    init(filed w: Workout) { self.init(workout: w, weightRecords: w.prs ?? [], estimateRecords: []) }
}

public extension AppState {
    func estimates(_ id: String) -> [EstimatePoint] {
        let lib = library
        return workouts.compactMap { w in
            guard let e = w.entries.first(where: { $0.exercise == id }), let b = lib.bestSet(e) else { return nil }
            return EstimatePoint(t: w.time, d: w.d, est: b.est, w: b.w, r: b.r)
        }
    }
    func bestEstimate(_ id: String) -> EstimatePoint? { estimates(id).reduce(nil) { b, p in p.est > b?.est ?? 0 ? p : b } }

    /// Turns the running session into history. Nothing is saved here; see `commit`.
    func finish(_ a: ActiveWorkout, now: Date = Date()) -> FinishedWorkout {
        let lib = library
        var records: [String] = [], better: [(id: String, est: Double, previous: Double)] = []
        // A session logged into the past cannot claim records against what came after it.
        if a.backfill == nil {
            for e in a.entries {
                let loads = e.doneWorkSets.compactMap(\.w).filter { $0 > 0 }
                let top = loads.reduce(nil) { m, w in m.map { lib.better(e.exercise, $0, w) } ?? w } ?? 0
                if lib.beats(e.exercise, top, bestWeight(e.exercise)) { if !records.contains(e.exercise) { records.append(e.exercise) } }
                else if let now = lib.bestSet(e) {
                    let before = bestEstimate(e.exercise)?.est ?? 0
                    if now.est > before { better.append((e.exercise, now.est, before)) }
                }
            }
        }
        var w = Workout(id: a.id, d: a.d, start: a.start, end: a.backfill.map { a.start + max(1, $0.durationMin) * 60_000 } ?? (now.timeIntervalSince1970 * 1000).rounded(), name: a.name)
        w.entries = a.entries.filter { $0.sets.contains(where: \.hasWork) }.map { e in
            var d = Entry(exercise: e.exercise, sets: e.sets, target: e.target)
            let top = lib.bestWeight(e)
            d.topW = top != 0 ? top : nil; d.rid = e.rid; d.noProg = e.noProg == true ? true : nil
            // Editing an old workout: an exercise deleted since then lives on only in what was stored with it.
            d.muscleSnapshot = e.muscleSnapshot; d.n = e.n
            if let ex = lib[e.exercise], ex.isCustom { d.muscleSnapshot = ex.snapshot }
            if let note = e.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty { d.note = note; d.notePin = e.notePin == true ? true : nil }
            return d
        }
        w.routineIds = a.routineIds; w.routineId = a.routineIds.first; w.bw = a.bw; w.prs = records
        if !w.entries.isEmpty, w.entries.allSatisfy({ $0.noProg == true }) { w.excludeFromProgression = true }
        if let note = a.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty { w.note = note }
        w.vol = w.volume; w.origin = a.origin
        return FinishedWorkout(workout: w, weightRecords: records, estimateRecords: better)
    }
    /// Files a finished workout: in date order, once, with working weights updated for a live session.
    mutating func commit(_ w: Workout, backfill: Backfill? = nil) {
        let lib = library
        workouts.removeAll { $0.id == w.id || $0.id == backfill?.replaceId }
        if backfill == nil {
            for e in w.entries {
                let top = lib.bestWeight(e)
                if top > 0, lib.beats(e.exercise, top, exWeights[e.exercise]?.w ?? 0) { exWeights[e.exercise] = ConfirmedWeight(w: top, d: w.d) }
            }
        }
        let at = workouts.lastIndex { $0.d < w.d || ($0.d == w.d && ($0.start ?? 0) <= (w.start ?? 0)) }.map { $0 + 1 } ?? 0
        workouts.insert(w, at: at)
    }
}
