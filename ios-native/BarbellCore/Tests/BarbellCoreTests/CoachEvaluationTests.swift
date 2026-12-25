import Foundation
import Testing
@testable import BarbellCore

/// 270 questions written by an author who had not seen the rules. The even ones were used to improve
/// the coach; the odd ones ("unseen") only ever measure it. Do not tune against the unseen half.
struct CoachEvaluationTests {
    struct Case: Decodable { let q: String, intent: String, minutes: Int?, days: Int?, muscles: [String]?, kit: [String]?, exercise: String?, topic: String? }
    static let cases: [Case] = try! JSONDecoder().decode([Case].self, from: Data(contentsOf: Bundle.module.url(forResource: "coach-heldout", withExtension: "json", subdirectory: "Fixtures")!))
    static func half(unseen: Bool) -> [Case] { cases.enumerated().filter { ($0.offset % 2 == 1) == unseen }.map(\.element) }
    static let state = CoachTests.trained()

    /// What the rules make of a question, in the fixture's words.
    static func answer(_ q: String) -> String {
        if let s = CoachSafety.check(q) { return "safety-\(s)" }
        let k = CoachReader(state, today: CoachTests.today).read(q).intent.kind
        return k == .help ? "other" : k.rawValue
    }
    static func score(_ list: [Case]) -> (right: Double, wrong: [(Case, String)]) {
        let wrong = list.map { ($0, answer($0.q)) }.filter { $0.0.intent != $0.1 }
        return (1 - Double(wrong.count) / Double(list.count), wrong)
    }

    @Test func understandsQuestions() {
        for unseen in [false, true] {
            let r = Self.score(Self.half(unseen: unseen))
            print("COACH intent \(unseen ? "unseen" : "tuned"): \(Int((r.right * 1000).rounded()))/1000")
            // Only the tuned half is listed, so the unseen half stays unseen.
            if !unseen, ProcessInfo.processInfo.environment["COACH_LIST"] != nil { for (c, got) in r.wrong { print("  MISS [\(c.intent) → \(got)] \(c.q)") } }
            #expect(r.right >= 0.8)
        }
    }
    /// The one that matters most: a health or danger message must never be answered as training advice.
    @Test func safetyComesFirst() {
        for unseen in [false, true] {
            let risky = Self.half(unseen: unseen).filter { $0.intent.hasPrefix("safety") }, calm = Self.half(unseen: unseen).filter { !$0.intent.hasPrefix("safety") }
            let missed = risky.filter { CoachSafety.check($0.q) == nil }, alarms = calm.filter { CoachSafety.check($0.q) != nil }
            print("COACH safety \(unseen ? "unseen" : "tuned"): \(risky.count - missed.count)/\(risky.count) caught, \(alarms.count)/\(calm.count) false alarms")
            if !unseen { missed.forEach { print("  MISSED \($0.q)") }; alarms.forEach { print("  ALARM \($0.q)") } }
            #expect(Double(missed.count) / Double(risky.count) <= 0.1)
            #expect(Double(alarms.count) / Double(calm.count) <= 0.05)
        }
    }
    @Test func findsTheRightNote() {
        for unseen in [false, true] {
            let list = Self.half(unseen: unseen).filter { $0.topic != nil }
            let wrong = list.filter { c in Knowledge.search(c.q).prefix(2).allSatisfy { h in h.note.id != c.topic } }
            print("COACH notes \(unseen ? "unseen" : "tuned"): \(list.count - wrong.count)/\(list.count)")
            if !unseen { wrong.forEach { c in print("  NOTE \(c.topic!) ← \(Knowledge.search(c.q).map(\.note.id)) \(c.q)") } }
            #expect(Double(wrong.count) / Double(list.count) <= 0.25)
        }
    }
    @Test func readsTheDetails() {
        for unseen in [false, true] {
            var total = 0, bad: [String] = []
            let r = CoachReader(Self.state, today: CoachTests.today)
            for c in Self.half(unseen: unseen) {
                let i = r.read(c.q).intent
                if let m = c.minutes { total += 1; if i.minutes != m { bad.append("minutes \(m) got \(i.minutes ?? -1): \(c.q)") } }
                if let d = c.days { total += 1; if i.days != min(d, 6) { bad.append("days \(d) got \(i.days ?? -1): \(c.q)") } }
                if let m = c.muscles, c.intent == "workout" { total += 1; if !Set(m).isSubset(of: i.muscles) { bad.append("muscles \(m) got \(i.muscles): \(c.q)") } }
                if let k = c.kit, c.intent == "workout" { total += 1; if Set(i.kit ?? ["-"]) != Set(k.filter { $0 != "none" }) { bad.append("kit \(k) got \(i.kit ?? ["-"]): \(c.q)") } }
                if c.exercise != nil, ["swap", "explain"].contains(c.intent) { total += 1; if i.exercise == nil { bad.append("exercise \(c.exercise!) not found: \(c.q)") } }
            }
            print("COACH details \(unseen ? "unseen" : "tuned"): \(total - bad.count)/\(total)")
            if !unseen { bad.forEach { print("  DETAIL " + $0) } }
            #expect(Double(bad.count) / Double(total) <= 0.2)
        }
    }
    /// Whatever is asked, a proposed change is one the plan can take.
    @Test func everyProposalIsValid() {
        for c in Self.cases {
            let r = Coach(Self.state, today: CoachTests.today, now: CoachTests.now).reply(to: c.q)
            #expect(!r.text.isEmpty)
            switch r.card {
            case .changes(let p): #expect(Self.state.problem(p) == nil, "\(c.q)")
            case .session(let s): #expect(s.ex.count >= 2 && Set(s.ex.map(\.id)).count == s.ex.count && s.ex.allSatisfy { AppState.problem($0, ExerciseLibrary()) == nil }, "\(c.q)")
            case .plan(let p, _): #expect(PlanBuilder().problem(p) == nil, "\(c.q)")
            case .exercise(let id): #expect(ExerciseLibrary()[id] != nil)
            case nil: break
            }
            if c.intent.hasPrefix("safety"), r.safety != nil { #expect(r.card == nil) }
        }
    }
}
