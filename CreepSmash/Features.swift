import Foundation

/// Switches for functions that are not finished yet. Their entry points only show where a switch is on.
enum Features {
    /// Own maps (workshop, editor, sharing): in debug builds and in TestFlight builds (to try them out on
    /// real devices), never in App Store builds. A TestFlight build is recognised by its sandbox receipt.
    #if DEBUG
    static let customMaps = true
    #else
    static let customMaps = isTestFlight
    #endif

    /// Whether this is a TestFlight build (its receipt is a sandbox receipt; App Store builds have a
    /// "receipt", builds from Xcode none).
    static let isTestFlight = Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"

    /// Mirroring own maps to the player's other devices through iCloud (key-value storage). Needs the iCloud
    /// capability with "Key-value storage" in the target (entitlement com.apple.developer.ubiquity-kvstore-identifier),
    /// which is not set up yet; without it the store would only work on this device.
    static let customMapCloudSync = false
}
