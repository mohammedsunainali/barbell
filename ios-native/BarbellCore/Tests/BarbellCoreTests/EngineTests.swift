import Foundation
import Testing
@testable import BarbellCore

struct EngineTests {
    let bench = "0025", curl = "0294", pushup = "0662"
    func state() -> AppState {
        var s = AppState()
        s.routines = [Routine(id: "a", name: "A", ex: [ExerciseConfig(id: bench, sets: 3, reps: 5, weight: 60, mode: .reps), ExerciseConfig(id: curl, sets: 2, reps: 10, weight: 10, mode: .reps)])]
        return s
    }
    func train(_ s: inout AppState, _ day: String, weight: Double? = nil, done: Bool = true) -> FinishedWorkout {
        var a = s.session(routineIds: ["a"], day: Day(day)!, start: Day(day)!.noon)
        for i in a.entries.indices { for j in a.entries[i].sets.indices { a.entries[i].sets[j].done = done; if let weight, i == 0 { a.entries[i].sets[j].w = weight } } }
        let f = s.finish(a, now: Day(day)!.noon.addingTimeInterval(3600))
        s.commit(f.workout)
        return f
    }

    @Test func weightGoesUpAfterACleanSession() {
        var s = state()
        let first = train(&s, "2026-12-01")
        #expect(first.weightRecords == [bench, curl]); #expect(first.workout.vol! == 60.0 * 15 + 200); #expect(first.workout.duration == 3600)
        let a = s.session(routineIds: ["a"], day: Day("2026-12-03")!)
        #expect(a.entries[0].sets.allSatisfy { $0.w == 62.5 && !$0.done })
        #expect(a.entries[0].plan?.reason == "Every rep last time — 2.5 kg more.")
    }
    @Test func committingTwiceDoesNotDuplicate() {
        var s = state(); let f = train(&s, "2026-12-01")
        s.commit(f.workout); s.commit(f.workout)
        #expect(s.workouts.count == 1)
    }
    @Test func aPastWorkoutGoesToItsDateAndClaimsNoRecords() {
        var s = state(); _ = train(&s, "2026-12-01"); _ = train(&s, "2026-12-10")
        var a = s.session(routineIds: ["a"], day: Day("2026-12-05")!, start: Day("2026-12-05")!.noon)
        a.backfill = Backfill(durationMin: 45)
        a.entries[0].sets[0].w = 200; a.entries[0].sets[0].done = true
        let f = s.finish(a)
        #expect(f.weightRecords.isEmpty); #expect(f.workout.duration == 2700)
        s.commit(f.workout, backfill: a.backfill)
        #expect(s.workouts.map(\.d) == ["2026-12-01", "2026-12-05", "2026-12-10"]); #expect(s.exWeights[bench]!.w < 200)
    }
    @Test func exercisesWithNothingDoneAreLeftOut() {
        let s = state(); var a = s.session(routineIds: ["a"])
        a.entries[1].sets[0].done = true
        #expect(s.finish(a).workout.entries.map(\.exercise) == [curl])
    }
    @Test func aBetterEstimateIsReportedApartFromAHeavierSet() {
        var s = state(); _ = train(&s, "2026-12-01")
        var a = s.session(routineIds: ["a"], day: Day("2026-12-02")!)
        for i in a.entries[0].sets.indices { a.entries[0].sets[i].w = 60; a.entries[0].sets[i].r = 8; a.entries[0].sets[i].done = true }
        let f = s.finish(a)
        #expect(f.weightRecords.isEmpty); #expect(f.estimateRecords.map(\.id) == [bench])
    }

