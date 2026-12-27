import Foundation
import Testing
@testable import BarbellCore

struct CoachTests {
    static let today = Day("2026-03-05")!   // a Thursday
    static let now = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: today.noon)!
    /// Four gym days a week, eight weeks logged, training planned today.
    static func trained() -> AppState {
        var s = AppState(), p = Profile()
        p.goals = ["Muscle Gain"]; p.experience = "Intermediate"; p.choose(place: "Gym"); p.choose(days: 4); p.duration = 45
        s.personalization = p; s.onboarding.complete = true
        if case .success(let plan) = PlanBuilder().build(p) { try! s.apply(plan) }
        for back in stride(from: 56, to: 0, by: -1) {
            let day = today.adding(-back)
            guard !s.routines(on: day).isEmpty else { continue }
            var a = s.session(routineIds: s.routines(on: day).map(\.id), day: day, start: Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: day.noon)!)
            for i in a.entries.indices { for j in a.entries[i].sets.indices { if (a.entries[i].sets[j].w ?? 0) == 0 { a.entries[i].sets[j].w = 40 }; a.entries[i].sets[j].done = true } }
            s.commit(s.finish(a, now: a.startDate.addingTimeInterval(2700)).workout)
        }
        return s
    }
    let s = CoachTests.trained()
    func coach(_ s: AppState, active: ActiveWorkout? = nil) -> Coach { Coach(s, active: active, today: Self.today, now: Self.now) }
    var routine: Routine { s.routines(on: Self.today)[0] }

    @Test func swapChangesOnlyThatExerciseAndCanBeUndone() throws {
        let from = routine.ex[0], name = ExerciseLibrary().name(from.id)
        let r = coach(s).reply(to: "swap \(name)")
        guard case .changes(let p) = r.card, case .swap(let rid, let old, let new) = p.changes[0] else { Issue.record("no change: \(r.text)"); return }
        #expect(rid == routine.id && old == from.id && new.id != from.id && new.sets == from.sets && (new.weight ?? 0) == 0)
        var t = s
        let undo = try t.apply(p)
        #expect(t.routine(rid)!.ex[0].id == new.id && t.routine(rid)!.ex.dropFirst().elementsEqual(routine.ex.dropFirst()) && t.workouts == s.workouts)
        // The card is stale once used, and says so instead of doing something else.
        #expect(t.problem(p) != nil)
        // Undoing never throws away something changed since.
        var edited = t; edited.routines[edited.routines.firstIndex { $0.id == rid }!].name = "Mine"
        #expect(!edited.canRevert(undo)); let kept = edited; edited.revert(undo); #expect(edited == kept)
        t.revert(undo)
        #expect(t == s)
    }
    @Test func aNamedReplacementIsUsed() {
        let from = ExerciseLibrary().name(routine.ex[0].id)
        let r = coach(s).reply(to: "swap \(from) for push ups")
        guard case .changes(let p) = r.card, case .swap(_, _, let new) = p.changes[0] else { Issue.record("no change: \(r.text)"); return }
        #expect(new.id == ImportNames.hevy("push up"))
    }
    @Test func shorterTodayFitsAndLeavesThePlanAlone() {
        for m in [15, 20, 30] {
            guard case .session(let q) = coach(s).reply(to: "i only have \(m) minutes today").card else { Issue.record("no session"); continue }
            #expect(q.minutes <= m + 2 && q.ex[0].id == routine.ex[0].id)
        }
    }
    @Test func oneOffWorkoutUsesOnlyWhatIsAllowed() {
        guard case .session(let q) = coach(s).reply(to: "give me a 30 minute chest and back workout with dumbbells").card else { Issue.record("no session"); return }
        #expect(q.minutes <= 30 && q.ex.allSatisfy { ["dumbbell", "body weight"].contains(ExerciseLibrary()[$0.id]!.eq) })
        guard case .session(let b) = coach(s).reply(to: "20 min full body workout no equipment").card else { Issue.record("no session"); return }
        #expect(b.minutes <= 20 && b.ex.allSatisfy { ExerciseLibrary()[$0.id]!.eq == "body weight" })
    }
    @Test func movingFindsAFreeDay() throws {
        guard case .changes(let p) = coach(s).reply(to: "move today to tomorrow").card else { Issue.record("no change"); return }
        var t = s; let undo = try t.apply(p)
        #expect(t.routines(on: Self.today).isEmpty)
        let moved = (1...6).first { t.dayPlan[Self.today.adding($0).iso] == routine.id }!
        #expect(s.routines(on: Self.today.adding(moved)).isEmpty)
        t.revert(undo); #expect(t == s)
    }
    @Test func aRunningWorkoutIsChangedInPlaceUntilSetsAreLogged() {
        var a = s.session(routineIds: [routine.id], day: Self.today)
        let id = a.entries[0].exercise
        guard case .changes(let p) = coach(s, active: a).reply(to: "swap this exercise").card, case .swapNow(let from, _) = p.changes[0] else { Issue.record("no change"); return }
        #expect(from == id)
        a.entries[0].sets[0].done = true
        #expect(coach(s, active: a).reply(to: "swap this exercise").card == nil)
        #expect(s.problem(p, active: nil) != nil)
    }
    @Test func newPlanFollowsTheRequestAndDiffersFromTheCurrentOne() {
        guard case .plan(let p, let profile) = coach(s).reply(to: "make me a new plan 3 days a week 30 minutes").card else { Issue.record("no plan"); return }
        #expect(p.schedule.count == 3 && p.minutes <= 30 && profile.daysPerWeek == 3)
        guard case .plan(let q, _) = coach(s).reply(to: "i want a different plan").card else { Issue.record("no plan"); return }
        #expect(!s.routines.contains { $0.gen == q.id })
    }
    @Test func everyNicknameNamesAnExercise() {
        for (k, v) in CoachReader.nick where ImportNames.hevy(v) == nil && ImportNames.match(v) == nil { Issue.record("\(k) → \(v) is not in the library") }
    }
    @Test func theModelOnlyDecidesWhatTheRulesLeaveOpen() {
        let c = coach(s)
        // Danger is decided by fixed rules, whatever the model says.
        #expect(c.reply(to: "i get chest pain when i bench", model: .intent(.swap)).safety == .emergency)
        // Sure messages keep their meaning; a health hint adds a warning and never removes one.
        if case .plan = c.reply(to: "skip today", model: .intent(.plan)).card { Issue.record("the model overruled a clear message") }
        #expect(c.reply(to: "skip today", model: .health).text.contains("doctor"))
        #expect(c.reply(to: "blorp the fnord", model: .health).safety == .medical)
        #expect(c.reply(to: "blorp the fnord", model: .intent(.progress)).text == c.reply(to: "how am i doing").text)
        #expect(c.reply(to: "blorp the fnord").text == c.help().text)
    }
    @Test func anEmptyAppAnswersEverything() {
        for c in CoachEvaluationTests.cases { #expect(!coach(AppState()).reply(to: c.q).text.isEmpty) }
    }
    @Test func answersSurviveSaving() throws {
        let r = coach(s).reply(to: "make me a new plan")
        #expect(try JSONDecoder().decode(CoachReply.self, from: JSONEncoder().encode(r)) == r)
    }
}

