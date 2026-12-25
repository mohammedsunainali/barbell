import BarbellCore
import SwiftUI

/// Ask in your own words. Answers come from the training engine and BARBELL's notes; anything that
/// would change the plan is shown first and waits for a tap.
struct CoachView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var text = ""
    @State private var plan: PlanOffer?
    @State private var problem: String?
    @State private var isAbout = false
    @State private var clears = false
    @FocusState private var isTyping: Bool

    var body: some View {
        let chat = store.coach
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xl) {
                    if chat.messages.isEmpty, chat.pending == nil { CoachWelcome(starters: Coach(store.state, active: store.active).starters, ask: ask) }
                    ForEach(chat.messages) { m in
                        CoachExchange(message: m, isLast: m.id == chat.messages.last?.id && chat.pending == nil, ask: ask, showPlan: { plan = $0 }, fail: { problem = $0 }).id(m.id)
                    }
                    if let q = chat.pending { VStack(alignment: .leading, spacing: Space.l) { QuestionBubble(text: q); Thinking() }.id("pending").transition(.opacity) }
                }
                .padding(.horizontal, Space.page).padding(.vertical, Space.l).column()
            }
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: chat.pending) { _, now in withAnimation(Motion.calm(Motion.gentle, reduce)) { scroll.scrollTo(now == nil ? chat.messages.last?.id : "pending", anchor: .top) } }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
        .page().navigationTitle("Coach").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu("Coach options", systemImage: "ellipsis") {
                    Button("How the coach works", systemImage: "info.circle") { isAbout = true }
                    if !chat.messages.isEmpty { Button("Clear conversation", systemImage: "trash", role: .destructive) { clears = true } }
                }
            }
        }
        .task { await chat.load(store.disk) }
        .sheet(item: $plan) { PlanOfferSheet(offer: $0) }
        .sheet(isPresented: $isAbout) { AboutCoach().presentationDetents([.medium, .large]) }
        .confirmationDialog("Clear the conversation?", isPresented: $clears, titleVisibility: .visible) { Button("Clear", role: .destructive) { chat.clear(store) } } message: { Text("Changes you applied stay in your plan.") }
        .alert("Not changed", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) { Button("OK") {} } message: { Text(problem ?? "") }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: Space.s) {
            TextField("Ask your coach", text: $text, prompt: Text("Ask your coach").foregroundStyle(Palette.muted), axis: .vertical).lineLimit(1...5).style(.body).focused($isTyping).submitLabel(.send)
                .onChange(of: text) { _, t in if t.hasSuffix("\n") { text = String(t.dropLast()); send() } }
                .padding(.leading, Space.l).padding(.vertical, 11).accessibilityIdentifier("coach-field")
            Button { if store.coach.pending == nil { send() } else { text = store.coach.cancel() } } label: {
                Image(systemName: store.coach.pending == nil ? "arrow.up" : "stop.fill").font(.body.weight(.bold)).foregroundStyle(canSend ? Palette.ink : Palette.muted)
                    .frame(width: 36, height: 36).background(canSend ? Palette.yellow : Palette.elevated, in: .circle).frame(width: 44, height: 44).contentShape(.rect).contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.pressable).disabled(!canSend).padding(.trailing, 3).padding(.bottom, 1)
            .accessibilityLabel(store.coach.pending == nil ? "Send" : "Stop").accessibilityIdentifier("coach-send")
        }
        .frame(minHeight: 46).floating(24).padding(.horizontal, Space.l).padding(.vertical, Space.s).column()
    }
    private var canSend: Bool { store.coach.pending != nil || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private func send() { let q = text; guard canSend, store.coach.pending == nil else { return }; text = ""; ask(q) }
    private func ask(_ q: String) { isTyping = false; store.coach.ask(q, store) }
}

private struct CoachWelcome: View {
    let starters: [String], ask: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            VStack(alignment: .leading, spacing: Space.s) {
                Text("What do you need today?").style(.title).accessibilityAddTraits(.isHeader)
                Text("I know your plan and your log. I show every change before it happens.").style(.body, Palette.secondary)
            }
            VStack(spacing: Space.s) {
                ForEach(starters, id: \.self) { s in
                    Button { ask(s) } label: { HStack { Text(s).style(.headline).multilineTextAlignment(.leading); Spacer(minLength: Space.s); Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.yellow).accessibilityHidden(true) }.card() }.buttonStyle(.pressable)
                }
            }
            Text("Everything stays on this iPhone. The coach is not a doctor.").style(.caption, Palette.muted)
        }
    }
}

