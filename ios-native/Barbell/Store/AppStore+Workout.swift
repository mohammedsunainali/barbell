import BarbellCore
import Foundation

/// Everything that can happen in a running workout.
extension AppStore {
    // MARK: Start and finish

    func start(_ routineIds: [String], bodyWeight: Double? = nil, for link: StartLink? = nil) {
        guard active == nil else { isWorkoutOpen = true; return }
        var a = state.session(routineIds: routineIds, bodyWeight: bodyWeight ?? state.bodyweight.last { $0.d == Day.today.iso }?.w)
        if let link, let app = link.app { a.origin = WorkoutOrigin(app: app, request: link.request, workout: a.id) }
        setActive(a)
        isWorkoutOpen = true
        feedback.play(.commit)
    }
    /// A one-off session that belongs to no routine. Weights still come from what was lifted before.
    func start(_ s: PlannedSession) {
        guard active == nil else { isWorkoutOpen = true; return }
        let entries = state.entries(for: Routine(id: "", name: s.name, emoji: s.emoji, ex: s.ex))
        setActive(ActiveWorkout(d: Day.today.iso, start: (Date().timeIntervalSince1970 * 1000).rounded(), routineIds: [], name: s.name, bw: state.bodyweight.last { $0.d == Day.today.iso }?.w, entries: entries))
        isWorkoutOpen = true
        feedback.play(.commit)
    }
    /// Logging a workout that already happened: the same screen, pointed at another day.
    func startPast(_ routineIds: [String], day: Day, at time: Date, minutes: Double) {
        guard active == nil else { return }
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        let start = Calendar.current.date(bySettingHour: c.hour ?? 18, minute: c.minute ?? 0, second: 0, of: day.noon) ?? day.noon
        var a = state.session(routineIds: routineIds, day: day, start: start)
        a.backfill = Backfill(durationMin: minutes)
        setActive(a); isWorkoutOpen = true
    }
    /// Files the session. History is written before the session is cleared, so a crash in between can
    /// only leave a duplicate that loading removes, never a gap.
    func finishWorkout() async {
        guard let a = active else { return }
        alerts.cancelRest()
        let f = state.finish(a)
        guard !f.workout.entries.isEmpty else { discardWorkout(); return }
        update { $0.commit(f.workout, backfill: a.backfill) }
        guard await flush() else { return }
        setActive(nil)
        isWorkoutOpen = false
        let week = state.weekProgress(Day(f.workout.d) ?? .today)
        summary = Summary(id: f.workout.id, finished: f, day: week.done)
        feedback.play(.success)
    }
    func discardWorkout() { alerts.cancelRest(); setActive(nil); isWorkoutOpen = false }

    // MARK: Sets

    /// Ticks or unticks a set (one side of it, for one-sided work) and works out the rest and the next exercise.
    func toggleSet(entry i: Int, set j: Int, side: Side? = nil) {
        guard var a = active, a.entries.indices.contains(i), a.entries[i].sets.indices.contains(j) else { return }
        let was = a.entries[i].sets[j].done
        if let side { a.entries[i].sets[j].edit(side) { $0.done.toggle() } }
        else if a.entries[i].sets[j].isPerSide { for s in Side.allCases { a.entries[i].sets[j].edit(s) { $0.done = !was } } }
        else { a.entries[i].sets[j].done.toggle() }
        let done = a.entries[i].sets[j].done
        if done, !was {
            let next = SessionFlow.afterSet(a.entries, entry: i, set: j, standard: state.restSec)
            if case .go(let to) = next.after { a.cur = to }
            if next.rest > 0, a.backfill == nil { a.rest = RestTimer(startedAt: Date(), seconds: next.rest, label: library.name(a.entries[a.cur].exercise)) }
            else if next.after == .workoutDone { a.rest = nil }
            feedback.play(next.after == .workoutDone ? .success : .set)
        } else {
            // Unticking is a correction. A rest that belonged to it stops.
            if was, let r = a.rest, r.endsAt > Date() { a.rest = nil }
            feedback.play(.select)
        }
        setActive(a)
        scheduleRest()
    }
    /// Changes one set and carries the new weight to the sets after it that are not done yet.
    func editSet(entry i: Int, set j: Int, _ change: (inout WorkoutSet) -> Void) {
        updateActive { a in
            guard a.entries.indices.contains(i), a.entries[i].sets.indices.contains(j) else { return }
            let before = a.entries[i].sets[j]
            change(&a.entries[i].sets[j])
            let now = a.entries[i].sets[j]
            guard now.w != before.w, let w = now.w else { return }
            for k in a.entries[i].sets.indices where k > j && !a.entries[i].sets[k].done && !a.entries[i].sets[k].hasWork && a.entries[i].sets[k].isWarmup == now.isWarmup {
                guard a.entries[i].sets[k].w == before.w else { continue }   // a set given its own weight keeps it
                if a.entries[i].sets[k].isPerSide { for s in Side.allCases { a.entries[i].sets[k].edit(s) { $0.w = w } } } else { a.entries[i].sets[k].w = w }
            }
        }
    }
    func addSet(entry i: Int) {
        updateActive { a in
            guard a.entries.indices.contains(i) else { return }
            let e = a.entries[i]
            var s = (e.sets.last { !$0.isWarmup } ?? e.sets.last)?.copy() ?? state.buildSets(e.config)[0]
            if let both = s.sides { s.sides = Limbs(L: LimbSet(w: both.L.w, r: both.L.r), R: LimbSet(w: both.R.w, r: both.R.r)); s = s.synced() }
            s.done = false; s.type = nil; s.drops = nil; s.clusters = nil; s.rir = nil; s.rpe = nil
            a.entries[i].sets.append(s)
        }
        feedback.play(.select)
    }
    func addWarmup(entry i: Int) {
        updateActive { a in
            guard a.entries.indices.contains(i) else { return }
            let e = a.entries[i]
            a.entries[i].sets = AppState.addingWarmup(e.sets, mode: library.mode(e.config), target: e.config, step: state.loadStep(e.config))
        }
        feedback.play(.select)
    }
    func removeSet(entry i: Int, set j: Int) {
        updateActive { a in
            guard a.entries.indices.contains(i), a.entries[i].sets.count > 1, a.entries[i].sets.indices.contains(j) else { return }
            a.entries[i].sets.remove(at: j)
        }
    }

