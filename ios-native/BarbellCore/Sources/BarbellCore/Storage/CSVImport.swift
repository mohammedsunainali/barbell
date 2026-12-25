import Foundation

/// Training history from another app: Strong, Hevy, FitNotes, or any table with a date, an exercise
/// and something measured. Reading never changes anything; the caller shows the summary first.
public struct ImportedHistory: Sendable {
    public var source: String?
    public var workouts: [Workout] = [], customEx: [Exercise] = [], bodyweight: [BodyWeight] = []
    public var sets = 0, skipped = 0, warmups = 0, matched = 0, converted = false
    public var from: String? { (workouts.map(\.d) + bodyweight.map(\.d)).min() }
    public var to: String? { (workouts.map(\.d) + bodyweight.map(\.d)).max() }
}

public enum CSVImport {
    public static func read(_ text: String, unit: String, calendar: Calendar = .current) throws -> ImportedHistory {
        let rows = table(text)
        guard rows.count > 1 else { throw BackupError(message: "The file is empty.") }
        let col = columns(rows[0])
        if (col[.date] ?? col[.startTime]) != nil, col[.exercise] != nil { return try workouts(rows, col, unit, calendar) }
        return try weights(rows, col, unit)
    }

    // MARK: Table

    /// Quoted fields, commas and line breaks inside them, doubled quotes, a byte-order mark, any line ending.
    static func table(_ text: String) -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = String.UnicodeScalarView(), quoted = false
        let s = Array(text.unicodeScalars.drop { $0 == "\u{FEFF}" })
        func endRow() { row.append(String(field)); field = .init(); if row.contains(where: { !$0.isEmpty }) { rows.append(row) }; row = [] }
        var i = 0
        while i < s.count {
            let c = s[i]
            if quoted { if c == "\"" { if i + 1 < s.count, s[i + 1] == "\"" { field.append("\""); i += 1 } else { quoted = false } } else { field.append(c) } }
            else if c == "\"" { quoted = true }
            else if c == "," { row.append(String(field)); field = .init() }
            else if c == "\n" || c == "\r" { if c == "\r", i + 1 < s.count, s[i + 1] == "\n" { i += 1 }; endRow() }
            else { field.append(c) }
            i += 1
        }
        endRow()
        return rows
    }

    enum Column: CaseIterable { case exercise, date, startTime, endTime, workoutName, category, weightKg, weightLb, weight, weightUnit, reps, rpe, rir, distanceKm, distance, distanceUnit, seconds, time, setType, note
        var names: [String] {
            switch self {
            case .exercise: ["exercise", "exercise name", "exercise title"]; case .date: ["date", "workout date"]; case .startTime: ["start time", "start date"]; case .endTime: ["end time"]
            case .workoutName: ["workout name", "title", "workout"]; case .category: ["category", "body part", "muscle group"]
            case .weightKg: ["weight kg"]; case .weightLb: ["weight lbs", "weight lb"]; case .weight: ["weight"]; case .weightUnit: ["weight unit", "unit"]
            case .reps: ["reps", "repetitions"]; case .rpe: ["rpe", "rpe rating"]; case .rir: ["rir", "reps in reserve"]
            case .distanceKm: ["distance km"]; case .distance: ["distance"]; case .distanceUnit: ["distance unit"]
            case .seconds: ["seconds", "duration seconds", "set duration sec"]; case .time: ["time", "duration"]; case .setType: ["set type"]
            case .note: ["comment", "comments", "notes", "note", "workout notes"]
            }
        }
    }
    static func words(_ s: String) -> [String] { s.lowercased().unicodeScalars.split { !(("a"..."z").contains($0) || ("0"..."9").contains($0)) }.map { String($0) } }
    static func norm(_ s: String) -> String { words(s).joined(separator: " ") }
    static func columns(_ header: [String]) -> [Column: Int] {
        var map: [Column: Int] = [:]
        for (i, h) in header.enumerated() { let n = norm(h); if let c = Column.allCases.first(where: { map[$0] == nil && $0.names.contains(n) }) { map[c] = i } }
        return map
    }
    static func source(_ header: [String]) -> String? {
        let h = Set(header.map(norm))
        if h.contains("exercise title"), h.contains("set index") { return "Hevy" }
        if h.contains("exercise name"), h.contains("set order") { return "Strong" }
        if h.contains("exercise"), h.contains("kind") { return "FitNotes (iOS)" }
        if h.contains("exercise"), h.contains("weight unit") || h.contains("category") { return "FitNotes" }
        return nil
    }

    // MARK: Values

    static func num(_ s: String) -> Double {
        let t = s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        return t.prefixMatch(of: /[+-]?(\d+\.?\d*|\.\d+)/).flatMap { Double($0.0) } ?? 0
    }
    /// Blank means not rated. RIR 0 is a set to failure; RPE has no 0.
    static func effort(_ s: String, zeroCounts: Bool) -> Double? {
        let t = s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let m = t.prefixMatch(of: /[+-]?(\d+\.?\d*|\.\d+)/), let n = Double(m.0), n >= 0, n > 0 || zeroCounts else { return nil }
        return min(10, jsRound(n * 100) / 100)
    }
    private static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
    /// The day and, when written, the seconds after midnight.
    static func when(_ s: String) -> (d: String, t: Double?)? {
        let v = s.trimmingCharacters(in: .whitespacesAndNewlines)
        func out(_ y: Substring, _ m: Int, _ d: Substring, _ h: Substring?, _ mi: Substring?) -> (String, Double?) {
            (String(format: "%@-%02d-%02d", String(y), m, Int(d) ?? 0), h.map { Double($0)! * 3600 + (Double(mi ?? "0") ?? 0) * 60 })
        }
        func month(_ s: Substring) -> Int? { months.firstIndex(of: s.lowercased()).map { $0 + 1 } }
        if let m = v.prefixMatch(of: /(\d{4})[-\/.](\d{1,2})[-\/.](\d{1,2})(?:[T ](\d{1,2}):(\d{2}))?/) { return out(m.1, Int(m.2)!, m.3, m.4, m.5) }
        if let m = v.prefixMatch(of: /(\d{1,2})\s+([A-Za-z]{3})[a-z]*\.?\s+(\d{4})(?:,?\s+(\d{1,2}):(\d{2}))?/), let mo = month(m.2) { return out(m.3, mo, m.1, m.4, m.5) }
        if let m = v.prefixMatch(of: /([A-Za-z]{3})[a-z]*\.?\s+(\d{1,2}),?\s+(\d{4})(?:,?\s+(\d{1,2}):(\d{2}))?/), let mo = month(m.1) { return out(m.3, mo, m.2, m.4, m.5) }
        // Day first when it could be either.
        if let m = v.prefixMatch(of: /(\d{1,2})[\/.](\d{1,2})[\/.](\d{4})(?:[, ]+(\d{1,2}):(\d{2}))?/) {
            let dayFirst = !(Int(m.1)! <= 12 && Int(m.2)! > 12)
            return out(m.3, Int(dayFirst ? m.2 : m.1)!, dayFirst ? m.1 : m.2, m.4, m.5)
        }
        return nil
    }
    static func minutes(_ s: String) -> Double {
        let v = s.trimmingCharacters(in: .whitespaces)
        if v.isEmpty { return 0 }
        if v.contains(":") {
            let p = v.split(separator: ":", omittingEmptySubsequences: false).map { Double(Int(num(String($0)))) }
            return jsRound((p.count == 3 ? p[0] * 3600 + p[1] * 60 + p[2] : p[0] * 60 + p[1]) / 60 * 10) / 10
        }
        let h = v.firstMatch(of: /(\d+)\s*[hH]/), m = v.firstMatch(of: /(\d+)\s*[mM]/)
        if h != nil || m != nil { return (h.flatMap { Double($0.1) } ?? 0) * 60 + (m.flatMap { Double($0.1) } ?? 0) }
        return jsRound(num(v) * 10) / 10
    }
    private static let km: [String: Double] = ["m": 0.001, "km": 1, "cm": 0.00001, "in": 0.0000254, "ft": 0.0003048, "yd": 0.0009144, "mi": 1.609344]

    // MARK: Workouts

    private static func workouts(_ rows: [[String]], _ col: [Column: Int], _ unit: String, _ cal: Calendar) throws -> ImportedHistory {
        struct Row { var set: WorkoutSet; var unit: String }
        struct DayLog { var order: [String] = [], sets: [String: [Row]] = [:], name = "", start: Double?, end: Double? }
        var out = ImportedHistory(source: source(rows[0])), days: [String: DayLog] = [:], resolved: [String: String?] = [:], made: [String: Exercise] = [:], sawLb = false, sawKg = false
        for r in rows.dropFirst() {
            func cell(_ c: Column) -> String { col[c].flatMap { $0 < r.count ? r[$0].trimmingCharacters(in: .whitespacesAndNewlines) : nil } ?? "" }
            let name = cell(.exercise)
            guard !name.isEmpty, let w = when(cell(col[.date] != nil ? .date : .startTime)), Day(w.d) != nil else { out.skipped += 1; continue }
            var load = 0.0, rowUnit = ""
            if !cell(.weightKg).isEmpty { load = num(cell(.weightKg)); rowUnit = "kg" } else if !cell(.weightLb).isEmpty { load = num(cell(.weightLb)); rowUnit = "lb" }
            else { load = num(cell(.weight)); let u = cell(.weightUnit).lowercased(); rowUnit = u.hasPrefix("lb") ? "lb" : u.hasPrefix("kg") ? "kg" : "" }
            if rowUnit == "lb" { sawLb = true }; if rowUnit == "kg" { sawKg = true }
            let reps = jsRound(num(cell(.reps))), secs = num(cell(.seconds)), mins = secs > 0 ? jsRound(secs / 60 * 10) / 10 : minutes(cell(.time))
            let far = !cell(.distanceKm).isEmpty ? num(cell(.distanceKm)) : num(cell(.distance)) * (km[cell(.distanceUnit).lowercased().isEmpty ? "km" : cell(.distanceUnit).lowercased()] ?? 1)
            if load == 0, reps == 0, mins == 0, far == 0 { out.skipped += 1; continue }
            let warm = cell(.setType).lowercased().contains("warm"); if warm { out.warmups += 1 }

            let key = ImportNames.words(name).sorted().joined(separator: " ")
            let hit: String?
            if let known = resolved[key] { hit = known } else { hit = (out.source == "Hevy" ? ImportNames.hevy(name) : nil) ?? ImportNames.match(name); resolved[key] = .some(hit) }
            let id: String
            if let hit { id = hit }
            else if let c = made[key] { id = c.id }
            else {
                let bp = ImportNames.category[cell(.category).lowercased()] ?? (far > 0 || (mins > 0 && reps == 0) ? "cardio" : ImportNames.bodyPart(name) ?? "upper legs")
                var c = Exercise(id: "im" + newID(), n: name.lowercased(), bp: bp, eq: "custom"); c.custom = true; c.desc = ""
                made[key] = c; out.customEx.append(c); id = c.id
            }
            var s: WorkoutSet
            if far > 0 || mins > 0, reps == 0 { s = WorkoutSet(min: mins, speed: mins > 0 ? jsRound(far / (mins / 60) * 10) / 10 : 0, done: true) }
            else {
                s = WorkoutSet(w: load, r: reps, done: true)
                if let v = effort(cell(.rir), zeroCounts: true) { s.rir = v } else if let v = effort(cell(.rpe), zeroCounts: false) { s.rpe = v }
            }
            if warm { s.phase = "warmup" }
            var day = days[w.d] ?? DayLog(name: cell(.workoutName), start: w.t)
            if day.name.isEmpty { day.name = cell(.workoutName) }
            if let e = when(cell(.endTime))?.t { day.end = e }
            if day.sets[id] == nil { day.order.append(id) }
            day.sets[id, default: []].append(Row(set: s, unit: rowUnit)); days[w.d] = day; out.sets += 1
        }
        guard !days.isEmpty else { throw BackupError(message: "No workouts were found in this file.") }
        let fileUnit = sawLb && !sawKg ? "lb" : sawKg && !sawLb ? "kg" : ""
        out.converted = (!fileUnit.isEmpty && fileUnit != unit) || (sawLb && sawKg)
        out.matched = Set(resolved.values.compactMap { $0 }).count
        func convert(_ v: Double, _ u: String) -> Double {
            let u = u.isEmpty ? fileUnit : u
            return u.isEmpty || u == unit ? v : jsRound((u == "lb" ? v * 0.45359237 : v / 0.45359237) * 10) / 10
        }
        out.workouts = days.keys.sorted().map { d in
            let log = days[d]!, p = Day(d)!.parts
            let base = cal.date(from: DateComponents(year: p.year, month: p.month, day: p.day))!.timeIntervalSince1970
            let start = (base + (log.start ?? 18 * 3600)) * 1000, end = log.end.map { (base + $0) * 1000 } ?? start
            var w = Workout(id: "iw" + newID(), d: d, start: start, end: max(end, start), name: log.name.isEmpty ? "Imported" : log.name)
            w.entries = log.order.map { id in
                var e = Entry(exercise: id, sets: log.sets[id]!.map { r in var s = r.set; if let v = s.w { s.w = convert(v, r.unit) }; return s })
                let top = e.sets.filter { !$0.isWarmup }.compactMap(\.w).max() ?? 0
                e.topW = top > 0 ? top : nil
                return e
            }
            w.prs = []; w.vol = w.volume
            return w
        }
        return out
    }

    private static func weights(_ rows: [[String]], _ col: [Column: Int], _ unit: String) throws -> ImportedHistory {
        guard let wc = col[.weightKg] ?? col[.weightLb] ?? col[.weight], let dc = col[.date] ?? col[.startTime] else { throw BackupError(message: "This file has no date and exercise columns BARBELL can read.") }
        let fileUnit = col[.weightKg] != nil ? "kg" : col[.weightLb] != nil ? "lb" : unit
        var by: [String: BodyWeight] = [:], out = ImportedHistory(source: nil)
        for r in rows.dropFirst() {
            guard dc < r.count, wc < r.count, let w = when(r[dc]), let day = Day(w.d), num(r[wc]) > 0 else { out.skipped += 1; continue }
            let v = num(r[wc])
            by[w.d] = BodyWeight(d: w.d, w: fileUnit == unit ? jsRound(v * 10) / 10 : jsRound((fileUnit == "lb" ? v * 0.45359237 : v / 0.45359237) * 10) / 10, t: day.utcMilliseconds + (w.t ?? 0) * 1000)
        }
        guard !by.isEmpty else { throw BackupError(message: "No weights were found in this file.") }
        out.converted = fileUnit != unit; out.bodyweight = by.values.sorted { $0.d < $1.d }
        return out
    }
}

