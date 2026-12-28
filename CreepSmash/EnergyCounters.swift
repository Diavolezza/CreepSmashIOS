#if ENERGY
/// Counters for the energy measurement on the Mac (`tools/energy/mac.sh`): how often boards are drawn and
/// views evaluated. Only compiled with the condition ENERGY; no other build contains any of it.
enum EnergyCounters {
    enum Item: String, CaseIterable {
        case board, layout, playerHeader, towerColumn, creepColumn, creepTile, incomeTimer, background
    }

    /// Only touched on the main thread (view bodies and `Canvas` drawing).
    nonisolated(unsafe) private(set) static var values: [Item: Int] = [:]

    static func count(_ item: Item) { values[item, default: 0] += 1 }
}
#endif
