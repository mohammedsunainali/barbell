import Foundation

/// Kilograms and pounds. Rounded to what a gym can load, so a number converted there and back lands
/// where it started. Body weight keeps a tenth, since it is never loaded on a bar.
public enum Units {
    static let lbPerKg = 2.2046226218
    public static func weight(_ v: Double, to unit: String) -> Double { unit == "lb" ? jsRound(v * lbPerKg * 2) / 2 : jsRound(v / lbPerKg * 4) / 4 }
    public static func body(_ v: Double, to unit: String) -> Double { jsRound((unit == "lb" ? v * lbPerKg : v / lbPerKg) * 10) / 10 }
}

private extension WorkoutSet {
    func converted(_ u: String) -> WorkoutSet {
        var s = self
        if var both = s.sides {
            for side in Side.allCases { both[side].w = Units.weight(both[side].w, to: u); both[side].drops = both[side].drops?.map { Drop(w: Units.weight($0.w, to: u), r: $0.r) } }
            s.sides = both
            return s.synced()
        }
        s.w = s.w.map { Units.weight($0, to: u) }; s.drops = s.drops?.map { Drop(w: Units.weight($0.w, to: u), r: $0.r) }
        return s
    }
}
private extension ExerciseConfig {
    func converted(_ u: String) -> ExerciseConfig {
        var c = self
        c.weight = c.weight.map { Units.weight($0, to: u) }
        if let inc = c.inc, inc > 0, c.mode == nil || c.mode == .reps { c.inc = Units.weight(inc, to: u) }
        return c
    }
}
private extension Entry {
    func converted(_ u: String) -> Entry {
        var e = self
        e.topW = e.topW.map { Units.weight($0, to: u) }; e.target = e.target?.converted(u); e.sets = e.sets.map { $0.converted(u) }
        return e
    }
}

public extension AppState {
    /// Every stored weight in the other unit. Volumes are added up again from the converted sets.
    func converted(to u: String) -> AppState {
        guard u != unit else { return self }
        var s = self
        s.unit = u
        s.bodyweight = bodyweight.map { var b = $0; b.w = Units.body(b.w, to: u); return b }
        s.targetW = targetW.map { Units.body($0, to: u) }
        s.exWeights = exWeights.mapValues { ConfirmedWeight(w: Units.weight($0.w, to: u), d: $0.d) }
        s.barWeights = barWeights.mapValues { Units.weight($0, to: u) }
        s.routines = routines.map { var r = $0; r.ex = r.ex.map { $0.converted(u) }; return r }
        s.workouts = workouts.map { var w = $0; w.entries = w.entries.map { $0.converted(u) }; w.bw = w.bw.map { Units.body($0, to: u) }; if w.vol != nil { w.vol = w.volume }; return w }
        return s
    }
}
public extension ActiveWorkout {
    func converted(to u: String) -> ActiveWorkout {
        var a = self
        a.entries = entries.map { $0.converted(u) }; a.bw = bw.map { Units.body($0, to: u) }
        return a
    }
}
