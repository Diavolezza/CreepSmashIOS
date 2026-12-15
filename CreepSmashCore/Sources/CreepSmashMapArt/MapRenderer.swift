#if canImport(CoreGraphics)
import CoreGraphics
import CreepSmashCore
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Draws the background of an own map: world, track, special sections, obstacles – in the look of the
/// built-in maps (`tools/maps/generate.py`). The app draws a map once into an image and caches it, so
/// playing costs no more than on a built-in map.
///
/// The same map always gives the same picture (the random details are seeded from the map id).
public enum MapRenderer {
    /// Raise when the look changes, so cached pictures are drawn again.
    public static let version = 5
    /// Size of the built-in backgrounds.
    public static let fullSize = 960
    /// Size of the small pictures on the map cards (`_small` assets).
    public static let thumbnailSize = 480

    /// Drawing space: 16 cells of 60 units (as generate.py), scaled to the requested size.
    static let canvas: CGFloat = 960
    private static let drawing = NSLock()
    static let px: CGFloat = 60

    /// The picture of a map, `size` × `size` pixels (1…4096; nil otherwise). Start arrow and finish disc
    /// only with `startAndFinish` (the editor); the pictures in lists and games have none, as the built-in
    /// maps.
    public static func render(_ map: CustomMap, size: Int = fullSize, startAndFinish: Bool = false) -> CGImage? {
        // One picture at a time: Core Graphics blends small translucent shapes differently while other
        // contexts draw on other threads (seen as speckled maps in the file thumbnails, which the system
        // asks for in parallel).
        drawing.lock()
        defer { drawing.unlock() }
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
        var painter = Painter(ctx: ctx, map: map, scale: scale, rng: SplitMix(seed: seed.value), startAndFinish: startAndFinish)
        painter.draw()
        return ctx.makeImage()
    }

    /// PNG data of a picture (for the cache and the comparison pictures).
    public static func pngData(_ image: CGImage) -> Data? { encode(image, type: UTType.png.identifier, quality: nil) }

    /// JPEG data of a picture.
    public static func jpegData(_ image: CGImage, quality: Double = 0.9) -> Data? {
        encode(image, type: UTType.jpeg.identifier, quality: quality)
    }

    /// Where the track leaves the board at an end cell on the edge (nil: the cell is not on the edge).
    /// Straight on when the last step leads out (also into a corner), otherwise straight out over the
    /// edge the cell lies on, so the track never runs on past its last cell.
    static func trackExit(_ cell: GridPoint, from neighbour: GridPoint) -> (Int, Int)? {
        let last = Board.cells - 1
        guard cell.x == 0 || cell.y == 0 || cell.x == last || cell.y == last else { return nil }
        let dx = (cell.x - neighbour.x).signum(), dy = (cell.y - neighbour.y).signum()
        let next = GridPoint(x: cell.x + dx, y: cell.y + dy)
        if (dx == 0) != (dy == 0), !(0...last).contains(next.x) || !(0...last).contains(next.y) { return (dx, dy) }
        if cell.y == last { return (0, 1) }
        if cell.y == 0 { return (0, -1) }
        if cell.x == 0 { return (-1, 0) }
        return (1, 0)
    }

    private static func encode(_ image: CGImage, type: String, quality: Double?) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, type as CFString, 1, nil) else { return nil }
        let options = quality.map { [kCGImageDestinationLossyCompressionQuality: $0] as CFDictionary }
        CGImageDestinationAddImage(dest, image, options)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}

/// Look of a world's track.
private struct TrackStyle {
    var fill: CGColor
    var rim: CGColor
    var rimGlow: CGColor?
    var rimWidth: CGFloat
    /// Track width in cells.
    var width: CGFloat = 0.86
    /// Texture inside the track: colour painted where a fine noise is bright.
    var texture: CGColor?
}

private func rgb(_ r: Int, _ g: Int, _ b: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: a)
}

private struct Painter {
    let ctx: CGContext
    let map: CustomMap
    let scale: CGFloat
    var rng: SplitMix
    let startAndFinish: Bool

    static let size = MapRenderer.canvas
    static let px = MapRenderer.px
    static let fastColor = rgb(255, 205, 40)
    static let jumpColor = rgb(235, 90, 255)

