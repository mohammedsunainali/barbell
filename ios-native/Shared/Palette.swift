import SwiftUI

/// BARBELL Design System V1 colours. Every colour in the app comes from here.
enum Palette {
    static let yellow = Color(hex: 0xFFED00), yellowLight = Color(hex: 0xFFF44A), yellowDeep = Color(hex: 0xD8C800)
    static let black = Color(hex: 0x000000), surface = Color(hex: 0x111111), elevated = Color(hex: 0x1B1B1B), border = Color(hex: 0x2B2B2B)
    static let text = Color(hex: 0xFFFFFF), secondary = Color(hex: 0xD0D0D0)
    /// #888 on black is 5.9:1, and 5.3:1 on a card.
    static let muted = Color(hex: 0x8E8E8E)
    static let success = Color(hex: 0x54B66B), error = Color(hex: 0xE45B5B), info = Color(hex: 0x5D8FDB)
    /// Text and icons on yellow.
    static let ink = Color(hex: 0x050505)
}

extension Color {
    init(hex: UInt32) { self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255) }
}
