import Foundation

/// Four classic weeks, for people who already know what they want.
public struct StarterPlan: Sendable, Identifiable {
    public let id: String, name: String, summary: String
    let routines: [(key: String, name: String, icon: String, ex: [(String, Int, Double)])]
    let schedule: [(day: Int, key: String)]
    public var days: Int { schedule.count }

    public static let all: [StarterPlan] = [
        StarterPlan(id: "full-body", name: "Full body", summary: "Everything, three times a week. A good first plan.", routines: [
            ("fb-a", "Full Body A", "figureStrength", [("0043", 3, 8), ("0025", 3, 8), ("2330", 3, 10), ("0586", 3, 12), ("0334", 2, 12), ("0031", 2, 12)]),
            ("fb-b", "Full Body B", "figureStrength", [("0085", 3, 8), ("0047", 3, 10), ("1323", 3, 10), ("0585", 3, 12), ("0334", 2, 12), ("0241", 2, 12)]),
            ("fb-c", "Full Body C", "figureStrength", [("0739", 3, 10), ("0025", 2, 10), ("0027", 3, 10), ("0426", 2, 10), ("0586", 3, 12), ("0605", 3, 15)]),
        ], schedule: [(1, "fb-a"), (3, "fb-b"), (5, "fb-c")]),
        StarterPlan(id: "upper-lower", name: "Upper / lower", summary: "Each half of the body twice a week.", routines: [
            ("upper-a", "Upper A", "barbell", [("0025", 3, 8), ("2330", 3, 10), ("0047", 2, 10), ("1323", 2, 10), ("0334", 2, 12), ("0241", 2, 12), ("0031", 2, 12)]),
            ("lower-a", "Lower A", "legs", [("0043", 3, 8), ("0085", 3, 8), ("0739", 2, 10), ("0586", 2, 12), ("0605", 3, 15)]),
            ("upper-b", "Upper B", "barbell", [("0047", 3, 8), ("0027", 3, 8), ("0426", 2, 10), ("2330", 2, 10), ("0334", 2, 12), ("0241", 2, 12), ("0313", 2, 12)]),
            ("lower-b", "Lower B", "legs", [("0739", 3, 10), ("0085", 2, 10), ("0585", 2, 12), ("0586", 3, 12), ("0605", 3, 15)]),
        ], schedule: [(1, "upper-a"), (2, "lower-a"), (4, "upper-b"), (5, "lower-b")]),
        StarterPlan(id: "ppl", name: "Push, pull, legs", summary: "One focus per session, with room for detail.", routines: [
            ("push", "Push Day", "barbell", [("0025", 4, 8), ("0047", 3, 10), ("0426", 3, 10), ("0334", 3, 12), ("0241", 3, 12), ("0251", 3, 10)]),
            ("pull", "Pull Day", "pullup", [("2330", 4, 10), ("0027", 4, 8), ("1323", 3, 10), ("0031", 3, 10), ("0313", 3, 12)]),
            ("legs", "Leg Day", "legs", [("0043", 4, 8), ("0085", 3, 10), ("0739", 3, 12), ("0585", 3, 12), ("0586", 3, 12), ("0605", 4, 15)]),
        ], schedule: [(1, "push"), (3, "pull"), (5, "legs")]),
        StarterPlan(id: "5x5", name: "5×5 strength", summary: "Three big lifts a session, five sets of five.", routines: [
            ("5x5-a", "5×5 A", "barbell", [("0043", 5, 5), ("0025", 5, 5), ("0027", 5, 5)]),
            ("5x5-b", "5×5 B", "barbell", [("0085", 5, 5), ("0426", 5, 5), ("2330", 5, 5)]),
            ("5x5-c", "5×5 C", "barbell", [("0739", 5, 5), ("0047", 5, 5), ("1323", 5, 5)]),
        ], schedule: [(1, "5x5-a"), (3, "5x5-b"), (5, "5x5-c")]),
    ]
    public func build() -> (routines: [Routine], schedule: [(day: Int, routine: String)]) {
        let made = routines.map { r in (r.key, Routine(name: r.name, emoji: r.icon, ex: r.ex.map { ExerciseConfig(id: $0.0, sets: $0.1, reps: $0.2, weight: 0) })) }
        return (made.map(\.1), schedule.map { s in (s.day, made.first { $0.0 == s.key }!.1.id) })
    }
}
public extension AppState {
    /// Adds the routines and puts them on their days. Without `replaceWeek`, days in use are left alone.
    mutating func apply(_ plan: StarterPlan, replaceWeek: Bool) {
        let made = plan.build()
        routines += made.routines
        if replaceWeek { week = [:] }
        for (day, id) in made.schedule where (week[day] ?? []).isEmpty { week[day] = [id] }
    }
    /// Removes a routine everywhere it is planned. History keeps its workouts.
    mutating func removeRoutine(_ id: String) {
        routines.removeAll { $0.id == id }
        week = week.mapValues { $0.filter { $0 != id } }.filter { !$0.value.isEmpty }
        dayPlan = dayPlan.filter { $0.value != id }
    }
}
