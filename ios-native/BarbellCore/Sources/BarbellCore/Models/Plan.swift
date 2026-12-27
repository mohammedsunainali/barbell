import Foundation

public struct Intensifier: Codable, Hashable, Sendable {
    public var type: SetKind
    public var count: Double?, pct: Double?, restSec: Double?, totalReps: Double?
    public init(type: SetKind, count: Double? = nil, pct: Double? = nil, restSec: Double? = nil, totalReps: Double? = nil) {
        self.type = type; self.count = count; self.pct = pct; self.restSec = restSec; self.totalReps = totalReps
    }
    enum CodingKeys: String, CodingKey { case type, count, pct, restSec, totalReps }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        type = c.value(.type) ?? .straight
        count = c.num(.count); pct = c.num(.pct); restSec = c.num(.restSec); totalReps = c.num(.totalReps)
    }
}

/// How one exercise is planned inside a routine, and the target it was given inside a workout.
/// `reps` is always the total across both sides for a one-sided exercise.
public struct ExerciseConfig: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var sets: Int?
    public var reps: Double?, repsMin: Double?, repsMax: Double?
    public var weight: Double?, sec: Double?, min: Double?, speed: Double?
    public var mode: LogMode?
    public var prog: String?, inc: Double?, deloadFactor: Double?
    public var restSec: Double?, warmupRestSec: Double?, warmupSets: Int?
    public var bodyweight: Bool?, side: Bool?, assisted: Bool?
    public var intensifier: Intensifier?
    public var sg: String?
    public var note: String?

    public init(id: String, sets: Int? = nil, reps: Double? = nil, repsMin: Double? = nil, weight: Double? = nil, sec: Double? = nil, min: Double? = nil, speed: Double? = nil, mode: LogMode? = nil) {
        self.id = id; self.sets = sets; self.reps = reps; self.repsMin = repsMin; self.weight = weight
        self.sec = sec; self.min = min; self.speed = speed; self.mode = mode
    }
    enum CodingKeys: String, CodingKey {
        case id, sets, reps, repsMin, repsMax, weight, sec, min, speed, mode, prog, inc, deloadFactor, restSec, warmupRestSec, warmupSets, bodyweight, side, assisted, intensifier, sg, note
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = c.str(.id) ?? ""
        sets = c.int(.sets); reps = c.num(.reps); repsMin = c.num(.repsMin); repsMax = c.num(.repsMax)
        weight = c.num(.weight); sec = c.num(.sec); min = c.num(.min); speed = c.num(.speed)
        mode = c.value(.mode); prog = c.str(.prog); inc = c.num(.inc); deloadFactor = c.num(.deloadFactor)
        restSec = c.num(.restSec); warmupRestSec = c.num(.warmupRestSec); warmupSets = c.int(.warmupSets)
        bodyweight = c.flag(.bodyweight); side = c.flag(.side); assisted = c.flag(.assisted)
        intensifier = c.value(.intensifier); sg = c.str(.sg); note = c.str(.note)
    }
}

public struct Routine: Codable, Hashable, Sendable, Identifiable {
    public var id: String, name: String
    public var emoji: String?
    public var ex: [ExerciseConfig]
    public var prog: String?
    public var excludeFromProgression: Bool?
    /// The generated plan this routine came from, if any.
    public var gen: String?
    public init(id: String = newID(), name: String, emoji: String? = nil, ex: [ExerciseConfig] = [], gen: String? = nil) {
        self.id = id; self.name = name; self.emoji = emoji; self.ex = ex; self.gen = gen
    }
    enum CodingKeys: String, CodingKey { case id, name, emoji, ex, prog, excludeFromProgression, gen }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = c.str(.id) ?? newID(); name = c.str(.name) ?? ""; emoji = c.str(.emoji)
        ex = c.list(ExerciseConfig.self, .ex).filter { !$0.id.isEmpty }
        prog = c.str(.prog); excludeFromProgression = c.flag(.excludeFromProgression); gen = c.str(.gen)
    }
}
