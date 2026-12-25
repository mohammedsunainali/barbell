import BarbellCore
import Foundation
import Observation

/// The conversation: what was asked, what was answered, and what came of each proposal.
@Observable
final class CoachChat {
    private(set) var messages: [CoachMessage] = []
    /// The question being worked on.
    private(set) var pending: String?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var isLoaded = false
    private static let limit = 60

    /// Whether Apple's on-device model helps to understand messages on this phone.
    static var usesModel: Bool {
        if #available(iOS 26, *) { CoachModel.isAvailable } else { false }
    }

    func load(_ disk: DiskStore) async {
        guard !isLoaded else { return }
        isLoaded = true
        let saved = await disk.loadCoach()
        messages = saved + messages
    }
    func ask(_ text: String, _ store: AppStore) {
        let q = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))
        guard !q.isEmpty, pending == nil else { return }
        pending = q
        task = Task {
            let reading = CoachSafety.check(q) == nil ? await Self.read(q) : nil
            guard !Task.isCancelled else { return }
            // Read again after the wait: a set may have been ticked meanwhile.
            messages.append(CoachMessage(question: q, reply: Coach(store.state, active: store.active).reply(to: q, model: reading)))
            messages = messages.suffix(Self.limit)
            pending = nil
            store.feedback.play(.select)
            await save(store)
        }
    }
    /// Stops working on a question and hands it back, so it can be changed.
    func cancel() -> String {
        task?.cancel(); defer { pending = nil }
        return pending ?? ""
    }
    func clear(_ store: AppStore) { messages = []; Task { await save(store) } }
    func forget() { task?.cancel(); pending = nil; messages = [] }

    /// The model gets a few seconds. Without an answer the rules decide alone, as they do on phones without it.
    private static func read(_ q: String) async -> CoachReading? {
        guard #available(iOS 26, *), CoachModel.isAvailable else { return nil }
        return await withTaskGroup(of: CoachReading?.self) { g in
            g.addTask { try? await CoachModel().read(q) }
            g.addTask { try? await Task.sleep(for: .seconds(4)); return nil }
            defer { g.cancelAll() }
            return await g.next() ?? nil
        }
    }
    private func save(_ store: AppStore) async { try? await store.disk.save(coach: messages) }

    // MARK: Proposals

    /// Nil when it worked, else what to tell the person.
    func apply(_ id: String, _ store: AppStore) -> String? {
        guard let i = messages.firstIndex(where: { $0.id == id }), case .changes(let p) = messages[i].reply.card else { return nil }
        if let e = store.state.problem(p, active: store.active) { return e }
        var undo: CoachUndo?
        store.update { undo = try? $0.apply(p, active: store.active) }
        guard let undo else { return "This could not be changed." }
        for case .swapNow(let from, let to) in p.changes { if let k = store.active?.entries.firstIndex(where: { $0.exercise == from }) { store.swapExercise(at: k, with: to) } }
        messages[i].outcome = .applied; messages[i].undo = undo
        store.feedback.play(.commit)
        Task { await save(store); await store.alerts.syncReminders(store.state) }
        return nil
    }
    func canUndo(_ m: CoachMessage, _ store: AppStore) -> Bool { m.outcome == .applied && m.undo.map(store.state.canRevert) == true }
    func undo(_ id: String, _ store: AppStore) {
        guard let i = messages.firstIndex(where: { $0.id == id }), let u = messages[i].undo, store.state.canRevert(u) else { return }
        store.update { $0.revert(u) }
        messages[i].outcome = .undone; messages[i].undo = nil
        store.feedback.play(.select)
        Task { await save(store); await store.alerts.syncReminders(store.state) }
    }
    func mark(_ id: String, _ o: CoachMessage.Outcome, _ store: AppStore) {
        guard let i = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[i].outcome = o
        Task { await save(store) }
    }
}
