import Foundation

public struct BodyWeight: Codable, Hashable, Sendable, Identifiable {
    public var d: String, w: Double, t: Double?
    public var id: String { d }
    public init(d: String, w: Double, t: Double? = nil) { self.d = d; self.w = w; self.t = t }
    enum CodingKeys: String, CodingKey { case d, w, t }
    public init(from dec: Decoder) throws {
        let c = try dec.container(keyedBy: CodingKeys.self)
        guard let day = c.str(.d), Day(day) != nil, let v = c.num(.w), v > 0 else { throw DecodingError.dataCorruptedError(forKey: .d, in: c, debugDescription: "bad weigh-in") }
        d = day; w = v; t = c.num(.t)
    }
}
public struct ConfirmedWeight: Codable, Hashable, Sendable {
    public var w: Double, d: String?
    public init(w: Double, d: String? = nil) { self.w = w; self.d = d }
    enum CodingKeys: String, CodingKey { case w, d }
    public init(from dec: Decoder) throws {
        if let v = try? dec.singleValueContainer().decode(Double.self) { w = v; return }
        let c = try dec.container(keyedBy: CodingKeys.self); w = c.num(.w) ?? 0; d = c.str(.d)
    }
}
public struct EquipmentProfile: Codable, Hashable, Sendable, Identifiable {
    public var id: String, name: String, equipment: [String]
    public init(id: String = "eq" + newID(), name: String, equipment: [String] = []) { self.id = id; self.name = name; self.equipment = equipment }
    enum CodingKeys: String, CodingKey { case id, name, equipment }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = c.str(.id) ?? "eq" + newID(); name = c.str(.name) ?? "My equipment"; equipment = c.strings(.equipment)
    }
}
public struct Reminder: Codable, Hashable, Sendable {
    public var on: Bool, time: String, tz: String?
    public init(on: Bool = false, time: String = "08:00", tz: String? = nil) { self.on = on; self.time = time; self.tz = tz }
    enum CodingKeys: String, CodingKey { case on, time, tz }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self); on = c.flag(.on) ?? false; time = c.str(.time) ?? "08:00"; tz = c.str(.tz)
    }
}

/// The answers given in onboarding. Everything is optional: a skipped question stays empty.
public struct Profile: Codable, Hashable, Sendable {
    public var displayName = ""
    public var goals: [String] = []
    public var experience: String?, environment: String?
    public var equipment: [String]?
    public var daysPerWeek: Int?, duration: Int?
    public var weekdays: [Int] = []
    public var gender: String?, dob: String?, heightCm: Double?
    public var limits: [String] = []
    public var avoidEx: [String] = [], preferEx: [String] = []
    public var planVariant: Int?
    var extras: [String: JSONValue] = [:]
    public init() {}

    private static let known: Set<String> = ["displayName", "goals", "experience", "environment", "equipment", "daysPerWeek", "duration", "weekdays", "gender", "dob", "heightCm", "limits", "avoidEx", "preferEx", "planVariant"]
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: AnyKey.self)
        displayName = c.str(AnyKey("displayName")) ?? ""; goals = c.strings(AnyKey("goals"))
        experience = c.str(AnyKey("experience")); environment = c.str(AnyKey("environment"))
        equipment = c.has(AnyKey("equipment")) ? c.strings(AnyKey("equipment")) : nil
        daysPerWeek = c.int(AnyKey("daysPerWeek")); duration = c.int(AnyKey("duration")); weekdays = c.list(AnyKey("weekdays"))
        gender = c.str(AnyKey("gender")); dob = c.str(AnyKey("dob")); heightCm = c.num(AnyKey("heightCm"))
        limits = c.strings(AnyKey("limits")); avoidEx = c.strings(AnyKey("avoidEx")); preferEx = c.strings(AnyKey("preferEx"))
        planVariant = c.int(AnyKey("planVariant"))
        for k in c.allKeys where !Self.known.contains(k.stringValue) { extras[k.stringValue] = c.value(k) }
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        for (k, v) in extras { try c.encode(v, forKey: AnyKey(k)) }
        try c.encode(displayName, forKey: AnyKey("displayName")); try c.encode(goals, forKey: AnyKey("goals"))
        try c.encodeIfPresent(experience, forKey: AnyKey("experience")); try c.encodeIfPresent(environment, forKey: AnyKey("environment"))
        try c.encodeIfPresent(equipment, forKey: AnyKey("equipment")); try c.encodeIfPresent(daysPerWeek, forKey: AnyKey("daysPerWeek"))
        try c.encodeIfPresent(duration, forKey: AnyKey("duration")); try c.encode(weekdays, forKey: AnyKey("weekdays"))
        try c.encodeIfPresent(gender, forKey: AnyKey("gender")); try c.encodeIfPresent(dob, forKey: AnyKey("dob")); try c.encodeIfPresent(heightCm, forKey: AnyKey("heightCm"))
        try c.encode(limits, forKey: AnyKey("limits")); try c.encode(avoidEx, forKey: AnyKey("avoidEx")); try c.encode(preferEx, forKey: AnyKey("preferEx"))
        try c.encodeIfPresent(planVariant, forKey: AnyKey("planVariant"))
    }
}

