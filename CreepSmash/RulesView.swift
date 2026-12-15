import SwiftUI
import CreepSmashCore

struct RulesView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showTour = false

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(L("How to play")) { dismiss() }
                .padding(.horizontal, Theme.s(20))
                .padding(.vertical, Theme.s(10))
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.s(14)) {
                    // The introduction of the first start, again – centered above the rules.
                    Button(L("Show introduction again")) { showTour = true }
                        .buttonStyle(MenuButtonStyle(minWidth: 0, shrinks: false))
                        .frame(maxWidth: .infinity)
                    section(L("Goal"), L("Each player has 20 lives. The last player with lives left wins."))
                    section(L("Money"), L("You start with 500 credits. Every 8 seconds your income is added to your credits (200 at the start)."))
                    section(L("Attack"), L("Send creeps to your opponent's board. Every creep you send raises your income for good. If a creep reaches the end of the path, your opponent loses a life – and the creep starts again from the beginning."))
                    section(L("Defend"), L("Build towers next to the path. Creeps you shoot down pay a bounty. Towers can be upgraded and sold for 75 % of their price. Building and upgrading take 2 seconds."))
                    section(L("Maps"), L("Some maps have special sections. On fast lanes (yellow arrows, one per multiple of the speed) creeps run two to four times as fast. Through portals they jump across the board. Where a path runs laps, crosses itself or turns back at a dead end, towers there get the creeps more than once."))
                    section(L("Controls"), L("Your board is on the left, your opponent's on the right. Pick a tower on the left and tap a free cell. Tap a built tower to upgrade it, sell it or change its target. Tap a creep on the right to send one; hold it to keep sending until you let go or your credits run out."))
                    Divider().overlay(Theme.dimGreen)
                    Text(L("Towers")).font(Theme.pixel(14)).foregroundStyle(Theme.green)
                    LexiconTowers()
                    Divider().overlay(Theme.dimGreen)
                    Text("Creeps").font(Theme.pixel(14)).foregroundStyle(Theme.green)
                    LexiconCreeps()
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.visible)
            .background(Theme.background)
        }
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .pageSizedSheet()
        .fullScreenCover(isPresented: $showTour) { TourView() }
    }

    private func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.s(4)) {
            Text(title).font(Theme.pixel(12)).foregroundStyle(Theme.green)
            Text(text).font(Theme.mono(15)).foregroundStyle(Theme.text)
        }
    }
}
