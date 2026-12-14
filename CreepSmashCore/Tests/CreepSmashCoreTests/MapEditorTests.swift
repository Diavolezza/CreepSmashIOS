import XCTest
@testable import CreepSmashCore

final class MapEditorTests: XCTestCase {
    private func p(_ x: Int, _ y: Int) -> GridPoint { GridPoint(x: x, y: y) }

    private func empty() -> MapEditor { MapEditor(map: CustomMap(name: "Test", path: [])) }

    /// Draws a stroke through the given cells as one gesture.
    private func stroke(_ e: inout MapEditor, _ cells: [GridPoint]) {
        e.beginStroke()
        for c in cells { e.drawPath(to: c) }
        e.endStroke()
    }

    func testCuttingACornerMakesACornerNotADiagonal() {
        var e = empty()
        e.beginStroke()
        e.drawPath(to: p(0, 3))
        e.drawPath(to: p(2, 3))
        // the finger moves right and a bit down and skips the corner cell (2,4)…
        e.drawPath(to: p(3, 4), heading: (x: 1, y: 0.5))
        e.endStroke()
        // …the path goes straight on first, then down
        XCTAssertEqual(e.map.path, [p(0, 3), p(1, 3), p(2, 3), p(3, 3), p(3, 4)])
        // coming down and cutting to the left: down first
        var f = empty()
        f.beginStroke()
        f.drawPath(to: p(5, 0))
        f.drawPath(to: p(5, 2))
        f.drawPath(to: p(4, 3), heading: (x: -0.4, y: 1))
        f.endStroke()
        XCTAssertEqual(f.map.path, [p(5, 0), p(5, 1), p(5, 2), p(5, 3), p(4, 3)])
    }

    func testAClearlyDiagonalDragStaysDiagonal() {
        var e = empty()
        e.beginStroke()
        e.drawPath(to: p(0, 3))
        e.drawPath(to: p(1, 4), heading: (x: 1, y: 0.9))
        e.drawPath(to: p(2, 5), heading: (x: 0.8, y: 1))
        e.endStroke()
        XCTAssertEqual(e.map.path, [p(0, 3), p(1, 4), p(2, 5)])
    }

    func testCornerNeverStepsBack() {
        var e = empty()
        e.beginStroke()
        e.drawPath(to: p(0, 3))
        e.drawPath(to: p(1, 3))
        e.endStroke()
        // back to the left and down: (0,3) is where the path came from, so the corner is (1,4)
        e.beginStroke()
        e.drawPath(to: p(0, 4), heading: (x: -1, y: 0.3))
        e.endStroke()
        XCTAssertEqual(e.map.path, [p(0, 3), p(1, 3), p(1, 4), p(0, 4)])
    }

    func testOnlyAStraightDiagonalStrokeDrawsDiagonals() {
        XCTAssertTrue(MapEditor.drawsDiagonal(recent: (x: 1, y: 1), before: nil))
        XCTAssertTrue(MapEditor.drawsDiagonal(recent: (x: 1, y: 0.8), before: (x: 0.9, y: 1)))
        XCTAssertFalse(MapEditor.drawsDiagonal(recent: (x: 0.7, y: 0.7), before: (x: 1, y: 0.1)), "rounded corner")
        XCTAssertFalse(MapEditor.drawsDiagonal(recent: (x: 1, y: 1), before: (x: -1, y: 1)), "zigzag")
        XCTAssertFalse(MapEditor.drawsDiagonal(recent: (x: 1, y: 0.3), before: nil))
    }

    func testStartMustBeOnTheEdge() {
        var e = empty()
        XCTAssertFalse(e.drawPath(to: p(5, 5)))
        XCTAssertTrue(e.drawPath(to: p(0, 5)))
        XCTAssertEqual(e.map.path, [p(0, 5)])
    }

    func testAppendFillsStraightGapsAndIgnoresOthers() {
        var e = empty()
        stroke(&e, [p(0, 3), p(4, 3)])
        XCTAssertEqual(e.map.path, (0...4).map { p($0, 3) })
        stroke(&e, [p(6, 4)])   // not on a line: ignored
        XCTAssertEqual(e.map.path.last, p(4, 3))
        stroke(&e, [p(6, 5)])   // diagonal
        XCTAssertEqual(e.map.path.suffix(2), [p(5, 4), p(6, 5)])
    }

    func testDraggingBackRemovesTheLastStep() {
        var e = empty()
        stroke(&e, [p(0, 0), p(3, 0), p(2, 0), p(1, 0)])
        XCTAssertEqual(e.map.path, [p(0, 0), p(1, 0)])
    }

