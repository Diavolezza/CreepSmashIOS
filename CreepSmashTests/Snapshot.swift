import SwiftUI
import UIKit
import XCTest
@testable import CreepSmash

/// Picture tests without libraries: a view is shown in a window of a given size, drawn with
/// `drawHierarchy` (so UIKit-backed controls appear too) and compared with a PNG in
/// `CreepSmashTests/Snapshots/<device>/<name>.png`.
///
/// - A pixel differs if one of its channels differs by more than 8; the test fails if more than
///   0.1 % of the pixels differ.
/// - A missing reference, or the environment variable `SNAPSHOT_RECORD=1` (from xcodebuild:
///   `TEST_RUNNER_SNAPSHOT_RECORD=1`), writes the picture as the new reference and fails with "recorded".
/// - On a failure the reference, the actual picture and a difference picture are attached to the test
///   and written to `build/snapshot-failures/<device>/`.
@MainActor
enum Snapshot {
    /// Window size and size classes of a device, as the real device has them in landscape.
    struct Device {
        let name: String
        let size: CGSize
        let horizontal: UIUserInterfaceSizeClass
        let vertical: UIUserInterfaceSizeClass

        /// The devices the suite runs for on this simulator: an iPhone simulator gives the small iPhone
        /// (iPhone SE size, in the middle of the screen) and the large one (its own full screen, a Pro Max);
        /// an iPad simulator the iPad in landscape. The idiom cannot be faked, hence two simulators.
        @MainActor static var all: [Device] {
            let screen = Snapshot.scene.screen.bounds.size
            let full = CGSize(width: max(screen.width, screen.height), height: min(screen.width, screen.height))
            if UIDevice.current.userInterfaceIdiom == .pad {
                return [Device(name: "iPad-\(Int(full.width))x\(Int(full.height))", size: full,
                               horizontal: .regular, vertical: .regular)]
            }
            return [Device(name: "iPhone-667x375", size: CGSize(width: 667, height: 375),
                           horizontal: .compact, vertical: .compact),
                    Device(name: "iPhone-\(Int(full.width))x\(Int(full.height))", size: full,
                           horizontal: .regular, vertical: .compact)]
        }
    }

    static var scene: UIWindowScene {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!
    }

    /// Turns the app to landscape (iPad; the iPhone app only knows landscape) and waits for it.
    static func landscape() {
        let scene = Self.scene
        guard scene.interfaceOrientation.isPortrait else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
        let deadline = Date().addingTimeInterval(5)
        while scene.interfaceOrientation.isPortrait && Date() < deadline { pump(0.1) }
    }

    /// Lets the run loop work: layout, `onAppear`, tasks on the main actor.
    static func pump(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    /// The view as the app shows it: text scale from the window size, language, dark, green tint.
    struct Root<Content: View>: View {
        let content: Content
        var body: some View {
            GeometryReader { geo in
                let scale = Theme.scale(for: geo.size)
                let _ = { Theme.scale = scale }()
                content.id(scale)
            }
            .background(Theme.background.ignoresSafeArea())
            .environment(\.locale, AppLanguage.current.locale)
            .services(.live)
            .transaction { $0.disablesAnimations = true }
            .preferredColorScheme(.dark)
            .tint(Theme.green)
        }
    }

    /// Shows the view on the device, waits `settle` seconds and returns the picture (1 pixel per point).
    static func render(_ view: some View, on device: Device, settle: TimeInterval = 0.5) -> UIImage {
        let window = Self.window(view, on: device)
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        window.layoutIfNeeded()
        pump(settle)
        window.layoutIfNeeded()
        return picture(of: window)
    }

    /// A window that shows the view as on the device.
    static func window(_ view: some View, on device: Device) -> UIWindow {
        Theme.scale = Theme.scale(for: device.size)
        let host = UIHostingController(rootView: Root(content: view))
        host.traitOverrides.horizontalSizeClass = device.horizontal
        host.traitOverrides.verticalSizeClass = device.vertical
        host.traitOverrides.userInterfaceStyle = .dark
        let window = UIWindow(windowScene: scene)
        // A smaller window sits in the middle of the screen, away from the rounded corners and the
        // camera: no safe-area insets, like on the real small device.
        let screen = scene.screen.bounds.size
        window.frame = CGRect(x: ((screen.width - device.size.width) / 2).rounded(),
                              y: ((screen.height - device.size.height) / 2).rounded(),
                              width: device.size.width, height: device.size.height)
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = host
        window.isHidden = false
        return window
    }

    /// What the window shows now (1 pixel per point).
    static func picture(of window: UIWindow) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard   // 8 bits per channel, sRGB: smaller files
        return UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    // MARK: Comparison

    private static var testsFolder: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent() }
    private static var record: Bool { ProcessInfo.processInfo.environment["SNAPSHOT_RECORD"] == "1" }