    var style: TrackStyle {
        switch map.world {
        case .meadow:   // dirt path
            TrackStyle(fill: rgb(150, 112, 70), rim: rgb(190, 168, 116), rimGlow: nil, rimWidth: 7, width: 0.9,
                       texture: rgb(120, 88, 52))
        case .space:    // space lane (asteroiden, wurmloch)
            TrackStyle(fill: rgb(8, 8, 16), rim: rgb(120, 255, 210), rimGlow: rgb(60, 255, 190), rimWidth: 3, width: 0.8)
        case .ocean:    // water channel with a sandy bank
            TrackStyle(fill: rgb(30, 120, 175), rim: rgb(196, 178, 128), rimGlow: nil, rimWidth: 6, width: 0.88,
                       texture: rgb(120, 210, 235))
        case .volcano:  // ash road with glowing edges
            TrackStyle(fill: rgb(52, 48, 48), rim: rgb(255, 120, 20), rimGlow: rgb(255, 70, 0), rimWidth: 3,
                       texture: rgb(28, 24, 24))
        case .polar:    // ice track
            TrackStyle(fill: rgb(40, 84, 120), rim: rgb(220, 250, 255), rimGlow: rgb(150, 230, 255), rimWidth: 3,
                       texture: rgb(110, 170, 210))
        case .circuit:  // copper trace (platine)
            TrackStyle(fill: rgb(16, 12, 6), rim: rgb(205, 135, 60), rimGlow: nil, rimWidth: 5, width: 0.84)
        }
    }

