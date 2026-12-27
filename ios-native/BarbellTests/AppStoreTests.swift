import BarbellCore
import Foundation
import Testing
@testable import Barbell

/// The store against a real folder on disk: what is saved, what comes back, and what never gets lost.
@Suite(.serialized) struct AppStoreTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "store-\(UUID().uuidString)", directoryHint: .isDirectory)

    private func store(legacy: URL? = nil) async -> AppStore {
        let s = AppStore(disk: DiskStore(folder: folder, legacy: legacy)); await s.load(); return s
    }
    /// What is on disk. Rows get a new identity on every launch, so the values are compared as saved.
    private func json(_ a: ActiveWorkout?) throws -> Data { let e = JSONEncoder(); e.outputFormatting = .sortedKeys; return try e.encode(a) }
    private func plan(_ s: AppStore) async throws {
        var p = Profile(); p.goals = ["Muscle Gain"]; p.experience = "Beginner"; p.choose(place: "Gym")
        p.choose(days: 3); p.duration = 45
        let t = try PlanBuilder(library: s.library).build(p).get()
        try await s.adopt(t, profile: p, replaceWeek: true)
    }

    @Test func planSurvivesARestart() async throws {
        let a = await store(); try await plan(a)
        #expect(a.state.routines.count == 3 && a.state.onboarding.complete)
        let b = await store()
        #expect(b.state == a.state)
    }
    @Test func aRunningWorkoutSurvivesARestart() async throws {
        let a = await store(); try await plan(a)
        a.start([a.state.routines[0].id]); a.editSet(entry: 0, set: 0) { $0.w = 42.5 }; a.toggleSet(entry: 0, set: 0)
        #expect(a.active?.rest != nil, "completing a set starts the rest")
        await a.flush()
        let b = await store()
        #expect(try json(b.active) == json(a.active) && b.active?.entries[0].sets[0].done == true && b.active?.entries[0].sets[0].w == 42.5)
    }
    @Test func finishingFilesOnceAndClearsTheSession() async throws {
        let a = await store(); try await plan(a)
        a.start([a.state.routines[0].id]); a.toggleSet(entry: 0, set: 0); await a.finishWorkout()
        #expect(a.active == nil && a.state.workouts.count == 1 && a.summary != nil && !a.isWorkoutOpen)
        await a.flush()
        let b = await store()
        #expect(b.active == nil && b.state.workouts.count == 1)
    }
    /// Killed after the log was written but before the session was cleared.
    @Test func aFiledWorkoutIsNotOfferedAgain() async throws {
        let a = await store(); try await plan(a)
        a.start([a.state.routines[0].id]); a.toggleSet(entry: 0, set: 0); await a.flush()
        let running = a.active
        await a.finishWorkout(); await a.flush(); try await a.disk.save(active: running)
        let b = await store()
        #expect(b.active == nil && b.state.workouts.count == 1)
    }
    @Test func anEmptyWorkoutIsNotLogged() async throws {
        let a = await store(); try await plan(a)
        a.start([a.state.routines[0].id]); await a.finishWorkout()
        #expect(a.active == nil && a.state.workouts.isEmpty && a.summary == nil)
    }
    /// The phone refuses to write: nothing pretends to be saved, and finishing again does not log twice.
    @Test func aFailedSaveIsReportedAndRetried() async throws {
        let a = await store(); try await plan(a)
        a.start([a.state.routines[0].id]); a.toggleSet(entry: 0, set: 0); await a.flush()
        let fm = FileManager.default, aside = folder.deletingLastPathComponent().appending(path: "aside-\(UUID().uuidString)")
        try fm.moveItem(at: folder, to: aside); try Data("x".utf8).write(to: folder)
        await a.finishWorkout()
        #expect(a.saveFailure != nil && a.active != nil && a.summary == nil)
        try fm.removeItem(at: folder); try fm.moveItem(at: aside, to: folder)
        await a.finishWorkout()
        #expect(a.saveFailure == nil && a.active == nil && a.state.workouts.count == 1)
        let b = await store(); #expect(b.state.workouts.count == 1)
    }
    /// Someone updating from the Capacitor app finds their training, and the old file is left alone.
    @Test func theOldAppsTrainingIsBroughtOver() async throws {
        let source = await store(); try await plan(source)
        source.start([source.state.routines[0].id]); source.toggleSet(entry: 0, set: 0); await source.finishWorkout(); await source.flush()
        let old = FileManager.default.temporaryDirectory.appending(path: "old-\(UUID().uuidString).json"), data = try source.snapshotData()
        try data.write(to: old)
        let fresh = AppStore(disk: DiskStore(folder: folder.appending(path: "new"), legacy: old)); await fresh.load()
        #expect(fresh.origin != .fresh && fresh.state.workouts.count == 1 && fresh.state.routines.count == 3)
        #expect(try Data(contentsOf: old) == data)
    }
    @Test func importReplacesEverythingAndKeepsACopy() async throws {
        let a = await store(); try await plan(a); let backup = try a.snapshotData()
        a.update { $0.workouts = []; $0.routines = [] }
        try await a.replace(with: Backup.read(backup), keepingCopy: "import")
        #expect(a.state.routines.count == 3)
        await a.flush(); let b = await store(); #expect(b.state.routines.count == 3)
    }
    @Test func erasingLeavesNothing() async throws {
        let a = await store(); try await plan(a); try await a.eraseEverything()
        #expect(a.state.routines.isEmpty)
        let b = await store(); #expect(b.origin == .fresh && b.state.routines.isEmpty)
        let left = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        #expect(left.isEmpty, "\(left)")
    }
    @Test func unticksASetWithoutLosingItsNumbers() async throws {
        let a = await store(); try await plan(a); a.start([a.state.routines[0].id])
        a.editSet(entry: 0, set: 0) { $0.w = 30 }; a.toggleSet(entry: 0, set: 0); a.toggleSet(entry: 0, set: 0)
        #expect(a.active?.entries[0].sets[0].done == false && a.active?.entries[0].sets[0].w == 30)
    }

    @Test func theRestAlertFollowsTheSoundSwitch() {
        #expect(RestAlerts.restContent(next: "Squat", sound: true).sound != nil)
        #expect(RestAlerts.restContent(next: "Squat", sound: false).sound == nil)
    }
    @Test func licencesShipWithTheirFullText() {
        let text = LegalPage.licences.items.map { $0.1 }.joined()
        #expect(text.contains("Permission is hereby granted, free of charge")); #expect(text.contains("THE SOFTWARE IS PROVIDED")); #expect(text.contains("SIL OPEN FONT LICENSE Version 1.1"))
    }
}
