import Foundation

// Answers in, a week of training out. Fixed rules on the phone: the same answers always give the
// same plan and every choice can be said in a sentence. It is not AI and is never described as AI.
// It never guesses a weight: every load starts empty.

public enum PlanChoices {
    public static let goals = ["Strength & Conditioning", "Bodybuilding", "Fat Loss", "Muscle Gain", "Stamina & Mobility", "General Fitness"]
    public static let maxGoals = 3
    public static let levels = ["Beginner", "Intermediate", "Advanced"]
    public static let places = ["Gym", "Home", "Outdoors", "A mix of places"]
    public static let minutes = [15, 20, 30, 45, 60, 90]
    public static let limits = ["knees", "lower back", "shoulders", "wrists", "impact"]
    public static let kit = ["dumbbell", "barbell", "bench", "bar", "cable", "machine", "kettlebell", "band", "cardio"]
    static let unlocks: [String: [String]] = [
        "dumbbell": ["dumbbell"], "barbell": ["barbell", "olympic barbell"], "bench": [], "bar": [], "cable": ["cable"],
        "machine": ["leverage machine", "sled machine", "smith machine", "assisted"], "kettlebell": ["kettlebell"], "band": ["band", "resistance band"],
        "cardio": ["stationary bike", "elliptical machine", "stepmill machine", "skierg machine"],
    ]
    public static func kit(for place: String?) -> [String] { place == "Gym" ? ["dumbbell", "barbell", "bench", "bar", "cable", "machine", "kettlebell", "cardio"] : [] }
    /// The library's equipment tags that a person's kit opens up.
    public static func libraryEquipment(_ kit: [String]) -> [String] {
        kit.flatMap { unlocks[$0] ?? [] }.reduce(into: ["body weight"]) { if !$0.contains($1) { $0.append($1) } }
    }
    public static let defaultDays: [Int: [Int]] = [1: [1], 2: [1, 4], 3: [1, 3, 5], 4: [1, 2, 4, 5], 5: [1, 2, 3, 5, 6], 6: [1, 2, 3, 4, 5, 6]]
}

public struct PlannedSession: Codable, Hashable, Sendable, Identifiable {
    public var key: String, name: String, emoji: String, minutes: Int, ex: [ExerciseConfig]
    public var id: String { key }
    public init(key: String, name: String, emoji: String, minutes: Int, ex: [ExerciseConfig]) { self.key = key; self.name = name; self.emoji = emoji; self.minutes = minutes; self.ex = ex }
}
public struct PlannedDay: Codable, Hashable, Sendable {
    public var day: Int, key: String
    public init(day: Int, key: String) { self.day = day; self.key = key }
}
public struct TrainingPlan: Codable, Hashable, Sendable, Identifiable {
    public var id: String, variant: Int, minutes: Int
    public var sessions: [PlannedSession], schedule: [PlannedDay], reasons: [String]
}
public struct PlanError: Error, LocalizedError, Equatable, Sendable {
    public let message: String
    public init(_ m: String) { message = m }
    public var errorDescription: String? { message }
}

public enum PlanTime {
    public static func seconds(_ e: ExerciseConfig, rest: Double = 90) -> Double {
        if e.mode == .cardio || e.min != nil { return ((e.min ?? 0) == 0 ? 20 : e.min!) * 60 * Double(max(1, e.sets ?? 1)) + 60 }
        let sets = Double((e.sets ?? 0) == 0 ? 3 : e.sets!)
        let work = e.mode == .time ? ((e.sec ?? 0) == 0 ? 45 : e.sec!) : ((e.reps ?? 0) == 0 ? 10 : e.reps!) * 3.5
        return jsRound(sets * work + (sets - 1) * ((e.restSec ?? 0) == 0 ? rest : e.restSec!) + 60)
    }
    /// Whole minutes, warm-up included. The number shown everywhere a routine is listed.
    public static func minutes(_ ex: [ExerciseConfig], rest: Double = 90) -> Int {
        ex.isEmpty ? 0 : Int(jsRound((180 + ex.reduce(0) { $0 + seconds($1, rest: rest) }) / 60))
    }
}

public struct PlanBuilder {
    struct Input {
        var goals: [String], level: Int, kit: [String], days: Int, weekdays: [Int], minutes: Int, limits: [String], avoid: [String], prefer: [String], variant: Int
    }
    let library: ExerciseLibrary
    public init(library: ExerciseLibrary = ExerciseLibrary()) { self.library = library }

