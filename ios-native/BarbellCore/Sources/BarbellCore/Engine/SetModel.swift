import Foundation

// What a logged row means: warm-up or work, straight or extended, both arms or one at a time.

public extension LimbSet {
    static func drops(of s: LimbSet) -> [Drop] { s.kind == .dropset ? s.drops ?? [] : [] }
    static func bursts(of s: LimbSet) -> [Burst] { s.kind == .restpause ? s.clusters ?? [] : [] }
    var volume: Double { done ? w * r + Self.drops(of: self).reduce(0) { $0 + $1.w * $1.r } : 0 }
}

public extension WorkoutSet {
    var isWarmup: Bool {
        if let phase, !phase.isEmpty { return ["warmup", "warm-up", "warm_up"].contains(phase.lowercased().trimmingCharacters(in: .whitespaces)) }
        return warmup == true
    }
    var kind: SetKind { type ?? .straight }
    var dropList: [Drop] { kind == .dropset ? drops ?? [] : [] }
    var burstList: [Burst] { kind == .restpause ? clusters ?? [] : [] }
    var isPerSide: Bool { sides != nil }
    /// Also true when only one arm is done.
    var hasWork: Bool { sides.map { $0.L.done || $0.R.done } ?? done }
    /// Weight × reps that was really done, each side at its own load, drops included.
    var volume: Double {
        if let sides { return sides.L.volume + sides.R.volume }
        return done ? (w ?? 0) * (r ?? 0) + dropList.reduce(0) { $0 + $1.w * $1.r } : 0
    }
    /// A one-sided row counts as two things to tick.
    var units: Int { isPerSide ? 2 : 1 }
    var doneUnits: Int { sides.map { ($0.L.done ? 1 : 0) + ($0.R.done ? 1 : 0) } ?? (done ? 1 : 0) }

    private static func token(_ s: String?) -> String { (s ?? "").lowercased().trimmingCharacters(in: .whitespaces) }
    private static func explicit(mode: String?, unit: String?) -> LogMode? {
        if let m = LogMode(rawValue: token(mode)) { return m }
        switch token(unit) {
        case "rep", "reps", "repetition", "repetitions": return .reps
        case "sec", "secs", "second", "seconds": return .time
        case "min", "mins", "minute", "minutes": return .cardio
        default: return nil
        }
    }
    static func inferred(_ t: ExerciseConfig?) -> LogMode? {
        guard let t else { return nil }
        if let m = t.mode { return m }
        if t.min != nil || t.speed != nil { return .cardio }
        if t.sec != nil { return .time }
        return t.reps != nil ? .reps : nil
    }
    func mode(_ target: ExerciseConfig?) -> LogMode {
        if let m = Self.explicit(mode: mode, unit: unit) ?? Self.inferred(target) { return m }
        if Self.token(mode) == "amrap" { return .reps }
        if min != nil || speed != nil { return .cardio }
        if sec != nil { return .time }
        return .reps
    }

    // MARK: Editing

    /// Repeats "20 % lighter" in half-unit steps.
    static func nextDrop(_ w: Double, pct: Double? = nil) -> Double {
        let p = Swift.min(90, Swift.max(1, (pct ?? 20) == 0 ? 20 : pct ?? 20))
        return jsRound(Swift.max(0, w * (1 - p / 100)) * 2) / 2
    }
    static func nextBurst(_ r: Double) -> Double { Swift.max(1, jsRound(r / 2)) }
    /// 12 → 6, 3, 2, 1: the bursts that add up to the total.
    static func splitBursts(_ total: Double) -> [Double] {
        var out: [Double] = [], left = Swift.max(0, jsRound(total))
        while left > 0 { let b = Swift.min(left, nextBurst(left)); out.append(b); left -= b }
        return out
    }

