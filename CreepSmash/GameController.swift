import SwiftUI
import QuartzCore
import CreepSmashCore

/// Drives a game: on each display refresh it computes as many ticks as are due, collects the events for
/// the effects and prepares the display values. It holds the player's controls and selection; the online
/// side (`OnlineRound`), the connection quality (`ConnectionMonitor`) and the books of the game
/// (`Scorekeeper`) are parts of their own, which it wires together.
@MainActor
@Observable
final class GameController {
    enum Selection: Equatable {
        case none
        case placing(TowerKind)
        case tower(id: Int)
    }

    typealias HUD = GameHUD
    typealias Phase = GameHUD.Phase
    typealias OpponentInfo = GameHUD.OpponentInfo
    typealias NetPause = OnlineRound.Pause
    typealias Rematch = OnlineRound.Rematch

    let match: any Match
    let effects = EffectStore()
    /// Online game: everything about the round and its connections (nil against the computer).
    let online: OnlineRound?
    /// Statistics, saved game and record of this game.
    let scorekeeper: Scorekeeper
    @ObservationIgnored private let sounds: any GameSounds
    @ObservationIgnored private var link: DisplayLinkProxy?
    @ObservationIgnored private var lastTimestamp: CFTimeInterval?
    /// When the frame loop last ran (`CACurrentMediaTime`), for `keepRunning()`.
    @ObservationIgnored private var lastFrameAt: CFTimeInterval = 0
    /// How many game screens show this game: SwiftUI may show the new one before the old one disappears.
    @ObservationIgnored private var screens = 0
    /// Time elapsed since the last tick, for interpolating creep movement.
    @ObservationIgnored private(set) var accumulator: Double = 0
    @ObservationIgnored private(set) var previousPositions: [Int: CGPoint] = [:]

    private(set) var hud = HUD()
    var selection: Selection = .none {
        didSet {
            if case .placing = selection {} else { aimCell = nil }
            wakeBoards()
        }
    }
    /// While placing a tower: the cell under the finger or pointer (preview with range circle).
    var aimCell: GridPoint? {
        didSet { wakeBoards() }
    }
    /// The game is over here and its last effects have run out: the boards show a still picture and are not
    /// drawn again and again behind the result.
    private(set) var boardsAtRest = false
    /// Frames since then without anything moving.
    @ObservationIgnored private var stillFrames = 0
    var isPaused = false
    /// Online, out of the game while others still play: the result panel is closed to watch the game
    /// (it opens again at the end). "-spectatePreview" shows the bar in any game (screenshots).
    var spectating = ProcessInfo.processInfo.arguments.contains("-spectatePreview")
    private(set) var toast: Toast? = nil

    struct Toast: Equatable {
        let id: Int
        let text: String
    }

    /// Plays for the local player (demo mode).
    @ObservationIgnored var autopilot: Bot?

    var game: Game { match.game }
    var network: NetworkMatch? { online?.network }
    var isOnline: Bool { online != nil }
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

    // The online round as the views read it.
    /// Pause of an online game as shown: who paused, seconds left until the limit, countdown before going on.
    var netPause: NetPause? { online?.pause }
    /// Why an online game ended early (shown with the result).
    var endNote: String? { online?.endNote }
    /// The pause came from the opponent (online game).
    var pausedByOpponent: Bool { online?.pausedByOpponent ?? false }
    /// Online game has been waiting for the opponent for more than half a second.
    var isWaitingForOpponent: Bool { online?.monitor.isWaitingForOpponent ?? false }
    /// Names of the players the online game is waiting for.
    var waitingNames: String { online?.monitor.waitingNames ?? "" }
    /// Online: the connection is slow (hint, see `ConnectionMonitor`).
    var weakConnection: Bool { online?.monitor.weakConnection ?? false }
    /// The host is gone and another device takes over (online game with more than two).
    var handoverNote: String? { online?.handoverNote }
    /// Online game cannot go on (the devices compute different results, or the host is gone).
    var connectionProblem: String? { online?.connectionProblem }
    /// After the end of an online game: whether a rematch is possible and who wants one.
    var rematch: Rematch { online?.rematch ?? Rematch() }
    /// Game Center round: the session that carries the connections.
    var gameCenter: GameCenterSession? {
        get { online?.gameCenter }
        set { online?.gameCenter = newValue }
    }
    /// The rematch starts: the new game and the Game Center session that carries it.
    var onRematch: ((NetworkMatch, GameCenterSession?) -> Void)? {
        get { online?.onRematch }
        set { online?.onRematch = newValue }
    }
    /// The others still play (online, the own player is out): watching is possible.
    /// Out, but the others still play: watch them – only while this device is still connected to the round.
    var canWatch: Bool { isOnline && rematch.connected && !game.isFinished && game.players[me].isDead }

    // The books of the game as the views read them.
    /// The own map of a test game from the map workshop (nil: a normal game).
    var testMap: CustomMap? {
        get { scorekeeper.testMap }
        set { scorekeeper.testMap = newValue }
    }
    /// Kind of game for the record (nil: does not count).
    var mode: GameMode? { scorekeeper.mode }
    /// What the finished game brought (new achievements, leaderboard place); set when it ends.
    var outcome: PlayerRecord.Outcome? { scorekeeper.outcome }
    /// Course and numbers of the finished game, for the evaluation.
    var summary: GameSummary? { scorekeeper.summary }

