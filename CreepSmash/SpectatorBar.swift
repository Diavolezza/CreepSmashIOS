import SwiftUI
import CreepSmashCore

/// While watching: a small bar at the bottom – back to the result, and the rematch.
struct SpectatorBar: View {
    let controller: GameController

    var body: some View {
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
}
