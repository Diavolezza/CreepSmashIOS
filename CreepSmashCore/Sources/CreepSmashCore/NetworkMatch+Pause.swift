import Foundation

// NetworkMatch: pausing (every player may pause; the host decides whose pause counts).

extension NetworkMatch {
    /// A pause. Only the player who paused can end it; then a countdown runs on all devices.
    public struct Pause: Equatable, Sendable {
        public let player: Int
        public let since: Date
        /// The game goes on at this moment (countdown running); nil while it is still paused.
        public internal(set) var resumesAt: Date?
    }

    /// If the player who paused does not continue within this time, the player is out.
    public static let pauseLimit: TimeInterval = 120
    /// Countdown before the game goes on after a pause (and after a handover).
    public static let resumeCountdown: TimeInterval = 3
    /// After a short pause (an app switch of a second or two) the countdown is short too.
    public static let shortPause: TimeInterval = 5
    public static let shortCountdown: TimeInterval = 1

    /// Countdown after a pause that began at `since`: 1 s after a short one, otherwise 3 s.
    private func countdown(after since: Date) -> TimeInterval {
        clock().timeIntervalSince(since) < Self.shortPause ? Self.shortCountdown : Self.resumeCountdown
    }

    /// Pauses the game for everyone. Ignored while another player's pause lasts and for players who
    /// are out. Pausing again during the own countdown keeps the time already paused (the limit is not reset).
    public func pauseGame() {
        guard status == .running, migration == nil, !game.isFinished, !game.players[localPlayer].isDead else { return }
        if let current = pause {
            guard current.player == localPlayer, current.resumesAt != nil else { return }
            pause?.resumesAt = nil
        } else {
            pause = Pause(player: localPlayer, since: clock())
        }
        broadcast(.pause(player: localPlayer, on: true))
    }

    /// Ends the own pause: after the countdown everyone goes on.
    public func resumeGame() {
        guard status == .running, let current = pause, current.player == localPlayer, current.resumesAt == nil else { return }
        pause?.resumesAt = clock().addingTimeInterval(countdown(after: current.since))
        broadcast(.pause(player: localPlayer, on: false))
    }

    /// To be called regularly (every frame): ends the countdown, enforces the pause limit (host) and
    /// the time limits of a handover.
    public func updatePause() {
        guard status == .running else { return }
        if let migration {
            return updateHandover(migration)
        }
        guard let current = pause else { return }
        if let at = current.resumesAt {
            if clock() >= at { pause = nil }
            return
        }
        let paused = clock().timeIntervalSince(current.since)
        if isHost {
            if paused >= Self.pauseLimit { expirePause(of: current.player) }
        } else if current.player == hostPlayer && paused >= Self.pauseLimit + 10 {
            hostGone(explicit: false)                       // the host does not answer any more
        }
    }



    /// Host: a guest pressed pause or continue. The host decides whose pause counts.
    func hostReceivedPause(from player: Int, on: Bool) {
        guard !gone.contains(player) else { return }
        let now = clock()
        if on {
            if let current = pause, current.player != player, current.resumesAt == nil {
                // Another pause came first (with two pauses at the same moment: the host's): tell the guest.
                links[player]?.send(NetMessage.pause(player: current.player, on: true).encoded())
                return
            }
            if let current = pause, current.player == player {
                pause?.resumesAt = nil
            } else {
                pause = Pause(player: player, since: now)
            }
            broadcast(.pause(player: player, on: true), except: player)
        } else {
            guard let current = pause, current.player == player, current.resumesAt == nil else { return }
            pause?.resumesAt = now.addingTimeInterval(countdown(after: current.since))
            broadcast(.pause(player: player, on: false), except: player)
        }
    }

    /// Guest: the host reports a pause (it may replace our own one if another one came first).
    func guestReceivedPause(of player: Int, on: Bool) {
        if on {
            if let current = pause, current.player == player {
                pause?.resumesAt = nil                      // paused again during the countdown
            } else {
                pause = Pause(player: player, since: clock())
            }
        } else if let current = pause, current.player == player, current.resumesAt == nil {
            pause?.resumesAt = clock().addingTimeInterval(countdown(after: current.since))
        }
    }

    /// Host: a pause lasted too long. The player who paused is out; the others go on after the countdown.
    private func expirePause(of player: Int) {
        guard let current = pause else { return }
        let now = clock()
        pause = Pause(player: player, since: current.since, resumesAt: now.addingTimeInterval(Self.resumeCountdown))
        broadcast(.pauseExpired(player: player))
        if player == localPlayer {
            if !game.isFinished && !game.players[localPlayer].isDead { issue(.surrender) }
        } else {
            // The guest closes the connection itself when it learns it (closing here could cut off the message).
            remove(player)
        }
        onEvent?(.pauseExpired(player))
    }

    /// Guest: another player's pause lasted too long; that player is out, the countdown runs.
    func pauseExpired(of player: Int) {
        let now = clock()
        pause = Pause(player: player, since: pause?.since ?? now, resumesAt: now.addingTimeInterval(Self.resumeCountdown))
        if player != hostPlayer { gone.insert(player) }
        onEvent?(.pauseExpired(player))
    }

    /// Guest: the own pause lasted too long. Out of the game; this device stops playing.
    func outForPause() {
        pause = nil
        abandonHandover()
        closeLinks()
        if !game.isFinished && !game.players[localPlayer].isDead {
            // Only here: the player is out, the game goes on on the other devices without this one.
            game.schedule(ScheduledCommand(tick: game.tick, player: localPlayer, sequence: .max, command: .surrender))
            game.step()
        }
        setStatus(.pauseExpired)
    }

}