    @Test func restRules() {
        var a = state().session(routineIds: ["a"])
        a.entries[0].sets[0].done = true
        #expect(SessionFlow.afterSet(a.entries, entry: 0, set: 0, standard: 90) == (90, .stay))
        for j in a.entries[0].sets.indices { a.entries[0].sets[j].done = true }
        #expect(SessionFlow.afterSet(a.entries, entry: 0, set: 2, standard: 90) == (90, .go(1)))
        a.entries[1].target?.restSec = 30; a.entries[1].sets[0].done = true
        #expect(SessionFlow.afterSet(a.entries, entry: 1, set: 0, standard: 90) == (30, .stay))
        a.entries[1].sets[1].done = true
        #expect(SessionFlow.afterSet(a.entries, entry: 1, set: 1, standard: 90) == (0, .workoutDone))
    }
    @Test func supersetsRestAfterTheRound() {
        var a = state().session(routineIds: ["a"])
        a.entries[0].sg = "g"; a.entries[1].sg = "g"; a.entries[0].sets[0].done = true
        #expect(SessionFlow.afterSet(a.entries, entry: 0, set: 0, standard: 60) == (0, .go(1)))
        a.entries[1].sets[0].done = true
        #expect(SessionFlow.afterSet(a.entries, entry: 1, set: 0, standard: 60) == (60, .go(0)))
    }
    @Test func groupsCanBeLinkedCutAndMoved() {
        var g = SessionFlow.linked([nil, nil, nil, nil], above: 1)
        g = SessionFlow.linked(g, above: 2)
        #expect(SessionFlow.units(g) == [[0, 1, 2], [3]])
        #expect(SessionFlow.moved(g, 1, up: false) == [3, 0, 1, 2]); #expect(SessionFlow.moved(g, 0, up: true) == nil)
        #expect(SessionFlow.units(SessionFlow.unlinked(g, 1)) == [[0], [1], [2], [3]])
        g = SessionFlow.linked(g, above: 3)
        #expect(SessionFlow.units(SessionFlow.unlinked(g, 0)) == [[0], [1, 2, 3]], "the rest stays one group")
    }
    @Test func swappingNeverRelabelsLoggedSets() {
        let s = state(); var a = s.session(routineIds: ["a"])
        a.swap(at: 0, with: s.freestyleEntry(pushup))
        #expect(a.entries.map(\.exercise) == [pushup, curl])
        a.entries[0].sets[0].done = true
        a.swap(at: 0, with: s.freestyleEntry(bench))
        #expect(a.entries.map(\.exercise) == [pushup, bench, curl]); #expect(a.entries[0].sets[0].done)
        a.remove(at: 0); #expect(a.entries.count == 2)
    }

    @Test func extrasOnASet() {
        var s = WorkoutSet(w: 100, r: 10)
        s.addDrop(); s.addDrop(); #expect(s.dropList.map(\.w) == [80, 64])
        s.done = true; #expect(s.volume == 1000 + 800 + 640)
        s.removeLastExtra(); s.removeLastExtra(); #expect(s.kind == .straight && s.drops == nil)
        s.addBurst(restSec: 15); #expect(s.r == 15); s.removeLastExtra(); #expect(s.r == 10)
        var two = WorkoutSet(w: 20, r: 16).split()
        two.edit(.right) { $0.r = 6; $0.done = true }
        #expect(two.r == 14 && !two.done && two.volume == 120 && two.doneUnits == 1)
        two.addDrop(); #expect(two.sides?.L.drops?.count == 1 && two.kind == .dropset)
    }
    @Test(arguments: [EffortScale.rir, .rpe]) func effortOnAOneSidedSetSurvivesTickingTheSides(_ scale: EffortScale) {
        var s = WorkoutSet(w: 20, r: 16).split()
        func value(_ s: WorkoutSet) -> Double? { scale == .rir ? s.rir : s.rpe }
        s.rate(scale, 7); #expect(value(s) == 7)
        s.edit(.left) { $0.done = true }; #expect(value(s) == 7)
        s.edit(.right) { $0.done = true }; #expect(value(s) == 7 && s.done)
        s.rate(scale == .rir ? .rpe : .rir, 8); #expect(value(s) == nil, "one scale at a time")
        s.rate(scale, nil); #expect(s.rir == nil && s.rpe == nil)
        var plain = WorkoutSet(w: 20, r: 8); plain.rate(scale, 7); #expect(value(plain) == 7)
    }
    @Test func aWorkoutMovesOnlyToAFreeDay() {
        let day = Day("2026-12-21")!   // a Monday
        var s = AppState(); s.routines = [Routine(id: "a", name: "A"), Routine(id: "b", name: "B")]
        s.week = [1: ["a"], 2: ["b"]]
        #expect(s.nextFreeDay(after: day) == day.adding(2), "Tuesday already has B")
        s.dayPlan[day.adding(1).iso] = "rest"; #expect(s.nextFreeDay(after: day) == day.adding(1))
        s.dayPlan = [:]; s.week = Dictionary(uniqueKeysWithValues: (0...6).map { ($0, ["a"]) }); #expect(s.nextFreeDay(after: day) == nil)
    }
    @Test func effortStepsFromEmpty() {
        #expect(EffortScale.rir.step(nil, up: true) == 0); #expect(EffortScale.rir.step(nil, up: false) == nil)
        #expect(EffortScale.rir.step(0, up: false) == nil); #expect(EffortScale.rpe.step(10, up: true) == 10)
    }

