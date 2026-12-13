import Foundation
import CoreGraphics
import CoreText

// The pixel canvas the whole fight is drawn on (the web game's `PX` 2D context on a 384x216 canvas).
// Opaque rectangles and sprites are written straight into the buffer; paths, gradients and text go through CoreGraphics
// on the same memory, so both can be mixed freely.

struct RGBA {
    var r: Double, g: Double, b: Double, a: Double
    static let clear = RGBA(r: 0, g: 0, b: 0, a: 0)
}

/// CSS-style colour strings ('#4a86d9', 'rgba(255,245,210,.2)', 'rgb(1,2,3)'), parsed once and cached.
private var colorCache: [String: RGBA] = [:]
func css(_ s: String) -> RGBA {
    if let c = colorCache[s] { return c }
    var out = RGBA(r: 0, g: 0, b: 0, a: 1)
    if s.hasPrefix("#") {
        var h = String(s.dropFirst())
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        if let n = UInt32(h, radix: 16) { out = RGBA(r: Double((n >> 16) & 255), g: Double((n >> 8) & 255), b: Double(n & 255), a: 1) }
    } else if let open = s.firstIndex(of: "("), let close = s.lastIndex(of: ")") {
        let parts = s[s.index(after: open)..<close].split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) ?? 0 }
        if parts.count >= 3 { out = RGBA(r: parts[0], g: parts[1], b: parts[2], a: parts.count > 3 ? parts[3] : 1) }
    }
    colorCache[s] = out
    return out
}
@inline(__always) func packRGBA(_ r: Double, _ g: Double, _ b: Double) -> UInt32 {
    (255 << 24) | (UInt32(max(0, min(255, b))) << 16) | (UInt32(max(0, min(255, g))) << 8) | UInt32(max(0, min(255, r)))
}

/// JavaScript's Math.round (halves round up).
@inline(__always) func jsRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }

final class PixelCanvas {
    let w: Int, h: Int
    let buf: UnsafeMutablePointer<UInt32>
    let ctx: CGContext
    private var fontCache: [Int: CTFont] = [:]
    static let fontName = "PressStart2P-Regular"
    /// Laid-out text by size and string. The HUD draws the same few dozen strings every frame; colour comes from the context.
    private struct LineKey: Hashable { let size: Int; let s: String }
    private var lineCache: [LineKey: (line: CTLine, width: Double)] = [:]

    init(w: Int, h: Int) {
        self.w = w; self.h = h
        buf = UnsafeMutablePointer<UInt32>.allocate(capacity: w * h)
        buf.initialize(repeating: 0xff000000, count: w * h)
        ctx = CGContext(data: buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: CGFloat(h)); ctx.scaleBy(x: 1, y: -1)          // y down, like a canvas
        ctx.interpolationQuality = .none
    }
    deinit { buf.deallocate() }

    // MARK: rectangles (exact pixels)

    func fillRect(_ x: Double, _ y: Double, _ rw: Double, _ rh: Double, _ c: RGBA, alpha: Double = 1) {
        let x0 = max(0, Int(jsRound(x))), y0 = max(0, Int(jsRound(y))), x1 = min(w, Int(jsRound(x + rw))), y1 = min(h, Int(jsRound(y + rh)))
        if x1 <= x0 || y1 <= y0 { return }
        let a = c.a * alpha
        if a >= 0.999 {
            let p = packRGBA(c.r, c.g, c.b)
            for yy in y0..<y1 { let row = buf + yy * w; for xx in x0..<x1 { row[xx] = p } }
        } else if a > 0 {
            let ia = 1 - a, sr = c.r * a, sg = c.g * a, sb = c.b * a
            for yy in y0..<y1 {
                let row = buf + yy * w
                for xx in x0..<x1 {
                    let d = row[xx]
                    let dr = Double(d & 255), dg = Double((d >> 8) & 255), db = Double((d >> 16) & 255)
                    row[xx] = packRGBA(sr + dr * ia, sg + dg * ia, sb + db * ia)
                }
            }
        }
    }
    func fillRect(_ x: Double, _ y: Double, _ rw: Double, _ rh: Double, _ color: String, alpha: Double = 1) { fillRect(x, y, rw, rh, css(color), alpha: alpha) }