    /// Splits a row into left and right, half the reps each.
    func split() -> WorkoutSet {
        var s = self
        let half = LimbSet(w: w ?? 0, r: jsRound((r ?? 0) / 2))
        s.sides = Limbs(L: half, R: half); s.rir = nil; s.rpe = nil
        return s.synced()
    }
    /// Rebuilds the row's summary from its two sides: total reps, heavier load, done when both are.
    func synced() -> WorkoutSet {
        guard let sides else { return self }
        var s = self
        s.r = sides.L.r + sides.R.r; s.w = Swift.max(sides.L.w, sides.R.w); s.done = sides.L.done && sides.R.done
        s.rir = nil; s.rpe = nil
        let rirs = [sides.L.rir, sides.R.rir].compactMap { $0 }, rpes = [sides.L.rpe, sides.R.rpe].compactMap { $0 }
        if let v = rirs.min() { s.rir = v } else if let v = rpes.max() { s.rpe = v }
        s.drops = nil; s.clusters = nil
        let k = sides.L.kind != .straight ? sides.L.kind : sides.R.kind
        s.type = k == .straight ? nil : k
        return s
    }
    mutating func edit(_ side: Side, _ change: (inout LimbSet) -> Void) {
        guard var both = sides else { return }
        change(&both[side]); sides = both; self = synced()
    }

    /// How hard the set was, on one scale at a time. For a one-sided row the rating belongs to both sides.
    mutating func rate(_ scale: EffortScale, _ value: Double?) {
        let rir = scale == .rir ? value : nil, rpe = scale == .rpe ? value : nil
        if var both = sides {
            for side in Side.allCases { both[side].rir = rir; both[side].rpe = rpe }
            sides = both; self = synced(); return
        }
        self.rir = rir; self.rpe = rpe
    }

    /// Adds a lighter drop straight after the set (both sides for a one-sided row).
    mutating func addDrop(pct: Double? = nil) {
        func grow(_ s: inout LimbSet) {
            let list = LimbSet.drops(of: s)
            s.type = .dropset; s.clusters = nil; s.drops = list + [Drop(w: Self.nextDrop(list.last?.w ?? s.w, pct: pct), r: s.r)]
        }
        if var both = sides { grow(&both.L); grow(&both.R); sides = both; self = synced(); return }
        let list = dropList
        type = .dropset; clusters = nil; drops = list + [Drop(w: Self.nextDrop(list.last?.w ?? w ?? 0, pct: pct), r: r ?? 0)]
    }
    /// Adds a short-rest burst; its reps join the row's total.
    mutating func addBurst(restSec: Double) {
        func grow(_ s: inout LimbSet) {
            let list = LimbSet.bursts(of: s), add = Self.nextBurst(list.last?.r ?? s.r)
            s.type = .restpause; s.drops = nil; s.clusters = list + [Burst(r: add, restSec: restSec)]; s.r += add
        }
        if var both = sides { grow(&both.L); grow(&both.R); sides = both; self = synced(); return }
        let list = burstList, add = Self.nextBurst(list.last?.r ?? r ?? 0)
        type = .restpause; drops = nil; clusters = list + [Burst(r: add, restSec: restSec)]; r = (r ?? 0) + add
    }
    /// Removes the last drop or burst; the last one gone makes it a straight set again.
    mutating func removeLastExtra() {
        func shrink(_ s: inout LimbSet) {
            if s.kind == .dropset { s.drops?.removeLast(); if s.drops?.isEmpty != false { s.type = nil; s.drops = nil } }
            else if s.kind == .restpause { let b = s.clusters?.popLast(); s.r = Swift.max(0, s.r - (b?.r ?? 0)); if s.clusters?.isEmpty != false { s.type = nil; s.clusters = nil } }
        }
        if var both = sides { shrink(&both.L); shrink(&both.R); sides = both; self = synced(); return }
        if kind == .dropset { drops?.removeLast(); if drops?.isEmpty != false { type = nil; drops = nil } }
        else if kind == .restpause { let b = clusters?.popLast(); r = Swift.max(0, (r ?? 0) - (b?.r ?? 0)); if clusters?.isEmpty != false { type = nil; clusters = nil } }
    }
}

public extension Entry {
    var workSets: [WorkoutSet] { sets.filter { !$0.isWarmup } }
    var doneWorkSets: [WorkoutSet] { sets.filter { $0.done && !$0.isWarmup } }
    var units: Int { sets.reduce(0) { $0 + $1.units } }
    var doneUnits: Int { sets.reduce(0) { $0 + $1.doneUnits } }
    var hasOpenSet: Bool { sets.contains { !$0.done } }
    /// The configuration to read the rows with, also for old records that saved none.
    var config: ExerciseConfig { target ?? ExerciseConfig(id: exercise) }
}