    /// Everything the generator reads, with a safe value for whatever was skipped.
    func input(_ p: Profile) -> Input {
        func unique<T: Hashable>(_ l: [T]) -> [T] { var s = Set<T>(); return l.filter { s.insert($0).inserted } }
        let days = min(6, max(1, (p.daysPerWeek ?? 0) == 0 ? 3 : p.daysPerWeek!))
        let place = p.environment.flatMap { PlanChoices.places.contains($0) ? $0 : nil } ?? "Home"
        let picked = unique(p.weekdays.filter { (0...6).contains($0) })
        return Input(goals: Array(p.goals.filter(PlanChoices.goals.contains).prefix(PlanChoices.maxGoals)),
                     level: max(0, p.experience.flatMap { PlanChoices.levels.firstIndex(of: $0) } ?? 0),
                     kit: unique((p.equipment ?? PlanChoices.kit(for: place)).filter(PlanChoices.kit.contains)),
                     days: days, weekdays: picked.count == days ? picked : PlanChoices.defaultDays[days]!,
                     minutes: p.duration.flatMap { PlanChoices.minutes.contains($0) ? $0 : nil } ?? 45,
                     limits: p.limits.filter(PlanChoices.limits.contains),
                     avoid: p.avoidEx.filter { library[$0] != nil }, prefer: p.preferEx.filter { library[$0] != nil }, variant: max(0, p.planVariant ?? 0))
    }

    private func week(_ q: Input) -> [String] {
        let d = q.days
        if q.goals.first == "Stamina & Mobility" { return Array(["fullA", "engine", "fullB", "mobility", "fullC", "engine"].prefix(d)) }
        if d <= 3 { return Array(["fullA", "fullB", "fullC"].prefix(d)) }
        // Without weights there is one honest pulling exercise, so those weeks stay full-body.
        if !["dumbbell", "barbell", "cable", "machine", "kettlebell", "band"].contains(where: q.kit.contains) { return Array(["fullA", "fullB", "engine", "fullC", "mobility", "engine"].prefix(d)) }
        if d == 4 { return ["upperA", "lowerA", "upperB", "lowerB"] }
        if q.level == 0 { return Array(["upperA", "lowerA", "mobility", "upperB", "lowerB", "engine"].prefix(d)) }
        return d == 5 ? ["push", "pullDay", "legs", "upperB", "lowerB"] : ["push", "pullDay", "legs", "pushB", "pullB", "legsB"]
    }

    private func candidates(_ slot: Slot, _ q: Input, _ used: [String: Int]) -> [PlanPool.Row] {
        func fits(_ r: PlanPool.Row, _ cap: Int) -> Bool {
            r.kit.allSatisfy(q.kit.contains) && r.level <= cap && !r.loads.contains(where: q.limits.contains) && !q.avoid.contains(r.id)
        }
        let own = PlanChoices.libraryEquipment(q.kit)
        let liked = q.prefer.compactMap { id -> PlanPool.Row? in
            guard !q.avoid.contains(id), let ex = library[id], own.contains(ex.eq) else { return nil }
            for s in Slot.allCases { if let r = PlanPool.rows[s]?.first(where: { $0.id == id }) { return s == slot && fits(r, 2) ? r : nil } }
            return Slot.of(muscle: ex.tg) == slot ? PlanPool.Row(id, [], 0, []) : nil
        }
        let pool = PlanPool.rows[slot] ?? []
        var open = pool.filter { fits($0, q.level) }
        if open.isEmpty, q.level > 0 { open = pool.filter { fits($0, 2) } }
        let turn = open.isEmpty ? 0 : q.variant % open.count
        var seen = Set<String>()
        let rows = (liked + open[turn...] + open[..<turn]).filter { seen.insert($0.id).inserted }
        // Least used this week first; the order above settles ties.
        return rows.enumerated().sorted { (used[$0.element.id] ?? 0, $0.offset) < (used[$1.element.id] ?? 0, $1.offset) }.map(\.element)
    }

    /// main reps low–high, accessory reps low–high, main rest, accessory rest
    private static let scheme: [String: [Double]] = [
        "Strength & Conditioning": [5, 6, 8, 10, 150, 75], "Bodybuilding": [6, 8, 10, 12, 120, 75], "Muscle Gain": [6, 8, 10, 12, 120, 75],
        "Fat Loss": [8, 10, 12, 15, 75, 45], "Stamina & Mobility": [12, 15, 12, 15, 60, 45], "General Fitness": [8, 10, 10, 12, 90, 60],
    ]
    private func config(_ row: PlanPool.Row, main: Bool, _ q: Input) -> ExerciseConfig {
        let s = Self.scheme[q.goals.first ?? "General Fitness"]!
        var c = ExerciseConfig(id: row.id)
        if let speed = row.speed { c.sets = 1; c.min = max(5, jsRound(Double(q.minutes) / 4)); c.speed = speed; c.mode = .cardio; return c }
        if let sec = row.sec { c.sets = 2; c.sec = sec + Double(q.level * 5); c.weight = 0; c.mode = .time; c.restSec = 30; c.bodyweight = true; return c }
        let body = library[row.id]?.eq == "body weight"
        var low = main ? s[0] : s[2], top = main ? s[1] : s[3]
        if q.level == 0 { low = max(8, low); top = max(10, top) }
        if body { (low, top) = [(8, 12), (10, 15), (12, 20)][q.level] }
        let short = q.minutes <= 20, per: Double = row.side ? 2 : 1
        c.sets = main && q.level > 0 && !short ? 3 : 2
        c.reps = top * per; c.repsMin = low * per; c.weight = 0; c.mode = .reps; c.prog = "double"
        c.restSec = min(main ? s[4] : s[5], short ? 60 : .infinity)
        if body { c.bodyweight = true }
        if row.side { c.side = true }
        return c
    }

