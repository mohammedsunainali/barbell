import BarbellCore
import SwiftUI

/// Outlines turned into paths once per body and side.
@MainActor private enum BodyPaths {
    struct Side { let box: CGRect, shapes: [(muscle: Muscle?, path: Path)] }
    private static var cache: [String: Side] = [:]
    static func side(_ body: String, back: Bool) -> Side? {
        let key = body + (back ? "b" : "f")
        if let hit = cache[key] { return hit }
        guard let outline = BodyOutline.of(body) else { return nil }
        let s = back ? outline.back : outline.front
        let side = Side(box: CGRect(x: s.box[0], y: s.box[1], width: s.box[2], height: s.box[3]), shapes: s.shapes.map { shape in
            var p = Path()
            for piece in shape.commands { for c in piece {
                switch c {
                case .move(let x, let y): p.move(to: CGPoint(x: x, y: y))
                case .line(let x, let y): p.addLine(to: CGPoint(x: x, y: y))
                case .curve(let a, let b, let c, let d, let x, let y): p.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: a, y: b), control2: CGPoint(x: c, y: d))
                case .close: p.closeSubpath()
                }
            } }
            return (shape.muscle, p)
        })
        cache[key] = side
        return side
    }
}

/// Front and back of a body with muscles shaded from grey to yellow.
struct BodyMapView: View {
    /// 0…1 per muscle.
    let shades: [Muscle: Double]
    let figure: String
    var sides: [Bool] = [false, true]
    var tint = Palette.yellow
    var label: String?

    var body: some View {
        HStack(spacing: Space.l) {
            ForEach(sides, id: \.self) { back in
                Canvas { ctx, size in
                    guard let side = BodyPaths.side(figure, back: back) else { return }
                    let k = min(size.width / side.box.width, size.height / side.box.height)
                    ctx.translateBy(x: (size.width - side.box.width * k) / 2 - side.box.minX * k, y: (size.height - side.box.height * k) / 2 - side.box.minY * k)
                    ctx.scaleBy(x: k, y: k)
                    for (muscle, path) in side.shapes {
                        let v = muscle.flatMap { shades[$0] } ?? 0
                        ctx.fill(path, with: .color(muscle == nil ? Palette.border.opacity(0.7) : Color(hex: 0x3A3A3A)))
                        if v > 0 { ctx.fill(path, with: .color(tint.opacity(0.25 + 0.75 * min(1, v)))) }
                    }
                }
                .aspectRatio(0.55, contentMode: .fit)
            }
        }
        .accessibilityElement().accessibilityLabel(label ?? spoken)
    }
    private var spoken: String {
        let top = Muscle.allCases.filter { (shades[$0] ?? 0) > 0 }.sorted { shades[$0]! > shades[$1]! }.prefix(4).map(\.name)
        return top.isEmpty ? "Body diagram, nothing trained" : "Body diagram. Most trained: " + top.formatted(.list(type: .and))
    }
    /// Loads scaled so that the hardest-worked muscle is fully lit.
    static func shades(_ load: [Muscle: Double]) -> [Muscle: Double] {
        let top = load.values.max() ?? 0
        return top > 0 ? load.mapValues { $0 / top } : [:]
    }
}

/// A small picture for an exercise: the muscles it trains, from the side that shows them best.
struct ExerciseThumb: View {
    let exercise: Exercise?
    let figure: String
    var size: CGFloat = 52
    var body: some View {
        let m = exercise?.muscles ?? [:]
        let behind: Set<Muscle> = [.trapezius, .upperBack, .lowerBack, .gluteal, .hamstring, .triceps, .calves]
        let main = exercise?.primaryMuscles.first
        Group {
            if exercise == nil || m.isEmpty { Image(systemName: exercise?.isCardio == true ? "figure.run" : "dumbbell").font(.system(size: size * 0.4)).foregroundStyle(Palette.yellow) }
            else { BodyMapView(shades: m, figure: figure, sides: [main.map(behind.contains) ?? false]).padding(4) }
        }
        .frame(width: size, height: size).background(Palette.elevated, in: .rect(cornerRadius: Radius.small)).accessibilityHidden(true)
    }
}
