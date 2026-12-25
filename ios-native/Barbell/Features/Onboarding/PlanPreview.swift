import BarbellCore
import SwiftUI

/// The plan exactly as it will be saved. Nothing on this screen is a pretend step: "Saving your plan"
/// lasts as long as writing it and reading it back.
struct PlanPreviewStep: View {
    @Environment(AppStore.self) private var store
    @Binding var profile: Profile
    let rebuild: Bool
    let back: () -> Void, edit: () -> Void, manual: () -> Void
    let accepted: (TrainingPlan) -> Void
    @State private var result: Result<TrainingPlan, PlanError>?
    @State private var isSaving = false
    @State private var failure: String?
    @State private var asksToReplace = false

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader(step: .plan, rebuild: rebuild, back: back)
            OnboardingPage(title: rebuild ? "Your new plan" : profile.displayName.isEmpty ? "Here’s your plan" : "\(profile.displayName), here’s your plan", subtitle: nil) {
                switch result {
                case .success(let plan): PlanSummary(plan: plan, goals: profile.goals, unit: store.state.unit, weekStart: store.state.weekStart).id(plan.id)
                case .failure(let e): Label(e.message, systemImage: "exclamationmark.triangle.fill").style(.body, Palette.error)
                case nil: ProgressView().frame(maxWidth: .infinity)
                }
            } footer: {
                if let failure { Label(failure, systemImage: "exclamationmark.triangle.fill").style(.callout, Palette.error) }
                if case .success(let plan) = result {
                    Button { if hasWeek { asksToReplace = true } else { save(plan, replace: false) } } label: {
                        if isSaving { HStack(spacing: Space.s) { ProgressView().tint(Palette.ink); Text("Saving your plan") } } else { Text(failure == nil ? "Use this plan" : "Try again") }
                    }
                    .buttonStyle(.primary).accessibilityIdentifier("use-plan")
                    .confirmationDialog("Replace your weekly schedule?", isPresented: $asksToReplace, titleVisibility: .visible) { Button("Replace schedule") { save(plan, replace: true) } } message: { Text("The new sessions take over your week. Your current routines stay in your list, and logged workouts are not touched.") }
                }
                HStack(spacing: Space.s) {
                    if case .success = result { Button("Show another") { profile.planVariant = (profile.planVariant ?? 0) + 1; store.feedback.play(.select) }.accessibilityIdentifier("another-plan") }
                    Button("Edit answers", action: edit)
                    if !rebuild { Button("Set up myself", action: manual).accessibilityIdentifier("manual") }
                }
                .font(TextStyle.callout.font).foregroundStyle(Palette.secondary).buttonStyle(.plain).frame(minHeight: 44).frame(maxWidth: .infinity)
            }
            .disabled(isSaving)
        }
        .task(id: profile) { result = PlanBuilder(library: store.library).build(profile, weekStart: store.state.weekStart) }
    }
    private var hasWeek: Bool { store.state.week.values.contains { $0.contains { store.state.routine($0) != nil } } }
    private func save(_ plan: TrainingPlan, replace: Bool) {
        isSaving = true; failure = nil
        Task {
            defer { isSaving = false }
            do {
                try await store.save(plan: plan, replaceWeek: replace)
                store.update { $0.personalization = profile; $0.applyEquipment(profile.equipment ?? []); $0.onboarding.complete = true; $0.onboarding.step = OnboardingStep.plan.rawValue }
                await store.alerts.syncReminders(store.state)
                accepted(plan)
            } catch { failure = error.localizedDescription }
        }
    }
}

struct PlanSummary: View {
    let plan: TrainingPlan, goals: [String], unit: String, weekStart: Int
    @State private var open: String?
    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack(spacing: Space.s) {
                StatTile(label: plan.schedule.count == 1 ? "Day a week" : "Days a week", value: "\(plan.schedule.count)")
                StatTile(label: "Minutes at most", value: "\(plan.minutes)")
                StatTile(label: "Rest days", value: "\(7 - plan.schedule.count)")
            }
            VStack(spacing: Space.s) {
                ForEach(plan.sessions) { s in
                    PlannedSessionCard(session: s, days: plan.schedule.filter { $0.key == s.key }.map { Day.names[$0.day] }, unit: unit, isOpen: open == s.key) { open = open == s.key ? nil : s.key }
                }
            }
            if !plan.reasons.isEmpty {
                VStack(alignment: .leading, spacing: Space.s) {
                    SectionTitle("Why this plan")
                    ForEach(plan.reasons, id: \.self) { r in Label { Text(r).style(.callout, Palette.secondary) } icon: { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Palette.yellow) } }
                }
            }
        }
        .onAppear { if open == nil { open = plan.sessions.first?.key } }
    }
}
struct PlannedSessionCard: View {
    @Environment(AppStore.self) private var store
    let session: PlannedSession, days: [String], unit: String, isOpen: Bool
    let toggle: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Button(action: toggle) {
                HStack(spacing: Space.m) {
                    IconTile(symbol: Routine(name: "", emoji: session.emoji).symbol)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(days.joined(separator: ", ")).style(.caption, Palette.yellow)
                        Text(session.name).style(.headline)
                        Text("\(session.ex.count) exercises · about \(session.minutes) min").style(.callout, Palette.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted).rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            if isOpen {
                VStack(alignment: .leading, spacing: Space.m) {
                    ForEach(session.ex) { e in
                        HStack(spacing: Space.m) {
                            ExerciseThumb(exercise: store.library[e.id], figure: store.state.body, size: 40)
                            VStack(alignment: .leading, spacing: 0) { Text(store.library.name(e.id)).style(.callout); Text(store.library.line(e, unit: unit)).style(.caption, Palette.muted) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .transition(.opacity)
            }
        }
        .card().clipped().animation(Motion.standard, value: isOpen)
    }
}

struct ReadyView: View {
    let plan: TrainingPlan
    let onDone: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var isShown = false
    var body: some View {
        VStack(spacing: Space.xl) {
            Spacer()
            Image(systemName: "checkmark").font(.system(size: 40, weight: .bold)).foregroundStyle(Palette.ink).frame(width: 96, height: 96).background(Palette.yellow, in: .circle)
                .scaleEffect(isShown || reduce ? 1 : 0.8).opacity(isShown ? 1 : 0).accessibilityHidden(true)
            VStack(spacing: Space.m) {
                Text("Your training starts here.").style(.display).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                Text(line).style(.body, Palette.secondary).multilineTextAlignment(.center)
            }
            Spacer()
            Button("Let’s get stronger", action: onDone).buttonStyle(.primary).accessibilityIdentifier("ready")
        }
        .padding(.horizontal, Space.xl).padding(.bottom, Space.l)
        .onAppear { withAnimation(Motion.calm(.spring(duration: 0.5, bounce: 0.25), reduce)) { isShown = true } }
    }
    private var line: String {
        let first = plan.schedule.first.flatMap { d in plan.sessions.first { $0.key == d.key }.map { " The week opens with \($0.name) on \(Day.names[d.day])." } } ?? ""
        return (plan.sessions.count == 1 ? "Your session is" : "Your \(plan.sessions.count) sessions are") + " saved on this iPhone." + first
    }
}
