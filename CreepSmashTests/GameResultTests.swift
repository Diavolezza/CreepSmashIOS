import XCTest
import CreepSmashCore
@testable import CreepSmash

/// What the result panel says at the end of a game (`GameResult`).
@MainActor
final class GameResultTests: XCTestCase {
    /// Both lose their last life in the same tick: a draw for both, although one of them gets place 1.
    func testBothOutInTheSameTickIsADrawForBoth() throws {
        let game = try finishedGame(names: ["Anna", "Bert"], surrenders: [[0, 1]])
        XCTAssertNil(game.winner)
        XCTAssertEqual(Set(game.players.map(\.rank)), [1, 2], "the places alone would show a winner")
        XCTAssertEqual(game.players.indices.map { result(of: $0, in: game) }, [.draw, .draw])
    }

    func testOneWinsTheOtherLoses() throws {
        let game = try finishedGame(names: ["Anna", "Bert"], surrenders: [[0]])
        XCTAssertEqual(game.winner, 1)
        XCTAssertEqual(game.players.indices.map { result(of: $0, in: game) }, [.lost, .won])
    }

    /// Whoever went out earlier has lost, also if the last two end in a draw.
    func testDrawOfTheLastTwoOfThree() throws {
        let game = try finishedGame(names: ["Anna", "Bert", "Cleo"], surrenders: [[2], [0, 1]])
        XCTAssertNil(game.winner)
        XCTAssertEqual(game.players.indices.map { result(of: $0, in: game) }, [.draw, .draw, .lost])
    }

    func testOutWhileOthersPlayOn() {
        XCTAssertEqual(GameResult(rank: 2, isOver: false, winner: nil), .lost)
        XCTAssertEqual(GameResult(rank: 4, isOver: false, winner: nil), .lost)
    }

    private func result(of player: Int, in game: Game) -> GameResult {
        GameResult(rank: game.players[player].rank, isOver: game.isFinished, winner: game.winner)
    }

    /// Plays a game in which the players of each group give up in the same tick, one group after the other.
    private func finishedGame(names: [String], surrenders: [[Int]]) throws -> Game {
        let game = Game(map: .blue, playerNames: names)
        while !game.isStarted { game.step() }
        for group in surrenders {
            for player in group {
                game.schedule(ScheduledCommand(tick: game.tick + 1, player: player, sequence: 0, command: .surrender))
            }
            for _ in 0..<3 { game.step() }
        }
        XCTAssertTrue(game.isFinished)
        return game
    }
}
