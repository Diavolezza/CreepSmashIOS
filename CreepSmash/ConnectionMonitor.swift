import Foundation
import QuartzCore
import CreepSmashCore

/// How the connection of an online game is doing, frame by frame: whom the game is waiting for, whether
/// the connection is slow (hint for the player), and in development builds a line per second for the
/// network log.
@MainActor
@Observable
final class ConnectionMonitor {
    /// The game has been waiting for other players for more than half a second.
    private(set) var isWaitingForOpponent = false
    /// Names of the players the game is waiting for.
    private(set) var waitingNames = ""
    /// The connection is slow – the game stalled noticeably in the last seconds, or the round trip is
    /// longer than the input delay can cover. Shown as a hint; goes away after 10 s without problems.
    private(set) var weakConnection = false

    @ObservationIgnored private let network: NetworkMatch
    @ObservationIgnored private var waitingSince: CFTimeInterval?
    @ObservationIgnored private var weakSecond: CFTimeInterval = 0
    @ObservationIgnored private var weakWaited: CFTimeInterval = 0
    @ObservationIgnored private var weakLastFrame: CFTimeInterval?
    @ObservationIgnored private var weakHistory: [CFTimeInterval] = []
    @ObservationIgnored private var weakLastSeen: CFTimeInterval = -.infinity
    // Diagnostics (NetLog, development builds only): per second the time spent waiting and how far ahead
    // (+) or behind (−) the packets of the others are, in ticks of 50 ms.
    @ObservationIgnored private var logSecond: CFTimeInterval = 0
    @ObservationIgnored private var logWaited: CFTimeInterval = 0
    @ObservationIgnored private var logLastFrame: CFTimeInterval?
    @ObservationIgnored private var logTraffic = (messages: 0, bytes: 0)

    init(network: NetworkMatch) {
        self.network = network
    }

    /// The game is not waiting any more (the round ended, the pause expired).
    func stopWaiting() {
        isWaitingForOpponent = false
    }

    /// One frame: the game waits for these players (empty: it went on). `name` gives their shown names.
    func note(waitingFor players: [Int], now: CFTimeInterval, name: (Int) -> String) {
        log(waiting: !players.isEmpty, now: now)
        noteSpeed(waiting: !players.isEmpty, now: now)
        if players.isEmpty {
            waitingSince = nil
            if isWaitingForOpponent { isWaitingForOpponent = false }
            return
        }
        if waitingSince == nil { waitingSince = now }
        let long = now - (waitingSince ?? now) > 0.5
        if long != isWaitingForOpponent { isWaitingForOpponent = long }
        let names = players.map(name).joined(separator: ", ")
        if names != waitingNames { waitingNames = names }
    }

    private func log(waiting: Bool, now: CFTimeInterval) {
        guard NetLog.enabled else { return }
        let game = network.game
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
    private func noteSpeed(waiting: Bool, now: CFTimeInterval) {
        if waiting, let last = weakLastFrame { weakWaited += min(0.25, now - last) }
        weakLastFrame = now
        guard now - weakSecond >= 1 else { return }
        weakSecond = now
        weakHistory = Array((weakHistory + [weakWaited]).suffix(5))
        weakWaited = 0
        let stalls = weakHistory.reduce(0, +) >= 0.3
        let slow = (network.roundTripMilliseconds ?? 0) > 600
        if stalls || slow { weakLastSeen = now }
        let weak = now - weakLastSeen < 10
        if weak != weakConnection { weakConnection = weak }
    }
}
