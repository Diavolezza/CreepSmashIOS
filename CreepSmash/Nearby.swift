import Foundation
import Network
import CreepSmashCore

/// TCP connection to the other player. Each message is sent prefixed with a 4-byte length (big endian).
/// All callbacks arrive on the main thread.
final class StreamTransport: Transport {
    private let connection: NWConnection
    var onReceive: ((Data) -> Void)?
    var onClose: (() -> Void)?
    /// Connection is established (only used during setup).
    var onReady: (() -> Void)?
    private var closed = false

    init(connection: NWConnection) {
        self.connection = connection
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                self?.logPath()
                self?.onReady?()
                self?.onReady = nil
            case .failed, .cancelled:
                self?.lost()
            default:
                break
            }
        }
        connection.start(queue: .main)
        receiveHeader()
    }

    func send(_ data: Data) {
        guard !closed else { return }
        var packet = Data(capacity: data.count + 4)
        let length = UInt32(data.count)
        packet.append(contentsOf: [UInt8(length >> 24), UInt8(length >> 16 & 0xff), UInt8(length >> 8 & 0xff), UInt8(length & 0xff)])
        packet.append(data)
        connection.send(content: packet, completion: .contentProcessed { [weak self] error in
            if error != nil { self?.lost() }
        })
    }

    func close() {
        guard !closed else { return }
        closed = true
        onReceive = nil
        onClose = nil
        onReady = nil
        // An attempt given up before it got through ends at once: otherwise it could still get through a moment
        // later, and the other side would take it for a player who leaves right away.
        guard self.connection.state == .ready else { return self.connection.cancel() }
        // Messages still queued (the goodbye when leaving) go out first; then the connection ends. A hard
        // cancel would drop them, and the other side would see a lost connection instead of a goodbye.
        let connection = connection
        connection.send(content: nil, contentContext: .finalMessage, isComplete: true,
                        completion: .contentProcessed { _ in connection.cancel() })
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { connection.cancel() }
    }

    private func receiveHeader() {
        connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] data, _, isComplete, error in
            guard let self, !self.closed else { return }
            if let data, data.count == 4 {
                let length = data.reduce(0) { $0 << 8 | Int($1) }
                self.receiveBody(length)
            } else if isComplete || error != nil {
                self.lost()
            } else {
                self.receiveHeader()
            }
        }
    }

    /// Largest message accepted (the biggest real one, the packets of a handover, has a few kilobytes);
    /// a larger length is a broken or foreign sender: the connection is dropped.
    private static let maxMessageLength = 1_000_000

    private func receiveBody(_ length: Int) {
        guard length > 0 else { return receiveHeader() }
        guard length <= Self.maxMessageLength else { return lost() }
        connection.receive(minimumIncompleteLength: length, maximumLength: length) { [weak self] data, _, _, _ in
            guard let self, !self.closed else { return }
            guard let data, data.count == length else { return self.lost() }
            self.onReceive?(data)
            self.receiveHeader()
        }
    }

    private func lost() {
        guard !closed else { return }
        let callback = onClose
        close()
        callback?()
    }

    /// Which way the connection runs, for the network log: "awdl…" is directly from device to device.
    private func logPath() {
        let interface = connection.currentPath?.availableInterfaces.first?.name ?? "?"
        NetLog.log("net: nearby connection over \(interface)\(interface.hasPrefix("awdl") ? " (direct)" : "")")
    }

    /// Parameters of listeners, searches and connections.
    /// - Parameter direct: also directly between nearby devices, without a shared Wi-Fi network. Then the system
    ///   chooses the way – possibly the direct one although both devices are in the same network.
    static func parameters(direct: Bool = true) -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 4
        tcp.keepaliveInterval = 2
        tcp.keepaliveCount = 3
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.includePeerToPeer = direct
        return parameters
    }
}

/// A round opened nearby, as shown in the list on the multiplayer page.
struct OpenGame: Identifiable, Equatable {
    var code: String
    var hostName: String
    var mapID: String
    var taken: Int
    var seats: Int
    /// Protocol version of the host; another one cannot be joined.
    var version: Int
    var id: String { code }
    var fits: Bool { version == NetMessage.protocolVersion }
}

/// Finds nearby players (same network, or directly via Wi-Fi/Bluetooth peer-to-peer) using Bonjour.
///
/// - Round with a code: the host advertises a service with the code in its name and accepts several
///   guests; host name, map and seats are in the TXT record (for the list of open rounds). The guest
///   looks for exactly that code.
/// - Quick game: every device advertises and browses at the same time. Of two devices, the one with the
///   smaller ID connects to the other; the other one becomes the host.
/// - List: only browses and reports the open rounds nearby.
final class NearbyFinder {
    enum Role { case host, guest }

    static let serviceType = "_creepsmash._tcp"
    private static var prefix: String { "CS\(NetMessage.protocolVersion)" }

