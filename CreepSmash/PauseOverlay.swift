import SwiftUI
import CreepSmashCore

/// Pause: the panel with resume, options, continue later and give up; online the countdown before
/// the game goes on.
struct PauseOverlay: View {
    let controller: GameController
    let onOptions: () -> Void
    let onExit: () -> Void

    var body: some View {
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
                    Button(L("Options")) { onOptions() }
                        .buttonStyle(MenuButtonStyle(color: Theme.text, fill: true))
                    if controller.canSave {
                        // The game is kept and can be continued from the menu, even after closing the app.
                        Button(L("Continue later")) { controller.leaveForLater(); onExit() }
                            .buttonStyle(MenuButtonStyle(color: Theme.gold, fill: true))
                    }
                    Button(L("Give up")) { controller.quit(); onExit() }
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
}
