import SwiftUI
import CreepSmashCore

/// Final result as a panel over the frozen game – both boards remain visible behind it.
struct FinishedOverlay: View {
    let controller: GameController
    let rank: Int?
    let onRestart: () -> Void
    let onReport: () -> Void
    let onRecords: () -> Void
    let onExit: () -> Void

    var body: some View {
        // The table is read from the game state: while others play on, it changes with every tick.
        let _ = controller.hud.tick
        let over = controller.hud.isGameOver
        let result = GameResult(rank: rank, isOver: over, winner: controller.game.winner)
        let won = result == .won
        let title = won ? L("You won!") : (result == .draw ? L("Draw") : "Game Over")
        return ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            HStack(alignment: .center, spacing: Theme.s(28)) {
                VStack(alignment: .leading, spacing: Theme.s(6)) {
                    Text(title)
                        .font(Theme.pixel(24))
                        .foregroundStyle(won ? Theme.green : Theme.warning)
                    if let note = controller.endNote {
                        Text(note).font(Theme.mono(13)).foregroundStyle(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: Theme.s(300), alignment: .leading)
                    } else if !won {
                        Text("sad but true").font(Theme.mono(13)).foregroundStyle(Theme.text)
                    }
                    if controller.isGroup, let rank, result != .draw {
                        Text(L("Place \(rank) of \(controller.game.players.count)"))
                            .font(Theme.pixel(12)).foregroundStyle(won ? Theme.green : Theme.text)
                    }
                    // One column per player: you first, then the others in ring order.
                    let columns = [controller.me] + controller.game.opponents(of: controller.me)
                        + controller.game.players.indices.filter { $0 != controller.me && controller.game.players[$0].isDead }
                    let boards = columns.map { controller.game.players[$0] }
                    Grid(alignment: .leading, horizontalSpacing: Theme.s(14), verticalSpacing: Theme.s(3)) {
                        GridRow {
                            Text("")
                            ForEach(columns, id: \.self) { i in
                                // Long Game Center names must not push the table out of the panel.
                                Text(verbatim: i == controller.me ? L("You")
                                     : Self.short(controller.displayName(i), to: columns.count > 2 ? 11 : 20))
                                    .foregroundStyle(i == controller.me ? Theme.green : Theme.dimGreen)
                                    .lineLimit(1)
                            }
                        }
                        GridRow {
                            Text(L("Lives")).fixedSize()
                            ForEach(boards, id: \.index) { Text("\(max(0, $0.lives))") }
                        }
                        GridRow {
                            Text(L("Income")).fixedSize()
                            ForEach(boards, id: \.index) { Text(Format.table($0.income)) }
                        }
                        GridRow {
                            Text(L("Towers")).fixedSize()
                            ForEach(boards, id: \.index) { Text("\($0.towers.count)") }
                        }
                        GridRow {
                            Text(L("Tower value")).fixedSize()
                            ForEach(boards, id: \.index) { Text(Format.table($0.towerValue)) }
                        }
                    }
                    .font(Theme.mono(13))
                    .foregroundStyle(Theme.text)
                    Text(L("Game time \(Self.duration(ticks: controller.game.tick, rules: controller.game.rules))"))
                        .font(Theme.mono(12)).foregroundStyle(.gray)
                    if let outcome = controller.outcome { outcomeView(outcome) }
                }
                // Buttons below each other share one width.
                VStack(spacing: Theme.s(12)) {
                    if !controller.isOnline {
                        Button(L("Play again")) { onRestart() }.buttonStyle(MenuButtonStyle(fill: true))
                    } else if over || controller.game.players[controller.me].isDead {
                        // Also when only computers play on: the rematch starts once every person is out.
                        rematchButton
                    }
                    if controller.canWatch {
                        // The others still play: close the panel and watch (it opens again at the end).
                        Button(L("Watch")) { controller.spectating = true }
                            .buttonStyle(MenuButtonStyle(color: Theme.text, fill: true))
                    }
                    if controller.summary != nil {
                        Button(L("Evaluation")) { withoutSliding { onReport() } }
                            .buttonStyle(MenuButtonStyle(color: Theme.gold, fill: true))
                    }
                    // The overall statistics as a sheet over the result; closing it returns here.
                    Button(L("Records")) { withoutSliding { onRecords() } }
                        .buttonStyle(MenuButtonStyle(color: Theme.gold, fill: true))
                    Button(L("Back to menu")) { controller.leave(); onExit() }.buttonStyle(MenuButtonStyle(color: Theme.text, fill: true))
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .padding(Theme.s(22))
            .background(RoundedRectangle(cornerRadius: Theme.s(12)).fill(Color.black.opacity(0.82)))
            .overlay(RoundedRectangle(cornerRadius: Theme.s(12)).stroke(won ? Theme.green : Theme.warning, lineWidth: Theme.s(1.5)))
        }
    }

    /// Online: same map, same players, when everybody taps it. Below it, who already wants one.
    @ViewBuilder private var rematchButton: some View {
        let rematch = controller.rematch
        let mine = rematch.votes.contains(controller.me)
        VStack(spacing: Theme.s(6)) {
            Button(L("Rematch")) { controller.requestRematch() }
                .buttonStyle(MenuButtonStyle(fill: true))
                .disabled(!rematch.possible || mine)
                .opacity(rematch.possible && !mine ? 1 : 0.4)
            if rematch.possible, !rematch.without.isEmpty {
                // Somebody went back to the menu: the rematch is without them.
                Text(L("Without \(rematch.without.joined(separator: ", ")) (left)"))
                    .font(Theme.mono(12)).foregroundStyle(.gray)
            }
            if let note = rematch.unavailableNote {
                Text(note).font(Theme.mono(12)).foregroundStyle(.gray)
            } else if mine {
                Text(L("Waiting for the others …")).font(Theme.mono(12)).foregroundStyle(Theme.text)
            } else if let other = rematch.votes.sorted().first {
                Text(L("\(controller.displayName(other)) wants a rematch")).font(Theme.mono(12)).foregroundStyle(Theme.green)
            }
        }
    }

    /// Which leaderboard the game counts for: "Normal", or "Normal · 3 opponents".
    private var leaderboardName: String? {
        switch controller.mode {
        case let .computer(level)?: level.label
        case let .computerGroup(level, opponents)?: level.label + " · " + L("\(opponents) opponents")
        default: nil
        }
    }

    /// New achievements and leaderboard place at the end of the game.
    @ViewBuilder private func outcomeView(_ outcome: PlayerRecord.Outcome) -> some View {
        if let place = outcome.leaderboardPlace, let board = leaderboardName {
            Label(L("Place \(place) in your best times (\(board))"), systemImage: "list.number")
                .font(Theme.mono(13)).foregroundStyle(Theme.gold)
                .padding(.top, Theme.s(4))
        }
        if !outcome.unlocked.isEmpty {
            Text(L("New achievements")).font(Theme.pixel(10)).foregroundStyle(Theme.green)
                .padding(.top, Theme.s(6))
            ForEach(outcome.unlocked.prefix(4), id: \.id) { item in
                if let achievement = Achievement.all.first(where: { $0.id == item.id }) {
                    HStack(spacing: Theme.s(8)) {
                        Image(systemName: achievement.symbol)
                            .foregroundStyle(achievement.color(tier: item.tier))
                            .frame(width: Theme.s(20))
                        Text(achievement.title).foregroundStyle(Theme.text)
                        Text(achievement.requirement(achievement.tiers[item.tier - 1]))
                            .foregroundStyle(.gray)
                            .lineLimit(1)
                    }
                    .font(Theme.mono(12))
                }
            }
            if outcome.unlocked.count > 4 {
                Text(L("and \(outcome.unlocked.count - 4) more")).font(Theme.mono(12)).foregroundStyle(.gray)
            }
        }
    }

    /// A name cut to `length` characters, with "…" when it was longer.
    static func short(_ name: String, to length: Int) -> String {
        name.count <= length ? name : String(name.prefix(length - 1)) + "…"
    }

    static func duration(ticks: Int, rules: Rules) -> String {
        let seconds = ticks * rules.tickMilliseconds / 1000
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
