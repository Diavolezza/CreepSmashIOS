import Foundation

/// A map as a file to share (`<name>.creepmap`) and the checks for a received one.
///
/// A received file is foreign input: at most `CustomMap.maxReadBytes` are read, the text may be UTF-8
/// (with or without a byte order mark) or UTF-16 with a byte order mark, and only a map that passes every
/// rule is offered.
public enum MapFile {
    public static let fileExtension = CustomMapStore.fileExtension

    public enum Failure: Error, Equatable, Sendable {
        /// Larger than `CustomMap.maxReadBytes`.
        case tooLarge
        /// Not text (binary data, an unknown encoding) or not a CreepSmash map.
        case notAMap
        /// Made by a newer app.
        case newerFormat
        /// A map, but with a broken line or rules it fails.
        case invalid([CustomMap.Rule])
        /// The file could not be read at all.
        case unreadable
    }

    /// The file name for sharing: the map's name without characters file systems refuse, at most 60
    /// characters, "map" if nothing is left.
    public static func fileName(for map: CustomMap) -> String {
        let refused = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters).union(.newlines)
        var name = String(String.UnicodeScalarView(map.name.unicodeScalars.filter { !refused.contains($0) }))
            .trimmingCharacters(in: .whitespaces)
        while name.hasPrefix(".") { name.removeFirst() }
        name = String(name.prefix(60)).trimmingCharacters(in: .whitespaces)
        return (name.isEmpty ? "map" : name) + "." + fileExtension
    }

    /// The content of a shared file: the canonical text.
    public static func data(for map: CustomMap) -> Data { Data(map.canonicalText.utf8) }

    /// Reads a received file, at most `CustomMap.maxReadBytes` (plus one byte to notice a larger one).
    public static func read(contentsOf url: URL) -> Result<CustomMap, Failure> {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return .failure(.unreadable) }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: CustomMap.maxReadBytes + 1) else { return .failure(.unreadable) }
        return read(data ?? Data())
    }

    /// The map in a file as far as it can be read, also when it breaks a rule (for the file preview);
    /// nil for a file that is too large, not a map or not readable.
    public static func readLeniently(contentsOf url: URL) -> CustomMap? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: CustomMap.maxReadBytes + 1), data.count <= CustomMap.maxReadBytes,
              let text = decode(data) else { return nil }
        return try? CustomMap.parse(text)
    }

    /// Checks received bytes: a valid map, or why not.
    public static func read(_ data: Data) -> Result<CustomMap, Failure> {
        guard data.count <= CustomMap.maxReadBytes else { return .failure(.tooLarge) }
        guard let text = decode(data) else { return .failure(.notAMap) }
        let map: CustomMap
        do {
            map = try CustomMap.parse(text)
        } catch CustomMapError.tooLarge {
            return .failure(.tooLarge)
        } catch CustomMapError.newerFormat {
            return .failure(.newerFormat)
        } catch CustomMapError.missingHeader {
            return .failure(.notAMap)
        } catch {
            return .failure(.invalid([]))
        }
        let failed = map.validate().filter { !$0.passed }.map(\.rule)
        return failed.isEmpty ? .success(map) : .failure(.invalid(failed))
    }

    /// UTF-8 (a byte order mark is dropped) or UTF-16 with a byte order mark; nil for anything else,
    /// also for text with NUL characters (binary data that happens to decode).
    static func decode(_ data: Data) -> String? {
        let bytes = [UInt8](data.prefix(3))
        var text: String?
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) {
            text = String(data: data.dropFirst(3), encoding: .utf8)
        } else if bytes.starts(with: [0xFF, 0xFE]) || bytes.starts(with: [0xFE, 0xFF]) {
            text = String(data: data, encoding: .utf16)
        } else {
            text = String(data: data, encoding: .utf8)
        }
        guard let text, !text.unicodeScalars.contains("\0") else { return nil }
        return text
    }
}

extension CustomMapStore {
    /// The list a map with this id is in already, nil if none.
    public func list(containing id: String) -> List? {
        if own.contains(where: { $0.id == id }) { return .own }
        if friends.contains(where: { $0.id == id }) { return .friends }
        return nil
    }
}
