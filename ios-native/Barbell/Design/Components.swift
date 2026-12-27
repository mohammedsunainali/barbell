import BarbellCore
import SwiftUI

// MARK: Buttons

/// The one main action on a screen.
struct PrimaryButtonStyle: ButtonStyle {
    var compact = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(TextStyle.headline.font).foregroundStyle(enabled ? Palette.ink : Palette.muted)
            .multilineTextAlignment(.center)
            .padding(.horizontal, compact ? Space.l : Space.xl).padding(.vertical, compact ? Space.s : Space.m)
            .frame(maxWidth: compact ? nil : .infinity, minHeight: compact ? 44 : 52)
            .background(enabled ? (configuration.isPressed ? Palette.yellowDeep : Palette.yellow) : Palette.elevated, in: .rect(cornerRadius: Radius.card))
            .scaleEffect(configuration.isPressed && !reduce ? 0.97 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}
struct SecondaryButtonStyle: ButtonStyle {
    var compact = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(TextStyle.headline.font).foregroundStyle(enabled ? Palette.text : Palette.muted)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Space.l).padding(.vertical, compact ? Space.s : Space.m)
            .frame(maxWidth: compact ? nil : .infinity, minHeight: compact ? 44 : 52)
            .background(configuration.isPressed ? Palette.border : Palette.elevated, in: .rect(cornerRadius: Radius.card))
            .overlay { RoundedRectangle(cornerRadius: Radius.card).strokeBorder(Palette.border) }
            .scaleEffect(configuration.isPressed && !reduce ? 0.97 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}
/// Cards and rows that open something: they answer the finger without moving their neighbours.
struct PressableStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(.rect)
            .opacity(configuration.isPressed ? 0.7 : 1).scaleEffect(configuration.isPressed && !reduce ? 0.985 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}
extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { .init() }
    static var primaryCompact: PrimaryButtonStyle { .init(compact: true) }
}
extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { .init() }
    static var secondaryCompact: SecondaryButtonStyle { .init(compact: true) }
}
/// A button that is only words or a symbol. The whole 44 points around it answer, not just the letters.
struct QuietButtonStyle: ButtonStyle {
    var fills = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(minWidth: 44, minHeight: 44).frame(maxWidth: fills ? .infinity : nil).contentShape(.rect)
            .opacity(configuration.isPressed || !enabled ? 0.5 : 1).animation(Motion.press, value: configuration.isPressed)
    }
}
extension ButtonStyle where Self == QuietButtonStyle {
    static var quiet: QuietButtonStyle { .init() }
    static var quietWide: QuietButtonStyle { .init(fills: true) }
}
extension ButtonStyle where Self == PressableStyle { static var pressable: PressableStyle { .init() } }

// MARK: Surfaces

extension View {
    func card(padding: CGFloat = Space.l, selected: Bool = false) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? Palette.elevated : Palette.surface, in: .rect(cornerRadius: Radius.card))
            .overlay { RoundedRectangle(cornerRadius: Radius.card).strokeBorder(selected ? Palette.yellow : Palette.border, lineWidth: selected ? 1.5 : 1) }
    }
    /// One readable column in the middle of a wide screen; the full width of a phone.
    func column(_ width: CGFloat = 640) -> some View { frame(maxWidth: width).frame(maxWidth: .infinity) }
    /// A screen that fills the height, and scrolls when the text or the phone's side leaves too little.
    func fitsOrScrolls() -> some View { ViewThatFits(in: .vertical) { self; ScrollView { self } } }
    func page() -> some View { background(Palette.black.ignoresSafeArea()) }
    /// Glass for controls that float over content, where the system has it.
    @ViewBuilder func floating(_ radius: CGFloat = 28) -> some View {
        if #available(iOS 26, *) { glassEffect(.regular.interactive(), in: .rect(cornerRadius: radius)) }
        else { background(.ultraThinMaterial, in: .rect(cornerRadius: radius)).overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(.white.opacity(0.1)) } }
    }
}

struct SectionTitle: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }
    var body: some View { Text(text).style(.heading).accessibilityAddTraits(.isHeader).frame(maxWidth: .infinity, alignment: .leading) }
}

/// Side by side, or stacked once the text is so large that neighbours would break each other's words.
struct Row<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var size
    var spacing: CGFloat = Space.s
    @ViewBuilder let content: Content
    var body: some View {
        (size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing)) : AnyLayout(HStackLayout(spacing: spacing))) { content }
    }
}

