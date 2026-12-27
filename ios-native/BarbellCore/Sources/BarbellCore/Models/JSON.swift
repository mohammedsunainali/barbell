import Foundation

/// Any JSON value. Used to carry fields this app does not know about through a load and a save, so
/// nothing in an imported backup is lost just because a screen for it does not exist here.
public enum JSONValue: Hashable, Sendable, Codable {
    case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }
    public var number: Double? { if case .number(let v) = self { v } else { nil } }
    public var string: String? { if case .string(let v) = self { v } else { nil } }
    public var object: [String: JSONValue]? { if case .object(let v) = self { v } else { nil } }
    public var array: [JSONValue]? { if case .array(let v) = self { v } else { nil } }
}

struct AnyKey: CodingKey, Hashable {
    var stringValue: String
    var intValue: Int? { nil }
    init(_ s: String) { stringValue = s }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { stringValue = String(intValue) }
}

/// One element that may be damaged: a bad row is dropped, never the list it sits in.
private struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

/// Reading that forgives what years of saved data contain: numbers written as strings, a missing
/// field, a null, one bad row in a list. The type of a field never decides whether a profile opens.
extension KeyedDecodingContainer {
    func num(_ k: Key) -> Double? {
        if let v = try? decodeIfPresent(Double.self, forKey: k) { return v.isFinite ? v : nil }
        if let s = try? decodeIfPresent(String.self, forKey: k), let v = Double(s), v.isFinite { return v }
        return nil
    }
    func int(_ k: Key) -> Int? { num(k).flatMap { abs($0) < 1e15 ? Int(jsRound($0)) : nil } }
    func str(_ k: Key) -> String? {
        if let v = try? decodeIfPresent(String.self, forKey: k) { return v }
        if let v = try? decodeIfPresent(Double.self, forKey: k) { return v == v.rounded() ? String(Int(v)) : String(v) }
        return nil
    }
    func flag(_ k: Key) -> Bool? {
        if let v = try? decodeIfPresent(Bool.self, forKey: k) { return v }
        return nil
    }
    func value<T: Decodable>(_ k: Key) -> T? { (try? decodeIfPresent(T.self, forKey: k)) ?? nil }
    func list<T: Decodable>(_ type: T.Type, _ k: Key) -> [T] { list(k) }
    func list<T: Decodable>(_ k: Key) -> [T] {
        ((try? decodeIfPresent([Lossy<T>].self, forKey: k)) ?? nil)?.compactMap(\.value) ?? []
    }
    /// A list, or the bare value older versions wrote in its place.
    func strings(_ k: Key) -> [String] {
        if let one = try? decodeIfPresent(String.self, forKey: k) { return one.isEmpty ? [] : [one] }
        return list(String.self, k)
    }
    func has(_ k: Key) -> Bool { contains(k) && ((try? decodeNil(forKey: k)) == false) }
}

/// JavaScript's Math.round: halves go up, also for negatives. The engine has to agree with the web
/// app to the last digit, so its rounding is used everywhere a number is stored.
@inlinable public func jsRound(_ v: Double) -> Double { (v + 0.5).rounded(.down) }
func round1(_ v: Double) -> Double { jsRound(v * 10) / 10 }

public func newID() -> String {
    String(Int(Date().timeIntervalSince1970 * 1000), radix: 36) + String((0..<5).map { _ in "0123456789abcdefghijklmnopqrstuvwxyz".randomElement()! })
}
