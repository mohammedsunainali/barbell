#if DEBUG
import BarbellCore
import Foundation

/// Debug builds only: UI tests and screenshots start from a known state with launch arguments.
///   -storage <name>  a folder of its own, so a test never touches real training
///   -fresh           empties that folder first
///   -seed <name>     fills it: "plan", "history"
enum TestSetup {
    static func value(_ key: String) -> String? {
        let a = CommandLine.arguments
        return a.firstIndex(of: "-" + key).flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil }
    }
    static func store() -> AppStore? {
        guard let name = value("storage") else { return nil }
        let folder = URL.applicationSupportDirectory.appending(path: "UITests/\(name)")
        if CommandLine.arguments.contains("-fresh") { try? FileManager.default.removeItem(at: folder) }
        if let seed = value("seed"), !FileManager.default.fileExists(atPath: folder.appending(path: "state.json").path) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? Backup.data(Snapshot(state: sample(history: seed == "history"))).write(to: folder.appending(path: "state.json"))
        }
        return AppStore(disk: DiskStore(folder: folder))
    }

    /// Twelve weeks of a real generated plan, trained with a few misses.
    static func sample(history: Bool, today: Day = .today) -> AppState {
        var s = AppState()
        var p = Profile()
        p.displayName = "Alex"; p.goals = ["Muscle Gain", "Strength & Conditioning"]; p.experience = "Intermediate"
        p.choose(place: "Gym"); p.choose(days: 4); p.duration = 45
        s.personalization = p; s.onboarding.complete = true
        if case .success(let plan) = PlanBuilder().build(p) { try? s.apply(plan) }
        // Whatever today is, it is a training day, so screens and tests do not depend on the calendar.
        if s.week[today.weekday] == nil, let first = s.week.keys.sorted().first { s.week[today.weekday] = s.week[first]; s.week[first] = nil }
        guard history else { return s }
        var n = 0
        for back in stride(from: 84, to: 0, by: -1) {
            let day = today.adding(-back)
            if back % 7 == 0 { s.bodyweight.append(BodyWeight(d: day.iso, w: 78 + Double(84 - back) * 0.02 + (back % 14 == 0 ? 0.4 : 0))) }
            guard !s.routines(on: day).isEmpty else { continue }
            n += 1
            if n % 9 == 0 { continue }
            var a = s.session(routineIds: s.routines(on: day).map(\.id), day: day, start: Calendar.current.date(bySettingHour: 18, minute: 10, second: 0, of: day.noon)!)
            for i in a.entries.indices { for j in a.entries[i].sets.indices {
                if (a.entries[i].sets[j].w ?? 0) == 0, a.entries[i].sets[j].mode(a.entries[i].target) == .reps, !s.library.isBodyweight(a.entries[i].config) { a.entries[i].sets[j].w = 20 + Double(i) * 7.5 }
                if (n + i) % 6 == 0, j == a.entries[i].sets.count - 1, let r = a.entries[i].sets[j].r, r > 3 { a.entries[i].sets[j].r = r - 2 }
                a.entries[i].sets[j].done = true
            } }
            s.commit(s.finish(a, now: a.startDate.addingTimeInterval(Double(2400 + (n % 5) * 240))).workout)
        }
        return s
    }
}
#endif
