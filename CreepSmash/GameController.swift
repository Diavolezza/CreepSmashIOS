import SwiftUI
import QuartzCore
import CreepSmashCore

/// Drives a game: on each display refresh it computes as many ticks as are due,
/// collects the events for the effects and prepares the display values.
@MainActor
@Observable
final class GameController {
    enum Selection: Equatable {
        case none
        case placing(TowerKind)
        case tower(id: Int)
    }

    enum Phase: Equatable {
        case countdown(seconds: Int)
        case running
        case finished(rank: Int?)
    }

    /// Values for the header and the control panel. Changes at most once per tick.
    struct HUD: Equatable {
        var tick = 0
        var phase: Phase = .countdown(seconds: 0)
        var credits = 0
        var available = 0
        var income = 0
        var lives = 0
        var secondsToIncome = 0
        /// Remaining share of the time until the next income payment (1 = just paid).
        var incomeFraction = 1.0
        var myName = ""
        var opponentName = ""
        var opponentLives = 0
        var opponentIncome = 0
        /// More than two players: all opponents in ring order, and where the own creeps go.
        var opponents: [OpponentInfo] = []
        var sendMode: SendMode = .next
    }

    /// One opponent for the overview with more than two players.
    struct OpponentInfo: Equatable, Identifiable {
        let id: Int
        var name: String
        var lives: Int
        var income: Int
        var isDead: Bool
        /// Receives the creeps this player sends (send mode "next" or "all").
        var isTarget: Bool
    }

    let match: any Match
    let effects = EffectStore()
    @ObservationIgnored private var link: DisplayLinkProxy?
    @ObservationIgnored private var lastTimestamp: CFTimeInterval?
    /// Time elapsed since the last tick, for interpolating creep movement.
    @ObservationIgnored private(set) var accumulator: Double = 0
    @ObservationIgnored private(set) var previousPositions: [Int: CGPoint] = [:]

    private(set) var hud = HUD()
    var selection: Selection = .none {
        didSet { if case .placing = selection {} else { aimCell = nil } }
    }
    /// While placing a tower: the cell under the finger or pointer (preview with range circle).
    var aimCell: GridPoint?
    var isPaused = false
    /// Pause of an online game as shown: who paused, seconds left until the limit, countdown before going on.
    struct NetPause: Equatable {
        var byMe: Bool
        /// Name of the player who paused.
        var name: String
        var secondsLeft: Int
        var countdown: Int?
    }
    private(set) var netPause: NetPause?
    /// Why an online game ended early (shown with the result).
    private(set) var endNote: String?
    /// The pause came from the opponent (online game).
    var pausedByOpponent: Bool { netPause.map { !$0.byMe } ?? false }
    /// Online game has been waiting for the opponent for more than half a second.
    private(set) var isWaitingForOpponent = false
    /// Names of the players the online game is waiting for.
    private(set) var waitingNames = ""
    /// The host is gone and another device takes over (online game with more than two).
    private(set) var handoverNote: String?
    @ObservationIgnored private var handoverFinder: NearbyFinder?
    /// Game Center round: the session carries the connections; a handover runs over it instead of nearby.
    @ObservationIgnored var gameCenter: GameCenterSession? {
        didSet {
            guard let network, let link = gameCenter?.link else { meshHandover = nil; return }
            meshHandover = MeshHandover(link: link, match: network)
            if connectionCheck == nil { connectionCheck = ConnectionCheck() }
        }
    }
    /// After the end of an online game: whether a rematch is possible and who wants one.
    struct Rematch: Equatable {
        var possible = false
        var votes: Set<Int> = []
        /// People who left the round: the rematch is without them.
        var without: [String] = []
    }
    private(set) var rematch = Rematch()
    /// Online, out of the game while others still play: the result panel is closed to watch the game
    /// (it opens again at the end). "-spectatePreview" shows the bar in any game (screenshots).
    var spectating = ProcessInfo.processInfo.arguments.contains("-spectatePreview")
    /// The others still play (online, the own player is out): watching is possible.
    var canWatch: Bool { isOnline && !game.isFinished && game.players[me].isDead }
    /// The rematch starts: the new game and the Game Center session that carries it.
    @ObservationIgnored var onRematch: ((NetworkMatch, GameCenterSession?) -> Void)?
    /// Game Center round: decides after a lost connection whether this device goes on (see `ConnectionCheck`).
    @ObservationIgnored private var connectionCheck: ConnectionCheck?
    /// The opponents are out because they lost the connection (texts of the events).
    @ObservationIgnored private var opponentsLostConnection = false
    /// Who pauses the online game, as last written to the network log.
    @ObservationIgnored private var loggedPauseBy: Int?
    @ObservationIgnored private var meshHandover: MeshHandover?
    /// Online game cannot go on (the devices compute different results, or the host is gone).
    private(set) var connectionProblem: String?
    /// Online: the connection is slow – the game stalled noticeably in the last seconds, or the round trip is
    /// longer than the input delay can cover. Shown as a hint; goes away after 10 s without problems.
    private(set) var weakConnection = false
    @ObservationIgnored private var weakSecond: CFTimeInterval = 0
    @ObservationIgnored private var weakWaited: CFTimeInterval = 0
    @ObservationIgnored private var weakLastFrame: CFTimeInterval?
    @ObservationIgnored private var weakHistory: [CFTimeInterval] = []
    @ObservationIgnored private var weakLastSeen: CFTimeInterval = -.infinity
    private(set) var toast: Toast? = nil
    @ObservationIgnored private var waitingSince: CFTimeInterval?

