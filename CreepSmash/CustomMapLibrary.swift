import UIKit
import os
import CreepSmashCore
import CreepSmashMapArt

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
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-sampleCustomMaps") { addSampleMaps() }
        #endif
    }

    #if DEBUG
    /// "-sampleCustomMaps" (screenshots): three own maps – one played, one not yet, one draft.
    private static func addSampleMaps() {
        func decorated(_ base: GameMap, _ name: String, _ world: CustomMap.World, _ count: Int) -> CustomMap {
            var map = CustomMap(copying: base, name: name, world: world)
            let free = (0..<(Board.cells * Board.cells)).map { GridPoint(x: $0 % Board.cells, y: $0 / Board.cells) }
                .filter(base.isBuildable)
            for k in 0..<count where free.count > 60 { map.decorations[free[(k * 53 + 7) % free.count]] = k % 4 + 1 }
            return map
        }
        let draft = CustomMap(name: "Riff (Entwurf)", world: .ocean,
                              path: (0...9).map { GridPoint(x: $0, y: 7) } + (8...12).map { GridPoint(x: 9, y: $0) },
                              decorations: [GridPoint(x: 3, y: 3): 1, GridPoint(x: 12, y: 4): 2, GridPoint(x: 5, y: 11): 4])
        _ = try? store.save(draft, to: .own)
        _ = try? store.save(decorated(.wurmloch, "Sternensprung", .space, 8), to: .own)
        // a ×4 fast lane and an end in the bottom row, short of the corner
        let g = { (x: Int, y: Int) in GridPoint(x: x, y: y) }
        var edge = MapEditor(map: CustomMap(name: "Randweg", world: .meadow,
            path: (0...13).map { g($0, 2) } + (3...13).map { g(13, $0) } + (3...12).reversed().map { g($0, 13) }
                + (14...15).map { g(3, $0) } + (4...9).map { g($0, 15) },
            decorations: [g(6, 6): 1, g(9, 9): 2, g(1, 11): 3]))
        _ = edge.setFastLane(at: g(6, 2), factor: 4)
        _ = try? store.save(edge.map, to: .own)
        let played = decorated(.rennbahn, "Eisrunde", .polar, 10)
        if (try? store.save(played, to: .own)) != nil { store.markPlayed(played) }
    }
    #endif

    /// The own map for a game map with an own-map id; a map not in the store (should not happen) is drawn
    /// as it is, in the default world.
    static func customMap(for map: GameMap) -> CustomMap {
        store.map(id: map.id) ?? known[map.id] ?? CustomMap(copying: map)
    }

    /// Own maps not in the store, e.g. of a continued game whose map was deleted meanwhile.
    private static var known: [String: CustomMap] = [:]

    static func register(_ map: CustomMap) {
        known[map.id] = map
    }

    /// A valid own or friend's map as a game map, nil if there is none with that id.
    static func gameMap(id: String) -> GameMap? {
        guard Features.customMaps, id.hasPrefix("u:"), let map = store.map(id: id) ?? known[id] else { return nil }
        return try? map.gameMap()
    }

    /// The game map for a map id: built-in, or (with the feature switch on) an own or friend's map.
    static func anyMap(id: String) -> GameMap? {
        GameMap.named(id) ?? gameMap(id: id)
    }

    private static var tempos: [String: MapTempo] = [:]

    /// The tempo of a map (computed once per map, a few milliseconds).
    static func tempo(of map: GameMap) -> MapTempo {
        if let tempo = tempos[map.id] { return tempo }
        let tempo = MapTempo(map: map)
        tempos[map.id] = tempo
        return tempo
    }

    /// A draft drawn in the editor, in `size` pixels; not cached (it changes with every stroke).
    nonisolated static func draftImage(_ map: CustomMap, size: Int, startAndFinish: Bool = false) -> UIImage? {
        MapRenderer.render(map, size: size, startAndFinish: startAndFinish).map { UIImage(cgImage: $0) }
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

    /// The maps a round for several devices can be played on: the built-in ones, then valid own maps and
    /// maps from friends (they travel with the round). The quick game stays with the built-in maps.
    static var roundMaps: [GameMap] {
        GameMap.all + playableMaps(.own) + playableMaps(.friends)
    }

    /// The canonical text of an own or friend's map that travels with a round; nil for a built-in map.
    static func roundMapText(id: String) -> String? {
        guard GameMap.named(id) == nil, gameMap(id: id) != nil else { return nil }
        return (store.map(id: id) ?? known[id])?.canonicalText
    }

    /// The map of a round as announced by the host: known here, or checked from the text that came with it
    /// (as strictly as an imported file) and then kept in memory for the lobby and the game.
    static func roundMap(id: String, text: String?) -> GameMap? {
        if let map = anyMap(id: id) { return map }
        guard case let .success(resolved) = MatchMap.resolve(id: id, text: text) else { return nil }
        if let custom = resolved.custom { register(custom) }
        return resolved.gameMap
    }

    /// A map that came with a round: stored under "From friends" (unless it is already an own map or there),
    /// so it can be played again later. Nothing to decide for the player.
    static func keepReceived(text: String?) {
        guard Features.customMaps, let text, case let .success(map) = MapFile.read(Data(text.utf8)),
              store.map(id: map.id) == nil else { return }
        register(map)
        do {
            try store.save(map, to: .friends)
            logger.info("kept map \(map.id, privacy: .public) from a round")
        } catch {
            logger.error("could not keep map \(map.id, privacy: .public): \(String(describing: error), privacy: .public)")
        }
    }

    /// Valid maps of a list as game maps (for the map choice of a game).
    static func playableMaps(_ list: CustomMapStore.List) -> [GameMap] {
        guard Features.customMaps else { return [] }
        return store.entries(list).filter(\.isValid).compactMap { try? $0.map.gameMap() }
    }

    #if DEBUG
    /// "-customMapWorld WORLD" (debug builds, with -demo or -play): the chosen built-in map as an own map in
    /// that world, with one obstacle of each slot, saved in the own maps – to see own maps in the game.
    static func debugMap(copying builtIn: GameMap, arguments: [String]) -> GameMap? {
        guard Features.customMaps, let i = arguments.firstIndex(of: "-customMapWorld"), i + 1 < arguments.count,
              let world = CustomMap.World(rawValue: arguments[i + 1]) else { return nil }
        var map = CustomMap(copying: builtIn, name: builtIn.name + " (" + world.rawValue + ")", world: world)
        let free = (0..<(Board.cells * Board.cells)).map { GridPoint(x: $0 % Board.cells, y: $0 / Board.cells) }
            .filter(builtIn.isBuildable)
        for slot in CustomMap.slots where free.count > 40 {
            map.decorations[free[(slot * 37 + 11) % free.count]] = slot
        }
        guard (try? store.save(map, to: .own)) != nil else { return nil }
        return try? map.gameMap()
    }
    #endif
}
