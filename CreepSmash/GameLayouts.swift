import SwiftUI
import CreepSmashCore

/// What the layouts of the game screen share: sizes, the header row, the boards and the pause button.
@MainActor
protocol GameLayout: View {
    var controller: GameController { get }
}

extension GameLayout {
    var spacing: CGFloat { Theme.s(6) }

    var headerHeight: CGFloat { Theme.s(32) }

    var pauseWidth: CGFloat { Theme.s(40) }

    var smallLabelHeight: CGFloat { Theme.s(18) }

    /// Header row: the player's header, in the middle the income timer (it ticks for both players) and the
    /// pause button – centered above the gap between the boards – then the opponent's header.
    /// `chips`: with more than two players one chip per opponent instead of the opponent's header (iPhone).
    func headerRow(leftWidth: CGFloat, rightWidth: CGFloat, chips: Bool = true) -> some View {
        HStack(spacing: spacing) {
            PlayerHeader(controller: controller, isMe: true)
                .frame(width: leftWidth, height: headerHeight)
            IncomeClock(controller: controller)
                .frame(width: headerHeight, height: headerHeight)
                .zIndex(1)
            pauseButton
                .frame(width: pauseWidth, height: headerHeight)
            if controller.isGroup && chips {
                // More than two players (iPhone): one chip per opponent instead of the opponent's header.
                OpponentChips(controller: controller)
                    .frame(width: rightWidth, height: headerHeight)
            } else {
                PlayerHeader(controller: controller, isMe: false)
                    .frame(width: rightWidth, height: headerHeight)
            }
        }
    }

    var ownBoard: some View {
        BoardView(controller: controller, player: controller.me)
            .overlay { BoardMessages(controller: controller) }
            .overlay(alignment: detailAlignment) { SelectedTowerDetail(controller: controller) }
    }

    @ViewBuilder var opponentBoard: some View {
        if let opponent = controller.hud.shownOpponent {
            BoardView(controller: controller, player: opponent, interactive: false)
                .overlay {
                    // More than two players: the board that receives the own creeps is framed in gold.
                    if controller.isGroup, controller.hud.opponents.first(where: { $0.id == opponent })?.isTarget == true {
                        Rectangle().stroke(Theme.gold, lineWidth: Theme.s(2)).allowsHitTesting(false)
                    }
                }
        } else {
            Color.clear
        }
    }


    var pauseButton: some View {
        Button {
            controller.setPaused(true)
        } label: {
            Image(systemName: "pause.fill")
                .font(.system(size: Theme.s(14), weight: .bold))
                .foregroundStyle(Theme.green)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: Theme.s(6)).fill(Color.black))
                .overlay(RoundedRectangle(cornerRadius: Theme.s(6)).stroke(Theme.dimGreen, lineWidth: Theme.s(1)))
        }
        .accessibilityLabel(L("Pause"))
    }

    /// Where the panel of the selected tower goes: to the bottom if the tower is in the upper half, otherwise to
    /// the top.
    var detailAlignment: Alignment {
        guard let tower = controller.selectedTower else { return .bottom }
        return tower.cell.y < Board.cells / 2 ? .bottom : .top
    }
}

/// The income timer of the running game. A view of its own: its ring moves with every tick, and only it is
/// evaluated for that.
private struct IncomeClock: View {
    let controller: GameController

    var body: some View {
        IncomeTimer(seconds: controller.hud.secondsToIncome, fraction: controller.hud.incomeFraction,
                    running: !isFinished && !controller.isPaused)
    }

    private var isFinished: Bool {
        if case .finished = controller.hud.phase { return true }
        return false
    }
}

/// Detail panel of the selected tower, if there is one.
private struct SelectedTowerDetail: View {
    let controller: GameController

    var body: some View {
        if controller.selection != .none {
            // The tower comes from the game state, which is not observed: look at it again with every tick.
            let _ = controller.hud.tick
            if let tower = controller.selectedTower {
                TowerDetail(controller: controller, tower: tower)
            }
        }
    }
}

// MARK: - Two players

/// iPhone: towers on the left, then the own board, the opponent's board, creeps on the right. The
/// player's header spans the tower column and the own board, the opponent's header the opponent's
/// board and the creep column.
struct WideLayout: GameLayout {
    let controller: GameController
    let size: CGSize

