#if canImport(CoreGraphics)
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Draws the background of an own map: theme, track, special sections, decorations – in the look of the
/// built-in maps (`tools/maps/generate.py`). The app draws a map once into an image and caches it, so
/// playing costs no more than on a built-in map.
///
/// The same map always gives the same picture (the random details are seeded from the map id).
public enum MapRenderer {
    /// Raise when the look changes, so cached pictures are drawn again.
    public static let version = 1
    /// Size of the built-in backgrounds.
    public static let fullSize = 960
    /// Size of the small pictures on the map cards (`_small` assets).
    public static let thumbnailSize = 480

    /// Drawing space: 16 cells of 60 units (as generate.py), scaled to the requested size.
    static let canvas: CGFloat = 960
    static let px: CGFloat = 60

    /// The picture of a map, `size` × `size` pixels (1…4096; nil otherwise).
    public static func render(_ map: CustomMap, size: Int = fullSize) -> CGImage? {
        guard (1...4096).contains(size),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let scale = CGFloat(size) / canvas
        // y downwards, as on the board.
        ctx.translateBy(x: 0, y: CGFloat(size))
        ctx.scaleBy(x: scale, y: -scale)
        ctx.interpolationQuality = .high
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        var seed = Checksum()
        for b in map.id.utf8 { seed.add(Int(b)) }
        var painter = Painter(ctx: ctx, map: map, scale: scale, rng: SplitMix(seed: seed.value))
        painter.draw()
        return ctx.makeImage()
    }

    /// PNG data of a picture (for the cache and the comparison pictures).
    public static func pngData(_ image: CGImage) -> Data? { encode(image, type: UTType.png.identifier, quality: nil) }

    /// JPEG data of a picture.
    public static func jpegData(_ image: CGImage, quality: Double = 0.9) -> Data? {
        encode(image, type: UTType.jpeg.identifier, quality: quality)
    }

    private static func encode(_ image: CGImage, type: String, quality: Double?) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, type as CFString, 1, nil) else { return nil }
        let options = quality.map { [kCGImageDestinationLossyCompressionQuality: $0] as CFDictionary }
        CGImageDestinationAddImage(dest, image, options)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}

/// Colours of a theme.
private struct Palette {
    var trackFill: CGColor
    var rim: CGColor
    var rimGlow: CGColor?
    var rimWidth: CGFloat
    var crown: CGColor, crownLight: CGColor
    var stone: CGColor, stoneLight: CGColor
    var craterRim: CGColor, craterInner: CGColor
    var bush: CGColor, berry: CGColor
    /// Glowing outlines instead of shaded objects (neon).
    var outlined = false
    /// The inside of a crater glows (lava).
    var hotCraters = false
}

private func rgb(_ r: Int, _ g: Int, _ b: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: a)
}

private struct Painter {
    let ctx: CGContext
    let map: CustomMap
    let scale: CGFloat
    var rng: SplitMix

    static let size = MapRenderer.canvas
    static let px = MapRenderer.px
    static let fastColor = rgb(255, 205, 40)
    static let jumpColor = rgb(235, 90, 255)

