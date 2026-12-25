import Foundation

/// The 1,324 built-in exercises plus the person's own. Cheap to create: the built-in part is loaded
/// once and shared.
public struct ExerciseLibrary: Sendable {
    public let custom: [String: Exercise]
    private let customOrder: [Exercise]
    public init(custom list: [Exercise] = []) {
        custom = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { _, b in b }); customOrder = list
    }

    public static let builtIn: [Exercise] = load("exercises", as: [Exercise].self) ?? []
    private static let index = Dictionary(uniqueKeysWithValues: builtIn.map { ($0.id, $0) })
    private static let steps: [String: [String]] = load("steps", as: [String: [String]].self) ?? [:]

    static func load<T: Decodable>(_ name: String, as: T.Type) -> T? {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json"), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
    /// Reads the files before the first screen needs them.
    public static func warmUp() { _ = index }
    /// Search and instructions are only needed once someone opens the library.
    public static func warmUpSearch() { _ = SearchIndex.builtIn; _ = steps }

    public subscript(id: String) -> Exercise? { custom[id] ?? Self.index[id] }
    public var all: [Exercise] { customOrder + Self.builtIn }
    public func steps(for id: String) -> [String] { Self.steps[id] ?? [] }
    /// Always something to show, also for an id this library has never heard of.
    public func name(_ id: String, entry: Entry? = nil) -> String { self[id]?.name ?? (entry?.muscleSnapshot?.n ?? entry?.n).map(Format.title) ?? "Unknown exercise" }

    public static let bodyParts = Set(builtIn.map(\.bp)).sorted()
    public static let equipment: [String] = {
        let count = builtIn.reduce(into: [String: Int]()) { $0[$1.eq, default: 0] += 1 }
        return count.keys.sorted { count[$0]! != count[$1]! ? count[$0]! > count[$1]! : $0 < $1 }
    }()

    // MARK: How an exercise is logged

    public func mode(_ cfg: ExerciseConfig) -> LogMode { cfg.mode ?? (self[cfg.id]?.isCardio == true ? .cardio : .reps) }
    /// True when any weight entered is extra weight on top of your own body.
    public func isBodyweight(_ cfg: ExerciseConfig) -> Bool { cfg.bodyweight ?? self[cfg.id]?.isBodyweight ?? false }
    public func isAssisted(_ id: String) -> Bool { self[id]?.isAssisted ?? false }
    public func isAssisted(_ cfg: ExerciseConfig) -> Bool { cfg.assisted ?? isAssisted(cfg.id) }
    public func better(_ id: String, _ a: Double, _ b: Double) -> Double { isAssisted(id) ? min(a, b) : max(a, b) }
    /// Whether `w` is a better load than `previous`; a previous 0 means nothing was logged yet.
    public func beats(_ id: String, _ w: Double, _ previous: Double) -> Bool { w > 0 && (previous <= 0 || (isAssisted(id) ? w < previous : w > previous)) }

    public func defaultConfig(_ id: String, mode: LogMode? = nil) -> ExerciseConfig {
        var c = ExerciseConfig(id: id)
        switch mode ?? self.mode(c) {
        case .cardio: c.sets = 1; c.min = 20; c.speed = 8; if self[id]?.isCardio != true { c.mode = .cardio }
        case .time: c.sets = 3; c.sec = 45; c.weight = 0; c.mode = .time
        case .reps: c.sets = 3; c.reps = 10; c.weight = 0; c.mode = .reps
        }
        if c.mode != .cardio, c.min == nil, self[id]?.isBodyweight == true { c.bodyweight = true }
        return c
    }

    /// One line for a planned exercise: "3 × 10 · 60 kg".
    public func line(_ cfg: ExerciseConfig, unit: String, places: Int = 1) -> String {
        let n = cfg.sets ?? 1, w = cfg.weight ?? 0
        let load = w > 0 ? " · " + (isBodyweight(cfg) ? "+" : "") + Format.number(w, places: places) + " " + unit : ""
        switch mode(cfg) {
        case .cardio: return "\(n) × \(Format.number(cfg.min ?? 20)) min at \(Format.number(cfg.speed ?? 8)) km/h"
        case .time: return "\(n) × \(Format.clock(cfg.sec ?? 45))\(load)"
        case .reps:
            let per: Double = cfg.side == true ? 2 : 1
            let top = Format.number((cfg.reps ?? 10) / per)
            let low = cfg.repsMin.map { $0 < (cfg.reps ?? 0) && cfg.prog == "double" ? Format.number($0 / per) + "–" : "" } ?? ""
            return "\(n) × \(low)\(top)\(cfg.side == true ? " each side" : "")\(load)"
        }
    }

    // MARK: Bars and plates

    private static let barKg: [String: Double] = ["barbell": 20, "olympic barbell": 20, "ez barbell": 10, "smith machine": 9, "trap bar": 25]
    private static let barLb: [String: Double] = ["barbell": 45, "olympic barbell": 45, "ez barbell": 25, "smith machine": 20, "trap bar": 55]
    public func usesBar(_ id: String) -> Bool { self[id].map { Self.barKg[$0.eq] != nil } ?? false }
    public func defaultBar(_ id: String, unit: String) -> Double? { self[id].flatMap { (unit == "lb" ? Self.barLb : Self.barKg)[$0.eq] } }
    /// Weight for each end of the bar, or nil when there is nothing sensible to say.
    public static func perSide(total: Double, bar: Double) -> Double? {
        total > 0 && bar >= 0 && total > bar ? jsRound((total - bar) / 2 * 100) / 100 : nil
    }
    /// The plates for one side, largest first, and what cannot be made up with common plates.
    public static func plates(perSide: Double, unit: String) -> (plates: [Double], rest: Double) {
        var left = perSide, out: [Double] = []
        for p in unit == "lb" ? [45, 35, 25, 10, 5, 2.5] : [25, 20, 15, 10, 5, 2.5, 1.25] { while left >= p - 0.001 { out.append(p); left -= p } }
        return (out, jsRound(max(0, left) * 100) / 100)
    }
}

public extension AppState {
    var library: ExerciseLibrary { ExerciseLibrary(custom: customEx) }
    var activeEquipment: EquipmentProfile? { equipFilterOn ? equipProfiles.first { $0.id == activeEquipId } : nil }
    /// Whether the equipment the person said they have is enough. Body weight always is.
    func available(_ ex: Exercise) -> Bool {
        guard let p = activeEquipment, !ex.eq.isEmpty, ex.eq != "body weight" else { return true }
        return p.equipment.contains(ex.eq)
    }
    func bar(_ id: String) -> Double? {
        guard library.usesBar(id) else { return nil }
        return barWeights[id] ?? library.defaultBar(id, unit: unit)
    }
}
