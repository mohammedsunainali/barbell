import BarbellCore
import SwiftUI

struct Option: Identifiable, Hashable { let id: String, title: String; var detail: String?, symbol: String? }

enum Copy {
    static let goals: [Option] = zip(PlanChoices.goals, [("figure.highintensity.intervaltraining", "Get stronger and fitter"), ("figure.strengthtraining.traditional", "Build size and shape"), ("flame.fill", "Keep muscle while losing fat"), ("dumbbell.fill", "Add muscle overall"), ("figure.flexibility", "Last longer, move better"), ("heart.fill", "A bit of everything")]).map { Option(id: $0, title: $0, detail: $1.1, symbol: $1.0) }
    static let levels: [Option] = zip(PlanChoices.levels, ["New to training, or back after a long break", "Training regularly for some months", "Training for years, and confident with the big lifts"]).map { Option(id: $0, title: $0, detail: $1) }
    static let places: [Option] = zip(PlanChoices.places, [("building.2.fill", "Machines, racks and free weights"), ("house.fill", "With whatever you have"), ("sun.max.fill", "Parks, tracks and open space"), ("shuffle", "The plan uses what you can always reach")]).map { Option(id: $0, title: $0, detail: $1.1, symbol: $1.0) }
    static let kit: [Option] = [("dumbbell", "Dumbbells", "dumbbell.fill"), ("barbell", "Barbell and plates", "figure.strengthtraining.traditional"), ("bench", "Bench", "rectangle.split.1x2"), ("bar", "Pull-up bar", "figure.climbing"), ("kettlebell", "Kettlebell", "scalemass.fill"), ("band", "Resistance bands", "link"), ("cable", "Cable machine", "arrow.up.and.down"), ("machine", "Weight machines", "gearshape.fill"), ("cardio", "Cardio machines", "figure.run.treadmill")].map { Option(id: $0.0, title: $0.1, symbol: $0.2) }
    static let limits: [Option] = [("knees", "Knees"), ("lower back", "Lower back"), ("shoulders", "Shoulders"), ("wrists", "Wrists"), ("impact", "Jumping")].map { Option(id: $0.0, title: $0.1) }
}

/// One answer as a full-width row. `rank` shows the order goals were picked in.
struct OptionRow: View {
    let option: Option, selected: Bool
    var multiple = false, rank: Int?, disabled = false
    let action: () -> Void
    @ScaledMetric private var mark: CGFloat = 24
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.m) {
                if let s = option.symbol, !size.isAccessibilitySize { IconTile(symbol: s, size: 40, tint: selected ? Palette.yellow : Palette.secondary) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title).style(.headline)
                    if let d = option.detail { Text(d).style(.callout, Palette.muted) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                ZStack {
                    RoundedRectangle(cornerRadius: multiple ? 7 : mark / 2).fill(selected ? Palette.yellow : .clear)
                    RoundedRectangle(cornerRadius: multiple ? 7 : mark / 2).strokeBorder(selected ? .clear : Palette.muted, lineWidth: 1.5)
                    if selected { if let rank { Text("\(rank)").font(TextStyle.label.font) } else { Image(systemName: "checkmark").font(.caption.weight(.bold)) } }
                }
                .foregroundStyle(Palette.ink).frame(width: mark, height: mark)
            }
            .frame(minHeight: 44).card(padding: Space.m, selected: selected).opacity(disabled ? 0.45 : 1)
        }
        .buttonStyle(.pressable).disabled(disabled).animation(Motion.quick, value: selected)
        .accessibilityElement(children: .combine).accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton).accessibilityValue(rank.map { "Priority \($0)" } ?? "")
        .accessibilityIdentifier("option-\(option.id)")
    }
}

struct OptionList: View {
    let options: [Option], chosen: String?
    let pick: (String) -> Void
    var body: some View { VStack(spacing: Space.s) { ForEach(options) { o in OptionRow(option: o, selected: chosen == o.id) { pick(o.id) } } }.sensoryFeedback(.selection, trigger: chosen) }
}

