import Foundation

/// The outlines a body map is drawn from. Path data converted from MuscleMap by Melih Colpan (MIT).
public struct BodyOutline: Decodable, Sendable {
    public struct Side: Decodable, Sendable {
        /// x, y, width, height of the drawing.
        public let box: [Double]
        let parts: [String: [String]]
        /// Every part: a muscle that can be shaded, or nil for the silhouette (head, hands, feet).
        public var shapes: [(name: String, muscle: Muscle?, commands: [[Command]])] {
            parts.sorted { $0.key < $1.key }.map { ($0.key, Muscle(rawValue: $0.key), $0.value.map(Command.parse)) }
        }
    }
    public enum Command: Sendable, Equatable {
        case move(Double, Double), line(Double, Double), curve(Double, Double, Double, Double, Double, Double), close
        static func parse(_ s: String) -> [Command] {
            var out: [Command] = [], nums: [Double] = [], op: Character = " ", token = ""
            func endNumber() { if let v = Double(token) { nums.append(v) }; token = "" }
            func flush() {
                endNumber()
                switch op {
                case "M" where nums.count == 2: out.append(.move(nums[0], nums[1]))
                case "L" where nums.count == 2: out.append(.line(nums[0], nums[1]))
                case "C" where nums.count == 6: out.append(.curve(nums[0], nums[1], nums[2], nums[3], nums[4], nums[5]))
                case "Z": out.append(.close)
                default: break
                }
                nums = []
            }
            for ch in s { if ch.isLetter { flush(); op = ch } else if ch == " " { endNumber() } else { token.append(ch) } }
            flush()
            return out
        }
    }
    public let front: Side, back: Side
    private static let all: [String: BodyOutline] = ExerciseLibrary.load("body", as: [String: BodyOutline].self) ?? [:]
    public static func of(_ body: String) -> BodyOutline? { all[body] ?? all["male"] }
}