    func testUndoRedoPerStroke() {
        var e = empty()
        stroke(&e, [p(0, 2), p(3, 2)])
        stroke(&e, [p(3, 5)])
        XCTAssertEqual(e.map.path.count, 7)
        e.undo()
        XCTAssertEqual(e.map.path.count, 4)
        e.undo()
        XCTAssertEqual(e.map.path, [])
        XCTAssertFalse(e.canUndo)
        e.redo()
        XCTAssertEqual(e.map.path.count, 4)
        stroke(&e, [p(4, 2)])   // a new change drops the redo steps
        XCTAssertFalse(e.canRedo)
        // A gesture without a change is no undo step.
        let before = e.canUndo
        stroke(&e, [p(9, 9)])
        e.undo()
        XCTAssertEqual(e.map.path.count, 4)
        XCTAssertTrue(before)
    }

    func testCrossingOnlyStraightAcross() {
        var e = empty()
        // Down column 5, then from row 4 across to the left and up into column 5 again.
        stroke(&e, [p(5, 0), p(5, 6), p(8, 6), p(8, 3), p(6, 3)])
        // Onto the own path at (5,3), going left: allowed …
        XCTAssertTrue(e.drawPath(to: p(5, 3)))
        // … but turning there is not.
        XCTAssertFalse(e.drawPath(to: p(5, 2)))
        XCTAssertFalse(e.drawPath(to: p(4, 4)))
        // Straight on is.
        XCTAssertTrue(e.drawPath(to: p(4, 3)))
        XCTAssertTrue(e.map.isValid == false)   // too short, but the shape is there
        XCTAssertLessThan(Set(e.map.path).count, e.map.path.count, "the path runs over itself")
    }

    func testNoTurningOntoThePath() {
        var e = empty()
        stroke(&e, [p(0, 5), p(6, 5), p(6, 7), p(3, 7), p(3, 6)])
        // From (3,6) up onto (3,5): the last step went up, so going up onto the path is straight on – allowed.
        XCTAssertTrue(e.drawPath(to: p(3, 5)))
        var f = empty()
        stroke(&f, [p(0, 5), p(6, 5), p(6, 6), p(4, 6)])
        // Last step went left; stepping up onto (4,5) would turn onto the path.
        XCTAssertFalse(f.drawPath(to: p(4, 5)))
    }

    func testDrawingOverAnObstacleRemovesIt() {
        var e = empty()
        e.toggleObstacle(at: p(2, 0), slot: 3)
        XCTAssertEqual(e.map.decorations[p(2, 0)], 3)
        stroke(&e, [p(0, 0), p(3, 0)])
        XCTAssertNil(e.map.decorations[p(2, 0)])
        XCTAssertFalse(e.toggleObstacle(at: p(1, 0), slot: 1), "no obstacle on the path")
    }

    func testObstacleToggleAndLimit() {
        var e = empty()
        XCTAssertTrue(e.toggleObstacle(at: p(9, 9), slot: 2))
        XCTAssertTrue(e.toggleObstacle(at: p(9, 9), slot: 4))
        XCTAssertEqual(e.map.decorations[p(9, 9)], 4)
        XCTAssertTrue(e.toggleObstacle(at: p(9, 9), slot: 4))
        XCTAssertNil(e.map.decorations[p(9, 9)])
        for i in 0..<CustomMap.maxBlocked { e.toggleObstacle(at: p(i % 16, 8 + i / 16), slot: 1) }
        XCTAssertEqual(e.map.allBlocked.count, CustomMap.maxBlocked)
        XCTAssertFalse(e.toggleObstacle(at: p(0, 15), slot: 1))
    }

    func testFastLaneAndBack() {
        var e = empty()
        stroke(&e, [p(0, 4), p(9, 4), p(9, 8)])
        XCTAssertTrue(e.setFastLane(at: p(3, 4), factor: 3))
        XCTAssertEqual(Array(e.map.path.prefix(5)), [p(0, 4), p(3, 4), p(6, 4), p(9, 4), p(9, 5)])
        // A cell skipped by the lane selects it as well; factor 1 makes it normal again.
        XCTAssertTrue(e.setFastLane(at: p(4, 4), factor: 1))
        XCTAssertEqual(Array(e.map.path.prefix(10)), (0...9).map { p($0, 4) })
        // The vertical run is a run of its own.
        XCTAssertTrue(e.setFastLane(at: p(9, 6), factor: 2))
        XCTAssertEqual(Array(e.map.path.suffix(3)), [p(9, 4), p(9, 6), p(9, 8)])
        XCTAssertFalse(e.setFastLane(at: p(12, 12), factor: 2))
        XCTAssertFalse(e.setFastLane(at: p(3, 4), factor: 5))
        e.undo()
        XCTAssertEqual(e.map.path.count, 10 + 4)
    }