/// Prints answers to read by eye: COACH_PEEK=1 swift test --filter CoachPeek
@Suite(.enabled(if: ProcessInfo.processInfo.environment["COACH_PEEK"] != nil))
struct CoachPeek {
    @Test func peek() {
        let s = CoachTests.trained(), c = Coach(s, today: CoachTests.today, now: CoachTests.now)
        for q in ["i only have 20 minutes", "swap \(ExerciseLibrary().name(s.routines(on: CoachTests.today)[0].ex[1].id))", "what is recovered?", "how am i doing", "how is my bench doing", "why this weight?", "chest and back 30 min dumbbells", "20 minute abs workout", "move today to tomorrow", "new plan 3 days", "how do i do a deadlift", "my knee hurts when i squat", "how long should i rest", "whats the weather"] {
            let r = c.reply(to: q)
            var card = ""
            if case .session(let p) = r.card { card = p.name + ": " + p.ex.map { "\(ExerciseLibrary().name($0.id)) \($0.sets ?? 0)×\($0.reps ?? $0.sec ?? 0)" }.joined(separator: ", ") }
            if case .changes(let p) = r.card { card = "\(p.title) \(p.changes)" }
            print("  Q \(q)\n  A \(r.text)\n    [\(card)] → \(r.suggestions)")
        }
    }
}
