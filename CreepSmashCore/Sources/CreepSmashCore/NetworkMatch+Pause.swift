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

    /// Pauses the game for everyone. Ignored while another player's pause lasts and for players who
    /// are out. Pausing again during the own countdown keeps the time already paused (the limit is not reset).
    public func pauseGame() {
        guard status == .running, migration == nil, !game.isFinished, !game.players[localPlayer].isDead else { return }
        if let current = pause {
            guard current.player == localPlayer, current.phase != .paused else { return }
        }
        pause = Pause.paused(pause, by: localPlayer, at: clock())
        broadcast(.pause(player: localPlayer, on: true))
    }

    /// Ends the own pause: after the countdown everyone goes on.
    public func resumeGame() {
        guard status == .running, let resumed = pause?.resumed(by: localPlayer, at: clock()) else { return }
        pause = resumed
        broadcast(.pause(player: localPlayer, on: false))
    }

    /// To be called regularly (every frame): ends the countdown, enforces the pause limit (host) and
    /// the time limits of a handover.
    public func updatePause() {
        // A countdown always ends, whatever else is going on: the game must never stand still at "3".
        if let current = pause, case .countdown = current.phase {
            pause = current.ticking(at: clock())
            if pause == nil { onLog?("countdown over") }
        }
        guard status == .running else { return }
        if let migration {
            return updateHandover(migration)
        }
        guard let current = pause else { return }
        let now = clock()
        if case .countdown = current.phase { return }
        if isHost {
            if current.isOverLimit(at: now) { expirePause(of: current.player) }
        } else if current.player == hostPlayer && current.isOverLimit(at: now, grace: 10) {
            hostGone(explicit: false)                       // the host does not answer any more
        }
    }



    /// Host: a guest pressed pause or continue. The host decides whose pause counts.
    func hostReceivedPause(from player: Int, on: Bool) {
        onLog?("pause \(on ? "on" : "off") from p\(player)")
        guard !gone.contains(player) else { return }
        let now = clock()
        if on {
            if let current = pause, current.player != player, current.phase == .paused {
                // Another pause came first (with two pauses at the same moment: the host's): tell the guest.
                links[player]?.send(NetMessage.pause(player: current.player, on: true).encoded())
                return
            }
            pause = Pause.paused(pause, by: player, at: now)
            broadcast(.pause(player: player, on: true), except: player)
        } else {
            guard let resumed = pause?.resumed(by: player, at: now) else { return }
            pause = resumed
            broadcast(.pause(player: player, on: false), except: player)
        }
    }

    /// Guest: the host reports a pause (it may replace our own one if another one came first).
    func guestReceivedPause(of player: Int, on: Bool) {
        onLog?("pause \(on ? "on" : "off") of p\(player) from the host")
        if on {
            pause = Pause.paused(pause, by: player, at: clock())
        } else if let resumed = pause?.resumed(by: player, at: clock()) {
            pause = resumed
        }
    }

    /// Host: a pause lasted too long. The player who paused is out; the others go on after the countdown.
    private func expirePause(of player: Int) {
        guard pause != nil else { return }
        pause = Pause.expired(pause, of: player, at: clock())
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
        pause = Pause.expired(pause, of: player, at: clock())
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

// MARK: - The pause as a state machine

/// The states of a pause and its transitions, as pure functions of the current pause and the time.
/// `nil` is "running"; a pause is `paused` (waiting for its player) or in its `countdown`:
///
///     running   ──paused──────────────▶ paused
///     paused    ──resumed─────────────▶ countdown (1 s after a short pause, otherwise 3 s)
///     paused    ──expired─────────────▶ countdown (the player who paused is out)
///     countdown ──paused (same player)▶ paused    (the time already paused counts on)
///     countdown ──ticking, time up────▶ running
///
/// Who may trigger which transition (the host decides whose pause counts, players who are out cannot
/// pause) is decided by `NetworkMatch`; these functions only compute the next state.
extension NetworkMatch.Pause {
    public enum Phase: Equatable, Sendable {
        /// Waiting for the player who paused.
        case paused
        /// The game goes on at the given moment.
        case countdown(until: Date)
    }

    public var phase: Phase { resumesAt.map { .countdown(until: $0) } ?? .paused }

    /// `player` pauses. During the countdown of the player's own pause it is the same pause again (the
    /// time already paused counts, the limit is not reset); otherwise a new pause starts.
    static func paused(_ current: Self?, by player: Int, at now: Date) -> Self {
        if var current, current.player == player {
            current.resumesAt = nil
            return current
        }
        return Self(player: player, since: now)
    }

    /// `player` continues: the countdown starts, 1 s after a short pause, otherwise 3 s. nil if this is
    /// not the player's pause or its countdown already runs.
    func resumed(by player: Int, at now: Date) -> Self? {
        guard self.player == player, phase == .paused else { return nil }
        let short = now.timeIntervalSince(since) < NetworkMatch.shortPause
        var next = self
        next.resumesAt = now.addingTimeInterval(short ? NetworkMatch.shortCountdown : NetworkMatch.resumeCountdown)
        return next
    }

    /// The pause of `player` lasted too long: the player is out, the others go on after the countdown.
    static func expired(_ current: Self?, of player: Int, at now: Date) -> Self {
        Self(player: player, since: current?.since ?? now, resumesAt: now.addingTimeInterval(NetworkMatch.resumeCountdown))
    }

    /// After a handover the new host's countdown runs, so that all devices start again together.
    static func handedOver(to host: Int, at now: Date) -> Self {
        Self(player: host, since: now, resumesAt: now.addingTimeInterval(NetworkMatch.resumeCountdown))
    }

    /// The pause at `now`: nil (running) once the countdown is over.
    func ticking(at now: Date) -> Self? {
        if case let .countdown(until) = phase, now >= until { return nil }
        return self
    }

    /// Paused (not counting down) for at least `pauseLimit` + `grace` seconds.
    func isOverLimit(at now: Date, grace: TimeInterval = 0) -> Bool {
        phase == .paused && now.timeIntervalSince(since) >= NetworkMatch.pauseLimit + grace
    }
}
