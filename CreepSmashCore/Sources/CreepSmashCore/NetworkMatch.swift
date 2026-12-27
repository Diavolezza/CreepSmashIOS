import Foundation

// Network play for two to four players using the lockstep method.
//
// Every device computes the whole game. Only the commands are transmitted, each with the tick in which
// they are executed. A device computes tick t only once it knows the commands of all people still playing
// for t; until then it waits. Each device sends a bundle every `bundleTicks` ticks (by default every tick,
// 20 a second): "my commands up to and including tick T" – usually none. The input delay
// bridges the network latency and the time between bundles, so that normally there is no waiting. Every
// device chooses its own input delay from the round-trip time it measures (ping/pong inside the bundles):
// it only decides when its own commands are executed, and their ticks travel with them.
// Computer players are computed on every device alike (same seed), so they cause no traffic.
// A checksum over the game state (inside the bundles) reveals if the devices drift apart anyway.
//
// The devices form a star: every guest is connected only to the host (at first player 0). The host
// forwards each guest's packets to the other guests and decides everything that has to be decided
// once – who is out after a lost connection or a pause that was too long, and whose pause counts.
// If the host is gone while other people still play, the next person in player order takes over
// (handover): the others connect to it, it collects the last packets every device has, so that all
// continue from the same state, and the old host drops out in the first tick nobody has a packet of.
//
// All methods must be called on the same thread (in the app: the main thread).

// MARK: - Game

/// Game against people on other devices (and computers computed on every device).
public final class NetworkMatch: Match {
    public enum Status: Equatable {
        case running
        /// This device has left the game.
        case left
        /// The own pause lasted longer than `pauseLimit`: out of the game, counts as given up.
        case pauseExpired
        /// The connection to the others is lost (the host is gone and no handover worked): the round is over here.
        case hostGone
        /// The connection to the last other person still playing dropped without a goodbye (network, app
        /// stopped). The game stands still until the app has decided: `opponentsGone()` if this device is
        /// online (the others lost the network or stopped the app: they are out), otherwise the round ends
        /// without a winner. An explicit `leave()` is a surrender instead.
        case connectionLost
        /// The devices computed differently (bug in the simulation).
        case desynced(tick: Int)
    }

    /// Things that happen to other players; the game goes on.
    public enum Event: Equatable, Sendable {
        /// Left the game or lost the connection: out.
        case playerLeft(Int)
        /// Did not continue within `pauseLimit` after pausing: out.
        case pauseExpired(Int)
        /// After a handover this player's device connects the others.
        case newHost(Int)
    }

    /// Ticks of packets every device keeps for a handover.
    static let historyTicks = 200
    /// A bundle is sent every this many ticks. Every tick (20 a second, as up to protocol 7): the game must not
    /// stall, not even rarely. Every 2 ticks saved a third of the extra energy of online play, every 4 ticks
    /// almost two thirds – but the game stalled now and then (measured, docs/energy.md). Game feel comes first.
    /// The input delay grows with it – the commands of a bundle must arrive before their ticks are computed.
    public static let defaultBundleTicks = 1
    /// The input delay never goes beyond 400 ms: with a worse connection the game rather waits now and then
    /// (and shows a hint) than reacting late to every tap.
    public static let maxInputDelay = 8
    /// A bundle may cover at most this many ticks (from another device: checked).
    static let maxBundleSpan = 2 * historyTicks

    /// The current pause (nil: running). No ticks are computed while it lasts, countdown included.
    public internal(set) var pause: Pause?
    public var isPaused: Bool { pause != nil }
    /// Clock for pause and handover (tests set their own).
    public var clock: () -> Date = Date.init