    static func assert(_ view: some View, named name: String, on device: Device, settle: TimeInterval = 0.5,
                       file: StaticString = #filePath, line: UInt = #line) {
        let image = render(view, on: device, settle: settle)
        let reference = testsFolder.appendingPathComponent("Snapshots/\(device.name)/\(name).png")
        guard !record, let data = try? Data(contentsOf: reference), let expected = UIImage(data: data) else {
            try? FileManager.default.createDirectory(at: reference.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            try? image.pngData()?.write(to: reference)
            XCTFail("recorded \(device.name)/\(name).png", file: file, line: line)
            return
        }
        guard let result = compare(expected, image) else { return }
        let failures = testsFolder.deletingLastPathComponent()
            .appendingPathComponent("build/snapshot-failures/\(device.name)")
        try? FileManager.default.createDirectory(at: failures, withIntermediateDirectories: true)
        for (suffix, picture) in [("reference", expected), ("actual", image), ("diff", result.diff)] {
            let attachment = XCTAttachment(image: picture)
            attachment.name = "\(device.name)-\(name)-\(suffix)"
            attachment.lifetime = .keepAlways
            XCTContext.runActivity(named: "\(name) \(suffix)") { $0.add(attachment) }
            try? picture.pngData()?.write(to: failures.appendingPathComponent("\(name)-\(suffix).png"))
        }
        XCTFail("\(device.name)/\(name): \(result.message) – pictures in \(failures.path)", file: file, line: line)
    }

    /// nil if the pictures match in every pixel, otherwise why not.
    static func difference(_ expected: UIImage, _ actual: UIImage) -> String? {
        compare(expected, actual, allowed: 0)?.message
    }

    /// nil if the pictures match; otherwise why not and a picture with the differing pixels in red.
    private static func compare(_ expected: UIImage, _ actual: UIImage,
                                allowed: Double = 0.001) -> (message: String, diff: UIImage)? {
        guard let a = Pixels(expected), let b = Pixels(actual) else {
            return ("picture could not be read", actual)
        }
        guard a.width == b.width, a.height == b.height else {
            return ("size \(b.width)×\(b.height) instead of \(a.width)×\(a.height)", actual)
        }
        var diff = b
        var differing = 0
        for i in stride(from: 0, to: a.bytes.count, by: 4) {
            let differs = (0..<3).contains { abs(Int(a.bytes[i + $0]) - Int(b.bytes[i + $0])) > 8 }
            if differs {
                differing += 1
                diff.bytes[i] = 255; diff.bytes[i + 1] = 0; diff.bytes[i + 2] = 0
            } else {
                for c in 0..<3 { diff.bytes[i + c] = b.bytes[i + c] / 4 }
            }
        }
        let share = Double(differing) / Double(a.width * a.height)
        guard share > allowed else { return nil }
        return (String(format: "%.2f %% of the pixels differ (%d)", share * 100, differing), diff.image)
    }

    /// RGBA pixels of a picture.
    private struct Pixels {
        let width: Int
        let height: Int
        var bytes: [UInt8]

        init?(_ image: UIImage) {
            guard let cg = image.cgImage else { return nil }
            width = cg.width
            height = cg.height
            bytes = [UInt8](repeating: 0, count: width * height * 4)
            let ok = bytes.withUnsafeMutableBytes { buffer -> Bool in
                guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                              bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
                context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            guard ok else { return nil }
        }

        var image: UIImage {
            var copy = bytes
            return copy.withUnsafeMutableBytes { buffer in
                let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                return UIImage(cgImage: context.makeImage()!)
            }
        }
    }
}
