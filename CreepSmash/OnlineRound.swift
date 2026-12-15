import Foundation
import CreepSmashCore

/// The online side of a game screen: status and events of the network game, the shared pause, the
/// handover to a new host, the rematch, and what went wrong with the connection, with the texts the
/// player sees for all of it.
@MainActor
@Observable
final class OnlineRound {
    /// Pause as shown: who paused, seconds left until the limit, countdown before going on.
    struct Pause: Equatable {
        var byMe: Bool
        /// Name of the player who paused.
        var name: String
        var secondsLeft: Int
        var countdown: Int?
    }

    /// After the end: whether a rematch is possible and who wants one.
    struct Rematch: Equatable {
        var possible = false
        var votes: Set<Int> = []
        /// People who left the round: the rematch is without them.
        var without: [String] = []
        /// This device still belongs to the round. False after its own pause ran out or its own connection
        /// was dropped: the others may still play, but this device can neither watch nor ask for a rematch.
        var connected = true

        /// Why no rematch can be asked for (nil: it can).
        var unavailableNote: String? {
            if possible { return nil }
            return connected ? L("The others have left.") : L("You are no longer connected.")
        }
    }

    let network: NetworkMatch
    /// Waiting for others, slow connection.
    let monitor: ConnectionMonitor
    private(set) var pause: Pause?
    /// Why the game ended early (shown with the result).
    private(set) var endNote: String?
    /// The host is gone and another device takes over (more than two players).
    private(set) var handoverNote: String?
    /// The game cannot go on (the devices compute different results, or the host is gone).
    private(set) var connectionProblem: String?
    private(set) var rematch = Rematch()

    /// Game Center round: the session carries the connections; a handover runs over it instead of nearby.
    @ObservationIgnored var gameCenter: GameCenterSession? {
        didSet {
            guard let link = gameCenter?.link else { meshHandover = nil; return }
            meshHandover = MeshHandover(link: link, match: network)
            if connectionCheck == nil { connectionCheck = ConnectionCheck() }
        }
    }
    /// The rematch starts: the new game and the Game Center session that carries it.
    @ObservationIgnored var onRematch: ((NetworkMatch, GameCenterSession?) -> Void)?

    /// What the game screen does about it: show a short text, take over the pause state, and look at the
    /// game again after it ended for this player.
    @ObservationIgnored var show: (String) -> Void = { _ in }
    @ObservationIgnored var pauseChanged: (Bool) -> Void = { _ in }
    @ObservationIgnored var ended: () -> Void = {}

    @ObservationIgnored private var handoverFinder: NearbyFinder?
    @ObservationIgnored private var meshHandover: MeshHandover?
    /// Game Center round: decides after a lost connection whether this device goes on (see `ConnectionCheck`).
    @ObservationIgnored private var connectionCheck: ConnectionCheck?
    /// The opponents are out because they lost the connection (texts of the events).
    @ObservationIgnored private var opponentsLostConnection = false
    /// Who pauses the game, as last written to the network log.
    @ObservationIgnored private var loggedPauseBy: Int?

    private var game: Game { network.game }
    private var me: Int { network.localPlayer }
    private var isGroup: Bool { game.players.count > 2 }
    /// The pause came from the opponent.
    var pausedByOpponent: Bool { pause.map { !$0.byMe } ?? false }

    /// Game Center, told when an online round ends.
    @ObservationIgnored private let gameCenterRounds: any GameCenterRounds

    init(network: NetworkMatch, gameCenter: any GameCenterRounds) {
        gameCenterRounds = gameCenter
        self.network = network
        monitor = ConnectionMonitor(network: network)
        network.onStatusChange = { [weak self] status in
            MainActor.assumeIsolated { self?.statusChanged(status) }
        }
        network.onEvent = { [weak self] event in
            MainActor.assumeIsolated { self?.event(event) }
        }
        network.onHandover = { [weak self] role in
            MainActor.assumeIsolated { self?.handoverChanged(role) }
        }
        network.onLog = { text in NetLog.log(text) }
        network.onRematchVotes = { [weak self] in
            MainActor.assumeIsolated { self?.refreshRematch() }
        }
        network.onRematch = { [weak self] next in
            MainActor.assumeIsolated { self?.rematchStarts(next) }
        }
        NetLog.log("game start: me \(network.localPlayer), host \(network.hostPlayer), \(game.players.count) players, map \(game.map.id)")
    }

    private func name(_ player: Int) -> String { game.displayName(player, me: me) }

    // MARK: Pause

    /// Pause on/off: it applies to everybody, only the one who paused can continue, and the game goes on
    /// after a countdown on all devices.
    func setPaused(_ paused: Bool) {
        NetLog.log("pause \(paused ? "on" : "off") at tick \(game.tick)")
        if paused { network.pauseGame() } else { network.resumeGame() }
        syncPause()
    }

    /// Takes over the pause of the game (every frame): countdown, time limit, display values.
    func syncPause() {
        network.updatePause()
        let now = Date()
        let value = network.pause.map { pause in
            Pause(byMe: pause.player == me, name: name(pause.player),
                  secondsLeft: max(0, Int((NetworkMatch.pauseLimit - now.timeIntervalSince(pause.since)).rounded(.up))),
                  countdown: pause.resumesAt.map { max(1, Int($0.timeIntervalSince(now).rounded(.up))) })
        }
        if value != pause { pause = value }
        pauseChanged(value != nil)
        let pausedBy = network.pause?.player
        if pausedBy != loggedPauseBy {
            NetLog.log(pausedBy.map { "paused by p\($0) at tick \(game.tick)" } ?? "pause over at tick \(game.tick)")
            loggedPauseBy = pausedBy
        }
    }