    var onConnected: ((Transport, Role) -> Void)?
    /// List mode: the open rounds nearby, whenever they change.
    var onGames: (([OpenGame]) -> Void)?
    var onError: ((String) -> Void)?
    /// Devices that would match but run another protocol version (they cannot play together):
    /// their versions, reported whenever the set changes. They are never connected to.
    var onOtherVersions: ((Set<Int>) -> Void)?
    /// Short technical status for the search screen (helps when nothing is found).
    var onStatus: ((String) -> Void)?

    private var listener: NWListener?
    private var browser: NWBrowser?
    private var accept: ((String) -> Bool)?
    /// Connection attempts by service name. A name is tried again once its attempt has failed.
    private var attempts: [String: StreamTransport] = [:]
    private var retryTimer: Timer?
    private var finished = false
    private var advertised = "–"
    private var found = 0
    /// What the search is for: kind "Q" (quick game) or "C" with the code. Names of other versions are
    /// recognized by this, so the player learns why nobody is found.
    private var wanted: (kind: String, code: String?) = ("Q", nil)
    private var otherVersions: Set<Int> = []
    /// Host of a round: keeps accepting guests after the first one.
    private var keepsListening = false
    private var serviceName = ""

    /// Parts of a service name "CS<version>-<kind>-<id or code>" – the scheme of all versions so far.
    static func parse(_ name: String) -> (version: Int, kind: String, rest: String)? {
        let parts = name.split(separator: "-", maxSplits: 2).map(String.init)
        guard parts.count == 3, parts[0].hasPrefix("CS"), let version = Int(parts[0].dropFirst(2)) else { return nil }
        return (version, parts[1], parts[2])
    }

    /// Opens a round: guests can connect until `stop()`; each one is reported by `onConnected`.
    func host(code: String, info: [String: String]) {
        keepsListening = true
        advertise(name: "\(Self.prefix)-C-\(code)", txt: info)
    }

    /// Service name under which the device of `player` takes over the round with `code` (handover).
    static func handoverName(code: String, player: Int) -> String {
        "\(prefix)-M-\(code)-\(player)"
    }

    /// Handover: be reachable under this name; every device that connects is reported by `onConnected`.
    func serve(name: String) {
        keepsListening = true
        advertise(name: name)
    }

    /// Handover: connect to the service with exactly this name.
    func connect(to name: String) {
        wanted = ("M", nil)
        browse { $0 == name }
    }

    /// New details of the open round for the list (name, map, seats).
    func update(info: [String: String]) {
        guard let listener, !finished else { return }
        listener.service = NWListener.Service(name: serviceName, type: Self.serviceType, txtRecord: Self.txt(info))
    }

