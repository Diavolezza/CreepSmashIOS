import UIKit
import os
import CreepSmashCore

/// The player's own maps and the maps from friends (files in Application Support), and their pictures
/// (drawn once, then kept in Caches).
@MainActor
enum CustomMapLibrary {
    private static let logger = Logger(subsystem: "de.wanner-it.creepsmash", category: "custom-maps")

    /// The store; empty and unused while `Features.customMaps` is off.
    static let store: CustomMapStore = {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CustomMaps", isDirectory: true)
        let cloud: CloudKeyValueStore? = Features.customMapCloudSync ? NSUbiquitousKeyValueStore.default : nil
        let store = CustomMapStore(directory: folder, cloud: cloud, log: { logger.notice("\($0, privacy: .public)") })
        guard Features.customMaps else { return store }
        store.load()
        if cloud != nil {
            store.syncWithCloud()
            NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                                   object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { CustomMapLibrary.store.syncWithCloud() }
            }
        }
        return store
    }()

    /// Opens the store at app start (only with the feature switch on).
    static func prepare() {
        guard Features.customMaps else { return }
        _ = store
    }

    /// The own map for a game map with an own-map id; a map not in the store (should not happen) is drawn
    /// as it is, in the default theme.
    static func customMap(for map: GameMap) -> CustomMap {
        store.map(id: map.id) ?? CustomMap(copying: map)
    }

    private static var images: [String: UIImage] = [:]

    /// The background of an own map in `size` pixels (MapRenderer.fullSize or .thumbnailSize): from memory,
    /// from the cache folder, or drawn now and stored there.
    static func image(for map: GameMap, size: Int) -> UIImage {
        let key = "\(map.id.replacingOccurrences(of: ":", with: "-"))-r\(MapRenderer.version)-\(size)"
        if let image = images[key] { return image }
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CustomMapImages", isDirectory: true)
        let file = folder.appendingPathComponent(key + ".png")
        var image = UIImage(contentsOfFile: file.path)
        if image == nil, let drawn = MapRenderer.render(customMap(for: map), size: size) {
            image = UIImage(cgImage: drawn)
            if let data = MapRenderer.pngData(drawn) {
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try? data.write(to: file, options: .atomic)
            }
        }
        let result = image?.preparingForDisplay() ?? image ?? UIImage()
        images[key] = result
        return result
    }

    #if DEBUG
    /// "-customMapTheme THEME" (debug builds, with -demo or -play): the chosen built-in map as an own map in
    /// that theme, with one decoration of each kind, saved in the own maps – to see own maps in the game.
    static func debugMap(copying builtIn: GameMap, arguments: [String]) -> GameMap? {
        guard Features.customMaps, let i = arguments.firstIndex(of: "-customMapTheme"), i + 1 < arguments.count,
              let theme = CustomMap.Theme(rawValue: arguments[i + 1]) else { return nil }
        var map = CustomMap(copying: builtIn, name: builtIn.name + " (" + theme.rawValue + ")", theme: theme)
        let free = (0..<(Board.cells * Board.cells)).map { GridPoint(x: $0 % Board.cells, y: $0 / Board.cells) }
            .filter(builtIn.isBuildable)
        for (k, kind) in CustomMap.Decoration.allCases.enumerated() where free.count > 40 {
            map.decorations[free[(k * 37 + 11) % free.count]] = kind
        }
        guard (try? store.save(map, to: .own)) != nil else { return nil }
        return try? map.gameMap()
    }
    #endif
}
