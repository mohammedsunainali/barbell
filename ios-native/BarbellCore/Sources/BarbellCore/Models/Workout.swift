import Foundation

/// Why the engine chose a number, as a template and its arguments, so the reason is always shown.
public struct Prescription: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case off, first, up, hold, deload }
    public var policy: String, kind: Kind
    public var weight: Double?, reps: Double?, sec: Double?, sets: Int?
    public var target1RM: Double?, deloadFactor: Double?
    public var why: [JSONValue]?
    public init(policy: String, kind: Kind, weight: Double? = nil, reps: Double? = nil, sec: Double? = nil, sets: Int? = nil, why: [JSONValue]? = nil) {
        self.policy = policy; self.kind = kind; self.weight = weight; self.reps = reps; self.sec = sec; self.sets = sets; self.why = why
    }
    enum CodingKeys: String, CodingKey { case policy, kind, weight, reps, sec, sets, target1RM, deloadFactor, why }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        policy = c.str(.policy) ?? "off"; kind = c.value(.kind) ?? .off
        weight = c.num(.weight); reps = c.num(.reps); sec = c.num(.sec); sets = c.int(.sets)
        target1RM = c.num(.target1RM); deloadFactor = c.num(.deloadFactor); why = c.value(.why)
    }
    /// The reason in words.
    public var reason: String? {
        guard let why, let template = why.first?.string else { return nil }
        return why.dropFirst().enumerated().reduce(template) { text, arg in
            let word: String = switch arg.element {
            case .number(let n): Format.number(n)
            case .string(let s): s
            default: ""
            }
            return text.replacingOccurrences(of: "{\(arg.offset)}", with: word)
        }
    }
}

/// What an exercise was when it was logged, kept so history still reads after a custom exercise is deleted.
public struct MuscleSnapshot: Codable, Hashable, Sendable {
    public var n: String?, bp: String?
    public var muscleWeights: [String: Double]?
    public var primaries: [String]?, secondaries: [String]?, muscleGroups: [String]?
    public init(n: String? = nil, bp: String? = nil, muscleWeights: [String: Double]? = nil) { self.n = n; self.bp = bp; self.muscleWeights = muscleWeights }
    enum CodingKeys: String, CodingKey { case n, bp, muscleWeights, primaries, secondaries, muscleGroups }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        n = c.str(.n); bp = c.str(.bp); muscleWeights = c.value(.muscleWeights)
        primaries = c.value(.primaries); secondaries = c.value(.secondaries); muscleGroups = c.value(.muscleGroups)
    }
}

/// One exercise inside a workout, running or finished.
public struct Entry: Codable, Hashable, Sendable, Identifiable {
    public var key = UUID()
    /// The exercise.
    public var exercise: String
    public var id: UUID { key }
    public var sets: [WorkoutSet]
    public var target: ExerciseConfig?
    public var plan: Prescription?
    public var sg: String?
    public var topW: Double?
    public var rid: String?
    public var noProg: Bool?
    public var note: String?, notePin: Bool?
    public var muscleSnapshot: MuscleSnapshot?
    public var n: String?

    public init(exercise: String, sets: [WorkoutSet], target: ExerciseConfig? = nil, plan: Prescription? = nil, sg: String? = nil) {
        self.exercise = exercise; self.sets = sets; self.target = target; self.plan = plan; self.sg = sg
    }
    enum CodingKeys: String, CodingKey { case exercise = "id", sets, target, plan, sg, topW, rid, noProg, note, notePin, muscleSnapshot, n }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        exercise = c.str(.exercise) ?? ""; sets = c.list(.sets)
        target = c.value(.target)
        if target?.id == "" { target?.id = exercise }
        plan = c.value(.plan); sg = c.str(.sg); topW = c.num(.topW); rid = c.str(.rid)
        noProg = c.flag(.noProg); note = c.str(.note); notePin = c.flag(.notePin)
        muscleSnapshot = c.value(.muscleSnapshot); n = c.str(.n)
    }
}

/// A finished session. Times are milliseconds since 1970, as the web app stores them.
public struct Workout: Codable, Hashable, Sendable, Identifiable {
    public var id: String, d: String
    public var start: Double?, end: Double?
    public var routineIds: [String]?, routineId: String?
    public var name: String?
    public var bw: Double?
    public var entries: [Entry]
    public var prs: [String]?
    public var vol: Double?
    public var excludeFromProgression: Bool?
    public var note: String?
    /// Set when another app asked for this workout.
    public var origin: WorkoutOrigin?

