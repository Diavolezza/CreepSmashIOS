import XCTest
@testable import CreepSmashCore

/// Own maps: format, canonical text, content id, validation rules and robustness against foreign input.
final class CustomMapTests: XCTestCase {
    /// A valid map: a serpentine of 5 rows (75 segments), from the left edge.
    static func sampleMap(name: String = "Annas Wiese") -> CustomMap {
        var path: [GridPoint] = []
        for (row, y) in [1, 4, 7, 10, 13].enumerated() {
            let xs = row % 2 == 0 ? Array(0...12) : Array((0...12).reversed())
            if row > 0 {   // connect to the previous row along the end column
                let x = xs[0]
                path.append(GridPoint(x: x, y: y - 2))
                path.append(GridPoint(x: x, y: y - 1))
            }
            path += xs.map { GridPoint(x: $0, y: y) }
        }
        return CustomMap(name: name, world: .space, path: path, blocked: [GridPoint(x: 15, y: 15), GridPoint(x: 14, y: 0)],
                         decorations: [GridPoint(x: 5, y: 2): 1, GridPoint(x: 9, y: 5): 3])
    }

    func result(_ map: CustomMap, _ rule: CustomMap.Rule) -> CustomMap.RuleResult {
        map.validate().first { $0.rule == rule }!
    }

    func failed(_ map: CustomMap) -> [CustomMap.Rule] {
        map.validate().filter { !$0.passed }.map(\.rule)
    }

    // MARK: Format

    func testSampleIsValidAndRunsInTheSimulation() throws {
        let map = Self.sampleMap()
        XCTAssertEqual(failed(map), [])
        XCTAssertTrue(map.isValid)
        let game = try map.gameMap()
        XCTAssertEqual(game.id, map.id)
        XCTAssertTrue(game.blocked.contains(GridPoint(x: 5, y: 2)))   // decoration blocks
        XCTAssertFalse(game.isBuildable(GridPoint(x: 9, y: 5)))
        let match = LocalMatch(map: game, playerName: "A", opponents: [.normal])
        for _ in 0..<2_000 { match.advance() }
        XCTAssertGreaterThan(match.game.tick, 1_000)
    }

    func testRoundTripAndCanonicalText() throws {
        let map = Self.sampleMap()
        let text = map.canonicalText
        let read = try CustomMap.parse(text)
        XCTAssertEqual(read.canonicalText, text)
        XCTAssertEqual(read.id, map.id)
        XCTAssertEqual(read.name, map.name)
        XCTAssertEqual(read.world, .space)
        XCTAssertEqual(read.path, map.path)
        XCTAssertEqual(read.decorations, map.decorations)
        XCTAssertEqual(read.blocked, map.blocked)
        XCTAssertTrue(text.hasPrefix("#!creepsmash-map 1\n#!name Annas Wiese\n#!world space\n"))
    }

    func testOldParserReadsTheSameCells() throws {
        let map = Self.sampleMap()
        let old = try GameMap.parse(name: "x", text: map.canonicalText)
        XCTAssertEqual(old.path, map.path)
        XCTAssertEqual(old.blocked, map.allBlocked)
    }

    func testSameMapGivesSameTextWhateverTheOrderInTheFile() throws {
        let a = """
        #!creepsmash-map 1
        # a comment
        #!world SPACE
        3;4
        #!deco planet 1;1
        1;1
        #!name  Test\t
        0,0
        1,0
        """
        let b = """
        #!name Test
        0,0
        #!deco planet 1;1
        1,0
        #!creepsmash-map 1
        #!world space
        1;1
        3;4
        """
        XCTAssertEqual(try CustomMap.parse(a).canonicalText, try CustomMap.parse(b).canonicalText)
        XCTAssertEqual(try CustomMap.parse(a).id, try CustomMap.parse(b).id)
    }

    func testIdIsStableAndHasTheAgreedForm() {
        let id = Self.sampleMap().id
        XCTAssertTrue(id.hasPrefix("u:"))
        XCTAssertEqual(id.count, 18)
        XCTAssertTrue(id.dropFirst(2).allSatisfy { "0123456789abcdef".contains($0) })
        // A fixed value: the id must be the same on every device and in every app version.
        XCTAssertEqual(CustomMap(name: "A", path: [GridPoint(x: 0, y: 0), GridPoint(x: 1, y: 0)]).id, "u:31b904417df57ea0")
        var other = Self.sampleMap()
        other.world = .volcano
        XCTAssertNotEqual(other.id, id)
    }

