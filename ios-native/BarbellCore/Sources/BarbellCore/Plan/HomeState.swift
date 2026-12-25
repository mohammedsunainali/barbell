import Foundation

/// What Home offers right now. One answer, so the headline, the card and the button never disagree.
public struct HomeState: Sendable {
    public enum Kind: String, Sendable {
        /// a workout is open · today has training left · today's routine is empty · all done · nothing today · routines without days · no routines
        case active, planned, empty, done, rest, unscheduled, none
    }
    public var kind: Kind
    public var routines: [Routine], exercises: Int, minutes: Int
    public var doneToday: Workout?
    public var next: (day: Day, routines: [Routine])?
    /// Today was set by hand; `skipped` when that turned a training day into rest.
    public var moved: Bool, skipped: Bool
}

public extension AppState {
    func minutes(_ list: [Routine]) -> Int { list.reduce(0) { $0 + PlanTime.minutes($1.ex, rest: restSec) } }

    func home(_ day: Day = .today, active: Bool) -> HomeState {
        let planned = routines(on: day), logged = workouts.filter { $0.d == day.iso }
        let covered = Set(logged.flatMap { $0.routineIds ?? [$0.routineId].compactMap { $0 } })
        // A session without a routine counts as the day's training: Home does not ask for more.
        let left = !logged.isEmpty && !planned.contains { covered.contains($0.id) } ? [] : planned.filter { !covered.contains($0.id) }
        let todo = left.filter { !$0.ex.isEmpty }
        let set = dayPlan[day.iso]
        var h = HomeState(kind: .none, routines: todo, exercises: todo.reduce(0) { $0 + $1.ex.count }, minutes: minutes(todo), doneToday: logged.last,
                          next: nextTraining(after: day), moved: set != nil && set != "rest" && !todo.isEmpty, skipped: false)
        if active { h.kind = .active }
        else if !todo.isEmpty { h.kind = .planned }
        else if !logged.isEmpty { h.kind = .done }
        else if !left.isEmpty { h.kind = .empty; h.routines = left }
        else if !routines.isEmpty {
            h.skipped = set == "rest" && !(week[day.weekday] ?? []).isEmpty
            h.kind = h.next != nil || h.skipped ? .rest : .unscheduled
        }
        return h
    }
    /// Days trained and days planned this week. Two sessions on one day are one day.
    func weekProgress(_ day: Day = .today) -> (done: Int, planned: Int) {
        let start = day.weekStart(weekStart)
        let done = Set(workouts.filter { Day($0.d)?.weekStart(weekStart) == start }.map(\.d)).count
        return (done, week.values.filter { $0.contains { routine($0)?.ex.isEmpty == false } }.count)
    }
}