    public let game: Game
    public let localPlayer: Int
    public let setup: MatchSetup
    /// The player whose device connects the others (0 until a handover).
    public internal(set) var hostPlayer = 0
    public var isHost: Bool { localPlayer == hostPlayer }
    /// Per remote person: the last tick whose packet has arrived (diagnostics: compared with `game.tick`).
    public var receivedTicks: [Int: Int] { readyTick }
    public internal(set) var status: Status = .running
    /// The role of this device during a handover (nil: no handover running).
    public internal(set) var handover: Handover?
    /// Status has changed.
    public var onStatusChange: ((Status) -> Void)?
    /// Another player is out (left, connection lost, pause too long), or a new host.
    public var onEvent: ((Event) -> Void)?
    /// The handover role has changed (nil: the handover is over).
    public var onHandover: ((Handover?) -> Void)?
    /// Diagnostics: connection events worth a line in the network log.
    public var onLog: ((String) -> Void)?
    /// After the end: everybody wanted a rematch – the new game on the same connections (same map, same
    /// players, new seed). This match is over then.
    public var onRematch: ((NetworkMatch) -> Void)?
    /// The players who want a rematch (after the end), the own one included.
    public internal(set) var rematchVotes: Set<Int> = []
    /// Called when `rematchVotes` changes.
    public var onRematchVotes: (() -> Void)?
    /// Interval between checksums in ticks.
    public var hashInterval = 20
    /// Bundle interval of this device (each device chooses its own; measurements change it).
    public var bundleTicks = NetworkMatch.defaultBundleTicks {
        didSet { bundleTicks = min(10, max(1, bundleTicks)); updateInputDelay() }
    }
    /// Ticks between an own command and its execution. Chosen by this device from the measured round trip:
    /// bundle interval + the way to the others (half the round trip with two people, a whole one with more:
    /// guest – host – guest) + 1 tick of reserve, at most `maxInputDelay`.
    public private(set) var inputDelay: Int
    /// The largest round trip to the other devices in milliseconds (nil: not measured yet).
    public private(set) var roundTripMilliseconds: Int?
    /// Messages and bytes this device has sent and received (diagnostics and energy measurements).
    public private(set) var messagesSent = 0, bytesSent = 0, messagesReceived = 0, bytesReceived = 0

    /// Host: the guests by player number. Guest: only the host.
    var links: [Int: Transport]
    /// People on other devices.
    let remoteHumans: [Int]
    /// Last tick for which each remote person's packet has arrived.
    var readyTick: [Int: Int]
    /// Remote people who are out because they left or lost the connection; nobody waits for them.
    var gone: Set<Int> = []
    private var bots: [Bot]
    private var botSequence = 0
    private var sequence = 0
    /// Own commands not yet sent, keyed by execution tick (the host's also contain surrenders of guests).
    var outgoing: [Int: [ScheduledCommand]] = [:]
    /// Last tick for which our own packet has already been sent.
    private var lastSentTick: Int
    /// The packets of the last `historyTicks` ticks (own and received), for a handover.
    var history: [NetPacket] = []
    private var localHashes: [Int: UInt64] = [:]
    /// Own checksums not yet sent.
    private var pendingHashes: [NetHash] = []
    /// Round trips to the other devices.
    private var meter = RoundTripMeter()
    /// Checksums from other devices: host – of each guest; guest – of the host.
    var remoteHashes: [Int: [Int: UInt64]] = [:]

    var migration: Migration?

    public init?(setup received: MatchSetup, localPlayer: Int, links: [Int: Transport]) {
        // The setup comes from the host: checked completely before it is used.
        var setup = received
        let count = setup.names.count
        guard (2...4).contains(count), setup.computers.count == count, setup.names.indices.contains(localPlayer),
              setup.computers[0] == nil, setup.computers[localPlayer] == nil, setup.rules.isPlausible,
              case let .success(resolved) = MatchMap.resolve(id: setup.mapID, text: setup.mapText) else { return nil }
        let map = resolved.gameMap
        setup.names = setup.names.map(MatchSetup.cleanName)
        self.setup = setup
        self.localPlayer = localPlayer
        self.links = links
        game = Game(map: map, playerNames: setup.names, rules: setup.rules)
        remoteHumans = setup.humans.filter { $0 != localPlayer }
        // For the first ticks (before the input delay of the rules) there are no packets – they count as empty.
        lastSentTick = setup.rules.inputDelayTicks - 1
        inputDelay = max(setup.rules.inputDelayTicks, Self.defaultBundleTicks + 2)
        readyTick = Dictionary(uniqueKeysWithValues: remoteHumans.map { ($0, setup.rules.inputDelayTicks - 1) })
        let computers = setup.names.indices.filter { setup.computers[$0] != nil }
        let styles = Bot.Style.varied(count: computers.count, seed: setup.seed)
        bots = computers.enumerated().map { index, player in
            Bot(player: player, level: setup.computers[player]!, map: map, style: styles[index])
        }
        attach(links)
    }

