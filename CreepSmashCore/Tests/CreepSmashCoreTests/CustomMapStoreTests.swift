import XCTest
@testable import CreepSmashCore

/// The iCloud key-value store, in memory.
final class MemoryCloud: CloudKeyValueStore {
    var values: [String: Any] = [:]
    func object(forKey key: String) -> Any? { values[key] }
    func set(_ value: Any?, forKey key: String) { values[key] = value }
    func removeObject(forKey key: String) { values[key] = nil }
    var dictionaryRepresentation: [String: Any] { values }
    func synchronize() -> Bool { true }
}

final class CustomMapStoreTests: XCTestCase {
    var folder: URL!
    var logged: [String] = []

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("maps-\(UUID().uuidString)")
        logged = []
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    func store(_ dir: URL? = nil, cloud: CloudKeyValueStore? = nil, now: Date = Date()) -> CustomMapStore {
        let s = CustomMapStore(directory: dir ?? folder, cloud: cloud, log: { [weak self] in self?.logged.append($0) },
                               now: { now })
        s.load()
        return s
    }

    func testRoundTrip() throws {
        let map = CustomMapTests.sampleMap()
        let a = store()
        let id = try a.save(map, to: .own)
        XCTAssertEqual(id, map.id)
        let b = store()
        XCTAssertEqual(b.own.map(\.id), [id])
        XCTAssertEqual(b.map(id: id)?.canonicalText, map.canonicalText)
        XCTAssertTrue(b.own[0].isValid)
        XCTAssertTrue(FileManager.default.fileExists(atPath: b.file(id, .own).path))
        XCTAssertFalse(b.file(id, .own).lastPathComponent.contains(":"))
        b.delete(id: id, from: .own)
        XCTAssertEqual(store().own, [])
    }

    func testListsAreAlphabetical() throws {
        let s = store()
        for name in ["geri 2", "Anna", "Geri 10", "Geri 1"] {
            try s.save(CustomMapTests.sampleMap(name: name), to: .own)
        }
        let expected = ["Anna", "Geri 1", "geri 2", "Geri 10"]
        XCTAssertEqual(s.own.map(\.map.name), expected)
        XCTAssertEqual(store().own.map(\.map.name), expected)
    }

    func testDraftsOnlyInOwnList() throws {
        var draft = CustomMapTests.sampleMap()
        draft.path = Array(draft.path.prefix(10))   // too short: a draft
        let s = store()
        XCTAssertNoThrow(try s.save(draft, to: .own))
        XCTAssertFalse(s.own[0].isValid)
        XCTAssertThrowsError(try s.save(draft, to: .friends))
        var outside = draft
        outside.blocked.insert(GridPoint(x: 99, y: 0))
        XCTAssertThrowsError(try s.save(outside, to: .own)) {
            XCTAssertEqual($0 as? CustomMapStore.StoreError, .refused([.coordinates, .walkLength, .buildableCells]))
        }
    }