private struct QuestionBubble: View {
    let text: String
    var body: some View {
        Text(text).style(.body).padding(.horizontal, Space.l).padding(.vertical, 10).background(Palette.elevated, in: .rect(cornerRadius: 18))
            .frame(maxWidth: .infinity, alignment: .trailing).padding(.leading, Space.huge).accessibilityLabel("You asked: \(text)")
    }
}
private struct Thinking: View {
    var body: some View {
        HStack(spacing: Space.s) { ProgressView().controlSize(.small); Text("Looking at your training").style(.callout, Palette.muted) }.accessibilityElement(children: .combine)
    }
}

private struct CoachExchange: View {
    let message: CoachMessage, isLast: Bool
    let ask: (String) -> Void, showPlan: (PlanOffer) -> Void, fail: (String) -> Void
    var body: some View {
        let r = message.reply
        VStack(alignment: .leading, spacing: Space.l) {
            QuestionBubble(text: message.question)
            if let s = r.safety { SafetyAnswer(text: r.text, isUrgent: s == .emergency || s == .harm) } else { Text(r.text).style(.body).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            switch r.card {
            case .changes(let p): ChangeCard(message: message, proposal: p, fail: fail)
            case .session(let s): SessionCard(message: message, session: s)
            case .plan(let p, let profile): PlanCard(message: message, plan: p) { showPlan(PlanOffer(message: message.id, plan: p, profile: profile)) }
            case .exercise(let id): ExerciseCard(id: id)
            case nil: EmptyView()
            }
            if !r.sources.isEmpty { SourceList(sources: r.sources) }
            if isLast, message.outcome != .applied, !r.suggestions.isEmpty { FlowLayout(spacing: Space.s) { ForEach(r.suggestions, id: \.self) { s in Chip(title: s, selected: false) { ask(s) } } } }
        }
    }
}
private struct SafetyAnswer: View {
    let text: String, isUrgent: Bool
    var body: some View {
        HStack(alignment: .top, spacing: Space.m) {
            Image(systemName: isUrgent ? "exclamationmark.triangle.fill" : "cross.case.fill").font(.title3).foregroundStyle(isUrgent ? Palette.error : Palette.yellow).accessibilityHidden(true)
            Text(text).style(.body).fixedSize(horizontal: false, vertical: true)
        }
        .card().overlay { if isUrgent { RoundedRectangle(cornerRadius: Radius.card).strokeBorder(Palette.error, lineWidth: 1.5) } }
        .accessibilityElement(children: .combine)
    }
}
private struct SourceList: View {
    let sources: [CoachSource]
    @State private var isOpen = false
    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Button { isOpen.toggle() } label: {
                HStack(spacing: 6) { Text("Based on \(sources.map(\.title).formatted(.list(type: .and)))").style(.caption, Palette.muted).multilineTextAlignment(.leading); Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(Palette.muted).rotationEffect(.degrees(isOpen ? 180 : 0)) }
                    .frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            if isOpen { ForEach(sources) { Text($0.detail).style(.caption, Palette.secondary) }.transition(.opacity) }
        }
        .animation(Motion.standard, value: isOpen)
    }
}

// MARK: Cards