    @Test func search() {
        let lib = ExerciseLibrary(custom: [Exercise(id: "c1", n: "Dad's bench", bp: "chest", eq: "barbell")])
        #expect(lib.search("press bench barbell").contains { $0.id == bench }); #expect(lib.search("bench").contains { $0.id == "c1" })
        #expect(lib.search("bnech press").contains { $0.id == bench }, "a typo still finds it")
        #expect(!lib.search("squat").contains { $0.n == "all fours squad stretch" }, "a correct word stays exact")
        #expect(lib.search("zzzzz").isEmpty); #expect(lib.search("").count == 1325)
        #expect(lib.search("DÉADLIFT").count == lib.search("deadlift").count)
    }
    @Test func theLibraryIsComplete() {
        #expect(ExerciseLibrary.builtIn.count == 1324)
        let lib = ExerciseLibrary()
        #expect(ExerciseLibrary.builtIn.allSatisfy { !lib.steps(for: $0.id).isEmpty }); #expect(PlanPool.ids.allSatisfy { lib[$0] != nil })
        for who in ["male", "female"] {
            let b = BodyOutline.of(who)!
            for side in [b.front, b.back] { for s in side.shapes { #expect(!s.commands.isEmpty && s.commands.allSatisfy { $0.count > 2 && $0.first != .close }, "\(who) \(s.name)") } }
            #expect(Set((b.front.shapes + b.back.shapes).compactMap(\.muscle)).isSuperset(of: Set(Muscle.allCases).subtracting([.serratus, .hipFlexors])))
        }
    }
    @Test func plates() {
        #expect(ExerciseLibrary.perSide(total: 100, bar: 20) == 40); #expect(ExerciseLibrary.perSide(total: 20, bar: 20) == nil)
        #expect(ExerciseLibrary.plates(perSide: 41.25, unit: "kg").plates == [25, 15, 1.25]); #expect(ExerciseLibrary.plates(perSide: 1, unit: "kg").rest == 1)
    }
    @Test func days() {
        for (iso, wd) in [("1970-01-01", 4), ("2024-02-29", 4), ("2026-12-25", 5), ("2000-01-01", 6)] { #expect(Day(iso)!.iso == iso); #expect(Day(iso)!.weekday == wd) }
        #expect(Day("2024-02-28")!.adding(2).iso == "2024-03-01"); #expect(Day("2026-12-27")!.weekStart(1).iso == "2026-12-21"); #expect(Day("nope") == nil)
        #expect(Day(Day("2026-03-29")!.noon) == Day("2026-03-29"))
    }
    @Test func streak() {
        var s = AppState()
        s.workouts = ["2026-12-01", "2026-12-08", "2026-12-17"].map { Workout(d: $0) }
        #expect(s.streakWeeks(today: Day("2026-12-18")!) == 3); #expect(s.streakWeeks(today: Day("2026-12-22")!) == 3); #expect(s.streakWeeks(today: Day("2026-12-29")!) == 0)
    }

    @Test func planSavingIsSafe() throws {
        var s = state(); s.week = [1: ["a"]]
        var p = Profile(); p.goals = ["Muscle Gain"]; p.choose(place: "Gym"); p.choose(days: 3); p.duration = 45
        let plan = try PlanBuilder().build(p).get()
        #expect(s.conflicts(plan) == [1])
        try s.apply(plan); try s.apply(plan)
        #expect(s.routines.count == 4); #expect(s.week[1] == ["a"]); #expect(s.week[3]?.count == 1)
        try s.apply(plan, replaceWeek: true); #expect(s.week[1] != ["a"] && s.routines.count == 4 && s.routines[0].id == "a")
        var broken = plan; broken.sessions[0].ex[0].id = "nope"
        #expect(throws: PlanError.self) { try s.apply(broken) }
    }
    @Test func onboardingRules() {
        var p = Profile()
        for g in PlanChoices.goals { p.toggle(goal: g) }
        #expect(p.goals.count == 3); p.toggle(goal: p.goals[0]); #expect(p.goals.count == 2)
        p.choose(place: "Gym"); #expect(p.equipment?.contains("barbell") == true); p.equipment = ["bench"]; p.choose(place: "Gym"); #expect(p.equipment == ["bench"])
        p.choose(days: 9); #expect(p.weekdays.count == 6)
        #expect(Onboarding.clean(name: "  Sam \n  Lee ") == "Sam Lee"); #expect(Onboarding.next(.plan) == nil && Onboarding.previous(.welcome) == nil && Onboarding.next(.minutes, rebuild: true) == .prefs)
        var s = AppState(); #expect(Onboarding.isNeeded(s)); s.workouts = [Workout(d: "2026-01-01")]; #expect(!Onboarding.isNeeded(s))
        var damaged = OnboardingProgress(); damaged.step = "7"; #expect(Onboarding.resume(damaged) == .welcome)
    }
}