    // MARK: Exercises

    func addExercise(_ id: String, linked: Bool = false) {
        updateActive { a in
            var e = state.freestyleEntry(id)
            let units = SessionFlow.units(a.entries)
            let at = a.entries.isEmpty ? 0 : (SessionFlow.unit(units, of: a.cur).last ?? a.entries.count - 1) + 1
            e.sg = nil
            a.entries.insert(e, at: min(at, a.entries.count)); a.cur = min(at, a.entries.count - 1)
        }
        feedback.play(.commit)
    }
    func swapExercise(at i: Int, with id: String) { updateActive { $0.swap(at: i, with: state.freestyleEntry(id)) }; feedback.play(.commit) }
    func removeExercise(at i: Int) { updateActive { $0.remove(at: i) } }
    func moveExercise(at i: Int, up: Bool) {
        updateActive { a in if let o = SessionFlow.moved(a.entries.map(\.sg), i, up: up) { a.reorder(o, keeping: i) } }
        feedback.play(.select)
    }
    func toggleSuperset(at i: Int) {
        updateActive { a in
            let g = a.entries.map(\.sg)
            let linked = i > 0 && g[i] != nil && g[i] == g[i - 1]
            for (j, id) in (linked ? SessionFlow.unlinked(g, i) : SessionFlow.linked(g, above: i)).enumerated() { a.entries[j].sg = id }
        }
        feedback.play(.select)
    }
    func go(to i: Int) { updateActive { a in if a.entries.indices.contains(i) { a.cur = i } } }

    // MARK: Rest

    func startRest(_ seconds: Double) {
        updateActive { $0.rest = RestTimer(startedAt: Date(), seconds: seconds, label: $0.entries.indices.contains($0.cur) ? library.name($0.entries[$0.cur].exercise) : nil) }
        scheduleRest()
    }
    func addRest(_ seconds: Double) {
        updateActive { a in
            guard var r = a.rest else { return }
            r.endsAt = max(r.endsAt, Date()).addingTimeInterval(seconds)
            a.rest = r.endsAt <= Date() ? nil : r
        }
        scheduleRest(); feedback.play(.select)
    }
    func skipRest() { updateActive { $0.rest = nil }; alerts.cancelRest(); feedback.play(.select) }
    /// Called when the countdown reaches zero while the app is open.
    func restFinished() {
        guard let r = active?.rest, r.endsAt <= Date().addingTimeInterval(0.5) else { return }
        updateActive { $0.rest = nil }
        alerts.cancelRest(); feedback.play(.restOver)
    }
    func scheduleRest() {
        guard let a = active, let r = a.rest else { alerts.cancelRest(); return }
        alerts.scheduleRest(r, next: r.label, sound: state.sound)
    }

    /// A button on the Lock Screen or in the Dynamic Island.
    func run(_ c: WorkoutCommand) async {
        await load()
        guard let a = active else { live.end(); return }
        switch c {
        case .skipRest: skipRest()
        case .addRest: addRest(15)
        case .completeSet:
            guard a.entries.indices.contains(a.cur) else { return }
            let here = a.entries[a.cur].sets.firstIndex { !$0.done }.map { (a.cur, $0) }
            let next = here ?? SessionFlow.nextUnfinished(a.entries, from: a.cur)?.lazy.compactMap { i in a.entries[i].sets.firstIndex { !$0.done }.map { (i, $0) } }.first
            if let (i, j) = next {
                if a.entries[i].sets[j].isPerSide { for s in Side.allCases where active?.entries[i].sets[j].sides?[s].done == false { toggleSet(entry: i, set: j, side: s) } }
                else { toggleSet(entry: i, set: j) }
            }
        }
        await flush()
    }
}
