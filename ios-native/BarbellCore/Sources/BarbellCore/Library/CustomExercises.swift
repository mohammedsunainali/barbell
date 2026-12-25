import Foundation

public extension AppState {
    /// Removes a person's own exercise from the library and routines. Logged sets stay, with the name
    /// and muscles written next to them so the history still reads correctly.
    mutating func removeCustomExercise(_ ex: Exercise) {
        for w in workouts.indices { for e in workouts[w].entries.indices where workouts[w].entries[e].exercise == ex.id {
            workouts[w].entries[e].n = ex.n
            if workouts[w].entries[e].muscleSnapshot == nil { workouts[w].entries[e].muscleSnapshot = ex.snapshot }
        } }
        customEx.removeAll { $0.id == ex.id }
        for r in routines.indices {
            routines[r].ex.removeAll { $0.id == ex.id }
            for (i, g) in SessionFlow.cleaned(routines[r].ex.map(\.sg)).enumerated() { routines[r].ex[i].sg = g }
        }
        exWeights[ex.id] = nil; favEx.removeAll { $0 == ex.id }; exNotes[ex.id] = nil
        personalization.avoidEx.removeAll { $0 == ex.id }; personalization.preferEx.removeAll { $0 == ex.id }
    }
}