    var palette: Palette {
        switch map.theme {
        case .wiese:
            Palette(trackFill: rgb(150, 112, 70), rim: rgb(190, 168, 116), rimGlow: nil, rimWidth: 7,
                    crown: rgb(38, 112, 44), crownLight: rgb(92, 170, 70), stone: rgb(126, 124, 118), stoneLight: rgb(180, 178, 170),
                    craterRim: rgb(120, 96, 64), craterInner: rgb(64, 48, 32), bush: rgb(30, 92, 38), berry: rgb(230, 70, 80))
        case .neon:
            Palette(trackFill: rgb(10, 0, 22), rim: rgb(255, 120, 240), rimGlow: rgb(255, 40, 220), rimWidth: 4,
                    crown: rgb(60, 255, 170), crownLight: rgb(180, 255, 230), stone: rgb(90, 200, 255), stoneLight: rgb(200, 240, 255),
                    craterRim: rgb(255, 150, 60), craterInner: rgb(30, 0, 50), bush: rgb(120, 255, 90), berry: rgb(255, 80, 200),
                    outlined: true)
        case .vulkan:
            Palette(trackFill: rgb(14, 10, 12), rim: rgb(255, 120, 20), rimGlow: rgb(255, 70, 0), rimWidth: 3,
                    crown: rgb(46, 40, 38), crownLight: rgb(84, 72, 66), stone: rgb(72, 64, 62), stoneLight: rgb(116, 104, 98),
                    craterRim: rgb(90, 70, 60), craterInner: rgb(255, 150, 30), bush: rgb(58, 50, 44), berry: rgb(255, 110, 20),
                    hotCraters: true)
        case .polar:
            Palette(trackFill: rgb(12, 30, 50), rim: rgb(210, 250, 255), rimGlow: rgb(150, 230, 255), rimWidth: 3,
                    crown: rgb(24, 70, 58), crownLight: rgb(235, 245, 255), stone: rgb(110, 130, 150), stoneLight: rgb(220, 235, 250),
                    craterRim: rgb(200, 225, 245), craterInner: rgb(40, 80, 120), bush: rgb(40, 84, 76), berry: rgb(235, 245, 255))
        }
    }

    mutating func draw() {
        switch map.theme {
        case .wiese: meadow()
        case .neon: neon()
        case .vulkan: volcano()
        case .polar: polar()
        }
        track()
        objects()
        marks()
    }

    // MARK: Helpers

    mutating func random(_ range: ClosedRange<CGFloat>) -> CGFloat {
        range.lowerBound + (range.upperBound - range.lowerBound) * CGFloat(rng.next() >> 11) / CGFloat(1 << 53)
    }

    mutating func randomInt(_ n: Int) -> Int { Int(rng.next() % UInt64(max(1, n))) }

    func center(_ c: GridPoint) -> CGPoint {
        CGPoint(x: CGFloat(c.x) * Self.px + Self.px / 2, y: CGFloat(c.y) * Self.px + Self.px / 2)
    }

    var full: CGRect { CGRect(x: 0, y: 0, width: Self.size, height: Self.size) }

    func fill(_ color: CGColor) {
        ctx.setFillColor(color)
        ctx.fill(full)
    }

