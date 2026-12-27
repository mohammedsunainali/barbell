import Foundation
import Testing
@testable import BarbellCore

/// Compared with what the web importer makes of the same files and names.
struct ImportTests {
    struct Fixture: Decodable {
        struct File: Decodable {
            struct W: Decodable { let d: String, start: Double, end: Double, name: String, vol: Double, entries: [E] }
            struct E: Decodable { let id: String, topW: Double?, sets: [S] }
            struct S: Decodable, Equatable { let w: Double?, r: Double?, min: Double?, speed: Double?, rpe: Double?, rir: Double?, warm: Bool }
            let name: String, unit: String, text: String, error: String?, kind: String?, source: String?, sets: Int?, skipped: Int?, warmups: Int?, matched: Int?, converted: Bool, custom: [[String]], weights: [[JSONValue]], workouts: [W]
        }
        let files: [File], names: [[String]], dates: [[JSONValue]]
    }
    static let fixture = try! JSONDecoder().decode(Fixture.self, from: Data(contentsOf: Bundle.module.url(forResource: "import", withExtension: "json", subdirectory: "Fixtures")!))
    static let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = .gmt; return c }()

    @Test func files() throws {
        for f in Self.fixture.files {
            guard f.error == nil else { #expect(throws: BackupError.self, "\(f.name)") { try CSVImport.read(f.text, unit: f.unit, calendar: Self.utc) }; continue }
            let r = try CSVImport.read(f.text, unit: f.unit, calendar: Self.utc)
            #expect(r.bodyweight.map { [.string($0.d), .number($0.w)] } == f.weights, "\(f.name)"); #expect(r.converted == f.converted, "\(f.name)")
            guard f.kind == "workouts" else { continue }
            #expect(r.source == f.source); #expect(r.sets == f.sets); #expect(r.skipped == f.skipped); #expect(r.warmups == f.warmups); #expect(r.matched == f.matched)
            #expect(r.customEx.map { [$0.n, $0.bp] } == f.custom)
            let own = Dictionary(uniqueKeysWithValues: r.customEx.map { ($0.id, "*" + $0.n) })
            #expect(r.workouts.count == f.workouts.count)
            for (a, b) in zip(r.workouts, f.workouts) {
                #expect(a.d == b.d && a.start == b.start && a.end == b.end && a.name == b.name && a.vol == b.vol, "\(f.name) \(a.d)")
                #expect(a.entries.map { own[$0.exercise] ?? $0.exercise } == b.entries.map(\.id)); #expect(a.entries.map(\.topW) == b.entries.map(\.topW))
                #expect(a.entries.map { $0.sets.map { Fixture.File.S(w: $0.w, r: $0.r, min: $0.min, speed: $0.speed, rpe: $0.rpe, rir: $0.rir, warm: $0.isWarmup) } } == b.entries.map(\.sets))
            }
        }
    }
    @Test func names() {
        for n in Self.fixture.names { #expect([ImportNames.match(n[0]) ?? "", ImportNames.hevy(n[0]) ?? "", ImportNames.bodyPart(n[0]) ?? ""] == Array(n[1...]), "\(n[0])") }
    }
    @Test func dates() {
        for d in Self.fixture.dates { let w = CSVImport.when(d[0].string!); #expect(w?.d ?? "" == d[1].string!); #expect(w?.t.map { $0 * 1000 } ?? -1 == d[2].number!, "\(d[0].string!)") }
    }
    @Test func importingTwiceAddsNothing() throws {
        var s = AppState(); let f = Self.fixture.files[0]
        #expect(s.merge(try CSVImport.read(f.text, unit: "kg")).added == 2)
        let again = s.merge(try CSVImport.read(f.text, unit: "kg"))
        #expect(again.added == 0 && again.skipped == 2 && s.workouts.count == 2 && s.customEx.count == 2); #expect(s.exWeights["0025"]?.w == 62.5)
    }
    @Test func aDeletedOwnExerciseStaysReadableInHistory() throws {
        var s = AppState(); s.merge(try CSVImport.read(Self.fixture.files[0].text, unit: "kg"))
        let own = s.customEx[0]; s.routines = [Routine(id: "r", name: "R", ex: [ExerciseConfig(id: own.id)])]
        s.removeCustomExercise(own)
        #expect(!s.customEx.contains { $0.id == own.id } && s.routines[0].ex.isEmpty)
        let e = s.workouts[0].entries.first { $0.exercise == own.id }!
        #expect(s.library.name(e.exercise, entry: e) == "Grip Trainer")
        // Correcting that workout later keeps the name and the muscles.
        let w = s.workouts.first { $0.entries.contains { $0.exercise == own.id } }!
        var a = ActiveWorkout(d: w.d, start: w.time, routineIds: [], name: "Workout", entries: w.entries)
        a.backfill = Backfill(durationMin: 30, replaceId: w.id)
        for i in a.entries.indices { a.entries[i].sets[0].done = true }
        let kept = s.finish(a).workout.entries.first { $0.exercise == own.id }!
        #expect(s.library.name(own.id, entry: kept) == "Grip Trainer"); #expect(kept.muscleSnapshot == e.muscleSnapshot && kept.muscleSnapshot != nil)
    }
    @Test func theLibraryFollowsTheEquipmentAnswers() {
        var p = Profile(); p.choose(place: "Home"); p.equipment = ["dumbbell"]
        var s = AppState(); let bench = s.library["0025"]!
        s.applyEquipment(p); #expect(s.equipFilterOn && !s.available(bench))
        s.equipFilterOn = false; s.applyEquipment(p); #expect(!s.equipFilterOn, "the same answers do not undo the person's choice")
        p.choose(place: "Gym"); s.applyEquipment(p); #expect(!s.equipFilterOn && s.available(bench))
        p.choose(place: "Outdoors"); s.applyEquipment(p); #expect(s.equipFilterOn && !s.available(bench))
        var skipped = AppState(); skipped.applyEquipment(Profile()); #expect(!skipped.equipFilterOn, "nothing answered, nothing hidden")
    }
    @Test func similarExercisesTrainTheSameMuscle() {
        var s = AppState(); let lib = s.library
        for id in ["0025", "0043", "2330", "0294"] {
            let list = lib.similar(to: id, in: s)
            #expect(list.count > 3); #expect(list.allSatisfy { e in lib[id]!.primaryMuscles.contains { e.muscles[$0] == 1 } })
        }
        var home = Profile(); home.choose(place: "Home"); home.equipment = ["dumbbell"]
        s.applyEquipment(home); #expect(s.equipFilterOn)
        #expect(lib.similar(to: "0025", in: s).allSatisfy { s.available($0) }); #expect(!lib.similar(to: "0025", in: s).isEmpty)
    }
    @Test func starterPlansUseRealExercises() {
        for p in StarterPlan.all { var s = AppState(); s.apply(p, replaceWeek: false); #expect(s.week.count == p.days); #expect(s.routines.allSatisfy { $0.ex.allSatisfy { s.library[$0.id] != nil } }) }
    }
}