    mutating func draw() {
        switch map.world {
        case .meadow: meadow()
        case .space: space()
        case .ocean: ocean()
        case .volcano: volcano()
        case .polar: polar()
        case .circuit: circuit()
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
        guard let (dx, dy) = MapRenderer.trackExit(cell, from: neighbour) else { return nil }
        let c = center(cell)
        return CGPoint(x: c.x + CGFloat(dx) * Self.px, y: c.y + CGFloat(dy) * Self.px)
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

    // MARK: Worlds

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

    mutating func space() {
        fill(rgb(6, 6, 13))
        noiseTint(cells: 5, rgb(150, 55, 30), alpha: 0.45)
        noiseTint(cells: 7, rgb(40, 50, 160), alpha: 0.4)
        noiseTint(cells: 4, rgb(6, 6, 13), alpha: 0.6)
        dots(count: 500, radius: 0.6...1.8, color: rgb(255, 255, 255), alpha: 0.4...1)
        dots(count: 25, radius: 2...3, color: rgb(255, 240, 210), alpha: 0.7...1)
    }

    mutating func ocean() {
        gradient(rgb(10, 60, 112), rgb(3, 20, 54))
        noiseTint(cells: 6, rgb(20, 90, 140), alpha: 0.35)
        noiseTint(cells: 30, rgb(120, 200, 230), alpha: 0.12)
        // bubbles
        ctx.setLineWidth(2)
        for _ in 0..<110 {
            let p = CGPoint(x: random(0...Self.size), y: random(0...Self.size)), r = [3, 4, 6, 8][randomInt(4)] as CGFloat
            ctx.setStrokeColor(rgb(150, 220, 255, random(0.2...0.45)))
            ctx.strokeEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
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
        noiseTint(cells: 24, rgb(40, 66, 90), alpha: 0.4)   // drifts of snow
    }

    mutating func circuit() {
        fill(rgb(10, 58, 30))
        noiseTint(cells: 6, rgb(16, 80, 40), alpha: 0.4)
        // conductor traces with vias, as on the platine map
        let traces = CGMutablePath(), vias = CGMutablePath()
        for _ in 0..<90 {
            var p = CGPoint(x: CGFloat(randomInt(16)) * Self.px + Self.px / 2, y: CGFloat(randomInt(16)) * Self.px + Self.px / 2)
            traces.move(to: p)
            for _ in 0..<(2 + randomInt(3)) {
                let d = CGFloat((randomInt(2) == 0 ? -1 : 1) * (1 + randomInt(3))) * Self.px / 2
                p = randomInt(2) == 0 ? CGPoint(x: p.x + d, y: p.y) : CGPoint(x: p.x, y: p.y + d)
                traces.addLine(to: p)
            }
            vias.addPath(circle(p, 7))
        }
        ctx.setLineCap(.butt)
        ctx.setLineJoin(.miter)
        ctx.addPath(traces)
        ctx.setStrokeColor(rgb(60, 160, 90, 0.45))
        ctx.setLineWidth(4)
        ctx.strokePath()
        ctx.addPath(vias)
        ctx.setLineWidth(3)
        ctx.strokePath()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
    }

    // MARK: Track

    mutating func track() {
        let s = style
        let path = trackPath
        let width = Self.px * s.width
        if map.world == .circuit {   // square corners like a printed trace
            ctx.setLineJoin(.miter)
        }
        withGlow(s.rimGlow, blur: 10) {
            ctx.addPath(path)
            ctx.setStrokeColor(s.rim)
            ctx.setLineWidth(width + 2 * s.rimWidth)
            ctx.strokePath()
        }
        ctx.addPath(path)
        ctx.setStrokeColor(s.fill)
        ctx.setLineWidth(width)
        ctx.strokePath()
        if let texture = s.texture {
            let inner = path.copy(strokingWithWidth: width, lineCap: .round, lineJoin: map.world == .circuit ? .miter : .round,
                                  miterLimit: 10)
            noiseTint(cells: 40, texture, alpha: 0.35, clipTo: inner)
        }
        ctx.setLineJoin(.round)
    }

    // MARK: Obstacles

    mutating func objects() {
        // Plain blocked cells get the look of slot 1; sorted, so the random details do not depend on set order.
        let cells = map.allBlocked.filter(map.isInsideBoard).sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        for cell in cells {
            drawObject(slot: map.decorations[cell] ?? 1, at: center(cell))
        }
    }

    mutating func drawObject(slot: Int, at c: CGPoint) {
        switch (map.world, slot) {
        case (.meadow, 1): tree(c)
        case (.meadow, 2): bush(c)
        case (.meadow, 3): rock(c, rgb(126, 124, 118), rgb(180, 178, 170))
        case (.meadow, _): pond(c)
        case (.space, 1): asteroid(c)
        case (.space, 2): satellite(c)
        case (.space, 3): planet(c)
        case (.space, _): wreck(c)
        case (.ocean, 1): reef(c)
        case (.ocean, 2): coral(c)
        case (.ocean, 3): buoy(c)
        case (.ocean, _): shipwreck(c)
        case (.volcano, 1): lavaPool(c)
        case (.volcano, 2): crater(c)
        case (.volcano, 3): rock(c, rgb(64, 56, 54), rgb(104, 94, 90))
        case (.volcano, _): smokestack(c)
        case (.polar, 1): iceberg(c)
        case (.polar, 2): igloo(c)
        case (.polar, 3): snowPile(c)
        case (.polar, _): penguin(c)
        case (.circuit, 1): chip(c)
        case (.circuit, 2): capacitor(c)
        case (.circuit, 3): resistor(c)
        case (.circuit, _): solderPad(c)
        }
    }

    func circle(_ c: CGPoint, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r), transform: nil)
    }

    func ellipse(_ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: c.x - rx, y: c.y - ry, width: 2 * rx, height: 2 * ry), transform: nil)
    }

    func fill(_ path: CGPath, _ color: CGColor, glow: CGColor? = nil, blur: CGFloat = 8) {
        withGlow(glow, blur: blur) {
            ctx.addPath(path)
            ctx.setFillColor(color)
            ctx.fillPath()
        }
    }

    func stroke(_ path: CGPath, _ color: CGColor, width: CGFloat, glow: CGColor? = nil, blur: CGFloat = 8) {
        withGlow(glow, blur: blur) {
            ctx.addPath(path)
            ctx.setStrokeColor(color)
            ctx.setLineWidth(width)
            ctx.strokePath()
        }
    }

    /// Soft dark shadow below an object.
    func shadow(_ c: CGPoint, _ r: CGFloat, alpha: CGFloat = 0.35) {
        fill(circle(CGPoint(x: c.x + 4, y: c.y + 6), r), rgb(0, 0, 0, alpha), glow: rgb(0, 0, 0, 0.6))
    }

    /// An irregular polygon around c.
    mutating func blob(_ c: CGPoint, corners: Int, radius: ClosedRange<CGFloat>) -> [CGPoint] {
        (0..<corners).map { i in
            let a = CGFloat(i) / CGFloat(corners) * 2 * .pi
            let d = Self.px * random(radius)
            return CGPoint(x: c.x + cos(a) * d, y: c.y + sin(a) * d)
        }
    }

    func polygon(_ points: [CGPoint]) -> CGPath {
        let p = CGMutablePath()
        p.addLines(between: points)
        p.closeSubpath()
        return p
    }

    /// The same polygon shrunk towards c and moved up left: the lit top of a rock.
    func top(_ points: [CGPoint], _ c: CGPoint, _ k: CGFloat = 0.45) -> CGPath {
        polygon(points.map { CGPoint(x: $0.x - ($0.x - c.x) * k - 6, y: $0.y - ($0.y - c.y) * k - 8) })
    }

    // meadow

    mutating func tree(_ c: CGPoint) {
        let r = Self.px * 0.42
        shadow(c, r)
        let crown = CGMutablePath()
        for i in 0..<4 {
            let a = CGFloat(i) * .pi / 2 + random(0...0.6)
            crown.addPath(circle(CGPoint(x: c.x + cos(a) * r * 0.32, y: c.y + sin(a) * r * 0.32), r * random(0.55...0.68)))
        }
        fill(crown, rgb(38, 112, 44))
        fill(circle(CGPoint(x: c.x - r * 0.22, y: c.y - r * 0.22), r * 0.32), rgb(92, 170, 70))
    }

    /// A low, round clump of leaves with flowers: lobes around a centre, dark outline, light tops.
    mutating func bush(_ c: CGPoint) {
        let r = Self.px * 0.4
        shadow(c, r * 0.95)
        var lobes: [(center: CGPoint, radius: CGFloat)] = []
        let turn = random(0...1)
        for i in 0..<7 {
            let a = (CGFloat(i) + turn) / 7 * 2 * .pi
            lobes.append((CGPoint(x: c.x + cos(a) * r * 0.58, y: c.y + sin(a) * r * 0.58), r * random(0.36...0.44)))
        }
        lobes.append((c, r * 0.5))
        let clump = CGMutablePath()
        for lobe in lobes { clump.addPath(circle(lobe.center, lobe.radius)) }
        stroke(clump, rgb(16, 56, 22), width: 4)
        fill(clump, rgb(46, 118, 48))
        // light on the lobes facing the top left
        for lobe in lobes where (lobe.center.x - c.x) + (lobe.center.y - c.y) <= 2 {
            fill(circle(CGPoint(x: lobe.center.x - lobe.radius * 0.25, y: lobe.center.y - lobe.radius * 0.3), lobe.radius * 0.5),
                 rgb(88, 164, 72))
        }
        for _ in 0..<4 {   // small white flowers
            let p = CGPoint(x: c.x + random(-r * 0.6...r * 0.6), y: c.y + random(-r * 0.6...r * 0.6))
            let petals = CGMutablePath()
            for k in 0..<4 {
                let a = CGFloat(k) * .pi / 2 + 0.4
                petals.addPath(circle(CGPoint(x: p.x + cos(a) * 2.2, y: p.y + sin(a) * 2.2), 1.8))
            }
            fill(petals, rgb(250, 248, 240))
            fill(circle(p, 1.3), rgb(250, 200, 60))
        }
    }

    mutating func rock(_ c: CGPoint, _ color: CGColor, _ light: CGColor) {
        let points = blob(c, corners: 9, radius: 0.34...0.46)
        shadow(c, Self.px * 0.4)
        fill(polygon(points), color)
        ctx.saveGState()
        ctx.setAlpha(0.7)
        fill(top(points, c), light)
        ctx.restoreGState()
    }

    func pond(_ c: CGPoint) {
        fill(ellipse(c, Self.px * 0.46, Self.px * 0.38), rgb(120, 104, 70))
        fill(ellipse(c, Self.px * 0.4, Self.px * 0.32), rgb(40, 110, 170))
        fill(ellipse(CGPoint(x: c.x - 6, y: c.y - 6), Self.px * 0.18, Self.px * 0.08), rgb(170, 220, 245, 0.6))
        // a water lily leaf
        let leaf = CGMutablePath()
        let l = CGPoint(x: c.x + 8, y: c.y + 6)
        leaf.move(to: l)
        leaf.addArc(center: l, radius: 8, startAngle: 0.5, endAngle: 2 * .pi, clockwise: false)
        leaf.closeSubpath()
        fill(leaf, rgb(60, 150, 60))
    }

    // space

    mutating func asteroid(_ c: CGPoint) {
        let points = blob(c, corners: 10, radius: 0.34...0.47)
        fill(polygon(points), rgb(105, 96, 92))
        stroke(polygon(points), rgb(150, 142, 136), width: 2)
        for _ in 0..<3 {
            let q = CGPoint(x: c.x + random(-11...11), y: c.y + random(-11...11))
            stroke(circle(q, random(3...6)), rgb(60, 54, 52), width: 3)
        }
    }

    func satellite(_ c: CGPoint) {
        let panel = CGSize(width: 17, height: 13)
        for side in [-1, 1] as [CGFloat] {
            let r = CGRect(x: c.x + side * 13 - (side < 0 ? panel.width : 0), y: c.y - panel.height / 2,
                           width: panel.width, height: panel.height)
            stroke(CGPath(rect: CGRect(x: min(c.x, r.midX), y: c.y - 1, width: abs(r.midX - c.x), height: 2), transform: nil),
                   rgb(180, 180, 190), width: 2)
            fill(CGPath(rect: r, transform: nil), rgb(40, 70, 160))
            let grid = CGMutablePath()
            for k in 1..<3 { grid.move(to: CGPoint(x: r.minX + r.width * CGFloat(k) / 3, y: r.minY))
                grid.addLine(to: CGPoint(x: r.minX + r.width * CGFloat(k) / 3, y: r.maxY)) }
            grid.move(to: CGPoint(x: r.minX, y: r.midY))
            grid.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            stroke(grid, rgb(120, 170, 255), width: 1)
        }
        fill(CGPath(roundedRect: CGRect(x: c.x - 10, y: c.y - 10, width: 20, height: 20), cornerWidth: 3, cornerHeight: 3,
                    transform: nil), rgb(214, 170, 60))
        stroke(CGPath(rect: CGRect(x: c.x - 10, y: c.y - 10, width: 20, height: 20), transform: nil), rgb(250, 220, 120), width: 1.5)
        let antenna = CGMutablePath()
        antenna.move(to: c)
        antenna.addLine(to: CGPoint(x: c.x + 4, y: c.y - 20))
        stroke(antenna, rgb(220, 220, 230), width: 2)
        fill(circle(CGPoint(x: c.x + 4, y: c.y - 21), 3), rgb(255, 80, 80), glow: rgb(255, 60, 60))
    }

    mutating func planet(_ c: CGPoint) {
        let r = Self.px * 0.3
        let colors = [(rgb(220, 140, 70), rgb(250, 200, 130)), (rgb(70, 120, 210), rgb(150, 200, 255)),
                      (rgb(170, 90, 200), rgb(230, 170, 250))][randomInt(3)]
        let ring = ellipse(c, r * 1.6, r * 0.45)
        ctx.saveGState()   // back half of the ring
        ctx.clip(to: CGRect(x: c.x - 2 * r, y: c.y - r, width: 4 * r, height: r))
        stroke(ring, rgb(230, 210, 170, 0.8), width: 3)
        ctx.restoreGState()
        fill(circle(c, r), colors.0, glow: colors.0.copy(alpha: 0.6), blur: 10)
        fill(circle(CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.3), r * 0.45), colors.1.copy(alpha: 0.6) ?? colors.1)
        ctx.saveGState()   // front half
        ctx.clip(to: CGRect(x: c.x - 2 * r, y: c.y, width: 4 * r, height: r))
        stroke(ring, rgb(230, 210, 170, 0.9), width: 3)
        ctx.restoreGState()
    }

    mutating func wreck(_ c: CGPoint) {
        for k in 0..<3 {
            let q = CGPoint(x: c.x + random(-12...12), y: c.y + random(-12...12))
            let points = blob(q, corners: 4 + k, radius: 0.12...0.24)
            fill(polygon(points), rgb(70 + 15 * k, 74 + 15 * k, 84 + 15 * k))
            stroke(polygon(points), rgb(150, 156, 170), width: 1.5)
        }
        for _ in 0..<3 {
            fill(circle(CGPoint(x: c.x + random(-14...14), y: c.y + random(-14...14)), 2.5), rgb(255, 160, 60),
                 glow: rgb(255, 110, 20), blur: 6)
        }
    }

    // ocean

    mutating func reef(_ c: CGPoint) {
        let points = blob(c, corners: 8, radius: 0.3...0.42)
        fill(polygon(points), rgb(70, 60, 70))
        let spheres = CGMutablePath()
        for _ in 0..<7 {
            spheres.addPath(circle(CGPoint(x: c.x + random(-14...14), y: c.y + random(-14...14)), Self.px * random(0.08...0.14)))
        }
        fill(spheres, rgb(255, 110, 170), glow: rgb(255, 60, 140), blur: 6)
    }

    mutating func coral(_ c: CGPoint) {
        let branches = CGMutablePath()
        for i in 0..<5 {
            var a = CGFloat(i) / 5 * 2 * .pi + random(-0.3...0.3)
            var p = c
            branches.move(to: p)
            for _ in 0..<3 {
                a += random(-0.5...0.5)
                p = CGPoint(x: p.x + cos(a) * 8, y: p.y + sin(a) * 8)
                branches.addLine(to: p)
            }
        }
        stroke(branches, rgb(255, 120, 60), width: 5, glow: rgb(255, 90, 40, 0.7), blur: 6)
        stroke(branches, rgb(255, 190, 120), width: 2)
    }

    func buoy(_ c: CGPoint) {
        stroke(circle(c, 22), rgb(200, 240, 255, 0.35), width: 2)   // ripple
        fill(circle(c, 15), rgb(220, 40, 40))
        stroke(circle(c, 10), rgb(245, 245, 245), width: 5)
        fill(circle(c, 4), rgb(255, 240, 150), glow: rgb(255, 230, 100), blur: 8)
    }

    /// A wooden hull lying at an angle, its stern sunk in the sand and water, the mast broken off beside it.
    mutating func shipwreck(_ c: CGPoint) {
        let angle = random(-0.5...0.5) - 0.35
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: angle)
        let hull = CGMutablePath()   // bow to the right
        hull.move(to: CGPoint(x: -22, y: -9))
        hull.addLine(to: CGPoint(x: 8, y: -10))
        hull.addQuadCurve(to: CGPoint(x: 27, y: 0), control: CGPoint(x: 22, y: -9))
        hull.addQuadCurve(to: CGPoint(x: 8, y: 10), control: CGPoint(x: 22, y: 9))
        hull.addLine(to: CGPoint(x: -22, y: 9))
        hull.addQuadCurve(to: CGPoint(x: -22, y: -9), control: CGPoint(x: -28, y: 0))
        hull.closeSubpath()
        fill(ellipse(CGPoint(x: 2, y: 3), 30, 15), rgb(196, 178, 128, 0.35), glow: rgb(196, 178, 128, 0.4), blur: 6)  // sand
        fill(hull, rgb(84, 52, 26))
        // deck with planks, inside the hull
        var deckTransform = CGAffineTransform(scaleX: 0.82, y: 0.62)
        let deck = hull.copy(using: &deckTransform) ?? hull
        fill(deck, rgb(132, 92, 52))
        let planks = CGMutablePath()
        for y in [-3, 0, 3] as [CGFloat] { planks.move(to: CGPoint(x: -19, y: y)); planks.addLine(to: CGPoint(x: 17, y: y)) }
        ctx.saveGState()
        ctx.addPath(deck)
        ctx.clip()
        stroke(planks, rgb(92, 60, 30), width: 1.2)
        ctx.restoreGState()
        // a hole broken into the deck
        fill(polygon([CGPoint(x: 0, y: -5), CGPoint(x: 5, y: -2), CGPoint(x: 3, y: 1), CGPoint(x: 7, y: 4),
                      CGPoint(x: 1, y: 5), CGPoint(x: -3, y: 2), CGPoint(x: -2, y: -2)]), rgb(26, 20, 16))
        stroke(hull, rgb(160, 118, 72), width: 1.5)
        // the mast, broken off: a stump on deck, the rest lying across the side
        fill(circle(CGPoint(x: 10, y: 0), 2.8), rgb(70, 44, 22))
        let mast = CGMutablePath()
        mast.move(to: CGPoint(x: 12, y: 3))
        mast.addLine(to: CGPoint(x: 20, y: 22))
        mast.move(to: CGPoint(x: 13, y: 15))
        mast.addLine(to: CGPoint(x: 22, y: 12))
        stroke(mast, rgb(176, 136, 84), width: 3)
        // the stern under water
        ctx.saveGState()
        ctx.addPath(hull)
        ctx.clip()
        if let water = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: [rgb(20, 90, 140, 0.85), rgb(20, 90, 140, 0)] as CFArray, locations: [0, 1]) {
            ctx.drawLinearGradient(water, start: CGPoint(x: -24, y: 0), end: CGPoint(x: -4, y: 0), options: [])
        }
        ctx.restoreGState()
        let ripple = CGMutablePath()
        ripple.move(to: CGPoint(x: -9, y: -12))
        ripple.addQuadCurve(to: CGPoint(x: -9, y: 12), control: CGPoint(x: -4, y: 0))
        stroke(ripple, rgb(190, 235, 255, 0.6), width: 1.5)
        ctx.restoreGState()
    }

        // volcano

    func lavaPool(_ c: CGPoint) {
        fill(ellipse(c, Self.px * 0.44, Self.px * 0.38), rgb(70, 40, 30))
        fill(ellipse(c, Self.px * 0.36, Self.px * 0.3), rgb(255, 140, 30), glow: rgb(255, 80, 0), blur: 16)
        fill(ellipse(CGPoint(x: c.x - 4, y: c.y - 3), Self.px * 0.16, Self.px * 0.12), rgb(255, 225, 130))
    }

    func crater(_ c: CGPoint) {
        let r = Self.px * 0.42
        fill(circle(c, r), rgb(90, 70, 60), glow: rgb(0, 0, 0, 0.5), blur: 6)
        fill(ellipse(CGPoint(x: c.x + 2, y: c.y + 2), r * 0.7, r * 0.64), rgb(24, 18, 18))
        fill(circle(CGPoint(x: c.x + 3, y: c.y + 4), r * 0.22), rgb(255, 120, 20), glow: rgb(255, 70, 0), blur: 10)
    }

    mutating func smokestack(_ c: CGPoint) {
        fill(circle(c, Self.px * 0.3), rgb(54, 46, 44))
        fill(circle(c, Self.px * 0.16), rgb(20, 14, 14))
        fill(circle(c, Self.px * 0.08), rgb(255, 120, 20), glow: rgb(255, 70, 0), blur: 8)
        // smoke drifting up and to the side
        var p = c
        for k in 0..<4 {
            p = CGPoint(x: p.x + random(2...7), y: p.y - random(7...11))
            fill(circle(p, 6 + CGFloat(k) * 2.5), rgb(160, 150, 150, 0.45 - CGFloat(k) * 0.08))
        }
    }

    // polar

    mutating func iceberg(_ c: CGPoint) {
        let points = blob(c, corners: 7, radius: 0.34...0.46)
        fill(polygon(points), rgb(150, 200, 230), glow: rgb(150, 220, 255, 0.6), blur: 6)
        fill(top(points, c, 0.35), rgb(235, 248, 255))
        stroke(polygon(points), rgb(210, 240, 255), width: 1.5)
    }

    func igloo(_ c: CGPoint) {
        let r = Self.px * 0.38
        shadow(c, r, alpha: 0.3)
        fill(circle(c, r), rgb(235, 244, 252))
        let blocks = CGMutablePath()
        for k in 1...2 { blocks.addPath(circle(c, r * CGFloat(k) / 3)) }
        for i in 0..<8 {
            let a = CGFloat(i) * .pi / 4
            blocks.move(to: CGPoint(x: c.x + cos(a) * r / 3, y: c.y + sin(a) * r / 3))
            blocks.addLine(to: CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r))
        }
        stroke(blocks, rgb(170, 195, 220), width: 1.5)
        // entrance tunnel, facing down
        fill(CGPath(roundedRect: CGRect(x: c.x - 7, y: c.y + r - 6, width: 14, height: 12), cornerWidth: 5, cornerHeight: 5,
                    transform: nil), rgb(225, 236, 248))
        fill(ellipse(CGPoint(x: c.x, y: c.y + r + 3), 4.5, 3), rgb(30, 40, 60))
    }

    mutating func snowPile(_ c: CGPoint) {
        shadow(c, Self.px * 0.34, alpha: 0.25)
        let snow = CGMutablePath()
        for _ in 0..<6 {
            snow.addPath(circle(CGPoint(x: c.x + random(-11...11), y: c.y + random(-9...9)), Self.px * random(0.14...0.22)))
        }
        fill(snow, rgb(232, 242, 252))
        fill(circle(CGPoint(x: c.x - 5, y: c.y - 6), Self.px * 0.12), rgb(255, 255, 255))
    }

    /// An upright penguin seen from the front: black back and head, white belly and face, orange beak and feet.
    func penguin(_ c: CGPoint) {
        let black = rgb(22, 24, 32)
        fill(ellipse(CGPoint(x: c.x + 2, y: c.y + 23), 15, 4), rgb(0, 0, 0, 0.35))   // shadow on the snow
        for side in [-1, 1] as [CGFloat] {   // feet
            fill(ellipse(CGPoint(x: c.x + side * 6, y: c.y + 22), 5.5, 2.6), rgb(255, 150, 30))
        }
        for side in [-1, 1] as [CGFloat] {   // flippers, a little away from the body
            ctx.saveGState()
            ctx.translateBy(x: c.x + side * 13, y: c.y + 4)
            ctx.rotate(by: side * 0.35)
            fill(ellipse(.zero, 4, 11), black, glow: rgb(190, 225, 255, 0.5), blur: 5)
            ctx.restoreGState()
        }
        // body and head with a light rim, so the black stands out against the night sky
        let body = CGMutablePath()
        body.addPath(ellipse(CGPoint(x: c.x, y: c.y + 5), 13, 18))
        body.addPath(circle(CGPoint(x: c.x, y: c.y - 13), 10))
        fill(body, black, glow: rgb(190, 225, 255, 0.6), blur: 6)
        fill(ellipse(CGPoint(x: c.x, y: c.y + 8), 9, 13.5), rgb(246, 246, 250))   // belly
        let face = CGMutablePath()
        face.addPath(circle(CGPoint(x: c.x - 4, y: c.y - 12), 4.2))
        face.addPath(circle(CGPoint(x: c.x + 4, y: c.y - 12), 4.2))
        fill(face, rgb(246, 246, 250))
        for side in [-1, 1] as [CGFloat] {   // eyes
            fill(circle(CGPoint(x: c.x + side * 4, y: c.y - 13), 1.7), black)
        }
        fill(polygon([CGPoint(x: c.x - 3.5, y: c.y - 10), CGPoint(x: c.x + 3.5, y: c.y - 10), CGPoint(x: c.x, y: c.y - 4.5)]),
             rgb(255, 150, 30))   // beak
    }

        // circuit

    func chip(_ c: CGPoint) {
        let r = CGRect(x: c.x - 24, y: c.y - 24, width: 48, height: 48)
        let pins = CGMutablePath()
        for k in 0..<3 {
            let x = r.minX + 9 + CGFloat(k) * 15
            pins.addRect(CGRect(x: x - 3, y: r.minY - 6, width: 6, height: 6))
            pins.addRect(CGRect(x: x - 3, y: r.maxY, width: 6, height: 6))
        }
        fill(pins, rgb(200, 200, 200))
        fill(CGPath(rect: r, transform: nil), rgb(20, 20, 22))
        fill(circle(CGPoint(x: r.minX + 7, y: r.minY + 7), 2.5), rgb(70, 70, 76))
    }

    func capacitor(_ c: CGPoint) {
        shadow(c, 18, alpha: 0.3)
        fill(circle(c, 18), rgb(30, 60, 140))
        fill(circle(c, 14), rgb(190, 196, 206))
        let cross = CGMutablePath()
        cross.move(to: CGPoint(x: c.x - 8, y: c.y)); cross.addLine(to: CGPoint(x: c.x + 8, y: c.y))
        cross.move(to: CGPoint(x: c.x, y: c.y - 8)); cross.addLine(to: CGPoint(x: c.x, y: c.y + 8))
        stroke(cross, rgb(130, 136, 146), width: 2)
        // minus stripe on the side
        ctx.saveGState()
        ctx.addPath(circle(c, 18))
        ctx.clip()
        ctx.setFillColor(rgb(200, 210, 230))
        ctx.fill(CGRect(x: c.x + 12, y: c.y - 18, width: 6, height: 36))
        ctx.restoreGState()
    }

    mutating func resistor(_ c: CGPoint) {
        let vertical = randomInt(2) == 0
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        if vertical { ctx.rotate(by: .pi / 2) }
        let leads = CGMutablePath()
        leads.move(to: CGPoint(x: -28, y: 0)); leads.addLine(to: CGPoint(x: 28, y: 0))
        stroke(leads, rgb(190, 190, 195), width: 3)
        fill(CGPath(roundedRect: CGRect(x: -17, y: -7, width: 34, height: 14), cornerWidth: 6, cornerHeight: 6, transform: nil),
             rgb(215, 190, 140))
        for (k, color) in [rgb(140, 70, 30), rgb(20, 20, 20), rgb(220, 40, 40), rgb(200, 160, 40)].enumerated() {
            ctx.setFillColor(color)
            ctx.fill(CGRect(x: -11 + CGFloat(k) * 6 + (k == 3 ? 3 : 0), y: -7, width: 3, height: 14))
        }
        ctx.restoreGState()
    }

    func solderPad(_ c: CGPoint) {
        for dx in [-11, 11] as [CGFloat] {
            for dy in [-11, 11] as [CGFloat] {
                let p = CGPoint(x: c.x + dx, y: c.y + dy)
                fill(circle(p, 8), rgb(210, 212, 216), glow: rgb(255, 255, 255, 0.3), blur: 3)
                fill(circle(p, 3), rgb(20, 30, 20))
            }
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
                // Small and close together, so even four chevrons stay well inside the lane.
                let s = Self.px * 0.12
                for j in 0..<k {
                    let off = (CGFloat(j) - CGFloat(k - 1) / 2) * Self.px * 0.22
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
            ctx.setLineWidth(5)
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
        if startAndFinish { drawStartAndFinish() }
    }

    func drawStartAndFinish() {
        let path = map.path
        guard path.count > 1 else { return }
        // start: an arrow in walking direction on the first cell, at the edge where the track comes in
        var a = center(path[0])
        let ux: CGFloat, uy: CGFloat
        if let (ox, oy) = MapRenderer.trackExit(path[0], from: path[1]) {
            ux = -CGFloat(ox); uy = -CGFloat(oy)
            a = CGPoint(x: a.x - ux * Self.px * 0.2, y: a.y - uy * Self.px * 0.2)
        } else {
            let b = center(path[1])
            let len = max(1, hypot(b.x - a.x, b.y - a.y))
            ux = (b.x - a.x) / len; uy = (b.y - a.y) / len
        }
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
        // finish: a chequered disc on the last cell, at the edge where the track leaves
        var f = center(path[path.count - 1])
        if let (ox, oy) = MapRenderer.trackExit(path[path.count - 1], from: path[path.count - 2]) {
            f = CGPoint(x: f.x + CGFloat(ox) * Self.px * 0.2, y: f.y + CGFloat(oy) * Self.px * 0.2)
        }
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