struct NameQuestion: View {
    @Binding var name: String
    let submit: () -> Void
    @FocusState private var focused: Bool
    var body: some View {
        TextField("Your name", text: $name).font(TextStyle.heading.font).textContentType(.givenName).textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(.continue)
            .focused($focused).onSubmit(submit).padding(.horizontal, Space.l).frame(minHeight: 56)
            .background(Palette.surface, in: .rect(cornerRadius: Radius.card)).overlay { RoundedRectangle(cornerRadius: Radius.card).strokeBorder(focused ? Palette.yellow : Palette.border, lineWidth: focused ? 1.5 : 1) }
            .task { focused = true }.accessibilityIdentifier("name")
    }
}
struct GoalsQuestion: View {
    @Binding var profile: Profile
    var body: some View {
        VStack(spacing: Space.s) {
            ForEach(Copy.goals) { g in
                let i = profile.goals.firstIndex(of: g.id)
                OptionRow(option: g, selected: i != nil, multiple: true, rank: i.map { $0 + 1 }, disabled: i == nil && profile.goals.count >= PlanChoices.maxGoals) { profile.toggle(goal: g.id) }
            }
        }
        .sensoryFeedback(.selection, trigger: profile.goals)
    }
}
struct EquipmentQuestion: View {
    @Binding var kit: [String]
    var body: some View {
        VStack(spacing: Space.s) {
            ForEach(Copy.kit) { k in OptionRow(option: k, selected: kit.contains(k.id), multiple: true) { if let i = kit.firstIndex(of: k.id) { kit.remove(at: i) } else { kit.append(k.id) } } }
        }
        .sensoryFeedback(.selection, trigger: kit)
    }
}
struct NumberGrid: View {
    let values: [Int], chosen: Int?
    let unit: (Int) -> String
    let pick: (Int) -> Void
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.m), count: 3), spacing: Space.m) {
            ForEach(values, id: \.self) { v in
                let on = chosen == v
                Button { pick(v) } label: {
                    VStack(spacing: 0) { Text("\(v)").font(.metric(32, .title)); Text(unit(v)).font(TextStyle.callout.font) }
                        .foregroundStyle(on ? Palette.ink : Palette.text).frame(maxWidth: .infinity, minHeight: 96)
                        .background(on ? Palette.yellow : Palette.surface, in: .rect(cornerRadius: Radius.card)).overlay { RoundedRectangle(cornerRadius: Radius.card).strokeBorder(on ? .clear : Palette.border) }
                }
                .buttonStyle(.pressable).animation(Motion.quick, value: on).accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("number-\(v)")
            }
        }
        .sensoryFeedback(.selection, trigger: chosen)
    }
}

/// A labelled number with its unit. It keeps what is typed until it makes sense as a number.
struct NumberField: View {
    let label: LocalizedStringKey, unit: String
    @Binding var value: Double?
    var range: ClosedRange<Double> = 0...999
    @State private var text = ""
    @FocusState private var focused: Bool
    var body: some View {
        HStack {
            Text(label).style(.body); Spacer()
            TextField("—", text: $text).keyboardType(.decimalPad).multilineTextAlignment(.trailing).font(.metric(18, .body)).focused($focused).frame(maxWidth: 110)
            Text(unit).style(.callout, Palette.muted).frame(minWidth: 24, alignment: .leading)
        }
        .frame(minHeight: 44).card(padding: Space.m).contentShape(.rect).onTapGesture { focused = true }
        .onAppear { text = value.map { Format.number($0) } ?? "" }
        .onChange(of: text) { _, t in
            let v = Self.parse(t)
            value = v.flatMap { range.contains($0) ? $0 : nil }
        }
        .accessibilityElement(children: .combine)
        .toolbar { if focused { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { focused = false } } } }
    }
    static func parse(_ t: String) -> Double? { Double(t.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)).flatMap { $0.isFinite ? $0 : nil } }
}

