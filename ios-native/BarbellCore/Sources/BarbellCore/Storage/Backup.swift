import Foundation

public struct Snapshot: Sendable, Equatable {
    public var state: AppState, active: ActiveWorkout?
    public init(state: AppState = AppState(), active: ActiveWorkout? = nil) { self.state = state; self.active = active }
}
public struct BackupError: Error, LocalizedError, Equatable, Sendable {
    public let message: String
    public init(message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Backup files: the whole profile as one JSON document, in the web app's format.
public enum Backup {
    /// Bigger than any real profile; stops a wrong file from filling the memory.
    static let maxBytes = 64 * 1024 * 1024

    public static func data(_ s: Snapshot, pretty: Bool = true) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = pretty ? [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes] : [.sortedKeys, .withoutEscapingSlashes]
        guard case .object(var root) = try JSONDecoder().decode(JSONValue.self, from: enc.encode(s.state)) else { throw BackupError(message: "The backup could not be written.") }
        root["active"] = try s.active.map { try JSONDecoder().decode(JSONValue.self, from: enc.encode($0)) } ?? .null
        return try enc.encode(root)
    }
    public static func fileName(_ day: Day = .today) -> String { "barbell-backup-\(day.iso).json" }

    /// Reads a file that may replace everything on the phone, so anything that would lose training is
    /// refused with a reason instead of being half-read.
    public static func read(_ data: Data) throws -> Snapshot {
        func bad(_ why: String) -> BackupError { BackupError(message: "This is not a Barbell backup (\(why)).") }
        if data.count > maxBytes { throw bad("the file is too large") }
        guard let raw = try? JSONDecoder().decode(JSONValue.self, from: data) else { throw bad("not valid JSON") }
        guard let root = raw.object else { throw bad("no profile in it") }
        guard let workouts = root["workouts"]?.array else { throw bad("no workouts") }
        guard let routines = root["routines"]?.array else { throw bad("no routines") }
        for key in ["bodyweight", "customEx", "equipProfiles"] { if let v = root[key], v != .null, v.array == nil { throw bad("\(key) is not a list") } }
        for key in ["week", "dayPlan", "exWeights"] { if let v = root[key], v != .null, v.object == nil { throw bad("\(key) is not an object") } }
        let state = try JSONDecoder().decode(AppState.self, from: data)
        func objects(_ a: [JSONValue]?) -> Int { (a ?? []).filter { $0.object != nil }.count }
        if state.workouts.count != objects(workouts) { throw bad("a workout has no date") }
        if state.routines.count != objects(routines) { throw bad("a routine is damaged") }
        if state.bodyweight.count != objects(root["bodyweight"]?.array) { throw bad("a weigh-in has no date") }
        for (w, original) in zip(state.workouts, workouts.filter { $0.object != nil }) where w.entries.count != objects(original.object?["entries"]?.array) { throw bad("a workout is damaged") }
        let active: ActiveWorkout? = try? root["active"].flatMap { v in
            guard v.object?["entries"]?.array != nil else { return nil }
            return try JSONDecoder().decode(ActiveWorkout.self, from: JSONEncoder().encode(v))
        }
        return Snapshot(state: state, active: active)
    }
}
