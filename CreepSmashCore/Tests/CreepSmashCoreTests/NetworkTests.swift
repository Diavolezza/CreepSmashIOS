import XCTest
import Foundation
@testable import CreepSmashCore

/// Simulated network: messages arrive after a fixed number of frames, in order.
final class FakeNetwork {
    var now = 0
    var latency: Int
    /// `data` nil: the connection was closed by the other side.
    fileprivate var queue: [(due: Int, to: LoopbackTransport, data: Data?)] = []
    private(set) var messagesSent = 0

    init(latency: Int) { self.latency = latency }

    func pair() -> (LoopbackTransport, LoopbackTransport) {
        let a = LoopbackTransport(network: self), b = LoopbackTransport(network: self)
        a.peer = b; b.peer = a
        return (a, b)
    }

    fileprivate func post(_ data: Data, to: LoopbackTransport) {
        messagesSent += 1
        queue.append((now + latency, to, data))
    }

    fileprivate func postClose(to: LoopbackTransport) {
        queue.append((now + latency, to, nil))
    }

    /// Delivers all due messages.
    func deliver() {
        while let i = queue.firstIndex(where: { $0.due <= now }) {
            let m = queue.remove(at: i)
            guard !m.to.isClosed else { continue }
            if let data = m.data { m.to.onReceive?(data) } else { m.to.closedByPeer() }
        }
    }
}

final class LoopbackTransport: Transport {
    let network: FakeNetwork
    weak var peer: LoopbackTransport?
    var onReceive: ((Data) -> Void)?
    var onClose: (() -> Void)?
    fileprivate(set) var isClosed = false

    init(network: FakeNetwork) { self.network = network }

    fileprivate func closedByPeer() {
        isClosed = true
        onClose?()
    }

    /// Messages sent while muted are lost (to make devices miss packets before a crash).
    var muted = false

    func send(_ data: Data) {
        guard !isClosed, !muted, let peer else { return }
        network.post(data, to: peer)
    }

    /// The network between the two ends breaks: both learn it at once.
    func cut() {
        guard !isClosed, let peer, !peer.isClosed else { return }
        isClosed = true
        peer.isClosed = true
        onClose?()
        peer.onClose?()
    }

    /// Like TCP: messages sent before arrive first, then the other side learns that the connection is closed.
    func close() {
        guard !isClosed else { return }
        isClosed = true
        if let peer { network.postClose(to: peer) }
    }
}

final class NetworkTests: XCTestCase {
    /// Sets up a game via the lobby: the host "Anna", the guests in this order, then the computers.
    /// Returns one game per device, the host's first.
    private func connect(_ net: FakeNetwork, guests: [String] = ["Bert"], computers: [Bot.Level] = [],
                         map: String = "neon", mapText: String? = nil, rules: Rules = .standard,
                         code: String = "ROUND") -> [NetworkMatch] {
        let lobby = HostLobby(mapID: map, mapText: mapText, rules: rules, name: "Anna",
                              seats: 1 + guests.count + computers.count, code: code)
        var lobbies: [GuestLobby] = []
        var matches: [Int: NetworkMatch] = [:]
        for (index, name) in guests.enumerated() {
            let (a, b) = net.pair()
            lobby.add(a)
            let guest = GuestLobby(transport: b, name: name)
            guest.onResult = { if case let .ready(match) = $0 { matches[index] = match } }
            lobbies.append(guest)
            settle(net)                             // seats are taken in the order of arrival
        }
        for (k, level) in computers.enumerated() {
            lobby.setComputer(seat: 1 + guests.count + k, level: level)
        }
        let host = lobby.start(seed: 42)!
        settle(net)
        XCTAssertEqual(lobbies.count, guests.count)
        return [host] + guests.indices.map { matches[$0]! }
    }

    private func settle(_ net: FakeNetwork) {
        for _ in 0..<(3 * net.latency + 3) { net.now += 1; net.deliver() }
    }

    /// Runs all devices for some frames.
    private func run(_ net: FakeNetwork, _ matches: [NetworkMatch], frames: Int = 10) {
        for _ in 0..<frames {
            net.now += 1
            net.deliver()
            for m in matches { m.updatePause(); m.advance() }
        }
    }

    /// The connection of `match` to `player` (the guest's only connection is to the host, 0).
    private func link(_ match: NetworkMatch, to player: Int) -> LoopbackTransport {
        let links = Mirror(reflecting: match).children.first { $0.label == "links" }!.value as! [Int: Transport]
        return links[player] as! LoopbackTransport
    }

    /// Compares the games at the same tick: devices that are behind catch up first.
    private func assertSameGame(_ matches: [NetworkMatch], net: FakeNetwork? = nil,
                                file: StaticString = #filePath, line: UInt = #line) {
        if let net {
            let target = matches.map(\.game.tick).max()!
            for _ in 0..<500 where matches.contains(where: { $0.game.tick < target && !$0.game.isFinished }) {
                net.now += 1
                net.deliver()
                for m in matches where m.game.tick < target { m.advance() }
            }
        }
        let first = matches[0].game
        for m in matches.dropFirst() {
            XCTAssertEqual(m.game.tick, first.tick, file: file, line: line)
            XCTAssertEqual(m.game.checksum(), first.checksum(), file: file, line: line)
            XCTAssertEqual(m.game.winner, first.winner, file: file, line: line)
        }
    }

    // MARK: Lobby