    func gradient(_ top: CGColor, _ bottom: CGColor) {
        guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [top, bottom] as CFArray,
                                 locations: [0, 1]) else { return }
        ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: Self.size), options: [])
    }

    /// Smooth value noise at picture size: random values on an n × n grid (wrapping around), blended
    /// with smoothstep between the grid points.
    mutating func noise(cells: Int) -> CGImage? {
        let n = max(2, cells)
        let grid = (0..<(n * n)).map { _ in Float(rng.next() >> 40) / Float(1 << 24) }
        let side = max(1, Int((Self.size * scale).rounded()))
        var bytes = [UInt8](repeating: 0, count: side * side)
        let step = Float(n) / Float(side)
        // weights along one axis, the same for rows and columns
        let axis: [(Int, Int, Float)] = (0..<side).map { i in
            let f = Float(i) * step
            let i0 = Int(f) % n
            var t = f - Float(Int(f))
            t = t * t * (3 - 2 * t)
            return (i0, (i0 + 1) % n, t)
        }
        for y in 0..<side {
            let (y0, y1, ty) = axis[y]
            for x in 0..<side {
                let (x0, x1, tx) = axis[x]
                let top = grid[y0 * n + x0] * (1 - tx) + grid[y0 * n + x1] * tx
                let bottom = grid[y1 * n + x0] * (1 - tx) + grid[y1 * n + x1] * tx
                bytes[y * side + x] = UInt8(min(255, max(0, (top * (1 - ty) + bottom * ty) * 255)))
            }
        }
        guard let space = CGColorSpace(name: CGColorSpace.linearGray),
              let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: provider,
                       decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Paints `color` where the noise is bright (as `blend(base, color, noise, alpha)` in generate.py).
    mutating func noiseTint(cells: Int, _ color: CGColor, alpha: CGFloat, clipTo path: CGPath? = nil) {
        guard let mask = noise(cells: cells) else { return }
        ctx.saveGState()
        if let path { ctx.addPath(path); ctx.clip() }
        ctx.clip(to: full, mask: mask)
        ctx.setAlpha(alpha)
        fill(color)
        ctx.restoreGState()
    }

    /// Glow: draws with a blurred shadow of the same colour (blur in drawing units).
    func withGlow(_ color: CGColor?, blur: CGFloat, _ body: () -> Void) {
        ctx.saveGState()
        if let color { ctx.setShadow(offset: .zero, blur: blur * scale, color: color) }
        body()
        ctx.restoreGState()
    }

    mutating func dots(count: Int, radius: ClosedRange<CGFloat>, color: CGColor, alpha: ClosedRange<CGFloat>,
                       area: CGRect? = nil) {
        let r = area ?? full
        for _ in 0..<count {
            let p = CGPoint(x: r.minX + random(0...r.width), y: r.minY + random(0...r.height))
            let d = random(radius)
            ctx.setFillColor(color.copy(alpha: random(alpha)) ?? color)
            ctx.fillEllipse(in: CGRect(x: p.x - d, y: p.y - d, width: 2 * d, height: 2 * d))
        }
    }

    /// The track as polylines: split at the jumps, extended beyond the board at a start or end on the edge.
    var strokes: [[CGPoint]] {
        let path = map.path
        guard let first = path.first else { return [] }
        var out: [[GridPoint]] = [[first]]
        for (a, b) in zip(path, path.dropFirst()) {
            if Self.isJump(a, b) { out.append([b]) } else { out[out.count - 1].append(b) }
        }
        var lines = out.map { $0.map(center) }
        if path.count > 1 {
            if let ext = edgeExtension(path[0], path[1]) { lines[0].insert(ext, at: 0) }
            if let ext = edgeExtension(path[path.count - 1], path[path.count - 2]) { lines[lines.count - 1].append(ext) }
        }
        return lines.filter { $0.count > 1 || lines.count == 1 }
    }

    static func isJump(_ a: GridPoint, _ b: GridPoint) -> Bool {
        let dx = abs(b.x - a.x), dy = abs(b.y - a.y)
        return dx != 0 && dy != 0 && !(dx == 1 && dy == 1)
    }

    func edgeExtension(_ cell: GridPoint, _ neighbour: GridPoint) -> CGPoint? {
        let last = Board.cells - 1
        guard cell.x == 0 || cell.y == 0 || cell.x == last || cell.y == last else { return nil }
        let c = center(cell)
        let dx = CGFloat((cell.x - neighbour.x).signum()), dy = CGFloat((cell.y - neighbour.y).signum())
        return CGPoint(x: c.x + dx * Self.px, y: c.y + dy * Self.px)
    }

    var trackPath: CGPath {
        let p = CGMutablePath()
        for line in strokes {
            guard let first = line.first else { continue }
            p.move(to: first)
            for q in line.dropFirst() { p.addLine(to: q) }
            if line.count == 1 { p.addLine(to: first) }
        }
        return p
    }

    // MARK: Themes

    mutating func meadow() {
        fill(rgb(44, 104, 40))
        noiseTint(cells: 8, rgb(88, 150, 60), alpha: 0.45)
        noiseTint(cells: 48, rgb(20, 70, 26), alpha: 0.25)
        // mowing stripes
        ctx.setFillColor(rgb(255, 255, 255, 0.04))
        for i in stride(from: 0, to: 16, by: 4) {
            ctx.fill(CGRect(x: CGFloat(i) * Self.px, y: 0, width: Self.px * 2, height: Self.size))
        }
        dots(count: 160, radius: 1.5...2.5, color: rgb(240, 230, 150), alpha: 0.5...0.9)
        dots(count: 60, radius: 1.5...2.5, color: rgb(250, 250, 250), alpha: 0.5...0.9)
    }

    mutating func neon() {
        gradient(rgb(20, 0, 38), rgb(52, 0, 70))
        ctx.setStrokeColor(rgb(255, 60, 200, 0.18))
        ctx.setLineWidth(2)
        for i in 0...16 {
            let v = CGFloat(i) * Self.px
            ctx.strokeLineSegments(between: [CGPoint(x: v, y: 0), CGPoint(x: v, y: Self.size),
                                             CGPoint(x: 0, y: v), CGPoint(x: Self.size, y: v)])
        }
        // a low sun, at a place that depends on the map
        let sun = CGPoint(x: Self.size * random(0.2...0.8), y: Self.size * random(0.15...0.35))
        if let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: [rgb(255, 120, 40, 0.35), rgb(255, 120, 40, 0)] as CFArray, locations: [0, 1]) {
            ctx.drawRadialGradient(g, startCenter: sun, startRadius: 0, endCenter: sun, endRadius: Self.size * 0.3, options: [])
        }
    }

    mutating func volcano() {
        fill(rgb(30, 23, 23))
        noiseTint(cells: 10, rgb(60, 46, 44), alpha: 0.7)
        noiseTint(cells: 60, rgb(12, 9, 9), alpha: 0.3)
        // glowing cracks
        let cracks = CGMutablePath()
        for _ in 0..<40 {
            var p = CGPoint(x: random(0...Self.size), y: random(0...Self.size))
            var a = random(0...(2 * .pi))
            cracks.move(to: p)
            for _ in 0..<(4 + randomInt(5)) {
                a += random(-0.8...0.8)
                let l = random(20...50)
                p = CGPoint(x: p.x + cos(a) * l, y: p.y + sin(a) * l)
                cracks.addLine(to: p)
            }
        }
        withGlow(rgb(255, 90, 0), blur: 8) {
            ctx.addPath(cracks)
            ctx.setStrokeColor(rgb(255, 140, 30, 0.9))
            ctx.setLineWidth(3)
            ctx.strokePath()
        }
    }

    mutating func polar() {
        gradient(rgb(4, 10, 30), rgb(12, 34, 52))
        // aurora: soft bands across the upper half, green below, violet above
        let base = Self.size * random(0.22...0.34)
        for (i, color) in [rgb(170, 80, 255), rgb(50, 255, 140), rgb(50, 255, 140)].enumerated() {
            let band = CGMutablePath()
            let y0 = base + CGFloat(i) * 34
            let phase = random(0...6), wave = random(50...90)
            band.move(to: CGPoint(x: -20, y: y0))
            for x in stride(from: -20, through: Self.size + 20, by: 20) {
                band.addLine(to: CGPoint(x: x, y: y0 + wave * sin(x / 140 + phase)))
            }
            withGlow(color.copy(alpha: 0.9), blur: 60) {
                ctx.addPath(band)
                ctx.setStrokeColor(color.copy(alpha: 0.16) ?? color)
                ctx.setLineWidth(40)
                ctx.strokePath()
            }
        }
        dots(count: 300, radius: 0.8...1.8, color: rgb(255, 255, 255), alpha: 0.4...1,
             area: CGRect(x: 0, y: 0, width: Self.size, height: Self.size * 0.6))
        // drifts of snow
        noiseTint(cells: 24, rgb(40, 66, 90), alpha: 0.4)
    }

    // MARK: Track

    func track() {
        let p = palette
        let path = trackPath
        let width = Self.px * (map.theme == .wiese ? 0.9 : 0.86)
        // rim (with glow), then the track on top
        withGlow(p.rimGlow, blur: 10) {
            ctx.addPath(path)
            ctx.setStrokeColor(p.rim)
            ctx.setLineWidth(width + 2 * p.rimWidth)
            ctx.strokePath()
        }
        ctx.addPath(path)
        ctx.setStrokeColor(p.trackFill)
        ctx.setLineWidth(width)
        ctx.strokePath()
    }

    // MARK: Decorations

    mutating func objects() {
        // Plain blocked cells look like stones; sorted, so the random details do not depend on set order.
        let cells = map.allBlocked.filter(map.isInsideBoard).sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        for cell in cells {
            let c = center(cell)
            switch map.decorations[cell] ?? .stone {
            case .tree: tree(c)
            case .stone: stone(c)
            case .crater: crater(c)
            case .bush: bush(c)
            }
        }
    }

    func shadow(_ c: CGPoint, _ r: CGFloat) {
        guard !palette.outlined else { return }
        withGlow(rgb(0, 0, 0, 0.6), blur: 8) {
            ctx.setFillColor(rgb(0, 0, 0, 0.35))
            ctx.fillEllipse(in: CGRect(x: c.x - r + 4, y: c.y - r + 6, width: 2 * r, height: 2 * r))
        }
    }

    /// Fills a shape, or strokes it with a glow for the neon theme.
    func paint(_ path: CGPath, _ color: CGColor) {
        if palette.outlined {
            withGlow(color, blur: 8) {
                ctx.addPath(path)
                ctx.setFillColor(color.copy(alpha: 0.18) ?? color)
                ctx.fillPath()
                ctx.addPath(path)
                ctx.setStrokeColor(color)
                ctx.setLineWidth(3)
                ctx.strokePath()
            }
        } else {
            ctx.addPath(path)
            ctx.setFillColor(color)
            ctx.fillPath()
        }
    }

    func circle(_ c: CGPoint, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r), transform: nil)
    }

    mutating func tree(_ c: CGPoint) {
        let p = palette, r = Self.px * 0.42
        shadow(c, r)
        if map.theme == .polar {
            // a fir seen from above: a star of branches, snow on the tips
            let star = CGMutablePath()
            let n = 8
            for i in 0..<(2 * n) {
                let a = CGFloat(i) * .pi / CGFloat(n) + random(-0.08...0.08)
                let d = i % 2 == 0 ? r : r * 0.5
                let q = CGPoint(x: c.x + cos(a) * d, y: c.y + sin(a) * d)
                if i == 0 { star.move(to: q) } else { star.addLine(to: q) }
            }
            star.closeSubpath()
            paint(star, p.crown)
            paint(circle(c, r * 0.35), p.crownLight)
            return
        }
        let crown = CGMutablePath()
        for i in 0..<4 {
            let a = CGFloat(i) * .pi / 2 + random(0...0.6)
            crown.addPath(circle(CGPoint(x: c.x + cos(a) * r * 0.32, y: c.y + sin(a) * r * 0.32), r * random(0.55...0.68)))
        }
        paint(crown, p.crown)
        paint(circle(CGPoint(x: c.x - r * 0.22, y: c.y - r * 0.22), r * 0.32), p.crownLight)
        if map.theme == .vulkan {   // embers in the burnt crown
            for _ in 0..<3 {
                let q = CGPoint(x: c.x + random(-r * 0.5...r * 0.5), y: c.y + random(-r * 0.5...r * 0.5))
                withGlow(rgb(255, 90, 0), blur: 6) { paint(circle(q, 2.5), rgb(255, 150, 40)) }
            }
        }
    }

    mutating func stone(_ c: CGPoint) {
        let p = palette
        let rock = CGMutablePath()
        var points: [CGPoint] = []
        for i in 0..<9 {
            let a = CGFloat(i) / 9 * 2 * .pi
            let d = Self.px * random(0.34...0.46)
            points.append(CGPoint(x: c.x + cos(a) * d, y: c.y + sin(a) * d))
        }
        rock.addLines(between: points)
        rock.closeSubpath()
        shadow(c, Self.px * 0.4)
        paint(rock, p.stone)
        // light top left side
        let top = CGMutablePath()
        top.addLines(between: points.map { CGPoint(x: $0.x - ($0.x - c.x) * 0.45 - 6, y: $0.y - ($0.y - c.y) * 0.45 - 8) })
        top.closeSubpath()
        if !p.outlined {
            ctx.saveGState()
            ctx.setAlpha(0.7)
            paint(top, p.stoneLight)
            ctx.restoreGState()
        }
        if map.theme == .polar {   // snow cap
            ctx.saveGState()
            ctx.setAlpha(0.9)
            paint(circle(CGPoint(x: c.x - 4, y: c.y - 6), Self.px * 0.16), rgb(245, 250, 255))
            ctx.restoreGState()
        }
    }

    mutating func crater(_ c: CGPoint) {
        let p = palette, r = Self.px * 0.42
        if !p.outlined {
            withGlow(rgb(0, 0, 0, 0.5), blur: 6) { paint(circle(c, r), p.craterRim) }
        } else {
            paint(circle(c, r), p.craterRim)
        }
        let inner = CGPath(ellipseIn: CGRect(x: c.x - r * 0.7, y: c.y - r * 0.62, width: r * 1.4, height: r * 1.3), transform: nil)
        if p.hotCraters {
            withGlow(rgb(255, 80, 0), blur: 14) { paint(inner, p.craterInner) }
            paint(circle(CGPoint(x: c.x - 3, y: c.y - 3), r * 0.25), rgb(255, 220, 120))
        } else {
            paint(inner, p.craterInner)
            if !p.outlined {   // light on the lower right inner wall
                ctx.saveGState()
                ctx.setAlpha(0.35)
                paint(circle(CGPoint(x: c.x + r * 0.2, y: c.y + r * 0.2), r * 0.3), p.craterRim)
                ctx.restoreGState()
            }
        }
    }

    mutating func bush(_ c: CGPoint) {
        let p = palette, r = Self.px * 0.34
        shadow(c, r)
        let leaves = CGMutablePath()
        for _ in 0..<7 {
            let q = CGPoint(x: c.x + random(-r * 0.55...r * 0.55), y: c.y + random(-r * 0.55...r * 0.55))
            leaves.addPath(circle(q, Self.px * random(0.12...0.19)))
        }
        paint(leaves, p.bush)
        for _ in 0..<4 {
            let q = CGPoint(x: c.x + random(-r * 0.6...r * 0.6), y: c.y + random(-r * 0.6...r * 0.6))
            paint(circle(q, 3), p.berry)
        }
    }

    // MARK: Fast lanes, jumps, start and finish

    mutating func marks() {
        let path = map.path
        let chevrons = CGMutablePath()
        let flight = CGMutablePath()
        var portals: [CGPoint] = []
        for (a, b) in zip(path, path.dropFirst()) {
            let dx = b.x - a.x, dy = b.y - a.y
            let k = max(abs(dx), abs(dy))
            if (dx == 0 || dy == 0) && k > 1 {
                let ux = CGFloat(dx.signum()), uy = CGFloat(dy.signum())
                let ca = center(a), cb = center(b)
                let m = CGPoint(x: (ca.x + cb.x) / 2, y: (ca.y + cb.y) / 2)
                let s = Self.px * 0.16
                for j in 0..<k {
                    let off = (CGFloat(j) - CGFloat(k - 1) / 2) * Self.px * 0.3
                    let cx = m.x + ux * off, cy = m.y + uy * off
                    let back = CGPoint(x: cx - ux * s, y: cy - uy * s)
                    chevrons.move(to: CGPoint(x: back.x - uy * s * 1.3, y: back.y + ux * s * 1.3))
                    chevrons.addLine(to: CGPoint(x: cx + ux * s, y: cy + uy * s))
                    chevrons.addLine(to: CGPoint(x: back.x + uy * s * 1.3, y: back.y - ux * s * 1.3))
                }
            } else if Self.isJump(a, b) {
                let ca = center(a), cb = center(b)
                let n = Int(hypot(cb.x - ca.x, cb.y - ca.y) / (Self.px * 0.45))
                if n > 3 {
                    for i in 2..<(n - 1) {
                        let q = CGPoint(x: ca.x + (cb.x - ca.x) * CGFloat(i) / CGFloat(n), y: ca.y + (cb.y - ca.y) * CGFloat(i) / CGFloat(n))
                        flight.addEllipse(in: CGRect(x: q.x - 4, y: q.y - 4, width: 8, height: 8))
                    }
                }
                portals += [ca, cb]
            }
        }
        withGlow(Self.fastColor, blur: 6) {
            ctx.addPath(chevrons)
            ctx.setStrokeColor(Self.fastColor)
            ctx.setLineWidth(6)
            ctx.strokePath()
        }
        withGlow(Self.jumpColor, blur: 5) {
            ctx.addPath(flight)
            ctx.setFillColor(Self.jumpColor.copy(alpha: 0.75) ?? Self.jumpColor)
            ctx.fillPath()
        }
        for c in portals {
            withGlow(Self.jumpColor, blur: 6) {
                for i in 0..<3 {
                    let r = Self.px * (0.25 + 0.12 * CGFloat(i))
                    ctx.addPath(circle(c, r))
                }
                ctx.setStrokeColor(Self.jumpColor)
                ctx.setLineWidth(4)
                ctx.strokePath()
            }
        }
        startAndFinish()
    }

    func startAndFinish() {
        let path = map.path
        guard path.count > 1 else { return }
        // start: an arrow in walking direction on the first cell
        let a = center(path[0]), b = center(path[1])
        let len = max(1, hypot(b.x - a.x, b.y - a.y))
        let ux = (b.x - a.x) / len, uy = (b.y - a.y) / len
        let s = Self.px * 0.22
        let arrow = CGMutablePath()
        arrow.move(to: CGPoint(x: a.x + ux * s, y: a.y + uy * s))
        arrow.addLine(to: CGPoint(x: a.x - ux * s - uy * s, y: a.y - uy * s + ux * s))
        arrow.addLine(to: CGPoint(x: a.x - ux * s * 0.4, y: a.y - uy * s * 0.4))
        arrow.addLine(to: CGPoint(x: a.x - ux * s + uy * s, y: a.y - uy * s - ux * s))
        arrow.closeSubpath()
        withGlow(rgb(120, 255, 140), blur: 6) {
            ctx.addPath(arrow)
            ctx.setFillColor(rgb(150, 255, 160, 0.9))
            ctx.fillPath()
        }
        // finish: a chequered disc on the last cell
        let f = center(path[path.count - 1])
        let r = Self.px * 0.3, sq = r / 2
        ctx.saveGState()
        ctx.addPath(circle(f, r))
        ctx.clip()
        ctx.setFillColor(rgb(245, 245, 245, 0.9))
        ctx.fill(CGRect(x: f.x - r, y: f.y - r, width: 2 * r, height: 2 * r))
        ctx.setFillColor(rgb(20, 20, 20, 0.9))
        for i in 0..<4 {
            for j in 0..<4 where (i + j) % 2 == 0 {
                ctx.fill(CGRect(x: f.x - r + CGFloat(i) * sq, y: f.y - r + CGFloat(j) * sq, width: sq, height: sq))
            }
        }
        ctx.restoreGState()
    }
}

extension CustomMap {
    /// The cell lies on the board (decorations outside it are not drawn).
    func isInsideBoard(_ c: GridPoint) -> Bool {
        (0..<Board.cells).contains(c.x) && (0..<Board.cells).contains(c.y)
    }
}
#endif