    func testUnicodeNamesAreNormalized() throws {
        let composed = CustomMap(name: "Caf\u{E9} 🏰", path: Self.sampleMap().path)
        let decomposed = CustomMap(name: "Cafe\u{301} 🏰", path: Self.sampleMap().path)
        XCTAssertEqual(composed.id, decomposed.id)
        XCTAssertEqual(try CustomMap.parse(decomposed.canonicalText).name, "Caf\u{E9} 🏰")
        XCTAssertTrue(result(composed, .name).passed)
        XCTAssertEqual(result(composed, .name).actual, 6)
    }

    func testUnknownWorldLinesAndObstaclesAreTolerated() throws {
        let text = """
        #!creepsmash-map 1
        #!world lava-deluxe
        #!future something new
        #!deco palmtree 2;2
        #!deco igloo 3;3
        #!deco pond 4;4
        2;2
        map_blue.jpg
        SET_ALPHA_BACKGROUND_COLOR:OFF
        0,0
        1,0
        """
        let map = try CustomMap.parse(text)
        XCTAssertEqual(map.world, .meadow)
        // unknown and other worlds' obstacles become slot 1 of the map's world; known ones keep theirs
        XCTAssertEqual(map.decorations, [GridPoint(x: 2, y: 2): 1, GridPoint(x: 3, y: 3): 1, GridPoint(x: 4, y: 4): 4])
        XCTAssertEqual(map.blocked, [])
        XCTAssertEqual(map.allBlocked, [GridPoint(x: 2, y: 2), GridPoint(x: 3, y: 3), GridPoint(x: 4, y: 4)])
        XCTAssertTrue(map.canonicalText.contains("#!deco tree 2;2\n#!deco tree 3;3\n#!deco pond 4;4\n"))
        XCTAssertEqual(map.path.count, 2)
    }

    func testObstacleNamesPerWorld() throws {
        // world given after the obstacles: names are resolved in the map's world
        let map = try CustomMap.parse("#!creepsmash-map 1\n#!deco rock 1;1\n#!deco smokestack 2;2\n#!world volcano\n")
        XCTAssertEqual(map.decorations, [GridPoint(x: 1, y: 1): 3, GridPoint(x: 2, y: 2): 4])
        for world in CustomMap.World.allCases {
            XCTAssertEqual(world.objects.count, 4)
            XCTAssertEqual(Set(world.objects).count, 4)
            XCTAssertEqual(world.slot(of: world.objects[2].uppercased()), 3)
        }
        var m = CustomMap(name: "x", path: [], decorations: [GridPoint(x: 0, y: 0): 7, GridPoint(x: 1, y: 0): 2])
        XCTAssertEqual(m.decorations[GridPoint(x: 0, y: 0)], 1)   // slots outside 1…4 become 1
        m.decorations[GridPoint(x: 2, y: 0)] = -3
        XCTAssertEqual(m.decorations[GridPoint(x: 2, y: 0)], 1)
    }

    func testSwitchingTheWorldKeepsTheSlots() throws {
        var map = Self.sampleMap()
        XCTAssertEqual(map.object(at: GridPoint(x: 5, y: 2)), "asteroid")
        XCTAssertEqual(map.object(at: GridPoint(x: 9, y: 5)), "planet")
        map.switchWorld(to: .ocean)
        XCTAssertEqual(map.object(at: GridPoint(x: 5, y: 2)), "reef")
        XCTAssertEqual(map.object(at: GridPoint(x: 9, y: 5)), "buoy")
        XCTAssertEqual(try CustomMap.parse(map.canonicalText).decorations, map.decorations)
        XCTAssertNil(map.object(at: GridPoint(x: 15, y: 15)))   // plain blocked cell
        XCTAssertTrue(map.isValid)
    }

    func testNewerFormatIsRefusedWithItsOwnError() {
        XCTAssertThrowsError(try CustomMap.parse("#!creepsmash-map 2\n0,0\n1,0")) {
            XCTAssertEqual($0 as? CustomMapError, .newerFormat(2))
        }
    }

    func testTextWithoutHeaderOrWithWrongValuesIsRefused() {
        XCTAssertThrowsError(try CustomMap.parse(GameMap.builtInText)) { XCTAssertEqual($0 as? CustomMapError, .missingHeader) }
        for bad in ["#!creepsmash-map one", "#!creepsmash-map 0", "#!creepsmash-map 1\n1,x", "#!creepsmash-map 1\n1;2;3",
                    "#!creepsmash-map 1\n#!deco tree", "#!creepsmash-map 1\n#!deco tree 1,2", "#!creepsmash-map 1\n5000,1",
                    "#!creepsmash-map 1\n99999999999999999999999,1", "#!creepsmash-map 1\n,", "#!creepsmash-map 1\nAnna, Bert"] {
            XCTAssertThrowsError(try CustomMap.parse(bad), bad) {
                guard case .invalidLine = $0 as? CustomMapError else { return XCTFail("\(bad): \($0)") }
            }
        }
    }

