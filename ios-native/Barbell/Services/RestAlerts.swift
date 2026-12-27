import BarbellCore
import Foundation
import UserNotifications

/// Local notifications: the end of a rest while the phone is away, and training-day reminders.
/// Permission is asked for only when the person turns one of them on.
final class RestAlerts: NSObject, UNUserNotificationCenterDelegate {
    private static let rest = "rest", reminder = "day-"
    private var center: UNUserNotificationCenter { .current() }

    func activate() { center.delegate = self }
    func isAllowed() async -> Bool { [.authorized, .provisional, .ephemeral].contains(await center.notificationSettings().authorizationStatus) }
    func isUndecided() async -> Bool { await center.notificationSettings().authorizationStatus == .notDetermined }
    func ask() async -> Bool { (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false }

    func scheduleRest(_ r: RestTimer, next: String?, sound: Bool) {
        let left = r.endsAt.timeIntervalSinceNow
        guard left > 1 else { cancelRest(); return }
        center.add(UNNotificationRequest(identifier: Self.rest, content: Self.restContent(next: next, sound: sound), trigger: UNTimeIntervalNotificationTrigger(timeInterval: left, repeats: false)))
    }
    static func restContent(next: String?, sound: Bool) -> UNNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = "Rest is over"; c.body = next.map { "Next: \($0)" } ?? "Time for your next set."
        c.sound = sound ? .default : nil; c.interruptionLevel = .timeSensitive; c.threadIdentifier = rest
        return c
    }
    func cancelRest() {
        center.removePendingNotificationRequests(withIdentifiers: [Self.rest]); center.removeDeliveredNotifications(withIdentifiers: [Self.rest])
    }

    /// One reminder per training day for the next two weeks, rebuilt whenever the plan changes.
    func syncReminders(_ s: AppState, today: Day = .today) async {
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.reminder) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard s.reminder.on, await isAllowed() else { return }
        for (day, text) in Self.reminders(s, today: today) {
            let time = s.reminder.time.split(separator: ":").compactMap { Int($0) }, p = day.parts
            let when = DateComponents(year: p.year, month: p.month, day: p.day, hour: time.first ?? 8, minute: time.count > 1 ? time[1] : 0)
            let c = UNMutableNotificationContent()
            c.title = "Training day"; c.body = text; c.sound = .default
            try? await center.add(UNNotificationRequest(identifier: Self.reminder + day.iso, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
    static func reminders(_ s: AppState, today: Day) -> [(Day, String)] {
        (0..<14).compactMap { i in
            let day = today.adding(i), list = s.routines(on: day).filter { !$0.ex.isEmpty }
            guard !list.isEmpty, !s.workouts.contains(where: { $0.d == day.iso }) else { return nil }
            return (day, "\(AppState.sessionName(list.map(\.name)) ?? "Your workout") is planned today, about \(s.minutes(list)) minutes.")
        }
    }

    // The app shows the countdown itself while it is open.
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { n.request.identifier == "rest" ? [] : [.banner, .sound] }
}
