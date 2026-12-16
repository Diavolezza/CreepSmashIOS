import CloudKit
import CreepSmashCore
import UIKit

/// "Players online": Game Center does not tell an app who is signed in, so every app that is open (in front)
/// keeps one record in the public CloudKit database of the app and renews it every two minutes; leaving
/// the app deletes it. Counted are the records renewed within the last five minutes.
///
/// The record holds nothing personal: a random id that is made anew at every start of the app (no lasting
/// device id), the time of the last renewal and the protocol version. Writing needs an iCloud account on the
/// device (without one the device is simply not counted); reading works without.
///
/// CloudKit schema (container `iCloud.de.wanner-it.creepsmash.game`, see `docs/appstore/cloudkit-presence.md`):
/// record type `Presence` with `lastSeen` (date/time, queryable) and `protocolVersion` (int64).
@MainActor
final class OnlinePresence {
    static let shared = OnlinePresence()

    static let containerID = "iCloud.de.wanner-it.creepsmash.game"
    static let recordType = "Presence"
    /// How often an open app renews its record.
    static let heartbeat: Duration = .seconds(120)
    /// Records renewed within this time count as online.
    static let window: TimeInterval = 300
    /// At most this many are counted ("100+" beyond).
    static let limit = 100

    /// This run of the app (new at every start: not a lasting device id).
    private let recordID = CKRecord.ID(recordName: "p-" + UUID().uuidString)
    private var heartbeatTask: Task<Void, Never>?
    private var active = false
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    private var database: CKDatabase? {
        guard Features.onlinePresence, Self.fakeCount == nil else { return nil }
        return CKContainer(identifier: Self.containerID).publicCloudDatabase
    }

    /// Screenshots in the Simulator: "-onlineCount N" shows N others online.
    private static var fakeCount: Int? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let i = arguments.firstIndex(of: "-onlineCount"), i + 1 < arguments.count else { return nil }
        return Int(arguments[i + 1])
    }

    /// The app came to the front (renew the record now and then every two minutes) or left it (delete the record).
    func setActive(_ isActive: Bool) {
        guard isActive != active else { return }
        active = isActive
        heartbeatTask?.cancel()
        heartbeatTask = nil
        guard database != nil else { return }
        if isActive {
            heartbeatTask = Task { [weak self] in
                while !Task.isCancelled {
                    await self?.renew()
                    try? await Task.sleep(for: Self.heartbeat)
                }
            }
        } else {
            // The app may be suspended right after this: finish the deletion in the background.
            backgroundTask = UIApplication.shared.beginBackgroundTask { [weak self] in
                MainActor.assumeIsolated { self?.endBackgroundTask() }
            }
            Task {
                await self.leave()
                self.endBackgroundTask()
            }
        }
    }

    /// How many others have the app open (without this device); `capped` if there are `limit` or more.
    /// nil if CloudKit did not answer (no network, schema not deployed, switched off).
    func othersOnline() async -> (count: Int, capped: Bool)? {
        if let fake = Self.fakeCount { return (fake, false) }
        guard let database else { return nil }
        let since = Date().addingTimeInterval(-Self.window)
        let query = CKQuery(recordType: Self.recordType, predicate: NSPredicate(format: "lastSeen > %@", since as NSDate))
        do {
            let (results, _) = try await database.records(matching: query, desiredKeys: [], resultsLimit: Self.limit)
            let others = results.filter { $0.0 != recordID }.count
            return (others, results.count >= Self.limit)
        } catch {
            NetLog.log("presence query failed: \(error)")
            return nil
        }
    }

    private func renew() async {
        guard let database, active else { return }
        let record = CKRecord(recordType: Self.recordType, recordID: recordID)
        record["lastSeen"] = Date() as NSDate
        record["protocolVersion"] = NetMessage.protocolVersion as NSNumber
        do {
            let (saved, _) = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys,
                                                              atomically: false)
            if case let .failure(error) = saved[recordID] { NetLog.log("presence save failed: \(error)") }
        } catch {
            NetLog.log("presence save failed: \(error)")
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    private func leave() async {
        guard let database else { return }
        do {
            _ = try await database.modifyRecords(saving: [], deleting: [recordID], atomically: false)
        } catch {
            NetLog.log("presence delete failed: \(error)")
        }
    }
}