    func testHugeInputIsNotRead() {
        let huge = "#!creepsmash-map 1\n" + String(repeating: "# filler\n", count: 10_000)
        XCTAssertThrowsError(try CustomMap.parse(huge)) {
            guard case .tooLarge = $0 as? CustomMapError else { return XCTFail("\($0)") }
        }
        let longLine = "#!creepsmash-map 1\n" + String(repeating: "7", count: 30_000) + ",1"
        XCTAssertThrowsError(try CustomMap.parse(longLine)) {
            guard case .invalidLine(2, let excerpt) = $0 as? CustomMapError else { return XCTFail("\($0)") }
            XCTAssertEqual(excerpt.count, 40)
        }
    }

    func testDuplicateLines() throws {
        let map = Self.sampleMap()
        var text = map.canonicalText
        text += "#!name Other\n#!world polar\n15;15\n15;15\n#!deco wreck 5;2\n#!creepsmash-map 1\n"
        let read = try CustomMap.parse(text)
        XCTAssertEqual(read.name, map.name)           // first one counts
        XCTAssertEqual(read.world, .space)
        XCTAssertEqual(read.decorations[GridPoint(x: 5, y: 2)], 1)
        XCTAssertEqual(read.allBlocked, map.allBlocked)
        XCTAssertEqual(read.id, map.id)
    }

    func testWindowsLineEndings() throws {
        let map = Self.sampleMap()
        let read = try CustomMap.parse(map.canonicalText.replacingOccurrences(of: "\n", with: "\r\n"))
        XCTAssertEqual(read.id, map.id)
    }

    // MARK: Rules

    func testEveryRuleIsReportedInOrder() {
        XCTAssertEqual(Self.sampleMap().validate().map(\.rule), CustomMap.Rule.allCases)
    }

    func testSizeRule() throws {
        var text = Self.sampleMap().canonicalText
        text += String(repeating: "# padding padding padding\n", count: 400)
        let map = try CustomMap.parse(text)
        XCTAssertEqual(failed(map), [.size])
        XCTAssertEqual(result(map, .size).actual, text.utf8.count)
        XCTAssertEqual(result(map, .size).limit, 0...8192)
    }

    func testCoordinateRule() {
        var map = Self.sampleMap()
        map.blocked.insert(GridPoint(x: 16, y: 3))
        map.decorations[GridPoint(x: -1, y: 3)] = 2
        XCTAssertEqual(failed(map), [.coordinates])
        XCTAssertEqual(result(map, .coordinates).actual, 2)
        XCTAssertThrowsError(try map.gameMap()) { XCTAssertEqual($0 as? CustomMapError, .invalid([.coordinates])) }
    }

    func testStartOnEdgeRule() {
        var map = Self.sampleMap()
        map.path.removeFirst()   // starts at (1,1)
        XCTAssertEqual(failed(map), [.startOnEdge])
        map.path.insert(GridPoint(x: 15, y: 8), at: 0)
        XCTAssertFalse(failed(map).contains(.startOnEdge))
        XCTAssertFalse(result(CustomMap(name: "x", path: []), .startOnEdge).passed)
    }

    func testCellLengthRule() {
        func path(_ points: [(Int, Int)]) -> [GridPoint] { points.map { GridPoint(x: $0.0, y: $0.1) } }
        var map = Self.sampleMap()
        // ×4 lanes: 6 points, 5 steps, 21 cells – long enough
        map.path = path([(0, 0), (4, 0), (8, 0), (12, 0), (12, 4), (12, 8)])
        XCTAssertEqual(result(map, .cellLength).actual, 21)
        XCTAssertTrue(result(map, .cellLength).passed)
        // 19 cells are too short
        map.path = path([(0, 0), (4, 0), (8, 0), (12, 0), (12, 4), (12, 6)])
        XCTAssertEqual(result(map, .cellLength).actual, 19)
        XCTAssertFalse(result(map, .cellLength).passed)
        // a jump counts only the cell it lands on, a diagonal step one cell
        XCTAssertEqual(GameMap.cellLength(of: path([(0, 0), (1, 0), (5, 3), (6, 4)])), 4)
        // laps count every time: 121 cells fail, 120 pass
        var loop: [GridPoint] = []
        while loop.count < 121 { loop += path([(0, 0), (1, 0), (1, 1), (0, 1)]) }
        map.path = Array(loop.prefix(121))
        XCTAssertFalse(result(map, .cellLength).passed)
        map.path = Array(loop.prefix(120))
        XCTAssertTrue(result(map, .cellLength).passed)
    }

