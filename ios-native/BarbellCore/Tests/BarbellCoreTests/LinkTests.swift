import Foundation
import Testing
@testable import BarbellCore

struct LinkTests {
    private func link(_ s: String) -> StartLink? { URL(string: s).flatMap(StartLink.init) }

    @Test func readsAStartLink() {
        let full = link("barbell-workout://start?from=calbuddy&request=6F1C2A9E-1B7D-4B0B-9C55-0A7D7B1E2F30")
        #expect(full?.app == .calbuddy && full?.request == "6F1C2A9E-1B7D-4B0B-9C55-0A7D7B1E2F30")
        #expect(link("barbell-workout://start") != nil, "both parameters are optional")
        #expect(link("BARBELL-WORKOUT://start/?from=calbuddy")?.app == .calbuddy)
        #expect(link("barbell-workout://start?from=calbuddy&later=1")?.app == .calbuddy, "a parameter from a newer caller is passed over")
    }
    @Test(arguments: [
        "barbell-workout:", "barbell-workout:start", "barbell-workout://", "barbell-workout://stop", "barbell-workout://start/now", "barbell-workout://start#x",
        "barbell-workout://me@start", "barbell-workout://start:80", "https://start?from=calbuddy", "barbell://start",
        "barbell-workout://start?from=somebody", "barbell-workout://start?from=CalBuddy", "barbell-workout://start?from", "barbell-workout://start?from=",
        "barbell-workout://start?request=1", "barbell-workout://start?from=calbuddy&request=", "barbell-workout://start?from=calbuddy&request",
        "barbell-workout://start?from=calbuddy&request=a%20b", "barbell-workout://start?from=calbuddy&request=%0A1", "barbell-workout://start?from=calbuddy&request=1%0A", "barbell-workout://start?from=calbuddy&request=caf%C3%A9",
        "barbell-workout://start?from=calbuddy&request=1&request=2", "barbell-workout://start?from=calbuddy&from=calbuddy",
        "barbell-workout://start?from=calbuddy&request=" + String(repeating: "a", count: 65),
    ]) func refusesEverythingElse(_ s: String) { #expect(link(s) == nil) }

    // MARK: What goes back

    private func workout(_ sets: [WorkoutSet], target: ExerciseConfig? = nil, exercise: String? = nil, state: AppState = AppState()) throws -> [String: JSONValue] {
        let id = try exercise ?? #require(state.library.all.first { !state.library.isAssisted($0.id) && !$0.isCardio }?.id)
        var a = ActiveWorkout(id: "w1", d: "2026-12-25", start: 1_798_192_800_000, name: "Secret name", bw: 81, entries: [Entry(exercise: id, sets: sets, target: target)])
        a.note = "private"; a.entries[0].note = "private"
        a.origin = WorkoutOrigin(app: .calbuddy, request: "r1", workout: a.id)
        return try payload(state.returnURL(state.finish(a, now: Date(timeIntervalSince1970: 1_798_195_500)).workout))
    }
    private func payload(_ url: URL?) throws -> [String: JSONValue] {
        let url = try #require(url), c = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(c.scheme == "calbuddy-workout" && c.host == "finished" && c.queryItems?.map(\.name) == ["workout"])
        var text = try #require(c.queryItems?.first?.value).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while text.count % 4 != 0 { text += "=" }
        let data = try #require(Data(base64Encoded: text))
        return try #require(try JSONDecoder().decode(JSONValue.self, from: data).object)
    }
    private func sets(_ p: [String: JSONValue]) -> [[String: JSONValue]] { p["sets"]?.array?.compactMap(\.object) ?? [] }

    @Test func sendsTimesTypeSetsAndNothingElse() throws {
        var warm = WorkoutSet(w: 20, r: 10, done: true); warm.warmup = true
        let p = try workout([warm, WorkoutSet(w: 62.5, r: 8, done: true), WorkoutSet(w: 62.5, r: 8)])
        #expect(Set(p.keys) == ["v", "id", "request", "type", "start", "end", "sets"])
        #expect(p["v"] == .number(1) && p["id"] == .string("w1") && p["request"] == .string("r1") && p["type"] == .string("strength"))
        #expect(p["start"] == .string("2026-12-25T10:00:00Z") && p["end"] == .string("2026-12-25T10:45:00Z"))
        #expect(sets(p).count == 1, "neither a warm-up nor a set that was not done")
        #expect(Set(sets(p)[0].keys) == ["exercise", "reps", "kg"] && sets(p)[0]["reps"] == .number(8) && sets(p)[0]["kg"] == .number(62.5))
    }
    @Test func poundsGoOutAsKilograms() throws {
        var s = AppState(); s.unit = "lb"
        #expect(try sets(workout([WorkoutSet(w: 135, r: 5, done: true)], state: s))[0]["kg"] == .number(61.23))
    }
    @Test func aOneSidedSetCountsTheArmsThatWereDone() throws {
        var s = WorkoutSet(w: 10, r: 20).split()
        s.edit(.left) { $0.done = true; $0.r = 9; $0.w = 12 }
        let one = try sets(workout([s]))
        #expect(one.count == 1 && one[0]["reps"] == .number(9) && one[0]["kg"] == .number(12))
        s.edit(.right) { $0.done = true; $0.r = 8 }
        #expect(try sets(workout([s]))[0]["reps"] == .number(17))
    }
    @Test func heldAndCardioSetsGiveSeconds() throws {
        var hold = WorkoutSet(sec: 45, done: true); hold.mode = "time"
        var run = WorkoutSet(min: 20, speed: 9, done: true); run.mode = "cardio"
        let mixed = try workout([hold, run])
        #expect(sets(mixed).map { $0["seconds"] } == [.number(45), .number(1200)] && mixed["type"] == .string("strength"))
        #expect(sets(mixed).allSatisfy { $0["reps"] == nil && $0["kg"] == nil })
        #expect(try workout([run])["type"] == .string("other"), "nothing but cardio is not strength")
    }
    @Test func helpFromAMachineIsNotSentAsLoad() throws {
        let s = AppState(), id = try #require(s.library.all.first { s.library.isAssisted($0.id) }?.id)
        let p = try sets(workout([WorkoutSet(w: 30, r: 8, done: true)], exercise: id))
        #expect(p[0]["reps"] == .number(8) && p[0]["kg"] == nil)
    }
    @Test func onlyAWorkoutAnotherAppAskedForCanBeSent() {
        let s = AppState()
        let a = ActiveWorkout(d: "2026-12-25", start: 0, name: "Mine", entries: [Entry(exercise: "x", sets: [WorkoutSet(w: 1, r: 1, done: true)])])
        #expect(s.returnURL(s.finish(a).workout) == nil)
    }
    @Test func theRequestSurvivesTheDiskAndABackup() async throws {
        let d = Disk(), store = d.store(), origin = WorkoutOrigin(app: .calbuddy, request: "r1", workout: "w1")
        var a = ActiveWorkout(id: "w1", d: "2026-12-25", start: 1000, name: "A", entries: [Entry(exercise: "x", sets: [WorkoutSet(w: 1, r: 1, done: true)])]); a.origin = origin
        var s = AppState(); s.commit(s.finish(a).workout)
        try await store.save(s); try await store.save(active: a)
        let l = await d.store().load().snapshot
        #expect(l.active?.origin == origin && l.state.workouts[0].origin == origin)
        #expect(try Backup.read(Backup.data(l)).state.workouts[0].origin == origin)
    }
}
