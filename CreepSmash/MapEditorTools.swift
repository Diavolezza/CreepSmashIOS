import SwiftUI
import CreepSmashCore
import CreepSmashMapArt

/// Names and symbols of the editor tools.
extension MapEditor.Tool {
    var label: String {
        switch self {
        case .path: L("Path")
        case .fastLane: L("Fast lane")
        case .jump: L("Jump")
        case .obstacle: L("Obstacle")
        case .eraser: L("Eraser")
        }
    }

    var symbol: String {
        switch self {
        case .path: "scribble"
        case .fastLane: "forward.fill"
        case .jump: "arrow.up.right.circle"
        case .obstacle: "tree.fill"
        case .eraser: "eraser"
        }
    }
}

/// Pictures of the obstacles for the editor's palette, cut out of a drawn map (once per world).
@MainActor
enum ObstacleIcons {
    private static var cache: [CustomMap.World: [Int: UIImage]] = [:]

    static func image(_ world: CustomMap.World, slot: Int) -> UIImage {
        if let image = cache[world]?[slot] { return image }
        var icons: [Int: UIImage] = [:]
        // The four obstacles in a row on an empty map, each with room around it.
        var decorations: [GridPoint: Int] = [:]
        for s in CustomMap.slots { decorations[GridPoint(x: 4 * s - 3, y: 1)] = s }
        let size = 640
        if let picture = MapRenderer.render(CustomMap(name: "icons", world: world, path: [], decorations: decorations), size: size) {
            let cell = Double(size) / Double(Board.cells)
            for s in CustomMap.slots {
                let crop = CGRect(x: (Double(4 * s - 3) - 0.35) * cell, y: 0.65 * cell, width: 1.7 * cell, height: 1.7 * cell)
                if let part = picture.cropping(to: crop) { icons[s] = UIImage(cgImage: part) }
            }
        }
        cache[world] = icons
        return icons[slot] ?? UIImage()
    }
}
