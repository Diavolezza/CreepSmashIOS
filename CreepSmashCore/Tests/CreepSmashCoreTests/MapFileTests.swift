import XCTest
@testable import CreepSmashCore

final class MapFileTests: XCTestCase {
    private let map = CustomMap(copying: .rennbahn, name: "Eisrunde", world: .polar)

    func testValidFileIsRead() throws {
        let read = try MapFile.read(MapFile.data(for: map)).get()
        XCTAssertEqual(read.id, map.id)
        XCTAssertEqual(read.world, .polar)
    }

    func testFileOnDiskIsRead() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".creepmap")
        defer { try? FileManager.default.removeItem(at: url) }
        try MapFile.data(for: map).write(to: url)
        XCTAssertEqual(try MapFile.read(contentsOf: url).get().id, map.id)
        XCTAssertEqual(MapFile.read(contentsOf: url.appendingPathExtension("missing")), .failure(.unreadable))
    }

    func testOversizedFileIsRefusedWithoutReadingAll() throws {
        var text = map.canonicalText
        text += String(repeating: "# padding\n", count: CustomMap.maxReadBytes / 10 + 1)
        XCTAssertEqual(MapFile.read(Data(text.utf8)), .failure(.tooLarge))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(count: 10_000_000).write(to: url)
        XCTAssertEqual(MapFile.read(contentsOf: url), .failure(.tooLarge))
    }

    func testBinaryGarbageIsNotAMap() {
        var generator = SystemRandomNumberGenerator()
        let garbage = Data((0..<2000).map { _ in UInt8.random(in: 0...255, using: &generator) })
        XCTAssertEqual(MapFile.read(garbage), .failure(.notAMap))
        XCTAssertEqual(MapFile.read(Data([0, 0, 0, 0])), .failure(.notAMap))
        XCTAssertEqual(MapFile.read(Data()), .failure(.notAMap))
        XCTAssertEqual(MapFile.read(Data("hello world".utf8)), .failure(.notAMap))
    }

    func testOtherEncodings() throws {
        // UTF-16 with a byte order mark and UTF-8 with one are read (Postel), Latin-1 umlauts are not UTF-8.
        let utf16 = try XCTUnwrap(map.canonicalText.data(using: .utf16))
        XCTAssertEqual(try MapFile.read(utf16).get().id, map.id)
        XCTAssertEqual(try MapFile.read(Data([0xEF, 0xBB, 0xBF]) + MapFile.data(for: map)).get().id, map.id)
        var umlaut = map
        umlaut.name = "Schöne Runde"
        let latin1 = try XCTUnwrap(umlaut.canonicalText.data(using: .isoLatin1))
        XCTAssertEqual(MapFile.read(latin1), .failure(.notAMap))
    }

    func testNewerFormatAndBrokenMaps() {
        let newer = map.canonicalText.replacingOccurrences(of: "#!creepsmash-map 1", with: "#!creepsmash-map 9")
        XCTAssertEqual(MapFile.read(Data(newer.utf8)), .failure(.newerFormat))
        let short = CustomMap(name: "Kurz", path: [GridPoint(x: 0, y: 0), GridPoint(x: 1, y: 0)])
        guard case .failure(.invalid(let rules)) = MapFile.read(MapFile.data(for: short)) else {
            return XCTFail("a too short path is not a valid map")
        }
        XCTAssertTrue(rules.contains(.cellLength))
    }

    func testDuplicateIsFoundInEitherList() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = CustomMapStore(directory: folder)
        XCTAssertNil(store.list(containing: map.id))
        try store.save(map, to: .friends)
        XCTAssertEqual(store.list(containing: map.id), .friends)
        let other = CustomMap(copying: .blue, name: "Mein Blau")
        try store.save(other, to: .own)
        let received = try MapFile.read(MapFile.data(for: other)).get()
        XCTAssertEqual(store.list(containing: received.id), .own)
    }

    func testFileNames() {
        var named = map
        named.name = "Riff/Bucht: Teil *2*?"
        XCTAssertEqual(MapFile.fileName(for: named), "RiffBucht Teil 2.creepmap")
        named.name = "..."
        XCTAssertEqual(MapFile.fileName(for: named), "map.creepmap")
        named.name = "Eisrunde"
        XCTAssertEqual(MapFile.fileName(for: named), "Eisrunde.creepmap")
    }

    func testFilePreviewReadsWhatItCan() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("a.creepmap")
        // a draft (too short) still shows
        var draft = CustomMapTests.sampleMap()
        draft.path = Array(draft.path.prefix(5))
        try MapFile.data(for: draft).write(to: file)
        XCTAssertEqual(MapFile.readLeniently(contentsOf: file)?.path, draft.path)
        // garbage, too large, missing: nothing
        try Data([0, 1, 2, 255]).write(to: file)
        XCTAssertNil(MapFile.readLeniently(contentsOf: file))
        try Data(repeating: 65, count: CustomMap.maxReadBytes + 1).write(to: file)
        XCTAssertNil(MapFile.readLeniently(contentsOf: file))
        XCTAssertNil(MapFile.readLeniently(contentsOf: folder.appendingPathComponent("missing.creepmap")))
    }
}