    /// Lists the open rounds nearby (`onGames`); never connects.
    func listGames() {
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Self.serviceType, domain: nil), using: StreamTransport.parameters())
        browser.browseResultsChangedHandler = { [weak self] results, _ in self?.report(results) }
        browser.stateUpdateHandler = { [weak self] state in
            if case let .waiting(error) = state { self?.checkPermission(error) }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    private func report(_ results: Set<NWBrowser.Result>) {
        guard !finished else { return }
        var games: [OpenGame] = []
        for result in results {
            guard case let .service(name, _, _, _) = result.endpoint, let parts = Self.parse(name), parts.kind == "C" else { continue }
            var info: [String: String] = [:]
            if case let .bonjour(record) = result.metadata { info = record.dictionary }
            let seats = info["s"]?.split(separator: "/").compactMap { Int($0) } ?? []
            games.append(OpenGame(code: parts.rest, hostName: MatchSetup.cleanName(info["n"] ?? ""), mapID: info["m"] ?? "",
                                  taken: seats.first ?? 1, seats: seats.count == 2 ? seats[1] : 4, version: parts.version))
        }
        onGames?(games.sorted { ($0.hostName, $0.code) < ($1.hostName, $1.code) })
    }

    private static func txt(_ info: [String: String]) -> NWTXTRecord {
        var record = NWTXTRecord()
        for (key, value) in info { record[key] = value }
        return record
    }

    func join(code: String) {
        let target = "\(Self.prefix)-C-\(code)"
        wanted = ("C", code)
        browse { name in name == target }
    }

    func quick() {
        let me = String(UInt32.random(in: .min ... .max), radix: 16)
        let quickPrefix = "\(Self.prefix)-Q-"
        wanted = ("Q", nil)
        advertise(name: quickPrefix + me)
        browse { name in
            guard name.hasPrefix(quickPrefix) else { return false }
            let other = String(name.dropFirst(quickPrefix.count))
            return other != me && me < other
        }
    }

    func stop() {
        finished = true
        retryTimer?.invalidate()
        retryTimer = nil
        listener?.cancel()
        browser?.cancel()
        listener = nil
        browser = nil
        attempts.values.forEach { $0.close() }
        attempts.removeAll()
    }

    private func advertise(name: String, txt: [String: String] = [:]) {
        serviceName = name
        do {
            let listener = try NWListener(using: StreamTransport.parameters())
            listener.service = NWListener.Service(name: name, type: Self.serviceType, txtRecord: Self.txt(txt))
            listener.newConnectionHandler = { [weak self] connection in
                guard let self, !self.finished else { return connection.cancel() }
                self.attempt(connection, name: "in:\(connection.endpoint)", role: .host)
            }
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.advertised = "ok"
                case let .waiting(error):
                    self.advertised = "\(error)"
                    self.checkPermission(error)
                case let .failed(error):
                    self.fail(L("Network not available (\(error.localizedDescription))"))
                default:
                    break
                }
                self.reportStatus()
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            fail(L("Network not available (\(error.localizedDescription))"))
        }
    }

    private func browse(accept: @escaping (String) -> Bool) {
        self.accept = accept
        let browser = NWBrowser(for: .bonjour(type: Self.serviceType, domain: nil), using: StreamTransport.parameters())
        browser.browseResultsChangedHandler = { [weak self] _, _ in self?.connectToResults() }
        browser.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case let .waiting(error):
                self.checkPermission(error)
            case let .failed(error):
                self.fail(L("Search not possible (\(error.localizedDescription))"))
            default:
                break
            }
            self.reportStatus()
        }
        browser.start(queue: .main)
        self.browser = browser
        // Failed attempts are repeated as long as the other device is still visible.
        retryTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            self?.connectToResults()
        }
    }

    /// Connects to every matching service that has no running attempt yet.
    private func connectToResults() {
        guard !finished, let browser, let accept else { return }
        found = 0
        var versions: Set<Int> = []
        for result in browser.browseResults {
            guard case let .service(name, _, _, _) = result.endpoint else { continue }
            if let other = Self.parse(name), other.version != NetMessage.protocolVersion, other.kind == wanted.kind,
               wanted.code == nil || other.rest == wanted.code {
                versions.insert(other.version)
                continue
            }
            guard accept(name) else { continue }
            found += 1
            guard attempts[name] == nil else { continue }
            connectAsGuest(to: result.endpoint, name: name)
        }
        if versions != otherVersions {
            otherVersions = versions
            onOtherVersions?(versions)
        }
        reportStatus()
    }

    /// How long a connection through the shared network may take before the direct way is allowed too.
    private static let networkTime: TimeInterval = 2
    /// The same during a handover, where a candidate has only a few seconds in all.
    private static let networkTimeInHandover: TimeInterval = 1

    /// First only through the shared network (the router): on the direct way a device in a Wi-Fi network has to
    /// switch between two channels, which can delay the messages. Without a shared network, or if the devices
    /// cannot reach each other in it, the direct way is allowed after a moment.
    private func connectAsGuest(to endpoint: NWEndpoint, name: String) {
        // The endpoint found may be tied to the direct interface: look the service up on all of them.
        var anywhere = endpoint
        if case let .service(service, type, domain, _) = endpoint {
            anywhere = .service(name: service, type: type, domain: domain, interface: nil)
        }
        let time = wanted.kind == "M" ? Self.networkTimeInHandover : Self.networkTime
        attempt(NWConnection(to: anywhere, using: StreamTransport.parameters(direct: false)), name: name, role: .guest,
                timeout: time) { [weak self] in
            self?.attempt(NWConnection(to: endpoint, using: StreamTransport.parameters()), name: name, role: .guest)
        }
    }

    /// One connection attempt, given up after `timeout` seconds. `otherwise`: what to do when it does not get
    /// through (nil: the name is free for the next try).
    private func attempt(_ connection: NWConnection, name: String, role: Role, timeout: TimeInterval = 8,
                         otherwise: (() -> Void)? = nil) {
        let transport = StreamTransport(connection: connection)
        attempts[name] = transport
        transport.onClose = { [weak self, weak transport] in
            guard let self, let transport, self.attempts[name] === transport else { return }
            self.attempts[name] = nil
            if !self.finished { otherwise?() }
            self.reportStatus()
        }
        transport.onReady = { [weak self, weak transport] in
            guard let self, let transport, !self.finished else { return }
            self.attempts[name] = nil
            transport.onClose = nil
            // The host of a round goes on listening for more guests.
            if !(self.keepsListening && role == .host) { self.stop() }
            self.onConnected?(transport, role)
            self.reportStatus()
        }
        // An attempt that does not get through within a few seconds is given up and repeated.
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self, weak transport] in
            guard let self, let transport, !self.finished, self.attempts[name] === transport else { return }
            self.attempts[name] = nil
            transport.close()
            otherwise?()
            self.reportStatus()
        }
        reportStatus()
    }

    /// Without permission for the local network, iOS keeps the search waiting instead of failing.
    private func checkPermission(_ error: NWError) {
        // kDNSServiceErr_PolicyDenied
        if case let .dns(code) = error, code == -65570 {
            fail(L("CreepSmash may not use the local network. Allow it under Settings › Privacy & Security › Local Network › CreepSmash."))
        }
    }

    private func reportStatus() {
        guard !finished else { return }
        let search: String
        switch browser?.state {
        case .ready: search = "ok"
        case let .waiting(error): search = "\(error)"
        case nil: search = "–"
        default: search = "…"
        }
        onStatus?(L("visible: \(advertised) · search: \(search) · found: \(found) · connecting: \(attempts.count)"))
    }

    private func fail(_ message: String) {
        guard !finished else { return }
        stop()
        onError?(message)
    }
}
