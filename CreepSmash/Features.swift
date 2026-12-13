/// Switches for functions that are not finished yet. Their entry points only show where a switch is on.
enum Features {
    /// Own maps (editor, list, sharing): only in debug builds until the function is complete, never in
    /// TestFlight or App Store builds.
    #if DEBUG
    static let customMaps = true
    #else
    static let customMaps = false
    #endif

    /// Mirroring own maps to the player's other devices through iCloud (key-value storage). Needs the iCloud
    /// capability with "Key-value storage" in the target (entitlement com.apple.developer.ubiquity-kvstore-identifier),
    /// which is not set up yet; without it the store would only work on this device.
    static let customMapCloudSync = false
}
