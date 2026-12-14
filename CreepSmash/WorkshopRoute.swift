import Observation
import CreepSmashCore

/// Way back from a test game to the map workshop: the editor opens again with the map that was played.
@MainActor
@Observable
final class WorkshopRoute {
    static let shared = WorkshopRoute()

    /// When the workshop opens next, open the editor for this map id in it (back from a test game).
    var reopenWithMap: String?
    /// After a test game: back to the workshop list instead of the editor ("To the map workshop").
    var toListAfterTest = false
    /// The map the editor saved last: the list shows it when the editor closes.
    var lastSaved: String?
}

extension MapTempo {
    var label: String {
        switch self {
        case .veryCalm: L("very calm")
        case .calm: L("calm")
        case .normal: L("normal")
        case .fast: L("fast")
        case .veryFast: L("very fast")
        }
    }

    /// "Tempo: calm"
    var caption: String { L("Tempo: \(label)") }
}

extension CustomMap.World {
    var label: String {
        switch self {
        case .meadow: L("Meadow")
        case .space: L("Space")
        case .ocean: L("Ocean")
        case .volcano: L("Volcano")
        case .polar: L("Polar")
        case .circuit: L("Hardware")
        }
    }

    /// Name of an obstacle of this world (slot 1–4).
    func objectLabel(slot: Int) -> String {
        let names = objects
        guard (1...names.count).contains(slot) else { return "" }
        switch names[slot - 1] {
        case "tree": return L("Tree")
        case "bush": return L("Bush")
        case "rock": return L("Rock")
        case "pond": return L("Pond")
        case "asteroid": return L("Asteroid")
        case "satellite": return L("Satellite")
        case "planet": return L("Planet")
        case "wreck": return L("Wreck")
        case "reef": return L("Reef")
        case "coral": return L("Coral")
        case "buoy": return L("Buoy")
        case "shipwreck": return L("Shipwreck")
        case "lavapool": return L("Lava pool")
        case "crater": return L("Crater")
        case "smokestack": return L("Smokestack")
        case "iceberg": return L("Iceberg")
        case "igloo": return L("Igloo")
        case "snowpile": return L("Snow pile")
        case "penguin": return L("Penguin")
        case "chip": return L("Chip")
        case "capacitor": return L("Capacitor")
        case "resistor": return L("Resistor")
        case "solderpad": return L("Solder pads")
        default: return names[slot - 1]
        }
    }
}

extension CustomMap.Rule {
    /// One line of the traffic light in the editor.
    func label(_ result: CustomMap.RuleResult) -> String {
        switch self {
        case .size: L("Map file small enough")
        case .coordinates: L("Everything on the board")
        case .startOnEdge: L("Path starts at the edge")
        case .cellLength: L("Path length \(result.actual) (\(result.limit.lowerBound)–\(result.limit.upperBound))")
        case .steps: L("Fast lanes at most ×4")
        case .jumps: L("Jumps \(result.actual) (at most \(result.limit.upperBound))")
        case .blockedCount: L("Obstacles \(result.actual) (at most \(result.limit.upperBound))")
        case .blockedOffPath: L("No obstacle on the path")
        case .buildableCells: L("Building cells \(result.actual) (at least \(result.limit.lowerBound))")
        case .name: L("Name (1–\(result.limit.upperBound) characters)")
        }
    }
}