    /// Vertical gradient background (the arena sky), written row by row.
    func fillVerticalGradient(stops: [(Double, String)]) {
        let cs = stops.map { ($0.0, css($0.1)) }
        for y in 0..<h {
            let t = Double(y) / Double(max(1, h))
            var lo = cs[0], hi = cs[cs.count - 1]
            for i in 0..<(cs.count - 1) where t >= cs[i].0 && t <= cs[i + 1].0 { lo = cs[i]; hi = cs[i + 1] }
            let k = hi.0 == lo.0 ? 0 : clamp((t - lo.0) / (hi.0 - lo.0), 0, 1)
            let p = packRGBA(lerp(lo.1.r, hi.1.r, k), lerp(lo.1.g, hi.1.g, k), lerp(lo.1.b, hi.1.b, k))
            let row = buf + y * w
            for x in 0..<w { row[x] = p }
        }
    }

    // MARK: paths (CoreGraphics)

    func setFill(_ c: RGBA, alpha: Double = 1) { ctx.setFillColor(red: CGFloat(c.r / 255), green: CGFloat(c.g / 255), blue: CGFloat(c.b / 255), alpha: CGFloat(c.a * alpha)) }
    func fillPolygon(_ pts: [CGPoint], _ c: RGBA, alpha: Double = 1) {
        guard let f = pts.first else { return }
        ctx.setShouldAntialias(true)
        setFill(c, alpha: alpha)
        ctx.beginPath(); ctx.move(to: f); for p in pts.dropFirst() { ctx.addLine(to: p) }; ctx.closePath(); ctx.fillPath()
    }
    func fillEllipse(cx: Double, cy: Double, rx: Double, ry: Double, _ c: RGBA, alpha: Double = 1) {
        ctx.setShouldAntialias(true)
        setFill(c, alpha: alpha)
        ctx.fillEllipse(in: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
    }
    func strokePolygon(_ pts: [CGPoint], _ c: RGBA, width: Double = 1, closed: Bool = true) {
        guard let f = pts.first else { return }
        ctx.setShouldAntialias(true)
        ctx.setStrokeColor(red: CGFloat(c.r / 255), green: CGFloat(c.g / 255), blue: CGFloat(c.b / 255), alpha: CGFloat(c.a))
        ctx.setLineWidth(CGFloat(width))
        ctx.beginPath(); ctx.move(to: f); for p in pts.dropFirst() { ctx.addLine(to: p) }; if closed { ctx.closePath() }; ctx.strokePath()
    }
    func strokeLine(_ a: CGPoint, _ b: CGPoint, _ c: RGBA, width: Double = 1) { strokePolygon([a, b], c, width: width, closed: false) }
    /// Radial vignette: transparent in the middle, tinted at the edge.
    func fillRadialVignette(cx: Double, cy: Double, r0: Double, r1: Double, inner: RGBA, outer: RGBA) {
        let space = CGColorSpaceCreateDeviceRGB()
        let comps: [CGFloat] = [CGFloat(inner.r / 255), CGFloat(inner.g / 255), CGFloat(inner.b / 255), CGFloat(inner.a),
                                CGFloat(outer.r / 255), CGFloat(outer.g / 255), CGFloat(outer.b / 255), CGFloat(outer.a)]
        guard let grad = CGGradient(colorSpace: space, colorComponents: comps, locations: [0, 1], count: 2) else { return }
        ctx.saveGState()
        ctx.drawRadialGradient(grad, startCenter: CGPoint(x: cx, y: cy), startRadius: CGFloat(r0), endCenter: CGPoint(x: cx, y: cy), endRadius: CGFloat(r1),
                               options: [.drawsAfterEndLocation, .drawsBeforeStartLocation])
        ctx.restoreGState()
    }
    /// Radial glow (centre colour fading to the edge colour), limited to a rectangle.
    func fillRadialGlow(cx: Double, cy: Double, r0: Double, r1: Double, inner: RGBA, outer: RGBA, clip: CGRect) {
        let space = CGColorSpaceCreateDeviceRGB()
        let comps: [CGFloat] = [CGFloat(inner.r / 255), CGFloat(inner.g / 255), CGFloat(inner.b / 255), CGFloat(inner.a),
                                CGFloat(outer.r / 255), CGFloat(outer.g / 255), CGFloat(outer.b / 255), CGFloat(outer.a)]
        guard let grad = CGGradient(colorSpace: space, colorComponents: comps, locations: [0, 1], count: 2) else { return }
        ctx.saveGState()
        ctx.clip(to: clip)
        ctx.drawRadialGradient(grad, startCenter: CGPoint(x: cx, y: cy), startRadius: CGFloat(r0), endCenter: CGPoint(x: cx, y: cy), endRadius: CGFloat(r1),
                               options: [.drawsAfterEndLocation, .drawsBeforeStartLocation])
        ctx.restoreGState()
    }
    /// Linear horizontal gradient bar (submission pressure).
    func fillHorizontalGradient(x: Double, y: Double, w gw: Double, h gh: Double, fillWidth: Double, from: RGBA, to: RGBA) {
        guard fillWidth > 0 else { return }
        let space = CGColorSpaceCreateDeviceRGB()
        let comps: [CGFloat] = [CGFloat(from.r / 255), CGFloat(from.g / 255), CGFloat(from.b / 255), 1, CGFloat(to.r / 255), CGFloat(to.g / 255), CGFloat(to.b / 255), 1]
        guard let grad = CGGradient(colorSpace: space, colorComponents: comps, locations: [0, 1], count: 2) else { return }
        ctx.saveGState()
        ctx.clip(to: CGRect(x: x, y: y, width: fillWidth, height: gh))
        ctx.drawLinearGradient(grad, start: CGPoint(x: x, y: 0), end: CGPoint(x: x + gw, y: 0), options: [.drawsAfterEndLocation])
        ctx.restoreGState()
    }

    // MARK: sprites

    /// Copies every non-zero pixel of a sprite buffer onto the canvas at (ox, oy).
    func blit(_ s: SpriteBuffer, ox: Int, oy: Int) {
        for sy in 0..<s.h {
            let dy = sy + oy
            if dy < 0 || dy >= h { continue }
            let src = s.u32 + sy * s.w, dst = buf + dy * w
            for sx in 0..<s.w {
                let p = src[sx]
                if p == 0 { continue }
                let dx = sx + ox
                if dx < 0 || dx >= w { continue }
                dst[dx] = p
            }
        }
    }
    /// The whole canvas drawn over itself, offset, at some alpha (the 'rocked' double image).
    func overlaySelf(dx: Int, dy: Int, alpha: Double) {
        guard let img = ctx.makeImage() else { return }
        ctx.saveGState()
        ctx.setAlpha(CGFloat(alpha))
        // the context is flipped for drawing; draw the (unflipped) image back into it upright
        ctx.translateBy(x: CGFloat(dx), y: CGFloat(dy + h)); ctx.scaleBy(x: 1, y: -1)
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.restoreGState()
    }

    // MARK: text

    func font(_ size: Int) -> CTFont {
        if let f = fontCache[size] { return f }
        let f = CTFontCreateWithName(PixelCanvas.fontName as CFString, CGFloat(size), nil)
        fontCache[size] = f
        return f
    }
    private func line(_ s: String, _ size: Int) -> (line: CTLine, width: Double) {
        let k = LineKey(size: size, s: s)
        if let c = lineCache[k] { return c }
        let attrs: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): font(size),
                                                    NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true]
        let l = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attrs))
        let v = (l, CTLineGetTypographicBounds(l, nil, nil, nil))
        if lineCache.count > 600 { lineCache.removeAll(keepingCapacity: true) }     // the clock and popups keep making new strings
        lineCache[k] = v
        return v
    }
    func textWidth(_ s: String, _ size: Int) -> Double { line(s, size).width }
    /// `fillText` at a baseline position with a canvas-style alignment.
    func fillText(_ s: String, x: Double, y: Double, size: Int, color: RGBA, align: String = "left", alpha: Double = 1, antialias: Bool = true) {
        let (line, width) = self.line(s, size)
        let ox = align == "center" ? x - width / 2 : align == "right" ? x - width : x
        ctx.saveGState()
        ctx.setShouldAntialias(antialias)
        setFill(color, alpha: alpha)
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = CGPoint(x: ox, y: y)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    func makeImage() -> CGImage? { ctx.makeImage() }
}

/// Registers the bundled pixel font (once).
func registerPixelFont() {
    for name in ["PressStart2P", "VT323"] {
        let url = Bundle.main.url(forResource: name, withExtension: "ttf")
            ?? Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Resources")
            ?? Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Native/Resources")
        if let url {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

/// A small RGBA image plus a per-pixel id (used for outlines and hit-flash masks), like the web game's `SPR`.
final class SpriteBuffer {
    var w = 0, h = 0
    var u32: UnsafeMutablePointer<UInt32>
    var id: UnsafeMutablePointer<UInt8>
    private var cap = 0
    init() { u32 = UnsafeMutablePointer<UInt32>.allocate(capacity: 1); id = UnsafeMutablePointer<UInt8>.allocate(capacity: 1); cap = 1 }
    deinit { u32.deallocate(); id.deallocate() }
    func begin(_ nw: Int, _ nh: Int) {
        let n = max(1, nw * nh)
        if n > cap { u32.deallocate(); id.deallocate(); u32 = .allocate(capacity: n); id = .allocate(capacity: n); cap = n }
        w = max(0, nw); h = max(0, nh)
        u32.initialize(repeating: 0, count: n); id.initialize(repeating: 0, count: n)
    }
}