    func testJump() {
        var e = empty()
        stroke(&e, [p(0, 2), p(3, 2)])
        XCTAssertFalse(e.jump(to: p(3, 6)), "in line: that would be a fast lane")
        XCTAssertFalse(e.jump(to: p(4, 3)), "neighbour: a normal step")
        XCTAssertFalse(e.jump(to: p(1, 2)), "on the path")
        XCTAssertTrue(e.jump(to: p(9, 9)))
        XCTAssertEqual(e.map.path.last, p(9, 9))
        e.drawPath(to: p(10, 9))
        XCTAssertEqual(e.map.path.last, p(10, 9))
        for target in [p(12, 2), p(2, 12), p(14, 14)] { XCTAssertTrue(e.jump(to: target)) }
        XCTAssertFalse(e.jump(to: p(7, 13)), "at most four jumps")
    }

    func testEraser() {
        var e = empty()
        stroke(&e, [p(0, 1), p(8, 1)])
        e.setFastLane(at: p(2, 1), factor: 4)   // (0,1) (4,1) (8,1)
        XCTAssertTrue(e.erase(at: p(6, 1)))   // first the fast lane goes
        XCTAssertEqual(e.map.path.count, 9)
        XCTAssertTrue(e.erase(at: p(6, 1)))   // then the path is cut there
        XCTAssertEqual(e.map.path, (0...5).map { p($0, 1) })
        e.toggleObstacle(at: p(5, 5), slot: 2)
        XCTAssertTrue(e.erase(at: p(5, 5)))
        XCTAssertTrue(e.map.decorations.isEmpty)
        XCTAssertTrue(e.erase(at: p(0, 1)))
        XCTAssertEqual(e.map.path, [])
        XCTAssertFalse(e.erase(at: p(9, 9)))
    }

    func testWorldSwitchKeepsSlotsAndIsUndoable() {
        var e = MapEditor(map: CustomMap(name: "W", world: .meadow, path: [], decorations: [p(3, 3): 2]))
        e.setWorld(.space)
        XCTAssertEqual(e.map.world, .space)
        XCTAssertEqual(e.map.decorations[p(3, 3)], 2)
        XCTAssertEqual(e.map.object(at: p(3, 3)), CustomMap.World.space.objects[1])
        e.undo()
        XCTAssertEqual(e.map.world, .meadow)
    }

    func testTowerValuesAndInformation() {
        var e = MapEditor(map: CustomMap(copying: .rennbahn))
        let values = e.towerValues()
        XCTAssertFalse(values.isEmpty)
        XCTAssertTrue(values.keys.allSatisfy { !e.pathCells.contains($0) })
        XCTAssertEqual(e.tempo, MapTempo(map: .rennbahn))
        e.setName("")
        XCTAssertNil(e.tempo, "invalid: no tempo")
        XCTAssertEqual(empty().towerValues(), [:])
    }

    func testPathLengthIsCapped() {
        var e = empty()
        e.beginStroke()
        for row in 0..<16 {
            let y = row
            e.drawPath(to: p(row % 2 == 0 ? 15 : 0, y))
            e.drawPath(to: p(row % 2 == 0 ? 15 : 0, y + 1))
        }
        e.endStroke()
        XCTAssertEqual(e.map.cellLength, CustomMap.cellLengthLimit.upperBound)
    }

    // MARK: Test games and saved games

