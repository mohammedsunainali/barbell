import Foundation

/// What someone is asking the coach for. Filled in by rules, or by the phone's language model when the
/// rules are unsure; either way the training engine does the work.
public struct CoachIntent: Hashable, Sendable {
    public enum Kind: String, Codable, Sendable, CaseIterable { case swap, shorten, workout, plan, explain, progress, target, recovery, move, skip, knowledge, help }
    public var kind: Kind
    /// Exercise ids: the one meant, and the one wanted in its place.
    public var exercise: String?, replacement: String?, minutes: Int?, days: Int?
    public var muscles: [String] = [], kit: [String]?
    public init(_ kind: Kind, exercise: String? = nil, minutes: Int? = nil, days: Int? = nil, muscles: [String] = [], kit: [String]? = nil) {
        self.kind = kind; self.exercise = exercise; self.minutes = minutes; self.days = days; self.muscles = muscles; self.kit = kit
    }
}

/// What the phone's language model made of a message.
public enum CoachReading: Hashable, Sendable { case intent(CoachIntent.Kind), health }

public struct CoachSource: Codable, Hashable, Sendable, Identifiable {
    public var id: String, title: String, detail: String
    public init(id: String, title: String, detail: String) { self.id = id; self.title = title; self.detail = detail }
}

/// One change to the plan, small enough to show and to undo.
public enum CoachChange: Codable, Hashable, Sendable {
    case swap(routine: String, from: String, to: ExerciseConfig)
    case remove(routine: String, exercise: String)
    /// `routine` is a routine id or "rest"; nil goes back to the weekly plan.
    case day(date: String, routine: String?)
    case swapNow(from: String, to: String)
}
public struct CoachProposal: Codable, Hashable, Sendable, Identifiable {
    public var id: String, title: String, changes: [CoachChange]
    public init(id: String = newID(), title: String, changes: [CoachChange]) { self.id = id; self.title = title; self.changes = changes }
}
public enum CoachCard: Codable, Hashable, Sendable {
    case changes(CoachProposal), session(PlannedSession), plan(TrainingPlan, Profile), exercise(String)
}
public struct CoachReply: Codable, Hashable, Sendable {
    public enum Safety: String, Codable, Sendable { case emergency, pain, medical, harm, drugs }
    public var text: String
    public var sources: [CoachSource] = [], card: CoachCard?, suggestions: [String] = [], safety: Safety?
    public init(_ text: String, sources: [CoachSource] = [], card: CoachCard? = nil, suggestions: [String] = [], safety: Safety? = nil) {
        self.text = text; self.sources = sources; self.card = card; self.suggestions = suggestions; self.safety = safety
    }
}

/// What a proposal replaced, so one tap puts it back, and what it left behind: once someone has edited
/// the routine since, undoing would throw that edit away and is no longer offered.
public struct CoachUndo: Codable, Hashable, Sendable {
    struct DayChange: Codable, Hashable, Sendable { var date: String, before: String?, after: String? }
    var before: [Routine] = [], after: [Routine] = [], days: [DayChange] = []
}
/// One question and its answer, kept on the phone.
public struct CoachMessage: Codable, Hashable, Sendable, Identifiable {
    public enum Outcome: String, Codable, Sendable { case applied, undone, started }
    public var id: String, date: Date, question: String, reply: CoachReply, outcome: Outcome?, undo: CoachUndo?
    public init(id: String = newID(), date: Date = Date(), question: String, reply: CoachReply) { self.id = id; self.date = date; self.question = question; self.reply = reply }
}

public extension AppState {
    /// Checks a proposal against the training as it is now. Nothing is applied unless everything fits:
    /// the plan may have changed since the card was made.
    func problem(_ p: CoachProposal, active: ActiveWorkout? = nil) -> String? {
        let lib = library
        if p.changes.isEmpty { return "There is nothing to change." }
        for c in p.changes {
            switch c {
            case .swap(let rid, let from, let to):
                guard let r = routine(rid) else { return "That routine is no longer in your plan." }
                guard r.ex.contains(where: { $0.id == from }) else { return "\(lib.name(from)) is no longer in \(r.name)." }
                if from != to.id, r.ex.contains(where: { $0.id == to.id }) { return "\(lib.name(to.id)) is already in \(r.name)." }
                if let e = Self.problem(to, lib) { return e }
            case .remove(let rid, let id):
                guard let r = routine(rid), r.ex.contains(where: { $0.id == id }) else { return "That exercise is no longer in your plan." }
                if r.ex.count < 2 { return "\(r.name) would be empty." }
            case .day(let d, let rid):
                guard Day(d) != nil else { return "That day does not exist." }
                if let rid, rid != "rest", routine(rid) == nil { return "That routine is no longer in your plan." }
            case .swapNow(let from, let to):
                guard let active, active.entries.contains(where: { $0.exercise == from }) else { return "\(lib.name(from)) is not in the running workout." }
                if lib[to] == nil || active.entries.contains(where: { $0.exercise == to }) { return "\(lib.name(to)) is already in this workout." }
            }
        }
        return nil
    }
    internal static func problem(_ c: ExerciseConfig, _ lib: ExerciseLibrary) -> String? {
        guard lib[c.id] != nil else { return "That exercise is not in the library." }
        let ok = (1...10).contains(c.sets ?? 0) && (0...100).contains(c.reps ?? 0) && (0...3600).contains(c.sec ?? 0) && (0...300).contains(c.min ?? 0) && max(c.reps ?? 0, c.sec ?? 0, c.min ?? 0) > 0
        return ok ? nil : "The sets or reps are out of range."
    }
    /// Applies the plan part of a proposal and returns the way back.
    mutating func apply(_ p: CoachProposal, active: ActiveWorkout? = nil) throws -> CoachUndo {
        if let e = problem(p, active: active) { throw PlanError(e) }
        var undo = CoachUndo()
        func keep(_ i: Int) { if !undo.before.contains(where: { $0.id == routines[i].id }) { undo.before.append(routines[i]) } }
        for c in p.changes {
            switch c {
            case .swap(let rid, let from, let to):
                let i = routines.firstIndex { $0.id == rid }!; keep(i)
                let j = routines[i].ex.firstIndex { $0.id == from }!
                var new = to; new.sg = routines[i].ex[j].sg; routines[i].ex[j] = new
            case .remove(let rid, let id):
                let i = routines.firstIndex { $0.id == rid }!; keep(i)
                routines[i].ex.removeAll { $0.id == id }
                for (j, g) in SessionFlow.cleaned(routines[i].ex.map(\.sg)).enumerated() { routines[i].ex[j].sg = g }
            case .day(let d, let rid):
                undo.days.append(.init(date: d, before: dayPlan[d], after: rid))
                dayPlan[d] = rid
            case .swapNow: break   // the running workout belongs to the app
            }
        }
        undo.after = undo.before.compactMap { routine($0.id) }
        return undo
    }
    func canRevert(_ u: CoachUndo) -> Bool { !(u.before.isEmpty && u.days.isEmpty) && u.after.allSatisfy { routine($0.id) == $0 } && u.days.allSatisfy { dayPlan[$0.date] == $0.after } }
    mutating func revert(_ u: CoachUndo) {
        guard canRevert(u) else { return }
        for r in u.before { if let i = routines.firstIndex(where: { $0.id == r.id }) { routines[i] = r } }
        for d in u.days { dayPlan[d.date] = d.before }
    }
}
