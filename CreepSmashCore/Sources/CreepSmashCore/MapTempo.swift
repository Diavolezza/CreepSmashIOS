/// How fast games on a map go: how much a fixed defense can do. All players play on the same map,
/// so a map makes no game unfair – it makes it calm (towers get much out of their money, attacks rarely
/// get through, long games) or fast (towers get little, small waves get through, short games).
///
/// Measure: the computer builds a fixed defense worth 3,000 credits on the cells it would choose in a
/// game; then standard waves that no such defense can stop walk the path, played exactly as in the game.
/// The score is the share of their health the defense takes away on one pass, in per mille: high = calm.
/// Deterministic: the same map always gives the same score.
public enum MapTempo: Int, CaseIterable, Comparable, Sendable {
    case veryCalm, calm, normal, fast, veryFast

    public static func < (a: MapTempo, b: MapTempo) -> Bool { a.rawValue < b.rawValue }

    /// The defense, strongest towers on the best cells (3,000 credits).
    static let defense: [TowerKind] = [.splash, .splash, .splash, .splash, .slow, .slow]
        + Array(repeating: .basic, count: 16) + [.splash, .splash]
    /// The standard waves: a normal and a fast creep type, too strong for the defense, so the score measures
    /// how much damage the defense gets in, not where a wave happens to break through.
    static let waves: [(type: CreepType, count: Int)] = [(.demeter, 20), (.speedyRaider, 10)]

    /// Share of the waves' health the defense takes away on one pass, in per mille (high = calm map).
    public static func score(of map: GameMap, rules: Rules = .standard) -> Int {
        let cells = Bot.cellScores(map: map, level: .normal, style: .standard, improved: true).map(\.cell)
        var towers: [Tower] = []
        for (i, kind) in defense.enumerated() where i < cells.count {
            towers.append(Tower(id: i + 1, kind: kind, cell: cells[i], activity: .ready, strategy: kind.defaultStrategy,
                                totalPrice: kind.stats(level: 1).price))
        }
        // per mille of each wave, averaged: both waves weigh the same
        let shares = waves.map { wave in
            let sent = wave.type.stats.health * wave.count
            return min(sent, damage(map: map, towers: towers, wave: wave, rules: rules)) * 1_000 / max(1, sent)
        }
        return shares.reduce(0, +) / max(1, shares.count)
    }

    /// Damage the towers deal to one wave until every creep has died or arrived (as `Bot.playWave`).
    static func damage(map: GameMap, towers: [Tower], wave: (type: CreepType, count: Int), rules: Rules) -> Int {
        var r = rules
        r.startTick = 0
        r.startLives = 1_000
        r.startCredits = 1_000_000_000
        let scratch = Game(map: map, playerNames: ["attacker", "defender"], rules: r)
        scratch.players[1].towers = towers
        scratch.schedule(ScheduledCommand(tick: 0, player: 0, sequence: 1, command: .sendCreeps(type: wave.type, count: wave.count)))
        var finished = 0
        while finished < wave.count && scratch.tick < 6_000 {
            scratch.step()
            for event in scratch.events {
                switch event {
                case .creepKilled(1, _, _, _, _, _), .creepEscaped(1, _, _, _): finished += 1
                default: break
                }
            }
        }
        return scratch.players[1].damageDealt
    }

    /// Scores of the built-in maps, sorted (the scale for the classes).
    public static let builtInScores: [Int] = GameMap.all.map { score(of: $0) }.sorted()

    /// The class of a score (high score = calm): thirds of the built-in maps (of 14: the four with the
    /// highest scores calm, the four lowest fast, six normal), beyond the built-in range very calm or very fast.
    public static func classify(score: Int, scale: [Int] = builtInScores) -> MapTempo {
        guard let low = scale.first, let high = scale.last else { return .normal }
        let third = max(1, scale.count / 3)
        if score > high { return .veryCalm }
        if score < low { return .veryFast }
        if score >= scale[scale.count - third] { return .calm }
        if score <= scale[third - 1] { return .fast }
        return .normal
    }

    /// German and English names for the app come with the editor; ids for logs and tests.
    public var id: String { ["veryCalm", "calm", "normal", "fast", "veryFast"][rawValue] }

    public init(map: GameMap) {
        self = MapTempo.classify(score: MapTempo.score(of: map))
    }
}
