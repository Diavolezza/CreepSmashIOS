import Foundation

// Messages and data types of network play (see NetworkMatch.swift for the method).

/// Connection to another device, e.g. TCP on the local network or Game Center.
/// Must deliver messages completely, in order and without loss.
public protocol Transport: AnyObject {
    func send(_ data: Data)
    /// Called for every received message.
    var onReceive: ((Data) -> Void)? { get set }
    /// Called when the connection drops (not after our own `close()`).
    var onClose: (() -> Void)? { get set }
    func close()
}

/// A place in the lobby of a network game.
public enum Seat: Codable, Equatable, Sendable {
    case open
    case human(name: String)
    case computer(Bot.Level)
}

/// What the guests see of the lobby while they wait for the start.
public struct LobbyInfo: Codable, Equatable, Sendable {
    public var mapID: String
    /// The canonical text of an own map ("u:" id), so the guests can show it; nil for a built-in map.
    public var mapText: String?
    /// Index 0 is the host.
    public var seats: [Seat]
    /// The receiver's seat.
    public var you: Int

    public init(mapID: String, mapText: String? = nil, seats: [Seat], you: Int) {
        self.mapID = mapID
        self.mapText = mapText
        self.seats = seats
        self.you = you
    }
}

/// What all devices agree on before the start. The host (player 0) decides it.
public struct MatchSetup: Codable, Equatable, Sendable {
    public var mapID: String
    /// The canonical text of an own map ("u:" id): the map travels with the round. Nil for a built-in map.
    public var mapText: String?
    public var rules: Rules
    /// Index = player number; 0 is the host.
    public var names: [String]
    /// Per player: the level of the computer that plays this place, nil for a person.
    public var computers: [Bot.Level?]
    /// Seed of the computers' playing styles.
    public var seed: UInt64
    /// Code of the round; the devices find each other by it for a handover. Empty: no handover (quick game).
    public var code: String

    /// Names come from other devices: at most this many characters, no line breaks.
    public static let maxNameLength = 24
    public static func cleanName(_ name: String) -> String {
        String(name.filter { !$0.isNewline }.prefix(maxNameLength))
    }

    public init(mapID: String, mapText: String? = nil, rules: Rules = .standard, names: [String],
                computers: [Bot.Level?]? = nil, seed: UInt64 = 0, code: String = "") {
        self.mapID = mapID
        self.mapText = mapText
        self.rules = rules
        self.names = names
        self.computers = computers ?? Array(repeating: nil, count: names.count)
        self.seed = seed
        self.code = code
    }

    /// Players played by people.
    public var humans: [Int] { names.indices.filter { computers[$0] == nil } }
}

/// The commands of one player for one tick, as sent.
public struct NetPacket: Codable, Equatable, Sendable {
    public var player: Int
    public var tick: Int
    public var commands: [ScheduledCommand]

    public init(player: Int, tick: Int, commands: [ScheduledCommand]) {
        self.player = player
        self.tick = tick
        self.commands = commands
    }
}

/// Checksum of the sender's state after computing `tick`.
public struct NetHash: Codable, Equatable, Sendable {
    public var tick: Int
    public var value: UInt64

    public init(tick: Int, value: UInt64) {
        self.tick = tick
        self.value = value
    }

    enum CodingKeys: String, CodingKey { case tick = "t", value = "v" }
}

/// What a device sends every few ticks: its commands up to and including `upTo` (usually none – then the
/// receiver knows that these ticks are empty), plus checksums and the round-trip measurement.
/// Short keys and no empty fields: this is by far the most frequent message.
public struct NetBundle: Codable, Equatable, Sendable {
    public var player: Int
    /// The sender's commands are complete up to and including this tick.
    public var upTo: Int
    /// Commands for the ticks after the previous bundle up to `upTo`, each with its tick.
    public var commands: [ScheduledCommand]
    /// Checksums computed since the previous bundle.
    public var hashes: [NetHash]?
    /// The sender's clock in milliseconds; the receiver sends it back in `pongs`.
    public var ping: Int?
    /// Answers to pings, by the player who sent the ping: their value plus the milliseconds it was held here.
    public var pongs: [Int: Int]?

    public init(player: Int, upTo: Int, commands: [ScheduledCommand] = [], hashes: [NetHash]? = nil,
                ping: Int? = nil, pongs: [Int: Int]? = nil) {
        self.player = player
        self.upTo = upTo
        self.commands = commands
        self.hashes = hashes
        self.ping = ping
        self.pongs = pongs
    }

    enum CodingKeys: String, CodingKey { case player = "p", upTo = "t", commands = "c", hashes = "h", ping = "i", pongs = "o" }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        player = try c.decode(Int.self, forKey: .player)
        upTo = try c.decode(Int.self, forKey: .upTo)
        commands = try c.decodeIfPresent([ScheduledCommand].self, forKey: .commands) ?? []
        hashes = try c.decodeIfPresent([NetHash].self, forKey: .hashes)
        ping = try c.decodeIfPresent(Int.self, forKey: .ping)
        pongs = try c.decodeIfPresent([Int: Int].self, forKey: .pongs)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(player, forKey: .player)
        try c.encode(upTo, forKey: .upTo)
        if !commands.isEmpty { try c.encode(commands, forKey: .commands) }
        try c.encodeIfPresent(hashes, forKey: .hashes)
        try c.encodeIfPresent(ping, forKey: .ping)
        try c.encodeIfPresent(pongs, forKey: .pongs)
    }
}

