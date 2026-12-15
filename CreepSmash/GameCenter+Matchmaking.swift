import GameKit
import SwiftUI
import UIKit
import CreepSmashCore

extension GameCenter {
    /// How long a search for random opponents lasts, from the tap on "Find opponents": whoever is found by
    /// then plays, computers take the free seats (see `Matchmaker.searchingOnline`).
    static let searchTime: TimeInterval = 30

    /// How long Game Center counts a match request in its activity (about a minute; with some margin).
    static let activityWindow: TimeInterval = 90

    /// Others searching: Game Center's count without this device's own requests of the last
    /// `activityWindow` (Game Center counts every request, also each repeated search of the same player).
    nonisolated static func othersSearching(total: Int, ownSearches: [Date], now: Date) -> Int {
        max(0, total - ownSearches.filter { now.timeIntervalSince($0) < activityWindow }.count)
    }

    /// How many match requests of others with the same protocol version Game Center saw in about the last
    /// minute (not how many players are online); nil if Game Center did not answer.
    func recentSearches() async -> Int? {
        // Screenshots in the Simulator (with "-onlinePreview"): "-searchActivity N" shows N searches.
        let arguments = ProcessInfo.processInfo.arguments
        if let i = arguments.firstIndex(of: "-searchActivity"), i + 1 < arguments.count { return Int(arguments[i + 1]) }
        guard isAuthenticated else { return nil }
        do {
            let total = try await GKMatchmaker.shared().queryPlayerGroupActivity(NetMessage.protocolVersion)
            let now = Date()
            ownSearches.removeAll { now.timeIntervalSince($0) >= Self.activityWindow }
            return Self.othersSearching(total: total, ownSearches: ownSearches, now: now)
        } catch {
            NetLog.log("gc activity query failed: \(error)")
            return nil
        }
    }

    private static func request() -> GKMatchRequest {
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 4
        request.defaultNumberOfPlayers = 2
        // Only devices with the same protocol version are matched (as nearby).
        request.playerGroup = NetMessage.protocolVersion
        return request
    }

    /// Invite friends: Game Center's screen for invitations only, up to three friends. The inviter opens the
    /// round with the chosen map and can give free seats to computers before the start.
    func inviteFriends(mapID: String) {
        guard isAuthenticated, let controller = GKMatchmakerViewController(matchRequest: Self.request()) else { return }
        cancelSearch()
        screenKind = .invite(mapID: mapID)
        controller.matchmakingMode = .inviteOnly
        controller.matchmakerDelegate = self
        NetLog.log("gc invite screen opened")
        Self.present(controller)
    }

    /// Random opponents: Game Center looks for players; once one is found, the device that opens the round
    /// lets it look for more until `searchTime` is up (see `addPlayers(to:)`).
    func findRandomOpponents() {
        guard isAuthenticated else { return }
        cancelSearch()
        let request = Self.request()
        searchRequest = request
        ownSearches.append(Date())
        onSearching?(.random)
        NetLog.log("gc search for random opponents")
        let search = ObjectIdentifier(request)
        GKMatchmaker.shared().findMatch(for: request) { match, error in
            let text = error.map { String(describing: $0) }
            Task { @MainActor in self.found(match, error: text, search: search, kind: .random) }
        }
    }

    /// Share a code: a Game Center activity with a party code (iOS 26). The creator opens the round with `mapID`.
    func createPartyCode(mapID: String) {
        guard isAuthenticated else { return }
        guard #available(iOS 26.0, *) else { return }
        cancelSearch()
        Task { @MainActor in
            do {
                let definition = try await Self.onlineActivity()
                let activity = try GKGameActivity.start(definition: definition)
                guard let code = activity.partyCode else { throw CocoaError(.featureUnsupported) }
                NetLog.log("gc party code created")
                self.findMatch(of: activity, kind: .party(code: code, mapID: mapID))
            } catch {
                NetLog.log("gc party code failed: \(error)")
                self.onSearchFailed?(L("Game Center could not create a code right now. Please try again later."))
            }
        }
    }

