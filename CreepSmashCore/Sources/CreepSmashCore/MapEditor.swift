/// The model behind the map workshop's editor: a draft `CustomMap` with the drawing tools, undo and redo.
///
/// Drawing rules (they keep a drawn path playable and readable):
/// - The path starts on the edge of the board.
/// - Dragging from cell to cell appends steps; gaps on a straight line (also diagonal) are filled.
/// - Dragging back onto the previous point removes the last step.
/// - The path may cross itself only straight across: after stepping onto a path cell the next step has
///   to continue in the same direction.
/// - Drawing over an obstacle removes it.
/// A gesture is one undo step: `beginStroke()` before, `endStroke()` after.
public struct MapEditor: Sendable {
    public enum Tool: String, CaseIterable, Sendable {
        case path, fastLane, jump, obstacle, eraser
    }

    private struct Snapshot: Equatable, Sendable {
        var world: CustomMap.World
        var path: [GridPoint]
        var blocked: Set<GridPoint>
        var decorations: [GridPoint: Int]
    }

    public private(set) var map: CustomMap
    private var undoStack: [Snapshot] = []
    private var redoStack: [Snapshot] = []
    /// State at the start of the running gesture (nil: no gesture).
    private var strokeStart: Snapshot?
    /// Undo steps kept.
    static let undoLimit = 200

    public init(map: CustomMap) {
        self.map = map
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    private var snapshot: Snapshot {
        get { Snapshot(world: map.world, path: map.path, blocked: map.blocked, decorations: map.decorations) }
        set {
            map.world = newValue.world
            map.path = newValue.path
            map.blocked = newValue.blocked
            map.decorations = newValue.decorations
        }
    }

    public mutating func undo() {
        guard let last = undoStack.popLast() else { return }
        redoStack.append(snapshot)
        snapshot = last
    }

    public mutating func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(snapshot)
        snapshot = next
    }

    public mutating func beginStroke() {
        if strokeStart == nil { strokeStart = snapshot }
    }

    /// Ends a gesture; returns whether it changed the map.
    @discardableResult
    public mutating func endStroke() -> Bool {
        guard let start = strokeStart else { return false }
        strokeStart = nil
        guard start != snapshot else { return false }
        undoStack.append(start)
        if undoStack.count > Self.undoLimit { undoStack.removeFirst(undoStack.count - Self.undoLimit) }
        redoStack.removeAll()
        return true
    }

    /// One action as its own undo step (a tap, a world switch).
    @discardableResult
    private mutating func single(_ change: (inout MapEditor) -> Bool) -> Bool {
        let inStroke = strokeStart != nil
        if !inStroke { beginStroke() }
        let changed = change(&self)
        if !inStroke { endStroke() }
        return changed
    }

    /// The name is not part of undo (it is typed in its own field).
    public mutating func setName(_ name: String) {
        map.name = name
    }

    /// Changes the world; every obstacle keeps its slot (tree → asteroid …).
    public mutating func setWorld(_ world: CustomMap.World) {
        guard world != map.world else { return }
        single { $0.map.switchWorld(to: world); return true }
    }

    // MARK: Cells

    static func isInside(_ c: GridPoint) -> Bool {
        (0..<Board.cells).contains(c.x) && (0..<Board.cells).contains(c.y)
    }

    static func isOnEdge(_ c: GridPoint) -> Bool {
        isInside(c) && (c.x == 0 || c.y == 0 || c.x == Board.cells - 1 || c.y == Board.cells - 1)
    }

    /// Cells the path covers, fast-lane cells included.
    public var pathCells: Set<GridPoint> { GameMap.pathCells(of: map.path, within: Self.isInside) }

    private mutating func clearObstacle(at cell: GridPoint) {
        map.decorations[cell] = nil
        map.blocked.remove(cell)
    }

    /// Direction a step has to keep after stepping onto the own path (nil: free to turn).
    var requiredDirection: (dx: Int, dy: Int)? {
        let path = map.path
        guard path.count >= 2, let last = path.last else { return nil }
        let before = GameMap.pathCells(of: Array(path.dropLast()), within: Self.isInside)
        guard before.contains(last) else { return nil }
        let a = path[path.count - 2]
        return ((last.x - a.x).signum(), (last.y - a.y).signum())
    }

    // MARK: Path

    /// Path tool, called for every cell the finger reaches. Returns whether the path changed.
    ///
    /// `heading` is the finger's direction on its way into `cell` (board units, y downwards). A step to a
    /// diagonal neighbour becomes a diagonal step only when the finger clearly moves diagonally
    /// (`isDiagonal`); otherwise the path goes round the corner through a neighbouring cell, straight on
    /// first. Without a heading every diagonal neighbour is a diagonal step.
    @discardableResult
    public mutating func drawPath(to cell: GridPoint, heading: (x: Double, y: Double)? = nil) -> Bool {
        if let heading, let last = map.path.last, abs(cell.x - last.x) == 1, abs(cell.y - last.y) == 1,
           !(map.path.count >= 2 && cell == map.path[map.path.count - 2]), !Self.isDiagonal(heading) {
            return cutCorner(from: last, to: cell, heading: heading)
        }
        return drawPath(to: cell)
    }

