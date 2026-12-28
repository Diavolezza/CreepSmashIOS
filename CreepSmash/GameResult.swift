/// How a game ended for one player, as the result panel shows it.
enum GameResult: Equatable {
    case won, draw, lost

    /// `rank` is the player's place, `isOver` whether the game is over for everybody, `winner` the last one alive.
    ///
    /// The place alone is not enough: if the last players go out in the same tick, nobody wins, but the game still
    /// gives them the places 2 and 1. Whoever went out before them (place 3 or 4) has lost.
    init(rank: Int?, isOver: Bool, winner: Int?) {
        if isOver, winner == nil, (rank ?? 1) <= 2 {
            self = .draw
        } else {
            self = rank == 1 ? .won : .lost
        }
    }
}
