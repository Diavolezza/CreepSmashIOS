import Foundation

// NetworkMatch: players leaving, connections lost, the host gone.

extension NetworkMatch {
    /// Gives up and disconnects. If the host leaves, the others hand over the host role.
    public func leave() {
        guard status == .running, migration == nil else {
            abandonHandover()
            closeLinks()
            if status == .running { status = .left }
            return
        }
        if !game.isFinished && !game.players[localPlayer].isDead {
            let tick = nextCommandTick
            issue(.surrender)
            flush(upTo: tick)
        }
        broadcast(.leave)
        closeLinks()
        status = .left
    }


    /// Host: a guest has left (`explicit`) or lost the connection.
    func drop(_ player: Int, explicit: Bool) {
        guard status == .running, !gone.contains(player) else { return }
        if !explicit && isLastOpponent(player) { return lostConnection() }
        if let transport = links.removeValue(forKey: player) {
            transport.onReceive = nil
            transport.onClose = nil
            transport.close()
        }
        remove(player)
        if pause?.player == player { pause = nil }
        broadcast(.dropped(player: player))
        onEvent?(.playerLeft(player))
    }

    /// Host: nobody waits for `player` any more; the player surrenders in the next own packet, so
    /// that every device lets the player drop out in the same tick.
    func remove(_ player: Int) {
        gone.insert(player)
        guard !game.isFinished, !game.players[player].isDead else { return }
        // All packets of the player that arrived here have been forwarded already; later ticks count as empty.
        let tick = max(nextCommandTick, (readyTick[player] ?? 0) + 1)
        let surrender = ScheduledCommand(tick: tick, player: player, sequence: .max, command: .surrender)
        game.schedule(surrender)
        outgoing[tick, default: []].append(surrender)
    }

    /// Guest: the host reports that another guest is out.
    func dropped(_ player: Int) {
        gone.insert(player)
        if pause?.player == player { pause = nil }
        onEvent?(.playerLeft(player))
    }

    /// Whether `player` is the last other person still in the game: losing the connection to them leaves
    /// nobody who could confirm a win.
    private func isLastOpponent(_ player: Int) -> Bool {
        guard !game.isFinished, !game.players[player].isDead else { return false }
        return !remoteHumans.contains { $0 != player && !gone.contains($0) && !game.players[$0].isDead }
    }

    /// The connection to the last opponent dropped without a goodbye: the game stands still until the app
    /// decides who is to blame (otherwise both sides would count the other one's surrender and both win).
    /// Exception: the opponent had paused (their app went to the background, where iOS soon closes the
    /// connections). It is them who left; the game goes on here. They see their own pause and get no result.
    private func lostConnection() {
        let pausedByOpponent = pause.map { $0.player != localPlayer } ?? false
        pause = nil
        closeLinks()
        if pausedByOpponent {
            onLog?("connection lost during the opponent's pause: the game goes on here")
            return goOnWithoutOpponents()
        }
        setStatus(.connectionLost)
    }

    /// After `connectionLost`, when this device is online: the others lost their network or stopped the app.
    /// They give up; the game goes on here (to the end, or against the computers).
    public func opponentsGone() {
        guard status == .connectionLost else { return }
        goOnWithoutOpponents()
    }

    private func goOnWithoutOpponents() {
        guard !game.isFinished else { return }
        let others = remoteHumans.filter { !gone.contains($0) && !game.players[$0].isDead }
        for player in others {
            gone.insert(player)
            let tick = max(game.tick, (readyTick[player] ?? 0) + 1)
            game.schedule(ScheduledCommand(tick: tick, player: player, sequence: .max, command: .surrender))
        }
        setStatus(.running)
        for player in others { onEvent?(.playerLeft(player)) }
    }

    /// Guest: the connection to the host is gone (host left – `explicit` –, crashed, or the network dropped).
    func hostGone(explicit: Bool) {
        guard status == .running, migration == nil else { return }
        closeLinks()
        let now = clock()
        // Back from a pause that was too long (the app was in the background, the connection has dropped
        // meanwhile): it is not the others who have lost, but we.
        if let current = pause, current.player == localPlayer, current.isOverLimit(at: now) {
            return outForPause()
        }
        guard !game.isFinished else { return }
        let host = hostPlayer
        let others = remoteHumans.filter { $0 != host && !gone.contains($0) && !game.players[$0].isDead }
        if !others.isEmpty {
            pause = nil
            // Without a code the devices cannot find each other again.
            guard !setup.code.isEmpty else { return setStatus(.hostGone) }
            let candidates = setup.humans.filter { $0 != host && !gone.contains($0) }
            migration = Migration(oldHost: host, candidates: candidates, since: now)
            return nextHandoverRole()
        }
        // Only the host was left besides us and the computers.
        let hostPauseExpired = pause.map {
            $0.player == host && $0.isOverLimit(at: now, grace: -5)
        } ?? false
        // Lost without a goodbye: nobody wins. Otherwise the host gives up, the game goes on here.
        if !explicit && !hostPauseExpired && !game.players[host].isDead { return lostConnection() }
        pause = nil
        gone.insert(host)
        if !game.players[host].isDead {
            let tick = max(game.tick, (readyTick[host] ?? 0) + 1)
            game.schedule(ScheduledCommand(tick: tick, player: host, sequence: .max, command: .surrender))
        }
        onEvent?(hostPauseExpired ? .pauseExpired(host) : .playerLeft(host))
    }

}