    /// - Parameter stats: statistics collected so far (a continued game); otherwise they start empty.
    init(match: any Match, mode: GameMode? = nil, stats: GameStats? = nil, services: GameServices) {
        self.match = match
        sounds = services.sounds
        let name = match.game.players[match.localPlayer].name
        scorekeeper = Scorekeeper(me: match.localPlayer, playerName: name.isEmpty ? L("You") : name,
                                  mode: mode, stats: stats, records: services.records, gameCenter: services.gameCenter)
        online = (match as? NetworkMatch).map { OnlineRound(network: $0, gameCenter: services.gameCenter) }
        updateHUD()
        online?.show = { [weak self] text in self?.show(text) }
        online?.pauseChanged = { [weak self] paused in
            guard let self, self.isPaused != paused else { return }
            self.isPaused = paused
        }
        online?.ended = { [weak self] in
            self?.updateHUD()
            self?.recordIfFinished()
        }
    }

    /// Out of a game against the computer: the remaining computers are not played on in the background
    /// (online the game has to go on for the others).
    private var isOutOfLocalGame: Bool {
        !isOnline && game.players[me].isDead
    }

    /// Pause on/off. Online the pause applies to both, only the one who paused can continue,
    /// and the game goes on after a countdown on both devices.
    func setPaused(_ paused: Bool) {
        if let online {
            online.setPaused(paused)
            return
        }
        // Every pause (also when the app goes to the background) saves a game against the computer,
        // so it survives the app being closed.
        if paused { save() }
        isPaused = paused
    }

    /// A game against the computer can be continued later; not demo games, not finished ones.
    var canSave: Bool {
        match is LocalMatch && scorekeeper.counts && autopilot == nil && testMap == nil && !scorekeeper.recorded
            && !game.isFinished && !game.players[me].isDead
    }

    func save() {
        guard canSave, let local = match as? LocalMatch else { return }
        scorekeeper.save(local)
    }

    /// Leave the game without giving up; it can be continued from the menu.
    func leaveForLater() {
        save()
        stop()
    }

    /// The game is over for the local player: add it to the record once.
    private func recordIfFinished() {
        scorekeeper.recordIfFinished(game: game, me: me, match: match, opponentName: hud.opponentName)
    }

    /// Leave the game. Online this means giving up; the others go on (if the host leaves, another
    /// device takes over).
    func quit() {
        // Giving up a running game counts as a loss.
        if game.isStarted { scorekeeper.record(won: false, game: game, me: me, match: match, opponentName: hud.opponentName) }
        if match is LocalMatch, autopilot == nil { SavedGameStore.clear() }
        leave()
    }

    /// Leave the game screen (also after the end, or when the round could not go on).
    func leave() {
        stop()
        online?.leave()
    }

    /// The own wish for a rematch (after the end of an online game).
    func requestRematch() {
        online?.requestRematch()
    }

    // MARK: - Runtime

    /// False: the game does not run by itself (snapshot tests advance it by hand); `start()` does nothing.
    @ObservationIgnored var runsByItself = true

    /// A game screen shows this game: the frame loop runs.
    func screenAppeared() {
        screens += 1
        start()
    }

    /// A game screen is gone: the frame loop stops once no screen shows the game any more.
    func screenDisappeared() {
        screens = max(0, screens - 1)
        if screens == 0 { stop() }
    }

    /// Called every second while the game is shown: if the frame loop has not run for two seconds (it was
    /// stopped or the system dropped it, e.g. around the background), it starts afresh. A countdown or a
    /// game must never stand still.
    func keepRunning() {
        guard screens > 0, runsByItself, CACurrentMediaTime() - lastFrameAt > 2 else { return }
        NetLog.log("frame loop restarted (\(link == nil ? "stopped" : "silent"))")
        stop()
        start()
    }

    func start() {
        guard link == nil, runsByItself else { return }
        lastFrameAt = CACurrentMediaTime()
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
        lastFrameAt = CACurrentMediaTime()
        // The clock of the game: full rate only while it runs.
        link?.setMaximumRate(isPaused || game.isFinished || isOutOfLocalGame ? FrameRate.idle : FrameRate.maximum)
        online?.syncPause()
        restBoards(now: timestamp)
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
            scorekeeper.observe(game)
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

    /// Lets the boards rest once nothing on them can move any more. A few frames later than that (the clock
    /// runs at 10 fps by then), so they have surely drawn the picture without the last effect. Never while
    /// others still play online: this device goes on computing and showing their game.
    private func restBoards(now: CFTimeInterval) {
        let still = (game.isFinished || isOutOfLocalGame) && !effects.isMoving(at: now)
        stillFrames = still ? stillFrames + 1 : 0
        let rest = stillFrames > 5
        if rest != boardsAtRest { boardsAtRest = rest }
    }

    /// Something on a board changed after the end (selection): draw again.
    private func wakeBoards() {
        stillFrames = 0
        if boardsAtRest { boardsAtRest = false }
    }

    private func noteWaiting(_ players: [Int], now: CFTimeInterval) {
        online?.monitor.note(waitingFor: players, now: now, name: displayName)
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
        sounds.handle(events, game: game, me: me)
    }

    private func updateHUD() {
        if game.isFinished || game.players[me].isDead { online?.refreshRematch() }
        if game.players[me].sendMode == requestedSendMode { requestedSendMode = nil }
        let h = HUD(game: game, me: me, shownOpponent: shownOpponent,
                    sendMode: requestedSendMode ?? game.players[me].sendMode)
        if h != hud { hud = h }
    }

    /// Name as shown: players without a name are "Opponent".
    func displayName(_ player: Int) -> String {
        game.displayName(player, me: me)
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