    struct Toast: Equatable {
        let id: Int
        let text: String
    }

    /// Plays for the local player (demo mode).
    @ObservationIgnored var autopilot: Bot?

    var game: Game { match.game }
    var network: NetworkMatch? { match as? NetworkMatch }
    var isOnline: Bool { network != nil }
    var me: Int { match.localPlayer }
    /// The next opponent in the ring – with two players simply the opponent.
    var opponent: Int? { game.opponent(of: me) ?? game.players.indices.first { $0 != me } }
    /// More than two players.
    var isGroup: Bool { game.players.count > 2 }
    /// Opponent whose board is shown large next to the own one (iPhone with more than two players):
    /// the one tapped in the overview, otherwise the next one in the ring.
    var viewedOpponent: Int?
    var shownOpponent: Int? { viewedOpponent ?? opponent }
    /// Send mode chosen but not yet executed (commands take effect after the input delay).
    @ObservationIgnored private var requestedSendMode: SendMode?
    var tickDuration: Double { Double(game.rules.tickMilliseconds) / 1000 }
    /// 0...1 between the previous and the current tick.
    var interpolation: Double { min(1, accumulator / tickDuration) }

    /// The own map of a test game from the map workshop (nil: a normal game). A test game played to the
    /// end, won or lost, marks the map as played; it is never saved for later.
    @ObservationIgnored var testMap: CustomMap?
    /// Statistics of this game for the record; nil for games that do not count (demo with autopilot).
    @ObservationIgnored private var stats: GameStats?
    /// Kind of game for the record (nil: does not count).
    var mode: GameMode? { stats?.mode }
    @ObservationIgnored private var recorded = false
    @ObservationIgnored private let playerName: String
    /// What the finished game brought (new achievements, leaderboard place); set when it ends.
    private(set) var outcome: PlayerRecord.Outcome?
    /// Course and numbers of the finished game, for the evaluation.
    private(set) var summary: GameSummary?

    /// - Parameter stats: statistics collected so far (a continued game); otherwise they start empty.
    init(match: any Match, mode: GameMode? = nil, stats: GameStats? = nil) {
        self.match = match
        let name = match.game.players[match.localPlayer].name
        self.playerName = name.isEmpty ? L("You") : name
        if let mode { self.stats = stats ?? GameStats(me: match.localPlayer, mode: mode) }
        updateHUD()
        network?.onStatusChange = { [weak self] status in
            MainActor.assumeIsolated { self?.networkStatusChanged(status) }
        }
        network?.onEvent = { [weak self] event in
            MainActor.assumeIsolated { self?.networkEvent(event) }
        }
        network?.onHandover = { [weak self] role in
            MainActor.assumeIsolated { self?.handoverChanged(role) }
        }
        network?.onLog = { text in NetLog.log(text) }
        network?.onRematchVotes = { [weak self] in
            MainActor.assumeIsolated { self?.refreshRematch() }
        }
        network?.onRematch = { [weak self] next in
            MainActor.assumeIsolated { self?.rematchStarts(next) }
        }
        if let network {
            NetLog.log("game start: me \(network.localPlayer), host \(network.hostPlayer), \(game.players.count) players")
        }
    }

