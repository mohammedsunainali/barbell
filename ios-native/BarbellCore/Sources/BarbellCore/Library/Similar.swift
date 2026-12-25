import Foundation

public extension ExerciseLibrary {
    /// Exercises that train the same muscles: closest first, the same kind of equipment ahead on a tie,
    /// and only what the person has. Nothing is returned rather than something unrelated.
    func similar(to id: String, in state: AppState, limit: Int = 12) -> [Exercise] {
        guard let from = self[id] else { return [] }
        let want = from.muscles
        let known = Set(state.workouts.suffix(60).flatMap { $0.entries.map(\.exercise) }), planned = Set(PlanPool.ids)
        func score(_ e: Exercise) -> Double {
            if from.isCardio { return e.isCardio ? 1 : 0 }
            let have = e.muscles
            let shared = want.reduce(0) { $0 + min($1.value, have[$1.key] ?? 0) }, total = Swift.max(want.values.reduce(0, +), have.values.reduce(0, +))
            guard total > 0, shared / total >= 0.5, from.primaryMuscles.contains(where: { have[$0] == 1 }) else { return 0 }
            return shared / total + (e.eq == from.eq ? 0.05 : 0) + (known.contains(e.id) ? 0.15 : 0) + (planned.contains(e.id) ? 0.2 : 0)
        }
        var ranked: [(exercise: Exercise, score: Double)] = []
        for e in all where e.id != id && state.available(e) && !state.personalization.avoidEx.contains(e.id) {
            let points = score(e)
            if points > 0 { ranked.append((e, points)) }
        }
        ranked.sort { a, b in a.score != b.score ? a.score > b.score : a.exercise.n < b.exercise.n }
        return ranked.prefix(limit).map(\.exercise)
    }
}