/// What other apps call an exercise. A name that could mean several is left unmatched on purpose:
/// years of training under the wrong lift is worse than an exercise of its own.
enum ImportNames {
    private struct File: Decodable { let aliases: [String: String], hevy: [String: String] }
    private static let file: File = ExerciseLibrary.load("import-names", as: File.self) ?? File(aliases: [:], hevy: [:])
    private static let aliases = Dictionary(file.aliases.map { (words($0.key).sorted().joined(separator: " "), $0.value) }) { a, _ in a }
    private struct Candidate { let id: String, words: Set<String>, count: Int }
    private static let index: (exact: [String: String], all: [Candidate]) = {
        var exact: [String: String] = [:], all: [Candidate] = []
        for e in ExerciseLibrary.builtIn { let w = words(e.n), k = w.sorted().joined(separator: " "); if exact[k] == nil { exact[k] = e.id }; all.append(Candidate(id: e.id, words: Set(w), count: w.count)) }
        return (exact, all)
    }()
    /// Whole words or phrases, replaced in this order.
    private static let synonyms: [(String, String)] = [("bb", "barbell"), ("db", "dumbbell"), ("kb", "kettlebell"), ("ohp", "overhead press"), ("bw", "body weight"), ("bodyweight", "body weight"), ("smith machine", "smith"), ("machine", "lever"), ("ez bar", "ez barbell"),
        ("pull up", "pull up"), ("pull ups", "pull up"), ("chin ups", "chin up"), ("push ups", "push up"), ("sit ups", "sit up"), ("dips", "dip"), ("raises", "raise"), ("curls", "curl"), ("presses", "press"), ("extensions", "extension"), ("cables", "cable")]
    private static let filler: Set<String> = ["the", "a", "with", "and", "v", "variation", "version", "pulley", "weighted"]
    static func words(_ name: String) -> [String] {
        var k = " " + CSVImport.norm(name) + " "
        for (from, to) in synonyms where k.contains(from) { while let r = k.range(of: " \(from) "), from != to { k.replaceSubrange(r, with: " \(to) ") } }
        return k.split(separator: " ").map(String.init).filter { !filler.contains($0) }
    }
    static func hevy(_ name: String) -> String? { file.hevy[name.trimmingCharacters(in: .whitespaces).lowercased()] }
    static func match(_ name: String) -> String? {
        let w = words(name); if w.isEmpty { return nil }
        let key = w.sorted().joined(separator: " ")
        if let hit = aliases[key] ?? index.exact[key] { return hit }
        let q = Set(w); var best: String?, extra = Int.max, ties = 0
        for c in index.all where q.isSubset(of: c.words) {
            let more = c.count - q.count
            if more > 2 { continue }
            if more < extra { best = c.id; extra = more; ties = 1 } else if more == extra { ties += 1 }
        }
        return ties == 1 ? best : nil
    }
    static let category = ["chest": "chest", "back": "back", "lats": "back", "shoulders": "shoulders", "delts": "shoulders", "legs": "upper legs", "quads": "upper legs", "hamstrings": "upper legs", "glutes": "upper legs", "calves": "lower legs", "abs": "waist", "core": "waist", "obliques": "waist",
        "arms": "upper arms", "biceps": "upper arms", "triceps": "upper arms", "forearms": "lower arms", "cardio": "cardio", "full body": "upper legs", "olympic": "upper legs", "neck": "neck"]
    /// First match wins, so the narrow word comes before the broad one: a wrist curl is no biceps curl.
    private static let parts: [(String, String)] = [
        ("wrist|forearm|forearms|reverse curl", "lower arms"), ("leg curl|leg curls|hamstring curl|nordic", "upper legs"), ("(?:romanian|rdl|stiff leg|stiff legged|straight leg)\\b.*\\bdeadlifts?|rdl", "upper legs"),
        ("curl|curls|bicep|biceps|tricep|triceps|skullcrusher|pushdown", "upper arms"), ("chest supported", "back"), ("bench|chest|pec|fly|flye|crossover|crossovers|dip", "chest"),
        ("row|rows|pulldown|pullup|pull up|chin up|lat|lats|back|deadlift|deadlifts|shrug", "back"), ("shoulder|delt|delts|overhead|lateral raise|front raise|face pull|press up", "shoulders"), ("calf|calves", "lower legs"),
        ("squat|lunge|leg|glute|hamstring|quad|hip thrust", "upper legs"), ("ab|abs|core|plank|crunch|sit up|oblique|russian twist", "waist"), ("run|running|jog|bike|cycling|rope|ropes|jump|jacks|burpee|sprint|treadmill|stair", "cardio"), ("neck", "neck"), ("grip", "lower arms")]
    static func bodyPart(_ name: String) -> String? {
        let n = name.lowercased().replacingOccurrences(of: "[-_/]+", with: " ", options: .regularExpression).replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return parts.first { n.range(of: "\\b(?:\($0.0))\\b", options: .regularExpression) != nil }?.1
    }
}

