import Foundation

/// Everything on disk: two JSON files, each written to a temporary file and swapped in, with the
/// previous version kept beside it. Loading never throws training away: a file that cannot be read is
/// set aside, not overwritten.
///
/// Plain files rather than SwiftData: the profile is one document that is always needed whole (the
/// progression engine reads the full log), it has to stay byte-compatible with existing backups, and
/// a person can take the file with them.
public actor DiskStore {
    public enum Origin: Sendable, Equatable {
        case fresh, saved
        /// Taken over from the earlier version of the app on this phone.
        case migrated
        /// The current file was damaged; the one before it was used.
        case recovered
        /// Nothing could be read. The damaged files were kept.
        case damaged
    }
    public struct Loaded: Sendable { public var snapshot: Snapshot, origin: Origin }

    let folder: URL, legacy: URL?
    private let fm = FileManager.default
    public init(folder: URL, legacy: URL? = nil) { self.folder = folder; self.legacy = legacy }

    /// Application Support, which is backed up and invisible to other apps. `legacy` is where the
    /// Capacitor version of the app mirrored its state.
    public static func standard() -> DiskStore {
        let fm = FileManager.default
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "Barbell", directoryHint: .isDirectory)
        return DiskStore(folder: support, legacy: fm.urls(for: .documentDirectory, in: .userDomainMask)[0].appending(path: "opengym-state.json"))
    }

    func file(_ name: String) -> URL { folder.appending(path: name) }
    private var state: URL { file("state.json") }
    private var active: URL { file("active.json") }

    public func load() -> Loaded {
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let running = readActive()
        for (url, origin) in [(state, Origin.saved), (file("state.previous.json"), .recovered)] where fm.fileExists(atPath: url.path) {
            if let s = decode(AppState.self, url) { return Loaded(snapshot: Snapshot(state: s, active: running), origin: origin) }
            setAside(url)
        }
        if hasDamaged { return Loaded(snapshot: Snapshot(active: running), origin: .damaged) }
        if let old = readLegacy() {
            // The old file stays where it is; nothing is removed until the person removes the app.
            if (try? save(old.state)) != nil, (try? save(active: old.active)) != nil { return Loaded(snapshot: old, origin: .migrated) }
            return Loaded(snapshot: old, origin: .migrated)
        }
        return Loaded(snapshot: Snapshot(active: running), origin: .fresh)
    }
    private func decode<T: Decodable>(_ t: T.Type, _ url: URL) -> T? { (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
    private func readActive() -> ActiveWorkout? {
        guard fm.fileExists(atPath: active.path) else { return nil }
        if let a = decode(ActiveWorkout.self, active) { return a }
        setAside(active)
        let before = file("active.previous.json")
        guard let a = decode(ActiveWorkout.self, before) else { return nil }
        try? fm.linkItem(at: before, to: active)   // so the next launch finds it too, even if nothing is changed until then
        return a
    }
    private func readLegacy() -> Snapshot? {
        guard let legacy, let data = try? Data(contentsOf: legacy) else { return nil }
        guard let s = try? Backup.read(data) else { try? fm.copyItem(at: legacy, to: file("damaged-old-app.json")); return nil }
        return s
    }
    private var hasDamaged: Bool { ((try? fm.contentsOfDirectory(atPath: folder.path)) ?? []).contains { $0.hasPrefix("damaged-") && $0.contains("state") } }
    private func setAside(_ url: URL) {
        try? fm.moveItem(at: url, to: file("damaged-\(Int(Date().timeIntervalSince1970 * 1000))-\(url.lastPathComponent)"))
    }

    private func write(_ data: Data, _ url: URL, previous: String) throws {
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let temporary = file(url.lastPathComponent + ".new")
        #if os(iOS)
        // Readable while the phone is locked during a workout, but not before the first unlock.
        try data.write(to: temporary, options: [.completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: temporary)
        #endif
        if fm.fileExists(atPath: url.path) {
            let old = file(previous)
            try? fm.removeItem(at: old)
            try fm.linkItem(at: url, to: old)
        }
        guard rename(temporary.path, url.path) == 0 else { throw BackupError(message: "The phone could not save your training. Free some storage and try again.") }
    }
    public func save(_ s: AppState) throws {
        let enc = JSONEncoder(); enc.outputFormatting = .withoutEscapingSlashes
        try write(enc.encode(s), state, previous: "state.previous.json")
    }
    /// The running session has its own small file, because it is written after every set.
    public func save(active a: ActiveWorkout?) throws {
        guard let a else {
            for name in ["active.json", "active.previous.json"] where fm.fileExists(atPath: file(name).path) { try fm.removeItem(at: file(name)) }
            return
        }
        try write(JSONEncoder().encode(a), active, previous: "active.previous.json")
    }
    /// The conversation with the coach. Losing it costs nothing, so a damaged file is simply dropped.
    public func loadCoach() -> [CoachMessage] { decode([CoachMessage].self, file("coach.json")) ?? [] }
    public func save(coach m: [CoachMessage]) throws { try write(JSONEncoder().encode(m), file("coach.json"), previous: "coach.previous.json") }

    /// A copy to come back to, made before an import or a reset replaces everything.
    @discardableResult public func keepCopy(_ s: Snapshot, reason: String) throws -> URL {
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = file("before-\(reason).json")
        try Backup.data(s, pretty: false).write(to: url, options: .atomic)
        return url
    }
    public func readCopy(reason: String) -> Snapshot? { (try? Data(contentsOf: file("before-\(reason).json"))).flatMap { try? Backup.read($0) } }

    /// Deletes everything, including the old app's file, so a reset really is one.
    public func erase() throws {
        if fm.fileExists(atPath: folder.path) { try fm.removeItem(at: folder) }
        if let legacy, fm.fileExists(atPath: legacy.path) { try fm.removeItem(at: legacy) }
    }
}