public struct OnboardingProgress: Codable, Hashable, Sendable {
    public var version = 4, step = "welcome", complete = false
    public init() {}
    enum CodingKeys: String, CodingKey { case version, step, complete }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        version = c.int(.version) ?? 0; step = c.str(.step) ?? "welcome"; complete = c.flag(.complete) ?? false
    }
}

/// Everything the person owns except the session in progress. The JSON has the same field names as
/// the web app's profile, so a backup moves between them in both directions.
public struct AppState: Codable, Hashable, Sendable {
    public var unit = "kg"
    public var restSec: Double = 90, restPauseSec: Double = 15
    public var sound = true, haptics = true, keepAwake = true, weighIn = false, liveActivity = true
    public var body = "male"
    public var targetW: Double?
    public var bodyweight: [BodyWeight] = []
    public var routines: [Routine] = []
    /// Weekday (0 Sunday) to routine ids, in training order.
    public var week: [Int: [String]] = [:]
    /// A day set by hand: a routine id, or "rest".
    public var dayPlan: [String: String] = [:]
    public var personalization = Profile()
    public var onboarding = OnboardingProgress()
    public var exWeights: [String: ConfirmedWeight] = [:]
    public var workouts: [Workout] = []
    public var customEx: [Exercise] = []
    public var reminder = Reminder()
    public var effort: String?
    public var equipProfiles: [EquipmentProfile] = [], activeEquipId: String?, equipFilterOn = false
    public var exNotes: [String: String] = [:]
    public var favEx: [String] = []
    public var weekStart = 1
    public var wdec = 1
    public var barWeights: [String: Double] = [:]
    var extras: [String: JSONValue] = [:]
    public init() {}

