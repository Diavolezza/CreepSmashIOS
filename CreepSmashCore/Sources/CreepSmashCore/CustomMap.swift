import CryptoKit
import Foundation

/// A map made by a player: shareable as plain UTF-8 text, checked completely before the game uses it.
///
/// The text extends the format of `GameMap.parse`, so that parser reads the same path and blocked cells
/// (it takes the extra lines for comments):
///
///     #!creepsmash-map 1          format version, required
///     #!name Annas Wiese          map name (rest of the line)
///     #!world space               world: ground, track, obstacles; unknown → meadow
///     0,3                         path point, in walking order (as in GameMap)
///     5;5                         blocked cell (as in GameMap)
///     #!deco asteroid 7;2         obstacle of the world on a cell; the cell is blocked
///     # …                         comment
///
/// Metadata lines start with `#!`, so older parsers skip them. A decoration is also written as a plain
/// `x;y` line in the canonical text, so `GameMap.parse` blocks the same cells. Unknown lines and unknown
/// `#!` keys are ignored; an obstacle of another world or an unknown one becomes the world's first
/// obstacle (slot 1). Wrong values in known lines (path points, blocked cells, version) reject the whole text.
/// Of repeated `#!name`, `#!world` or `#!deco` lines for the same cell, the first one counts.
public struct CustomMap: Equatable, Sendable {
    /// The format version this app writes and reads.
    public static let formatVersion = 1
    /// Texts above this size are not even read (protection against huge input). The validation rule `size`
    /// is stricter.
    public static let maxReadBytes = 64 * 1024
    /// First line of every map file (followed by the format version).
    static let header = "#!creepsmash-map"

    /// The world of a map: ground, look of the track, small details and its own four obstacles.
    public enum World: String, CaseIterable, Sendable {
        case meadow, space, ocean, volcano, polar, circuit
        public static let `default` = World.meadow

        /// The world's obstacles (decorations), in slot order 1…4. Slot 1 is also the look of plain blocked
        /// cells and of obstacles from another world or unknown ones.
        public var objects: [String] {
            switch self {
            case .meadow: ["tree", "bush", "rock", "pond"]
            case .space: ["asteroid", "satellite", "planet", "wreck"]
            case .ocean: ["reef", "coral", "buoy", "shipwreck"]
            case .volcano: ["lavapool", "crater", "rock", "smokestack"]
            case .polar: ["iceberg", "igloo", "snowpile", "penguin"]
            case .circuit: ["chip", "capacitor", "resistor", "solderpad"]
            }
        }

        /// Slot (1…4) of an obstacle name in this world; nil if the world has no such obstacle.
        public func slot(of object: String) -> Int? {
            objects.firstIndex(of: object.lowercased()).map { $0 + 1 }
        }
    }

    /// Obstacle slots per world.
    public static let slots = 1...4

    public var name: String
    /// Setting the world keeps the slots of the obstacles (see `switchWorld(to:)`).
    public var world: World
    /// Path points in walking order (as `GameMap.path`).
    public var path: [GridPoint]
    /// Blocked cells without a decoration.
    public var blocked: Set<GridPoint>
    /// Decorated cells (blocked as well): the obstacle's slot 1…4 in the map's world (other values become 1).
    public var decorations: [GridPoint: Int] {
        didSet { decorations = Self.clamped(decorations) }
    }
    /// Size of the text this map was read from (0 if built in code); see validation rule `size`.
    public var sourceByteCount: Int

    public init(name: String, world: World = .default, path: [GridPoint], blocked: Set<GridPoint> = [],
                decorations: [GridPoint: Int] = [:]) {
        self.name = CustomMap.normalizedName(name)
        self.world = world
        self.path = path
        self.decorations = Self.clamped(decorations)
        self.blocked = blocked.subtracting(decorations.keys)
        self.sourceByteCount = 0
    }

    /// A copy of a built-in map as the start of an own one (the editor's "copy of a built-in map").
    public init(copying map: GameMap, name: String? = nil, world: World = .default) {
        self.init(name: name ?? map.name, world: world, path: map.path, blocked: map.blocked)
    }

    /// A copy under another name (for the workshop's "copy of a map"): same path, world and obstacles,
    /// a new content id.
    public func copy(named name: String) -> CustomMap {
        var copy = self
        copy.name = name
        copy.sourceByteCount = 0
        return copy
    }

    private static func clamped(_ decorations: [GridPoint: Int]) -> [GridPoint: Int] {
        decorations.allSatisfy { slots.contains($0.value) } ? decorations : decorations.mapValues { slots.contains($0) ? $0 : 1 }
    }

    /// Changes the world (for the editor); every obstacle keeps its slot, so the meadow's tree becomes the
    /// asteroid in space.
    public mutating func switchWorld(to world: World) {
        self.world = world
    }

