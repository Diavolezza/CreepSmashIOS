import Foundation

// MARK: - Lobby

/// The host's lobby: up to four seats. Guests take the free seats in the order they arrive; the host
/// can give free seats to computers. `start()` creates the game on all devices.
public final class HostLobby {
    public private(set) var mapID: String
    /// The canonical text of an own map, nil for a built-in map (see `MatchMap`).
    public private(set) var mapText: String?
    public let rules: Rules
    /// Index 0 is the host.
    public private(set) var seats: [Seat]
    /// Starts by itself as soon as no seat is free any more (quick game).
    public var startsWhenFull = false
    /// Seats or map have changed.
    public var onChange: (() -> Void)?
    /// The game has started (also when started by `startsWhenFull`).
    public var onStart: ((NetworkMatch) -> Void)?
    /// Starting failed (a map that cannot be used – cannot happen with the built-in maps).
    public var onFailure: ((LobbyFailure) -> Void)?

    /// Connected, but no `hello` yet.
    private var waiting: [ObjectIdentifier: Transport] = [:]
    /// Guests by seat.
    private var seated: [Int: Transport] = [:]
    private var closed = false

    /// Code of the round (for a handover during the game); empty for a quick game.
    public let code: String

    /// `mapText`: the canonical text of an own map (`mapID` "u:…"); nil for a built-in map.
    public init(mapID: String, mapText: String? = nil, rules: Rules = .standard, name: String, seats: Int = 4,
                code: String = "") {
        precondition((2...4).contains(seats), "2 to 4 seats")
        self.code = code
        self.mapID = mapID
        self.mapText = GameMap.named(mapID) == nil ? mapText : nil
        self.rules = rules
        self.seats = [.human(name: name)] + Array(repeating: .open, count: seats - 1)
    }

    public var takenSeats: Int { seats.filter { $0 != .open }.count }
    public var guestCount: Int { seated.count }
    public var canStart: Bool { !closed && takenSeats >= 2 }

    /// A guest has connected.
    public func add(_ transport: Transport) {
        guard !closed else { return transport.close() }
        let id = ObjectIdentifier(transport)
        waiting[id] = transport
        transport.onClose = { [weak self] in self?.waiting[id] = nil }
        transport.onReceive = { [weak self, weak transport] data in
            guard let self, let transport else { return }
            self.hello(data, from: transport)
        }
    }

    /// Gives a free seat to a computer (`level`) or frees it again (nil). Seats of guests cannot be changed.
    public func setComputer(seat: Int, level: Bot.Level?) {
        guard !closed, seats.indices.contains(seat), seat > 0, seated[seat] == nil else { return }
        seats[seat] = level.map(Seat.computer) ?? .open
        changed()
    }

    /// A built-in map, or an own map with its canonical text; a map that does not pass `MatchMap` is ignored.
    public func setMap(_ id: String, text: String? = nil) {
        guard !closed, id != mapID, case .success = MatchMap.resolve(id: id, text: text) else { return }
        mapID = id
        mapText = GameMap.named(id) == nil ? text : nil
        changed()
    }

    /// Starts the game: the taken seats become the players in their order (host = player 0).
    @discardableResult
    public func start(seed: UInt64 = .random(in: .min ... .max)) -> NetworkMatch? {
        guard canStart else { return nil }
        closed = true
        let order = seats.indices.filter { seats[$0] != .open }
        var names: [String] = [], computers: [Bot.Level?] = []
        for seat in order {
            switch seats[seat] {
            case let .human(name):
                names.append(name)
                computers.append(nil)
            case let .computer(level):
                names.append("CPU\(computers.filter { $0 != nil }.count + 1)")
                computers.append(level)
            case .open:
                break
            }
        }
        let setup = MatchSetup(mapID: mapID, mapText: mapText, rules: rules, names: names, computers: computers,
                               seed: seed, code: code)
        var links: [Int: Transport] = [:]
        for (player, seat) in order.enumerated() {
            if let transport = seated[seat] { links[player] = transport }
        }
        for transport in waiting.values {
            transport.onReceive = nil
            transport.onClose = nil
            transport.close()
        }
        waiting = [:]
        seated = [:]
        for (player, transport) in links {
            transport.send(NetMessage.welcome(setup, player: player).encoded())
        }
        guard let match = NetworkMatch(setup: setup, localPlayer: 0, links: links) else {
            links.values.forEach { $0.close() }
            if case let .failure(failure) = MatchMap.resolve(id: mapID, text: mapText) {
                onFailure?(failure)
            } else {
                onFailure?(.unknownMap)
            }
            return nil
        }
        onStart?(match)
        return match
    }