    /// Remote people whose packet for the next tick is still missing.
    public var waitingFor: [Int] {
        guard !game.isFinished, migration == nil else { return [] }
        return remoteHumans.filter { mustWait(for: $0) }
    }

    /// Is the game currently waiting for another device?
    public var isWaitingForOpponent: Bool { !waitingFor.isEmpty }

    private func mustWait(for player: Int) -> Bool {
        // A player who is out has no commands left that count (they are rejected), so nobody waits.
        !gone.contains(player) && !game.players[player].isDead && (readyTick[player] ?? .max) < game.tick
    }

    /// Execution at the earliest after the input delay and never in a tick that has already been sent.
    var nextCommandTick: Int { max(game.tick + inputDelay, lastSentTick + 1) }

    public func issue(_ command: Command) {
        let tick = nextCommandTick
        sequence += 1
        let scheduled = ScheduledCommand(tick: tick, player: localPlayer, sequence: sequence, command: command)
        game.schedule(scheduled)
        outgoing[tick, default: []].append(scheduled)
    }

    @discardableResult
    public func advance() -> Bool {
        guard status == .running, migration == nil, !game.isFinished, pause == nil else { return false }
        // A bundle every `bundleTicks` ticks; it promises the commands up to the input delay ahead.
        let horizon = game.tick + inputDelay
        if horizon - lastSentTick >= bundleTicks { flush(upTo: horizon) }
        guard !isWaitingForOpponent else { return false }
        for i in bots.indices {
            for command in bots[i].think(game: game) {
                botSequence += 1
                game.schedule(ScheduledCommand(tick: game.tick + game.rules.inputDelayTicks, player: bots[i].player,
                                               sequence: botSequence, command: command))
            }
        }
        game.step()
        let done = game.tick - 1
        if done % 50 == 0 {
            history.removeAll { $0.tick < done - Self.historyTicks }
        }
        if done % hashInterval == 0 && status == .running {
            let value = game.checksum()
            localHashes[done] = value
            localHashes = localHashes.filter { $0.key > done - 50 * hashInterval }
            pendingHashes.append(NetHash(tick: done, value: value))
            for player in remoteHashes.keys { compareHash(done, with: player) }
        }
        return true
    }


    // MARK: - Internal

    func attach(_ newLinks: [Int: Transport]) {
        links = newLinks
        for (player, transport) in newLinks {
            transport.onReceive = { [weak self] data in self?.receive(data, from: player) }
            transport.onClose = { [weak self] in self?.linkClosed(player) }
        }
    }

    /// Host: to all guests still in; guest: to the host.
    func broadcast(_ message: NetMessage, except: Int? = nil) {
        let data = message.encoded()
        for (player, transport) in links where player != except && !gone.contains(player) {
            send(data, over: transport)
        }
    }

    /// Sends our own commands up to and including `tick` in one bundle (also when there are none), with the
    /// checksums since the last bundle, the answers to pings and, every few seconds, an own ping.
    func flush(upTo tick: Int) {
        guard status == .running, tick > lastSentTick else { return }
        var bundle = NetBundle(player: localPlayer, upTo: tick)
        for t in (lastSentTick + 1)...tick {
            let commands = outgoing.removeValue(forKey: t) ?? []
            history.append(NetPacket(player: localPlayer, tick: t, commands: commands))
            bundle.commands += commands
        }
        lastSentTick = tick
        let now = clock()
        if !pendingHashes.isEmpty {
            bundle.hashes = pendingHashes
            pendingHashes = []
        }
        meter.stamp(&bundle, now: now)
        broadcast(.inputs(bundle))
    }

    /// Ping and pong of a bundle from the device at the other end of `link` (not forwarded ones).
    private func measure(_ bundle: NetBundle, from link: Int) {
        if meter.measure(bundle, from: link, localPlayer: localPlayer, now: clock()) { updateInputDelay() }
    }

