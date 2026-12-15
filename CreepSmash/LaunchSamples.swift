import Foundation
import CreepSmashCore

/// Records for screenshots, added at launch (`LaunchScenario`): made-up games for the records page and a
/// simulated game for the evaluation.
@MainActor
enum LaunchSamples {
    /// "-sampleProgress": a few made-up games (simulator only).
    static func addMadeUpGames(playerName displayName: String, to records: any RecordKeeping) {
        // The course of the last made-up game: income grows, lives drop towards the end.
        // The game ends 80 % into the last round (as real games do).
        let course = (0...37).map { k in
            GameSample(tick: 100 + min(k, 36) * 300 + (k > 36 ? 240 : 0), myIncome: 200 + k * k * 9 + k * 40, opponentIncome: 200 + k * k * 8 + k * 25,
                       myLives: max(14, 20 - max(0, k - 26) / 2), opponentLives: max(0, 20 - max(0, k - 22) * 2),
                       myDamage: k * k * k * 40, opponentDamage: k * k * k * 33,
                       myHealthSent: k * k * k * 38, opponentHealthSent: k * k * k * 36,
                       players: [
                           PlayerSample(income: 200 + k * k * 9 + k * 40, lives: max(14, 20 - max(0, k - 26) / 2),
                                        damage: k * k * k * 40, healthSent: k * k * k * 38,
                                        arrived: k * k * k * 42, capacity: 5_000 + k * k * 450),
                           PlayerSample(income: 200 + k * k * 8 + k * 25, lives: max(0, 20 - max(0, k - 22) * 2),
                                        damage: k * k * k * 33, healthSent: k * k * k * 36,
                                        arrived: k * k * k * 40, capacity: 4_000 + k * k * 380),
                       ])
        }
        for i in 0..<14 {
            let level = Bot.Level.allCases[i % 3]
            let summary = GameSummary(mode: .computer(level), mapID: GameMap.all[i % GameMap.all.count].id,
                                      won: i % 4 != 3, durationTicks: (420 + i * 37) * 20, livesLeft: 20 - i % 7,
                                      livesLost: i % 7, maxIncome: 1_500 + i * 900, creepsSent: 60 + i * 9,
                                      creepsKilled: 80 + i * 13, towersBuilt: 9 + i, builtUltimate: i > 10,
                                      sentColossus: false, samples: i == 13 ? course : [],
                                      date: Date().addingTimeInterval(Double(-i) * 86_400),
                                      opponentName: "Computer · " + level.label,
                                      damageDealt: i == 13 ? 36 * 36 * 36 * 40 : nil,
                                      healthSent: i == 13 ? 36 * 36 * 36 * 38 : nil,
                                      playerNames: i == 13 ? [displayName, "Computer · " + level.label] : nil,
                                      me: i == 13 ? 0 : nil,
                                      towerValue: i == 13 ? 38_500 : nil,
                                      defense: i == 13 ? [
                                          DefenseRecord(healthArrived: 2_050_000, healthStopped: 1_930_000, towerSpent: 41_200,
                                                        earned: 410_000, zombieTowers: 0, zombieValue: 0, capacity: 5_400_000),
                                          DefenseRecord(healthArrived: 1_980_000, healthStopped: 1_610_000, towerSpent: 47_900,
                                                        earned: 380_000, zombieTowers: 0, zombieValue: 0, capacity: 2_900_000),
                                      ] : nil)
            _ = records.add(summary, playerName: displayName)
        }
    }

    /// "-simReport": the autopilot plays a whole game against a hard computer before the app shows anything
    /// (takes some seconds); the evaluation then shows a real course.
    static func addSimulatedGame(map: GameMap, playerName displayName: String, to records: any RecordKeeping) {
        let match = LocalMatch(map: map, playerName: displayName, opponents: [.hard], seed: 2)
        var pilot = Bot(player: 0, level: .hard, map: map, style: Bot.Style.varied(count: 2, seed: 3)[1])
        var stats = GameStats(me: 0, mode: .computer(.hard))
        while !match.game.isFinished && match.game.tick < 30 * 60 * 20 {
            for command in pilot.think(game: match.game) { match.issue(command) }
            match.advance()
            stats.observe(match.game)
        }
        _ = records.add(stats.summary(game: match.game, won: match.game.winner == 0,
                                                   opponentName: "Computer · " + Bot.Level.hard.label),
                                     playerName: displayName)
    }
}
