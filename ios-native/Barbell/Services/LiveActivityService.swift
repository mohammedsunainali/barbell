import ActivityKit
import BarbellCore
import Foundation

/// Keeps one Live Activity in step with the running workout. Updates go out one at a time and in
/// order, and only when something visible changed.
final class LiveActivityService {
    private var last: WorkoutActivity.ContentState?
    private var revision = 0
    private var queue: Task<Void, Never>?

    func update(_ a: ActiveWorkout, _ s: AppState) {
        guard s.liveActivity, a.backfill == nil, ActivityAuthorizationInfo().areActivitiesEnabled else { end(); return }
        var state = Self.content(a, s)
        state.revision = last?.revision ?? 0
        guard state != last else { return }
        revision += 1; state.revision = revision; last = state
        let attributes = WorkoutActivity(workoutID: a.id, name: a.name, started: a.startDate)
        // The system may show an outdated countdown only until the rest ends.
        let content = ActivityContent(state: state, staleDate: state.restEnds ?? Date().addingTimeInterval(4 * 3600))
        enqueue {
            let running = Activity<WorkoutActivity>.activities
            for other in running where other.attributes.workoutID != attributes.workoutID { await other.end(nil, dismissalPolicy: .immediate) }
            if let mine = running.first(where: { $0.attributes.workoutID == attributes.workoutID && $0.activityState != .ended && $0.activityState != .dismissed }) { await mine.update(content) }
            else { _ = try? Activity.request(attributes: attributes, content: content) }
        }
    }
    func end() {
        last = nil
        enqueue { for a in Activity<WorkoutActivity>.activities { await a.end(nil, dismissalPolicy: .immediate) } }
    }
    private func enqueue(_ work: @escaping @Sendable () async -> Void) {
        let before = queue
        queue = Task { await before?.value; await work() }
    }

    static func content(_ a: ActiveWorkout, _ s: AppState) -> WorkoutActivity.ContentState {
        let lib = s.library
        guard a.entries.indices.contains(a.cur) else { return .init(exercise: a.name, set: "Add an exercise", target: "", done: 0, total: 0, revision: 0) }
        let e = a.entries[a.cur], j = e.sets.firstIndex { !$0.done } ?? max(0, e.sets.count - 1)
        let row = e.sets.indices.contains(j) ? e.sets[j] : nil
        let place = row.map { r in r.isWarmup ? "Warm-up" : "Set \(e.sets[..<j].filter { !$0.isWarmup }.count + 1) of \(e.workSets.count)" } ?? ""
        return .init(exercise: lib.name(e.exercise), set: place, target: row.map { SetText.target($0, e.config, s, lib) } ?? "", restStarted: a.rest?.startedAt, restEnds: a.rest?.endsAt, done: a.doneUnits, total: a.units, revision: 0)
    }
}

/// How a set reads in one short line, everywhere.
enum SetText {
    static func target(_ s: WorkoutSet, _ c: ExerciseConfig, _ state: AppState, _ lib: ExerciseLibrary) -> String {
        let w = s.w ?? 0, num = { (v: Double) in Format.number(v, places: state.wdec) }
        let body = lib.isBodyweight(c)
        switch s.mode(c) {
        case .cardio: return "\(num(s.min ?? 0)) min at \(num(s.speed ?? 0)) km/h"
        case .time: return Format.clock(s.sec ?? 0) + (w > 0 ? " · \(body ? "+" : "")\(num(w)) \(state.unit)" : "")
        case .reps:
            if let both = s.sides {
                let one = { (l: LimbSet) in (l.w > 0 ? "\(num(l.w)) \(state.unit) × " : "") + num(l.r) }
                return both.L.w == both.R.w && both.L.r == both.R.r ? one(both.L) + " each side" : "L \(one(both.L)) · R \(one(both.R))"
            }
            let reps = num(s.r ?? 0)
            return w > 0 ? "\(body ? "+" : "")\(num(w)) \(state.unit) × \(reps)" : body ? "\(reps) reps" : "\(reps) reps, no weight yet"
        }
    }
    static func logged(_ s: WorkoutSet, _ c: ExerciseConfig, _ state: AppState, _ lib: ExerciseLibrary) -> String {
        var t = target(s, c, state, lib).replacingOccurrences(of: ", no weight yet", with: "")
        if let v = s.rir { t += " · RIR \(Format.number(v))" } else if let v = s.rpe { t += " · RPE \(Format.number(v))" }
        if !s.dropList.isEmpty { t += " · drops " + s.dropList.map { "\(Format.number($0.w, places: state.wdec))×\(Format.number($0.r))" }.joined(separator: ", ") }
        if !s.burstList.isEmpty { t += " · bursts " + s.burstList.map { Format.number($0.r) }.joined(separator: "+") }
        return t
    }
}
