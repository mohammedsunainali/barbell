import Foundation

public struct Exercise: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    /// Name, body part, equipment and main muscle, in the library's own words.
    public var n: String, bp: String, eq: String, tg: String
    public var sm: [String]
    public var desc: String?
    public var custom: Bool?, assisted: Bool?
    public var primaries: [String]?, secondaries: [String]?, muscleGroups: [String]?
    var weights: [String: Double]?

    public init(id: String, n: String, bp: String, eq: String, tg: String = "", sm: [String] = []) {
        self.id = id; self.n = n; self.bp = bp; self.eq = eq; self.tg = tg; self.sm = sm
    }
    enum CodingKeys: String, CodingKey { case id, n, bp, eq, tg, sm, desc, custom, assisted, primaries, secondaries, muscleGroups, weights = "m" }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        guard let key = c.str(.id), let name = c.str(.n) else { throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "an exercise needs an id and a name") }
        id = key; n = name; bp = c.str(.bp) ?? ""; eq = c.str(.eq) ?? ""; tg = c.str(.tg) ?? ""; sm = c.strings(.sm)
        desc = c.str(.desc); custom = c.flag(.custom); assisted = c.flag(.assisted)
        primaries = c.has(.primaries) ? c.strings(.primaries) : nil
        secondaries = c.has(.secondaries) ? c.strings(.secondaries) : nil
        muscleGroups = c.has(.muscleGroups) ? c.strings(.muscleGroups) : nil
        weights = c.value(.weights)
    }
    public var name: String { Format.title(n) }
    public var isCardio: Bool { bp == "cardio" }
    public var isCustom: Bool { custom == true }
    /// Your own body, or a band whose "weight" is a colour: nothing meaningful to load.
    public var isBodyweight: Bool { ["body weight", "band", "resistance band"].contains(eq) }
    /// Assistance machines run the other way round: less help is the harder set and the record.
    public var isAssisted: Bool {
        if let assisted { return assisted }
        return eq == "leverage machine" && n.range(of: #"\bassist(ed)?\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
    /// Muscles trained: 1 for the main ones, 0.4 for the supporting ones.
    public var muscles: [Muscle: Double] {
        if let weights { return Muscle.map(weights) }
        var out: [Muscle: Double] = [:]
        func add(_ name: String, _ w: Double) { if let m = Muscle(named: name) { out[m] = max(out[m] ?? 0, w) } }
        let parts = (primaries ?? []) + (secondaries ?? [])
        if parts.contains(where: { Muscle(named: $0) != nil }) {
            primaries?.forEach { add($0, 1) }; secondaries?.forEach { add($0, Muscle.secondary) }
        } else if let muscleGroups, !muscleGroups.isEmpty { muscleGroups.forEach { add($0, 1) } }
        else { add(tg, 1); sm.forEach { add($0, Muscle.secondary) } }
        return out.isEmpty ? Muscle.byBodyPart[bp] ?? [:] : out
    }
    public var primaryMuscles: [Muscle] { let m = muscles; return Muscle.allCases.filter { m[$0] == 1 } }
    public var secondaryMuscles: [Muscle] { let m = muscles; return Muscle.allCases.filter { (m[$0] ?? 0) > 0 && m[$0]! < 1 } }

    public var snapshot: MuscleSnapshot {
        var s = MuscleSnapshot(n: n, bp: bp, muscleWeights: Dictionary(uniqueKeysWithValues: muscles.map { ($0.key.rawValue, $0.value) }))
        s.primaries = primaryMuscles.map(\.rawValue); s.secondaries = secondaryMuscles.map(\.rawValue)
        s.muscleGroups = (primaryMuscles + secondaryMuscles).map(\.rawValue)
        return s
    }
}

/// The muscles a body map can shade, head to toe.
public enum Muscle: String, CaseIterable, Codable, Sendable, Identifiable {
    case trapezius, deltoids, chest, upperBack = "upper-back", serratus, biceps, triceps, forearm, abs, obliques, lowerBack = "lower-back"
    case gluteal, quadriceps, hamstring, adductors, hipFlexors = "hip-flexors", calves, tibialis
    public var id: String { rawValue }
    static let secondary = 0.4

    public var name: String {
        switch self {
        case .trapezius: "Traps"; case .deltoids: "Shoulders"; case .chest: "Chest"; case .upperBack: "Upper back"; case .serratus: "Serratus"
        case .biceps: "Biceps"; case .triceps: "Triceps"; case .forearm: "Forearms"; case .abs: "Abs"; case .obliques: "Obliques"
        case .lowerBack: "Lower back"; case .gluteal: "Glutes"; case .quadriceps: "Quads"; case .hamstring: "Hamstrings"
        case .adductors: "Adductors"; case .hipFlexors: "Hip flexors"; case .calves: "Calves"; case .tibialis: "Shins"
        }
    }
    private static let alias: [String: Muscle] = [
        "abs": .abs, "pectorals": .chest, "biceps": .biceps, "glutes": .gluteal, "delts": .deltoids, "triceps": .triceps, "upper back": .upperBack, "lats": .upperBack,
        "calves": .calves, "quads": .quadriceps, "forearms": .forearm, "hamstrings": .hamstring, "spine": .lowerBack, "traps": .trapezius, "adductors": .adductors,
        "serratus anterior": .serratus, "abductors": .gluteal, "levator scapulae": .trapezius, "shoulders": .deltoids, "deltoids": .deltoids, "rear deltoids": .deltoids,
        "rotator cuff": .deltoids, "quadriceps": .quadriceps, "core": .abs, "abdominals": .abs, "lower abs": .abs, "chest": .chest, "upper chest": .chest,
        "hip flexors": .hipFlexors, "obliques": .obliques, "lower back": .lowerBack, "rhomboids": .upperBack, "trapezius": .trapezius, "back": .upperBack,
        "latissimus dorsi": .upperBack, "brachialis": .biceps, "soleus": .calves, "shins": .tibialis, "wrists": .forearm, "wrist flexors": .forearm,
        "wrist extensors": .forearm, "grip muscles": .forearm, "groin": .adductors, "inner thighs": .adductors,
    ]
    /// Every spelling the library uses. Muscles a map cannot draw (hands, ankles) give nil.
    public init?(named raw: String) {
        let s = raw.lowercased().trimmingCharacters(in: .whitespaces)
        if let m = Muscle(rawValue: s) ?? Self.alias[s] { self = m } else { return nil }
    }
    static func map(_ weights: [String: Double]) -> [Muscle: Double] {
        weights.reduce(into: [:]) { if let m = Muscle(rawValue: $1.key), $1.value > 0 { $0[m] = $1.value } }
    }
    static let byBodyPart: [String: [Muscle: Double]] = [
        "chest": [.chest: 1], "back": [.upperBack: 0.75, .lowerBack: 0.25], "shoulders": [.deltoids: 1], "upper arms": [.biceps: 0.5, .triceps: 0.5],
        "lower arms": [.forearm: 1], "waist": [.abs: 0.7, .obliques: 0.3], "upper legs": [.quadriceps: 0.4, .hamstring: 0.35, .gluteal: 0.25],
        "lower legs": [.calves: 0.8, .tibialis: 0.2], "neck": [.trapezius: 1],
        "full body": [.chest: 0.2, .upperBack: 0.2, .gluteal: 0.2, .quadriceps: 0.2, .hamstring: 0.1, .abs: 0.1], "cardio": [:],
    ]
}
