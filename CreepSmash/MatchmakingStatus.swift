import SwiftUI
import CreepSmashCore

/// Over the multiplayer page while something happens: the search, the connection, the lobby of a
/// round (seats, map, code) or what went wrong – with the buttons that fit.
struct MatchmakingStatus: View {
    @Environment(GameCenter.self) private var gameCenter
    let matchmaker: Matchmaker
    /// Width of the page, so the lobby also fits an iPhone SE in landscape.
    @State private var pageWidth: CGFloat = 0

    var body: some View {
        // The reader fixes the size to the page, so a wide lobby cannot widen it (iPhone SE).
        GeometryReader { geo in
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            ScrollView {
                VStack(spacing: Theme.s(14)) {
                    switch matchmaker.state {
                    case .idle:
                        EmptyView()
                    case .searchingQuick:
                        ProgressView().tint(Theme.green)
                        Text(L("Looking for an opponent …")).font(Theme.pixel(15)).foregroundStyle(Theme.green)
                    case let .joining(code):
                        ProgressView().tint(Theme.green)
                        Text(L("Looking for game \(code) …")).font(Theme.pixel(15)).foregroundStyle(Theme.green)
                    case let .searchingOnline(kind):
                        onlineSearch(kind)
                    case .nobodyFound:
                        Text(L("Nobody found")).font(Theme.pixel(15)).foregroundStyle(Theme.warning)
                    case .connecting:
                        ProgressView().tint(Theme.green)
                        Text(L("Connecting …")).font(Theme.pixel(15)).foregroundStyle(Theme.green)
                    case .lobby:
                        if let lobby = matchmaker.lobby { lobbyView(lobby) }
                    case let .failed(message):
                        Text(L("That didn't work")).font(Theme.pixel(15)).foregroundStyle(Theme.warning)
                        Text(message).font(Theme.mono(14)).foregroundStyle(Theme.text)
                            .multilineTextAlignment(.center).frame(maxWidth: Theme.s(440))
                    }
                    if let notice = matchmaker.versionNotice, !isFailed {
                        Text(notice).font(Theme.mono(14)).foregroundStyle(Theme.warning)
                            .multilineTextAlignment(.center).frame(maxWidth: Theme.s(440))
                    }
                    if !matchmaker.detail.isEmpty, matchmaker.state != .lobby {
                        Text(matchmaker.detail).font(Theme.mono(11)).foregroundStyle(.gray)
                            .multilineTextAlignment(.center).frame(maxWidth: Theme.s(440))
                    }
                    buttons
                        .padding(.top, Theme.s(6))
                }
                .padding(Theme.s(28))
                .background(RoundedRectangle(cornerRadius: Theme.s(12)).fill(Color.black.opacity(0.9)))
                .overlay(RoundedRectangle(cornerRadius: Theme.s(12)).stroke(Theme.dimGreen, lineWidth: Theme.s(1)))
                .padding(Theme.s(12))
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center)
        }
        .frame(width: geo.size.width, height: geo.size.height)
        .onAppear { pageWidth = geo.size.width }
        .onChange(of: geo.size.width) { _, width in pageWidth = width }
        }
    }

    /// Widths of the two lobby columns: 220 and 480 (scaled) where there is room, less on a narrow page
    /// (frame, padding and the space between the columns subtracted).
    private var lobbyColumns: (left: CGFloat, seats: CGFloat) {
        let left = Theme.s(220), seats = Theme.s(480)
        guard pageWidth > 0 else { return (left, seats) }
        let room = pageWidth - 2 * Theme.s(28 + 12) - Theme.s(24)
        guard room < left + seats else { return (left, seats) }
        let narrowLeft = min(left, max(Theme.s(160), room * 0.32))
        return (narrowLeft, max(Theme.s(300), room - narrowLeft))
    }

    /// Game Center looks for players. The creator of a code sees the code to pass on.
    @ViewBuilder private func onlineSearch(_ kind: OnlineKind) -> some View {
        if let code = kind.partyCode, kind.opensRound {
            Text(L("Your code")).font(Theme.mono(14)).foregroundStyle(Theme.text)
            partyCodeText(code)
            Text(L("Send it to the others; they enter it under „Multiplayer“ › „Online“ › „Share a code“."))
                .font(Theme.mono(14)).foregroundStyle(Theme.text)
                .multilineTextAlignment(.center).frame(maxWidth: Theme.s(440))
            HStack(spacing: Theme.s(8)) {
                ProgressView().tint(Theme.green)
                Text(L("Waiting for players …")).font(Theme.mono(14)).foregroundStyle(Theme.text)
            }
        } else if let code = kind.partyCode {
            ProgressView().tint(Theme.green)
            Text(L("Looking for round \(GameCenter.displayPartyCode(code)) …")).font(Theme.pixel(15)).foregroundStyle(Theme.green)
        } else {
            ProgressView().tint(Theme.green)
            Text(L("Game Center is looking for players …")).font(Theme.pixel(15)).foregroundStyle(Theme.green)
                .multilineTextAlignment(.center)
            // The time left from the tap on. Computers only fill seats next to at least one other person.
            if let end = matchmaker.searchEndsAt {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let left = max(0, Int(end.timeIntervalSince(context.date).rounded(.up)))
                    Text(L("\(left) s left")).font(Theme.pixel(13)).foregroundStyle(Theme.text)
                }
                Text(L("Computers take the free seats once a player is here."))
                    .font(Theme.mono(14)).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func partyCodeText(_ code: String) -> some View {
        HStack(spacing: Theme.s(10)) {
            Text(verbatim: GameCenter.displayPartyCode(code)).font(Theme.pixel(28)).foregroundStyle(Theme.green)
                .kerning(3).textSelection(.enabled)
            ShareLink(item: GameCenter.displayPartyCode(code)) { Image(systemName: "square.and.arrow.up").font(Theme.mono(18)) }
                .tint(Theme.green)
                .accessibilityLabel(L("Share code"))
        }
    }

    @ViewBuilder private var buttons: some View {
        if let lobby = matchmaker.lobby, matchmaker.state == .lobby, lobby.isHost {
            HStack(spacing: Theme.s(14)) {
                Button(lobby.online == .random ? L("Start now") : L("Start")) { matchmaker.startRound() }
                    .buttonStyle(MenuButtonStyle(minWidth: 160))
                    .disabled(!lobby.canStart)
                    .opacity(lobby.canStart ? 1 : 0.4)
                Button(L("Cancel")) { matchmaker.cancel() }
                    .buttonStyle(MenuButtonStyle(color: Theme.text, minWidth: 160))
            }
        } else if matchmaker.state == .lobby {
            Button(L("Leave")) { matchmaker.cancel() }
                .buttonStyle(MenuButtonStyle(color: Theme.text, minWidth: 160))
        } else if matchmaker.state == .nobodyFound {
            // An online round needs another person: search on, or play against computers on this device.
            VStack(spacing: Theme.s(10)) {
                Button(L("Keep searching")) { gameCenter.findRandomOpponents() }
                    .buttonStyle(MenuButtonStyle(minWidth: 260))
                Button(L("Play against computers")) {
                    matchmaker.cancel()
                    gameCenter.requestedSetup = .init(level: nil, opponents: nil)
                }
                .buttonStyle(MenuButtonStyle(minWidth: 260))
                Button(L("Cancel")) { matchmaker.cancel() }
                    .buttonStyle(MenuButtonStyle(color: Theme.text, minWidth: 260))
            }
        } else {
            Button(isFailed ? "OK" : L("Cancel")) { matchmaker.cancel() }
                .buttonStyle(MenuButtonStyle(color: Theme.text, minWidth: 160))
        }
    }

    /// The round before the start: code (host) and map on the left, the four seats on the right (so it
    /// also fits an iPhone in landscape). The host gives free seats to computers.
    @ViewBuilder private func lobbyView(_ lobby: Matchmaker.Lobby) -> some View {
        HStack(alignment: .center, spacing: Theme.s(24)) {
            VStack(spacing: Theme.s(10)) {
                lobbyHeading(lobby)
                if lobby.isHost && lobby.online != .random {
                    // The host can still change the map.
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: Theme.s(6)) {
                                ForEach(CustomMapLibrary.roundMaps, id: \.id) { map in
                                    MapCard(map: map, selected: map.id == lobby.mapID, size: Theme.s(52))
                                        .id(map.id)
                                        .onTapGesture { matchmaker.setMap(map.id) }
                                }
                            }
                        }
                        .onAppear { proxy.scrollTo(lobby.mapID, anchor: .center) }
                    }
                } else if let map = CustomMapLibrary.roundMap(id: lobby.mapID, text: lobby.mapText) {
                    MapCard(map: map, selected: false, size: Theme.s(64))
                }
            }
            .frame(width: lobbyColumns.left)
            VStack(spacing: Theme.s(8)) {
                ForEach(lobby.seats.indices, id: \.self) { seat in
                    seatRow(lobby, seat: seat)
                }
                if !lobby.isHost {
                    HStack(spacing: Theme.s(8)) {
                        ProgressView().tint(Theme.green)
                        Text(L("Waiting for \(seatName(lobby.seats[0], seat: 0)) to start …"))
                            .font(Theme.mono(14)).foregroundStyle(Theme.text)
                    }
                    .padding(.top, Theme.s(4))
                }
            }
            .frame(width: lobbyColumns.seats)
        }
    }

    /// Above the map: what the others need (code) or what happens next.
    @ViewBuilder private func lobbyHeading(_ lobby: Matchmaker.Lobby) -> some View {
        if !lobby.isHost {
            Text(L("Round of \(seatName(lobby.seats[0], seat: 0))")).font(Theme.pixel(14)).foregroundStyle(Theme.green)
                .multilineTextAlignment(.center)
        } else if let online = lobby.online {
            if let code = online.partyCode {
                Text(L("Your code")).font(Theme.mono(14)).foregroundStyle(Theme.text)
                partyCodeText(code)
                Text(L("More players can still join with it."))
                    .font(Theme.mono(14)).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            } else if online == .random, let at = lobby.startsAt {
                let found = lobby.seats.indices.filter { $0 != lobby.you && Self.isPerson(lobby.seats[$0]) }.count
                Text(found == 1 ? L("1 player found") : L("\(found) players found"))
                    .font(Theme.pixel(14)).foregroundStyle(Theme.green)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let left = max(0, Int(at.timeIntervalSince(context.date).rounded(.up)))
                    Text(L("Game Center is looking for more players. The round starts in \(left) s; free seats are taken by computers."))
                        .font(Theme.mono(14)).foregroundStyle(Theme.text)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(L("Your friends are here. Give free seats to computers if you like, then start."))
                    .font(Theme.mono(14)).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text(L("Your code")).font(Theme.mono(14)).foregroundStyle(Theme.text)
            Text(lobby.code).font(Theme.pixel(32)).foregroundStyle(Theme.green).kerning(4)
                .lineLimit(1).minimumScaleFactor(0.6)
                .textSelection(.enabled)
            Text(L("The others join with this code or choose your round from the list."))
                .font(Theme.mono(14)).foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func seatRow(_ lobby: Matchmaker.Lobby, seat: Int) -> some View {
        HStack(spacing: Theme.s(10)) {
            Text(verbatim: "\(seat + 1)").foregroundStyle(.gray).frame(width: Theme.s(16))
            switch lobby.seats[seat] {
            case .human:
                Text(seatName(lobby.seats[seat], seat: seat) + (seat == lobby.you ? " (" + L("you") + ")" : ""))
                    .foregroundStyle(Theme.green)
                    .lineLimit(1)
                Spacer(minLength: Theme.s(4))
            case let .computer(level):
                if lobby.isHost {
                    Text(L("Computer")).foregroundStyle(Theme.gold)
                } else {
                    Text(L("Computer · \(level.label)")).foregroundStyle(Theme.gold)
                }
                Spacer(minLength: Theme.s(4))
            case .open:
                Text(L("free")).foregroundStyle(.gray)
                Spacer(minLength: Theme.s(4))
            }
            if lobby.isHost, seat > 0, !isHuman(lobby.seats[seat]), lobby.online != .random {
                seatChoices(lobby, seat: seat)
            }
        }
        .font(Theme.mono(14))
        .padding(.horizontal, Theme.s(10))
        .frame(minHeight: Theme.s(34))
        .background(RoundedRectangle(cornerRadius: Theme.s(6)).fill(Theme.panel))
    }

    /// Free seat or computer of a level: one tap chooses.
    private func seatChoices(_ lobby: Matchmaker.Lobby, seat: Int) -> some View {
        let current: Bot.Level? = if case let .computer(level) = lobby.seats[seat] { level } else { nil }
        let choices: [Bot.Level?] = [nil] + Bot.Level.allCases.map(Optional.some)
        return HStack(spacing: Theme.s(6)) {
            ForEach(choices.indices, id: \.self) { i in
                let level = choices[i]
                let selected = level == current
                Button { matchmaker.setComputer(seat: seat, level: level) } label: {
                    Text(level?.label ?? L("free"))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(selected ? Theme.green : Theme.text)
                        .padding(.horizontal, Theme.s(8)).padding(.vertical, Theme.s(3))
                        .background(Capsule().fill(selected ? Theme.green.opacity(0.2) : Color.clear))
                        .overlay(Capsule().stroke(selected ? Theme.green : Theme.dimGreen.opacity(0.6), lineWidth: Theme.s(1)))
                }
                .buttonStyle(ClickButtonStyle())
            }
        }
    }

    private func isHuman(_ seat: Seat) -> Bool {
        if case .human = seat { true } else { false }
    }

    /// A seat taken by a person (not free, not a computer).
    static func isPerson(_ seat: Seat) -> Bool {
        if case .human = seat { true } else { false }
    }

    private func seatName(_ seat: Seat, seat index: Int) -> String {
        guard case let .human(name) = seat else { return "" }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? L("Player \(index + 1)") : trimmed
    }

    private var isFailed: Bool {
        if case .failed = matchmaker.state { return true }
        return false
    }
}