    var body: some View {
        #if ENERGY
        let _ = EnergyCounters.count(.layout)
        #endif
        let centerWidth = headerHeight + spacing + pauseWidth
        let towerWidth = max(50, size.width * 0.065)
        let creepWidth = max(86, size.width * 0.11)
        let side = min(size.height - headerHeight - spacing,
                       (size.width - towerWidth - creepWidth - 3 * spacing) / 2)
        return VStack(spacing: spacing) {
            Spacer(minLength: 0)
            headerRow(leftWidth: towerWidth + side + spacing / 2 - centerWidth / 2,
                      rightWidth: side + creepWidth + spacing / 2 - centerWidth / 2)
                .zIndex(1)
            HStack(alignment: .top, spacing: spacing) {
                TowerColumn(controller: controller, height: side)
                    .frame(width: towerWidth, height: side)
                ownBoard
                    .frame(width: side, height: side)
                opponentBoard
                    .frame(width: side, height: side)
                if controller.isGroup {
                    VStack(spacing: spacing) {
                        SendModePicker(controller: controller, compact: true)
                            .frame(height: headerHeight)
                        CreepColumn(controller: controller, height: side - headerHeight - spacing)
                    }
                    .frame(width: creepWidth, height: side)
                } else {
                    CreepColumn(controller: controller, height: side)
                        .frame(width: creepWidth, height: side)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(width: size.width, height: size.height)
    }
}

/// iPad: both boards as large as the width allows, below the own board the six towers in a row,
/// below the opponent's board the creeps in two rows – they are sent there.
struct TallLayout: GameLayout {
    let controller: GameController
    let size: CGSize

    var body: some View {
        #if ENERGY
        let _ = EnergyCounters.count(.layout)
        #endif
        let controlsShare: CGFloat = 0.2
        let side = min((size.width - spacing) / 2,
                       (size.height - headerHeight - 2 * spacing) / (1 + controlsShare))
        let controlsHeight = side * controlsShare
        let headerWidth = side - (headerHeight + pauseWidth) / 2 - spacing
        return VStack(spacing: spacing) {
            Spacer(minLength: 0)
            headerRow(leftWidth: headerWidth, rightWidth: headerWidth)
                .zIndex(1)
            HStack(alignment: .top, spacing: spacing) {
                ownBoard
                    .frame(width: side, height: side)
                opponentBoard
                    .frame(width: side, height: side)
            }
            HStack(alignment: .top, spacing: spacing) {
                TowerColumn(controller: controller, height: controlsHeight, horizontal: true)
                    .frame(width: side, height: controlsHeight)
                CreepColumn(controller: controller, height: controlsHeight, horizontal: true)
                    .frame(width: side, height: controlsHeight)
            }
            Spacer(minLength: 0)
        }
        .frame(width: size.width, height: size.height)
    }
}

/// Portrait: the opponent's board on top with the creeps next to it (that is where they are sent),
/// below it the player's own board with the towers next to it – closest to the player's hands.
struct StackedLayout: GameLayout {
    let controller: GameController
    let size: CGSize

    var body: some View {
        #if ENERGY
        let _ = EnergyCounters.count(.layout)
        #endif
        let minColumn = max(86, size.width * 0.11)
        let side = min(size.width - minColumn - spacing,
                       (size.height - 2 * headerHeight - 3 * spacing) / 2)
        // Space left over at the side goes to the controls, so towers and creeps get bigger buttons.
        let columnWidth = max(minColumn, min(size.width - side - spacing, side * 0.45))
        let rowWidth = side + spacing + columnWidth
        return VStack(spacing: spacing) {
            Spacer(minLength: 0)
            HStack(spacing: spacing) {
                PlayerHeader(controller: controller, isMe: false)
                    .frame(width: rowWidth - headerHeight - pauseWidth - 2 * spacing, height: headerHeight)
                IncomeClock(controller: controller)
                    .frame(width: headerHeight, height: headerHeight)
                pauseButton
                    .frame(width: pauseWidth, height: headerHeight)
            }
            HStack(alignment: .top, spacing: spacing) {
                opponentBoard
                    .frame(width: side, height: side)
                CreepColumn(controller: controller, height: side)
                    .frame(width: columnWidth, height: side)
            }
            PlayerHeader(controller: controller, isMe: true)
                .frame(width: rowWidth, height: headerHeight)
            HStack(alignment: .top, spacing: spacing) {
                ownBoard
                    .frame(width: side, height: side)
                TowerColumn(controller: controller, height: side)
                    .frame(width: columnWidth, height: side)
            }
            Spacer(minLength: 0)
        }
        .frame(width: size.width, height: size.height)
    }
}

// MARK: - More than two players

/// iPad landscape, more than two players: the own board and the shown opponent's board (at first the
/// next one in the ring) side by side and the same size, as with two players. Below the own board the
/// towers; below the opponent's board the other opponents small (a tap shows that board large) and
/// the send mode. The creeps in one narrow row of fixed height across the whole width at the bottom –
/// they do not grow with the screen, the room goes to the boards.
struct GroupTallLayout: GameLayout {
    let controller: GameController
    let size: CGSize

    var body: some View {
        #if ENERGY
        let _ = EnergyCounters.count(.layout)
        #endif
        let creepsHeight = Theme.s(40)
        let smallShare: CGFloat = 0.28
        let side = min((size.width - spacing) / 2,
                       (size.height - headerHeight - smallLabelHeight - creepsHeight - 4 * spacing) / (1 + smallShare))
        let small = side * smallShare
        let lowerHeight = smallLabelHeight + small
        let headerWidth = side - (headerHeight + pauseWidth) / 2 - spacing
        let others = controller.hud.opponents.filter { $0.id != controller.hud.shownOpponent }
        return VStack(spacing: spacing) {
            Spacer(minLength: 0)
            headerRow(leftWidth: headerWidth, rightWidth: headerWidth, chips: false)
                .zIndex(1)
            HStack(alignment: .top, spacing: spacing) {
                ownBoard
                    .frame(width: side, height: side)
                opponentBoard
                    .frame(width: side, height: side)
            }
            HStack(alignment: .top, spacing: spacing) {
                TowerColumn(controller: controller, height: min(lowerHeight, Theme.s(70)), horizontal: true)
                    .frame(width: side, height: lowerHeight, alignment: .top)
                HStack(alignment: .top, spacing: spacing) {
                    ForEach(others) { info in
                        Button { controller.view(opponent: info.id) } label: {
                            SmallBoard(controller: controller, info: info, side: small, labelHeight: smallLabelHeight)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(L("Shows this board large"))
                    }
                    SendModePicker(controller: controller, compact: false, vertical: true)
                        .frame(maxWidth: Theme.s(110))
                        .padding(.top, smallLabelHeight)
                    Spacer(minLength: 0)
                }
                .frame(width: side, height: lowerHeight, alignment: .top)
            }
            CreepGrid(controller: controller, columns: CreepType.allCases.count)
                .frame(width: 2 * side + spacing, height: creepsHeight)
            Spacer(minLength: 0)
        }
        .frame(width: size.width, height: size.height)
    }
}

/// iPad portrait, more than two players: the opponents small in a row at the top, below them the
/// creeps, then the own board large with the towers next to it – closest to the player's hands.
struct GroupStackedLayout: GameLayout {
    let controller: GameController
    let size: CGSize

    var body: some View {
        #if ENERGY
        let _ = EnergyCounters.count(.layout)
        #endif
        let count = CGFloat(max(1, controller.hud.opponents.count))
        let small = min((size.width - (count - 1) * spacing) / count, size.height * 0.22)
        let creepsHeight = min(size.width / 8 * 1.1, size.height * 0.13)
        let fixed = smallLabelHeight + small + headerHeight + creepsHeight + headerHeight + 5 * spacing
        let towerWidth = max(Theme.s(70), size.width * 0.13)
        let side = min(size.width - towerWidth - spacing, size.height - fixed)
        let rowWidth = side + spacing + towerWidth
        return VStack(spacing: spacing) {
            Spacer(minLength: 0)
            HStack(alignment: .top, spacing: spacing) {
                ForEach(controller.hud.opponents) { info in
                    SmallBoard(controller: controller, info: info, side: small, labelHeight: smallLabelHeight)
                }
            }
            SendModePicker(controller: controller, compact: false)
                .frame(height: headerHeight)
            CreepGrid(controller: controller, columns: 8)
                .frame(height: creepsHeight)
            HStack(spacing: spacing) {
                PlayerHeader(controller: controller, isMe: true)
                IncomeClock(controller: controller)
                    .frame(width: headerHeight, height: headerHeight)
                    .zIndex(1)
                pauseButton
                    .frame(width: pauseWidth, height: headerHeight)
            }
            .frame(width: rowWidth, height: headerHeight)
            // The clock is drawn a little larger than its row; keep it above the board below.
            .zIndex(1)
            HStack(alignment: .top, spacing: spacing) {
                ownBoard
                    .frame(width: side, height: side)
                TowerColumn(controller: controller, height: side)
                    .frame(width: towerWidth, height: side)
            }
            Spacer(minLength: 0)
        }
        .frame(width: size.width, height: size.height)
    }
}