private struct ChangeCard: View {
    @Environment(AppStore.self) private var store
    let message: CoachMessage, proposal: CoachProposal
    let fail: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Text(proposal.title).style(.headline)
            ForEach(Array(proposal.changes.enumerated()), id: \.offset) { _, c in ChangeRow(change: c) }
            switch message.outcome {
            case .applied:
                HStack { DoneLabel(text: "Done"); Spacer(); if store.coach.canUndo(message, store) { Button("Undo") { store.coach.undo(message.id, store) }.buttonStyle(.secondaryCompact).accessibilityIdentifier("coach-undo") } }
            case .undone: Text("Undone. Your plan is as it was.").style(.callout, Palette.muted)
            default: Button("Apply") { if let e = store.coach.apply(message.id, store) { fail(e) } }.buttonStyle(.primary).accessibilityIdentifier("coach-apply")
            }
        }
        .card().animation(Motion.standard, value: message.outcome)
    }
}
private struct DoneLabel: View {
    let text: LocalizedStringKey
    var body: some View { Label { Text(text).style(.headline) } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.yellow) }.frame(minHeight: 44) }
}
private struct ChangeRow: View {
    @Environment(AppStore.self) private var store
    let change: CoachChange
    var body: some View {
        let lib = store.library
        switch change {
        case .swap(_, let from, let to): Pair(from: from, to: to.id, detail: lib.line(to, unit: store.state.unit))
        case .swapNow(let from, let to): Pair(from: from, to: to, detail: nil)
        case .remove(_, let id): Label { Text(lib.name(id)).style(.callout).strikethrough() } icon: { Image(systemName: "minus.circle").foregroundStyle(Palette.muted) }.accessibilityLabel("Remove \(lib.name(id))")
        case .day(let d, let rid): 
            HStack { Text(Day(d).map { $0 == .today ? "Today" : $0.noon.formatted(.dateTime.weekday(.wide).day().month()) } ?? d).style(.callout, Palette.muted); Spacer(minLength: Space.m); Text(rid == "rest" ? "Rest" : store.state.routine(rid)?.name ?? "Weekly plan").style(.headline) }.accessibilityElement(children: .combine)
        }
    }
    private struct Pair: View {
        @Environment(AppStore.self) private var store
        let from: String, to: String, detail: String?
        var body: some View {
            HStack(spacing: Space.m) {
                ExerciseThumb(exercise: store.library[to], figure: store.state.body, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.library.name(from)).style(.callout, Palette.muted).strikethrough()
                    Text(store.library.name(to)).style(.headline)
                    if let detail { Text(detail).style(.callout, Palette.secondary) }
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Replace \(store.library.name(from)) with \(store.library.name(to))").accessibilityValue(detail ?? "")
        }
    }
}
private struct SessionCard: View {
    @Environment(AppStore.self) private var store
    let message: CoachMessage, session: PlannedSession
    @State private var isSaved = false
    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack(spacing: Space.m) {
                IconTile(symbol: Routine(name: "", emoji: session.emoji).symbol)
                VStack(alignment: .leading, spacing: 0) { Text(session.name).style(.headline); Text("\(session.ex.count) exercises · about \(session.minutes) min").style(.callout, Palette.muted) }
            }
            .accessibilityElement(children: .combine)
            VStack(alignment: .leading, spacing: Space.m) {
                ForEach(session.ex) { e in
                    NavigationLink(value: Route.exercise(e.id)) {
                        HStack(spacing: Space.m) {
                            ExerciseThumb(exercise: store.library[e.id], figure: store.state.body, size: 40)
                            VStack(alignment: .leading, spacing: 0) { Text(store.library.name(e.id)).style(.callout).multilineTextAlignment(.leading); Text(store.library.line(e, unit: store.state.unit)).style(.caption, Palette.muted) }
                            Spacer(minLength: 0); Image(systemName: "chevron.right").font(.caption).foregroundStyle(Palette.muted).accessibilityHidden(true)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.pressable).accessibilityElement(children: .combine)
                }
            }
            if message.outcome == .started { DoneLabel(text: "Started") }
            else {
                VStack(spacing: Space.s) {
                    Button { store.start(session); store.coach.mark(message.id, .started, store) } label: { Label("Start workout", systemImage: "play.fill") }.buttonStyle(.primary).disabled(store.active != nil).accessibilityIdentifier("coach-start")
                    Button(isSaved ? "Saved to your routines" : "Save as a routine") { store.update { $0.routines.append(Routine(name: session.name, emoji: session.emoji, ex: session.ex)) }; isSaved = true; store.feedback.play(.select) }
                        .style(.callout, Palette.secondary).buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 44).disabled(isSaved)
                }
            }
        }
        .card()
    }
}
private struct PlanCard: View {
    let message: CoachMessage, plan: TrainingPlan
    let open: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            VStack(alignment: .leading, spacing: Space.s) {
                ForEach(plan.schedule, id: \.day) { d in
                    HStack { Text(Day.names[d.day]).style(.callout, Palette.muted); Spacer(minLength: Space.m); Text(plan.sessions.first { $0.key == d.key }?.name ?? "").style(.headline) }.accessibilityElement(children: .combine)
                }
            }
            if message.outcome == .applied { DoneLabel(text: "This is your plan now") } else { Button("Look at the plan", action: open).buttonStyle(.primary).accessibilityIdentifier("coach-plan") }
        }
        .card()
    }
}
private struct ExerciseCard: View {
    @Environment(AppStore.self) private var store
    let id: String
    var body: some View {
        let steps = store.library.steps(for: id)
        VStack(alignment: .leading, spacing: Space.l) {
            NavigationLink(value: Route.exercise(id)) {
                HStack(spacing: Space.m) {
                    ExerciseThumb(exercise: store.library[id], figure: store.state.body, size: 52)
                    VStack(alignment: .leading, spacing: 0) { Text(store.library.name(id)).style(.headline).multilineTextAlignment(.leading); Text("History, records and details").style(.callout, Palette.muted) }
                    Spacer(minLength: 0); Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted).accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.pressable)
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                HStack(alignment: .firstTextBaseline, spacing: Space.m) { Text("\(i + 1)").font(.metric(15, .body)).foregroundStyle(Palette.yellow).frame(minWidth: 16); Text(s).style(.callout, Palette.secondary) }.accessibilityElement(children: .combine)
            }
        }
        .card()
    }
}

