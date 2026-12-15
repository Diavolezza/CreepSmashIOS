import SwiftUI

/// Messages on the own board: the countdown before the start, a slow connection, waiting for other
/// players and the short notes (toasts).
struct BoardMessages: View {
    let controller: GameController

    var body: some View {
        ZStack {
            if case let .countdown(seconds) = controller.hud.phase {
                VStack(spacing: Theme.s(8)) {
                    Text(L("Game starts in")).font(Theme.pixel(14))
                    Text("\(seconds)").font(Theme.pixel(72))
                }
                .foregroundStyle(Theme.warning)
                .shadow(color: .black, radius: 4)
                .allowsHitTesting(false)
            }
            if controller.weakConnection, !controller.isWaitingForOpponent, controller.connectionProblem == nil,
               !controller.game.isFinished {
                VStack {
                    Label(L("Slow connection – the game may stall now and then"), systemImage: "wifi.exclamationmark")
                        .font(Theme.mono(13, .semibold))
                        .foregroundStyle(Theme.gold)
                        .padding(.horizontal, Theme.s(12)).padding(.vertical, Theme.s(6))
                        .background(Capsule().fill(Color.black.opacity(0.8)))
                        .padding(.top, Theme.s(10))
                    Spacer()
                }
                .allowsHitTesting(false)
            }
            if controller.isWaitingForOpponent, controller.connectionProblem == nil {
                VStack {
                    Text(L("Waiting for \(controller.waitingNames) …"))
                        .font(Theme.mono(13, .semibold))
                        .foregroundStyle(Theme.warning)
                        .padding(.horizontal, Theme.s(12)).padding(.vertical, Theme.s(6))
                        .background(Capsule().fill(Color.black.opacity(0.8)))
                        .padding(.top, Theme.s(10))
                    Spacer()
                }
                .allowsHitTesting(false)
            }
            if let toast = controller.toast {
                VStack {
                    Spacer()
                    Text(toast.text)
                        .font(Theme.mono(13, .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, Theme.s(12)).padding(.vertical, Theme.s(6))
                        .background(Capsule().fill(Color.black.opacity(0.8)))
                        .overlay(Capsule().stroke(Theme.warning, lineWidth: Theme.s(1)))
                        .padding(.bottom, Theme.s(10))
                }
                .transition(.opacity)
                .allowsHitTesting(false)
                .id(toast.id)
            }
        }
        .animation(.easeOut(duration: 0.2), value: controller.toast)
    }
}