    public init(id: String = newID(), d: String, start: Double? = nil, end: Double? = nil, name: String? = nil, entries: [Entry] = []) {
        self.id = id; self.d = d; self.start = start; self.end = end; self.name = name; self.entries = entries
    }
    enum CodingKeys: String, CodingKey { case id, d, start, end, routineIds, routineId, name, bw, entries, prs, vol, excludeFromProgression, note, origin }
    public init(from d0: Decoder) throws {
        let c = try d0.container(keyedBy: CodingKeys.self)
        guard let day = c.str(.d), Day(day) != nil else { throw DecodingError.dataCorruptedError(forKey: .d, in: c, debugDescription: "a workout has no date") }
        id = c.str(.id) ?? newID(); d = day; start = c.num(.start); end = c.num(.end)
        routineIds = c.has(.routineIds) ? c.strings(.routineIds) : nil; routineId = c.str(.routineId)
        name = c.str(.name); bw = c.num(.bw); entries = c.list(.entries)
        prs = c.has(.prs) ? c.strings(.prs) : nil; vol = c.num(.vol)
        excludeFromProgression = c.flag(.excludeFromProgression); note = c.str(.note); origin = c.value(.origin)
    }
    /// When it happened: the start time, or the day itself for a record that never had one.
    public var time: Double { if let start, start > 0 { start } else { Day(d)?.utcMilliseconds ?? 0 } }
    public var date: Date { start.map { Date(timeIntervalSince1970: $0 / 1000) } ?? Day(d)?.noon ?? .distantPast }
    public var duration: TimeInterval? { if let start, let end, end > start { (end - start) / 1000 } else { nil } }
}

public struct Backfill: Codable, Hashable, Sendable {
    public var durationMin: Double, replaceId: String?
    public init(durationMin: Double, replaceId: String? = nil) { self.durationMin = durationMin; self.replaceId = replaceId }
}

/// A rest that is counting down. Kept as an end time, so it is right after a relaunch or a locked phone.
public struct RestTimer: Codable, Hashable, Sendable {
    public var startedAt: Date, endsAt: Date
    public var label: String?
    public init(startedAt: Date, seconds: Double, label: String? = nil) { self.startedAt = startedAt; endsAt = startedAt.addingTimeInterval(seconds); self.label = label }
    public var total: TimeInterval { endsAt.timeIntervalSince(startedAt) }
}

/// The session in progress.
public struct ActiveWorkout: Codable, Hashable, Sendable, Identifiable {
    public var id: String, d: String
    public var start: Double
    public var routineIds: [String]
    public var name: String
    public var bw: Double?
    public var cur: Int
    public var entries: [Entry]
    public var note: String?
    public var backfill: Backfill?
    public var rest: RestTimer?
    /// Set when another app asked for this workout.
    public var origin: WorkoutOrigin?

    public init(id: String = newID(), d: String, start: Double, routineIds: [String] = [], name: String, bw: Double? = nil, entries: [Entry]) {
        self.id = id; self.d = d; self.start = start; self.routineIds = routineIds; self.name = name; self.bw = bw; cur = 0; self.entries = entries
    }
    enum CodingKeys: String, CodingKey { case id, d, start, routineIds, routineId, name, bw, cur, entries, note, backfill, rest, origin }
    public init(from d0: Decoder) throws {
        let c = try d0.container(keyedBy: CodingKeys.self)
        id = c.str(.id) ?? newID(); d = c.str(.d) ?? Day.today.iso
        start = c.num(.start) ?? Date().timeIntervalSince1970 * 1000
        let ids = c.strings(.routineIds); routineIds = ids.isEmpty ? c.strings(.routineId) : ids
        name = c.str(.name) ?? "Workout"; bw = c.num(.bw); entries = c.list(.entries)
        cur = Swift.max(0, Swift.min(c.int(.cur) ?? 0, entries.count - 1))
        note = c.str(.note); backfill = c.value(.backfill); rest = c.value(.rest); origin = c.value(.origin)
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(d, forKey: .d); try c.encode(start, forKey: .start)
        try c.encode(routineIds, forKey: .routineIds); try c.encode(name, forKey: .name)
        try c.encodeIfPresent(bw, forKey: .bw); try c.encode(cur, forKey: .cur); try c.encode(entries, forKey: .entries)
        try c.encodeIfPresent(note, forKey: .note); try c.encodeIfPresent(backfill, forKey: .backfill); try c.encodeIfPresent(rest, forKey: .rest)
        try c.encodeIfPresent(origin, forKey: .origin)
    }
    public var startDate: Date { Date(timeIntervalSince1970: start / 1000) }
}