struct PlanOffer: Identifiable { let message: String, plan: TrainingPlan, profile: Profile; var id: String { message } }
private struct PlanOfferSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let offer: PlanOffer
    @State private var isSaving = false
    @State private var failure: String?
    var body: some View {
        NavigationStack {
            ScrollView { PlanSummary(plan: offer.plan, goals: offer.profile.goals, unit: store.state.unit, weekStart: store.state.weekStart).padding(Space.page).column() }
                .safeAreaInset(edge: .bottom) {
                    VStack(spacing: Space.s) {
                        if let failure { Text(failure).style(.callout, Palette.error) }
                        Text("This replaces your weekly schedule. Your current routines are kept.").style(.caption, Palette.muted).multilineTextAlignment(.center)
                        Button { save() } label: { if isSaving { HStack(spacing: Space.s) { ProgressView().tint(Palette.ink); Text("Saving your plan") } } else { Text("Use this plan") } }.buttonStyle(.primary).disabled(isSaving).accessibilityIdentifier("coach-use-plan")
                    }
                    .padding(.horizontal, Space.page).padding(.vertical, Space.m).column().background(Palette.black)
                }
                .page().navigationTitle("Your new plan").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .interactiveDismissDisabled(isSaving)
    }
    private func save() {
        isSaving = true; failure = nil
        Task {
            defer { isSaving = false }
            do { try await store.adopt(offer.plan, profile: offer.profile, replaceWeek: true); store.coach.mark(offer.message, .applied, store); store.feedback.play(.success); dismiss() } catch { failure = error.localizedDescription }
        }
    }
}

private struct AboutCoach: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    ForEach([("checklist", "It works from your training", "Plans, swaps and targets come from BARBELL’s fixed rules, your plan and your log. General questions are answered from BARBELL’s own notes."),
                             ("iphone", "It stays on this iPhone", CoachChat.usesModel ? "Apple’s on-device model helps to understand what you type. It does not write the answers, and nothing you type leaves the phone." : "It understands common questions with built-in rules. Nothing you type leaves the phone."),
                             ("hand.raised", "You decide", "Every change is shown first. Most can be undone right after."),
                             ("cross.case", "It is not a doctor", "For pain, illness, pregnancy or medicines, ask a professional.")], id: \.1) { i, h, t in
                        HStack(alignment: .top, spacing: Space.m) { IconTile(symbol: i); VStack(alignment: .leading, spacing: 2) { Text(h).style(.headline); Text(t).style(.callout, Palette.secondary) } }.accessibilityElement(children: .combine)
                    }
                }
                .padding(Space.page).column().frame(maxWidth: .infinity, alignment: .leading)
            }
            .page().navigationTitle("How the coach works").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .cancellationAction) { DismissButton() } }
        }
    }
}