    private func session(_ key: String, _ q: Input, _ used: inout [String: Int]) -> PlannedSession {
        let shape = PlanPool.shapes[key]!
        var ex: [ExerciseConfig] = [], taken = Set<String>()
        func pick(_ slot: Slot) -> (PlanPool.Row, Bool)? {
            var s: Slot? = slot
            for _ in 0..<4 {
                guard let now = s else { return nil }
                if let row = candidates(now, q, used).first(where: { !taken.contains($0.id) }) { return (row, now.isMain) }
                s = now.fallback
            }
            return nil
        }
        // A finisher when conditioning is among the goals and the day is a strength day.
        let finisher = key != "engine" && key != "mobility" && q.goals.contains { ["Fat Loss", "Stamina & Mobility", "Strength & Conditioning"].contains($0) }
        let order = finisher ? shape.slots.prefix(3) + [.engine] + shape.slots.dropFirst(3) : shape.slots[...]
        for (i, slot) in order.enumerated() {
            guard let (row, main) = pick(slot) else { continue }
            let cfg = config(row, main: main && i < 4, q)
            if PlanTime.minutes(ex + [cfg]) > q.minutes { continue }
            ex.append(cfg); taken.insert(cfg.id)
        }
        // Room left: another set for the first lifts before anything else.
        for _ in 0..<2 {
            for i in ex.indices {
                let cap = ex[i].mode == .reps ? (i < 3 ? 3 + (q.level == 2 ? 1 : 0) : 3) : ex[i].mode == .time ? 3 : 1
                guard ex[i].sets! < cap else { continue }
                ex[i].sets! += 1
                if PlanTime.minutes(ex) > q.minutes { ex[i].sets! -= 1 }
            }
        }
        if finisher {
            let engine = Set(PlanPool.rows[.engine]!.map(\.id))
            let isLast: (ExerciseConfig) -> Bool = { $0.mode != .reps && engine.contains($0.id) }
            ex = ex.filter { !isLast($0) } + ex.filter(isLast)
        }
        taken.forEach { used[$0, default: 0] += 1 }
        return PlannedSession(key: key, name: shape.name, emoji: shape.icon, minutes: PlanTime.minutes(ex), ex: ex)
    }

    /// One session on its own, for a request like "30 minutes of chest with dumbbells". Nil when what is
    /// allowed leaves fewer than two exercises.
    func session(_ slots: [Slot], name: String, icon: String, profile: Profile, minutes: Int) -> PlannedSession? {
        var q = input(profile); q.minutes = min(120, max(10, minutes))
        var ex: [ExerciseConfig] = [], taken = Set<String>()
        for round in 0..<3 {
            for slot in slots {
                guard let row = candidates(slot, q, [:]).first(where: { !taken.contains($0.id) }) else { continue }
                let c = config(row, main: slot.isMain && round == 0, q)
                if PlanTime.minutes(ex + [c]) > q.minutes || ex.count >= 10 { continue }
                ex.append(c); taken.insert(c.id)
            }
        }
        for i in ex.indices where ex[i].mode == .reps && (ex[i].sets ?? 0) < 4 { ex[i].sets! += 1; if PlanTime.minutes(ex) > q.minutes { ex[i].sets! -= 1 } }
        guard ex.count >= 2 else { return nil }
        return PlannedSession(key: "once", name: name, emoji: icon, minutes: PlanTime.minutes(ex), ex: ex)
    }

