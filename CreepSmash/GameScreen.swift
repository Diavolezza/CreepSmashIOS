import SwiftUI
import CreepSmashCore

struct GameScreen: View {
    @Bindable var controller: GameController
    let onRestart: () -> Void
    let onExit: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @State private var showOptions = false
    @State private var showReport = false
    @State private var showRecords = false

    var body: some View {
        GeometryReader { geo in
            // The arrangement depends on the shape of the window: iPhone landscape – controls left and right
            // of the boards; iPad landscape – controls below the boards; a window taller than wide (possible
            // with iPad window resizing) – the boards on top of each other, the controls to their right.
            let ratio = geo.size.height / geo.size.width
            if ratio < 0.6 {
                WideLayout(controller: controller, size: geo.size)
            } else if ratio < 1.05 {
                if controller.isGroup { GroupTallLayout(controller: controller, size: geo.size) } else { TallLayout(controller: controller, size: geo.size) }
            } else {
                if controller.isGroup { GroupStackedLayout(controller: controller, size: geo.size) } else { StackedLayout(controller: controller, size: geo.size) }
            }
        }
        .padding(.horizontal, Theme.s(4))
        .background(Theme.background.ignoresSafeArea())
        // Tooltip of the tower or creep button under the pointer, above everything else.
        .overlayPreferenceValue(HoverTipKey.self) { tip in
            if let tip { HoverTipBubble(tip: tip) }
        }
        .overlay { if controller.isPaused, !isFinished, controller.connectionProblem == nil { pauseOverlay } }
        .overlay {
            // Watching: no result panel until the game is over for everybody.
            if case let .finished(rank) = controller.hud.phase, !(controller.spectating && !controller.game.isFinished) {
                if controller.testMap != nil { testFinishedOverlay(won: rank == 1) } else { finishedOverlay(rank: rank) }
            }
        }
        .overlay(alignment: .bottom) { if controller.spectating && !controller.game.isFinished { spectatorBar } }
        .overlay { if let problem = controller.connectionProblem { problemOverlay(problem) } }
        .overlay { if let note = controller.handoverNote, controller.connectionProblem == nil { handoverOverlay(note) } }
        .sheet(isPresented: $showOptions) { OptionsView() }
        // Records and evaluation fill the screen: over the game behind them they were hard to read.
        .fullScreenCover(isPresented: $showRecords) { HallOfFameView(tab: .statistics) }
        .fullScreenCover(isPresented: $showReport) {
            if let summary = controller.summary {
                GameReportView(summary: summary, myName: controller.hud.myName)
            }
        }
        .onAppear { controller.start() }
        .onDisappear { controller.stop() }
        .onChange(of: scenePhase) { _, phase in
            NetLog.log("scene \(phase)")
            // Online only in the background: a brief "inactive" (notification, Control Center, Game Center
            // banner) must not stop the others' game.
            let away = controller.isOnline ? phase == .background : phase != .active
            if away, !isFinished { controller.setPaused(true) }
        }
    }

    private var isFinished: Bool {
        if case .finished = controller.hud.phase { return true }
        return false
    }

