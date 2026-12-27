import ActivityKit
import AppIntents
import Foundation

/// What the Lock Screen and the Dynamic Island show during a workout.
nonisolated struct WorkoutActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var exercise: String
        /// "Set 2 of 4"
        var set: String
        /// "62.5 kg × 5", empty when there is nothing planned.
        var target: String
        var restStarted: Date?, restEnds: Date?
        var done: Int, total: Int
        /// Orders updates: an older one that arrives late is ignored.
        var revision: Int
        var isFinished: Bool { done >= total && total > 0 }
        func isResting(at now: Date) -> Bool { restEnds.map { $0 > now } ?? false }
    }
    var workoutID: String
    var name: String
    var started: Date
}

/// Buttons in the Live Activity run inside the app's process. The app hands over what to do; the
/// widget only knows the names.
nonisolated enum WorkoutCommand: String, Sendable { case completeSet, skipRest, addRest }

@MainActor enum WorkoutCommands { static var run: (@MainActor @Sendable (WorkoutCommand) async -> Void)? }

struct CompleteSetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Complete set"
    static let description = IntentDescription("Logs the current set as planned and starts the rest.")
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult { await WorkoutCommands.run?(.completeSet); return .result() }
}
struct SkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip rest"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult { await WorkoutCommands.run?(.skipRest); return .result() }
}
struct AddRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Add 15 seconds of rest"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult { await WorkoutCommands.run?(.addRest); return .result() }
}