    /// Out of a game against the computer: the remaining computers are not played on in the background
    /// (online the game has to go on for the others).
    private var isOutOfLocalGame: Bool {
        network == nil && game.players[me].isDead
    }

    /// Pause on/off. Online the pause applies to both, only the one who paused can continue,
    /// and the game goes on after a countdown on both devices.
    func setPaused(_ paused: Bool) {
        if let network {
            NetLog.log("pause \(paused ? "on" : "off") at tick \(game.tick)")
            if paused { network.pauseGame() } else { network.resumeGame() }
            syncNetworkPause()
            return
        }
        // Every pause (also when the app goes to the background) saves a game against the computer,
        // so it survives the app being closed.
        if paused { save() }
        isPaused = paused
    }

    /// Takes over the pause of the online game (every frame): countdown, time limit, display values.
    private func syncNetworkPause() {
        guard let network else { return }
        network.updatePause()
        let now = Date()
        let value = network.pause.map { pause in
            NetPause(byMe: pause.player == me, name: displayName(pause.player),
                     secondsLeft: max(0, Int((NetworkMatch.pauseLimit - now.timeIntervalSince(pause.since)).rounded(.up))),
                     countdown: pause.resumesAt.map { max(1, Int($0.timeIntervalSince(now).rounded(.up))) })
        }
        if value != netPause { netPause = value }
        if isPaused != (value != nil) { isPaused = value != nil }
        let pausedBy = network.pause?.player
        if pausedBy != loggedPauseBy {
            NetLog.log(pausedBy.map { "paused by p\($0) at tick \(game.tick)" } ?? "pause over at tick \(game.tick)")
            loggedPauseBy = pausedBy
        }
    }

    /// A game against the computer can be continued later; not demo games, not finished ones.
    var canSave: Bool {
        match is LocalMatch && stats != nil && autopilot == nil && testMap == nil && !recorded && !game.isFinished
            && !game.players[me].isDead
    }

    func save() {
        guard canSave, let local = match as? LocalMatch else { return }
        SavedGameStore.save(local.saved)
    }

    /// Leave the game without giving up; it can be continued from the menu.
    func leaveForLater() {
        save()
        stop()
    }

    /// The game is over for the local player: add it to the record once.
    private func recordIfFinished() {
        guard !recorded, stats != nil else { return }
        let board = game.players[me]
        guard game.isFinished || board.isDead else { return }
        if let testMap { CustomMapLibrary.store.markPlayed(testMap) }
        record(won: game.winner == me && !board.isDead)
    }

    private func record(won: Bool) {
        guard !recorded, let stats else { return }
        recorded = true
        SavedGameStore.clear()
        logRecord(won: won)
        let opponentName = isGroup ? game.players.indices.filter { $0 != me }.map(displayName).joined(separator: ", ")
                                   : hud.opponentName
        let summary = stats.summary(game: game, won: won, opponentName: opponentName,
                                    playerNames: game.players.indices.map(displayName))
        self.summary = summary
        // Games on own maps count for nothing: no records, achievements or leaderboards.
        guard !game.map.isCustom else { return }
        outcome = ProgressStore.shared.add(summary, playerName: playerName)
        GameCenter.shared.report(summary, record: ProgressStore.shared.record)
    }

    /// Test builds: a finished game against the computer goes into the log as one line (setup and the
    /// player's inputs, as for "Continue later"), so it can be replayed exactly in a simulation.
    private func logRecord(won: Bool) {
        guard NetLog.enabled, let local = match as? LocalMatch,
              let data = try? JSONEncoder().encode(local.saved) else { return }
        NetLog.log("game record: \(won ? "won" : "lost") at tick \(game.tick), lives \(game.players[me].lives) "
                   + String(decoding: data, as: UTF8.self))
    }

    /// Leave the game. Online this means giving up; the others go on (if the host leaves, another
    /// device takes over).
    func quit() {
        // Giving up a running game counts as a loss.
        if game.isStarted { record(won: false) }
        if match is LocalMatch, autopilot == nil { SavedGameStore.clear() }
        leave()
    }

    /// Leave the game screen (also after the end, or when the round could not go on).
    func leave() {
        stop()
        handoverFinder?.stop()
        handoverFinder = nil
        network?.leave()
        // The goodbye (surrender, leave) must still go out: Game Center drops unsent data on disconnect.
        if let session = gameCenter {
            gameCenter = nil
            GameCenter.shared.endOnlineRound()
            Task {
                try? await Task.sleep(for: .seconds(2))
                session.disconnect()
            }
        }
    }