    public func build(_ profile: Profile, weekStart: Int = 1) -> Result<TrainingPlan, PlanError> {
        let q = input(profile), shape = week(q)
        var used: [String: Int] = [:], seen: [String: Int] = [:]
        let sessions = shape.map { k -> PlannedSession in
            var s = session(k, q, &used)
            seen[k, default: 0] += 1
            if let n = seen[k], n > 1 { s.key = "\(k)\(n)"; s.name += " \(n)" }
            return s
        }
        if sessions.contains(where: { $0.ex.count < 2 }) {
            return .failure(PlanError("There are not enough exercises left with these choices. Allow more equipment, a longer session or fewer exclusions."))
        }
        let days = q.weekdays.sorted { Day.offset($0, weekStart) < Day.offset($1, weekStart) }
        let schedule = zip(days, sessions).map { PlannedDay(day: $0, key: $1.key) }
        let goal = q.goals.first ?? "General Fitness"
        let first = sessions[0].ex.first { $0.mode == .reps }, per: Double = first?.side == true ? 2 : 1
        let range = first.map { "\(Int($0.repsMin! / per))–\(Int($0.reps! / per))" } ?? ""

        var why = [shape.contains("engine") && shape.contains("fullA") ? "Strength days alternate with stamina and mobility days."
            : shape.contains("push") ? "Push, pull and leg days, so each muscle has time to recover before its next session."
            : shape.contains("upperA") ? "Upper and lower body alternate, so one half recovers while the other works."
            : "Full-body sessions, so each muscle is trained more than once a week."]
        if first != nil { why.append(q.level == 0 ? "Most sets start at \(range) reps, so you can learn each movement at an effort you control." : "The first exercises use \(range) reps, to match \(goal.lowercased()).") }
        why.append("Each session is planned to fit in \(q.minutes) minutes, rest included.")
        why.append("\(7 - q.days) rest \(7 - q.days == 1 ? "day" : "days") a week for recovery.")
        if !q.limits.isEmpty { why.append("Exercises that load the \(q.limits.map { $0 == "impact" ? "joints with jumping" : $0 }.joined(separator: ", ")) hardest are left out. This is not medical advice.") }
        why.append("Weights start empty. Pick a load you can lift with good form, and Barbell suggests the next one from what you log.")

        let enc = JSONEncoder(); enc.outputFormatting = .sortedKeys
        var hash: UInt32 = 0x811c9dc5
        for b in ((try? enc.encode(sessions)) ?? Data()) + ((try? enc.encode(schedule)) ?? Data()) + Data(String(q.variant).utf8) { hash = (hash ^ UInt32(b)) &* 0x01000193 }
        return .success(TrainingPlan(id: "p" + String(hash, radix: 36), variant: q.variant, minutes: sessions.map(\.minutes).max() ?? 0, sessions: sessions, schedule: schedule, reasons: why))
    }

    /// Everything that must be true before a plan is saved; the first problem, or nil.
    public func problem(_ plan: TrainingPlan) -> PlanError? {
        if plan.sessions.isEmpty { return PlanError("The plan is empty.") }
        let keys = Set(plan.sessions.map(\.key))
        if keys.count != plan.sessions.count { return PlanError("Two sessions share a key.") }
        for s in plan.sessions {
            if s.name.isEmpty || s.ex.isEmpty { return PlanError("A session has no exercises.") }
            if Set(s.ex.map(\.id)).count != s.ex.count { return PlanError("A session repeats an exercise.") }
            for e in s.ex {
                if library[e.id] == nil { return PlanError("Unknown exercise \(e.id).") }
                if (e.sets ?? 0) < 1 || max(e.reps ?? 0, e.sec ?? 0, e.min ?? 0) <= 0 { return PlanError("Exercise \(e.id) has no sets or reps.") }
            }
        }
        if plan.schedule.contains(where: { !keys.contains($0.key) || !(0...6).contains($0.day) }) { return PlanError("A day points at a missing session.") }
        return Set(plan.schedule.map(\.day)).count == plan.schedule.count ? nil : PlanError("Two sessions share a day.")
    }
}

public extension TrainingPlan { func routineID(_ key: String) -> String { "g-\(id)-\(key)" } }

public extension AppState {
    /// Weekdays that already hold other routines and would be affected by this plan.
    func conflicts(_ plan: TrainingPlan) -> [Int] {
        let mine = Set(plan.sessions.map { plan.routineID($0.key) })
        return plan.schedule.map(\.day).filter { day in (week[day] ?? []).contains { !mine.contains($0) && routine($0) != nil } }
    }
    /// Adds a plan's routines and days. Existing routines are never edited or removed; days in use are
    /// kept unless the person chose to replace the week. Running it twice changes nothing.
    mutating func apply(_ plan: TrainingPlan, replaceWeek: Bool = false) throws {
        if let p = PlanBuilder(library: library).problem(plan) { throw p }
        for s in plan.sessions where routine(plan.routineID(s.key)) == nil {
            routines.append(Routine(id: plan.routineID(s.key), name: s.name, emoji: s.emoji, ex: s.ex, gen: plan.id))
        }
        let busy = replaceWeek ? [] : Set(conflicts(plan))
        if replaceWeek { week = [:] }
        for d in plan.schedule where !busy.contains(d.day) { week[d.day] = [plan.routineID(d.key)] }
    }
}
