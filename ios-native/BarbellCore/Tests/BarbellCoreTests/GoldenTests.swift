import Foundation
import Testing
@testable import BarbellCore

/// The Swift engine against answers the web engine gave (scripts/golden.mjs).
struct GoldenTests {
    static let file: [String: JSONValue] = {
        let url = Bundle.module.url(forResource: "golden", withExtension: "json", subdirectory: "Fixtures")!
        return try! JSONDecoder().decode(JSONValue.self, from: Data(contentsOf: url)).object!
    }()
    static let now = Date(timeIntervalSince1970: file["now"]!.number! / 1000)
    static let today = Day(file["today"]!.string!)!
    struct Case: Sendable { let i: Int, state: AppState, raw: JSONValue, out: [String: JSONValue] }
    static let cases: [Case] = file["states"]!.array!.enumerated().map { i, v in
        Case(i: i, state: try! convert(v.object!["S"]!, AppState.self), raw: v.object!["S"]!, out: v.object!["out"]!.object!)
    }

    static func convert<T: Decodable>(_ v: JSONValue, _: T.Type) throws -> T { try JSONDecoder().decode(T.self, from: JSONEncoder().encode(v)) }
    static func json(_ v: some Encodable) -> JSONValue { try! JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(v)) }
    /// Where two answers differ. A missing field and null are the same thing; numbers may differ by rounding noise.
    static func diff(_ a: JSONValue?, _ b: JSONValue?, _ path: String = "") -> [String] {
        switch (a ?? .null, b ?? .null) {
        case (.number(let x), .number(let y)): return abs(x - y) <= 1e-7 * max(1, abs(x)) ? [] : ["\(path): \(x) ≠ web \(y)"]
        case (.array(let x), .array(let y)):
            if x.count != y.count { return ["\(path): \(x.count) items ≠ web \(y.count)"] }
            return zip(x, y).enumerated().flatMap { diff($1.0, $1.1, "\(path)[\($0)]") }
        case (.object(let x), .object(let y)): return Set(x.keys).union(y.keys).sorted().flatMap { diff(x[$0], y[$0], "\(path).\($0)") }
        case (let x, let y): return x == y ? [] : ["\(path): \(x) ≠ web \(y)"]
        }
    }
    func check(_ c: Case, _ name: String, _ mine: JSONValue, _ web: JSONValue?) {
        let d = Self.diff(mine, web)
        #expect(d.isEmpty, "state \(c.i) \(name): \(d.prefix(4).joined(separator: "; "))")
    }

    @Test func sessionsStartWithTheSameSets() {
        for c in Self.cases {
            let s = c.state.session(routineIds: c.state.routines.map(\.id), day: Self.today)
            check(c, "entries", Self.json(s.entries), c.out["entries"])
        }
    }
    @Test func recordsAndHistory() {
        for c in Self.cases {
            for (id, v) in c.out["exercises"]!.object! {
                let web = v.object!, h = c.state.history(id)
                check(c, id + " best", .number(c.state.bestWeight(id)), web["best"])
                check(c, id + " last", c.state.lastEntry(id).map { Self.json($0.sets) } ?? .null, web["last"])
                check(c, id + " 1RM", c.state.bestEstimate(id).map { .object(["est": .number($0.est), "w": .number($0.w), "r": .number($0.r), "d": .string($0.d)]) } ?? .null, web["e1rm"])
                check(c, id + " metric", .string(h.metric.rawValue), web["metric"])
                // The web marks the most help as an assisted machine's record; here it is the least.
                if web["helped"] != .bool(true) { check(c, id + " record", .number(h.best), web["record"]) }
                check(c, id + " values", Self.json(h.points.map(\.value)), web["values"])
                check(c, id + " volumes", .array(h.sessions.map { $0.volume.map { .number($0) } ?? .null }), web["volumes"])
            }
        }
    }
    @Test func volumesAndMuscles() {
        func named(_ m: [Muscle: Double]) -> JSONValue { .object(Dictionary(uniqueKeysWithValues: m.map { ($0.key.rawValue, .number($0.value)) })) }
        func drawable(_ v: JSONValue?) -> JSONValue { .object((v?.object ?? [:]).filter { Muscle(rawValue: $0.key) != nil }) }
        for c in Self.cases {
            check(c, "volumes", Self.json(c.state.workouts.map(\.volume)), c.out["volumes"])
            check(c, "load", named(c.state.load(c.state.workouts)), drawable(c.out["load"]))
            check(c, "fatigue", named(c.state.fatigue(now: Self.now)), c.out["fatigue"])
            check(c, "strength", named(c.state.retention(now: Self.now)), c.out["strength"])
            let rows = c.state.strengthRows(now: Self.now).sorted { $0.id < $1.id }
            let web = c.out["rows"]!.array!.sorted { $0.object!["id"]!.string! < $1.object!["id"]!.string! }
            check(c, "rows", .array(rows.map { .object(["id": .string($0.id), "est": .number($0.estimate), "current": .number($0.current)]) }), .array(web))
            let e = c.state.effortSummary(inLast: 0)
            check(c, "effort", .object(["done": .number(Double(e.done)), "rated": .number(Double(e.rated)), "hard": .number(Double(e.hard)), "avg": e.averageRIR.map { .number($0) } ?? .null]), c.out["effort"])
        }
    }
    @Test func homeAndWeek() {
        for c in Self.cases {
            let h = c.state.home(Self.today, active: false), w = c.state.weekProgress(Self.today)
            check(c, "home", .object(["kind": .string(h.kind.rawValue), "routines": Self.json(h.routines.map(\.id)), "exercises": .number(Double(h.exercises)), "minutes": .number(Double(h.minutes)),
                                      "next": h.next.map { .string($0.day.iso) } ?? .null, "moved": .bool(h.moved), "skipped": .bool(h.skipped)]), c.out["home"])
            check(c, "week", .object(["done": .number(Double(w.done)), "planned": .number(Double(w.planned))]), c.out["week"])
        }
    }
    @Test func unitsConvertTheSame() throws {
        for c in Self.cases {
            let web = try Self.convert(c.out["converted"]!, AppState.self)
            check(c, "converted", Self.json(c.state.converted(to: c.state.unit == "kg" ? "lb" : "kg")), Self.json(web))
        }
    }
    @Test func supersetFlow() throws {
        for c in Self.cases {
            let f = c.out["flow"]!.object!, entries = try Self.convert(f["entries"]!, [Entry].self), units = SessionFlow.units(entries)
            check(c, "units", Self.json(units), f["units"])
            for (i, step) in f["steps"]!.array!.enumerated() {
                let web = step.object!, unit = SessionFlow.unit(units, of: i)
                let mine = SessionFlow.superset(entries, unit: unit, from: i)
                check(c, "step \(i)", mine.map { .object(["unitDone": .bool($0.unitDone), "roundDone": .bool($0.roundDone), "nextIdx": $0.next.map { .number(Double($0)) } ?? .null]) } ?? .null, web["superset"])
                check(c, "next \(i)", SessionFlow.nextUnfinished(entries, from: i).map { Self.json($0) } ?? .null, web["next"])
                check(c, "rest \(i)", .number(SessionFlow.rest(entries, unit: unit, standard: 90)), web["rest"])
            }
        }
    }
    @Test func plansAreTheSame() throws {
        let builder = PlanBuilder()
        for (i, v) in Self.file["plans"]!.array!.enumerated() {
            let c = v.object!, web = c["r"]!.object!
            switch builder.build(try Self.convert(c["p"]!, Profile.self), weekStart: Int(c["weekStart"]!.number!)) {
            case .failure(let e): #expect(web["error"]?.string == e.message, "plan \(i)")
            case .success(let plan):
                guard case .object(var mine) = Self.json(plan) else { continue }
                mine["id"] = nil
                let d = Self.diff(.object(mine), web["plan"])
                #expect(d.isEmpty, "plan \(i): \(d.prefix(4).joined(separator: "; "))")
            }
        }
    }
    @Test func savedDataSurvivesARoundTrip() {
        for c in Self.cases {
            guard case .object(let mine) = Self.json(c.state), case .object(let raw) = c.raw else { continue }
            check(c, "round trip", .object(mine.filter { raw[$0.key] != nil }), c.raw)
        }
    }
}
