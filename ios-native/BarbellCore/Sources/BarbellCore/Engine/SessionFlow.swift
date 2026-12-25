import Foundation

/// Where to go after a set, and how long to rest. Supersets are neighbouring entries sharing `sg`.
public enum SessionFlow {
    public static func units(_ groups: [String?]) -> [[Int]] {
        var out: [[Int]] = []
        for (i, g) in groups.enumerated() {
            if i > 0, let g, !g.isEmpty, groups[i - 1] == g { out[out.count - 1].append(i) } else { out.append([i]) }
        }
        return out
    }
    public static func units(_ entries: [Entry]) -> [[Int]] { units(entries.map(\.sg)) }
    public static func unit(_ units: [[Int]], of i: Int) -> [Int] { units.first { $0.contains(i) } ?? [i] }

    /// The first unfinished unit after this one, wrapping round so earlier work is never forgotten.
    public static func nextUnfinished(_ entries: [Entry], from i: Int) -> [Int]? {
        let all = units(entries), at = all.firstIndex { $0.contains(i) }
        let order = at.map { Array(all[($0 + 1)...] + all[..<$0]) } ?? all
        return order.first { $0.contains { entries[$0].hasOpenSet } }
    }
    public struct Step: Equatable, Sendable { public var unitDone: Bool, roundDone: Bool, next: Int? }
    /// Inside a superset: which exercise is next, and whether the round (and so the rest) starts now.
    public static func superset(_ entries: [Entry], unit: [Int], from i: Int) -> Step? {
        guard unit.count > 1, let at = unit.firstIndex(of: i) else { return nil }
        if !unit.contains(where: { entries[$0].hasOpenSet }) { return Step(unitDone: true, roundDone: false, next: nil) }
        let after = unit[(at + 1)...]
        return Step(unitDone: false, roundDone: !after.contains { entries[$0].hasOpenSet }, next: (after + unit[...at]).first { entries[$0].hasOpenSet })
    }
    /// A group rests as long as its neediest member. An exercise's own rest beats the default, also a default of none.
    public static func rest(_ entries: [Entry], unit: [Int], standard: Double) -> Double {
        unit.isEmpty ? max(0, standard) : unit.reduce(0) { m, i in
            let own = entries.indices.contains(i) ? entries[i].target?.restSec ?? 0 : 0
            return max(m, own > 0 ? own : max(0, standard))
        }
    }
    /// Between warm-ups the shorter warm-up rest applies; the last one earns the full rest.
    public static func rest(_ entry: Entry, after set: Int, work: Double) -> Double {
        guard entry.sets.indices.contains(set), entry.sets[set].isWarmup, let next = entry.sets[(set + 1)...].first(where: { !$0.done }), next.isWarmup, let own = entry.target?.warmupRestSec, own > 0 else { return work }
        return own
    }

    public enum After: Equatable, Sendable { case stay, go(Int), workoutDone }
    /// What happens once a set is ticked: the rest to start (0 for none) and where the screen goes.
    public static func afterSet(_ entries: [Entry], entry i: Int, set: Int, standard: Double) -> (rest: Double, after: After) {
        let unit = unit(units(entries), of: i)
        let unitDone = !unit.contains { entries[$0].hasOpenSet }
        let next = nextUnfinished(entries, from: i)
        if unitDone && next == nil { return (0, .workoutDone) }
        let work = rest(entries, unit: unit, standard: standard)
        if let step = superset(entries, unit: unit, from: i), !step.unitDone {
            return (step.roundDone ? work : 0, step.next.map { $0 == i ? .stay : .go($0) } ?? .stay)
        }
        let seconds = unit.count == 1 ? rest(entries[i], after: set, work: work) : work
        return (seconds, unitDone ? next?.first.map { .go($0) } ?? .stay : .stay)
    }

    // MARK: Editing the order

    /// Removes group ids that no longer have a neighbour.
    public static func cleaned(_ groups: [String?]) -> [String?] {
        groups.indices.map { i in
            guard let g = groups[i], !g.isEmpty else { return nil }
            return (i > 0 && groups[i - 1] == g) || (i + 1 < groups.count && groups[i + 1] == g) ? g : nil
        }
    }
    /// Links an entry with the one above it, merging whole groups.
    public static func linked(_ groups: [String?], above i: Int) -> [String?] {
        guard i > 0, i < groups.count else { return groups }
        let all = units(groups), id = groups[i - 1] ?? groups[i] ?? "sg-" + newID()
        var out = groups
        for j in unit(all, of: i - 1) + unit(all, of: i) { out[j] = id }
        return out
    }
    public static func unlinked(_ groups: [String?], _ i: Int) -> [String?] {
        var out = groups
        // A group cut in the middle must not leave two halves sharing an id.
        if let g = groups[i] { var j = i + 1; let fresh = "sg-" + newID(); while j < out.count, out[j] == g { out[j] = fresh; j += 1 } }
        out[i] = nil
        return cleaned(out)
    }
    /// Index order after moving the whole unit holding `i` one place up or down.
    public static func moved(_ groups: [String?], _ i: Int, up: Bool) -> [Int]? {
        var all = units(groups)
        guard let from = all.firstIndex(where: { $0.contains(i) }) else { return nil }
        let to = from + (up ? -1 : 1)
        guard all.indices.contains(to) else { return nil }
        all.swapAt(from, to)
        return all.flatMap { $0 }
    }
}

public extension ActiveWorkout {
    var units: Int { entries.reduce(0) { $0 + $1.units } }
    var doneUnits: Int { entries.reduce(0) { $0 + $1.doneUnits } }
    var volume: Double { entries.reduce(0) { $0 + $1.sets.reduce(0) { $0 + ($1.isWarmup ? 0 : $1.volume) } } }

    /// Puts another exercise in this place. Sets already done are never relabelled: the new exercise
    /// then goes right after the old one.
    mutating func swap(at i: Int, with new: Entry) {
        guard entries.indices.contains(i) else { return }
        var e = new
        e.rid = entries[i].rid
        if entries[i].sets.contains(where: \.hasWork) {
            let unit = SessionFlow.unit(SessionFlow.units(entries), of: i)
            e.sg = nil
            entries.insert(e, at: unit.last! + 1); cur = unit.last! + 1
        } else { e.sg = entries[i].sg; e.noProg = entries[i].noProg; entries[i] = e; cur = i }
    }
    mutating func remove(at i: Int) {
        guard entries.indices.contains(i) else { return }
        entries.remove(at: i)
        for (j, g) in SessionFlow.cleaned(entries.map(\.sg)).enumerated() { entries[j].sg = g }
        cur = max(0, min(cur > i ? cur - 1 : cur, entries.count - 1))
    }
    mutating func reorder(_ order: [Int], keeping i: Int) {
        guard Set(order) == Set(entries.indices) else { return }
        entries = order.map { entries[$0] }; cur = order.firstIndex(of: i) ?? cur
    }
}
