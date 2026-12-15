import Foundation

/// Measures the round trip to each connected device with a ping and pong inside the bundles, and turns
/// the worst one into an input delay.
///
/// A device puts its clock (`ping`) into a bundle every few seconds. The receiver sends the value back in its
/// next bundle (`pongs`), plus the time it held it, so the sender gets the round trip from its own clock alone.
struct RoundTripMeter {
    /// A ping every this many seconds (inside a bundle).
    static let pingInterval: TimeInterval = 2
    /// Round trips remembered per connection; the largest of them counts.
    static let samples = 5
    /// Milliseconds of a plausible clock (about 35,000 years either way).
    static let clockLimit = 1 << 50

    /// Round trips in milliseconds by connection (the last few).
    private var roundTrips: [Int: [Int]] = [:]
    /// Pings to answer in the next bundle: value and arrival, by player.
    private var echoes: [Int: (value: Int, at: Date)] = [:]
    private var lastPing: Date?

    /// Adds the answers to the pings received and, every few seconds, an own ping to an outgoing bundle.
    mutating func stamp(_ bundle: inout NetBundle, now: Date) {
        if !echoes.isEmpty {
            bundle.pongs = echoes.mapValues { $0.value + Self.milliseconds(now.timeIntervalSince($0.at)) }
            echoes = [:]
        }
        if lastPing.map({ now.timeIntervalSince($0) >= Self.pingInterval || now < $0 }) ?? true {
            bundle.ping = Self.milliseconds(now.timeIntervalSinceReferenceDate)
            lastPing = now
        }
    }

    /// Ping and pong of a bundle from the device at the other end of `link` (not forwarded ones).
    /// - Returns: whether a new round trip was measured.
    mutating func measure(_ bundle: NetBundle, from link: Int, localPlayer: Int, now: Date) -> Bool {
        // Values from another device: a ping far outside any clock is not answered (it could overflow),
        // only plausible round trips count (0 to 30 s).
        if let ping = bundle.ping, (-Self.clockLimit...Self.clockLimit).contains(ping) { echoes[link] = (ping, now) }
        guard let pong = bundle.pongs?[localPlayer] else { return false }
        let (rtt, overflow) = Self.milliseconds(now.timeIntervalSinceReferenceDate).subtractingReportingOverflow(pong)
        guard !overflow, (0...30_000).contains(rtt) else { return false }
        roundTrips[link, default: []].append(rtt)
        roundTrips[link] = Array(roundTrips[link]!.suffix(Self.samples))
        return true
    }

    /// The largest round trip in milliseconds to a connection for which `counts` holds (nil: none measured).
    func worst(where counts: (Int) -> Bool) -> Int? {
        roundTrips.filter { counts($0.key) }.values.compactMap { $0.max() }.max()
    }

    /// Input delay in ticks for a round trip: bundle interval + the way to the others + 1 tick of reserve,
    /// at least the delay of the rules and at most `maxDelay` (unless the bundle interval needs more).
    /// - Parameter relayed: more than two people – a command of a guest goes via the host to the other guests,
    ///   two ways, about a whole round trip. With two people the way is half the round trip.
    static func inputDelay(roundTrip: Int?, relayed: Bool, bundleTicks: Int, rules: Rules, maxDelay: Int) -> Int {
        let tickMs = max(1, rules.tickMilliseconds)
        let way = relayed ? (roundTrip ?? 0) : (roundTrip ?? 0) / 2
        let latency = (way + tickMs - 1) / tickMs
        return min(max(maxDelay, bundleTicks + 1), max(rules.inputDelayTicks, bundleTicks + 1 + latency + 1))
    }

    static func milliseconds(_ seconds: TimeInterval) -> Int {
        guard seconds.isFinite, abs(seconds) < 1e12 else { return 0 }
        return Int((seconds * 1000).rounded())
    }
}
