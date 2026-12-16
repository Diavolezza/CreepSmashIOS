import SwiftUI
import CreepSmashCore

/// The three ways to play online through Game Center: invite friends (the inviter chooses the map and, in the
/// lobby before the start, computers for free seats), random opponents (Game Center looks for up to three for 30 s), share a code (party
/// code, iOS 26 and later). Shown on the multiplayer page under "Online".
struct OnlinePanels: View {
    @Environment(GameCenter.self) private var gameCenter
    let matchmaker: Matchmaker
    @Binding var mapID: String
    let name: String
    /// Opens the code entry of the page (above the keyboard).
    let enterCode: () -> Void
    /// The code typed so far (shared with the code entry of the page).
    let code: String

    private var partyCodes: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    var body: some View {
        GeometryReader { geo in
            if geo.size.height > geo.size.width {
                VStack(spacing: Theme.s(12)) {
                    HStack(alignment: .top, spacing: Theme.s(12)) {
                        randomPanel
                        codePanel
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    invitePanel(mapSize: MultiplayerView.mapSize(for: geo.size))
                }
            } else {
                HStack(alignment: .top, spacing: Theme.s(12)) {
                    invitePanel(mapSize: MultiplayerView.mapSize(for: geo.size))
                    randomPanel
                    codePanel
                }
            }
        }
    }

    // MARK: The three ways

    private func invitePanel(mapSize: CGFloat) -> some View {
        MultiplayerPanel(L("Invite friends"),
                         L("You choose the map; before the start you can give free seats to computers.")) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.s(8)) {
                    ForEach(CustomMapLibrary.roundMaps, id: \.id) { map in
                        MapCard(map: map, selected: map.id == mapID, size: mapSize)
                            .onTapGesture { mapID = map.id }
                    }
                }
            }
            Spacer(minLength: 0)
            Button(L("Invite")) { gameCenter.inviteFriends(mapID: mapID) }
                .buttonStyle(MenuButtonStyle(minWidth: 0, fill: true, shrinks: false))
                .layoutPriority(1)
        }
    }

    private var randomPanel: some View {
        MultiplayerPanel(L("Random opponents"),
                         L("Game Center looks for up to three players for 30 seconds; computers take the free seats.")) {
            Spacer(minLength: 0)
            // Small screens (iPhone SE): the line only where it fits above the button.
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: Theme.s(10)) {
                    SearchActivityLine()
                    findButton
                }
                findButton
            }
            .layoutPriority(1)
        }
    }

    private var findButton: some View {
        Button(L("Find opponents")) { gameCenter.findRandomOpponents() }
            .buttonStyle(MenuButtonStyle(minWidth: 0, fill: true, shrinks: false))
    }

    private var codePanel: some View {
        MultiplayerPanel(L("Share a code"),
                         partyCodes ? L("Create a code and send it to the others, or enter the code someone sent you.")
                                    : L("Codes for online rounds need iOS 26 or later on every device.")) {
            Spacer(minLength: 0)
            // Two buttons of the same kind: the entry opens above the keyboard.
            Button(L("Enter code"), action: enterCode)
                .buttonStyle(MenuButtonStyle(minWidth: 0, fill: true))
                .layoutPriority(1)
            Button(L("Create code")) { gameCenter.createPartyCode(mapID: mapID) }
                .buttonStyle(MenuButtonStyle(minWidth: 0, fill: true))
                .layoutPriority(1)
        }
        .disabled(!partyCodes)
        .opacity(partyCodes ? 1 : 0.5)
    }
}

/// Who else is there, above "Find opponents": how many others have the app open (`OnlinePresence`, CloudKit)
/// and how many are looking for random opponents (the Game Center match requests of about the last minute with
/// the same protocol version, without this device's own requests). Asked when shown and every 30 s while visible.
/// A part whose service does not answer is left out; if neither answers, the line stays empty.
struct SearchActivityLine: View {
    @Environment(GameCenter.self) private var gameCenter
    @State private var online: (count: Int, capped: Bool)?
    @State private var searching: Int?
    @State private var loaded = false

    static let interval: Duration = .seconds(30)

    private var someone: Bool { (online?.count ?? 0) > 0 || (searching ?? 0) > 0 }

    var body: some View {
        HStack(spacing: Theme.s(8)) {
            Circle()
                .fill(loaded ? (someone ? Theme.green : Color.gray.opacity(0.7)) : .clear)
                .stroke(loaded ? .clear : Color.gray.opacity(0.7), lineWidth: Theme.s(1))
                .frame(width: Theme.s(8), height: Theme.s(8))
                .shadow(color: someone ? Theme.green : .clear, radius: Theme.s(3))
            Text(text)
                .foregroundStyle(someone ? Theme.green : .gray)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(Theme.mono(14))
        .opacity(loaded && online == nil && searching == nil ? 0 : 1)
        .accessibilityElement(children: .combine)
        .task {
            while !Task.isCancelled {
                async let others = OnlinePresence.shared.othersOnline()
                async let searches = gameCenter.recentSearches()
                let (o, s) = await (others, searches)
                // A part that did not answer keeps its last value.
                if let o { online = o }
                if let s { searching = s }
                loaded = true
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    private var text: String {
        guard loaded else { return "…" }
        let searchPart: String? = searching.map { count in
            switch count {
            case 0: return online == nil ? L("Nobody is searching right now") : L("nobody is searching")
            case 1: return online == nil ? L("1 player is searching right now") : L("1 is searching")
            default: return online == nil ? L("\(count) players are searching right now") : L("\(count) are searching")
            }
        }
        guard let online else { return searchPart ?? "" }
        let onlinePart: String = switch online.count {
        case 0: L("Nobody else is online")
        case 1: L("1 other player online")
        default: online.capped ? L("\(online.count)+ others online") : L("\(online.count) others online")
        }
        guard let searchPart else { return onlinePart }
        return onlinePart + ", " + searchPart
    }
}

/// Shown under "Online" while the player is not signed in to Game Center.
struct OnlineSignInHint: View {
    var body: some View {
        MultiplayerPanel(L("Game Center"),
                         L("Online rounds run through Game Center. Sign in to Game Center in the Settings app; then the three ways to play online appear here.")) {
            EmptyView()
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: Theme.s(520))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// A tile of the multiplayer page: title, explanation, then its controls.
struct MultiplayerPanel<Content: View>: View {
    let title: String
    let text: String
    let content: Content

    init(_ title: String, _ text: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.text = text
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.s(10)) {
            Text(title).font(Theme.pixel(12)).foregroundStyle(Theme.green)
            Text(text).font(Theme.mono(14)).foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            content
        }
        .padding(Theme.s(14))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Theme.s(10)).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: Theme.s(10)).stroke(Theme.dimGreen.opacity(0.6), lineWidth: Theme.s(1)))
    }
}