    func testLobbyAgreesOnSetup() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, map: "canyon")
        let (host, guest) = (devices[0], devices[1])
        XCTAssertEqual(host.setup, guest.setup)
        XCTAssertEqual(host.setup.names, ["Anna", "Bert"])
        XCTAssertEqual(host.localPlayer, 0)
        XCTAssertEqual(guest.localPlayer, 1)
        XCTAssertEqual(guest.game.map.id, "canyon")
    }

    func testLobbyRejectsOtherVersion() {
        let net = FakeNetwork(latency: 1)
        let (a, b) = net.pair()
        let lobby = HostLobby(mapID: "neon", name: "Anna")
        lobby.add(a)
        var reason: String?
        b.onReceive = { data in
            if case let .reject(r) = NetMessage.decode(data) { reason = r }
        }
        b.send(NetMessage.hello(protocolVersion: NetMessage.protocolVersion + 1, name: "Alt").encoded())
        settle(net)
        XCTAssertEqual(reason, LobbyFailure.otherVersion.rawValue)
        XCTAssertEqual(lobby.takenSeats, 1)
    }

    func testGuestsTakeTheFreeSeatsAndSeeTheLobby() {
        let net = FakeNetwork(latency: 1)
        let lobby = HostLobby(mapID: "neon", name: "Anna", seats: 4)
        lobby.setComputer(seat: 2, level: .hard)
        var guests: [GuestLobby] = []
        var failures: [LobbyFailure] = []
        for name in ["Bert", "Cleo", "Dora"] {
            let (a, b) = net.pair()
            lobby.add(a)
            let guest = GuestLobby(transport: b, name: name)
            guest.onResult = { if case let .failed(f) = $0 { failures.append(f) } }
            guests.append(guest)
            settle(net)
        }
        XCTAssertEqual(lobby.seats, [.human(name: "Anna"), .human(name: "Bert"), .computer(.hard), .human(name: "Cleo")])
        XCTAssertEqual(failures, [.full], "Dora finds no free seat")
        XCTAssertEqual(guests[1].info?.you, 3)
        XCTAssertEqual(guests[0].info?.seats, lobby.seats)
        // A guest leaves: the seat is free again, the others see it.
        guests[0].leave()
        settle(net)
        XCTAssertEqual(lobby.seats[1], .open)
        XCTAssertEqual(guests[1].info?.seats[1], .open)
        // Seats of guests cannot be given to computers.
        lobby.setComputer(seat: 3, level: .easy)
        XCTAssertEqual(lobby.seats[3], .human(name: "Cleo"))
    }

    func testClosingTheLobbyTellsTheGuests() {
        let net = FakeNetwork(latency: 1)
        let lobby = HostLobby(mapID: "neon", name: "Anna")
        let (a, b) = net.pair()
        lobby.add(a)
        let guest = GuestLobby(transport: b, name: "Bert")
        var failure: LobbyFailure?
        guest.onResult = { if case let .failed(f) = $0 { failure = f } }
        settle(net)
        lobby.close()
        settle(net)
        XCTAssertEqual(failure, .closed)
    }

    func testQuickGameStartsWhenTheSecondPlayerArrives() {
        let net = FakeNetwork(latency: 1)
        let lobby = HostLobby(mapID: "neon", name: "Anna", seats: 2)
        lobby.startsWhenFull = true
        var host: NetworkMatch?, guest: NetworkMatch?
        lobby.onStart = { host = $0 }
        let (a, b) = net.pair()
        lobby.add(a)
        let guestLobby = GuestLobby(transport: b, name: "Bert")
        guestLobby.onResult = { if case let .ready(m) = $0 { guest = m } }
        settle(net)
        XCTAssertNotNil(host)
        XCTAssertEqual(guest?.setup.names, ["Anna", "Bert"])
    }

    func testComputerSeatsBecomePlayersAfterThePeople() {
        let net = FakeNetwork(latency: 1)
        let devices = connect(net, guests: ["Bert"], computers: [.easy, .hard])
        XCTAssertEqual(devices[0].setup.names, ["Anna", "Bert", "CPU1", "CPU2"])
        XCTAssertEqual(devices[1].setup.computers, [nil, nil, .easy, .hard])
        XCTAssertEqual(devices[1].setup.seed, 42)
    }

    // MARK: Playing

    /// Computer opponents play for the people over the simulated network. All devices must compute
    /// the same game – even if one device is slower.
    private func playOut(guests: [String], computers: [Bot.Level] = [], latency: Int, slowGuest: Bool) {
        let net = FakeNetwork(latency: latency)
        var rules = Rules.standard
        rules.startLives = 3
        let devices = connect(net, guests: guests, computers: computers, rules: rules)
        let levels: [Bot.Level] = [.hard, .normal, .easy, .normal]
        var pilots = devices.map { Bot(player: $0.localPlayer, level: levels[$0.localPlayer], map: $0.game.map) }
        var waits = 0
        var frame = 0
        while !devices.allSatisfy(\.game.isFinished) && frame < 300_000 {
            frame += 1
            net.now += 1
            net.deliver()
            for (i, device) in devices.enumerated() {
                if slowGuest && i == devices.count - 1 && frame % 3 == 0 { continue }
                for c in pilots[i].think(game: device.game) { device.issue(c) }
                if !device.advance() && !device.game.isFinished && i == 0 { waits += 1 }
            }
        }
        XCTAssertTrue(devices.allSatisfy(\.game.isFinished))
        XCTAssertTrue(devices.allSatisfy { $0.status == .running })
        assertSameGame(devices)
        if slowGuest { XCTAssertGreaterThan(waits, 0, "The fast host must wait for the slow guest") }
    }

    func testBothDevicesComputeTheSameGame() {
        playOut(guests: ["Bert"], latency: 2, slowGuest: false)
    }

    func testSlowDeviceAndHighLatencyStayInSync() {
        playOut(guests: ["Bert"], latency: 9, slowGuest: true)
    }

    func testFourDevicesComputeTheSameGame() {
        playOut(guests: ["Bert", "Cleo", "Dora"], latency: 3, slowGuest: true)
    }

    func testTwoPeopleAndTwoComputersComputeTheSameGame() {
        playOut(guests: ["Bert"], computers: [.normal, .hard], latency: 2, slowGuest: false)
    }

    func testComputersPlayOnEveryDevice() {
        let net = FakeNetwork(latency: 2)
        // "Normal": "hard" puts everything into income in the first minutes and builds only under attack
        // (the reference game net-2+2 covers hard computers online).
        let devices = connect(net, guests: ["Bert"], computers: [.normal])
        run(net, devices, frames: 600)
        XCTAssertFalse(devices[1].game.players[2].towers.isEmpty, "the computer builds")
        assertSameGame(devices, net: net)
    }

    func testCommandsIssuedWhileWaitingAreNotLost() {
        let net = FakeNetwork(latency: 10)
        let devices = connect(net)
        let (host, guest) = (devices[0], devices[1])
        // Host runs ahead until it has to wait, and then issues a command in every seventh frame.
        var issued = 0
        for frame in 0..<400 {
            net.now += 1
            net.deliver()
            if host.game.isStarted, issued < 3, frame % 7 == 0 {
                host.issue(.sendCreeps(type: .mercury, count: 1))
                issued += 1
            }
            host.advance()
            guest.advance()
        }
        XCTAssertEqual(issued, 3)
        XCTAssertEqual(guest.game.players[0].income, host.game.players[0].income)
        XCTAssertEqual(host.game.players[0].income, Rules.standard.startIncome + 3 * CreepType.mercury.stats.income)
    }

    func testCommandsOfOneGuestReachTheOtherGuests() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, guests: ["Bert", "Cleo"])
        while !devices[2].game.isStarted { run(net, devices, frames: 1) }
        devices[2].issue(.sendCreeps(type: .mercury, count: 1))
        run(net, devices, frames: 40)
        for device in devices {
            XCTAssertEqual(device.game.players[2].income, Rules.standard.startIncome + CreepType.mercury.stats.income)
        }
        assertSameGame(devices, net: net)
    }

    // MARK: Leaving

    func testLeavingLetsTheOpponentWin() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net)
        let (host, guest) = (devices[0], devices[1])
        var events: [NetworkMatch.Event] = []
        host.onEvent = { events.append($0) }
        run(net, devices, frames: 150)
        guest.leave()
        XCTAssertEqual(guest.status, .left)
        run(net, [host], frames: 50)
        XCTAssertEqual(events, [.playerLeft(1)])
        XCTAssertEqual(host.status, .running)
        XCTAssertTrue(host.game.isFinished)
        XCTAssertEqual(host.game.winner, 0)
    }

    func testALostConnectionStopsTheGameUntilDecided() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net)
        let (host, guest) = (devices[0], devices[1])
        var events: [NetworkMatch.Event] = []
        host.onEvent = { events.append($0) }
        guest.onEvent = { events.append($0) }
        run(net, devices, frames: 150)
        link(guest, to: 0).cut()                    // without a goodbye: the network breaks, both learn it
        run(net, devices, frames: 50)
        // Otherwise each side would count the other one's surrender: two winners.
        for device in devices {
            XCTAssertEqual(device.status, .connectionLost)
            XCTAssertFalse(device.game.isFinished)
            XCTAssertNil(device.game.winner)
        }
        XCTAssertEqual(events, [])
    }

    func testTheDeviceThatIsStillOnlineWins() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net)
        let (host, guest) = (devices[0], devices[1])
        var events: [NetworkMatch.Event] = []
        guest.onEvent = { events.append($0) }
        run(net, devices, frames: 150)
        link(guest, to: 0).cut()
        run(net, devices, frames: 20)
        // The guest is online, the host has lost the network: only the guest goes on.
        guest.opponentsGone()
        run(net, devices, frames: 50)
        XCTAssertEqual(events, [.playerLeft(0)])
        XCTAssertEqual(guest.status, .running)
        XCTAssertEqual(guest.game.winner, 1)
        XCTAssertEqual(host.status, .connectionLost)
        XCTAssertNil(host.game.winner)
    }

    func testOnlineAgainstComputersTheGameGoesOnAfterALostConnection() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, guests: ["Bert"], computers: [.easy])
        let (host, guest) = (devices[0], devices[1])
        run(net, devices, frames: 150)
        link(devices[0], to: 1).close()
        run(net, [guest], frames: 50)
        XCTAssertEqual(guest.status, .connectionLost)
        XCTAssertFalse(guest.game.players[0].isDead)
        host.opponentsGone()                        // not lost: has no effect
        XCTAssertEqual(host.status, .running)
        guest.opponentsGone()
        run(net, [guest], frames: 50)
        XCTAssertEqual(guest.status, .running)
        XCTAssertTrue(guest.game.players[0].isDead)
        XCTAssertFalse(guest.game.isFinished, "the computer is still in")
        XCTAssertGreaterThan(guest.game.tick, 200)
    }

    /// A player goes to the background (pause), the system drops the connection. The one still in front goes
    /// on against the computers at once, without a connection check – host and guest alike.
    func testAfterALostConnectionDuringAPauseTheOtherGoesOnWithTheComputers() {
        for paused in [0, 1] {
            let net = FakeNetwork(latency: 2)
            let devices = connect(net, guests: ["Bert"], computers: [.easy, .easy])
            run(net, devices, frames: 150)
            devices[paused].pauseGame()
            run(net, devices, frames: 20)
            XCTAssertTrue(devices.allSatisfy(\.isPaused))
            link(devices[0], to: 1).cut()
            let survivor = devices[1 - paused]
            run(net, devices, frames: 20)
            XCTAssertEqual(devices[paused].status, .connectionLost, "no result for the one who went away")
            XCTAssertNil(devices[paused].game.winner)
            let tick = survivor.game.tick
            run(net, [survivor], frames: 100)
            XCTAssertEqual(survivor.status, .running, "paused p\(paused)")
            XCTAssertFalse(survivor.isPaused, "paused p\(paused)")
            XCTAssertGreaterThan(survivor.game.tick, tick + 50, "paused p\(paused): the game goes on")
            XCTAssertTrue(survivor.game.players[paused].isDead)
        }
    }

    func testAfterALostConnectionDuringTheOpponentsPauseTheOtherWins() {
        for paused in [0, 1] {
            let net = FakeNetwork(latency: 2)
            let devices = connect(net)
            run(net, devices, frames: 150)
            devices[paused].pauseGame()
            run(net, devices, frames: 20)
            link(devices[0], to: 1).cut()
            run(net, devices, frames: 50)
            let survivor = devices[1 - paused]
            XCTAssertEqual(survivor.status, .running, "paused p\(paused)")
            XCTAssertEqual(survivor.game.winner, survivor.localPlayer, "paused p\(paused)")
            XCTAssertEqual(devices[paused].status, .connectionLost)
            XCTAssertNil(devices[paused].game.winner, "not both win")
        }
    }

    func testALostConnectionToAPlayerWhoIsOutChangesNothing() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net)
        let (host, guest) = (devices[0], devices[1])
        run(net, devices, frames: 150)
        guest.issue(.surrender)
        run(net, devices, frames: 30)
        XCTAssertEqual(host.game.winner, 0)
        link(guest, to: 0).close()
        run(net, [host], frames: 20)
        XCTAssertEqual(host.status, .running)
        XCTAssertEqual(host.game.winner, 0)
    }

    func testTheHostLeavingLetsTheGuestWin() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, guests: ["Bert"], computers: [.easy])
        let (host, guest) = (devices[0], devices[1])
        var events: [NetworkMatch.Event] = []
        guest.onEvent = { events.append($0) }
        run(net, devices, frames: 150)
        host.leave()
        run(net, [guest], frames: 50)
        // Only computers are left besides the guest: the game goes on on the guest's device.
        XCTAssertEqual(events, [.playerLeft(0)])
        XCTAssertEqual(guest.status, .running)
        XCTAssertTrue(guest.game.players[0].isDead)
        XCTAssertFalse(guest.game.isFinished)
    }

    func testAGuestLeavingDoesNotStopTheOthers() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, guests: ["Bert", "Cleo", "Dora"])
        var events: [NetworkMatch.Event] = []
        devices[3].onEvent = { events.append($0) }
        run(net, devices, frames: 150)
        link(devices[2], to: 0).close()             // Cleo's connection drops
        let others = [devices[0], devices[1], devices[3]]
        run(net, others, frames: 100)
        XCTAssertEqual(events, [.playerLeft(2)])
        for device in others {
            XCTAssertTrue(device.game.players[2].isDead)
            XCTAssertEqual(device.status, .running)
            XCTAssertFalse(device.waitingFor.contains(2))
        }
        assertSameGame(others, net: net)
        XCTAssertGreaterThan(devices[0].game.tick, 200, "the others go on")
    }

    func testWithoutACodeTheRoundEndsWhenTheHostLeaves() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, guests: ["Bert", "Cleo"], code: "")
        run(net, devices, frames: 150)
        devices[0].leave()
        run(net, Array(devices.dropFirst()), frames: 20)
        XCTAssertEqual(devices[1].status, .hostGone)
        XCTAssertEqual(devices[2].status, .hostGone)
    }

    func testNobodyWaitsForAPlayerWhoIsOut() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, guests: ["Bert", "Cleo"])
        run(net, devices, frames: 150)
        devices[2].issue(.surrender)
        run(net, devices, frames: 20)
        // Cleo is out and stops running (e.g. watches nothing); the others go on.
        let tick = devices[0].game.tick
        run(net, Array(devices.prefix(2)), frames: 100)
        XCTAssertGreaterThan(devices[0].game.tick, tick + 50)
        assertSameGame(Array(devices.prefix(2)), net: net)
    }

    func testDifferentStateIsDetected() {
        let net = FakeNetwork(latency: 1)
        let devices = connect(net, guests: ["Bert", "Cleo"])
        run(net, devices, frames: 150)
        devices[2].game.players[1].credits += 1     // corrupt the state on one device
        run(net, devices, frames: 60)
        for device in devices {
            if case .desynced = device.status {} else { XCTFail("not detected: \(device.status)") }
        }
    }

    /// A modified app sends the surrender of another player: only the host may do that.
    func testAGuestCannotSurrenderForAnotherPlayer() {
        for guests in [["Bert"], ["Bert", "Cleo"]] {
            for victim in 0...guests.count where victim != 1 {
                let net = FakeNetwork(latency: 1)
                let devices = connect(net, guests: guests)
                run(net, devices, frames: 150)
                let tick = devices[1].nextCommandTick
                devices[1].outgoing[tick, default: []].append(
                    ScheduledCommand(tick: tick, player: victim, sequence: 1, command: .surrender))
                run(net, devices, frames: 40)
                for device in devices {
                    XCTAssertEqual(device.status, .running)
                    XCTAssertFalse(device.game.players[victim].isDead)
                }
                assertSameGame(devices, net: net)
            }
        }
    }

    // MARK: Pause

    /// Connected games with a shared, adjustable clock.
    private func pausable(_ net: FakeNetwork, guests: [String] = ["Bert"]) -> ([NetworkMatch], (TimeInterval) -> Void) {
        let devices = connect(net, guests: guests)
        var now = Date(timeIntervalSince1970: 1_000_000)
        for d in devices { d.clock = { now } }
        run(net, devices, frames: 100)
        return (devices, { now += $0 })
    }

    func testOnlyThePlayerWhoPausedCanGoOnAfterACountdown() {
        let net = FakeNetwork(latency: 2)
        let (devices, wait) = pausable(net, guests: ["Bert", "Cleo"])
        devices[1].pauseGame()
        run(net, devices)
        XCTAssertEqual(devices.map { $0.pause?.player }, [1, 1, 1])
        let ticks = devices.map(\.game.tick)
        run(net, devices, frames: 50)
        XCTAssertEqual(devices.map(\.game.tick), ticks, "no ticks during the pause")
        devices[0].resumeGame()                     // not the host's pause
        devices[2].resumeGame()
        run(net, devices)
        XCTAssertTrue(devices.allSatisfy { $0.pause?.resumesAt == nil })
        devices[1].resumeGame()
        run(net, devices)
        XCTAssertTrue(devices.allSatisfy { $0.pause?.resumesAt != nil }, "countdown on all devices")
        wait(NetworkMatch.resumeCountdown)
        run(net, devices, frames: 50)
        XCTAssertTrue(devices.allSatisfy { !$0.isPaused })
        XCTAssertGreaterThan(devices[0].game.tick, ticks[0])
        assertSameGame(devices, net: net)
    }

    func testTheCountdownEndsAlsoDuringAHandover() {
        let net = FakeNetwork(latency: 2)
        let (devices, wait) = pausable(net, guests: ["Bert", "Cleo"])
        devices[1].pauseGame()
        run(net, devices)
        wait(10)
        devices[1].resumeGame()
        run(net, devices)
        XCTAssertNotNil(devices[2].pause?.resumesAt)
        // The host is lost just now: a handover begins, the countdown must still end.
        devices[2].migration = NetworkMatch.Migration(oldHost: 0, candidates: [1, 2], since: devices[2].clock())
        wait(NetworkMatch.resumeCountdown + 0.1)
        devices[2].updatePause()
        XCTAssertNil(devices[2].pause, "no countdown that stands still")
    }

    func testAShortPauseHasAShortCountdown() {
        let net = FakeNetwork(latency: 2)
        let (devices, wait) = pausable(net)
        devices[1].pauseGame()                      // an app switch of two seconds
        run(net, devices)
        wait(2)
        devices[1].resumeGame()
        run(net, devices)
        for d in devices {
            let left = d.pause?.resumesAt.map { $0.timeIntervalSince(d.clock()) } ?? 0
            XCTAssertEqual(left, NetworkMatch.shortCountdown, accuracy: 0.01)
        }
        devices[1].pauseGame()                      // a real pause
        run(net, devices)
        wait(30)
        devices[1].resumeGame()
        run(net, devices)
        for d in devices {
            let left = d.pause?.resumesAt.map { $0.timeIntervalSince(d.clock()) } ?? 0
            XCTAssertEqual(left, NetworkMatch.resumeCountdown, accuracy: 0.01)
        }
    }

    func testPausingAtTheSameMomentCountsAsTheHostsPause() {
        let net = FakeNetwork(latency: 2)
        let (devices, _) = pausable(net)
        devices[0].pauseGame()
        devices[1].pauseGame()
        run(net, devices)
        XCTAssertEqual(devices.map { $0.pause?.player }, [0, 0])
    }

    func testTwoGuestsPausingAtTheSameMomentAgreeOnOnePause() {
        let net = FakeNetwork(latency: 2)
        let (devices, _) = pausable(net, guests: ["Bert", "Cleo"])
        devices[2].pauseGame()
        devices[1].pauseGame()
        run(net, devices)
        let player = devices[0].pause?.player
        XCTAssertNotNil(player)
        XCTAssertEqual(devices.map { $0.pause?.player }, [player, player, player])
    }

    func testPausingAgainDuringTheCountdownKeepsTheTimePaused() {
        let net = FakeNetwork(latency: 2)
        let (devices, wait) = pausable(net)
        let (host, guest) = (devices[0], devices[1])
        var events: [NetworkMatch.Event] = []
        guest.onEvent = { events.append($0) }
        host.pauseGame()
        run(net, devices)
        wait(NetworkMatch.pauseLimit - 20)
        host.resumeGame()
        run(net, devices)
        host.pauseGame()                            // e.g. the app went to the background during the countdown
        run(net, devices)
        XCTAssertNil(guest.pause?.resumesAt)
        wait(25)                                    // 5 s over the limit in total
        run(net, devices)
        XCTAssertEqual(events, [.pauseExpired(0)])
        wait(NetworkMatch.resumeCountdown)
        run(net, devices, frames: 60)
        XCTAssertTrue(guest.game.isFinished)
        XCTAssertEqual(guest.game.winner, 1)
        assertSameGame(devices)
    }

    func testAPauseOfMoreThanTheLimitPutsThePlayerOut() {
        let net = FakeNetwork(latency: 2)
        let (devices, wait) = pausable(net, guests: ["Bert", "Cleo"])
        var events: [NetworkMatch.Event] = []
        devices[2].onEvent = { events.append($0) }
        devices[1].pauseGame()
        run(net, devices)
        wait(NetworkMatch.pauseLimit - 1)
        run(net, devices)
        XCTAssertTrue(devices.allSatisfy { $0.status == .running })
        wait(2)
        // Bert's device is in the background; the host decides.
        let others = [devices[0], devices[2]]
        run(net, others)
        XCTAssertEqual(events, [.pauseExpired(1)])
        wait(NetworkMatch.resumeCountdown)
        run(net, others, frames: 60)
        for device in others {
            XCTAssertTrue(device.game.players[1].isDead)
            XCTAssertFalse(device.isPaused)
            XCTAssertEqual(device.status, .running)
        }
        assertSameGame(others, net: net)
        // Bert's device learns it as soon as it runs again.
        run(net, [devices[1]], frames: 10)
        XCTAssertEqual(devices[1].status, .pauseExpired)
        XCTAssertTrue(devices[1].game.players[1].isDead)
    }

    func testAPauseOfMoreThanTheLimitLetsTheOtherPlayerWin() {
        let net = FakeNetwork(latency: 2)
        let (devices, wait) = pausable(net)
        let (host, guest) = (devices[0], devices[1])
        guest.pauseGame()
        run(net, devices)
        wait(NetworkMatch.pauseLimit + 1)
        run(net, [host], frames: 60)
        wait(NetworkMatch.resumeCountdown)
        run(net, [host], frames: 60)
        XCTAssertTrue(host.game.isFinished)
        XCTAssertEqual(host.game.winner, 0)
        run(net, [guest], frames: 10)
        XCTAssertEqual(guest.status, .pauseExpired)
        XCTAssertEqual(guest.game.winner, 0)
    }

    func testBackFromATooLongPauseAfterTheConnectionDroppedIsALoss() {
        let net = FakeNetwork(latency: 2)
        let (devices, wait) = pausable(net)
        let guest = devices[1]
        guest.pauseGame()
        run(net, devices)
        wait(NetworkMatch.pauseLimit + 30)
        // The connection dropped meanwhile; the paused device must not win by it.
        link(devices[0], to: 1).close()
        run(net, [guest], frames: 60)
        XCTAssertEqual(guest.status, .pauseExpired)
        XCTAssertEqual(guest.game.winner, 0)
    }

    func testPlayersWhoAreOutCannotPause() {
        let net = FakeNetwork(latency: 2)
        let (devices, _) = pausable(net, guests: ["Bert", "Cleo"])
        devices[2].issue(.surrender)
        run(net, devices, frames: 20)
        devices[2].pauseGame()
        run(net, devices)
        XCTAssertTrue(devices.allSatisfy { !$0.isPaused })
    }

    // MARK: Handover

    /// Connected games with a shared, adjustable clock (also for the time limits of a handover).
    private func clocked(_ devices: [NetworkMatch]) -> (TimeInterval) -> Void {
        var now = Date(timeIntervalSince1970: 1_000_000)
        for d in devices { d.clock = { now } }
        return { now += $0 }
    }

    /// Runs the devices and plays the app's part in a handover; the clock goes on 0.1 s per frame.
    private func run(_ net: FakeNetwork, _ matches: [NetworkMatch], hub: HandoverHub, wait: (TimeInterval) -> Void,
                     frames: Int) {
        for _ in 0..<frames {
            net.now += 1
            net.deliver()
            hub.connect(matches)
            wait(0.1)
            for m in matches { m.updatePause(); m.advance() }
        }
    }

    func testTheNextPlayerTakesOverWhenTheHostLeaves() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, guests: ["Bert", "Cleo"])
        let wait = clocked(devices)
        let hub = HandoverHub(net: net)
        var events: [NetworkMatch.Event] = []
        devices[2].onEvent = { events.append($0) }
        run(net, devices, frames: 150)
        devices[0].leave()
        let tick = devices[1].game.tick
        let others = Array(devices.dropFirst())
        run(net, others, hub: hub, wait: wait, frames: 150)
        XCTAssertEqual(events, [.playerLeft(0), .newHost(1)])
        for device in others {
            XCTAssertEqual(device.status, .running)
            XCTAssertEqual(device.hostPlayer, 1)
            XCTAssertNil(device.handover)
            XCTAssertTrue(device.game.players[0].isDead)
        }
        XCTAssertGreaterThan(devices[1].game.tick, tick + 80, "the game goes on")
        assertSameGame(others, net: net)
        // The new host also forwards: a command of Cleo reaches Bert.
        devices[2].issue(.sendCreeps(type: .mercury, count: 1))
        run(net, others, hub: hub, wait: wait, frames: 30)
        XCTAssertEqual(devices[1].game.players[2].income, devices[2].game.players[2].income)
        assertSameGame(others, net: net)
    }

    func testAHandoverGivesEveryDeviceThePacketsItMissed() {
        let net = FakeNetwork(latency: 5)
        let devices = connect(net, guests: ["Bert", "Cleo", "Dora"])
        let wait = clocked(devices)
        let hub = HandoverHub(net: net)
        var pilots = devices.map { Bot(player: $0.localPlayer, level: .normal, map: $0.game.map) }
        func play(_ matches: [NetworkMatch], frames: Int, crashing: Bool = false) {
            for _ in 0..<frames {
                net.now += 1
                net.deliver()
                hub.connect(matches)
                wait(0.1)
                for m in matches {
                    for c in pilots[m.localPlayer].think(game: m.game) { m.issue(c) }
                    m.updatePause()
                    m.advance()
                }
            }
        }
        play(devices, frames: 300)
        // Dora's connection to the host fails silently a little before the host crashes: she misses the last
        // packets of the host and of the others; the others have them. (Longer than the input delay.)
        link(devices[0], to: 3).muted = true
        play(devices, frames: 40)
        for player in 1...3 { link(devices[0], to: player).close() }
        let others = Array(devices.dropFirst())
        play(others, frames: 6)                     // the last packets arrive, the handover starts
        XCTAssertTrue(others.allSatisfy { $0.handover != nil })
        XCTAssertLessThan(devices[3].game.tick, devices[1].game.tick, "Dora is behind")
        play(others, frames: 200)
        for device in others {
            XCTAssertEqual(device.status, .running)
            XCTAssertEqual(device.hostPlayer, 1)
            XCTAssertTrue(device.game.players[0].isDead)
        }
        assertSameGame(others, net: net)
    }

    /// Dora leaves, and the host is gone before Cleo has its packet with Dora's surrender: she gets it in the
    /// handover, although the packet's sender is not the host any more.
    func testAHandoverBringsTheSurrenderTheOldHostSent() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, guests: ["Bert", "Cleo", "Dora"])
        let wait = clocked(devices)
        let hub = HandoverHub(net: net)
        run(net, devices, frames: 255)              // Dora drops out just before the income of tick 260
        link(devices[0], to: 2).muted = true
        link(devices[3], to: 0).cut()
        run(net, Array(devices.prefix(3)), frames: 15)
        for player in 1...2 { link(devices[0], to: player).close() }
        let others = [devices[1], devices[2]]
        XCTAssertTrue(devices[1].game.players[3].isDead)
        XCTAssertFalse(devices[2].game.players[3].isDead, "Cleo does not know it yet")
        run(net, others, hub: hub, wait: wait, frames: 150)
        for device in others {
            XCTAssertEqual(device.status, .running)
            XCTAssertEqual(device.hostPlayer, 1)
            XCTAssertTrue(device.game.players[3].isDead)
        }
        assertSameGame(others, net: net)
    }

    func testAnUnreachableCandidateIsSkipped() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, guests: ["Bert", "Cleo", "Dora"])
        let wait = clocked(devices)
        let hub = HandoverHub(net: net)
        run(net, devices, frames: 150)
        devices[0].leave()
        // Bert's device does not run any more (e.g. out of reach); Cleo and Dora wait for it, then Cleo takes over.
        hub.unreachable = [1]
        let others = [devices[2], devices[3]]
        run(net, others, hub: hub, wait: wait, frames: 250)
        for device in others {
            XCTAssertEqual(device.status, .running)
            XCTAssertEqual(device.hostPlayer, 2)
            XCTAssertTrue(device.game.players[0].isDead)
            XCTAssertTrue(device.game.players[1].isDead)
        }
        assertSameGame(others, net: net)
    }

    func testAGuestCutOffFromTheHostDoesNotPlayOnAlone() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, guests: ["Bert", "Cleo"])
        let wait = clocked(devices)
        let hub = HandoverHub(net: net)
        run(net, devices, frames: 150)
        link(devices[2], to: 0).cut()               // only Cleo loses the connection
        run(net, devices, hub: hub, wait: wait, frames: 250)
        XCTAssertEqual(devices[2].status, .hostGone, "nobody else takes over: the round is over for Cleo")
        for device in devices.prefix(2) {
            XCTAssertEqual(device.status, .running)
            XCTAssertEqual(device.hostPlayer, 0)
            XCTAssertTrue(device.game.players[2].isDead)
        }
        assertSameGame(Array(devices.prefix(2)), net: net)
    }

    func testAWatchingPlayerOutOfStepOnlyLeavesItself() {
        let net = FakeNetwork(latency: 1)
        let devices = connect(net, guests: ["Bert", "Cleo"])
        var events: [NetworkMatch.Event] = []
        devices[1].onEvent = { events.append($0) }
        run(net, devices, frames: 150)
        devices[2].issue(.surrender)
        run(net, devices, frames: 20)
        devices[2].game.players[0].credits += 1     // Cleo is out and watches; her device falls out of step
        run(net, devices, frames: 60)
        XCTAssertEqual(devices[0].status, .running)
        XCTAssertEqual(devices[1].status, .running)
        XCTAssertEqual(events, [.playerLeft(2)])
    }

    // MARK: Rematch

    /// Plays the game to its end (autopilots, one life each).
    private func finish(_ net: FakeNetwork, _ devices: [NetworkMatch]) {
        var pilots = devices.map { Bot(player: $0.localPlayer, level: .hard, map: $0.game.map) }
        for _ in 0..<200_000 where !devices.allSatisfy(\.game.isFinished) {
            net.now += 1
            net.deliver()
            for (i, d) in devices.enumerated() {
                for c in pilots[i].think(game: d.game) { d.issue(c) }
                d.advance()
            }
        }
        XCTAssertTrue(devices.allSatisfy(\.game.isFinished))
    }

    private func oneLife() -> Rules {
        var rules = Rules.standard
        rules.startLives = 1
        return rules
    }

    // MARK: Own maps

    /// A guest joins a lobby with an own map that a test sends in place of the host (any text, any id).
    private func joinLobby(mapID: String, mapText: String?) -> LobbyFailure? {
        let net = FakeNetwork(latency: 1)
        let (a, b) = net.pair()
        let guest = GuestLobby(transport: b, name: "Bert")
        var failure: LobbyFailure?
        guest.onResult = { if case let .failed(f) = $0 { failure = f } }
        a.onReceive = { data in
            guard case .hello = NetMessage.decode(data) else { return }
            a.send(NetMessage.lobby(LobbyInfo(mapID: mapID, mapText: mapText, seats: [.human(name: "Anna"), .human(name: "Bert")],
                                              you: 1)).encoded())
        }
        settle(net)
        if failure == nil { XCTAssertNotNil(guest.map, "a valid map is shown in the lobby") }
        return failure
    }

    func testAnOwnMapTravelsWithTheRound() {
        let net = FakeNetwork(latency: 2)
        let map = CustomMapTests.sampleMap()
        var rules = Rules.standard
        rules.startLives = 3
        let devices = connect(net, guests: ["Bert", "Cleo"], computers: [.normal], map: map.id, mapText: map.canonicalText,
                              rules: rules)
        XCTAssertEqual(devices[1].setup.mapText, map.canonicalText)
        let expected = try! map.gameMap()
        for device in devices {
            XCTAssertEqual(device.game.map.id, map.id)
            XCTAssertEqual(device.game.map.path, expected.path)
        }
        var pilots = devices.map { Bot(player: $0.localPlayer, level: .normal, map: $0.game.map) }
        for _ in 0..<3000 {
            net.now += 1
            net.deliver()
            for (i, d) in devices.enumerated() {
                for c in pilots[i].think(game: d.game) { d.issue(c) }
                d.advance()
            }
        }
        XCTAssertTrue(devices.allSatisfy { $0.status == .running })
        assertSameGame(devices, net: net)
    }

    func testTheGuestsSeeTheOwnMapInTheLobby() {
        let net = FakeNetwork(latency: 1)
        let map = CustomMapTests.sampleMap()
        let lobby = HostLobby(mapID: "neon", name: "Anna")
        let (a, b) = net.pair()
        lobby.add(a)
        let guest = GuestLobby(transport: b, name: "Bert")
        settle(net)
        XCTAssertNil(guest.map?.custom)
        lobby.setMap(map.id, text: map.canonicalText)
        settle(net)
        XCTAssertEqual(guest.info?.mapID, map.id)
        XCTAssertEqual(guest.map?.custom?.canonicalText, map.canonicalText)
        lobby.setMap("canyon")
        settle(net)
        XCTAssertNil(guest.info?.mapText, "a built-in map travels without a text")
    }

    func testTheHostTakesOnlyAnOwnMapThatPassesAllRules() {
        let map = CustomMapTests.sampleMap()
        let lobby = HostLobby(mapID: "neon", name: "Anna")
        lobby.setMap(map.id, text: nil)
        XCTAssertEqual(lobby.mapID, "neon", "an own map needs its text")
        lobby.setMap("u:0000000000000000", text: map.canonicalText)
        XCTAssertEqual(lobby.mapID, "neon", "the text has to give the id")
        lobby.setMap(map.id, text: map.canonicalText)
        XCTAssertEqual(lobby.mapID, map.id)
        XCTAssertEqual(lobby.mapText, map.canonicalText)
    }

    func testAMapThatDoesNotMatchItsIdIsRejected() {
        let map = CustomMapTests.sampleMap()
        let other = CustomMapTests.sampleMap(name: "Berts Wiese")
        XCTAssertEqual(joinLobby(mapID: map.id, mapText: other.canonicalText), .mapMismatch)
        XCTAssertNil(joinLobby(mapID: map.id, mapText: map.canonicalText))
    }

    func testAnInvalidMapIsRejected() {
        var short = CustomMapTests.sampleMap()
        short.path = Array(short.path.prefix(8))
        XCTAssertFalse(short.isValid)
        XCTAssertEqual(joinLobby(mapID: short.id, mapText: short.canonicalText), .invalidMap)
        XCTAssertEqual(joinLobby(mapID: "u:0123456789abcdef", mapText: "not a map"), .invalidMap)
        let huge = CustomMapTests.sampleMap().canonicalText + String(repeating: "# filler\n", count: 10_000)
        XCTAssertEqual(joinLobby(mapID: "u:0123456789abcdef", mapText: huge), .invalidMap)
        XCTAssertEqual(joinLobby(mapID: "u:0123456789abcdef", mapText: nil), .unknownMap)
        XCTAssertEqual(joinLobby(mapID: "nowhere", mapText: nil), .unknownMap)
    }

    func testAnInvalidMapInTheStartMessageIsRejected() {
        let net = FakeNetwork(latency: 1)
        let (a, b) = net.pair()
        let guest = GuestLobby(transport: b, name: "Bert")
        var failure: LobbyFailure?
        guest.onResult = { if case let .failed(f) = $0 { failure = f } }
        let map = CustomMapTests.sampleMap()
        let other = CustomMapTests.sampleMap(name: "Berts Wiese")
        a.onReceive = { _ in
            let setup = MatchSetup(mapID: map.id, mapText: other.canonicalText, names: ["Anna", "Bert"])
            a.send(NetMessage.welcome(setup, player: 1).encoded())
        }
        settle(net)
        XCTAssertEqual(failure, .mapMismatch)
    }

    func testARematchKeepsTheOwnMap() {
        let net = FakeNetwork(latency: 2)
        let map = CustomMapTests.sampleMap()
        let devices = connect(net, guests: ["Bert"], map: map.id, mapText: map.canonicalText, rules: oneLife())
        finish(net, devices)
        var next: [Int: NetworkMatch] = [:]
        for (i, d) in devices.enumerated() { d.onRematch = { next[i] = $0 } }
        devices.forEach { $0.requestRematch() }
        // The transports hold the matches only weakly: in a release build the matches would otherwise be
        // freed after their last use above, and the guest would never get the rematch.
        withExtendedLifetime(devices) { settle(net) }
        XCTAssertEqual(next.count, 2)
        XCTAssertEqual(next[1]?.setup.mapText, map.canonicalText)
        XCTAssertEqual(next[1]?.game.map.id, map.id)
    }

    func testARematchStartsWhenEverybodyWantsIt() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, guests: ["Bert"], computers: [.easy], rules: oneLife())
        finish(net, devices)
        var next: [Int: NetworkMatch] = [:]
        for (i, d) in devices.enumerated() { d.onRematch = { next[i] = $0 } }
        XCTAssertTrue(devices.allSatisfy(\.canRematch))
        devices[1].requestRematch()
        settle(net)
        XCTAssertTrue(next.isEmpty, "the host has not agreed yet")
        XCTAssertEqual(devices[0].rematchVotes, [1])
        devices[0].requestRematch()
        settle(net)
        XCTAssertEqual(next.count, 2)
        let (host, guest) = (next[0]!, next[1]!)
        XCTAssertEqual(host.setup.mapID, devices[0].setup.mapID)
        XCTAssertEqual(host.setup.names, ["Anna", "Bert", "CPU1"])
        XCTAssertEqual(guest.localPlayer, 1)
        XCTAssertNotEqual(host.setup.seed, devices[0].setup.seed)
        run(net, [host, guest], frames: 300)
        XCTAssertGreaterThan(host.game.tick, 200)
        assertSameGame([host, guest], net: net)
    }

    func testARematchGoesOnWithoutThePlayerWhoLeft() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, guests: ["Bert", "Cleo"], rules: oneLife())
        finish(net, devices)
        var next: [Int: NetworkMatch] = [:]
        for (i, d) in devices.enumerated() { d.onRematch = { next[i] = $0 } }
        devices[1].leave()                                  // Bert goes back to the menu
        settle(net)
        devices[2].requestRematch()
        devices[0].requestRematch()
        settle(net)
        XCTAssertNil(next[1])
        let (host, cleo) = (next[0]!, next[2]!)
        XCTAssertEqual(host.setup.names, ["Anna", "Cleo"])
        XCTAssertEqual(cleo.localPlayer, 1)
        run(net, [host, cleo], frames: 200)
        assertSameGame([host, cleo], net: net)
        // The old matches must live until the rematch messages have arrived: optimized builds would
        // otherwise free them after their last use above (the app keeps its match itself).
        withExtendedLifetime(devices) {}
    }

    func testARematchStartsWhenAllPeopleAreOutAndOnlyComputersPlayOn() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, guests: ["Bert"], computers: [.easy, .easy])
        run(net, devices, frames: 200)
        var next: [Int: NetworkMatch] = [:]
        for (i, d) in devices.enumerated() { d.onRematch = { next[i] = $0 } }
        // Bert is out first and asks at once; Anna is still playing.
        devices[1].issue(.surrender)
        run(net, devices, frames: 30)
        XCTAssertTrue(devices[1].canRematch)
        XCTAssertFalse(devices[0].canRematch, "Anna still plays")
        devices[1].requestRematch()
        run(net, devices, frames: 10)
        XCTAssertTrue(next.isEmpty)
        XCTAssertEqual(devices[0].rematchVotes, [1])
        // Anna is out too; the two computers play on – the rematch does not wait for them.
        devices[0].issue(.surrender)
        run(net, devices, frames: 30)
        XCTAssertFalse(devices[0].game.isFinished)
        devices[0].requestRematch()
        settle(net)
        XCTAssertEqual(next.count, 2)
        XCTAssertEqual(next[0]!.setup.names, ["Anna", "Bert", "CPU1", "CPU2"])
        run(net, [next[0]!, next[1]!], frames: 200)
        assertSameGame([next[0]!, next[1]!], net: net)
        withExtendedLifetime(devices) {}                    // see testARematchGoesOnWithoutThePlayerWhoLeft
    }

    func testNoRematchAlone() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net, guests: ["Bert"], rules: oneLife())
        finish(net, devices)
        devices[1].leave()
        settle(net)
        XCTAssertFalse(devices[0].canRematch)
    }

    // MARK: Bundles and input delay (protocol 8)

    /// Runs two devices for `frames` frames, one tick and 50 ms per frame; counts the frames the host waited.
    private func ticking(_ net: FakeNetwork, _ devices: [NetworkMatch], frames: Int,
                         wait: (TimeInterval) -> Void) -> Int {
        var waits = 0
        for _ in 0..<frames {
            net.now += 1
            net.deliver()
            wait(0.05)
            for (i, m) in devices.enumerated() where !m.advance() && i == 0 && !m.game.isFinished { waits += 1 }
        }
        return waits
    }

    func testABundleIsSentEveryFewTicks() {
        let net = FakeNetwork(latency: 2)
        let devices = connect(net)
        let wait = clocked(devices)
        _ = ticking(net, devices, frames: 100, wait: wait)
        let (sent, tick) = (net.messagesSent, devices[0].game.tick)
        _ = ticking(net, devices, frames: 400, wait: wait)
        let perTick = Double(net.messagesSent - sent) / Double(devices[0].game.tick - tick) / 2
        XCTAssertEqual(perTick, 1 / Double(NetworkMatch.defaultBundleTicks), accuracy: 0.02, "one bundle every few ticks per direction")
        assertSameGame(devices, net: net)
    }

    func testAnEmptyBundleIsSmall() {
        let data = NetMessage.inputs(NetBundle(player: 3, upTo: 18_000)).encoded()
        XCTAssertLessThan(data.count, 40, String(decoding: data, as: UTF8.self))
        XCTAssertEqual(NetMessage.decode(data), .inputs(NetBundle(player: 3, upTo: 18_000)))
    }

    func testTheInputDelayFollowsTheRoundTripAndNobodyWaits() {
        // 2 frames of 50 ms each way: a round trip of 100–200 ms, depending on when in the frame it is measured.
        let net = FakeNetwork(latency: 2)
        let devices = connect(net)
        let wait = clocked(devices)
        _ = ticking(net, devices, frames: 300, wait: wait)
        for device in devices {
            let rtt = device.roundTripMilliseconds ?? 0
            XCTAssertTrue((80...230).contains(rtt), "round trip \(rtt) ms")
            XCTAssertEqual(device.inputDelay, NetworkMatch.defaultBundleTicks + 2 + (rtt / 2 + 49) / 50, "two people: half the round trip")
        }
        XCTAssertEqual(ticking(net, devices, frames: 300, wait: wait), 0, "with the measured delay nobody waits")
        // Commands are executed after the delay on both devices.
        devices[1].issue(.sendCreeps(type: .mercury, count: 1))
        _ = ticking(net, devices, frames: 60, wait: wait)
        for device in devices {
            XCTAssertEqual(device.game.players[1].income, Rules.standard.startIncome + CreepType.mercury.stats.income)
        }
        assertSameGame(devices, net: net)
    }

    func testABadConnectionDoesNotMakeTheGameSluggish() {
        // A round trip of 0.8 s: the delay stays at 400 ms, the game waits now and then instead.
        let net = FakeNetwork(latency: 9)
        let devices = connect(net)
        let wait = clocked(devices)
        _ = ticking(net, devices, frames: 300, wait: wait)
        XCTAssertGreaterThan(devices[0].roundTripMilliseconds ?? 0, 700)
        XCTAssertEqual(devices[0].inputDelay, NetworkMatch.maxInputDelay)
        _ = ticking(net, devices, frames: 300, wait: wait)
        assertSameGame(devices, net: net)
    }

    func testAShortRoundTripKeepsTheDelaySmall() {
        let net = FakeNetwork(latency: 1)
        let devices = connect(net)
        let wait = clocked(devices)
        _ = ticking(net, devices, frames: 300, wait: wait)
        XCTAssertLessThanOrEqual(devices[0].inputDelay, NetworkMatch.defaultBundleTicks + 4)
        XCTAssertEqual(ticking(net, devices, frames: 200, wait: wait), 0)
    }

    func testImplausibleBundlesAreIgnored() {
        let net = FakeNetwork(latency: 1)
        let devices = connect(net)
        let wait = clocked(devices)
        _ = ticking(net, devices, frames: 200, wait: wait)
        let host = devices[0]
        let ready = host.receivedTicks[1]!
        let roundTrip = host.roundTripMilliseconds
        // From a broken or hostile device: a bundle far into the future and a round trip of minus a year.
        let fake = link(devices[1], to: 0)
        fake.send(NetMessage.inputs(NetBundle(player: 1, upTo: ready + 100_000)).encoded())
        fake.send(NetMessage.inputs(NetBundle(player: 1, upTo: ready, pongs: [0: Int.max])).encoded())
        fake.send(NetMessage.inputs(NetBundle(player: 2, upTo: ready + 1)).encoded())
        net.now += 2
        net.deliver()
        XCTAssertLessThan(host.receivedTicks[1]!, ready + 1000)
        XCTAssertEqual(host.roundTripMilliseconds, roundTrip)
        XCTAssertEqual(host.status, .running)
        _ = ticking(net, devices, frames: 100, wait: wait)
        assertSameGame(devices, net: net)
    }
}

/// Plays the app's part in a handover: connects each guest to the device that took over.
final class HandoverHub {
    let net: FakeNetwork
    /// Devices nobody can reach.
    var unreachable: Set<Int> = []
    private var tried: [ObjectIdentifier: Int] = [:]

    init(net: FakeNetwork) { self.net = net }

    func connect(_ matches: [NetworkMatch]) {
        for guest in matches {
            let id = ObjectIdentifier(guest)
            guard case let .guest(host)? = guest.handover else { tried[id] = nil; continue }
            guard tried[id] != host, !unreachable.contains(host), !unreachable.contains(guest.localPlayer),
                  let newHost = matches.first(where: { $0.localPlayer == host && $0.handover == .host }) else { continue }
            tried[id] = host
            let (a, b) = net.pair()
            newHost.handoverGuest(a)
            guest.handoverConnected(b)
        }
    }
}
