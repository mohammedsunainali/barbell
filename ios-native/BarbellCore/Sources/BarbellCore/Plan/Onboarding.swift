import Foundation

public enum OnboardingStep: String, CaseIterable, Sendable, Identifiable {
    case welcome, name, goals, experience, place, equipment, days, minutes, body, prefs, schedule, plan
    public var id: String { rawValue }
    /// Questions that can be left unanswered.
    public var isOptional: Bool { [.name, .body, .prefs].contains(self) }
    /// Building a new plan later skips what only a first run needs.
    public static let rebuild: [OnboardingStep] = [.goals, .experience, .place, .equipment, .days, .minutes, .prefs, .schedule, .plan]
}

public enum Onboarding {
    public static let version = 4, nameMax = 40

    public static func steps(rebuild: Bool) -> [OnboardingStep] { rebuild ? OnboardingStep.rebuild : OnboardingStep.allCases }
    public static func next(_ s: OnboardingStep, rebuild: Bool = false) -> OnboardingStep? {
        let l = steps(rebuild: rebuild); return l.firstIndex(of: s).flatMap { $0 + 1 < l.count ? l[$0 + 1] : nil }
    }
    public static func previous(_ s: OnboardingStep, rebuild: Bool = false) -> OnboardingStep? {
        let l = steps(rebuild: rebuild); return l.firstIndex(of: s).flatMap { $0 > 0 ? l[$0 - 1] : nil }
    }
    /// 0…1 over the questions; nil where no bar belongs.
    public static func progress(_ s: OnboardingStep, rebuild: Bool = false) -> Double? {
        let l = steps(rebuild: rebuild).filter { $0 != .welcome && $0 != .plan }
        return l.firstIndex(of: s).map { Double($0 + 1) / Double(l.count) }
    }
    /// Someone with training on the phone is never sent through onboarding.
    public static func isNeeded(_ s: AppState) -> Bool { !s.onboarding.complete && !s.hasTraining }
    public static func resume(_ p: OnboardingProgress) -> OnboardingStep { OnboardingStep(rawValue: p.step) ?? .welcome }

    public static func clean(name: String) -> String {
        String(name.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(nameMax))
    }
    /// Whether a required question has an answer.
    public static func answered(_ s: OnboardingStep, _ p: Profile) -> Bool {
        switch s {
        case .goals: !p.goals.isEmpty
        case .experience: p.experience != nil
        case .place: p.environment != nil
        case .days: p.daysPerWeek != nil
        case .minutes: p.duration != nil
        case .schedule: p.weekdays.count == p.daysPerWeek
        default: true
        }
    }
}

public extension Profile {
    /// First tap is the most important goal. A fourth tap does nothing.
    mutating func toggle(goal: String) {
        if let i = goals.firstIndex(of: goal) { goals.remove(at: i) } else if goals.count < PlanChoices.maxGoals { goals.append(goal) }
    }
    /// Choosing a place suggests its equipment, unless the person already edited the list.
    mutating func choose(place: String) {
        if environment != place { equipment = PlanChoices.kit(for: place) }
        environment = place
    }
    mutating func choose(days: Int) {
        daysPerWeek = min(6, max(1, days))
        if weekdays.count != daysPerWeek { weekdays = PlanChoices.defaultDays[daysPerWeek!]! }
    }
}
public extension AppState {
    /// Makes the onboarding equipment the library filter, under one profile that a rebuild updates.
    /// The filter goes on for anyone without a full gym. The same answers again leave it as the person set it,
    /// and a skipped question hides nothing.
    mutating func applyEquipment(_ from: Profile) {
        let p = EquipmentProfile(id: "eq-plan", name: "My equipment", equipment: PlanChoices.libraryEquipment(from.equipment ?? []))
        if activeEquipId != p.id || equipProfiles.first(where: { $0.id == p.id })?.equipment != p.equipment {
            equipFilterOn = from.equipment != nil && from.environment != "Gym"
        }
        if let i = equipProfiles.firstIndex(where: { $0.id == p.id }) { equipProfiles[i].equipment = p.equipment } else { equipProfiles.append(p) }
        activeEquipId = p.id
    }
}