    /// Whether a finger moving this way means a diagonal: within about 14° of 45°.
    public static func isDiagonal(_ heading: (x: Double, y: Double)) -> Bool {
        let a = abs(heading.x), b = abs(heading.y)
        guard max(a, b) > 0 else { return false }
        return min(a, b) / max(a, b) >= 0.6
    }

    /// Whether the finger clearly draws a diagonal: its last stretch (about a cell) and the one before
    /// (if the stroke is that long) both run at about 45°, the same way. A quick rounded corner has a
    /// 45° chord too, but the stretch before it is straight.
    public static func drawsDiagonal(recent: (x: Double, y: Double), before: (x: Double, y: Double)?) -> Bool {
        guard isDiagonal(recent) else { return false }
        guard let before else { return true }
        return isDiagonal(before) && (before.x > 0) == (recent.x > 0) && (before.y > 0) == (recent.y > 0)
    }

    /// From `last` to its diagonal neighbour `cell` through one of the two cells beside both.
    private mutating func cutCorner(from last: GridPoint, to cell: GridPoint, heading: (x: Double, y: Double)) -> Bool {
        let across = GridPoint(x: cell.x, y: last.y), down = GridPoint(x: last.x, y: cell.y)
        // Straight on first: the way the path came, else the way the finger mostly moves.
        var horizontalFirst = abs(heading.x) >= abs(heading.y)
        if map.path.count >= 2 {
            let before = map.path[map.path.count - 2]
            if before.y == last.y, before.x != last.x { horizontalFirst = true }
            if before.x == last.x, before.y != last.y { horizontalFirst = false }
        }
        let back = map.path.count >= 2 ? map.path[map.path.count - 2] : nil
        for corner in (horizontalFirst ? [across, down] : [down, across]) where corner != back && drawPath(to: corner) {
            drawPath(to: cell)
            return true
        }
        return false
    }

    /// Path tool without a heading (see above).
    @discardableResult
    public mutating func drawPath(to cell: GridPoint) -> Bool {
        guard Self.isInside(cell) else { return false }
        guard let last = map.path.last else {
            guard Self.isOnEdge(cell) else { return false }
            single { e in e.clearObstacle(at: cell); e.map.path = [cell]; return true }
            return true
        }
        if cell == last { return false }
        if map.path.count >= 2, cell == map.path[map.path.count - 2] {
            single { $0.map.path.removeLast(); return true }
            return true
        }
        let dx = cell.x - last.x, dy = cell.y - last.y
        guard dx == 0 || dy == 0 || abs(dx) == abs(dy) else { return false }
        let step = GridPoint(x: dx.signum(), y: dy.signum())
        var changed = false
        single { e in
            var at = last
            while at != cell {
                let next = GridPoint(x: at.x + step.x, y: at.y + step.y)
                guard e.appendStep(next) else { break }
                changed = true
                at = next
            }
            return changed
        }
        return changed
    }

    /// Appends one step to a neighbouring cell if the rules allow it.
    private mutating func appendStep(_ next: GridPoint) -> Bool {
        guard let last = map.path.last, Self.isInside(next), map.cellLength < CustomMap.cellLengthLimit.upperBound else { return false }
        let direction = (next.x - last.x, next.y - last.y)
        if let required = requiredDirection, required != direction { return false }
        if pathCells.contains(next) {
            // Onto the own path: only straight on, and not where the path itself just came from.
            if map.path.count >= 2 {
                let a = map.path[map.path.count - 2]
                let previous = ((last.x - a.x).signum(), (last.y - a.y).signum())
                guard previous == direction else { return false }
            }
            // The cell after the crossing has to be free to step on.
            let beyond = GridPoint(x: next.x + direction.0, y: next.y + direction.1)
            guard Self.isInside(beyond) else { return false }
        }
        clearObstacle(at: next)
        map.path.append(next)
        return true
    }

    /// Jump tool: from the end of the path to a free cell that is not in line with it (creeps fly across
    /// the board there). At most `CustomMap.maxJumps`.
    @discardableResult
    public mutating func jump(to cell: GridPoint) -> Bool {
        guard let last = map.path.last, Self.isInside(cell), requiredDirection == nil,
              !pathCells.contains(cell), map.cellLength < CustomMap.cellLengthLimit.upperBound else { return false }
        let dx = abs(cell.x - last.x), dy = abs(cell.y - last.y)
        guard dx != 0, dy != 0, max(dx, dy) > 1, jumpCount < CustomMap.maxJumps else { return false }
        return single { e in e.clearObstacle(at: cell); e.map.path.append(cell); return true }
    }

    var jumpCount: Int {
        zip(map.path, map.path.dropFirst()).filter { a, b in
            let dx = abs(b.x - a.x), dy = abs(b.y - a.y)
            return dx != 0 && dy != 0 && !(dx == 1 && dy == 1)
        }.count
    }