struct BodyQuestion: View {
    @Environment(AppStore.self) private var store
    @Binding var profile: Profile
    var body: some View {
        VStack(spacing: Space.m) {
            Picker("Weight unit", selection: Binding { store.state.unit } set: { u in store.setUnit(u) }) { Text("Kilograms").tag("kg"); Text("Pounds").tag("lb") }.pickerStyle(.segmented)
            NumberField(label: "Body weight", unit: store.state.unit, value: Binding { store.state.bodyweight.last { $0.d == Day.today.iso }?.w } set: { store.logBodyWeight($0) }, range: 20...500).id(store.state.unit)
            NumberField(label: "Height", unit: "cm", value: $profile.heightCm, range: 90...260)
            VStack(alignment: .leading, spacing: Space.s) {
                Text("Body diagram").style(.callout, Palette.muted)
                Picker("Body diagram", selection: Binding { store.state.body } set: { b in store.update { $0.body = b } }) { Text("Male").tag("male"); Text("Female").tag("female") }.pickerStyle(.segmented)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
struct PreferencesQuestion: View {
    @Environment(AppStore.self) private var store
    @Binding var profile: Profile
    enum List: String, Identifiable { case prefer, avoid; var id: String { rawValue } }
    @State private var picking: List?
    var body: some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            FlowLayout { ForEach(Copy.limits) { l in Chip(title: l.title, selected: profile.limits.contains(l.id)) { if let i = profile.limits.firstIndex(of: l.id) { profile.limits.remove(at: i) } else { profile.limits.append(l.id) } } } }
            chosen("Exercises you like", $profile.preferEx, .prefer)
            chosen("Exercises to avoid", $profile.avoidEx, .avoid)
        }
        .sheet(item: $picking) { l in
            ExercisePicker(title: l == .prefer ? "Exercises you like" : "Exercises to avoid", excluding: Set(profile.preferEx + profile.avoidEx)) { id in if l == .prefer { profile.preferEx.append(id) } else { profile.avoidEx.append(id) } }
        }
    }
    private func chosen(_ title: LocalizedStringKey, _ ids: Binding<[String]>, _ list: List) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(title).style(.headline)
            FlowLayout {
                ForEach(ids.wrappedValue, id: \.self) { id in Chip(title: store.library.name(id), icon: "xmark", selected: true) { ids.wrappedValue.removeAll { $0 == id } }.accessibilityHint("Removes it") }
                Chip(title: "Add", icon: "plus", selected: false) { picking = list }
            }
        }
    }
}
struct ScheduleQuestion: View {
    @Binding var profile: Profile
    let weekStart: Int
    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            WeekdayPicker(days: $profile.weekdays, weekStart: weekStart)
            if let n = profile.daysPerWeek, profile.weekdays.count != n { Button("Use a spread week") { profile.choose(days: n) }.buttonStyle(.secondaryCompact) }
            Label("Reminders are off. You can turn them on in Profile.", systemImage: "bell.slash").style(.callout, Palette.muted)
        }
    }
}
struct WeekdayPicker: View {
    @Environment(\.dynamicTypeSize) private var size
    @Binding var days: [Int]
    let weekStart: Int
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Day.order(weekStart), id: \.self) { d in
                let on = days.contains(d)
                Button { if on { days.removeAll { $0 == d } } else { days = (days + [d]).sorted() } } label: {
                    Text(Day.names[d].prefix(size.isAccessibilitySize ? 1 : 3)).font(TextStyle.label.font).minimumScaleFactor(0.7).lineLimit(1).foregroundStyle(on ? Palette.ink : Palette.secondary)
                        .frame(maxWidth: .infinity, minHeight: 56).background(on ? Palette.yellow : Palette.surface, in: .rect(cornerRadius: Radius.small)).overlay { RoundedRectangle(cornerRadius: Radius.small).strokeBorder(on ? .clear : Palette.border) }
                }
                .buttonStyle(.pressable).accessibilityLabel(Day.names[d]).accessibilityAddTraits(on ? .isSelected : []).animation(Motion.quick, value: on)
            }
        }
        .sensoryFeedback(.selection, trigger: days)
    }
}
extension AppStore {
    func setUnit(_ u: String) {
        guard u != state.unit else { return }
        let a = active?.converted(to: u)
        update { $0 = $0.converted(to: u) }
        if let a { setActive(a) }
    }
    /// One weigh-in per day: today's is replaced, never repeated.
    func logBodyWeight(_ w: Double?, on day: Day = .today) {
        update { s in
            s.bodyweight.removeAll { $0.d == day.iso }
            if let w, w > 0 { s.bodyweight.append(BodyWeight(d: day.iso, w: w, t: (Date().timeIntervalSince1970 * 1000).rounded())); s.bodyweight.sort { $0.d < $1.d } }
        }
    }
}
