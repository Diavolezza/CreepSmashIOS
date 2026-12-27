import Foundation

// NetworkMatch: handover of the host role when the host is gone while other people still play.

extension NetworkMatch {
    /// Role of this device while the host role is handed over (the app connects the devices).
    public enum Handover: Equatable, Sendable {
        /// This device takes over: it must be reachable for the others, see `handoverGuest(_:)`.
        case host
        /// This device connects to the device of `player`, see `handoverConnected(_:)`.
        case guest(of: Int)
    }

    /// Handover: how long a guest tries to reach a candidate before it tries the next one.
    public static let handoverConnectTimeout: TimeInterval = 6
    /// Handover: how long the new host waits for the others.
    public static let handoverWaitTimeout: TimeInterval = 12
    /// Handover: how long a connected guest waits for the new host's answer.
    public static let handoverResumeTimeout: TimeInterval = 15

    /// A running handover.
    struct Migration {
        var oldHost: Int
        /// Possible new hosts in order; the first one is tried.
        var candidates: [Int]
        /// Start of the current role.
        var since: Date
        /// Guest: the connection to the new host.
        var link: Transport?
        /// New host: guests that have reported.
        var guests: [Int: (transport: Transport, resync: NetResync)] = [:]
        /// New host: connected, not reported yet.
        var pending: [ObjectIdentifier: Transport] = [:]

        // The roles of a handover as a state machine: the first candidate is the new host, every other
        // device a guest of it. A guest that cannot reach it (or gets no answer in time) drops it and
        // takes the role for the next candidate; with no candidate left the handover has failed.
        // The new host finishes when every other candidate has reported or its waiting time is up.

        /// This device's role: nil when no candidate is left.
        func role(of localPlayer: Int) -> Handover? {
            guard let first = candidates.first else { return nil }
            return first == localPlayer ? .host : .guest(of: first)
        }

        /// The candidate cannot be reached: the next one is tried.
        mutating func drop(_ candidate: Int) {
            candidates.removeAll { $0 == candidate }
        }

        /// New host: every other candidate has reported.
        func everyoneReported(besides localPlayer: Int) -> Bool {
            Set(guests.keys) == Set(candidates.filter { $0 != localPlayer })
        }

        /// The time this role may take: waiting for the guests (host), reaching the new host or, once
        /// connected, its answer (guest).
        static func timeLimit(of role: Handover, connected: Bool) -> TimeInterval {
            switch role {
            case .host: NetworkMatch.handoverWaitTimeout
            case .guest: connected ? NetworkMatch.handoverResumeTimeout : NetworkMatch.handoverConnectTimeout
            }
        }

        /// The role has taken longer than its time limit.
        func isOverTime(as role: Handover, at now: Date) -> Bool {
            now.timeIntervalSince(since) >= Self.timeLimit(of: role, connected: link != nil)
        }
    }

    /// Guest during a handover: the connection to the new host is established.
    public func handoverConnected(_ transport: Transport) {
        guard status == .running, var m = migration, case let .guest(host) = handover, m.link == nil else {
            return transport.close()
        }
        m.link = transport
        m.since = clock()
        migration = m
        transport.onReceive = { [weak self] data in self?.handoverMessage(data, from: host) }
        transport.onClose = { [weak self] in self?.handoverLost(host) }
        let resync = NetResync(player: localPlayer, nextTick: game.tick, packets: history)
        transport.send(NetMessage.resync(resync).encoded())
    }

    /// New host during a handover: another device has connected.
    public func handoverGuest(_ transport: Transport) {
        guard status == .running, migration != nil, handover == .host else { return transport.close() }
        let id = ObjectIdentifier(transport)
        migration?.pending[id] = transport
        transport.onReceive = { [weak self, weak transport] data in
            guard let self, let transport else { return }
            self.handoverResync(data, from: transport)
        }
        transport.onClose = { [weak self] in self?.migration?.pending[id] = nil }
    }



    /// The first candidate becomes the new host; the others connect to it.
    func nextHandoverRole() {
        guard var m = migration else { return }
        if let link = m.link {
            link.onReceive = nil
            link.onClose = nil
            link.close()
            m.link = nil
        }
        m.since = clock()
        migration = m
        guard let role = m.role(of: localPlayer) else { return handoverFailed() }
        handover = role
        onHandover?(role)
        if role == .host && m.candidates.count == 1 { finishHandover() }   // nobody else to wait for
    }

    func updateHandover(_ m: Migration) {
        guard let role = handover, m.isOverTime(as: role, at: clock()) else { return }
        switch role {
        case .host: finishHandover()
        case let .guest(host): handoverLost(host)
        }
    }

    /// Guest: the candidate cannot be reached (or did not answer): try the next one.
    private func handoverLost(_ candidate: Int) {
        guard migration != nil else { return }
        migration?.drop(candidate)
        nextHandoverRole()
    }

