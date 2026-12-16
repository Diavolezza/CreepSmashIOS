import CloudKit
import CreepSmashCore
import UIKit

/// "Players online" and "searching": Game Center does not tell an app who is signed in, so every app that is
/// open (in front) keeps one record in the public CloudKit database of the app and renews it every 30 seconds;
/// leaving the app deletes it. While the player searches for random opponents the record says so (saved at
/// once when the search starts and ends). Counted are the records renewed within the last 90 seconds.
///
/// The record holds nothing personal: a random id that is made anew at every start of the app (no lasting
/// device id), the time of the last renewal, the protocol version and whether the player is searching. Writing
/// needs an iCloud account on the device (without one the device is simply not counted); reading works without.
///
/// CloudKit schema (container `iCloud.de.wanner-it.creepsmash.game`, see `docs/appstore/cloudkit-presence.md`):
/// record type `Presence` with `lastSeen` (date/time, queryable), `protocolVersion` (int64) and `searching`
/// (int64, 1 while searching).
@MainActor
final class OnlinePresence {
    static let shared = OnlinePresence()

    static let containerID = "iCloud.de.wanner-it.creepsmash.game"
    static let recordType = "Presence"
    /// How often an open app renews its record.
    static let heartbeat: Duration = .seconds(30)
    /// Records renewed within this time count as online.
    static let window: TimeInterval = 90
    /// At most this many are counted ("100+" beyond).
    nonisolated static let limit = 100

    /// This run of the app (new at every start: not a lasting device id).
    private let recordID = CKRecord.ID(recordName: "p-" + UUID().uuidString)
    /// The record of the previous run, kept on the device only: a run that ended without deleting its record
    /// (quit from the app switcher, replaced by an update) would otherwise count as "another" for 90 seconds.
    private static let lastRecordKey = "presence.lastRecord"
    private var cleanedUp = false
    private var heartbeatTask: Task<Void, Never>?
    /// The last queued save or deletion. They run one after the other and are never cancelled: a short leave
    /// of the front (a Game Center banner at the start) cancelled the save in flight, and a deletion could
    /// overtake the next save.
    private var lastOperation: Task<Void, Never>?
    private var active = false
    private var searching = false
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    private var database: CKDatabase? {
        guard Features.onlinePresence, Self.fakeCount == nil else { return nil }
        return CKContainer(identifier: Self.containerID).publicCloudDatabase
    }

    /// Screenshots in the Simulator: "-onlineCount N" shows N others online, "-searchActivity N" N searching.
    private static var fakeCount: Int? { argument("-onlineCount") }
    private static var fakeSearching: Int { argument("-searchActivity") ?? 0 }

    private static func argument(_ name: String) -> Int? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let i = arguments.firstIndex(of: name), i + 1 < arguments.count else { return nil }
        return Int(arguments[i + 1])
    }

    /// What the others are doing: how many have the app open, how many of them search for random opponents.
    struct Others: Equatable {
        var online: Int
        var searching: Int
        /// `limit` or more records: "100+".
        var capped: Bool
    }

    /// Counts the records of a query, without this device's own one.
    nonisolated static func count(_ records: [(id: String, searching: Bool)], own: String) -> Others {
        let others = records.filter { $0.id != own }
        return Others(online: others.count, searching: others.filter(\.searching).count,
                      capped: records.count >= limit)
    }

    /// The app came to the front (renew the record now and then every 30 seconds) or left it (delete the record).
    func setActive(_ isActive: Bool) {
        guard isActive != active else { return }
        active = isActive
        heartbeatTask?.cancel()
        heartbeatTask = nil
        guard database != nil else { return }
        if isActive {
            heartbeatTask = Task { [weak self] in
                while !Task.isCancelled {
                    await self?.enqueue { await $0.renew() }.value
                    try? await Task.sleep(for: Self.heartbeat)
                }
            }
        } else {
            // The app may be suspended right after this: finish the deletion in the background.
            backgroundTask = UIApplication.shared.beginBackgroundTask { [weak self] in
                MainActor.assumeIsolated { self?.endBackgroundTask() }
            }
            enqueue {
                await $0.leave()
                $0.endBackgroundTask()
            }
        }
    }

    /// The player searches for random opponents (true) or no longer (false): saved at once.
    func setSearching(_ isSearching: Bool) {
        guard isSearching != searching else { return }
        searching = isSearching
        enqueue { await $0.renew() }
    }

    /// Runs `operation` after the ones queued before it.
    @discardableResult
    private func enqueue(_ operation: @escaping @MainActor (OnlinePresence) async -> Void) -> Task<Void, Never> {
        let previous = lastOperation
        let task = Task { @MainActor [self] in
            await previous?.value
            await operation(self)
        }
        lastOperation = task
        return task
    }

    /// How many others have the app open and how many of them are searching (without this device).
    /// nil if CloudKit did not answer (no network, schema not deployed, switched off).
    func others() async -> Others? {
        if let fake = Self.fakeCount { return Others(online: fake, searching: Self.fakeSearching, capped: false) }
        guard let database else { return nil }
        let since = Date().addingTimeInterval(-Self.window)
        // Only the same protocol version: older versions cannot play with this one.
        let predicate = NSPredicate(format: "lastSeen > %@ AND protocolVersion == %d", since as NSDate,
                                    NetMessage.protocolVersion)
        let query = CKQuery(recordType: Self.recordType, predicate: predicate)
        do {
            let (results, _) = try await database.records(matching: query, desiredKeys: ["searching"],
                                                          resultsLimit: Self.limit)
            let records = results.map { id, result in
                (id: id.recordName, searching: ((try? result.get())?["searching"] as? Int64 ?? 0) == 1)
            }
            let counted = Self.count(records, own: recordID.recordName)
            NetLog.log("presence query: own \(recordID.recordName), found \(records.map(\.id)), others \(counted.online)")
            return counted
        } catch {
            NetLog.log("presence query failed: \(error)")
            return nil
        }
    }

    private func renew() async {
        guard let database, active else { return }
        await removePreviousRecord(database)
        let record = CKRecord(recordType: Self.recordType, recordID: recordID)
        record["lastSeen"] = Date() as NSDate
        record["protocolVersion"] = NetMessage.protocolVersion as NSNumber
        record["searching"] = (searching ? 1 : 0) as NSNumber
        do {
            let (saved, _) = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys,
                                                              atomically: false)
            if case let .failure(error) = saved[recordID] {
                NetLog.log("presence save failed: \(error)")
            } else {
                NetLog.log("presence saved \(recordID.recordName), searching \(searching)")
            }
        } catch {
            NetLog.log("presence save failed: \(error)")
        }
    }

    /// Deletes the record of the previous run if it is still there (once per run) and notes this run's one.
    private func removePreviousRecord(_ database: CKDatabase) async {
        guard !cleanedUp else { return }
        cleanedUp = true
        let defaults = UserDefaults.standard
        if let old = defaults.string(forKey: Self.lastRecordKey), old != recordID.recordName {
            _ = try? await database.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: old)], atomically: false)
        }
        defaults.set(recordID.recordName, forKey: Self.lastRecordKey)
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    private func leave() async {
        guard let database else { return }
        do {
            let (_, deleted) = try await database.modifyRecords(saving: [], deleting: [recordID], atomically: false)
            if case let .failure(error) = deleted[recordID] {
                NetLog.log("presence delete failed: \(error)")
            } else {
                NetLog.log("presence deleted \(recordID.recordName)")
            }
        } catch {
            NetLog.log("presence delete failed: \(error)")
        }
    }
}