    private func networkStatusChanged(_ status: NetworkMatch.Status) {
        NetLog.log("status \(status) at tick \(game.tick)")
        switch status {
        case .running, .left:
            break
        case .pauseExpired:
            isPaused = false
            netPause = nil
            isWaitingForOpponent = false
            endNote = isGroup ? L("Your pause lasted longer than 2 minutes – you are out.")
                              : L("Your pause lasted longer than 2 minutes – the game counts as given up.")
            show(endNote ?? "")
            updateHUD()
            recordIfFinished()
        case .hostGone:
            isPaused = false
            netPause = nil
            isWaitingForOpponent = false
            handoverNote = nil
            connectionProblem = L("The connection to the other players is lost. The round is over.")
        case .connectionLost:
            isPaused = false
            netPause = nil
            isWaitingForOpponent = false
            handoverNote = nil
            guard let check = connectionCheck else {
                connectionProblem = L("The connection to your opponent is lost. Nobody wins, the round does not count.")
                return
            }
            handoverNote = L("The connection to your opponent is lost. Checking whether your device is online …")
            Task { [weak self] in
                let online = await check.isOnline()
                guard let self, let network = self.network, network.status == .connectionLost else { return }
                NetLog.log("connection check: \(online ? "online – the opponents are out" : "offline – no result")")
                self.handoverNote = nil
                if online {
                    self.opponentsLostConnection = true
                    network.opponentsGone()
                    self.opponentsLostConnection = false
                } else {
                    self.connectionProblem = L("The connection to your opponent is lost and your device was offline. Nobody wins, the round does not count.")
                }
            }
        case let .desynced(tick):
            connectionProblem = L("The devices compute differently (tick \(tick)). The game cannot continue.")
        }
    }

    /// The own wish for a rematch (after the end of an online game).
    func requestRematch() {
        network?.requestRematch()
        refreshRematch()
    }

    private func refreshRematch() {
        guard let network else { return }
        let now = Rematch(possible: network.canRematch, votes: network.rematchVotes,
                          without: network.absentHumans.map(displayName))
        if now != rematch { rematch = now }
    }

    /// Everybody wanted the rematch: the connections (and the Game Center session) go on in the new game.
    private func rematchStarts(_ next: NetworkMatch) {
        NetLog.log("rematch: \(next.setup.names.count) players, me \(next.localPlayer)")
        let session = gameCenter
        gameCenter = nil
        onRematch?(next, session)
    }

    private func networkEvent(_ event: NetworkMatch.Event) {
        NetLog.log("event \(event) at tick \(game.tick)")
        defer { refreshRematch() }
        switch event {
        case let .playerLeft(player):
            let text = opponentsLostConnection
                ? (isGroup ? L("\(displayName(player)) has lost the connection") : L("Your opponent has lost the connection – you win"))
                : (isGroup ? L("\(displayName(player)) has left the game") : L("Your opponent has left the game"))
            show(text)
            if !isGroup || alivePeople(besides: player) == 0 { endNote = text }
        case let .newHost(player):
            show(player == me ? L("Your device now connects the players") : L("\(displayName(player)) now connects the players"))
        case let .pauseExpired(player):
            if player == me {
                endNote = isGroup ? L("Your pause lasted longer than 2 minutes – you are out.")
                                  : L("Your pause lasted longer than 2 minutes – the game counts as given up.")
                show(endNote ?? "")
            } else if isGroup {
                show(L("\(displayName(player)) did not continue within 2 minutes and is out."))
            } else {
                endNote = L("\(displayName(player)) did not continue within 2 minutes – you win.")
                show(endNote ?? "")
            }
        }
    }