    // MARK: Leaving

    /// Leave the round. The others go on (if the host leaves, another device takes over).
    func leave() {
        handoverFinder?.stop()
        handoverFinder = nil
        network.leave()
        // The goodbye (surrender, leave) must still go out: Game Center drops unsent data on disconnect.
        if let session = gameCenter {
            gameCenter = nil
            gameCenterRounds.endOnlineRound()
            Task {
                try? await Task.sleep(for: .seconds(2))
                session.disconnect()
            }
        }
    }

    // MARK: Status and events

    private func statusChanged(_ status: NetworkMatch.Status) {
        NetLog.log("status \(status) at tick \(game.tick)")
        defer { refreshRematch() }
        switch status {
        case .running, .left:
            break
        case .pauseExpired:
            pauseChanged(false)
            pause = nil
            monitor.stopWaiting()
            endNote = isGroup ? L("Your pause lasted longer than 2 minutes – you are out.")
                              : L("Your pause lasted longer than 2 minutes – the game counts as given up.")
            show(endNote ?? "")
            ended()
        case .hostGone:
            pauseChanged(false)
            pause = nil
            monitor.stopWaiting()
            handoverNote = nil
            connectionProblem = L("The connection to the other players is lost. The round is over.")
        case .connectionLost:
            pauseChanged(false)
            pause = nil
            monitor.stopWaiting()
            handoverNote = nil
            guard let check = connectionCheck else {
                connectionProblem = L("The connection to your opponent is lost. Nobody wins, the round does not count.")
                return
            }
            handoverNote = L("The connection to your opponent is lost. Checking whether your device is online …")
            Task { [weak self] in
                let online = await check.isOnline()
                guard let self, self.network.status == .connectionLost else { return }
                NetLog.log("connection check: \(online ? "online – the opponents are out" : "offline – no result")")
                self.handoverNote = nil
                if online {
                    self.opponentsLostConnection = true
                    self.network.opponentsGone()
                    self.opponentsLostConnection = false
                } else {
                    self.connectionProblem = L("The connection to your opponent is lost and your device was offline. Nobody wins, the round does not count.")
                }
            }
        case let .desynced(tick):
            connectionProblem = L("The devices compute differently (tick \(tick)). The game cannot continue.")
        }
    }

    private func event(_ event: NetworkMatch.Event) {
        NetLog.log("event \(event) at tick \(game.tick)")
        defer { refreshRematch() }
        switch event {
        case let .playerLeft(player):
            let text = opponentsLostConnection
                ? (isGroup ? L("\(name(player)) has lost the connection") : L("Your opponent has lost the connection – you win"))
                : (isGroup ? L("\(name(player)) has left the game") : L("Your opponent has left the game"))
            show(text)
            if !isGroup || alivePeople(besides: player) == 0 { endNote = text }
        case let .newHost(player):
            show(player == me ? L("Your device now connects the players") : L("\(name(player)) now connects the players"))
        case let .pauseExpired(player):
            if player == me {
                endNote = isGroup ? L("Your pause lasted longer than 2 minutes – you are out.")
                                  : L("Your pause lasted longer than 2 minutes – the game counts as given up.")
                show(endNote ?? "")
            } else if isGroup {
                show(L("\(name(player)) did not continue within 2 minutes and is out."))
            } else {
                endNote = L("\(name(player)) did not continue within 2 minutes – you win.")
                show(endNote ?? "")
            }
        }
    }

    /// Other people still playing.
    private func alivePeople(besides player: Int) -> Int {
        network.setup.humans.filter { $0 != me && $0 != player && !game.players[$0].isDead }.count
    }

    // MARK: Rematch

    /// The own wish for a rematch (after the end).
    func requestRematch() {
        network.requestRematch()
        refreshRematch()
    }

    func refreshRematch() {
        let now = Rematch(possible: network.canRematch, votes: network.rematchVotes,
                          without: network.absentHumans.map(name), connected: network.status == .running)
        if now != rematch { rematch = now }
    }

    /// Everybody wanted the rematch: the connections (and the Game Center session) go on in the new game.
    private func rematchStarts(_ next: NetworkMatch) {
        NetLog.log("rematch: \(next.setup.names.count) players, me \(next.localPlayer)")
        let session = gameCenter
        gameCenter = nil
        onRematch?(next, session)
    }

    // MARK: Handover

    /// The app makes the device reachable (new host) or connects it to the new host.
    private func handoverChanged(_ role: NetworkMatch.Handover?) {
        handoverFinder?.stop()
        handoverFinder = nil
        meshHandover?.update(role)
        guard let role else { handoverNote = nil; return }
        handoverNote = L("\(name(network.hostPlayer)) is gone – the connection is being rebuilt …")
        if meshHandover != nil { return }
        let finder = NearbyFinder()
        let code = network.setup.code
        switch role {
        case .host:
            finder.onConnected = { [weak network] transport, _ in
                MainActor.assumeIsolated { network?.handoverGuest(transport) }
            }
            finder.serve(name: NearbyFinder.handoverName(code: code, player: me))
        case let .guest(host):
            finder.onConnected = { [weak network] transport, _ in
                MainActor.assumeIsolated { network?.handoverConnected(transport) }
            }
            finder.connect(to: NearbyFinder.handoverName(code: code, player: host))
        }
        // The time limits of the handover decide when to give up.
        finder.onError = { _ in }
        handoverFinder = finder
    }
}
