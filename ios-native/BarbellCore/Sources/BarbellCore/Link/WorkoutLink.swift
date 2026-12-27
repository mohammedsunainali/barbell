import Foundation

// Another app starts a workout here and gets the finished one back. The format is written down in
// docs/WORKOUT_LINK.md; change both together.

/// The apps that can get a workout back. The list is fixed: a link cannot name an address of its own,
/// or any web page could have somebody's training sent to it.
public enum LinkedApp: String, Codable, Sendable, CaseIterable {
    case calbuddy
    public var name: String { switch self { case .calbuddy: "CalBuddy" } }
    var returnScheme: String { switch self { case .calbuddy: "calbuddy-workout" } }
}

/// `barbell-workout://start?from=calbuddy&request=<id>`. Anything else is no link at all.
public struct StartLink: Hashable, Sendable {
    public static let scheme = "barbell-workout"
    public var app: LinkedApp?, request: String?

    public init?(_ url: URL) {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false), c.scheme?.lowercased() == Self.scheme, c.host?.lowercased() == "start",
              c.path.isEmpty || c.path == "/", c.user == nil, c.password == nil, c.port == nil, c.fragment == nil else { return nil }
        var values: [String: String] = [:]
        for item in c.queryItems ?? [] where ["from", "request"].contains(item.name) {
            guard let v = item.value, values[item.name] == nil else { return nil }
            values[item.name] = v
        }
        if let from = values["from"] { guard let known = LinkedApp(rawValue: from) else { return nil }; app = known }
        // An ID with nobody to give it back to is a mistake in the link.
        if let id = values["request"] { guard app != nil, Self.isRequest(id) else { return nil }; request = id }
    }
    static func isRequest(_ s: String) -> Bool { s.wholeMatch(of: /[A-Za-z0-9._\-]{1,64}/) != nil }
}

/// Who asked for a workout. Kept with it while it runs and after, so it can still be sent if the first try fails.
public struct WorkoutOrigin: Codable, Hashable, Sendable {
    public var app: LinkedApp, request: String?
    /// The ID the other app knows the workout by. Correcting a filed workout gives it a new ID here, never there.
    public var workout: String
    public init(app: LinkedApp, request: String?, workout: String) { self.app = app; self.request = request; self.workout = workout }
}

/// All that is sent back, and nothing more: no name, notes, body weight, records or routine.
public struct ReturnedWorkout: Codable, Hashable, Sendable {
    public struct Set: Codable, Hashable, Sendable {
        public var exercise: String
        public var reps: Int?, kg: Double?, seconds: Int?
    }
    public var v = 1
    public var id: String, request: String?
    public var type: String
    public var start: Date, end: Date
    public var sets: [Set]

    /// The same workout always gives the same bytes.
    func url(to app: LinkedApp) -> URL? {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; enc.dateEncodingStrategy = .iso8601
        guard let data = try? enc.encode(self) else { return nil }
        let text = data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return URL(string: "\(app.returnScheme)://finished?workout=\(text)")
    }
}

public extension AppState {
    /// The workout a request already led to.
    func workout(for link: StartLink) -> Workout? {
        guard let request = link.request else { return nil }
        return workouts.last { $0.origin?.app == link.app && $0.origin?.request == request }
    }
    /// The way back for a finished workout, or nil when no other app asked for it.
    func returnURL(_ w: Workout) -> URL? { w.origin.flatMap { returned(w)?.url(to: $0.app) } }

    internal func returned(_ w: Workout) -> ReturnedWorkout? {
        guard let origin = w.origin, let start = w.start, let end = w.end, end > start else { return nil }
        let lib = library
        var sets: [ReturnedWorkout.Set] = [], isCardio = true
        for e in w.entries {
            for s in e.sets where s.hasWork && !s.isWarmup {
                let mode = s.mode(e.config)
                if mode != .cardio { isCardio = false }
                sets.append(s.returned(lib.name(e.exercise, entry: e), mode, unit: unit, assisted: lib.isAssisted(e.config)))
            }
        }
        return ReturnedWorkout(id: origin.workout, request: origin.request, type: !sets.isEmpty && isCardio ? "other" : "strength",
                               start: Date(timeIntervalSince1970: start / 1000), end: Date(timeIntervalSince1970: end / 1000), sets: sets)
    }
}

private extension WorkoutSet {
    func returned(_ exercise: String, _ mode: LogMode, unit: String, assisted: Bool) -> ReturnedWorkout.Set {
        func whole(_ v: Double?) -> Int? { v.flatMap { $0 > 0 && $0 < 1e6 ? Int(jsRound($0)) : nil }.flatMap { $0 > 0 ? $0 : nil } }
        // One-sided: only the arms that were done, their reps together and the heavier load.
        let limbs = sides.map { both in Side.allCases.map { both[$0] }.filter(\.done) }
        let load = limbs.map { $0.map(\.w).max() } ?? w, count = limbs.map { $0.reduce(0) { $0 + $1.r } } ?? r
        var out = ReturnedWorkout.Set(exercise: exercise)
        switch mode {
        case .reps: out.reps = whole(count)
        case .time: out.seconds = whole(sec)
        case .cardio: out.seconds = whole(min.map { $0 * 60 })
        }
        // On an assistance machine the number is help, not load.
        if mode != .cardio, !assisted, let load, load > 0 { out.kg = jsRound((unit == "lb" ? load * 0.45359237 : load) * 100) / 100 }
        return out
    }
}