    /// Closes the lobby without a game; the guests learn it.
    public func close() {
        guard !closed else { return }
        closed = true
        for transport in Array(waiting.values) + Array(seated.values) {
            transport.onReceive = nil
            transport.onClose = nil
            transport.send(NetMessage.reject(reason: LobbyFailure.closed.rawValue).encoded())
            transport.close()
        }
        waiting = [:]
        seated = [:]
    }

    private func hello(_ data: Data, from transport: Transport) {
        let id = ObjectIdentifier(transport)
        guard !closed, waiting[id] != nil, case let .hello(version, name) = NetMessage.decode(data) else { return }
        waiting[id] = nil
        guard version == NetMessage.protocolVersion else { return reject(transport, .otherVersion) }
        guard let seat = seats.firstIndex(of: .open) else { return reject(transport, .full) }
        seats[seat] = .human(name: MatchSetup.cleanName(name))
        seated[seat] = transport
        transport.onReceive = nil
        transport.onClose = { [weak self] in self?.guestLeft(seat: seat) }
        changed()
    }

    private func reject(_ transport: Transport, _ reason: LobbyFailure) {
        transport.onReceive = nil
        transport.onClose = nil
        transport.send(NetMessage.reject(reason: reason.rawValue).encoded())
        transport.close()
    }

    private func guestLeft(seat: Int) {
        guard !closed else { return }
        seated[seat] = nil
        seats[seat] = .open
        changed()
    }

    private func changed() {
        for (seat, transport) in seated {
            transport.send(NetMessage.lobby(LobbyInfo(mapID: mapID, mapText: mapText, seats: seats, you: seat)).encoded())
        }
        onChange?()
        if startsWhenFull && !seats.contains(.open) { start() }
    }
}

/// A guest in the host's lobby: introduces itself, follows the lobby and gets the game at the start.
public final class GuestLobby {
    public enum Result {
        case ready(NetworkMatch)
        case failed(LobbyFailure)
    }

    /// The lobby as the host last reported it (nil until the first report).
    public private(set) var info: LobbyInfo?
    /// The map of the lobby, checked (see `MatchMap`).
    public private(set) var map: MatchMap.Resolved?
    public var onChange: (() -> Void)?
    public var onResult: ((Result) -> Void)?

    private let transport: Transport
    private var finished = false

    public init(transport: Transport, name: String) {
        self.transport = transport
        transport.onClose = { [weak self] in self?.finish(.failed(.connectionLost)) }
        transport.onReceive = { [weak self] data in self?.receive(data) }
        transport.send(NetMessage.hello(protocolVersion: NetMessage.protocolVersion, name: name).encoded())
    }

    /// Leaves the lobby.
    public func leave() {
        guard !finished else { return }
        finished = true
        transport.onReceive = nil
        transport.onClose = nil
        transport.close()
    }

    private func receive(_ data: Data) {
        switch NetMessage.decode(data) {
        case let .lobby(info):
            // A map that cannot be used ends the visit with the reason (the host sees the guest leave).
            switch MatchMap.resolve(id: info.mapID, text: info.mapText) {
            case let .failure(failure): return finish(.failed(failure))
            case let .success(map): self.map = map
            }
            self.info = info
            onChange?()
        case let .welcome(setup, player):
            if case let .failure(failure) = MatchMap.resolve(id: setup.mapID, text: setup.mapText) {
                return finish(.failed(failure))
            }
            guard let match = NetworkMatch(setup: setup, localPlayer: player, links: [0: transport]) else {
                return finish(.failed(.unknownMap))
            }
            finish(.ready(match))
        case let .reject(reason):
            finish(.failed(LobbyFailure(rawValue: reason) ?? .otherVersion))
        default:
            break
        }
    }

    private func finish(_ result: Result) {
        guard !finished else { return }
        finished = true
        if case .failed = result {
            transport.onReceive = nil
            transport.onClose = nil
            transport.close()
        }
        onResult?(result)
    }
}