    /// Input delay from the largest round trip to a device still connected.
    private func updateInputDelay() {
        roundTripMilliseconds = meter.worst { links[$0] != nil && !gone.contains($0) }
        inputDelay = RoundTripMeter.inputDelay(roundTrip: roundTripMilliseconds, relayed: setup.humans.count > 2,
                                               bundleTicks: bundleTicks, rules: game.rules, maxDelay: Self.maxInputDelay)
    }

    private func send(_ data: Data, over transport: Transport) {
        messagesSent += 1
        bytesSent += data.count
        transport.send(data)
    }

    private func receive(_ data: Data, from link: Int) {
        messagesReceived += 1
        bytesReceived += data.count
        guard status == .running, migration == nil, let message = NetMessage.decode(data) else { return }
        switch message {
        case let .inputs(bundle):
            let player = bundle.player
            if isHost {
                guard player == link, !gone.contains(link) else { return }
                accept(bundle.commands, of: player, upTo: bundle.upTo)
                // Forward to the other guests (they are connected only to the host).
                for (other, transport) in links where other != link && !gone.contains(other) {
                    send(data, over: transport)
                }
            } else {
                guard !gone.contains(player) else { return }
                accept(bundle.commands, of: player, upTo: bundle.upTo)
            }
            // Checksums and round trip only from the device at the other end (forwarded bundles carry those
            // of another guest).
            guard player == link else { return }
            for hash in bundle.hashes ?? [] {
                remoteHashes[link, default: [:]][hash.tick] = hash.value
                compareHash(hash.tick, with: link)
            }
            measure(bundle, from: link)
        case let .pause(player, on):
            if isHost { hostReceivedPause(from: link, on: on) } else { guestReceivedPause(of: player, on: on) }
        case let .pauseExpired(player):
            guard !isHost else { return }
            if player == localPlayer { outForPause() } else { pauseExpired(of: player) }
        case let .dropped(player):
            guard !isHost else { return }
            dropped(player)
        case let .desynced(tick):
            setStatus(.desynced(tick: tick))
        case .leave:
            onLog?("net: player \(link) left")
            if isHost { drop(link, explicit: true) } else { hostGone(explicit: true) }
        case let .rematch(player):
            receivedRematch(player, from: link)
        case let .welcome(setup, player):
            receivedRematchWelcome(setup, player: player, from: link)
        case .hello, .lobby, .reject, .resync, .resume:
            break
        }
    }

    /// The commands of another person up to and including `upTo`; each tick counts once (a handover may
    /// bring a packet again). Ticks without commands are empty.
    func accept(_ commands: [ScheduledCommand], of player: Int, upTo: Int) {
        guard let ready = readyTick[player], upTo > ready, upTo - ready <= Self.maxBundleSpan else { return }
        readyTick[player] = upTo
        let valid = commands.filter { $0.tick > ready && $0.tick <= upTo }
        for t in (ready + 1)...upTo {
            history.append(NetPacket(player: player, tick: t, commands: valid.filter { $0.tick == t }))
        }
        // Only the host may put another player's command into its bundles: the surrender of a player who is out.
        // From a guest it is ignored (a modified app could throw the others out with it).
        for c in valid where c.tick >= game.tick
                && (c.player == player || (c.command == .surrender && player == hostPlayer))
                && game.players.indices.contains(c.player) {
            game.schedule(c)
        }
    }

    private func linkClosed(_ player: Int) {
        onLog?("net: connection to player \(player) closed")
        if isHost { drop(player, explicit: false) } else { hostGone(explicit: false) }
    }

    private func compareHash(_ tick: Int, with player: Int) {
        guard let mine = localHashes[tick], let theirs = remoteHashes[player]?[tick] else { return }
        remoteHashes[player]?[tick] = nil
        guard mine != theirs else { return }
        if isHost && game.players[player].isDead {
            // A player who is out and only watches has fallen out of step (e.g. after a handover): only
            // this device leaves, the game is not affected.
            return drop(player, explicit: true)
        }
        if isHost { broadcast(.desynced(tick: tick)) }
        setStatus(.desynced(tick: tick))
    }


    func closeLinks() {
        for transport in links.values {
            transport.onReceive = nil
            transport.onClose = nil
            transport.close()
        }
        links = [:]
    }

    func setStatus(_ new: Status) {
        guard status != new else { return }
        status = new
        onStatusChange?(new)
    }
}