struct StatTile: View {
    @Environment(\.dynamicTypeSize) private var size
    let label: LocalizedStringKey, value: String
    var unit: String?, icon: String?
    var body: some View {
        (size.isAccessibilitySize ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.s)) : AnyLayout(VStackLayout(alignment: .leading, spacing: Space.xs))) {
            HStack(spacing: Space.xs) {
                if let icon { Image(systemName: icon).font(.caption).foregroundStyle(Palette.yellow).accessibilityHidden(true) }
                Text(label).style(.caption, Palette.muted).lineLimit(1).minimumScaleFactor(0.8)
            }
            if size.isAccessibilitySize { Spacer(minLength: 0) }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.metric(24, .title2)).foregroundStyle(Palette.text).lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText())
                if let unit { Text(unit).style(.caption, Palette.muted).lineLimit(1) }
            }
        }
        .card(padding: Space.m).accessibilityElement(children: .combine)
    }
}

/// An SF Symbol on a dark tile. Routine icons from older plans are mapped to symbols.
struct IconTile: View {
    let symbol: String
    var size: CGFloat = 44, tint = Palette.yellow
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(tint)
            .frame(width: size, height: size).background(Palette.elevated, in: .rect(cornerRadius: size * 0.24)).accessibilityHidden(true)
    }
}
extension Routine {
    static let symbols = ["figure.strengthtraining.traditional", "dumbbell.fill", "figure.strengthtraining.functional", "figure.run", "figure.climbing", "figure.core.training", "figure.flexibility", "figure.cooldown", "figure.jumprope", "figure.rower", "bolt.fill", "flame.fill", "heart.fill", "leaf.fill"]
    var symbol: String {
        switch emoji {
        case "barbell": "figure.strengthtraining.traditional"; case "pullup": "figure.climbing"; case "legs": "figure.strengthtraining.functional"
        case "figureRun": "figure.run"; case "stretch": "figure.flexibility"; case "figureStrength": "dumbbell.fill"
        case let s? where Self.symbols.contains(s): s
        default: "dumbbell.fill"
        }
    }
}

/// A choice in a list of choices: a filter, a goal, a piece of equipment.
struct Chip: View {
    let title: String
    var icon: String?
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.footnote) }
                Text(title).font(TextStyle.callout.font).fontWeight(selected ? .semibold : .regular).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(selected ? Palette.ink : Palette.secondary).padding(.horizontal, 14).frame(minHeight: 44)
            .background(selected ? Palette.yellow : Palette.elevated, in: .capsule)
            .overlay { Capsule().strokeBorder(selected ? .clear : Palette.border) }
        }
        .buttonStyle(.pressable).accessibilityAddTraits(selected ? .isSelected : []).animation(Motion.quick, value: selected)
    }
}

/// Lays chips out in rows, like words.
nonisolated struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    private func rows(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], height: CGFloat) {
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, frames: [CGRect] = []
        for v in subviews {
            var size = v.sizeThatFits(.unspecified)
            if size.width > width { size = v.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size)); x += size.width + spacing; line = max(line, size.height)
        }
        return (frames, y + line)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 320; return CGSize(width: w, height: rows(w, subviews).height)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, f) in zip(subviews, rows(b.width, subviews).frames) { v.place(at: CGPoint(x: b.minX + f.minX, y: b.minY + f.minY), proposal: ProposedViewSize(f.size)) }
    }
}

struct ProgressRing: View {
    let value: Double
    var line: CGFloat = 5
    var body: some View {
        ZStack {
            Circle().stroke(Palette.border, lineWidth: line)
            Circle().trim(from: 0, to: min(1, max(0, value))).stroke(Palette.yellow, style: StrokeStyle(lineWidth: line, lineCap: .round)).rotationEffect(.degrees(-90))
        }
        .padding(line / 2).animation(Motion.gentle, value: value).accessibilityHidden(true)
    }
}

/// The message for a list with nothing in it, always with a way forward.
struct EmptyMessage<Actions: View>: View {
    let title: LocalizedStringKey, text: LocalizedStringKey, symbol: String
    @ViewBuilder var actions: Actions
    var body: some View {
        ContentUnavailableView {
            Label { Text(title).style(.heading) } icon: { Image(systemName: symbol).foregroundStyle(Palette.yellow) }
        } description: { Text(text).style(.callout, Palette.muted) } actions: { actions }
    }
}
extension EmptyMessage where Actions == EmptyView {
    init(title: LocalizedStringKey, text: LocalizedStringKey, symbol: String) { self.init(title: title, text: text, symbol: symbol) { EmptyView() } }
}