    /// Fast-lane tool: the straight (horizontal or vertical) run of the path through `cell` gets path
    /// points `factor` cells apart (1 = normal again, 2–4 = that many times faster).
    @discardableResult
    public mutating func setFastLane(at cell: GridPoint, factor: Int) -> Bool {
        guard (1...CustomMap.fastLaneFactors.upperBound).contains(factor) else { return false }
        let path = map.path
        func direction(_ k: Int) -> (Int, Int)? {   // of the segment k → k+1, if straight
            let a = path[k], b = path[k + 1]
            guard (a.x == b.x) != (a.y == b.y) else { return nil }
            return ((b.x - a.x).signum(), (b.y - a.y).signum())
        }
        func contains(_ k: Int) -> Bool {   // segment k → k+1 covers the cell
            let a = path[k], b = path[k + 1]
            guard direction(k) != nil else { return false }
            return min(a.x, b.x)...max(a.x, b.x) ~= cell.x && min(a.y, b.y)...max(a.y, b.y) ~= cell.y
        }
        guard path.count >= 2, let k = path.indices.dropLast().first(where: contains), let d = direction(k) else { return false }
        var first = k, end = k + 1
        while first > 0, let p = direction(first - 1), p == d { first -= 1 }
        while end < path.count - 1, let n = direction(end), n == d { end += 1 }
        let start = path[first], stop = path[end]
        let length = abs(stop.x - start.x) + abs(stop.y - start.y)
        var points: [GridPoint] = []
        var at = 0
        while at < length {
            points.append(GridPoint(x: start.x + d.0 * at, y: start.y + d.1 * at))
            at += factor
        }
        points.append(stop)
        let rebuilt = Array(path[..<first]) + points + Array(path[(end + 1)...])
        guard rebuilt != path else { return false }
        return single { $0.map.path = rebuilt; return true }
    }

    // MARK: Obstacles

    /// Obstacle tool: puts the world's obstacle `slot` on a free cell, or takes the same one away again.
    @discardableResult
    public mutating func toggleObstacle(at cell: GridPoint, slot: Int) -> Bool {
        guard Self.isInside(cell), CustomMap.slots.contains(slot), !pathCells.contains(cell) else { return false }
        if map.decorations[cell] == slot {
            return single { $0.map.decorations[cell] = nil; return true }
        }
        let isNew = map.decorations[cell] == nil && !map.blocked.contains(cell)
        guard !isNew || map.allBlocked.count < CustomMap.maxBlocked else { return false }
        return single { e in e.map.blocked.remove(cell); e.map.decorations[cell] = slot; return true }
    }

    /// Obstacle tool while dragging: places, never takes away.
    @discardableResult
    public mutating func placeObstacle(at cell: GridPoint, slot: Int) -> Bool {
        guard map.decorations[cell] != slot else { return false }
        return toggleObstacle(at: cell, slot: slot)
    }

    /// Eraser: removes an obstacle, or cuts the path off before that cell.
    @discardableResult
    public mutating func erase(at cell: GridPoint) -> Bool {
        guard Self.isInside(cell) else { return false }
        if map.decorations[cell] != nil || map.blocked.contains(cell) {
            return single { $0.clearObstacle(at: cell); return true }
        }
        let path = map.path
        // On a fast lane the eraser first makes it a normal lane again; the next stroke cuts the path.
        let onFastLane = path.indices.dropLast().contains { k in
            let a = path[k], b = path[k + 1]
            guard (a.x == b.x) != (a.y == b.y), abs(b.x - a.x) + abs(b.y - a.y) > 1 else { return false }
            return min(a.x, b.x)...max(a.x, b.x) ~= cell.x && min(a.y, b.y)...max(a.y, b.y) ~= cell.y
        }
        if onFastLane, setFastLane(at: cell, factor: 1) { return true }
        if let i = path.firstIndex(of: cell) {
            return single { $0.map.path = Array(path[..<i]); return true }
        }
        // A cell skipped by a fast lane or a straight step: cut after the segment's start.
        for k in path.indices.dropLast() {
            let a = path[k], b = path[k + 1]
            guard (a.x == b.x) != (a.y == b.y) else { continue }
            if min(a.x, b.x)...max(a.x, b.x) ~= cell.x && min(a.y, b.y)...max(a.y, b.y) ~= cell.y {
                return single { $0.map.path = Array(path[...k]); return true }
            }
        }
        return false
    }

    // MARK: Information

    /// The draft as a game map (without the rules; nil while the path is shorter than two points).
    public var draftGameMap: GameMap? {
        try? GameMap(id: "draft", name: map.name, imageName: "", path: map.path, blocked: map.allBlocked)
    }

    /// Value of each buildable cell for a tower: how many path points it reaches (the computer's cell
    /// scoring, in path points).
    public func towerValues() -> [GridPoint: Int] {
        guard let draft = draftGameMap else { return [:] }
        var values: [GridPoint: Int] = [:]
        for entry in Bot.cellScores(map: draft, level: .normal, style: .standard, improved: true) {
            values[entry.cell] = max(1, (entry.score + 50) / 100)
        }
        return values
    }

    /// Tempo of the map (only for a valid map).
    public var tempo: MapTempo? {
        guard let game = try? map.gameMap() else { return nil }
        return MapTempo(map: game)
    }
}
