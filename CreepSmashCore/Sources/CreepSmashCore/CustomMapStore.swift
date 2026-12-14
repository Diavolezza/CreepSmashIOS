import Foundation

/// A key-value store shared between the player's devices: `NSUbiquitousKeyValueStore` in the app, an
/// in-memory dictionary in the tests.
public protocol CloudKeyValueStore: AnyObject {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
    func removeObject(forKey key: String)
    var dictionaryRepresentation: [String: Any] { get }
    @discardableResult func synchronize() -> Bool
}

#if canImport(Darwin)
extension NSUbiquitousKeyValueStore: CloudKeyValueStore {}
#endif

/// The player's own maps and the maps received from friends, as text files `<id>.creepmap` in two folders.
///
/// Every file is foreign input: it is parsed and checked again on every read. A file that cannot be
/// parsed is skipped and logged. From friends only valid maps are kept; own maps may be unfinished
/// (drafts of the editor), but never larger than the size rule or with coordinates outside the board.
/// The file name does not count: the id is computed from the content, and of two files with the same
/// content only one is used.
///
/// Own maps are mirrored to the player's other devices through a `CloudKeyValueStore`: the key
/// `map.<id>` holds the canonical text, `del.<id>` the time of a deletion (so a device that was offline
/// deletes it too). Maps are 1–2 KB; the store allows 1 MB and 1024 keys.
public final class CustomMapStore {
    public enum List: String, CaseIterable, Sendable {
        case own, friends
    }

    public struct Entry: Equatable, Sendable {
        public let id: String
        public let map: CustomMap
        public let isValid: Bool
        public let modified: Date
    }

    public static let fileExtension = "creepmap"
    static let mapKeyPrefix = "map."
    static let deletionKeyPrefix = "del."
    /// Deletion marks older than this are removed from the cloud store.
    static let deletionLifetime: TimeInterval = 180 * 86_400
    /// Keys left free in the cloud store for other uses.
    static let maxCloudKeys = 1000
    static let maxCloudBytes = 1_000_000

    public let directory: URL
    private let cloud: CloudKeyValueStore?
    private let log: (String) -> Void
    private let now: () -> Date
    private let fileManager = FileManager.default

    /// Both lists always in alphabetical order of the map names (as the player reads them), then by id.
    public private(set) var own: [Entry] = [] { didSet { own = Self.ordered(own) } }
    public private(set) var friends: [Entry] = [] { didSet { friends = Self.ordered(friends) } }

    static func ordered(_ entries: [Entry]) -> [Entry] {
        entries.sorted {
            switch $0.map.name.localizedStandardCompare($1.map.name) {
            case .orderedAscending: true
            case .orderedDescending: false
            case .orderedSame: $0.id < $1.id
            }
        }
    }

    /// - Parameters:
    ///   - directory: the folder that holds the two list folders (Application Support in the app).
    ///   - cloud: mirror for own maps, nil = only this device.
    public init(directory: URL, cloud: CloudKeyValueStore? = nil, log: @escaping (String) -> Void = { _ in },
                now: @escaping () -> Date = Date.init) {
        self.directory = directory
        self.cloud = cloud
        self.log = log
        self.now = now
    }

    public func entries(_ list: List) -> [Entry] { list == .own ? own : friends }

    // MARK: Test games

    /// Gameplay ids (`CustomMap.gameplayID`) of the maps with a finished test game. Only what the game
    /// plays counts: renaming a map or switching its world keeps the mark, moving a path point or a blocked
    /// cell gives a map without it, which has to be played again before it can be shared.
    public private(set) var played: Set<String> = []
    private var playedFile: URL { directory.appendingPathComponent("played.txt") }

    public func isPlayed(_ map: CustomMap) -> Bool { played.contains(map.gameplayID) }

    /// Marks a map as played to the end (win or loss) in a test game.
    public func markPlayed(_ map: CustomMap) {
        guard played.insert(map.gameplayID).inserted else { return }
        writePlayed()
    }

    private func writePlayed() {
        let text = played.sorted().joined(separator: "\n")
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try? Data(text.utf8).write(to: playedFile, options: .atomic)
    }