    func testTheLongestDrawableMapIsFarBelowTheSizeLimit() {
        // 120 cells (one path point each), 40 obstacles, longest name
        var map = CustomMap(name: String(repeating: "W", count: 24),
                            path: (0..<120).map { GridPoint(x: $0 % 16, y: $0 / 16) })
        for i in 0..<CustomMap.maxBlocked { map.decorations[GridPoint(x: i % 16, y: 15 - i / 16)] = 4 }
        XCTAssertLessThan(map.canonicalText.utf8.count, CustomMap.maxBytes / 2)
    }

    func testEveryBuiltInMapFitsTheLengthRule() {
        for map in GameMap.all { XCTAssertTrue(CustomMap.cellLengthLimit.contains(map.cellLength), map.id) }
    }

    func testStepRules() {
        let base = Self.sampleMap()
        var map = base
        // A fast lane of 4 cells is fine, 5 is not.
        map.path = [GridPoint(x: 0, y: 1), GridPoint(x: 4, y: 1)]
        XCTAssertEqual(result(map, .steps).actual, 0)
        map.path = [GridPoint(x: 0, y: 1), GridPoint(x: 5, y: 1)]
        XCTAssertEqual(result(map, .steps).actual, 1)
        map.path = [GridPoint(x: 0, y: 1), GridPoint(x: 0, y: 1)]   // standing still
        XCTAssertEqual(result(map, .steps).actual, 1)
        map.path = [GridPoint(x: 0, y: 1), GridPoint(x: 1, y: 2)]   // diagonal
        XCTAssertEqual(result(map, .steps).actual, 0)
        XCTAssertEqual(result(map, .jumps).actual, 0)
        // Jumps: at most 4.
        let jump = [GridPoint(x: 0, y: 0), GridPoint(x: 7, y: 9)]
        map.path = Array([[GridPoint]](repeating: jump, count: 3).joined())   // 5 steps, all jumps
        XCTAssertEqual(result(map, .jumps).actual, 5)
        XCTAssertFalse(result(map, .jumps).passed)
        map.path = Array(map.path.prefix(5))
        XCTAssertTrue(result(map, .jumps).passed)
    }

    func testBlockedRules() {
        var map = Self.sampleMap()
        map.blocked.insert(GridPoint(x: 3, y: 4))          // on the path
        XCTAssertEqual(failed(map), [.blockedOffPath])
        map = Self.sampleMap()
        map.path.insert(GridPoint(x: 4, y: 1), at: 0)       // a fast lane (4,1)→(0,1)… covers (1…3,1)
        map.path.insert(GridPoint(x: 0, y: 1), at: 0)
        map.path.remove(at: 1)
        map.decorations[GridPoint(x: 2, y: 1)] = 4
        XCTAssertTrue(failed(map).contains(.blockedOffPath))
        map = Self.sampleMap()
        // Rows 14 and 15 and the right column are off the sample path.
        let free = (0..<16).map { GridPoint(x: $0, y: 15) } + (0..<16).map { GridPoint(x: $0, y: 14) } + (2..<14).map { GridPoint(x: 15, y: $0) }
        map.blocked = Set(free.prefix(38))                   // with the two decorations: 40
        XCTAssertTrue(result(map, .blockedCount).passed)
        XCTAssertEqual(result(map, .blockedCount).actual, 40)
        map.blocked = Set(free.prefix(39))
        XCTAssertFalse(result(map, .blockedCount).passed)
    }

    func testBuildableCellsRule() {
        // A path through the top three rows: only rows 3 and 4 are in range (row 5 is 60 px away).
        let path = (0...15).map { GridPoint(x: $0, y: 0) } + (0...15).reversed().map { GridPoint(x: $0, y: 1) }
            + (0...15).map { GridPoint(x: $0, y: 2) }
        var map = CustomMap(name: "Rand", path: path)
        XCTAssertEqual(failed(map), [.buildableCells])
        XCTAssertEqual(result(map, .buildableCells).actual, 32)
        // Blocked cells in range count against it.
        map = Self.sampleMap()
        let before = result(map, .buildableCells).actual
        map.blocked.insert(GridPoint(x: 1, y: 2))
        XCTAssertEqual(result(map, .buildableCells).actual, before - 1)
        XCTAssertTrue(result(map, .buildableCells).passed)
    }

