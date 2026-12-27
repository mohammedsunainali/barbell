import Foundation
import Testing
@testable import BarbellCore

/// A throwaway folder standing in for the phone.
final class Disk {
    let root = FileManager.default.temporaryDirectory.appending(path: "barbell-test-\(UUID().uuidString)")
    var folder: URL { root.appending(path: "Barbell") }
    var legacy: URL { root.appending(path: "opengym-state.json") }
    init() { try! FileManager.default.createDirectory(at: root, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: root) }
    func store() -> DiskStore { DiskStore(folder: folder, legacy: legacy) }
    func files() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted() }
    func damage(_ name: String) { try! Data("{\"workouts\": [".utf8).write(to: folder.appending(path: name)) }
}

func sample() -> AppState { GoldenTests.cases.first { $0.state.workouts.count > 3 }!.state }

/// Equal as saved. Rows also carry an identity for the screen, which is new on every load.
func same(_ a: AppState, _ b: AppState) -> Bool { GoldenTests.diff(GoldenTests.json(a), GoldenTests.json(b)).isEmpty }

struct StorageTests {
    @Test func firstLaunchIsEmpty() async {
        let d = Disk(), l = await d.store().load()
        #expect(l.origin == .fresh); #expect(l.snapshot.state.workouts.isEmpty); #expect(l.snapshot.active == nil)
    }
    @Test func aSessionSurvivesBeingKilled() async throws {
        let d = Disk(), s = sample(), store = d.store()
        var a = s.session(routineIds: [s.routines[0].id], day: Day("2026-12-24")!)
        a.entries[0].sets[0].done = true
        a.rest = RestTimer(startedAt: Date(timeIntervalSince1970: 1_800_000_000), seconds: 90)
        try await store.save(s); try await store.save(active: a)
        let l = await d.store().load()   // a new process
        #expect(l.origin == .saved); #expect(same(l.snapshot.state, s))
        #expect(GoldenTests.json(l.snapshot.active!) == GoldenTests.json(a))
        #expect(l.snapshot.active?.rest?.total == 90)
        try await store.save(active: nil)
        #expect(await d.store().load().snapshot.active == nil)
    }
    @Test func aDamagedFileFallsBackToTheOneBefore() async throws {
        let d = Disk(), store = d.store()
        let s = sample()
        try await store.save(s)
        var newer = s; newer.unit = "lb"
        try await store.save(newer)
        d.damage("state.json")
        let l = await d.store().load()
        #expect(l.origin == .recovered); #expect(same(l.snapshot.state, s))
        #expect(d.files().contains { $0.hasPrefix("damaged-") }, "the damaged file is kept")
    }
    @Test func aRecoveredSessionIsStillThereNextTime() async throws {
        let d = Disk(), s = sample(), store = d.store()
        let a = s.session(routineIds: [s.routines[0].id])
        var newer = a; newer.entries[0].sets[0].done = true
        try await store.save(s); try await store.save(active: a); try await store.save(active: newer)
        d.damage("active.json")
        for _ in 1...3 { #expect(await d.store().load().snapshot.active?.id == a.id, "opened and closed without a change") }
        try await store.save(active: newer)
        #expect(await d.store().load().snapshot.active?.entries[0].sets[0].done == true)
        try await store.save(active: nil)
        #expect(await d.store().load().snapshot.active == nil, "and ending it still ends it")
    }
    @Test(arguments: [0, 1, 6]) func everyFirstDayOfTheWeekIsKept(_ day: Int) throws {
        var s = AppState(); s.weekStart = day
        #expect(try JSONDecoder().decode(AppState.self, from: JSONEncoder().encode(s)).weekStart == day)
        #expect(try Backup.read(Backup.data(Snapshot(state: s))).state.weekStart == day)
    }
    @Test func whenNothingCanBeReadItSaysSoAndKeepsTheFiles() async throws {
        let d = Disk(), store = d.store()
        try await store.save(sample()); try await store.save(sample())
        d.damage("state.json"); d.damage("state.previous.json")
        #expect(await d.store().load().origin == .damaged)
        #expect(d.files().filter { $0.hasPrefix("damaged-") }.count == 2)
        #expect(await d.store().load().origin == .damaged, "and keeps saying so until something is saved")
    }
    @Test func trainingFromTheOldAppIsTakenOver() async throws {
        let d = Disk(), s = sample()
        let a = s.session(routineIds: [s.routines[0].id])
        let old = try Backup.data(Snapshot(state: s, active: a))
        try old.write(to: d.legacy)
        let l = await d.store().load()
        #expect(l.origin == .migrated); #expect(same(l.snapshot.state, s)); #expect(l.snapshot.active?.id == a.id)
        #expect(try Data(contentsOf: d.legacy) == old, "the old file is not touched")
        #expect(await d.store().load().origin == .saved, "and it happens once")
    }
    @Test func aDamagedOldFileIsKept() async throws {
        let d = Disk()
        try Data("nonsense".utf8).write(to: d.legacy)
        let l = await d.store().load()
        #expect(l.snapshot.state.workouts.isEmpty)
        #expect(d.files().contains("damaged-old-app.json")); #expect(FileManager.default.fileExists(atPath: d.legacy.path))
    }
    @Test func aFailedSaveIsReported() async throws {
        let d = Disk()
        try Data().write(to: d.folder)   // a file where the folder should be
        await #expect(throws: (any Error).self) { try await d.store().save(AppState()) }
    }
    @Test func eraseLeavesNothing() async throws {
        let d = Disk(), store = d.store()
        try Backup.data(Snapshot(state: sample())).write(to: d.legacy)
        _ = await store.load()
        try await store.erase()
        #expect(await d.store().load().origin == .fresh)
    }
}

struct BackupTests {
    @Test func roundTrip() throws {
        for c in GoldenTests.cases.prefix(20) {
            let a = c.state.session(routineIds: c.state.routines.map(\.id))
            let back = try Backup.read(Backup.data(Snapshot(state: c.state, active: a)))
            #expect(same(back.state, c.state)); #expect(back.active?.entries.count == a.entries.count)
        }
    }
    @Test func unknownFieldsAreCarriedAlong() throws {
        let json = #"{"workouts":[],"routines":[],"gymCards":[{"id":"x","value":"123"}],"coach":{"log":[1]},"personalization":{"displayName":"Sam","lifestyle":"desk"}}"#
        let out = try JSONDecoder().decode(JSONValue.self, from: Backup.data(Backup.read(Data(json.utf8)))).object!
        #expect(out["gymCards"]?.array?.count == 1); #expect(out["coach"]?.object?["log"]?.array?.count == 1)
        #expect(out["personalization"]?.object?["lifestyle"] == .string("desk"))
    }
    @Test(arguments: [
        "", "[]", "{}", #"{"workouts":[]}"#, #"{"routines":[]}"#, #"{"workouts":{},"routines":[]}"#, #"{"workouts":[{"entries":[]}],"routines":[]}"#,
        #"{"workouts":[],"routines":[],"bodyweight":[{"w":80}]}"#, #"{"workouts":[],"routines":[],"week":[]}"#, #"{"workouts":[{"d":"2026-13-40","entries":[]}],"routines":[]}"#,
    ]) func wrongFilesAreRefused(_ text: String) { #expect(throws: BackupError.self) { try Backup.read(Data(text.utf8)) } }
    @Test func oldShapesOpen() throws {
        // A weekday that held one routine as plain text, numbers saved as text, nulls everywhere.
        let json = #"{"workouts":[{"d":"2024-01-02","entries":[{"id":"0025","sets":[{"w":"60","r":"8","done":true},null,{"w":null,"r":5}],"target":null}]}],"routines":[{"id":"a","name":"A","ex":[{"id":"0025","sets":"3","reps":8}]}],"week":{"1":"a","2":null},"exWeights":{"0025":60},"active":null,"restSec":null}"#
        let s = try Backup.read(Data(json.utf8)).state
        #expect(s.week == [1: ["a"]]); #expect(s.workouts[0].entries[0].sets.count == 2); #expect(s.workouts[0].volume == 480)
        #expect(s.routines[0].ex[0].sets == 3); #expect(s.exWeights["0025"]?.w == 60); #expect(s.restSec == 90)
    }
}
