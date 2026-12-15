import GameKit
import SwiftUI
import UIKit
import CreepSmashCore

/// What kind of online round a Game Center match is.
enum OnlineKind: Equatable {
    /// Friends invited through Game Center; `mapID`: the inviter's choice (nil on the invited devices).
    case invite(mapID: String?)
    /// Random opponents; the map is drawn at random, free seats get computers.
    case random
    /// A Game Center party code; `mapID`: the creator's choice (nil on the joining devices).
    case party(code: String, mapID: String?)

    /// This device opens the round: the inviter, the creator of the code.
    var opensRound: Bool {
        switch self {
        case let .invite(mapID): mapID != nil
        case .random: false
        case let .party(_, mapID): mapID != nil
        }
    }

    /// The map this device chose for the round it opens.
    var mapID: String? {
        switch self {
        case let .invite(mapID): mapID
        case .random: nil
        case let .party(_, mapID): mapID
        }
    }

    var partyCode: String? {
        if case let .party(code, _) = self { code } else { nil }
    }
}

/// One online round through Game Center: waits until all players are connected and it is clear which device
/// opens the round (`MeshLink.claimHost`), then hands over the match as a `MeshLink` (lobby, game and handover
/// run over it as nearby). Players found later join the link (`onPeerAdded`).
@MainActor
final class GameCenterSession: NSObject, GKMatchDelegate {
    let match: GKMatch
    let kind: OnlineKind
    private(set) var link: MeshLink?
    /// All players are connected and the host is known: set up the lobby on this link (before further messages
    /// are delivered).
    var onReady: ((MeshLink) -> Void)?
    /// Another player joined after `onReady` (more players found): its device, already in the link.
    var onPeerAdded: ((MeshLink.Peer) -> Void)?
    /// A player dropped out before the round started, or Game Center failed.
    var onFailure: ((String) -> Void)?
    /// Messages that arrived before the link was set up.
    private var early: [(Data, MeshLink.Peer)] = []
    private var ready = false

    init(match: GKMatch, kind: OnlineKind) {
        self.match = match
        self.kind = kind
        super.init()
        match.delegate = self
        NetLog.log("gc match: \(match.players.count) other players, expecting \(match.expectedPlayerCount)")
    }
    private var bytesIn = 0, messagesIn = 0, lastReport = Date()

    /// How long the players may take to connect before the attempt is given up.
    static let connectTimeout: Duration = .seconds(30)
    private var closed = false
    private var begun = false

    /// Call once the callbacks are set.
    func begin() {
        begun = true
        checkConnected()
        Task { [weak self] in
            try? await Task.sleep(for: Self.connectTimeout)
            guard let self, !self.closed, !self.ready else { return }
            NetLog.log("gc timeout: still expecting \(self.match.expectedPlayerCount)")
            self.onFailure?(L("The other players could not be reached within 30 seconds. Please try again."))
        }
    }

    /// The device that opened the round keeps it when more players join later.
    func keepRound() {
        link?.claimHost(true)
    }

    private func checkConnected() {
        guard begun, !closed, link == nil, match.expectedPlayerCount == 0 else { return }
        let match = self.match
        let link = MeshLink(me: GKLocalPlayer.local.gamePlayerID, peers: match.players.map(\.gamePlayerID)) { data, peers in
            let players = match.players.filter { peers.contains($0.gamePlayerID) }
            try? match.send(data, to: players, dataMode: .reliable)
        }
        self.link = link
        link.onChange = { [weak self] in self?.checkElected() }
        for (data, peer) in early { link.received(data, from: peer) }
        early = []
        link.claimHost(kind.opensRound)
        checkElected()
    }

    private func checkElected() {
        guard !ready, !closed, let link, let host = link.electedHost else { return }
        ready = true
        NetLog.log("gc ready: me \(link.me.suffix(6)), host \(host.suffix(6)), peers \(link.peers.count)")
        onReady?(link)
    }

    func disconnect() {
        closed = true
        NetLog.log("gc disconnect")
        match.delegate = nil
        match.disconnect()
    }

    nonisolated func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        guard let peer = GameCenter.object(player, "gamePlayerID") as? String else { return }
        let size = data.count
        Task { @MainActor in
            self.bytesIn += size; self.messagesIn += 1
            if Date().timeIntervalSince(self.lastReport) >= 5 {
                NetLog.log("gc in: \(self.messagesIn) messages, \(self.bytesIn) bytes in 5 s")
                self.bytesIn = 0; self.messagesIn = 0; self.lastReport = Date()
            }
            if let link = self.link { link.received(data, from: peer) } else { self.early.append((data, peer)) }
        }
    }

    nonisolated func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        guard let peer = GameCenter.object(player, "gamePlayerID") as? String else { return }
        Task { @MainActor in
            NetLog.log("gc player \(peer.suffix(6)) state \(state.rawValue)")
            switch state {
            case .connected:
                if let link = self.link {
                    // Found later (random opponents, code): joins the round's link and lobby.
                    guard !link.peers.contains(peer) else { return }
                    link.add(peer: peer)
                    if self.ready { self.onPeerAdded?(peer) }
                } else {
                    self.checkConnected()
                }
            case .disconnected:
                if let link = self.link { link.disconnected(peer) } else { self.onFailure?(L("Connection lost")) }
            default:
                break
            }
        }
    }

    nonisolated func match(_ match: GKMatch, didFailWithError error: Error?) {
        let text = String(describing: error)
        Task { @MainActor in
            NetLog.log("gc failed: \(text)")
            self.onFailure?(L("Connection lost"))
        }
    }
}