/// Handover: what a device brings to the new host.
public struct NetResync: Codable, Equatable, Sendable {
    public var player: Int
    /// The next tick this device computes.
    public var nextTick: Int
    /// The last packets this device has (its own and those of the others).
    public var packets: [NetPacket]
}

/// Handover: a player who did not come along drops out in this tick.
public struct NetEnd: Codable, Equatable, Sendable {
    public var player: Int
    public var tick: Int
}

/// Messages between the devices.
public enum NetMessage: Codable, Equatable, Sendable {
    /// Guest → host.
    case hello(protocolVersion: Int, name: String)
    /// Host → guest: the lobby has changed.
    case lobby(LobbyInfo)
    /// Host → guest: the game starts with these settings; the receiver is `player`.
    case welcome(MatchSetup, player: Int)
    /// Host → guest: rejected or lobby closed; `reason` is the raw value of a `LobbyFailure`.
    case reject(reason: String)
    /// Commands of one player up to a tick, with checksums and ping/pong. The host forwards the guests'
    /// bundles; its own may also contain the surrender of a guest who is out.
    case inputs(NetBundle)
    /// Pause of `player` on (applies to all) or off (`false`: countdown, then everyone goes on).
    case pause(player: Int, on: Bool)
    /// Host → guests: the pause of `player` lasted longer than `NetworkMatch.pauseLimit`; the player is out.
    case pauseExpired(player: Int)
    /// Host → guests: `player` has left or lost the connection and is out.
    case dropped(player: Int)
    /// Host → guests: the devices compute differently; the game cannot go on.
    case desynced(tick: Int)
    /// The sender leaves the game.
    case leave
    /// Handover, guest → new host: own state and last packets.
    case resync(NetResync)
    /// Handover, new host → guests: the packets some devices were missing, and who drops out when.
    case resume(packets: [NetPacket], ended: [NetEnd])
    /// After the end: `player` wants a rematch (guest → host; the host passes it on). When all people still
    /// there want it, the host sends `welcome` with the new game over the same connections.
    case rematch(player: Int)

    /// Must be increased on every incompatible change to rules, simulation or messages – only identical
    /// versions compute identically. The app's minor version follows it (protocol 8 = 1.1), see build.sh.
    /// 8: bundles every few ticks instead of a packet per tick, input delay from the measured round trip.
    /// 9: online games play with the computer opponents of simulation version 10, as games on one device do;
    ///    own maps travel with the round (`LobbyInfo.mapText`, `MatchSetup.mapText`).
    public static let protocolVersion = 9
    /// Version of the simulation alone (saved games carry it): increase it, and the protocol version,
    /// when rules or simulation change. Protocol 8 changed only the messages.
    /// 8: smarter computer opponents in games on one device (online games keep the bots of version 7).
    /// 9: "hard" risks lives early and sends double waves with more than two players.
    /// 10: "hard" attacks with everything against a victim with little defense.
    public static let simulationVersion = 10

    public func encoded() -> Data {
        (try? JSONEncoder().encode(self)) ?? Data()
    }

    public static func decode(_ data: Data) -> NetMessage? {
        try? JSONDecoder().decode(NetMessage.self, from: data)
    }
}

/// Why joining or setting up a game failed. The app turns this into a message in the player's language.
public enum LobbyFailure: String, Error, Sendable {
    case connectionLost, otherVersion, unknownMap, full, closed
    /// The host's own map is unreadable or breaks a rule.
    case invalidMap
    /// The host's own map does not match its id (changed on the way).
    case mapMismatch
}

/// The map of a network round: a built-in map by its id, or an own map ("u:" id) from the text the host
/// sends. The text is checked as strictly as an imported file (size, every rule) and has to give exactly
/// the announced id; every device builds the same game map from it.
public enum MatchMap {
    public struct Resolved: Sendable {
        public let gameMap: GameMap
        /// The own map, nil for a built-in one.
        public let custom: CustomMap?
    }

    public static func resolve(id: String, text: String?) -> Result<Resolved, LobbyFailure> {
        if let builtIn = GameMap.named(id) { return .success(Resolved(gameMap: builtIn, custom: nil)) }
        guard id.hasPrefix("u:"), let text, !text.isEmpty else { return .failure(.unknownMap) }
        guard text.utf8.count <= CustomMap.maxReadBytes else { return .failure(.invalidMap) }
        switch MapFile.read(Data(text.utf8)) {
        case .failure:
            return .failure(.invalidMap)
        case let .success(map):
            guard map.id == id else { return .failure(.mapMismatch) }
            guard let gameMap = try? map.gameMap() else { return .failure(.invalidMap) }
            return .success(Resolved(gameMap: gameMap, custom: map))
        }
    }
}
