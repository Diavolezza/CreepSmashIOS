import Foundation

/// Switches for functions that are not finished yet. Their entry points only show where a switch is on.
enum Features {
    /// Own maps (workshop, editor, sharing, own maps in rounds for several devices): in every build since 1.2.
    static let customMaps = true

    /// Mirroring own maps to the player's other devices through iCloud (key-value storage). Needs the iCloud
    /// capability with "Key-value storage" in the target (entitlement com.apple.developer.ubiquity-kvstore-identifier),
    /// which is not set up yet; without it the store would only work on this device.
    static let customMapCloudSync = false
}
