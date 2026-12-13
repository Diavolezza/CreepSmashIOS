import XCTest
@testable import CreepSmashCore

/// Tempo of a map: how much a fixed defense gets done there.
final class MapTempoTests: XCTestCase {
    func testScoreIsDeterministic() {
        XCTAssertEqual(MapTempo.score(of: .wurmloch), MapTempo.score(of: .wurmloch))
        XCTAssertEqual(MapTempo.builtInScores.count, 14)
        XCTAssertEqual(MapTempo.builtInScores, MapTempo.builtInScores.sorted())
    }

    func testClassesOfTheBuiltInMaps() {
        let classes = GameMap.all.map { MapTempo(map: $0) }
        XCTAssertEqual(classes.filter { $0 == .calm }.count, 4)
        XCTAssertEqual(classes.filter { $0 == .normal }.count, 6)
        XCTAssertEqual(classes.filter { $0 == .fast }.count, 4)
        // laps and dead ends: towers hit the creeps several times
        XCTAssertEqual(MapTempo(map: .rennbahn), .calm)
        XCTAssertEqual(MapTempo(map: .polarlicht), .calm)
        // jumps: the creeps fly past the towers
        XCTAssertEqual(MapTempo(map: .wurmloch), .fast)
    }

    func testClassify() {
        let scale = [10, 20, 30, 40, 50, 60]
        XCTAssertEqual(MapTempo.classify(score: 5, scale: scale), .veryFast)
        XCTAssertEqual(MapTempo.classify(score: 10, scale: scale), .fast)
        XCTAssertEqual(MapTempo.classify(score: 20, scale: scale), .fast)
        XCTAssertEqual(MapTempo.classify(score: 35, scale: scale), .normal)
        XCTAssertEqual(MapTempo.classify(score: 50, scale: scale), .calm)
        XCTAssertEqual(MapTempo.classify(score: 61, scale: scale), .veryCalm)
        XCTAssertEqual(MapTempo.classify(score: 1, scale: []), .normal)
    }

    func testOwnMapsOutsideTheBuiltInRange() throws {
        // A path that runs in small laps (the same cells again and again): very calm.
        var laps: [GridPoint] = [GridPoint(x: 0, y: 7)]
        laps += (1...4).map { GridPoint(x: $0, y: 7) }
        for _ in 0..<12 { laps += [GridPoint(x: 5, y: 7), GridPoint(x: 6, y: 7), GridPoint(x: 6, y: 8), GridPoint(x: 5, y: 8)] }
        laps += (5...15).map { GridPoint(x: $0, y: 7) }
        let calm = try CustomMap(name: "Laps", path: laps).gameMap()
        XCTAssertGreaterThan(MapTempo.score(of: calm), MapTempo.builtInScores.last!)
        XCTAssertEqual(MapTempo(map: calm), .veryCalm)
        // Fast lanes across the board and jumps between them: very fast.
        var dash: [GridPoint] = []
        for row in 0..<8 {
            let y = row * 2
            dash += row % 2 == 0 ? [GridPoint(x: 0, y: y), GridPoint(x: 4, y: y), GridPoint(x: 8, y: y), GridPoint(x: 12, y: y), GridPoint(x: 15, y: y)]
                                 : [GridPoint(x: 15, y: y), GridPoint(x: 11, y: y), GridPoint(x: 7, y: y), GridPoint(x: 3, y: y), GridPoint(x: 0, y: y)]
        }
        let fast = GameMap(unchecked: dash)
        XCTAssertEqual(MapTempo(map: fast), .veryFast, "score \(MapTempo.score(of: fast))")
    }

    /// Scores and run times of the built-in maps (printed for the report).
    func testReport() {
        for map in GameMap.all {
            let start = Date()
            let score = MapTempo.score(of: map)
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            print("TEMPO | \(map.id) | \(map.walkLength) | \(score) | \(MapTempo.classify(score: score).id) | \(ms) ms")
        }
    }
}

extension GameMap {
    /// A map for tests without the own-map rules (here: steps between rows count as jumps).
    init(unchecked path: [GridPoint]) {
        self = try! GameMap(id: "test", name: "test", imageName: "", path: path, blocked: [])
    }
}