    /// Name of the obstacle on a cell (in the map's world), nil if the cell has none.
    public func object(at cell: GridPoint) -> String? {
        decorations[cell].map { world.objects[$0 - 1] }
    }

    /// All cells nobody can build on apart from the path: plain blocked cells and decorations.
    public var allBlocked: Set<GridPoint> { blocked.union(decorations.keys) }

    /// The visible length of the path in cells (as `GameMap.cellLength`): the rule and every "Length" shown.
    public var cellLength: Int { GameMap.cellLength(of: path) }

    // MARK: - Reading

    public static func parse(_ text: String) throws -> CustomMap {
        let size = text.utf8.count
        guard size <= maxReadBytes else { throw CustomMapError.tooLarge(size) }
        var version: Int?
        var name: String?
        var world: World?
        var path: [GridPoint] = []
        var blocked: Set<GridPoint> = []
        var objects: [GridPoint: String] = [:]
        // Swift splits "\r\n" as one character, so split on both kinds of line end.
        let lines = text.split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }
        for (index, raw) in lines.enumerated() {
            let line = raw.trimmed(" \t\r")
            let number = index + 1
            if line.hasPrefix("#!") {
                let body = line.dropFirst(2)
                let key = body.prefix { $0 != " " && $0 != "\t" }
                let value = body.dropFirst(key.count).trimmed(" \t")
                switch key {
                case header.dropFirst(2):
                    guard version == nil else { continue }
                    guard let v = Int(value), v >= 1 else { throw CustomMapError.invalidLine(number, excerpt(line)) }
                    guard v <= formatVersion else { throw CustomMapError.newerFormat(v) }
                    version = v
                case "name":
                    if name == nil { name = value }
                case "world":
                    if world == nil { world = World(rawValue: value.lowercased()) ?? .default }
                case "deco":
                    let parts = value.split(whereSeparator: { $0 == " " || $0 == "\t" })
                    guard parts.count == 2 else { throw CustomMapError.invalidLine(number, excerpt(line)) }
                    let cell = try point(String(parts[1]), separator: ";", lineNumber: number, line: line)
                    // Resolved below, when the world is known (the #!world line may come later).
                    if objects[cell] == nil { objects[cell] = String(parts[0]) }
                default:
                    continue   // unknown key: from a newer format revision, or a comment like "#!!!"
                }
                continue
            }
            if line.isEmpty || line.hasPrefix("#") { continue }
            let lower = line.lowercased()
            // The same decisions as GameMap.parse, so both read the same cells.
            if lower.hasSuffix(".jpg") || lower.hasSuffix(".png") || lower.hasSuffix(".bmp") {
                continue   // background image of the original format; own maps use a world
            } else if line.contains(",") {
                path.append(try point(line, separator: ",", lineNumber: number, line: line))
            } else if line.contains(";") {
                blocked.insert(try point(line, separator: ";", lineNumber: number, line: line))
            }
        }
        guard version != nil else { throw CustomMapError.missingHeader }
        let mapWorld = world ?? .default
        // An obstacle of another world or an unknown one (from a newer app) becomes slot 1 of this world.
        let decorations = objects.mapValues { mapWorld.slot(of: $0) ?? 1 }
        var map = CustomMap(name: name ?? "", world: mapWorld, path: path, blocked: blocked, decorations: decorations)
        map.sourceByteCount = size
        return map
    }

    /// Coordinates beyond this are refused while reading (the validation rule allows 0…15): keeps all
    /// later arithmetic small, whatever the text says.
    static let readableCoordinates = -999...999

    private static func point(_ text: String, separator: Character, lineNumber: Int, line: String) throws -> GridPoint {
        let parts = text.split(separator: separator, omittingEmptySubsequences: false).map { $0.trimmed(" \t") }
        guard parts.count == 2, let x = Int(parts[0]), let y = Int(parts[1]),
              readableCoordinates.contains(x), readableCoordinates.contains(y) else {
            throw CustomMapError.invalidLine(lineNumber, excerpt(line))
        }
        return GridPoint(x: x, y: y)
    }

    /// The start of a refused line, for the error message (a refused line can be 64 KB long).
    private static func excerpt(_ line: String) -> String { String(line.prefix(40)) }

    /// Control characters (line breaks, tab, NUL …) and line/paragraph separators: not allowed in a name.
    /// Format characters such as the zero-width joiner of emoji stay allowed.
    static func breaksLine(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .lineSeparator, .paragraphSeparator: return true
        default: return false
        }
    }

    /// Names are compared and hashed in Unicode NFC, so "é" typed in two ways gives the same map id.
    static func normalizedName(_ name: String) -> String {
        name.precomposedStringWithCanonicalMapping.trimmed(" \t")
    }

    // MARK: - Writing

    /// The canonical text: always the same text for the same map (fixed order of lines, cells sorted by
    /// row, then column; the path in walking order). This text is shared and hashed for the id.
    public var canonicalText: String {
        var out = "\(Self.header) \(Self.formatVersion)\n"
        // Never a line break or another control character in the name line, so the text stays readable
        // even for a map that fails validation.
        var line = String.UnicodeScalarView()
        line.append(contentsOf: name.unicodeScalars.filter { !Self.breaksLine($0) })
        out += "#!name \(String(line))\n"
        out += "#!world \(world.rawValue)\n"
        out += "# path\n"
        for p in path { out += "\(p.x),\(p.y)\n" }
        let cells = Self.sorted(allBlocked)
        if !cells.isEmpty {
            out += "# blocked cells\n"
            for c in cells { out += "\(c.x);\(c.y)\n" }
        }
        let decorated = Self.sorted(Set(decorations.keys))
        if !decorated.isEmpty {
            out += "# decorations\n"
            for c in decorated { out += "#!deco \(object(at: c)!) \(c.x);\(c.y)\n" }
        }
        return out
    }

    private static func sorted(_ cells: Set<GridPoint>) -> [GridPoint] {
        cells.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
    }

    /// Content address: "u:" and the first 16 hex characters of SHA-256 over the canonical text (UTF-8).
    /// The same on every device; built-in map ids never start with "u:".
    public var id: String {
        let digest = SHA256.hash(data: Data(canonicalText.utf8))
        return "u:" + digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// What the game plays: "g:" and 16 hex characters of SHA-256 over the path (fast lanes and jumps are
    /// steps of it) and the cells nobody can build on. Name, world and the look of the obstacles do not
    /// count, so renaming a map or switching its world keeps its test game.
    public var gameplayID: String {
        var text = "path\n"
        for p in path { text += "\(p.x),\(p.y)\n" }
        text += "blocked\n"
        for c in Self.sorted(allBlocked) { text += "\(c.x);\(c.y)\n" }
        let digest = SHA256.hash(data: Data(text.utf8))
        return "g:" + digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Validation

    public enum Rule: String, CaseIterable, Sendable {
        /// Text size in bytes (the larger of the text read and the canonical text).
        case size
        /// Path points, blocked and decorated cells outside 0…15 (actual = how many).
        case coordinates
        /// The path starts on the edge of the board (actual 1 = yes).
        case startOnEdge
        /// The visible length of the path in cells (as `GameMap.cellLength`).
        case cellLength
        /// Steps that are none of: one cell straight or diagonal, a straight fast lane of 2…4 cells, a jump
        /// (actual = how many). A step to the same cell is not allowed either.
        case steps
        /// Jumps: steps neither straight nor one cell diagonal.
        case jumps
        /// Blocked and decorated cells together.
        case blockedCount
        /// Blocked or decorated cells on the path, fast-lane cells included (actual = how many).
        case blockedOffPath
        /// Free cells within tower range (50 px) of a path point, the same measure as the computer's cell scoring.
        case buildableCells
        /// Name length in characters; empty, too long, or with a line break / control character fails.
        case name
    }

    public struct RuleResult: Equatable, Sendable {
        public let rule: Rule
        public let passed: Bool
        public let actual: Int
        public let limit: ClosedRange<Int>
    }

    public static let maxBytes = 8 * 1024
    /// Every built-in map fits (the longest, Rennbahn, has 105 cells with its laps).
    public static let cellLengthLimit = 20...120
    public static let fastLaneFactors = 2...4
    public static let maxJumps = 4
    public static let maxBlocked = 40
    public static let minBuildableCells = 40
    /// Tower range used for the `buildableCells` rule, in pixels.
    public static let buildRange = 50

    /// The result of every rule, in the order of `Rule.allCases` (for the editor's traffic light).
    public func validate() -> [RuleResult] {
        var results: [RuleResult] = []
        func add(_ rule: Rule, _ actual: Int, _ limit: ClosedRange<Int>, passed: Bool? = nil) {
            results.append(RuleResult(rule: rule, passed: passed ?? limit.contains(actual), actual: actual, limit: limit))
        }
        let canonical = canonicalText
        add(.size, max(sourceByteCount, canonical.utf8.count), 0...Self.maxBytes)

        let inside = { (c: GridPoint) in (0..<Board.cells).contains(c.x) && (0..<Board.cells).contains(c.y) }
        let blockedCells = allBlocked
        add(.coordinates, path.filter { !inside($0) }.count + blockedCells.filter { !inside($0) }.count, 0...0)

        let last = Board.cells - 1
        let onEdge = path.first.map { inside($0) && ($0.x == 0 || $0.y == 0 || $0.x == last || $0.y == last) } ?? false
        add(.startOnEdge, onEdge ? 1 : 0, 1...1)
        add(.cellLength, cellLength, Self.cellLengthLimit)

        var badSteps = 0, jumps = 0
        for (a, b) in zip(path, path.dropFirst()) {
            let dx = abs(b.x - a.x), dy = abs(b.y - a.y)
            if dx == 0 && dy == 0 {
                badSteps += 1
            } else if dx == 0 || dy == 0 {
                if dx + dy > Self.fastLaneFactors.upperBound { badSteps += 1 }
            } else if !(dx == 1 && dy == 1) {
                jumps += 1
            }
        }
        add(.steps, badSteps, 0...0)
        add(.jumps, jumps, 0...Self.maxJumps)
        add(.blockedCount, blockedCells.count, 0...Self.maxBlocked)

        let cells = GameMap.pathCells(of: path, within: inside)
        add(.blockedOffPath, blockedCells.intersection(cells).count, 0...0)

        var buildable = 0
        let range = Self.buildRange * Board.milli
        let points = path.filter(inside)
        for y in 0..<Board.cells {
            for x in 0..<Board.cells {
                let cell = GridPoint(x: x, y: y)
                guard !cells.contains(cell), !blockedCells.contains(cell) else { continue }
                if GameMap.isInRange(cell, of: points, range: range) { buildable += 1 }
            }
        }
        add(.buildableCells, buildable, Self.minBuildableCells...(Board.cells * Board.cells))

        let clean = !name.unicodeScalars.contains(where: Self.breaksLine)
        let length = name.count
        add(.name, length, 1...MatchSetup.maxNameLength, passed: clean && (1...MatchSetup.maxNameLength).contains(length))
        return results
    }

    /// All rules pass.
    public var isValid: Bool { validate().allSatisfy(\.passed) }

    /// The map for the simulation: id is the content address, blocked cells include the decorations.
    /// Only for a valid map; otherwise throws `CustomMapError.invalid` with the failed rules.
    public func gameMap() throws -> GameMap {
        let failed = validate().filter { !$0.passed }.map(\.rule)
        guard failed.isEmpty else { throw CustomMapError.invalid(failed) }
        return try GameMap(id: id, name: name, imageName: "", path: path, blocked: allBlocked)
    }
}

public enum CustomMapError: Error, Equatable, Sendable {
    /// The text is larger than `CustomMap.maxReadBytes` and was not read.
    case tooLarge(Int)
    /// No `#!creepsmash-map` line: not a map file.
    case missingHeader
    /// Made by a newer app ("newer app needed").
    case newerFormat(Int)
    /// A known line with a wrong value (line number, start of the line).
    case invalidLine(Int, String)
    /// Rules that failed (`gameMap()`).
    case invalid([CustomMap.Rule])
}

extension GameMap {
    /// Cells of a path: the points and the cells skipped by straight fast lanes (as `pathCells`).
    /// Only points that pass `include` are taken, so validation stays cheap for coordinates far outside.
    static func pathCells(of path: [GridPoint], within include: (GridPoint) -> Bool = { _ in true }) -> Set<GridPoint> {
        var cells = Set(path.filter(include))
        for (a, b) in zip(path, path.dropFirst()) where (a.x == b.x || a.y == b.y) && include(a) && include(b) {
            let dx = (b.x - a.x).signum(), dy = (b.y - a.y).signum()
            var c = a
            while c != b {
                c = GridPoint(x: c.x + dx, y: c.y + dy)
                cells.insert(c)
            }
        }
        return cells
    }

    /// Whether the center of `cell` is closer than `range` (milli-pixels) to the center of one of the points.
    /// The same measure as the computer's cell scoring (`Bot`).
    static func isInRange(_ cell: GridPoint, of points: [GridPoint], range: Int) -> Bool {
        points.contains { isInRange(cell, of: $0, range: range) }
    }

    /// Whether the center of `cell` is closer than `range` (milli-pixels) to the center of `point`.
    static func isInRange(_ cell: GridPoint, of point: GridPoint, range: Int) -> Bool {
        let c = Board.center(of: cell), q = Board.center(of: point)
        return distanceSquared(c.x, c.y, q.x, q.y) < range * range
    }
}

extension CustomMap.World {
    /// The world that fits a built-in map, for a copy of it: Asteroiden in space, Polarlicht polar,
    /// Vulkan volcano, Platine hardware, Stromschnellen ocean; the others on the meadow.
    public static func matching(_ map: GameMap) -> CustomMap.World {
        switch map.id {
        case "asteroiden": .space
        case "polarlicht": .polar
        case "vulkan": .volcano
        case "platine": .circuit
        case "stromschnellen": .ocean
        default: .meadow
        }
    }
}