    func testPlayedMarkIsTiedToTheGameplay() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = CustomMapStore(directory: folder)
        var map = CustomMap(copying: .mahlstrom, name: "Kopie von Mahlstrom", world: .circuit)
        var id = try store.save(map, to: .own)
        XCTAssertFalse(store.isPlayed(map))
        store.markPlayed(map)
        XCTAssertTrue(store.isPlayed(map))
        let reopened = CustomMapStore(directory: folder)
        reopened.load()
        XCTAssertTrue(reopened.isPlayed(map))
        // Renaming, another world and another look of the obstacles keep the mark.
        map.name = "Geri 1"
        map.switchWorld(to: .space)
        if let cell = map.allBlocked.first { map.decorations[cell] = 3 }
        id = try reopened.replace(id, with: map)
        XCTAssertTrue(reopened.isPlayed(map))
        XCTAssertTrue(reopened.isPlayed(try XCTUnwrap(reopened.map(id: id))))
        // Moving a blocked cell or a path point does not.
        var blocked = map
        let free = (0..<Board.cells).lazy.map { GridPoint(x: $0, y: 15) }.first { !map.allBlocked.contains($0) && !map.path.contains($0) }!
        blocked.blocked.insert(free)
        XCTAssertFalse(reopened.isPlayed(blocked))
        var moved = map
        moved.path.removeLast()
        XCTAssertFalse(reopened.isPlayed(moved))
        // Deleting the last map that plays like this drops the mark.
        reopened.delete(id: id, from: .own)
        XCTAssertFalse(reopened.isPlayed(map))
    }

    func testPlayedMarksOfEarlierVersionsAreMigrated() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = CustomMapStore(directory: folder)
        let map = CustomMap(copying: .blue, name: "Alt")
        let id = try store.save(map, to: .own)
        try Data("\(id)\nu:0000000000000000\nnonsense\n".utf8).write(to: folder.appendingPathComponent("played.txt"))
        let reopened = CustomMapStore(directory: folder)
        reopened.load()
        XCTAssertTrue(reopened.isPlayed(map))
        XCTAssertEqual(reopened.played, [map.gameplayID])
    }

    func testSavedGameOnAnOwnMap() throws {
        let custom = CustomMap(copying: .canyon, name: "Mine", world: .polar)
        let map = try custom.gameMap()
        let match = LocalMatch(map: map, playerName: "P", opponents: [.normal], seed: 7, mapText: custom.canonicalText)
        match.issue(.buildTower(kind: .basic, cell: GridPoint(x: 2, y: 2)))
        for _ in 0..<200 { match.advance() }
        let saved = match.saved
        let decoded = try JSONDecoder().decode(SavedGame.self, from: JSONEncoder().encode(saved))
        XCTAssertTrue(decoded.canContinue)
        XCTAssertEqual(decoded.map?.id, map.id)
        let restored = try XCTUnwrap(LocalMatch(restoring: decoded))
        XCTAssertEqual(restored.game.tick, match.game.tick)
        XCTAssertEqual(restored.game.players[0].towers.count, match.game.players[0].towers.count)
        // A text that does not fit the id is not used.
        var damaged = decoded
        damaged.mapText = CustomMap(copying: .blue, name: "Other").canonicalText
        XCTAssertFalse(damaged.canContinue)
        // Built-in maps keep no text.
        XCTAssertNil(LocalMatch(map: .blue, playerName: "P", mapText: "x").saved.mapText)
    }

    // MARK: Copies

    func testCopiesOfBuiltInMapsStartInTheMatchingWorld() {
        XCTAssertEqual(CustomMap.World.matching(.asteroiden), .space)
        XCTAssertEqual(CustomMap.World.matching(.polarlicht), .polar)
        XCTAssertEqual(CustomMap.World.matching(.vulkan), .volcano)
        XCTAssertEqual(CustomMap.World.matching(.platine), .circuit)
        XCTAssertEqual(CustomMap.World.matching(.stromschnellen), .ocean)
        for map in GameMap.all where !["asteroiden", "polarlicht", "vulkan", "platine", "stromschnellen"].contains(map.id) {
            XCTAssertEqual(CustomMap.World.matching(map), .meadow, map.id)
        }
    }

    func testCopyOfAnOwnMapKeepsWorldAndObstacles() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = CustomMapStore(directory: folder)
        var original = CustomMap(copying: .rennbahn, name: "Eisrunde", world: .polar)
        original.decorations[GridPoint(x: 0, y: 0)] = 4
        let id = try store.save(original, to: .own)
        let copy = original.copy(named: "Kopie von Eisrunde")
        XCTAssertEqual(copy.world, .polar)
        XCTAssertEqual(copy.decorations, original.decorations)
        XCTAssertEqual(copy.path, original.path)
        XCTAssertNotEqual(copy.id, id)
        XCTAssertFalse(store.isPlayed(copy))
    }

    // MARK: Limits the editor cannot reach

    func testTheLargestMapTheEditorCanMakeIsFarBelowTheSizeRule() {
        // 101 path points (walk length 100), 40 obstacles with the longest object name, a name of 24 wide
        // characters: every coordinate two digits.
        var path: [GridPoint] = []
        var y = 10, x = 10
        while path.count < 101 { path.append(GridPoint(x: x, y: y)); x += 1; if x > 15 { x = 10; y += 1 } }
        var map = CustomMap(name: String(repeating: "𝕎", count: MatchSetup.maxNameLength), world: .volcano, path: path)
        for k in 0..<CustomMap.maxBlocked { map.decorations[GridPoint(x: 10 + k % 6, y: k / 6)] = 4 }
        let bytes = map.canonicalText.utf8.count
        XCTAssertLessThan(bytes, CustomMap.maxBytes / 2, "\(bytes) bytes")
    }

    func testEraserFirstRemovesAFastLane() {
        var e = MapEditor(map: CustomMap(name: "E", path: (0...9).map { GridPoint(x: $0, y: 4) }))
        XCTAssertTrue(e.setFastLane(at: GridPoint(x: 3, y: 4), factor: 3))
        XCTAssertLessThan(e.map.path.count, 10)
        XCTAssertTrue(e.erase(at: GridPoint(x: 4, y: 4)))
        XCTAssertEqual(e.map.path.count, 10)
        XCTAssertTrue(e.erase(at: GridPoint(x: 4, y: 4)))
        XCTAssertEqual(e.map.path.count, 4)
    }
}
