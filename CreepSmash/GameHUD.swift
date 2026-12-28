import Foundation
import Observation
import CreepSmashCore

/// Values for the header and the control panel, read from the game state after every tick. Every value is
/// observed on its own and only set when it changes, so a view is evaluated again only when a value it shows
/// has changed – not 20 times a second because of the running clock.
///
/// The game state itself is not observed: a view that reads it directly has to read `tick` too.
@MainActor
@Observable
final class GameHUD {
    enum Phase: Equatable {
        case countdown(seconds: Int)
        case running
        case finished(rank: Int?)
    }

    /// One opponent for the overview with more than two players.
    struct OpponentInfo: Equatable, Identifiable {
        let id: Int
        var name: String
        var lives: Int
        var income: Int
        var isDead: Bool
        /// Receives the creeps this player sends (send mode "next" or "all").
        var isTarget: Bool
    }

    private(set) var tick = 0
    private(set) var phase: Phase = .countdown(seconds: 0)
    /// Over for everybody (`phase` is finished as soon as the own player is out).
    private(set) var isGameOver = false
    private(set) var credits = 0
    private(set) var available = 0
    private(set) var income = 0
    private(set) var lives = 0
    private(set) var secondsToIncome = 0
    /// Remaining share of the time until the next income payment (1 = just paid).
    private(set) var incomeFraction = 1.0
    private(set) var myName = ""
    /// Opponent whose board is shown large and whose values are in the header.
    private(set) var shownOpponent: Int?
    private(set) var opponentName = ""
    private(set) var opponentLives = 0
    private(set) var opponentIncome = 0
    /// More than two players: all opponents in ring order, and where the own creeps go.
    private(set) var opponents: [OpponentInfo] = []
    private(set) var sendMode: SendMode = .next
    /// Boards a sent creep lands on (send mode "all": every living opponent).
    private(set) var recipients = 1

    init() {}
}

extension GameHUD {
    /// The values as the player `me` sees them. `shownOpponent`: the opponent in the header (nil: none);
    /// `sendMode`: the send mode to show (a chosen one may not have taken effect yet).
    convenience init(game: Game, me: Int, shownOpponent: Int?, sendMode: SendMode) {
        self.init()
        update(game: game, me: me, shownOpponent: shownOpponent, sendMode: sendMode)
    }

    /// Takes over the values of the game (see `init`).
    func update(game: Game, me: Int, shownOpponent: Int?, sendMode: SendMode) {
        let board = game.players[me]
        let tickDuration = Double(game.rules.tickMilliseconds) / 1000
        set(\.tick, game.tick)
        if game.isFinished || board.isDead {
            set(\.phase, .finished(rank: board.rank))
        } else if !game.isStarted {
            set(\.phase, .countdown(seconds: Int((Double(game.ticksUntilStart) * tickDuration).rounded(.up))))
        } else {
            set(\.phase, .running)
        }
        set(\.isGameOver, game.isFinished)
        // A player without a name (network game) is shown as "You", "Opponent" or "Player n".
        set(\.myName, board.name.isEmpty ? L("You") : board.name)
        set(\.credits, board.credits)
        set(\.available, board.credits - game.reservedCredits(player: me))
        set(\.income, board.income)
        set(\.lives, board.lives)
        set(\.secondsToIncome, Int((Double(game.ticksUntilIncome) * tickDuration).rounded(.up)))
        let interval = game.isStarted ? game.rules.incomeIntervalTicks : max(1, game.rules.startTick)
        set(\.incomeFraction, Double(game.ticksUntilIncome) / Double(interval))
        set(\.shownOpponent, shownOpponent)
        if let o = shownOpponent {
            set(\.opponentName, game.displayName(o, me: me))
            set(\.opponentLives, game.players[o].lives)
            set(\.opponentIncome, game.players[o].income)
        }
        set(\.sendMode, sendMode)
        set(\.recipients, sendMode == .all ? max(1, game.opponents(of: me).count) : 1)
        if game.players.count > 2 {
            let next = game.opponent(of: me)
            let count = game.players.count
            set(\.opponents, game.players.indices.filter { $0 != me }
                .sorted { ($0 - me + count) % count < ($1 - me + count) % count }
                .map { i in
                    let p = game.players[i]
                    return OpponentInfo(id: i, name: game.displayName(i, me: me), lives: max(0, p.lives), income: p.income,
                                        isDead: p.isDead,
                                        isTarget: !p.isDead && (sendMode == .all || (sendMode == .next && i == next)))
                })
        }
    }

    /// Sets a value only if it is a new one: every assignment would evaluate the views that show it.
    private func set<Value: Equatable>(_ path: ReferenceWritableKeyPath<GameHUD, Value>, _ value: Value) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }
}

extension Game {
    /// Name as shown to the player `me`: players without a name are "You", "Opponent" or "Player n".
    func displayName(_ player: Int, me: Int) -> String {
        let name = players[player].name
        guard name.isEmpty else { return name }
        return player == me ? L("You") : (players.count > 2 ? L("Player \(player + 1)") : L("Opponent"))
    }
}
