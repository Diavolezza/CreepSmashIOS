import Foundation

// NetworkMatch: rematch after the end, over the same connections.

extension NetworkMatch {

    /// People still in the round (connected, not left) – the players of a rematch besides the computers.
    private var presentHumans: [Int] {
        setup.humans.filter { $0 == localPlayer || (!gone.contains($0) && remoteHumans.contains($0)) }
    }

    /// People of this round who have left it (they are not in a rematch).
    public var absentHumans: [Int] {
        setup.humans.filter { $0 != localPlayer && !presentHumans.contains($0) }
    }

    /// A rematch is possible: the game is over for this player (finished, or out while computers play on)
    /// and at least one other person is still there. It starts once all of them want it – so only when
    /// the game is over for every person; computers that are still playing do not hold it up.
    public var canRematch: Bool {
        status == .running && migration == nil && (game.isFinished || game.players[localPlayer].isDead)
            && presentHumans.count >= 2
    }

    /// The own wish for a rematch; the host starts it once everybody still there wants it.
    public func requestRematch() {
        guard canRematch, !rematchVotes.contains(localPlayer) else { return }
        rematchVotes.insert(localPlayer)
        onRematchVotes?()
        broadcast(.rematch(player: localPlayer))
        if isHost { startRematchIfAgreed() }
    }

    func receivedRematch(_ player: Int, from link: Int) {
        guard setup.humans.contains(player), !gone.contains(player) else { return }
        if isHost {
            guard player == link else { return }
            rematchVotes.insert(player)
            broadcast(.rematch(player: player), except: link)
            onRematchVotes?()
            startRematchIfAgreed()
        } else {
            rematchVotes.insert(player)
            onRematchVotes?()
        }
    }

    /// Host: everybody still there wants a rematch – the new game: the host becomes player 0, the others follow
    /// in their old order (people who left are not in it any more), same map, rules and computers, new seed.
    private func startRematchIfAgreed() {
        let humans = presentHumans
        guard isHost, canRematch, Set(humans).isSubset(of: rematchVotes) else { return }
        let order = [localPlayer] + setup.names.indices.filter { $0 != localPlayer && (setup.computers[$0] != nil || humans.contains($0)) }
        let next = MatchSetup(mapID: setup.mapID, mapText: setup.mapText, rules: setup.rules, names: order.map { setup.names[$0] },
                              computers: order.map { setup.computers[$0] }, seed: .random(in: .min ... .max), code: setup.code)
        var newLinks: [Int: Transport] = [:]
        for (index, old) in order.enumerated() where old != localPlayer {
            guard setup.computers[old] == nil, let transport = links[old] else { continue }
            transport.send(NetMessage.welcome(next, player: index).encoded())
            newLinks[index] = transport
        }
        handOverLinks()
        guard let match = NetworkMatch(setup: next, localPlayer: 0, links: newLinks) else { return }
        match.clock = clock
        onRematch?(match)
    }

    /// Guest: the host sends the rematch.
    func receivedRematchWelcome(_ setup: MatchSetup, player: Int, from link: Int) {
        guard !isHost, link == hostPlayer, game.isFinished || game.players[localPlayer].isDead,
              let transport = links[link] else { return }
        handOverLinks()
        guard let match = NetworkMatch(setup: setup, localPlayer: player, links: [0: transport]) else {
            transport.close()
            return setStatus(.hostGone)
        }
        match.clock = clock
        onRematch?(match)
    }

    /// The connections go on in the rematch: this match lets go of them without closing them.
    private func handOverLinks() {
        for transport in links.values {
            transport.onReceive = nil
            transport.onClose = nil
        }
        links = [:]
        status = .left
    }

}
