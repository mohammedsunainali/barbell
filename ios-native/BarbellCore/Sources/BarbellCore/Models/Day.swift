import Foundation

/// A calendar day, stored as "2026-12-25". Plain day arithmetic, so no time zone or clock change can
/// move a workout to another date.
public struct Day: Hashable, Comparable, Sendable, Identifiable {
    /// Days since 1 January 1970.
    public let number: Int
    public init(number: Int) { self.number = number }
    public init?(_ iso: String) {
        let p = iso.prefix(10).split(separator: "-")
        guard p.count == 3, p[0].count == 4, let y = Int(p[0]), let m = Int(p[1]), let d = Int(p[2]), (1...12).contains(m), (1...31).contains(d) else { return nil }
        self.init(year: y, month: m, day: d)
    }
    public init(year: Int, month: Int, day: Int) {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400, yoe = y - era * 400
        let doy = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        number = era * 146_097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719_468
    }
    public init(_ date: Date, calendar: Calendar = .current) {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = calendar.timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year!, month: c.month!, day: c.day!)
    }
    public static var today: Day { Day(Date()) }

    public var parts: (year: Int, month: Int, day: Int) {
        let z = number + 719_468, era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097, yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100), mp = (5 * doy + 2) / 153
        let m = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, doy - (153 * mp + 2) / 5 + 1)
    }
    public var iso: String {
        let p = parts
        func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
        let y = String(p.year)
        return String(repeating: "0", count: max(0, 4 - y.count)) + y + "-" + two(p.month) + "-" + two(p.day)
    }
    public var id: Int { number }
    /// 0 is Sunday, as in the saved data.
    public var weekday: Int { ((number + 4) % 7 + 7) % 7 }
    public var noon: Date {
        let p = parts
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
        return cal.date(from: DateComponents(year: p.year, month: p.month, day: p.day, hour: 12)) ?? .distantPast
    }
    public var utcMilliseconds: Double { Double(number) * 86_400_000 }
    public func adding(_ days: Int) -> Day { Day(number: number + days) }
    public static func < (a: Day, b: Day) -> Bool { a.number < b.number }
    /// The first day of the week this day falls in.
    public func weekStart(_ first: Int) -> Day { adding(-Day.offset(weekday, first)) }
    /// How many days a weekday sits past the start of its week.
    public static func offset(_ weekday: Int, _ first: Int) -> Int { (weekday - first + 7) % 7 }
    public static func order(_ first: Int) -> [Int] { (0..<7).map { (first + $0) % 7 } }
    public static let names = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
}

public enum Format {
    /// Weight and rep numbers: whole numbers print whole, others with at most `places` decimals.
    public static func number(_ v: Double, places: Int = 1) -> String {
        let p = pow(10, Double(places))
        return (jsRound(v * p) / p).formatted(.number.precision(.fractionLength(0...places)))
    }
    public static func clock(_ seconds: Double) -> String {
        let n = Int(max(0, jsRound(seconds)))
        return "\(n / 60):" + (n % 60 < 10 ? "0" : "") + "\(n % 60)"
    }
    public static func duration(_ seconds: TimeInterval) -> String {
        let m = Int(max(0, seconds) / 60)
        return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m) min"
    }
    /// "barbell bench press" as a title. Words after a bracket, dash or slash count as words too.
    public static func title(_ s: String) -> String {
        var out = "", start = true
        for ch in s {
            out += start && ch.isLowercase ? ch.uppercased() : String(ch)
            start = ch.isWhitespace || ch == "(" || ch == "-" || ch == "/"
        }
        return out
    }
}