    /// Reads the marks: one id per line; anything that is not an id is skipped. Marks of earlier versions
    /// (content ids "u:…") are turned into gameplay ids of the own maps they name (after reading those).
    private func loadPlayed() {
        guard let data = try? Data(contentsOf: playedFile), data.count <= 256 * 1024 else { return }
        played = Set(String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline).map(String.init)
            .filter { ($0.hasPrefix("u:") || $0.hasPrefix("g:")) && $0.count == 18 })
    }

    private func migratePlayed() {
        let old = played.filter { $0.hasPrefix("u:") }
        guard !old.isEmpty else { return }
        played.subtract(old)
        for id in old { if let map = own.first(where: { $0.id == id })?.map { played.insert(map.gameplayID) } }
        writePlayed()
    }

    /// A map by id, own maps first.
    public func map(id: String) -> CustomMap? {
        (own.first { $0.id == id } ?? friends.first { $0.id == id })?.map
    }

    func folder(_ list: List) -> URL { directory.appendingPathComponent(list.rawValue, isDirectory: true) }

    func file(_ id: String, _ list: List) -> URL {
        // "u:" is not allowed in file names everywhere.
        folder(list).appendingPathComponent(id.replacingOccurrences(of: ":", with: "-") + "." + Self.fileExtension)
    }

    // MARK: Reading

    /// Reads both folders again.
    public func load() {
        loadPlayed()
        own = read(.own)
        friends = read(.friends)
        migratePlayed()
    }

    private func read(_ list: List) -> [Entry] {
        guard let names = try? fileManager.contentsOfDirectory(atPath: folder(list).path) else { return [] }
        var entries: [Entry] = []
        var seen: Set<String> = []
        // sorted: the same file wins on every start
        for name in names.sorted() where name.hasSuffix("." + Self.fileExtension) {
            let url = folder(list).appendingPathComponent(name)
            guard let entry = entry(at: url, list: list) else { continue }
            guard seen.insert(entry.id).inserted else {
                log("custom maps: \(list.rawValue)/\(name) is a duplicate of \(entry.id), skipped")
                continue
            }
            entries.append(entry)
        }
        return entries
    }

    private func entry(at url: URL, list: List) -> Entry? {
        let attributes = try? fileManager.attributesOfItem(atPath: url.path)
        let size = (attributes?[.size] as? NSNumber)?.intValue ?? 0
        guard size <= CustomMap.maxReadBytes, let data = try? Data(contentsOf: url) else {
            log("custom maps: \(list.rawValue)/\(url.lastPathComponent) too large or unreadable, skipped")
            return nil
        }
        guard let text = String(data: data, encoding: .utf8) else {
            log("custom maps: \(list.rawValue)/\(url.lastPathComponent) is not UTF-8, skipped")
            return nil
        }
        do {
            let map = try CustomMap.parse(text)
            guard let entry = makeEntry(map, list: list, modified: attributes?[.modificationDate] as? Date ?? .distantPast) else {
                log("custom maps: \(list.rawValue)/\(url.lastPathComponent) fails the rules, skipped")
                return nil
            }
            return entry
        } catch {
            log("custom maps: \(list.rawValue)/\(url.lastPathComponent) unreadable (\(error)), skipped")
            return nil
        }
    }

    /// nil if the map may not be in that list.
    private func makeEntry(_ map: CustomMap, list: List, modified: Date) -> Entry? {
        let results = map.validate()
        let valid = results.allSatisfy(\.passed)
        let safe = results.allSatisfy { $0.passed || ($0.rule != .size && $0.rule != .coordinates) }
        guard list == .own ? safe : valid else { return nil }
        return Entry(id: map.id, map: map, isValid: valid, modified: modified)
    }

    // MARK: Changing

    public enum StoreError: Error, Equatable {
        /// The map may not go into that list (friends: not valid; own: too large or off the board).
        case refused([CustomMap.Rule])
        case writeFailed
    }

    /// Saves a map (as canonical text) and returns its id. An own map is mirrored to the other devices.
    /// A friend's map that is also an own map is not stored twice.
    @discardableResult
    public func save(_ map: CustomMap, to list: List) throws -> String {
        var map = map
        map.sourceByteCount = 0   // the stored text is the canonical one
        guard let entry = makeEntry(map, list: list, modified: now()) else {
            throw StoreError.refused(map.validate().filter { !$0.passed }.map(\.rule))
        }
        if list == .friends, own.contains(where: { $0.id == entry.id }) { return entry.id }
        try write(map.canonicalText, id: entry.id, list: list)
        var entries = entries(list).filter { $0.id != entry.id }
        entries.insert(entry, at: 0)
        set(entries, list)
        if list == .own { upload(entry) }
        return entry.id
    }

    /// Deletes a map from a list; deleting an own map deletes it on the other devices too.
    public func delete(id: String, from list: List) {
        try? fileManager.removeItem(at: file(id, list))
        // The mark goes with the last own map that plays like this one.
        if list == .own, let map = own.first(where: { $0.id == id })?.map,
           !own.contains(where: { $0.id != id && $0.map.gameplayID == map.gameplayID }),
           played.remove(map.gameplayID) != nil {
            writePlayed()
        }
        set(entries(list).filter { $0.id != id }, list)
        if list == .own, let cloud {
            cloud.removeObject(forKey: Self.mapKeyPrefix + id)
            cloud.set(now().timeIntervalSince1970, forKey: Self.deletionKeyPrefix + id)
        }
    }

    /// Saves an edited own map in place of its earlier version (a new id unless nothing changed) and
    /// returns the new id. The earlier version is deleted, also on the other devices.
    @discardableResult
    public func replace(_ oldID: String?, with map: CustomMap) throws -> String {
        let id = try save(map, to: .own)
        if let oldID, oldID != id { delete(id: oldID, from: .own) }
        return id
    }

    private func set(_ entries: [Entry], _ list: List) {
        if list == .own { own = entries } else { friends = entries }
    }

    private func write(_ text: String, id: String, list: List) throws {
        do {
            try fileManager.createDirectory(at: folder(list), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file(id, list), options: .atomic)
        } catch {
            log("custom maps: writing \(id) failed: \(error)")
            throw StoreError.writeFailed
        }
    }

    // MARK: Cloud

    private func upload(_ entry: Entry) {
        guard let cloud else { return }
        let all = cloud.dictionaryRepresentation
        let key = Self.mapKeyPrefix + entry.id
        let text = entry.map.canonicalText
        let used = all.reduce(0) { $0 + $1.key.utf8.count + (($1.value as? String)?.utf8.count ?? 8) }
        guard all[key] != nil || (all.count < Self.maxCloudKeys && used + key.utf8.count + text.utf8.count <= Self.maxCloudBytes) else {
            log("custom maps: iCloud store full, \(entry.id) stays on this device")
            return
        }
        cloud.set(text, forKey: key)
        cloud.removeObject(forKey: Self.deletionKeyPrefix + entry.id)
    }

    /// Merges own maps with the cloud store: maps from other devices are saved here, maps only here are
    /// uploaded, maps deleted elsewhere (after their last change here) are deleted here. Call at start
    /// and whenever the store reports a change from outside.
    public func syncWithCloud() {
        guard let cloud else { return }
        let all = cloud.dictionaryRepresentation
        var deletions: [String: Date] = [:]
        for (key, value) in all where key.hasPrefix(Self.deletionKeyPrefix) {
            guard let seconds = value as? Double ?? (value as? NSNumber)?.doubleValue, seconds.isFinite else { continue }
            let date = Date(timeIntervalSince1970: seconds)
            if now().timeIntervalSince(date) > Self.deletionLifetime {
                cloud.removeObject(forKey: key)
            } else {
                deletions[String(key.dropFirst(Self.deletionKeyPrefix.count))] = date
            }
        }
        // deleted elsewhere after the last change here
        for entry in own {
            if let deleted = deletions[entry.id], deleted >= entry.modified, all[Self.mapKeyPrefix + entry.id] == nil {
                try? fileManager.removeItem(at: file(entry.id, .own))
                own.removeAll { $0.id == entry.id }
                log("custom maps: \(entry.id) was deleted on another device")
            }
        }
        // from other devices: checked like every foreign map
        for (key, value) in all where key.hasPrefix(Self.mapKeyPrefix) {
            let id = String(key.dropFirst(Self.mapKeyPrefix.count))
            guard !own.contains(where: { $0.id == id }) else { continue }
            guard let text = value as? String, text.utf8.count <= CustomMap.maxReadBytes,
                  let map = try? CustomMap.parse(text), map.id == id,
                  let entry = makeEntry(map, list: .own, modified: now()) else {
                log("custom maps: iCloud entry \(key) unreadable or not matching its id, ignored")
                continue
            }
            if (try? write(map.canonicalText, id: id, list: .own)) != nil {
                own.insert(entry, at: 0)
            }
        }
        // only here: upload (unless deleted elsewhere later than changed here, handled above)
        for entry in own where all[Self.mapKeyPrefix + entry.id] == nil {
            upload(entry)
        }
        cloud.synchronize()
    }
}