    func testBrokenFilesAreSkipped() throws {
        let s = store()
        try s.save(CustomMapTests.sampleMap(), to: .friends)
        let dir = s.folder(.friends)
        try Data("garbage, not a map".utf8).write(to: dir.appendingPathComponent("a.creepmap"))
        try Data([0xff, 0xfe, 0x00, 0x80]).write(to: dir.appendingPathComponent("b.creepmap"))
        try Data("#!creepsmash-map 9\n".utf8).write(to: dir.appendingPathComponent("c.creepmap"))
        try Data(repeating: 0x41, count: 70_000).write(to: dir.appendingPathComponent("d.creepmap"))
        var invalid = CustomMapTests.sampleMap(name: "")
        invalid.sourceByteCount = 0
        try Data(invalid.canonicalText.utf8).write(to: dir.appendingPathComponent("e.creepmap"))
        try Data("ignored".utf8).write(to: dir.appendingPathComponent("notes.txt"))
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("f.creepmap"), withIntermediateDirectories: true)
        let again = store()
        XCTAssertEqual(again.friends.count, 1)
        XCTAssertEqual(logged.count, 6, logged.joined(separator: "\n"))
    }

    func testDuplicateIdsCountOnce() throws {
        let s = store()
        let map = CustomMapTests.sampleMap()
        try s.save(map, to: .friends)
        // the same content under another name, with a comment
        try Data(("# renamed copy\n" + map.canonicalText).utf8).write(to: s.folder(.friends).appendingPathComponent("zz.creepmap"))
        let again = store()
        XCTAssertEqual(again.friends.map(\.id), [map.id])
        XCTAssertTrue(logged.contains { $0.contains("duplicate") })
        // a friend's map that is an own map is not stored twice
        try again.save(CustomMapTests.sampleMap(name: "Mine"), to: .own)
        try again.save(CustomMapTests.sampleMap(name: "Mine"), to: .friends)
        XCTAssertEqual(again.friends.count, 1)
    }

    func testCloudMergeBetweenTwoDevices() throws {
        let cloud = MemoryCloud()
        let phoneDir = folder.appendingPathComponent("phone"), padDir = folder.appendingPathComponent("pad")
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let phone = store(phoneDir, cloud: cloud, now: t0)
        let a = try phone.save(CustomMapTests.sampleMap(name: "A"), to: .own)
        let pad = store(padDir, cloud: cloud, now: t0)
        let b = try pad.save(CustomMapTests.sampleMap(name: "B"), to: .own)
        pad.syncWithCloud()
        phone.syncWithCloud()
        XCTAssertEqual(Set(phone.own.map(\.id)), [a, b])
        XCTAssertEqual(Set(pad.own.map(\.id)), [a, b])
        XCTAssertEqual(Set(store(padDir).own.map(\.id)), [a, b])   // written to disk
        // friends' maps stay on the device
        try phone.save(CustomMapTests.sampleMap(name: "Friend"), to: .friends)
        XCTAssertEqual(cloud.values.keys.filter { $0.hasPrefix("map.") }.count, 2)

        // deleting on the phone deletes on the pad, also on a later start
        phone.delete(id: a, from: .own)
        let padLater = store(padDir, cloud: cloud, now: t0.addingTimeInterval(60))
        padLater.syncWithCloud()
        XCTAssertEqual(padLater.own.map(\.id), [b])
        XCTAssertNil(cloud.values["map." + a])
        XCTAssertNotNil(cloud.values["del." + a])
        // saved again later: back everywhere
        try padLater.save(CustomMapTests.sampleMap(name: "A"), to: .own)
        XCTAssertNil(cloud.values["del." + a])
        phone.syncWithCloud()
        XCTAssertEqual(Set(phone.own.map(\.id)), [a, b])
    }

    func testOldDeletionMarksAreRemoved() {
        let cloud = MemoryCloud()
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        cloud.values["del.u:0000000000000000"] = t.addingTimeInterval(-200 * 86_400).timeIntervalSince1970
        cloud.values["del.u:1111111111111111"] = t.addingTimeInterval(-1).timeIntervalSince1970
        store(cloud: cloud, now: t).syncWithCloud()
        XCTAssertEqual(Set(cloud.values.keys), ["del.u:1111111111111111"])
    }

    func testForeignCloudEntriesAreChecked() {
        let cloud = MemoryCloud()
        let map = CustomMapTests.sampleMap()
        cloud.values["map.u:0123456789abcdef"] = map.canonicalText          // id does not match the content
        cloud.values["map.\(map.id)x"] = 42                                   // not a text
        cloud.values["map.u:big"] = String(repeating: "x", count: 100_000)
        cloud.values["del.u:nan"] = Double.nan
        cloud.values["other"] = "something else"
        let s = store(cloud: cloud)
        s.syncWithCloud()
        XCTAssertEqual(s.own, [])
        XCTAssertEqual(logged.count, 3)
        XCTAssertEqual(cloud.values["other"] as? String, "something else")
    }
}
