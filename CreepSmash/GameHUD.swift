import Foundation
import CreepSmashCore

/// Values for the header and the control panel, read from the game state. Changes at most once per tick.
struct GameHUD: Equatable {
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

    var tick = 0
    var phase: Phase = .countdown(seconds: 0)
    var credits = 0
    var available = 0
    var income = 0
    var lives = 0
    var secondsToIncome = 0
    /// Remaining share of the time until the next income payment (1 = just paid).
    var incomeFraction = 1.0
    var myName = ""
    var opponentName = ""
    var opponentLives = 0
    var opponentIncome = 0
    /// More than two players: all opponents in ring order, and where the own creeps go.
    var opponents: [OpponentInfo] = []
    var sendMode: SendMode = .next
}

extension GameHUD {
    /// The values as the player `me` sees them. `shownOpponent`: the opponent in the header (nil: none);
    /// `sendMode`: the send mode to show (a chosen one may not have taken effect yet).
    init(game: Game, me: Int, shownOpponent: Int?, sendMode: SendMode) {
        let board = game.players[me]
        let tickDuration = Double(game.rules.tickMilliseconds) / 1000
        tick = game.tick
        if game.isFinished || board.isDead {
            phase = .finished(rank: board.rank)
        } else if !game.isStarted {
            phase = .countdown(seconds: Int((Double(game.ticksUntilStart) * tickDuration).rounded(.up)))
        } else {
            phase = .running
        }
        // A player without a name (network game) is shown as "You", "Opponent" or "Player n".
        myName = board.name.isEmpty ? L("You") : board.name
        credits = board.credits
        available = board.credits - game.reservedCredits(player: me)
        income = board.income
        lives = board.lives
        secondsToIncome = Int((Double(game.ticksUntilIncome) * tickDuration).rounded(.up))
        let interval = game.isStarted ? game.rules.incomeIntervalTicks : max(1, game.rules.startTick)
        incomeFraction = Double(game.ticksUntilIncome) / Double(interval)
        if let o = shownOpponent {
            opponentName = game.displayName(o, me: me)
            opponentLives = game.players[o].lives
            opponentIncome = game.players[o].income
        }
        self.sendMode = sendMode
        if game.players.count > 2 {
            let next = game.opponent(of: me)
            let count = game.players.count
            opponents = game.players.indices.filter { $0 != me }
                .sorted { ($0 - me + count) % count < ($1 - me + count) % count }
                .map { i in
                    let p = game.players[i]
                    return OpponentInfo(id: i, name: game.displayName(i, me: me), lives: max(0, p.lives), income: p.income,
                                        isDead: p.isDead,
                                        isTarget: !p.isDead && (sendMode == .all || (sendMode == .next && i == next)))
                }
        }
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