public extension AppState {
    /// Adds imported days. A day already in the log wins, so importing twice changes nothing.
    @discardableResult mutating func merge(_ i: ImportedHistory) -> (added: Int, skipped: Int) {
        let weighed = Set(bodyweight.map(\.d)), newWeights = i.bodyweight.filter { !weighed.contains($0.d) }
        bodyweight = (bodyweight + newWeights).sorted { $0.d < $1.d }
        func key(_ n: String) -> String { n.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        let own = Dictionary(customEx.map { (key($0.n), $0.id) }) { a, _ in a }
        let same = Dictionary(uniqueKeysWithValues: i.customEx.compactMap { c in own[key(c.n)].map { (c.id, $0) } })
        let have = Set(workouts.map(\.d))
        var fresh = i.workouts.filter { !have.contains($0.d) }
        for w in fresh.indices { for e in fresh[w].entries.indices { if let id = same[fresh[w].entries[e].exercise] { fresh[w].entries[e].exercise = id } } }
        let used = Set(fresh.flatMap { $0.entries.map(\.exercise) })
        customEx += i.customEx.filter { used.contains($0.id) }
        workouts = (workouts + fresh).enumerated().sorted { ($0.element.d, $0.offset) < ($1.element.d, $1.offset) }.map(\.element)
        for w in fresh { for e in w.entries {
            let top = max(e.sets.compactMap(\.w).max() ?? 0, e.topW ?? 0)
            if top > 0, exWeights[e.exercise].map({ w.d >= $0.d ?? "" }) ?? true { exWeights[e.exercise] = ConfirmedWeight(w: top, d: w.d) }
        } }
        return (fresh.count + newWeights.count, i.workouts.count - fresh.count + i.bodyweight.count - newWeights.count)
    }
}