    private static let known: Set<String> = ["unit", "restSec", "restPauseSec", "sound", "haptics", "keepAwake", "weighIn", "liveActivity", "body", "targetW", "bodyweight", "routines", "week", "dayPlan", "personalization", "onboarding", "exWeights", "workouts", "customEx", "reminder", "effort", "equipProfiles", "activeEquipId", "equipFilterOn", "exNotes", "favEx", "weekStart", "wdec", "barWeights", "active"]

    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: AnyKey.self)
        func k(_ s: String) -> AnyKey { AnyKey(s) }
        unit = c.str(k("unit")) == "lb" ? "lb" : "kg"
        restSec = max(0, c.num(k("restSec")) ?? 90); restPauseSec = c.num(k("restPauseSec")) ?? 15
        sound = c.flag(k("sound")) ?? true; haptics = c.flag(k("haptics")) ?? true; keepAwake = c.flag(k("keepAwake")) ?? true
        weighIn = c.flag(k("weighIn")) ?? false; liveActivity = c.flag(k("liveActivity")) ?? true
        body = c.str(k("body")) == "female" ? "female" : "male"; targetW = c.num(k("targetW"))
        bodyweight = c.list(k("bodyweight")); routines = c.list(k("routines"))
        let days: [String: JSONValue] = c.value(k("week")) ?? [:]
        for (day, v) in days {
            guard let n = Int(day), (0...6).contains(n) else { continue }
            let ids = v.array?.compactMap(\.string) ?? v.string.map { [$0] } ?? []
            if !ids.isEmpty { week[n] = ids }
        }
        for (day, v) in (c.value(k("dayPlan")) ?? [String: JSONValue]()) { if let id = v.string { dayPlan[day] = id } }
        personalization = c.value(k("personalization")) ?? Profile(); onboarding = c.value(k("onboarding")) ?? OnboardingProgress()
        exWeights = c.value(k("exWeights")) ?? [:]
        workouts = c.list(k("workouts")); customEx = c.list(k("customEx"))
        reminder = c.value(k("reminder")) ?? Reminder(); effort = c.str(k("effort"))
        if effort == nil, c.flag(k("showRir")) == true { effort = "rir" }
        equipProfiles = c.list(k("equipProfiles")); activeEquipId = c.str(k("activeEquipId")); equipFilterOn = c.flag(k("equipFilterOn")) ?? false
        for (id, v) in (c.value(k("exNotes")) ?? [String: JSONValue]()) { if let s = v.string { exNotes[id] = s } }
        favEx = c.strings(k("favEx")); weekStart = c.int(k("weekStart")).flatMap { [0, 1, 6].contains($0) ? $0 : nil } ?? 1; wdec = c.int(k("wdec")) == 2 ? 2 : 1
        for (id, v) in (c.value(k("barWeights")) ?? [String: JSONValue]()) { if let n = v.number { barWeights[id] = n } }
        for key in c.allKeys where !Self.known.contains(key.stringValue) { extras[key.stringValue] = c.value(key) }
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        func k(_ s: String) -> AnyKey { AnyKey(s) }
        for (key, v) in extras { try c.encode(v, forKey: k(key)) }
        try c.encode(unit, forKey: k("unit")); try c.encode(restSec, forKey: k("restSec")); try c.encode(restPauseSec, forKey: k("restPauseSec"))
        try c.encode(sound, forKey: k("sound")); try c.encode(haptics, forKey: k("haptics")); try c.encode(keepAwake, forKey: k("keepAwake"))
        try c.encode(weighIn, forKey: k("weighIn")); try c.encode(liveActivity, forKey: k("liveActivity")); try c.encode(body, forKey: k("body"))
        if let targetW { try c.encode(targetW, forKey: k("targetW")) } else { try c.encodeNil(forKey: k("targetW")) }
        try c.encode(bodyweight, forKey: k("bodyweight")); try c.encode(routines, forKey: k("routines"))
        try c.encode(Dictionary(uniqueKeysWithValues: week.map { (String($0.key), $0.value) }), forKey: k("week")); try c.encode(dayPlan, forKey: k("dayPlan"))
        try c.encode(personalization, forKey: k("personalization")); try c.encode(onboarding, forKey: k("onboarding")); try c.encode(exWeights, forKey: k("exWeights"))
        try c.encode(workouts, forKey: k("workouts")); try c.encode(customEx, forKey: k("customEx")); try c.encode(reminder, forKey: k("reminder"))
        try c.encodeIfPresent(effort, forKey: k("effort")); try c.encode(equipProfiles, forKey: k("equipProfiles")); try c.encodeIfPresent(activeEquipId, forKey: k("activeEquipId"))
        try c.encode(equipFilterOn, forKey: k("equipFilterOn")); try c.encode(exNotes, forKey: k("exNotes")); try c.encode(favEx, forKey: k("favEx"))
        try c.encode(weekStart, forKey: k("weekStart")); try c.encode(wdec, forKey: k("wdec")); try c.encode(barWeights, forKey: k("barWeights"))
    }

    public var hasTraining: Bool { !workouts.isEmpty || !routines.isEmpty || !bodyweight.isEmpty }
}
