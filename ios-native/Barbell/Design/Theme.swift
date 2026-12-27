import SwiftUI
import UIKit

enum Space {
    static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16, xl: CGFloat = 24, xxl: CGFloat = 32, huge: CGFloat = 48
    static let page: CGFloat = 20
}
enum Radius { static let small: CGFloat = 8, card: CGFloat = 12, large: CGFloat = 16 }

/// The type scale. Poppins for everything that speaks, the system's fixed-width digits for numbers
/// that change under your thumb. All of it grows with Dynamic Type.
enum TextStyle {
    case display, title, heading, headline, body, callout, label, caption
    var font: Font {
        switch self {
        case .display: .custom("Poppins-Bold", size: 34, relativeTo: .largeTitle)
        case .title: .custom("Poppins-Bold", size: 26, relativeTo: .title)
        case .heading: .custom("Poppins-SemiBold", size: 19, relativeTo: .title3)
        case .headline: .custom("Poppins-SemiBold", size: 16, relativeTo: .headline)
        case .body: .custom("Poppins-Regular", size: 16, relativeTo: .body)
        case .callout: .custom("Poppins-Regular", size: 14, relativeTo: .subheadline)
        case .label: .custom("Poppins-SemiBold", size: 12, relativeTo: .caption)
        case .caption: .custom("Poppins-Medium", size: 12, relativeTo: .caption)
        }
    }
}
extension Font {
    /// Numbers in timers, set rows and tiles.
    static func metric(_ size: CGFloat, _ style: Font.TextStyle = .title, weight: Font.Weight = .bold) -> Font {
        .system(size: UIFontMetrics(forTextStyle: style.ui).scaledValue(for: size), weight: weight, design: .default).monospacedDigit()
    }
}
private extension Font.TextStyle {
    var ui: UIFont.TextStyle { switch self { case .largeTitle: .largeTitle; case .title: .title1; case .title2: .title2; case .title3: .title3; case .caption: .caption1; default: .body } }
}
extension View {
    func style(_ s: TextStyle, _ color: Color = Palette.text) -> some View { font(s.font).foregroundStyle(color) }
}

/// Motion answers a tap or shows where something went; it never plays for its own sake. With Reduce
/// Motion, movement becomes a short fade.
enum Motion {
    static let press = Animation.easeOut(duration: 0.12)
    static let quick = Animation.snappy(duration: 0.18, extraBounce: 0)
    static let standard = Animation.spring(duration: 0.28, bounce: 0)
    static let gentle = Animation.spring(duration: 0.42, bounce: 0.08)
    static let fade = Animation.easeOut(duration: 0.18)
    static func calm(_ a: Animation, _ reduce: Bool) -> Animation { reduce ? fade : a }
}

enum Appearance {
    /// Brand type in the system's own bars. Backgrounds stay untouched, so Liquid Glass keeps working.
    @MainActor static func apply() {
        func font(_ name: String, _ size: CGFloat, _ style: UIFont.TextStyle) -> UIFont { UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: .bold)) }
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: font("Poppins-Bold", 32, .largeTitle)]
        UINavigationBar.appearance().titleTextAttributes = [.font: font("Poppins-SemiBold", 16, .headline)]
    }
}
