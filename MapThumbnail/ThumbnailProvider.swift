import UIKit
import QuickLookThumbnailing
import CreepSmashCore
import CreepSmashMapArt

/// The icon of a map file in Files: the map itself. Files that are no readable map keep the system icon.
final class ThumbnailProvider: QLThumbnailProvider {
    override func provideThumbnail(for request: QLFileThumbnailRequest,
                                   _ handler: @escaping (QLThumbnailReply?, Error?) -> Void) {
        let side = min(request.maximumSize.width, request.maximumSize.height)
        guard side > 0, let map = MapFile.readLeniently(contentsOf: request.fileURL),
              let picture = MapRenderer.render(map, size: Int(min(1024, (side * request.scale).rounded(.up)))) else {
            handler(nil, nil)
            return
        }
        let size = CGSize(width: side, height: side)
        handler(QLThumbnailReply(contextSize: size, currentContextDrawing: {
            UIImage(cgImage: picture).draw(in: CGRect(origin: .zero, size: size))
            return true
        }), nil)
    }
}
