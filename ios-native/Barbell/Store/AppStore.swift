import BarbellCore
import Foundation
import Observation
import UIKit

/// The app's one source of truth: the profile, the running workout, and getting both onto disk.
@Observable
final class AppStore {
    private(set) var state = AppState()
    private(set) var active: ActiveWorkout?
    /// Rebuilt only when the person's own exercises change.
    private(set) var library = ExerciseLibrary()
    private(set) var isLoaded = false
    private(set) var origin = DiskStore.Origin.fresh
    /// Set when the phone refused to save. The screen says so and offers to try again.
    var saveFailure: String?
    /// The full-screen workout. It can be put away while the session keeps running.
    var isWorkoutOpen = false
    var summary: Summary?
    var tab = AppTab.home

    struct Summary: Identifiable { let id: String; let finished: FinishedWorkout; let day: Int }

    @ObservationIgnored let disk: DiskStore
    @ObservationIgnored let alerts: RestAlerts
    @ObservationIgnored let live: LiveActivityService
    @ObservationIgnored let feedback = Feedback()
    let coach = CoachChat()
    /// A link that came before there was a plan or a choice to do without one. It opens once onboarding is over.
    @ObservationIgnored var waitingLink: StartLink?
    /// Hands a link to iOS; false when no app took it. Tests put their own here.
    @ObservationIgnored var openURL: (URL) async -> Bool = { await UIApplication.shared.open($0) }
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var stateChanged = false
    @ObservationIgnored private var activeChanged = false
    @ObservationIgnored fileprivate var background = UIBackgroundTaskIdentifier.invalid

    init(disk: DiskStore = .standard(), alerts: RestAlerts = RestAlerts(), live: LiveActivityService = LiveActivityService()) {
        self.disk = disk; self.alerts = alerts; self.live = live
    }

    // MARK: Loading and saving

    func load() async {
        if loading == nil {
            loading = Task {
                let l = await disk.load()
                await Task.detached { ExerciseLibrary.warmUp() }.value
                state = l.snapshot.state; library = state.library; origin = l.origin
                // Killed between filing a workout and clearing the session: it is already in the log.
                active = l.snapshot.active.flatMap { a in state.workouts.contains { $0.id == a.id } ? nil : a }
                if active == nil, l.snapshot.active != nil { activeChanged = true; save() }
                feedback.apply(state)
                isLoaded = true
                if let active { live.update(active, state) } else { live.end() }
                Task.detached(priority: .utility) { ExerciseLibrary.warmUpSearch() }
            }
        }
        await loading?.value
    }

    func update(_ change: (inout AppState) -> Void) {
        let own = state.customEx, sound = state.sound
        change(&state)
        if state.sound != sound { scheduleRest() }   // a rest already counting down follows the switch
        if state.customEx != own { library = state.library }
        feedback.apply(state)
        stateChanged = true; save()
    }
    func setActive(_ a: ActiveWorkout?) {
        active = a
        activeChanged = true; save()
        if let a { live.update(a, state) } else { live.end() }
    }
    func updateActive(_ change: (inout ActiveWorkout) -> Void) {
        guard var a = active else { return }
        change(&a); setActive(a)
    }

    /// Writes whatever changed, newest last. Changes made during a write go out in the next round.
    private func save() {
        guard saving == nil else { return }
        saving = Task {
            while stateChanged || activeChanged {
                let (s, a) = (stateChanged, activeChanged)
                stateChanged = false; activeChanged = false
                do {
                    if s { try await disk.save(state) }
                    if a { try await disk.save(active: active) }
                    saveFailure = nil
                } catch {
                    stateChanged = stateChanged || s; activeChanged = activeChanged || a
                    saveFailure = error.localizedDescription
                    break
                }
            }
            saving = nil
        }
    }
    func retrySave() { save() }
    /// Waits until everything is on disk; false when it could not be written.
    @discardableResult func flush() async -> Bool {
        while let s = saving { await s.value }
        if stateChanged || activeChanged { save(); while let s = saving { await s.value } }
        return !stateChanged && !activeChanged
    }

    // MARK: Whole-profile changes

    func replace(with s: Snapshot, keepingCopy reason: String) async throws {
        try await disk.keepCopy(Snapshot(state: state, active: active), reason: reason)
        alerts.cancelRest()
        state = s.state; library = state.library; state.onboarding.complete = true
        stateChanged = true
        setActive(s.active)
        feedback.apply(state)
        guard await flush() else { throw BackupError(message: saveFailure ?? "The phone could not save your training.") }
        await alerts.syncReminders(state)
    }
    func eraseEverything() async throws {
        await flush()
        try await disk.erase()
        alerts.cancelRest(); live.end()
        state = AppState(); active = nil; library = ExerciseLibrary(); isWorkoutOpen = false; summary = nil; tab = .home; origin = .fresh; coach.forget()
        await alerts.syncReminders(state)
    }
    func snapshotData() throws -> Data { try Backup.data(Snapshot(state: state, active: active)) }

    /// Saves a plan and proves it is on the phone before saying so.
    func save(plan: TrainingPlan, replaceWeek: Bool) async throws {
        let before = state
        do { try state.apply(plan, replaceWeek: replaceWeek) } catch { state = before; throw error }
        stateChanged = true; save()
        guard await flush() else { throw BackupError(message: saveFailure ?? "The phone could not save your plan.") }
        let written = await disk.load().snapshot.state
        guard plan.sessions.allSatisfy({ s in written.routine(plan.routineID(s.key))?.ex.count == s.ex.count }) else { throw BackupError(message: "The plan was not saved completely.") }
    }
    /// Saves a plan together with the answers it was made from.
    func adopt(_ plan: TrainingPlan, profile: Profile, replaceWeek: Bool) async throws {
        try await save(plan: plan, replaceWeek: replaceWeek)
        update { $0.personalization = profile; $0.applyEquipment(profile); $0.onboarding.complete = true; $0.onboarding.step = OnboardingStep.plan.rawValue }
        guard await flush() else { throw BackupError(message: saveFailure ?? "The phone could not save your plan.") }
        await alerts.syncReminders(state)
    }
}

enum AppTab: String, Hashable, CaseIterable { case home, plan, train, progress, profile }


extension AppStore {
    /// iOS gives a few seconds after the app leaves the screen. Enough to finish writing.
    func finishSavingInBackground() {
        guard background == .invalid else { return }
        background = UIApplication.shared.beginBackgroundTask { [weak self] in self?.endBackground() }
        Task { await flush(); endBackground() }
    }
    private func endBackground() {
        if background != .invalid { UIApplication.shared.endBackgroundTask(background); background = .invalid }
    }
    /// A rest that ended while the phone was in a pocket is over: no stale countdown.
    func cameBack() {
        if let r = active?.rest, r.endsAt <= Date() { updateActive { $0.rest = nil }; alerts.cancelRest() }
        else if let active { live.update(active, state) }
        Task { await alerts.syncReminders(state) }
    }
}
