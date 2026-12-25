import Foundation

// How tired and how trained each muscle is. A port of recovery.js.

public enum Recovery {
    public enum State: String, Sendable { case ready, recovering, fatigued }
    public static func state(_ v: Double) -> State { v < 0.25 ? .ready : v <= 0.5 ? .recovering : .fatigued }

    static let reference = 2000.0, scan = 30 * 86_400_000.0, halfLife = 129_600_000.0, bodyLoad = 75.0, perMinute = 50.0
    static let strengthFull = 1_209_600_000.0, strengthHalf = 2_419_200_000.0, floor = 0.5, lb = 0.45359237
    static func decay(_ age: Double, _ half: Double) -> Double { pow(0.5, age / half) }
    static func kept(_ age: Double) -> Double { !age.isFinite || age < 0 ? floor : age <= strengthFull ? 1 : max(floor, decay(age - strengthFull, strengthHalf)) }
}

public extension AppState {
    private var kg: Double { unit == "lb" ? Recovery.lb : 1 }

    /// The load one set moved, in kilograms: body weight included where the body is the load.
    private func load(_ w: Double?, _ e: Entry, _ ex: Exercise?, _ body: Double, known: Bool) -> (kg: Double, isBody: Bool) {
        let added = max(0, w ?? 0) * kg
        // Without a body weight on record, a weight typed on a body-weight exercise is taken as the whole load.
        let isBody = e.target?.bodyweight ?? (ex?.eq == "body weight" && (added == 0 || known))
        return (isBody ? body + added : added, isBody)
    }

    private func stimulus(_ w: Workout, _ lib: ExerciseLibrary) -> [Muscle: Double] {
        let known = w.bw != nil || latestBodyWeight != nil
        let body = w.bw.map { $0 * kg } ?? latestBodyWeight.map { $0.w * kg } ?? Recovery.bodyLoad
        var best: [String: Double] = [:]
        for e in w.entries { for s in e.sets where s.done {
            let l = load(s.w, e, lib[e.exercise], body, known: known).kg
            if l > 0, let r = s.r, r > 0 { best[e.exercise] = max(best[e.exercise] ?? 0, l * (1 + min(r, 12) / 30)) }
        } }
        var sums: [Muscle: Double] = [:]
        for e in w.entries {
            let ex = lib[e.exercise], muscles = ex?.muscles ?? e.loggedMuscles, one = best[e.exercise] ?? 0
            for s in e.sets where s.done {
                var t: Double
                if ex?.bp == "cardio" { t = max(s.min ?? 0, (s.sec ?? 0) / 60) * Recovery.perMinute }
                else if let sec = s.sec, s.r == nil { t = sec / 60 * Recovery.perMinute }
                else {
                    // Heavier sets count for more: load × reps × (share of your best)^1.5
                    func weigh(_ w: Double?, _ r: Double) -> Double {
                        let l = load(w, e, ex, body, known: known)
                        return l.isBody || one <= 0 || l.kg <= 0 ? l.kg * r : l.kg * r * pow(min(1, l.kg / one), 1.5)
                    }
                    t = weigh(s.w, (s.r ?? 0) == 0 ? 1 : s.r!) + s.dropList.filter { $0.r > 0 }.reduce(0) { $0 + weigh($1.w, $1.r) }
                }
                if t <= 0 { t = Recovery.reference / 3 }
                for (m, share) in muscles { sums[m, default: 0] += t * share }
            }
        }
        return sums
    }

    /// Fatigue per muscle now, 0…1. Fades by half every 36 hours.
    func fatigue(now: Date = Date()) -> [Muscle: Double] {
        let lib = library, t = now.timeIntervalSince1970 * 1000
        var reference: [Muscle: Double] = [:], value: [Muscle: Double] = [:], at: [Muscle: Double] = [:]
        for w in workouts.filter({ $0.time > t - Recovery.scan }).enumerated().sorted(by: { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }).map(\.element) {
            for (m, s) in stimulus(w, lib) where s > 0 {
                let ref = reference[m] ?? Recovery.reference
                value[m] = (value[m] ?? 0) * Recovery.decay(w.time - (at[m] ?? w.time), Recovery.halfLife) + s / ref
                at[m] = w.time
                reference[m] = min(ref, ref + (s - ref) / 3)
            }
        }
        return Dictionary(uniqueKeysWithValues: Muscle.allCases.map { m in
            (m, value[m].map { 1 - exp(-$0 * Recovery.decay(max(0, t - at[m]!), Recovery.halfLife)) } ?? 0)
        })
    }
    /// Strength kept per muscle, 0.5…1: full for two weeks after training, then slowly fading.
    func retention(now: Date = Date()) -> [Muscle: Double] {
        let lib = library, t = now.timeIntervalSince1970 * 1000
        var latest: [Muscle: Double] = [:]
        for w in workouts { for e in w.entries where !e.doneWorkSets.isEmpty {
            for m in (lib[e.exercise]?.muscles ?? e.loggedMuscles).keys { latest[m] = max(latest[m] ?? -.infinity, w.time) }
        } }
        return Dictionary(uniqueKeysWithValues: Muscle.allCases.map { m in (m, latest[m].map { t - $0 <= Recovery.strengthFull ? 1 : Recovery.kept(t - $0) } ?? Recovery.floor) })
    }
}

extension Entry {
    /// Muscles from what was stored with the entry, for exercises that no longer exist.
    var loggedMuscles: [Muscle: Double] {
        guard let s = muscleSnapshot else { return [:] }
        if let w = s.muscleWeights, !Muscle.map(w).isEmpty { return Muscle.map(w) }
        var ex = Exercise(id: exercise, n: s.n ?? "", bp: s.bp ?? "", eq: "")
        ex.primaries = s.primaries; ex.secondaries = s.secondaries; ex.muscleGroups = s.muscleGroups
        return ex.muscles
    }
}
