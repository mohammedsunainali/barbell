import Foundation

/// A place in a session that a movement fills.
enum Slot: String, CaseIterable, Sendable {
    case squat, hinge, lunge, chest, press, row, pull, quads, hams, calves, side, rear, biceps, triceps, core, engine, mobility
    /// The movements a session is built around: more sets, longer rests.
    var isMain: Bool { [.squat, .hinge, .lunge, .chest, .press, .row, .pull].contains(self) }
    /// What to train instead when a slot has nothing left to offer.
    var fallback: Slot? {
        switch self {
        case .squat, .lunge, .hams: .hinge
        case .quads: .calves
        case .press, .triceps: .chest
        case .side: .rear
        case .pull, .rear, .biceps: .row
        case .chest: .triceps
        case .engine: .mobility
        default: nil
        }
    }
    static func of(muscle: String) -> Slot? {
        switch muscle {
        case "quads": .squat; case "glutes": .hinge; case "hamstrings": .hams; case "pectorals": .chest; case "delts": .side; case "lats": .pull
        case "upper back": .row; case "calves": .calves; case "biceps": .biceps; case "triceps": .triceps; case "abs": .core; case "cardiovascular system": .engine
        default: nil
        }
    }
}

/// The exercises the generator may pick, best first: id, equipment needed, lowest level, and what it
/// loads hard. The same table as the web app's plan-builder.js; GoldenTests compares the results.
enum PlanPool {
    struct Row: Sendable {
        let id: String, kit: [String], level: Int, loads: [String], side: Bool, sec: Double?, speed: Double?
        init(_ id: String, _ kit: [String], _ level: Int, _ loads: [String], side: Bool = false, sec: Double? = nil, speed: Double? = nil) {
            self.id = id; self.kit = kit; self.level = level; self.loads = loads; self.side = side; self.sec = sec; self.speed = speed
        }
    }
    struct Shape: Sendable {
        let name: String, icon: String, slots: [Slot]
        init(_ name: String, _ icon: String, _ slots: [Slot]) { self.name = name; self.icon = icon; self.slots = slots }
    }
    static let rows: [Slot: [Row]] = [
        .squat: [
            Row("0043", ["barbell"], 1, ["knees", "lower back"]),
            Row("0739", ["machine"], 0, ["knees"]),
            Row("0743", ["machine"], 1, ["knees"]),
            Row("1760", ["dumbbell"], 0, ["knees"]),
            Row("0534", ["kettlebell"], 0, ["knees"]),
            Row("1004", ["band"], 0, ["knees"]),
            Row("1685", [], 0, ["knees"])],
        .hinge: [
            Row("0085", ["barbell"], 1, ["lower back"]),
            Row("0032", ["barbell"], 2, ["lower back"]),
            Row("1459", ["dumbbell"], 0, ["lower back"]),
            Row("0549", ["kettlebell"], 1, ["lower back"]),
            Row("1409", ["barbell"], 1, []),
            Row("1009", ["band"], 0, ["lower back"]),
            Row("3013", [], 0, []),
            Row("3561", [], 0, [])],
        .lunge: [
            Row("0381", ["dumbbell"], 0, ["knees"], side: true),
            Row("0410", ["dumbbell", "bench"], 1, ["knees"], side: true),
            Row("1001", ["band"], 0, ["knees"], side: true),
            Row("2368", [], 0, ["knees"], side: true),
            Row("1460", [], 1, ["knees"], side: true)],
        .chest: [
            Row("0025", ["barbell", "bench"], 1, ["shoulders"]),
            Row("0289", ["dumbbell", "bench"], 0, ["shoulders"]),
            Row("0577", ["machine"], 0, []),
            Row("0047", ["barbell", "bench"], 1, ["shoulders"]),
            Row("0314", ["dumbbell", "bench"], 0, ["shoulders"]),
            Row("2144", ["cable"], 0, []),
            Row("1254", ["band", "bench"], 0, []),
            Row("0662", [], 1, ["wrists"]),
            Row("0493", [], 0, ["wrists"]),
            Row("0659", [], 0, [])],
        .press: [
            Row("0426", ["dumbbell"], 0, ["shoulders"]),
            Row("0603", ["machine"], 0, ["shoulders"]),
            Row("0553", ["kettlebell"], 1, ["shoulders"]),
            Row("0219", ["cable"], 0, ["shoulders"]),
            Row("0997", ["band"], 0, ["shoulders"]),
            Row("3662", [], 1, ["shoulders", "wrists"])],
        .row: [
            Row("0027", ["barbell"], 1, ["lower back"]),
            Row("0861", ["cable"], 0, []),
            Row("1350", ["machine"], 0, []),
            Row("0292", ["dumbbell", "bench"], 0, [], side: true),
            Row("0293", ["dumbbell"], 0, ["lower back"]),
            Row("0541", ["kettlebell"], 0, ["lower back"], side: true),
            Row("3144", ["band"], 0, []),
            Row("0499", ["bar"], 0, []),
            Row("3165", [], 0, [])],
        .pull: [
            Row("2330", ["cable"], 0, []),
            Row("0652", ["bar"], 2, []),
            Row("1326", ["bar"], 1, []),
            Row("0017", ["machine"], 0, []),
            Row("0974", ["band"], 0, []),
            Row("1013", ["band"], 0, [])],
        .quads: [
            Row("0585", ["machine"], 0, ["knees"]),
            Row("3007", ["band"], 0, ["knees"])],
        .hams: [
            Row("0586", ["machine"], 0, []),
            Row("0599", ["machine"], 0, [])],
        .calves: [
            Row("0605", ["machine"], 0, []),
            Row("0417", ["dumbbell"], 0, []),
            Row("1373", [], 0, [])],
        .side: [
            Row("0334", ["dumbbell"], 0, ["shoulders"]),
            Row("0178", ["cable"], 0, ["shoulders"]),
            Row("0977", ["band"], 0, ["shoulders"])],
        .rear: [
            Row("0203", ["cable"], 0, []),
            Row("0380", ["dumbbell"], 0, []),
            Row("0993", ["band"], 0, [])],
        .biceps: [
            Row("0294", ["dumbbell"], 0, []),
            Row("0031", ["barbell"], 0, []),
            Row("0868", ["cable"], 0, []),
            Row("0313", ["dumbbell"], 0, []),
            Row("0968", ["band"], 0, [])],
        .triceps: [
            Row("0241", ["cable"], 0, []),
            Row("0430", ["dumbbell"], 0, ["shoulders"]),
            Row("0998", ["band"], 0, []),
            Row("0129", ["bench"], 0, ["shoulders", "wrists"]),
            Row("0815", [], 0, ["shoulders", "wrists"])],
        .core: [
            Row("0276", [], 0, []),
            Row("0979", ["band"], 0, []),
            Row("0274", [], 0, ["lower back"]),
            Row("0472", ["bar"], 1, ["shoulders"]),
            Row("3544", [], 0, ["shoulders"], sec: 30),
            Row("0464", [], 1, ["shoulders", "wrists"])],
        .engine: [
            Row("3666", ["cardio"], 0, [], speed: 5),
            Row("2141", ["cardio"], 0, [], speed: 6),
            Row("0630", [], 1, ["wrists"], sec: 30),
            Row("3361", [], 1, ["knees", "impact"], sec: 30),
            Row("1160", [], 1, ["knees", "wrists", "impact"], sec: 30),
            Row("1685", [], 0, ["knees"], sec: 40),
            Row("3561", [], 0, [], sec: 40)],
        .mobility: [
            Row("1604", [], 0, ["knees"], sec: 40),
            Row("1346", [], 0, ["knees"], sec: 30),
            Row("1511", [], 0, [], sec: 30),
            Row("1494", [], 0, [], sec: 40),
            Row("0794", [], 0, [], sec: 30),
            Row("1424", [], 0, [], sec: 30),
            Row("1363", [], 0, [], sec: 30)]
    ]
    static let shapes: [String: Shape] = [
        "fullA": Shape("Full Body A", "figureStrength", [.squat, .chest, .row, .hams, .core, .side, .biceps, .calves, .triceps, .rear]),
        "fullB": Shape("Full Body B", "figureStrength", [.hinge, .press, .pull, .lunge, .core, .triceps, .rear, .calves, .biceps, .side]),
        "fullC": Shape("Full Body C", "figureStrength", [.lunge, .chest, .row, .press, .core, .biceps, .triceps, .calves, .rear, .side]),
        "upperA": Shape("Upper A", "barbell", [.chest, .row, .press, .pull, .side, .triceps, .biceps, .core]),
        "lowerA": Shape("Lower A", "legs", [.squat, .hinge, .quads, .hams, .calves, .core, .lunge]),
        "upperB": Shape("Upper B", "barbell", [.press, .pull, .chest, .row, .rear, .biceps, .triceps, .core]),
        "lowerB": Shape("Lower B", "legs", [.hinge, .lunge, .hams, .quads, .calves, .core, .squat]),
        "push": Shape("Push", "barbell", [.chest, .press, .chest, .side, .triceps, .core, .chest, .triceps, .side]),
        "pullDay": Shape("Pull", "pullup", [.pull, .row, .rear, .biceps, .row, .core, .pull, .biceps, .rear]),
        "legs": Shape("Legs", "legs", [.squat, .hinge, .lunge, .hams, .calves, .core, .quads, .calves, .squat]),
        "pushB": Shape("Push B", "barbell", [.press, .chest, .side, .triceps, .chest, .core, .press, .triceps, .chest]),
        "pullB": Shape("Pull B", "pullup", [.row, .pull, .biceps, .rear, .pull, .core, .row, .biceps, .rear]),
        "legsB": Shape("Legs B", "legs", [.hinge, .squat, .quads, .hams, .calves, .core, .lunge, .calves, .hams]),
        "engine": Shape("Stamina", "figureRun", [.engine, .engine, .core, .engine, .mobility, .mobility]),
        "mobility": Shape("Mobility & Core", "stretch", [.mobility, .core, .mobility, .mobility, .core, .mobility])
    ]
    static let ids: Set<String> = Set(rows.values.flatMap { $0.map(\.id) })
}
