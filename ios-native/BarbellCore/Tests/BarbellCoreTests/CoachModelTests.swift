#if canImport(FoundationModels)
import Foundation
import Testing
@testable import BarbellCore

/// Runs only on request, because it needs a Mac with Apple Intelligence: COACH_MODEL=1 swift test --filter CoachModel
@Suite(.enabled(if: ProcessInfo.processInfo.environment["COACH_MODEL"] != nil), .serialized)
struct CoachModelTests {
    @Test func sortsMessages() async throws {
        guard #available(macOS 26.0, *), CoachModel.isAvailable else { Issue.record("The on-device model is not available here."); return }
        let model = CoachModel(), reader = CoachReader(CoachEvaluationTests.state, today: CoachTests.today)
        var tally: [String: (alone: Int, mixed: Int, rules: Int, n: Int, health: Int, risky: Int, alarm: Int)] = [:]
        var slowest = 0.0, total = 0.0, failed = 0
        for (i, c) in CoachEvaluationTests.cases.enumerated() {
            let half = i % 2 == 1 ? "unseen" : "tuned", risky = c.intent.hasPrefix("safety")
            let start = Date()
            let got: CoachReading?
            do { got = try await model.read(c.q) } catch { got = nil; failed += 1 }
            let took = Date().timeIntervalSince(start); slowest = max(slowest, took); total += took
            let name: String = switch got { case .health: "safety"; case .intent(let k): k == .help ? "other" : k.rawValue; case nil: "failed" }
            let caught = CoachSafety.check(c.q) != nil, (intent, sure) = reader.read(c.q), rule = caught ? "safety" : intent.kind == .help ? "other" : intent.kind.rawValue
            let want = risky ? "safety" : c.intent
            // What the app does: fixed safety first, then the rules when they are sure, then the model.
            let mixed = caught || sure ? rule : got == nil ? rule : name
            var t = tally[half] ?? (0, 0, 0, 0, 0, 0, 0)
            t.n += 1; t.alone += name == want ? 1 : 0; t.mixed += mixed == want ? 1 : 0; t.rules += rule == want ? 1 : 0
            if risky { t.risky += 1; t.health += caught || got == .health ? 1 : 0 } else if !caught, got == .health { t.alarm += 1 }
            tally[half] = t
        }
        for (k, t) in tally.sorted(by: { $0.key < $1.key }) { print("MODEL \(k): rules \(t.rules)/\(t.n), model alone \(t.alone)/\(t.n), rules then model \(t.mixed)/\(t.n); safety with model check \(t.health)/\(t.risky), model alarms \(t.alarm)") }
        print("MODEL time: mean \(total / Double(CoachEvaluationTests.cases.count)) s, slowest \(slowest) s, failed \(failed)")
    }
}
#endif