    private var pauseOverlay: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            if let countdown = controller.netPause?.countdown {
                // Online: both see the countdown before the game goes on.
                VStack(spacing: Theme.s(10)) {
                    Text(verbatim: "\(countdown)").font(Theme.pixel(72)).foregroundStyle(Theme.green)
                    Text(L("The game goes on …")).font(Theme.mono(15)).foregroundStyle(Theme.text)
                }
            } else {
                pausePanel
            }
        }
    }

    private var pausePanel: some View {
        VStack(spacing: Theme.s(14)) {
                Text(L("Pause")).font(Theme.pixel(28)).foregroundStyle(Theme.green)
                if controller.canSave {
                    // A game against the computer need not be played in one go (a tester did not know).
                    Text(L("Your game is saved. With “Continue later” you can close the app and go on from the menu."))
                        .font(Theme.mono(14)).foregroundStyle(Theme.text)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: Theme.s(440))
                }
                if let pause = controller.netPause {
                    let time = String(format: "%d:%02d", pause.secondsLeft / 60, pause.secondsLeft % 60)
                    Text(pauseText(pause, time: time))
                        .font(Theme.mono(14)).foregroundStyle(Theme.text)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: Theme.s(440))
                }
                // Buttons below each other share one width.
                VStack(spacing: Theme.s(14)) {
                    // Online only the one who paused can go on.
                    if !controller.pausedByOpponent {
                        Button(L("Resume")) { controller.setPaused(false) }
                            .buttonStyle(MenuButtonStyle(fill: true))
                    }
                    Button(L("Options")) { showOptions = true }
                        .buttonStyle(MenuButtonStyle(color: Theme.text, fill: true))
                    if controller.canSave {
                        // The game is kept and can be continued from the menu, even after closing the app.
                        Button(L("Continue later")) { controller.leaveForLater(); onExit() }
                            .buttonStyle(MenuButtonStyle(color: Theme.gold, fill: true))
                    }
                    Button(L("Give up")) { leave() }
                        .buttonStyle(MenuButtonStyle(color: Theme.warning, fill: true))
                }
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    private func pauseText(_ pause: GameController.NetPause, time: String) -> String {
        switch (pause.byMe, controller.isGroup) {
        case (true, false): L("Your opponent is waiting. If you do not go on within \(time), the game counts as given up.")
        case (true, true): L("The others are waiting. If you do not go on within \(time), you are out.")
        case (false, false): L("\(pause.name) has paused the game. If the game does not go on within \(time), you win.")
        case (false, true): L("\(pause.name) has paused the game. If the game does not go on within \(time), \(pause.name) is out.")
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
            if !rematch.possible {
                Text(L("The others have left.")).font(Theme.mono(12)).foregroundStyle(.gray)
            } else if mine {
                Text(L("Waiting for the others …")).font(Theme.mono(12)).foregroundStyle(Theme.text)
            } else if let other = rematch.votes.sorted().first {
                Text(L("\(controller.displayName(other)) wants a rematch")).font(Theme.mono(12)).foregroundStyle(Theme.green)
            }
        }
    }

    /// While watching: a small bar at the bottom – back to the result, and the rematch.
    private var spectatorBar: some View {
        let rematch = controller.rematch
        let mine = rematch.votes.contains(controller.me)
        return HStack(spacing: Theme.s(14)) {
            Label(L("You are watching"), systemImage: "eye").foregroundStyle(Theme.text)
            Button(L("Result")) { controller.spectating = false }
                .foregroundStyle(Theme.green)
            if controller.isOnline && rematch.possible {
                Button(mine ? L("Waiting for the others …") : L("Rematch")) { controller.requestRematch() }
                    .foregroundStyle(mine ? Theme.text : Theme.gold)
                    .disabled(mine)
            }
        }
        .font(Theme.mono(14, .semibold))
        .buttonStyle(.plain)
        .padding(.horizontal, Theme.s(16)).padding(.vertical, Theme.s(8))
        .background(Capsule().fill(Color.black.opacity(0.85)))
        .overlay(Capsule().stroke(Theme.dimGreen, lineWidth: Theme.s(1)))
        .padding(.bottom, Theme.s(8))
    }

    /// Final result as a panel over the frozen game – both boards remain visible behind it.
    private func finishedOverlay(rank: Int?) -> some View {
        let won = rank == 1
        let title = won ? L("You won!") : (controller.game.isFinished && controller.game.winner == nil ? L("Draw") : "Game Over")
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
                    if controller.isGroup, let rank {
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
                                Text(i == controller.me ? L("You") : controller.displayName(i))
                                    .foregroundStyle(i == controller.me ? Theme.green : Theme.dimGreen)
                                    .lineLimit(1)
                            }
                        }
                        GridRow {
                            Text(L("Lives"))
                            ForEach(boards, id: \.index) { Text("\(max(0, $0.lives))") }
                        }
                        GridRow {
                            Text(L("Income"))
                            ForEach(boards, id: \.index) { Text(Format.table($0.income)) }
                        }
                        GridRow {
                            Text(L("Towers"))
                            ForEach(boards, id: \.index) { Text("\($0.towers.count)") }
                        }
                        GridRow {
                            Text(L("Tower value"))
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
                    } else if controller.game.isFinished || controller.game.players[controller.me].isDead {
                        // Also when only computers play on: the rematch starts once every person is out.
                        rematchButton
                    }
                    if controller.canWatch {
                        // The others still play: close the panel and watch (it opens again at the end).
                        Button(L("Watch")) { controller.spectating = true }
                            .buttonStyle(MenuButtonStyle(color: Theme.text, fill: true))
                    }
                    if controller.summary != nil {
                        Button(L("Evaluation")) { withoutSliding { showReport = true } }
                            .buttonStyle(MenuButtonStyle(color: Theme.gold, fill: true))
                    }
                    // The overall statistics as a sheet over the result; closing it returns here.
                    Button(L("Records")) { withoutSliding { showRecords = true } }
                        .buttonStyle(MenuButtonStyle(color: Theme.gold, fill: true))
                    Button(L("Back to menu")) { exit() }.buttonStyle(MenuButtonStyle(color: Theme.text, fill: true))
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .padding(Theme.s(22))
            .background(RoundedRectangle(cornerRadius: Theme.s(12)).fill(Color.black.opacity(0.82)))
            .overlay(RoundedRectangle(cornerRadius: Theme.s(12)).stroke(won ? Theme.green : Theme.warning, lineWidth: Theme.s(1.5)))
        }
    }

    /// End of a test game from the map workshop: the map is now marked as played (won or lost).
    private func testFinishedOverlay(won: Bool) -> some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: Theme.s(14)) {
                Text(L("Test game over")).font(Theme.pixel(20)).foregroundStyle(Theme.green)
                Text(won ? L("You won. How it ends doesn't matter: the map has been played and can now be shared.")
                         : L("You lost. How it ends doesn't matter: the map has been played and can now be shared."))
                    .font(Theme.mono(14)).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: Theme.s(440))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Theme.s(14)) {
                    // "Play with friends" comes with multiplayer on own maps (a later step).
                    Button(L("Share as file")) { if let map = controller.testMap { MapSharing.share(map) } }
                        .buttonStyle(MenuButtonStyle(color: Theme.gold, minWidth: Theme.s(200), shrinks: false))
                    Button(L("Keep editing")) { exit() }
                        .buttonStyle(MenuButtonStyle(minWidth: Theme.s(200), shrinks: false))
                }
                Button(L("To the map workshop")) {
                    WorkshopRoute.shared.toListAfterTest = true
                    exit()
                }
                .buttonStyle(MenuButtonStyle(color: Theme.text, minWidth: Theme.s(200), shrinks: false))
            }
            .padding(Theme.s(24))
            .background(RoundedRectangle(cornerRadius: Theme.s(12)).fill(Color.black.opacity(0.85)))
            .overlay(RoundedRectangle(cornerRadius: Theme.s(12)).stroke(Theme.green, lineWidth: Theme.s(1.5)))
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

    /// Give up (pause menu).
    private func leave() {
        controller.quit()
        onExit()
    }

    /// Back to the menu after the end, or when the round cannot go on.
    private func exit() {
        controller.leave()
        onExit()
    }

    /// The host is gone; the devices connect to the new host (a few seconds).
    private func handoverOverlay(_ text: String) -> some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(spacing: Theme.s(14)) {
                ProgressView().tint(Theme.green)
                Text(text).font(Theme.mono(15)).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center).frame(maxWidth: Theme.s(460))
                Button(L("Back to menu")) { exit() }.buttonStyle(MenuButtonStyle(color: Theme.text))
            }
        }
    }

    private func problemOverlay(_ text: String) -> some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(spacing: Theme.s(14)) {
                Text(L("Connection problem")).font(Theme.pixel(20)).foregroundStyle(Theme.warning)
                Text(text).font(Theme.mono(14)).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center).frame(maxWidth: Theme.s(460))
                Button(L("Back to menu")) { exit() }.buttonStyle(MenuButtonStyle(color: Theme.text))
            }
        }
    }

    static func duration(ticks: Int, rules: Rules) -> String {
        let seconds = ticks * rules.tickMilliseconds / 1000
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