    /// Handover: the app makes the device reachable (new host) or connects it to the new host.
    private func handoverChanged(_ role: NetworkMatch.Handover?) {
        handoverFinder?.stop()
        handoverFinder = nil
        meshHandover?.update(role)
        guard let role, let network else { handoverNote = nil; return }
        handoverNote = L("\(displayName(network.hostPlayer)) is gone – the connection is being rebuilt …")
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

    /// Other people still playing in an online game.
    private func alivePeople(besides player: Int) -> Int {
        guard let network else { return 0 }
        return network.setup.humans.filter { $0 != me && $0 != player && !game.players[$0].isDead }.count
    }

    // MARK: - Runtime

    /// False: the game does not run by itself (snapshot tests advance it by hand); `start()` does nothing.
    @ObservationIgnored var runsByItself = true

    func start() {
        guard link == nil, runsByItself else { return }
        lastTimestamp = nil
        link = DisplayLinkProxy { [weak self] timestamp in
            self?.frame(timestamp: timestamp)
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    private func frame(timestamp: CFTimeInterval) {
        defer { lastTimestamp = timestamp }
        // The clock of the game: full rate only while it runs.
        link?.setMaximumRate(isPaused || game.isFinished || isOutOfLocalGame ? FrameRate.idle : FrameRate.maximum)
        syncNetworkPause()
        guard let last = lastTimestamp, !isPaused, !game.isFinished, !isOutOfLocalGame else { return }
        accumulator += min(timestamp - last, 0.25)
        var steps = 0
        while accumulator >= tickDuration && steps < 5 {
            rememberPositions()
            runAutopilot()
            guard match.advance() else {
                accumulator = 0
                noteWaiting(network?.waitingFor ?? [], now: timestamp)
                break
            }
            noteWaiting([], now: timestamp)
            handleEvents(game.events, now: timestamp)
            stats?.observe(game)
            accumulator -= tickDuration
            steps += 1
        }
        if steps == 5 { accumulator = 0 }
        if steps > 0 {
            updateHUD()
            recordIfFinished()
            // Also every 30 seconds of play, in case the app does not get to save on leaving.
            if game.tick % 600 < steps { save() }
        }
        effects.prune(now: timestamp)
    }

    // Diagnostics of online games (NetLog, development builds only): per second the time spent waiting and
    // how far ahead (+) or behind (−) the packets of the others are, in ticks of 50 ms.
    @ObservationIgnored private var logSecond: CFTimeInterval = 0
    @ObservationIgnored private var logWaited: CFTimeInterval = 0
    @ObservationIgnored private var logLastFrame: CFTimeInterval?
    @ObservationIgnored private var logTraffic = (messages: 0, bytes: 0)

    private func logNetwork(waiting: Bool, now: CFTimeInterval) {
        guard NetLog.enabled, let network else { return }
        if waiting, let last = logLastFrame { logWaited += now - last }
        logLastFrame = now
        guard now - logSecond >= 1 else { return }
        logSecond = now
        let lead = network.receivedTicks.sorted { $0.key < $1.key }
            .map { "p\($0.key) \($0.value - game.tick >= 0 ? "+" : "")\($0.value - game.tick)" }.joined(separator: " ")
        let rtt = network.roundTripMilliseconds.map { "\($0) ms" } ?? "?"
        let out = network.messagesSent - logTraffic.messages, bytes = network.bytesSent - logTraffic.bytes
        logTraffic = (network.messagesSent, network.bytesSent)
        NetLog.log("tick \(game.tick) waited \(Int(logWaited * 1000)) ms | \(lead) | host p\(network.hostPlayer) me p\(network.localPlayer)"
                   + " | rtt \(rtt) delay \(network.inputDelay) | out \(out) msg \(bytes) B")
        logWaited = 0
    }

    /// Thresholds of the hint: waited 0.3 s within 5 s (the game stalls), or a round trip of more than 600 ms.
    private func noteConnection(waiting: Bool, now: CFTimeInterval) {
        if waiting, let last = weakLastFrame { weakWaited += min(0.25, now - last) }
        weakLastFrame = now
        guard now - weakSecond >= 1 else { return }
        weakSecond = now
        weakHistory = Array((weakHistory + [weakWaited]).suffix(5))
        weakWaited = 0
        let stalls = weakHistory.reduce(0, +) >= 0.3
        let slow = (network?.roundTripMilliseconds ?? 0) > 600
        if stalls || slow { weakLastSeen = now }
        let weak = now - weakLastSeen < 10
        if weak != weakConnection { weakConnection = weak }
    }

    private func noteWaiting(_ players: [Int], now: CFTimeInterval) {
        logNetwork(waiting: !players.isEmpty, now: now)
        noteConnection(waiting: !players.isEmpty, now: now)
        if players.isEmpty {
            waitingSince = nil
            if isWaitingForOpponent { isWaitingForOpponent = false }
            return
        }
        if waitingSince == nil { waitingSince = now }
        let long = now - (waitingSince ?? now) > 0.5
        if long != isWaitingForOpponent { isWaitingForOpponent = long }
        let names = players.map(displayName).joined(separator: ", ")
        if names != waitingNames { waitingNames = names }
    }

    private func runAutopilot() {
        guard var bot = autopilot else { return }
        for command in bot.think(game: game) { match.issue(command) }
        autopilot = bot
    }

    /// Immediately computes a number of ticks (demo mode).
    func fastForward(ticks: Int) {
        for _ in 0..<ticks where !game.isFinished {
            runAutopilot()
            match.advance()
        }
        updateHUD()
    }

    private func rememberPositions() {
        previousPositions.removeAll(keepingCapacity: true)
        for board in game.players {
            for c in board.creeps {
                previousPositions[c.id] = CGPoint(x: c.x, y: c.y)
            }
        }
    }

    private func handleEvents(_ events: [GameEvent], now: CFTimeInterval) {
        for event in events {
            switch event {
            case let .commandRejected(player, _, reason) where player == me:
                show(reason.message)
            case let .towerSold(player, towerId, _):
                if player == me, selection == .tower(id: towerId) { selection = .none }
            default:
                break
            }
        }
        effects.add(events: events, game: game, now: now)
        effects.track(game: game, now: now)
        SoundManager.shared.handle(events, game: game, me: me)
    }

    private func updateHUD() {
        var h = HUD()
        let board = game.players[me]
        h.tick = game.tick
        if game.isFinished || game.players[me].isDead { refreshRematch() }
        if game.isFinished || board.isDead {
            h.phase = .finished(rank: board.rank)
        } else if !game.isStarted {
            h.phase = .countdown(seconds: Int((Double(game.ticksUntilStart) * tickDuration).rounded(.up)))
        } else {
            h.phase = .running
        }
        // A player without a name (network game) is shown as "You", "Opponent" or "Player n".
        h.myName = board.name.isEmpty ? L("You") : board.name
        h.credits = board.credits
        h.available = board.credits - game.reservedCredits(player: me)
        h.income = board.income
        h.lives = board.lives
        h.secondsToIncome = Int((Double(game.ticksUntilIncome) * tickDuration).rounded(.up))
        let interval = game.isStarted ? game.rules.incomeIntervalTicks : max(1, game.rules.startTick)
        h.incomeFraction = Double(game.ticksUntilIncome) / Double(interval)
        if let o = shownOpponent {
            h.opponentName = displayName(o)
            h.opponentLives = game.players[o].lives
            h.opponentIncome = game.players[o].income
        }
        if board.sendMode == requestedSendMode { requestedSendMode = nil }
        h.sendMode = requestedSendMode ?? board.sendMode
        if isGroup {
            let next = game.opponent(of: me)
            h.opponents = game.players.indices.filter { $0 != me }
                .sorted { ($0 - me + game.players.count) % game.players.count < ($1 - me + game.players.count) % game.players.count }
                .map { i in
                    let p = game.players[i]
                    return OpponentInfo(id: i, name: displayName(i), lives: max(0, p.lives), income: p.income,
                                        isDead: p.isDead,
                                        isTarget: !p.isDead && (h.sendMode == .all || (h.sendMode == .next && i == next)))
                }
        }
        if h != hud { hud = h }
    }

    /// Name as shown: players without a name are "Opponent".
    func displayName(_ player: Int) -> String {
        let name = game.players[player].name
        guard name.isEmpty else { return name }
        return player == me ? L("You") : (isGroup ? L("Player \(player + 1)") : L("Opponent"))
    }

    // MARK: - Controls

    /// Boards a sent creep lands on (send mode "all": every living opponent).
    var recipients: Int { hud.sendMode == .all ? max(1, game.opponents(of: me).count) : 1 }

    func setSendMode(_ mode: SendMode) {
        guard mode != hud.sendMode else { return }
        requestedSendMode = mode
        match.issue(.setSendMode(mode))
        updateHUD()
    }

    /// Shows this opponent's board large (iPhone); tapping it again returns to the next one in the ring.
    func view(opponent: Int) {
        viewedOpponent = viewedOpponent == opponent || opponent == self.opponent ? nil : opponent
        updateHUD()
    }

    func tapCell(_ cell: GridPoint) {
        let board = game.players[me]
        if let tower = board.tower(at: cell) {
            selection = selection == .tower(id: tower.id) ? .none : .tower(id: tower.id)
            return
        }
        guard case let .placing(kind) = selection else {
            selection = .none
            return
        }
        guard game.map.isBuildable(cell) else { return show(RejectReason.cellNotBuildable.message) }
        guard !pendingBuilds.contains(where: { $0.cell == cell }) else { return }
        guard hud.available >= kind.stats(level: 1).price else { return show(RejectReason.notEnoughCredits.message) }
        match.issue(.buildTower(kind: kind, cell: cell))
        updateHUD()
    }

    func togglePlacing(_ kind: TowerKind) {
        selection = selection == .placing(kind) ? .none : .placing(kind)
    }

    /// Sends one creep, or with `wave` a wave (at most 20, as many as the credits allow).
    func send(_ type: CreepType, wave: Bool = false) {
        guard canAfford(type) else { return show(RejectReason.notEnoughCredits.message) }
        match.issue(.sendCreeps(type: type, count: wave ? game.rules.waveSize : 1))
        // Sending creeps means the player has moved on: the tower panel closes.
        if case .tower = selection { selection = .none }
        updateHUD()
    }

    func canAfford(_ type: CreepType) -> Bool {
        hud.available >= type.stats.price * recipients
    }

    func upgradeSelected() {
        guard let tower = selectedTower, let price = tower.nextLevelPrice else { return }
        guard hud.available >= price else { return show(RejectReason.notEnoughCredits.message) }
        match.issue(.upgradeTower(id: tower.id))
        selection = .none   // done with this tower: the panel closes
        updateHUD()
    }

    func sellSelected() {
        guard let tower = selectedTower else { return }
        match.issue(.sellTower(id: tower.id))
        selection = .none
    }

    /// Target strategy as the player last chose it: an order still waiting, a change in progress or
    /// the current one. So the choice shows at once, although it takes effect only after 2 seconds.
    func chosenStrategy(of tower: Tower) -> (strategy: TargetStrategy, locked: Bool) {
        for scheduled in game.scheduledCommands(player: me).reversed() {
            if case let .setStrategy(id, strategy, locked) = scheduled.command, id == tower.id { return (strategy, locked) }
        }
        if case let .retargeting(_, strategy, locked) = tower.activity { return (strategy, locked) }
        return (tower.strategy, tower.locked)
    }

    func setStrategy(_ strategy: TargetStrategy, locked: Bool) {
        guard let tower = selectedTower else { return }
        match.issue(.setStrategy(towerId: tower.id, strategy: strategy, locked: locked))
    }

    var selectedTower: Tower? {
        guard case let .tower(id) = selection else { return nil }
        return game.players[me].tower(id: id)
    }

    /// Build orders still waiting to be executed (for the preview on the board).
    var pendingBuilds: [(kind: TowerKind, cell: GridPoint)] {
        game.scheduledCommands(player: me).compactMap {
            if case let .buildTower(kind, cell) = $0.command { return (kind: kind, cell: cell) }
            return nil
        }
    }

    func hasPendingAction(towerId: Int) -> Bool {
        game.scheduledCommands(player: me).contains {
            switch $0.command {
            case let .upgradeTower(id), let .sellTower(id): id == towerId
            case let .setStrategy(id, _, _): id == towerId
            default: false
            }
        }
    }

    private var toastCounter = 0
    private func show(_ text: String) {
        toastCounter += 1
        let toast = Toast(id: toastCounter, text: text)
        self.toast = toast
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.6))
            if self?.toast == toast { self?.toast = nil }
        }
    }
}

/// CADisplayLink needs an NSObject as its target.
@MainActor
private final class DisplayLinkProxy: NSObject {
    private var link: CADisplayLink?
    private let callback: @MainActor (CFTimeInterval) -> Void

    init(callback: @escaping @MainActor (CFTimeInterval) -> Void) {
        self.callback = callback
        super.init()
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        callback(link.timestamp)
    }

    private var maximumRate = 0
    /// At most `fps` calls per second (the display may offer 120).
    func setMaximumRate(_ fps: Int) {
        guard fps != maximumRate, let link else { return }
        maximumRate = fps
        link.preferredFrameRateRange = CAFrameRateRange(minimum: Float(min(fps, 10)), maximum: Float(fps), preferred: Float(fps))
    }

    func invalidate() {
        link?.invalidate()
        link = nil
    }
}
