import Foundation

public enum LogMode: String, Codable, Sendable, CaseIterable { case reps, time, cardio }
public enum Side: String, Codable, Sendable, CaseIterable { case left = "L", right = "R" }
public enum SetKind: String, Codable, Sendable { case straight, dropset, restpause }

public struct Drop: Codable, Hashable, Sendable {
    public var w: Double, r: Double
    public init(w: Double, r: Double) { self.w = w; self.r = r }
    enum CodingKeys: String, CodingKey { case w, r }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self); w = c.num(.w) ?? 0; r = c.num(.r) ?? 0
    }
}
public struct Burst: Codable, Hashable, Sendable {
    public var r: Double, restSec: Double
    public init(r: Double, restSec: Double) { self.r = r; self.restSec = restSec }
    enum CodingKeys: String, CodingKey { case r, restSec }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self); r = c.num(.r) ?? 0; restSec = c.num(.restSec) ?? 0
    }
}

/// One limb of a one-sided set.
public struct LimbSet: Codable, Hashable, Sendable {
    public var w: Double, r: Double, done: Bool
    public var rir: Double?, rpe: Double?
    public var type: SetKind?
    public var drops: [Drop]?, clusters: [Burst]?
    public init(w: Double = 0, r: Double = 0, done: Bool = false) { self.w = w; self.r = r; self.done = done }
    enum CodingKeys: String, CodingKey { case w, r, done, rir, rpe, type, drops, clusters }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        w = c.num(.w) ?? 0; r = c.num(.r) ?? 0; done = c.flag(.done) ?? false
        rir = c.num(.rir); rpe = c.num(.rpe)
        let t: SetKind? = c.value(.type); type = t == .straight ? nil : t
        drops = c.has(.drops) ? c.list(.drops) : nil; clusters = c.has(.clusters) ? c.list(.clusters) : nil
    }
    public var kind: SetKind { type ?? .straight }
}
public struct Limbs: Codable, Hashable, Sendable {
    public var L: LimbSet, R: LimbSet
    public init(L: LimbSet, R: LimbSet) { self.L = L; self.R = R }
    public subscript(side: Side) -> LimbSet {
        get { side == .left ? L : R }
        set { if side == .left { L = newValue } else { R = newValue } }
    }
}

/// One row of an exercise. Which fields are filled depends on how the exercise is logged: weight and
/// reps, a held time, or minutes and speed.
public struct WorkoutSet: Codable, Hashable, Sendable, Identifiable {
    /// Identity on screen only; never written to disk.
    public var id = UUID()
    public var w: Double?, r: Double?, sec: Double?, min: Double?, speed: Double?
    public var done: Bool
    public var phase: String?, warmup: Bool?
    public var mode: String?, unit: String?
    public var type: SetKind?
    public var drops: [Drop]?, clusters: [Burst]?
    public var sides: Limbs?
    public var rir: Double?, rpe: Double?

    public init(w: Double? = nil, r: Double? = nil, sec: Double? = nil, min: Double? = nil, speed: Double? = nil, done: Bool = false) {
        self.w = w; self.r = r; self.sec = sec; self.min = min; self.speed = speed; self.done = done
    }
    enum CodingKeys: String, CodingKey { case w, r, sec, min, speed, done, phase, warmup, mode, unit, type, drops, clusters, sides, rir, rpe }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        w = c.num(.w); r = c.num(.r); sec = c.num(.sec); min = c.num(.min); speed = c.num(.speed)
        done = c.flag(.done) ?? false
        phase = c.str(.phase); warmup = c.flag(.warmup); mode = c.str(.mode); unit = c.str(.unit)
        type = c.value(.type)
        drops = c.has(.drops) ? c.list(.drops) : nil; clusters = c.has(.clusters) ? c.list(.clusters) : nil
        sides = c.value(.sides); rir = c.num(.rir); rpe = c.num(.rpe)
    }

    /// The same content as a new row.
    public func copy() -> WorkoutSet { var s = self; s.id = UUID(); return s }
}
