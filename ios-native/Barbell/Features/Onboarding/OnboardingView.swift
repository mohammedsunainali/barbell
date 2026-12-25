import BarbellCore
import SwiftUI

/// First launch, and "build a new plan" later. Every answer is saved as it is given, so closing the
/// app half-way continues at the same question. A rebuild keeps its answers to itself until the plan
/// is accepted.
struct OnboardingView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduce
    var rebuild = false
    let onDone: () -> Void
    @State private var step = OnboardingStep.welcome
    @State private var forward = true
    @State private var hasMoved = false
    @State private var draft = Profile()
    @State private var isLoaded = false
    @State private var saved: TrainingPlan?

    var body: some View {
        ZStack {
            if let saved { ReadyView(plan: saved, onDone: onDone).transition(.opacity) }
            else if isLoaded {
                switch step {
                case .welcome: WelcomeView(isFirst: !hasMoved) { go(.name) }.transition(hasMoved ? change : .identity)
                case .plan: PlanPreviewStep(profile: $draft, rebuild: rebuild, back: back, edit: { go(.goals, forward: false) }, manual: finishByHand, accepted: accepted).transition(change)
                default: QuestionView(step: step, rebuild: rebuild, profile: $draft, back: back, next: next).id(step).transition(change)
                }
            }
        }
        .animation(Motion.calm(Motion.standard, reduce), value: step).animation(Motion.calm(Motion.gentle, reduce), value: saved)
        .page()
        .onAppear {
            guard !isLoaded else { return }
            draft = store.state.personalization; step = rebuild ? .goals : Onboarding.resume(store.state.onboarding); isLoaded = true
        }
        .onChange(of: draft) { _, new in if !rebuild, isLoaded { store.update { $0.personalization = new } } }
    }
    /// The next question arrives from the side it lives on, over a short distance.
    private var change: AnyTransition {
        reduce ? .opacity : .asymmetric(insertion: .offset(x: forward ? 28 : -28).combined(with: .opacity), removal: .opacity)
    }
    private func go(_ s: OnboardingStep, forward f: Bool = true) {
        forward = f; step = s; hasMoved = true
        if !rebuild { store.update { $0.onboarding.step = s.rawValue; $0.onboarding.version = Onboarding.version } }
        store.feedback.play(.select)
    }
    private func next() { if let n = Onboarding.next(step, rebuild: rebuild) { go(n) } }
    private func back() { if let p = Onboarding.previous(step, rebuild: rebuild) { go(p, forward: false) } else { onDone() } }
    private func finishByHand() {
        store.update { $0.applyEquipment(draft.equipment ?? []); $0.onboarding.complete = true }
        store.tab = .plan; onDone()
    }
    private func accepted(_ plan: TrainingPlan) {
        store.feedback.play(.success)
        if rebuild { onDone() } else { saved = plan }
    }
}

private struct WelcomeView: View {
    /// Straight after launch the mark rises from where the launch screen left it.
    let isFirst: Bool
    let start: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var isShown = false
    @State private var middle: CGFloat = 0
    @State private var legal: LegalPage?
    var body: some View {
        content
            .onGeometryChange(for: CGFloat.self) { g in g.frame(in: .global).minY - g.safeAreaInsets.top + (g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom) / 2 } action: { middle = $0 }
            .task {
                if isFirst, !reduce { try? await Task.sleep(for: .milliseconds(120)) }
                withAnimation(isFirst ? Motion.calm(.spring(duration: 0.55, bounce: 0.15), reduce) : Motion.calm(Motion.gentle, reduce)) { isShown = true }
            }
            .sheet(item: $legal) { page in NavigationStack { LegalView(page: page).toolbar { ToolbarItem(placement: .confirmationAction) { DismissButton() } } } }
    }
    private var content: some View {
        VStack(spacing: 0) {
            Spacer(minLength: Space.l)
            VStack(spacing: Space.xl) {
                Image(.brandIcon).resizable().scaledToFit().frame(width: 120, height: 120).accessibilityHidden(true)
                    .visualEffect { [rises = isFirst && !isShown && !reduce && middle > 0, middle] c, g in c.offset(y: rises ? middle - g.frame(in: .global).midY : 0) }
                VStack(spacing: Space.s) {
                    Text("Welcome to BARBELL").style(.display).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                    Text("Your workout. Your progress.").style(.body, Palette.secondary)
                }
                .opacity(isShown ? 1 : 0).offset(y: isShown || reduce ? 0 : 10).animation(Motion.calm(Motion.gentle.delay(isFirst ? 0.2 : 0), reduce), value: isShown)
            }
            Spacer(minLength: Space.l)
            VStack(spacing: Space.m) {
                Button("Get started", action: start).buttonStyle(.primary).accessibilityIdentifier("get-started")
                Text("No account needed.").style(.callout, Palette.secondary)
                HStack(spacing: Space.xs) {
                    Button("Terms") { legal = .terms }.frame(minHeight: 44)
                    Text("·")
                    Button("Privacy") { legal = .privacy }.frame(minHeight: 44)
                }
                .font(TextStyle.callout.font).foregroundStyle(Palette.muted).buttonStyle(.plain)
            }
            .opacity(isShown ? 1 : 0)
        }
        .padding(.horizontal, Space.xl).padding(.bottom, Space.s).column().fitsOrScrolls()
    }
}
struct DismissButton: View {
    @Environment(\.dismiss) private var dismiss
    var title: LocalizedStringKey = "Done"
    var body: some View { Button(title) { dismiss() } }
}