    /// Joins the round of a Game Center party code (iOS 26).
    func joinPartyCode(_ code: String) {
        guard isAuthenticated, Self.isValidPartyCode(code) else { return }
        guard #available(iOS 26.0, *) else { return }
        cancelSearch()
        Task { @MainActor in
            do {
                let definition = try await Self.onlineActivity()
                let activity = try GKGameActivity.start(definition: definition, partyCode: code)
                NetLog.log("gc party code joined")
                self.findMatch(of: activity, kind: .party(code: code, mapID: nil))
            } catch {
                NetLog.log("gc party code join failed: \(error)")
                self.onSearchFailed?(L("Game Center could not open the round of this code. Please check the code."))
            }
        }
    }

    /// The activity for online rounds with a code (App Store Connect: `cs.activity.online`, party code, 2–4 players).
    static let onlineActivityID = "cs.activity.online"

    @available(iOS 26.0, *)
    private static func onlineActivity() async throws -> GKGameActivityDefinition {
        let all = try await GKGameActivityDefinition.all
        guard let definition = all.first(where: { $0.identifier == onlineActivityID }) else {
            throw CocoaError(.featureUnsupported)
        }
        return definition
    }

    @available(iOS 26.0, *)
    private func findMatch(of activity: GKGameActivity, kind: OnlineKind) {
        partyActivity = activity
        let request = activity.makeMatchRequest() ?? Self.request()
        request.playerGroup = NetMessage.protocolVersion
        searchRequest = request
        ownSearches.append(Date())
        let search = ObjectIdentifier(request)
        onSearching?(kind)
        activity.findMatch { match, error in
            let text = error.map { String(describing: $0) }
            Task { @MainActor in self.found(match, error: text, search: search, kind: kind) }
        }
    }

    private func found(_ match: GKMatch?, error: String?, search: ObjectIdentifier, kind: OnlineKind) {
        // Cancelled meanwhile: the match is not wanted any more.
        guard let request = searchRequest, ObjectIdentifier(request) == search else { match?.disconnect(); return }
        guard let match else {
            NetLog.log("gc search failed: \(error ?? "?")")
            searchRequest = nil
            onSearchFailed?(L("Game Center found no round. Please try again."))
            return
        }
        NetLog.log("gc search found a round with \(match.players.count) others")
        onMatch?(GameCenterSession(match: match, kind: kind))
    }

    /// The device that opened a random round or a code round: Game Center looks for more players for it
    /// (until the start; they join the lobby).
    func addPlayers(to session: GameCenterSession) {
        guard let request = searchRequest, session.match.players.count < 3 else { return }
        GKMatchmaker.shared().addPlayers(to: session.match, matchRequest: request) { error in
            if let error { NetLog.log("gc add players: \(error)") }
        }
    }

    /// Stops looking for players (cancel, or the round starts).
    func cancelSearch(_ session: GameCenterSession? = nil) {
        if let session, searchRequest != nil { GKMatchmaker.shared().finishMatchmaking(for: session.match) }
        if searchRequest != nil { GKMatchmaker.shared().cancel() }
        searchRequest = nil
    }

    /// The round is over (or was left): ends the Game Center activity of a code round.
    func endOnlineRound() {
        cancelSearch()
        if #available(iOS 26.0, *), let activity = partyActivity as? GKGameActivity { activity.end() }
        partyActivity = nil
    }

    /// A party code as it is typed: upper case, only letters, digits and the dash, at most 13 characters.
    static func normalizePartyCode(_ input: String) -> String {
        String(input.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }.prefix(13))
    }

    /// Two parts of the same length (2 to 6) joined by a dash – Game Center decides (iOS 26 and later).
    static func isValidPartyCode(_ code: String) -> Bool {
        if #available(iOS 26.0, *) { return GKGameActivity.isValidPartyCode(code) }
        return false
    }
}