    func testNameRule() {
        XCTAssertEqual(failed(Self.sampleMap(name: "")), [.name])
        XCTAssertEqual(failed(Self.sampleMap(name: "   ")), [.name])
        XCTAssertEqual(failed(Self.sampleMap(name: String(repeating: "x", count: 24))), [])
        XCTAssertEqual(failed(Self.sampleMap(name: String(repeating: "x", count: 25))), [.name])
        XCTAssertEqual(failed(Self.sampleMap(name: "a\nb")), [.name])
        XCTAssertEqual(failed(Self.sampleMap(name: "a\u{7}b")), [.name])
        // The canonical text of such a map still has one line per entry.
        let text = Self.sampleMap(name: "a\nb\r\nc").canonicalText
        XCTAssertTrue(text.contains("#!name abc\n"))
        XCTAssertEqual(try CustomMap.parse(text).name, "abc")
        // Characters, not bytes: 24 emoji are fine.
        XCTAssertEqual(failed(Self.sampleMap(name: String(repeating: "👩‍👩‍👧", count: 24))), [])
    }

    // MARK: Robustness

    func testGarbageNeverCrashes() {
        var rng = SplitMix(seed: 42)
        let alphabet = Array("0123456789,;#! -\n\r\tabcxyz.jpgé🏰\u{0}\u{FEFF}") + ["#!creepsmash-map 1\n", "#!deco tree ", "#!name ", "\n15,15\n"]
            .flatMap { Array($0) }
        for round in 0..<2_000 {
            let length = Int(rng.next() % 400)
            var text = round % 2 == 0 ? "#!creepsmash-map 1\n" : ""
            for _ in 0..<length { text.append(alphabet[Int(rng.next() % UInt64(alphabet.count))]) }
            if let map = try? CustomMap.parse(text) {
                _ = map.validate()
                _ = map.id
                if map.isValid { XCTAssertNoThrow(try map.gameMap()) }
                XCTAssertEqual(try? CustomMap.parse(map.canonicalText).id, map.id, text)
            }
        }
    }

    func testRandomBytes() {
        var rng = SplitMix(seed: 7)
        for _ in 0..<500 {
            let bytes = (0..<Int(rng.next() % 2_000)).map { _ in UInt8(truncatingIfNeeded: rng.next()) }
            let text = "#!creepsmash-map 1\n" + String(decoding: bytes, as: UTF8.self)
            if let map = try? CustomMap.parse(text) { _ = map.validate() }
        }
    }

    func testFarCoordinatesStayCheap() throws {
        // The largest readable coordinates on long straight steps: validation must not walk them cell by cell.
        var text = "#!creepsmash-map 1\n"
        for i in 0..<3_000 { text += i % 2 == 0 ? "-999,-999\n" : "999,-999\n" }
        let map = try CustomMap.parse(text)
        let start = Date()
        let failed = failed(map)
        XCTAssertLessThan(Date().timeIntervalSince(start), 1)
        XCTAssertTrue(failed.contains(.coordinates))
        XCTAssertTrue(failed.contains(.size))
    }

    func testNegativeAndLargeNumbers() throws {
        let map = try CustomMap.parse("#!creepsmash-map 1\n-1,0\n0,0\n-0,1\n+3;4\n999;999")
        XCTAssertEqual(map.path.first, GridPoint(x: -1, y: 0))
        XCTAssertEqual(result(map, .coordinates).actual, 2)
    }

    // MARK: Built-in maps

    /// Reports which rules the built-in maps would fail (the maps are not changed, the rules not loosened).
    func testBuiltInMapsAgainstTheRules() {
        var report: [String] = []
        for builtIn in GameMap.all {
            let map = CustomMap(copying: builtIn)
            let failed = map.validate().filter { !$0.passed }
            let text = failed.map { "\($0.rule.rawValue)=\($0.actual) (limit \($0.limit.lowerBound)…\($0.limit.upperBound))" }
            let values = map.validate().map { "\($0.rule.rawValue) \($0.actual)" }.joined(separator: ", ")
            report.append("\(builtIn.id): " + (text.isEmpty ? "ok" : text.joined(separator: ", ")) + " | " + values)
        }
        print("BUILT-IN MAP REPORT\n" + report.joined(separator: "\n"))
        // All 14 pass today (13.12.2026); a rule change that excludes one of them should be a conscious decision.
        XCTAssertTrue(GameMap.all.allSatisfy { CustomMap(copying: $0).isValid }, report.joined(separator: "\n"))
    }
}

extension GameMap {
    /// A text in the original format (no header).
    static let builtInText = "map_blue.jpg\n0,0\n1,0\n2,0\n"
}
