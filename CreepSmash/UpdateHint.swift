import Foundation
import StoreKit

/// A version number like "1.2.7": the parts as numbers, missing parts count as 0.
struct StoreVersion: Equatable {
    let parts: [Int]

    /// nil for anything that is not a dotted list of numbers.
    init?(_ text: String) {
        let pieces = text.trimmingCharacters(in: .whitespaces).split(separator: ".", omittingEmptySubsequences: false)
        let numbers = pieces.compactMap { Int($0) }
        guard !pieces.isEmpty, numbers.count == pieces.count, numbers.allSatisfy({ $0 >= 0 }) else { return nil }
        parts = numbers
    }

    var major: Int { parts.first ?? 0 }
    var minor: Int { parts.count > 1 ? parts[1] : 0 }

    /// Newer in the major or minor number. Only such a version changes what plays online together;
    /// a patch alone is not worth a hint.
    func isNewerRelease(than other: StoreVersion) -> Bool {
        (major, minor) > (other.major, other.minor)
    }
}

/// What the App Store offers: the version and its page.
struct StoreRelease: Equatable {
    let version: String
    let url: URL
}

/// Asks the App Store for the current version of the app.
protocol StoreLookup: Sendable {
    func latest() async -> StoreRelease?
}

/// Apple's public lookup (`itunes.apple.com/lookup`): no own server, nothing about the player is sent.
/// Any answer that does not fit is ignored.
struct ITunesLookup: StoreLookup {
    let bundleID: String
    let country: String?

    func latest() async -> StoreRelease? {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        components.queryItems = [URLQueryItem(name: "bundleId", value: bundleID)]
            + (country.map { [URLQueryItem(name: "country", value: $0)] } ?? [])
        guard let url = components.url else { return nil }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, data.count < 200_000 else { return nil }
        return Self.parse(data)
    }

    /// The first result with a version and a page; nil for anything else.
    static func parse(_ data: Data) -> StoreRelease? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]], let first = results.first,
              let version = first["version"] as? String, StoreVersion(version) != nil,
              let page = first["trackViewUrl"] as? String, let url = URL(string: page),
              url.scheme == "https" else { return nil }
        return StoreRelease(version: version, url: url)
    }
}

/// At launch: a short note when a newer version (major or minor) is in the App Store. At most one lookup
/// per day, the note once per store version, never forced. Only in apps from the App Store: test builds
/// get their updates through TestFlight.
@MainActor
@Observable
final class UpdateHint {
    static let checkInterval: TimeInterval = 24 * 60 * 60
    private static let checkedKey = "updateHint.checkedAt"
    private static let shownKey = "updateHint.shownFor"

    /// The version to point to; nil = no note.
    private(set) var offer: StoreRelease?

    @ObservationIgnored private let lookup: StoreLookup
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let current: String

    init(lookup: StoreLookup, defaults: UserDefaults = .standard,
         current: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0") {
        self.lookup = lookup
        self.defaults = defaults
        self.current = current
    }

    /// Looks up the store version if the last lookup is a day ago; sets `offer` for a newer release that
    /// was not shown yet.
    func check(now: Date = Date()) async {
        if let last = defaults.object(forKey: Self.checkedKey) as? Date, now.timeIntervalSince(last) < Self.checkInterval,
           now >= last { return }
        defaults.set(now, forKey: Self.checkedKey)
        guard let release = await lookup.latest() else { return }
        consider(release)
    }

    /// Sets `offer` if `release` is newer in the major or minor number and its note was not shown yet.
    func consider(_ release: StoreRelease) {
        guard let store = StoreVersion(release.version), let mine = StoreVersion(current),
              store.isNewerRelease(than: mine),
              defaults.string(forKey: Self.shownKey) != release.version else { return }
        offer = release
    }

    /// Screenshots: the note for `version` at once.
    func force(_ version: String) {
        offer = StoreRelease(version: version, url: URL(string: "https://apps.apple.com")!)
    }

    /// The note was shown (update or later): not again for this version.
    func dismiss() {
        if let offer { defaults.set(offer.version, forKey: Self.shownKey) }
        offer = nil
    }

    /// Only an app installed from the App Store looks up (not in debug builds, not from TestFlight).
    static func appliesHere() async -> Bool {
        #if DEBUG
        return false
        #else
        guard case let .verified(transaction)? = try? await AppTransaction.shared else { return false }
        return transaction.environment == .production
        #endif
    }

    /// Screenshots and tests: "-updateHint 1.3" shows the note for that version without a lookup.
    static var forcedVersion: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-updateHint"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
}