    /// Guest: the new host answers.
    private func handoverMessage(_ data: Data, from host: Int) {
        guard let m = migration, let link = m.link, handover == .guest(of: host) else { return }
        switch NetMessage.decode(data) {
        case let .resume(packets, ended):
            completeHandover(host: host, links: [host: link], packets: packets, ended: ended)
        case .reject:
            handoverLost(host)
        default:
            break
        }
    }

    /// New host: a device reports its state.
    private func handoverResync(_ data: Data, from transport: Transport) {
        guard var m = migration, handover == .host, case let .resync(resync) = NetMessage.decode(data) else { return }
        m.pending[ObjectIdentifier(transport)] = nil
        let player = resync.player
        guard player != localPlayer, m.candidates.contains(player), m.guests[player] == nil else {
            migration = m
            transport.onReceive = nil
            transport.onClose = nil
            transport.send(NetMessage.reject(reason: LobbyFailure.closed.rawValue).encoded())
            return transport.close()
        }
        transport.onReceive = nil
        transport.onClose = { [weak self] in self?.migration?.guests[player] = nil }
        m.guests[player] = (transport, resync)
        migration = m
        if m.everyoneReported(besides: localPlayer) { finishHandover() }
    }

    /// New host: everybody is there (or the time is up). Puts together the last packets of all devices
    /// and determines when the players who did not come along drop out.
    private func finishHandover() {
        guard let m = migration, handover == .host else { return }
        for transport in m.pending.values {
            transport.onReceive = nil
            transport.onClose = nil
            transport.close()
        }
        // Alone: we cannot tell whether the others are gone or only we are cut off.
        guard !m.guests.isEmpty else { return handoverFailed() }
        let (packets, ended) = Self.resumption(own: history, ownTick: game.tick, resyncs: m.guests.values.map { $0.resync },
                                               humans: setup.humans, continuing: Set([localPlayer] + m.guests.keys))
        let message = NetMessage.resume(packets: packets, ended: ended).encoded()
        var newLinks: [Int: Transport] = [:]
        for (player, guest) in m.guests {
            newLinks[player] = guest.transport
            guest.transport.send(message)
        }
        completeHandover(host: localPlayer, links: newLinks, packets: packets, ended: ended)
    }

    /// New host: from its own packets and those the guests reported, the packets every device needs to reach
    /// the same state (from the earliest tick any device is at), and when each player who did not come along
    /// drops out: after the last tick of which any device has a packet, and not before a tick some device has
    /// already computed.
    static func resumption(own: [NetPacket], ownTick: Int, resyncs: [NetResync], humans: [Int],
                           continuing: Set<Int>) -> (packets: [NetPacket], ended: [NetEnd]) {
        var known: [Int: [Int: [ScheduledCommand]]] = [:]
        for packet in own + resyncs.flatMap(\.packets) {
            known[packet.player, default: [:]][packet.tick] = packet.commands
        }
        let ticks = [ownTick] + resyncs.map(\.nextTick)
        let firstTick = ticks.min()!, lastTick = ticks.max()!
        let ended = humans.filter { !continuing.contains($0) }.map { player in
            NetEnd(player: player, tick: max((known[player]?.keys.max() ?? -1) + 1, lastTick))
        }
        let packets = known.flatMap { player, byTick in
            byTick.filter { $0.key >= firstTick }.map { NetPacket(player: player, tick: $0.key, commands: $0.value) }
        }.sorted { ($0.tick, $0.player) < ($1.tick, $1.player) }
        return (packets, ended)
    }

    /// All devices: continue with the new host from the same state.
    private func completeHandover(host: Int, links newLinks: [Int: Transport], packets: [NetPacket], ended: [NetEnd]) {
        migration = nil
        attach(newLinks)
        // Before the host changes: the old host's last packets may contain the surrender of another player.
        for packet in packets where packet.player != localPlayer {
            accept(packet.commands, of: packet.player, upTo: packet.tick)
        }
        hostPlayer = host
        var left: [Int] = []
        // From the new host: only players of this game count.
        for end in ended where setup.names.indices.contains(end.player) && end.player != localPlayer {
            if !gone.contains(end.player) { left.append(end.player) }
            gone.insert(end.player)
            if !game.isFinished && end.tick >= game.tick {
                game.schedule(ScheduledCommand(tick: end.tick, player: end.player, sequence: .max, command: .surrender))
            }
        }
        remoteHashes = [:]
        pause = Pause.handedOver(to: host, at: clock())
        handover = nil
        onHandover?(nil)
        for player in left { onEvent?(.playerLeft(player)) }
        onEvent?(.newHost(host))
    }

    private func handoverFailed() {
        abandonHandover()
        closeLinks()
        setStatus(.hostGone)
    }

    /// Ends a running handover without result (closes its connections).
    func abandonHandover() {
        guard let m = migration else { return }
        migration = nil
        for transport in [m.link].compactMap({ $0 }) + m.guests.values.map({ $0.transport }) + Array(m.pending.values) {
            transport.onReceive = nil
            transport.onClose = nil
            transport.close()
        }
        if handover != nil {
            handover = nil
            onHandover?(nil)
        }
    }

}
