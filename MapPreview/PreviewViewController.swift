import UIKit
import QuickLook
import CreepSmashCore
import CreepSmashMapArt

/// Quick Look preview of a map file (`.creepmap`): the map as in the lists (no start and finish marks),
/// its name, world and path length, and how to take it over. Anything that is not a readable map gets a
/// short message instead – the preview never fails.
final class PreviewViewController: UIViewController, QLPreviewingController {
    private let imageView = UIImageView()
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let hintLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        imageView.contentMode = .scaleAspectFit
        imageView.layer.cornerRadius = 8
        imageView.clipsToBounds = true
        titleLabel.font = .monospacedSystemFont(ofSize: 24, weight: .bold)
        titleLabel.textColor = UIColor(red: 0.2, green: 1, blue: 0.2, alpha: 1)
        detailLabel.font = .monospacedSystemFont(ofSize: 16, weight: .regular)
        detailLabel.textColor = .lightGray
        hintLabel.font = .systemFont(ofSize: 15)
        hintLabel.textColor = .gray
        for label in [titleLabel, detailLabel, hintLabel] {
            label.textAlignment = .center
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
        }
        let text = UIStackView(arrangedSubviews: [titleLabel, detailLabel, hintLabel])
        text.axis = .vertical
        text.spacing = 6
        let stack = UIStackView(arrangedSubviews: [imageView, text])
        stack.axis = .vertical
        stack.spacing = 16
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        let guide = view.safeAreaLayoutGuide
        let side = imageView.widthAnchor.constraint(equalTo: guide.widthAnchor, multiplier: 0.9)
        side.priority = .defaultHigh
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: guide.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: guide.leadingAnchor, constant: 16),
            stack.topAnchor.constraint(greaterThanOrEqualTo: guide.topAnchor, constant: 16),
            imageView.heightAnchor.constraint(equalTo: imageView.widthAnchor),
            imageView.heightAnchor.constraint(lessThanOrEqualTo: guide.heightAnchor, multiplier: 0.62),
            imageView.widthAnchor.constraint(lessThanOrEqualTo: guide.widthAnchor, multiplier: 0.9),
            side,
            text.widthAnchor.constraint(lessThanOrEqualTo: guide.widthAnchor, constant: -32),
        ])
    }

    /// As `Features.customMaps` in the app: debug and TestFlight builds. The receipt is the app's, two
    /// levels above the extension (CreepSmash.app/PlugIns/MapPreview.appex).
    private static var canTakeOver: Bool {
        #if DEBUG
        true
        #else
        let app = Bundle(url: Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent())
        return [app, Bundle.main].contains { $0?.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" }
        #endif
    }

    func preparePreviewOfFile(at url: URL) async throws {
        loadViewIfNeeded()
        guard let map = MapFile.readLeniently(contentsOf: url) else {
            titleLabel.text = Text.notAMap
            imageView.isHidden = true
            return
        }
        // 720 px are sharp on every screen and keep the extension small in memory.
        if let picture = MapRenderer.render(map, size: 720) { imageView.image = UIImage(cgImage: picture) }
        titleLabel.text = map.name
        detailLabel.text = Text.world(map.world) + " · " + Text.length(map.cellLength)
        // App Store builds cannot take maps over yet: picture and data only.
        if Self.canTakeOver { hintLabel.text = map.validate().allSatisfy(\.passed) ? Text.takeOver : Text.breaksRules }
    }
}

/// German or English, after the device language (the extension has no string catalog of its own).
private enum Text {
    static let german = Locale.preferredLanguages.first?.hasPrefix("de") ?? false

    static let notAMap = german ? "Keine gültige CreepSmash-Karte" : "Not a valid CreepSmash map"
    static let takeOver = german ? "Zum Spielen: Teilen antippen und CreepSmash wählen."
                                 : "To play it: tap Share and choose CreepSmash."
    static let breaksRules = german ? "Diese Karte erfüllt nicht alle Regeln und lässt sich nicht spielen."
                                    : "This map breaks a rule and cannot be played."

    static func length(_ steps: Int) -> String { german ? "Länge \(steps)" : "Length \(steps)" }

    static func world(_ world: CustomMap.World) -> String {
        switch world {
        case .meadow: german ? "Wiese" : "Meadow"
        case .space: german ? "Weltraum" : "Space"
        case .ocean: german ? "Ozean" : "Ocean"
        case .volcano: german ? "Vulkan" : "Volcano"
        case .polar: "Polar"
        case .circuit: "Hardware"
        }
    }
}
