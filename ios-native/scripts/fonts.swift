// Rebuilds TrueType files from the web app's woff2 fonts, which iOS does not list in UIAppFonts.
//   swift ios-native/scripts/fonts.swift frontend/public/fonts ios-native/Barbell/Resources/Fonts
import CoreText
import Foundation

let (from, to) = (URL(filePath: CommandLine.arguments[1]), URL(filePath: CommandLine.arguments[2]))
func be32(_ v: UInt32) -> Data { withUnsafeBytes(of: v.bigEndian) { Data($0) } }
func be16(_ v: Int) -> Data { withUnsafeBytes(of: UInt16(v).bigEndian) { Data($0) } }
for (weight, name) in [("400", "Regular"), ("500", "Medium"), ("600", "SemiBold"), ("700", "Bold")] {
    let data = try Data(contentsOf: from.appending(path: "poppins-\(weight).woff2"))
    guard let d = CTFontManagerCreateFontDescriptorFromData(data as CFData) else { fatalError("Core Text cannot read \(weight)") }
    let font = CTFontCreateWithFontDescriptor(d, 1000, nil)
    let list = CTFontCopyAvailableTables(font, [])!   // raw tags, not numbers
    let tags = (0..<CFArrayGetCount(list)).map { UInt32(UInt(bitPattern: CFArrayGetValueAtIndex(list, $0))) }.sorted()
    let tables = tags.compactMap { t in CTFontCopyTable(font, t, []).map { (t, $0 as Data) } }
    var log = 0; while (1 << (log + 1)) <= tables.count { log += 1 }
    var head = be32(0x0001_0000) + be16(tables.count) + be16(16 << log) + be16(log) + be16(tables.count * 16 - (16 << log)), body = Data()
    let start = 12 + 16 * tables.count
    for (tag, t) in tables {
        var padded = t; while padded.count % 4 != 0 { padded.append(0) }
        let sum = stride(from: 0, to: padded.count, by: 4).reduce(UInt32(0)) { $0 &+ (UInt32(padded[$1]) << 24 | UInt32(padded[$1 + 1]) << 16 | UInt32(padded[$1 + 2]) << 8 | UInt32(padded[$1 + 3])) }
        head += be32(tag) + be32(sum) + be32(UInt32(start + body.count)) + be32(UInt32(t.count)); body += padded
    }
    let url = to.appending(path: "Poppins-\(name).ttf")
    try (head + body).write(to: url)
    let check = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor]
    let f = CTFontCreateWithFontDescriptor(check![0], 20, nil)
    var glyphs = [CGGlyph](repeating: 0, count: 8); let chars = Array("A9×–·’+%".utf16)
    CTFontGetGlyphsForCharacters(f, chars, &glyphs, 8)
    print(CTFontCopyPostScriptName(f), CTFontGetGlyphCount(f), "missing:", zip("A9×–·’+%", glyphs).filter { $1 == 0 }.map { String($0.0) })
}
