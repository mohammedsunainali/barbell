import BarbellCore
import UIKit

/// Workouts another app asked for. See docs/WORKOUT_LINK.md.
extension AppStore {
    /// Opens a link from outside. One that is damaged or unknown changes nothing.
    func open(_ url: URL) async {
        guard let link = StartLink(url) else { return }
        await load()
        if active == nil, Onboarding.isNeeded(state) { waitingLink = link; return }
        follow(link)
    }
    func openWaitingLink() {
        guard let link = waitingLink else { return }
        waitingLink = nil; follow(link)
    }
    private func follow(_ link: StartLink) {
        if isWorkoutOpen, active != nil { return }
        clearSheets()
        if active != nil { isWorkoutOpen = true; return }
        // The same request again, after its workout was finished: that workout, not a second one.
        if let w = state.workout(for: link) {
            summary = Summary(id: w.id, finished: FinishedWorkout(filed: w), day: state.weekProgress(Day(w.d) ?? .today).done)
            return
        }
        let home = state.home(active: false)
        start(home.kind == .planned ? home.routines.map(\.id) : [], for: link)
    }
    /// Only one thing can be in front, so an open sheet would keep the workout from showing.
    private func clearSheets() {
        summary = nil
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes { scene.keyWindow?.rootViewController?.dismiss(animated: false) }
    }

    /// Sends a finished workout to the app that asked for it. It can be sent again; it is the same each time.
    func sendBack(_ w: Workout) async -> Bool {
        guard let url = state.returnURL(w) else { return false }
        return await openURL(url)
    }
}
