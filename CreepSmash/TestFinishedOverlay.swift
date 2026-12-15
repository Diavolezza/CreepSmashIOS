import SwiftUI
import CreepSmashCore

/// End of a test game from the map workshop: the map is now marked as played (won or lost).
struct TestFinishedOverlay: View {
    @Environment(WorkshopRoute.self) private var workshopRoute
    let controller: GameController
    let won: Bool
    let onExit: () -> Void

    var body: some View {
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
                    workshopRoute.toListAfterTest = true
                    exit()
                }
                .buttonStyle(MenuButtonStyle(color: Theme.text, minWidth: Theme.s(200), shrinks: false))
            }
            .padding(Theme.s(24))
            .background(RoundedRectangle(cornerRadius: Theme.s(12)).fill(Color.black.opacity(0.85)))
            .overlay(RoundedRectangle(cornerRadius: Theme.s(12)).stroke(Theme.green, lineWidth: Theme.s(1.5)))
        }
    }

    /// Back to the editor or the workshop.
    private func exit() {
        controller.leave()
        onExit()
    }
}
