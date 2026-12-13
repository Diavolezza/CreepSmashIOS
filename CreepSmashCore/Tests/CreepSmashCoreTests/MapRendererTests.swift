import XCTest
import CoreGraphics
import ImageIO
@testable import CreepSmashCore

/// Pictures of own maps.
final class MapRendererTests: XCTestCase {
    func testSameMapGivesTheSamePicture() throws {
        let map = CustomMap(copying: .wurmloch, theme: .neon)
        let a = try XCTUnwrap(MapRenderer.render(map, size: 240))
        let b = try XCTUnwrap(MapRenderer.render(map, size: 240))
        XCTAssertEqual(a.width, 240)
        XCTAssertEqual(MapRenderer.pngData(a), MapRenderer.pngData(b))
        var other = map
        other.name = "Other"
        XCTAssertNotEqual(MapRenderer.pngData(try XCTUnwrap(MapRenderer.render(other, size: 240))), MapRenderer.pngData(a))
    }

    func testSizesAndBrokenMapsDoNotCrash() {
        XCTAssertNil(MapRenderer.render(CustomMapTests.sampleMap(), size: 0))
        XCTAssertNil(MapRenderer.render(CustomMapTests.sampleMap(), size: 100_000))
        XCTAssertNotNil(MapRenderer.render(CustomMap(name: "", path: []), size: 64))
        XCTAssertNotNil(MapRenderer.render(CustomMap(name: "x", path: [GridPoint(x: -999, y: 999), GridPoint(x: 999, y: -999)],
                                                     decorations: [GridPoint(x: 500, y: 2): .tree]), size: 64))
    }

    /// Comparison pictures: every built-in map in every theme, next to the original background.
    /// Only with CREEPSMASH_MAP_PREVIEWS=<folder> (writes about 60 pictures).
    func testWriteComparisonPictures() throws {
        guard let folder = ProcessInfo.processInfo.environment["CREEPSMASH_MAP_PREVIEWS"], !folder.isEmpty else {
            throw XCTSkip("set CREEPSMASH_MAP_PREVIEWS=<folder> to write the comparison pictures")
        }
        let out = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let assets = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("CreepSmash/Assets.xcassets/Maps")
        let cell = 240, themes = CustomMap.Theme.allCases
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let sheet = CGContext(data: nil, width: cell * (themes.count + 1), height: cell * GameMap.all.count, bitsPerComponent: 8,
                              bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        for (row, builtIn) in GameMap.all.enumerated() {
            let y = cell * (GameMap.all.count - 1 - row)
            let original = assets.appendingPathComponent("map_\(builtIn.id).imageset/map_\(builtIn.id).jpg")
            if let source = CGImageSourceCreateWithURL(original as CFURL, nil),
               let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                sheet.draw(image, in: CGRect(x: 0, y: y, width: cell, height: cell))
            }
            for (column, theme) in themes.enumerated() {
                var map = CustomMap(copying: builtIn, theme: theme)
                // a few decorations on free cells, so every kind shows up
                let free = (0..<256).map { GridPoint(x: $0 % 16, y: $0 / 16) }.filter { (try? map.gameMap())?.isBuildable($0) ?? false }
                for (i, kind) in CustomMap.Decoration.allCases.enumerated() where free.count > 40 {
                    map.decorations[free[(i * 37 + 11) % free.count]] = kind
                }
                let image = try XCTUnwrap(MapRenderer.render(map))
                try XCTUnwrap(MapRenderer.jpegData(image)).write(to: out.appendingPathComponent("\(builtIn.id)-\(theme.rawValue).jpg"))
                sheet.draw(image, in: CGRect(x: cell * (column + 1), y: y, width: cell, height: cell))
            }
        }
        try XCTUnwrap(MapRenderer.jpegData(sheet.makeImage()!, quality: 0.85)).write(to: out.appendingPathComponent("overview.jpg"))
    }
}
