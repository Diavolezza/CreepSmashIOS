import XCTest
import CoreGraphics
import ImageIO
@testable import CreepSmashCore
@testable import CreepSmashMapArt

/// Pictures of own maps.
final class MapRendererTests: XCTestCase {
    /// The sample map of `CustomMapTests`.
    private func sampleMap(name: String = "Annas Wiese") -> CustomMap {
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

    func testSameMapGivesTheSamePicture() throws {
        let map = CustomMap(copying: .wurmloch, world: .space)
        let a = try XCTUnwrap(MapRenderer.render(map, size: 240))
        let b = try XCTUnwrap(MapRenderer.render(map, size: 240))
        XCTAssertEqual(a.width, 240)
        XCTAssertEqual(MapRenderer.pngData(a), MapRenderer.pngData(b))
        var other = map
        other.name = "Other"
        XCTAssertNotEqual(MapRenderer.pngData(try XCTUnwrap(MapRenderer.render(other, size: 240))), MapRenderer.pngData(a))
    }

    /// The file thumbnails are asked for in parallel; every picture must still come out the same.
    func testPicturesDrawnInParallelAreTheSame() throws {
        let map = CustomMap(copying: .wurmloch, world: .meadow)
        let pixels = { (image: CGImage?) -> Data? in image?.dataProvider?.data as Data? }
        let reference = try XCTUnwrap(pixels(MapRenderer.render(map, size: 120)))
        let lock = NSLock()
        var different = 0
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            let same = pixels(MapRenderer.render(map, size: 120)) == reference
            lock.lock(); if !same { different += 1 }; lock.unlock()
        }
        XCTAssertEqual(different, 0)
    }

    func testStartAndFinishOnlyInTheEditorPicture() throws {
        let map = sampleMap()
        let plain = try XCTUnwrap(MapRenderer.render(map, size: 240))
        let marked = try XCTUnwrap(MapRenderer.render(map, size: 240, startAndFinish: true))
        XCTAssertNotEqual(MapRenderer.pngData(plain), MapRenderer.pngData(marked))
    }

    func testTheTrackLeavesTheBoardAtItsEndAndNeverRunsOn() {
        let g = { (x: Int, y: Int) in GridPoint(x: x, y: y) }
        // along the bottom row, ending there: out over the bottom edge, not on to the left
        XCTAssert(MapRenderer.trackExit(g(5, 15), from: g(6, 15))! == (0, 1))
        // into the corner: straight on
        XCTAssert(MapRenderer.trackExit(g(0, 15), from: g(1, 15))! == (-1, 0))
        XCTAssert(MapRenderer.trackExit(g(15, 0), from: g(15, 1))! == (0, -1))
        // towards the edge: straight on; a fast lane counts by its direction
        XCTAssert(MapRenderer.trackExit(g(7, 15), from: g(7, 14))! == (0, 1))
        XCTAssert(MapRenderer.trackExit(g(15, 4), from: g(11, 4))! == (1, 0))
        // after a jump: over the edge the cell lies on
        XCTAssert(MapRenderer.trackExit(g(0, 6), from: g(4, 2))! == (-1, 0))
        // not on the edge: no way out
        XCTAssertNil(MapRenderer.trackExit(g(5, 5), from: g(5, 4)))
    }

    func testSizesAndBrokenMapsDoNotCrash() {
        XCTAssertNil(MapRenderer.render(sampleMap(), size: 0))
        XCTAssertNil(MapRenderer.render(sampleMap(), size: 100_000))
        XCTAssertNotNil(MapRenderer.render(CustomMap(name: "", path: []), size: 64))
        XCTAssertNotNil(MapRenderer.render(CustomMap(name: "x", path: [GridPoint(x: -999, y: 999), GridPoint(x: 999, y: -999)],
                                                     decorations: [GridPoint(x: 500, y: 2): 2]), size: 64))
    }

    /// Comparison pictures: every built-in map in every world, next to the original background.
    /// Only with CREEPSMASH_MAP_PREVIEWS=<folder> (writes about 60 pictures).
    func testWriteComparisonPictures() throws {
        guard let folder = ProcessInfo.processInfo.environment["CREEPSMASH_MAP_PREVIEWS"], !folder.isEmpty else {
            throw XCTSkip("set CREEPSMASH_MAP_PREVIEWS=<folder> to write the comparison pictures")
        }
        let out = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let assets = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("CreepSmash/Assets.xcassets/Maps")
        let cell = 240, worlds = CustomMap.World.allCases
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let sheet = CGContext(data: nil, width: cell * (worlds.count + 1), height: cell * GameMap.all.count, bitsPerComponent: 8,
                              bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        for (row, builtIn) in GameMap.all.enumerated() {
            let y = cell * (GameMap.all.count - 1 - row)
            let original = assets.appendingPathComponent("map_\(builtIn.id).imageset/map_\(builtIn.id).jpg")
            if let source = CGImageSourceCreateWithURL(original as CFURL, nil),
               let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                sheet.draw(image, in: CGRect(x: 0, y: y, width: cell, height: cell))
            }
            for (column, world) in worlds.enumerated() {
                var map = CustomMap(copying: builtIn, world: world)
                // a few decorations on free cells, so every kind shows up
                let free = (0..<256).map { GridPoint(x: $0 % 16, y: $0 / 16) }.filter { (try? map.gameMap())?.isBuildable($0) ?? false }
                for slot in CustomMap.slots where free.count > 40 {
                    map.decorations[free[(slot * 37 + 11) % free.count]] = slot
                }
                let image = try XCTUnwrap(MapRenderer.render(map))
                try XCTUnwrap(MapRenderer.jpegData(image)).write(to: out.appendingPathComponent("\(builtIn.id)-\(world.rawValue).jpg"))
                sheet.draw(image, in: CGRect(x: cell * (column + 1), y: y, width: cell, height: cell))
            }
        }
        try XCTUnwrap(MapRenderer.jpegData(sheet.makeImage()!, quality: 0.85)).write(to: out.appendingPathComponent("overview.jpg"))

        // All obstacles large: one row per world, slot 1…4 from left to right (each on a 4 × 4 cell cut-out).
        let tile = 360
        let obstacles = CGContext(data: nil, width: tile * 4, height: tile * worlds.count, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        for (row, world) in worlds.enumerated() {
            for slot in CustomMap.slots {
                // a short path along the top, the obstacle in the middle of the 4 × 4 corner
                var map = CustomMap(name: "x", world: world, path: (0...15).map { GridPoint(x: $0, y: 0) })
                map.decorations[GridPoint(x: 1, y: 2)] = slot
                let image = try XCTUnwrap(MapRenderer.render(map, size: 960))
                let crop = try XCTUnwrap(image.cropping(to: CGRect(x: 0, y: 60, width: 180, height: 180)))
                obstacles.draw(crop, in: CGRect(x: tile * (slot - 1), y: tile * (worlds.count - 1 - row), width: tile, height: tile))
            }
        }
        try XCTUnwrap(MapRenderer.jpegData(obstacles.makeImage()!, quality: 0.9)).write(to: out.appendingPathComponent("obstacles.jpg"))
    }
}