struct OnboardingHeader: View {
    let step: OnboardingStep, rebuild: Bool
    let back: () -> Void
    var skip: (() -> Void)?
    var body: some View {
        HStack(spacing: Space.m) {
            Button("Back", systemImage: "chevron.left", action: back).labelStyle(.iconOnly).font(.body.weight(.semibold)).foregroundStyle(Palette.text).frame(width: 44, height: 44).contentShape(.rect).accessibilityIdentifier("back")
            let value = Onboarding.progress(step, rebuild: rebuild) ?? 1
            Capsule().fill(Palette.elevated).frame(height: 4)
                .overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(Palette.yellow).frame(width: g.size.width * value) } }
                .animation(Motion.standard, value: value)
                .accessibilityElement().accessibilityLabel("Questions").accessibilityValue(value.formatted(.percent.precision(.fractionLength(0))))
            if let skip { Button("Skip", action: skip).style(.callout, Palette.secondary).frame(minWidth: 44, minHeight: 44).accessibilityIdentifier("skip") } else { Color.clear.frame(width: 44, height: 44) }
        }
        .padding(.horizontal, Space.s)
    }
}

/// Title, answers, and the one button, always within reach of the thumb.
struct OnboardingPage<Content: View, Footer: View>: View {
    let title: String, subtitle: String?
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer
    @AccessibilityFocusState private var titleFocused: Bool
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text(title).style(.title).accessibilityAddTraits(.isHeader).accessibilityFocused($titleFocused)
                    if let subtitle { Text(subtitle).style(.body, Palette.secondary) }
                }
                .fixedSize(horizontal: false, vertical: true)
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Space.page).padding(.vertical, Space.l).column()
        }
        .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) { VStack(spacing: Space.s) { footer }.padding(.horizontal, Space.page).padding(.top, Space.m).padding(.bottom, Space.s).column().background(Palette.black) }
        .onAppear { titleFocused = true }
    }
}

private struct QuestionView: View {
    @Environment(AppStore.self) private var store
    let step: OnboardingStep, rebuild: Bool
    @Binding var profile: Profile
    let back: () -> Void, next: () -> Void

    var body: some View {
        let ok = Onboarding.answered(step, profile)
        VStack(spacing: 0) {
            OnboardingHeader(step: step, rebuild: rebuild, back: back, skip: step.isOptional ? { if step == .name { profile.displayName = "" }; next() } : nil)
            OnboardingPage(title: title, subtitle: subtitle) {
                switch step {
                case .name: NameQuestion(name: $profile.displayName, submit: advance)
                case .goals: GoalsQuestion(profile: $profile)
                case .experience: OptionList(options: Copy.levels, chosen: profile.experience) { profile.experience = $0 }
                case .place: OptionList(options: Copy.places, chosen: profile.environment) { profile.choose(place: $0) }
                case .equipment: EquipmentQuestion(kit: Binding { profile.equipment ?? [] } set: { profile.equipment = $0 })
                case .days: NumberGrid(values: Array(1...6), chosen: profile.daysPerWeek, unit: { $0 == 1 ? "day" : "days" }) { profile.choose(days: $0) }
                case .minutes: NumberGrid(values: PlanChoices.minutes, chosen: profile.duration, unit: { _ in "min" }) { profile.duration = $0 }
                case .body: BodyQuestion(profile: $profile)
                case .prefs: PreferencesQuestion(profile: $profile)
                case .schedule: ScheduleQuestion(profile: $profile, weekStart: store.state.weekStart)
                default: EmptyView()
                }
            } footer: {
                Button(step == .schedule ? "Build my plan" : "Continue", action: advance).buttonStyle(.primary).disabled(!ok).accessibilityIdentifier("continue")
            }
        }
    }
    private func advance() {
        guard Onboarding.answered(step, profile) else { return }
        if step == .name { profile.displayName = Onboarding.clean(name: profile.displayName) }
        if step == .equipment, profile.equipment == nil { profile.equipment = [] }
        next()
    }
    private var title: String {
        switch step {
        case .name: "What should we call you?"
        case .goals: "What are your fitness goals?"
        case .experience: "How experienced are you?"
        case .place: "Where do you usually train?"
        case .equipment: "What equipment can you use?"
        case .days: "How often can you train?"
        case .minutes: "How much time do you have?"
        case .body: "A few details about you"
        case .prefs: "Anything to work around?"
        case .schedule: "Which days suit you?"
        default: ""
        }
    }
    private var subtitle: String? {
        switch step {
        case .name: "Used only to greet you in the app."
        case .goals: "Choose up to \(PlanChoices.maxGoals). The first one shapes your plan most."
        case .experience: "This sets which exercises you start with."
        case .equipment: "Leave everything off to train with body weight only."
        case .days: "Pick a number you can keep most weeks."
        case .minutes: "For one session, rest included."
        case .body: "Optional. They stay on this iPhone and do not change your plan."
        case .prefs: "Optional. BARBELL leaves out the exercises that load these areas hardest. This is not medical advice."
        case .schedule: profile.weekdays.count == profile.daysPerWeek ? "You can move a session any time." : "Choose \(profile.daysPerWeek ?? 0). You have \(profile.weekdays.count) selected."
        default: nil
        }
    }
}
