#if os(iOS)
import SwiftUI
import UIKit

/// Hosts the pixel canvas: a display link ticks the game and shows the canvas image with nearest-neighbour scaling.
struct PixelGameView: UIViewRepresentable {
    func makeUIView(context: Context) -> PixelUIView { PixelUIView() }
    func updateUIView(_ uiView: PixelUIView, context: Context) {}
}

final class PixelUIView: UIView {
    private var link: CADisplayLink?
    /// Full-resolution text over the canvas: one reusable text layer per string drawn this frame.
    private let textHost = CALayer()
    private var textPool: [CATextLayer] = []
    private struct Shown: Equatable { var s = "", fsQ = 0, color = "" }
    private var shown: [Shown] = []
    private var fonts: [Int: CTFont] = [:]
    private struct MeasureKey: Hashable { var s: String; var fsQ: Int }
    private var measureCache: [MeasureKey: (width: CGFloat, ascent: CGFloat, height: CGFloat)] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0x14 / 255, green: 0x20 / 255, blue: 0x5E / 255, alpha: 1)
        isOpaque = true
        layer.magnificationFilter = .nearest
        layer.minificationFilter = .nearest
        layer.contentsGravity = .resize
        layer.isOpaque = true
        isMultipleTouchEnabled = true
        textHost.zPosition = 1
        layer.addSublayer(textHost)
        TextOverlay.on = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override var canBecomeFirstResponder: Bool { true }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            becomeFirstResponder()
            updateCanvasMetrics()
            let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
            l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            l.add(to: .main, forMode: .common)
            link = l
        } else {
            link?.invalidate(); link = nil
        }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        updateCanvasMetrics()
    }
    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        updateCanvasMetrics()
    }
    private func updateCanvasMetrics() {
        guard bounds.width > 0 && bounds.height > 0 else { return }
        let s = safeAreaInsets
        applySize(width: Double(bounds.width), height: Double(bounds.height),
                  top: Double(s.top), bottom: Double(s.bottom), left: Double(s.left), right: Double(s.right))
        resizePixelCanvas()
        let scale = window?.screen.scale ?? max(2, traitCollection.displayScale)
        for l in textPool where l.contentsScale != scale { l.contentsScale = scale }
        fonts.removeAll()
        measureCache.removeAll()
        for i in shown.indices { shown[i] = Shown() }
    }
    @objc private func tick(_ l: CADisplayLink) {
        if bounds.width <= 0 { return }
        let t0 = PerfLog.on ? CACurrentMediaTime() : 0
        defer { if PerfLog.on { PerfLog.add(CACurrentMediaTime() - t0) } }
        gameLoop.frame(l.timestamp)
        if ui.fightControlsVisible { syncFightHUD() }
        layer.contents = PX.makeImage()
        drawText()
        let hudPt = CGFloat(hudBottomPx) * (bounds.height / CGFloat(PH))
        if abs(ui.hudBottomPt - hudPt) > 0.5 { ui.hudBottomPt = hudPt }
        // the 'rocked' wobble tilts and scales the whole picture
        if cam.tfRoll != 0 || cam.tfScale != 1 {
            transform = CGAffineTransform(rotationAngle: CGFloat(cam.tfRoll * .pi / 180)).scaledBy(x: CGFloat(cam.tfScale), y: CGFloat(cam.tfScale))
        } else if !transform.isIdentity { transform = .identity }
    }

    private func cachedFont(fsQ: Int) -> CTFont {
        if let f = fonts[fsQ] { return f }
        let f = CTFontCreateWithName(PixelCanvas.fontName as CFString, CGFloat(fsQ) / 4.0, nil)
        fonts[fsQ] = f
        return f
    }

    private func measure(_ s: String, fsQ: Int) -> (width: CGFloat, ascent: CGFloat, height: CGFloat) {
        let key = MeasureKey(s: s, fsQ: fsQ)
        if let c = measureCache[key] { return c }
        let font = cachedFont(fsQ: fsQ)
        let attrs: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): font]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attrs))
        let w = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        let ascent = CTFontGetAscent(font)
        let h = ceil(ascent + CTFontGetDescent(font) + CTFontGetLeading(font)) + 2
        if measureCache.count > 800 { measureCache.removeAll(keepingCapacity: true) }
        let val = (w, ascent, h)
        measureCache[key] = val
        return val
    }

    /// Lays this frame's text out over the canvas, in screen points: canvas pixel (x, y) -> (x * kx, y * ky).
    private func drawText() {
        let items = TextOverlay.items
        let kx = bounds.width / CGFloat(PW), ky = bounds.height / CGFloat(PH)
        let k = min(kx, ky)
        let scale = window?.screen.scale ?? max(2, traitCollection.displayScale)
        func snap(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }

        CATransaction.begin(); CATransaction.setDisableActions(true)
        textHost.frame = bounds
        while textPool.count < items.count {
            let l = CATextLayer()
            l.contentsScale = scale
            l.alignmentMode = .left
            l.isWrapped = false
            l.truncationMode = .none
            textHost.addSublayer(l)
            textPool.append(l); shown.append(Shown())
        }
        for (i, it) in items.enumerated() {
            let l = textPool[i]
            var fs = CGFloat(it.size) * k
            var fsQ = max(24, Int((fs * 4).rounded()))   // quantize to 0.25pt for crisp caching, >= 6pt
            var m = measure(it.s, fsQ: fsQ)
            if let maxW = it.maxW {
                let limitPt = CGFloat(maxW) * kx
                if m.width > limitPt && limitPt > 8 {
                    fs = max(6.0, (CGFloat(fsQ) / 4.0) * (limitPt / m.width))
                    fsQ = max(24, Int((fs * 4).rounded()))
                    m = measure(it.s, fsQ: fsQ)
                }
            }
            let font = cachedFont(fsQ: fsQ)
            let actualFS = CGFloat(fsQ) / 4.0
            let colorKey = "\(Int(it.color.r)),\(Int(it.color.g)),\(Int(it.color.b))"
            let want = Shown(s: it.s, fsQ: fsQ, color: colorKey)
            if shown[i] != want {
                l.font = font; l.fontSize = actualFS
                l.foregroundColor = CGColor(srgbRed: it.color.r / 255, green: it.color.g / 255, blue: it.color.b / 255, alpha: 1)
                l.string = it.s
                shown[i] = want
            }
            if l.contentsScale != scale { l.contentsScale = scale }
            let x = CGFloat(it.x) * kx - (it.align == "center" ? m.width / 2 : it.align == "right" ? m.width : 0)
            let top = CGFloat(it.y) * ky - m.ascent
            l.frame = CGRect(x: snap(x), y: snap(top), width: ceil(m.width) + 4, height: m.height + 2)
            l.opacity = Float(clamp(it.alpha * it.color.a, 0, 1))
            l.isHidden = false
        }
        for i in items.count..<textPool.count where !textPool[i].isHidden { textPool[i].isHidden = true }
        CATransaction.commit()
    }

    // MARK: taps during walkouts and the result skip ahead

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if game.state == "walkout" || game.state == "announce" || game.state == "decisionScene" || game.state == "koScene" { showSkip() }
        super.touchesBegan(touches, with: event)
    }

    // MARK: hardware keyboard

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var unhandled = Set<UIPress>()
        for p in presses {
            guard let key = p.key, let code = webKeyCode(key.keyCode.rawValue) else { unhandled.insert(p); continue }
            if code == "Escape" || code == "KeyP" { if game.paused { resumeGame() } else { pauseGame() }; continue }
            keyDown(code, repeat: false)
        }
        if !unhandled.isEmpty { super.pressesBegan(unhandled, with: event) }
    }
    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        for p in presses { if let key = p.key, let code = webKeyCode(key.keyCode.rawValue) { keyUp(code) } }
        super.pressesEnded(presses, with: event)
    }
    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) { pressesEnded(presses, with: event) }
}

/// USB HID usage -> the web `KeyboardEvent.code` the game's key tables use.
func webKeyCode(_ usage: Int) -> String? {
    switch usage {
    case 4...29: return "Key" + String(UnicodeScalar(UInt8(65 + usage - 4)))
    case 30...38: return "Digit\(usage - 29)"
    case 39: return "Digit0"
    case 44: return "Space"
    case 41: return "Escape"
    case 51: return "Semicolon"
    case 54: return "Comma"
    case 55: return "Period"
    case 56: return "Slash"
    case 79: return "ArrowRight"
    case 80: return "ArrowLeft"
    case 81: return "ArrowDown"
    case 82: return "ArrowUp"
    case 225: return "ShiftLeft"
    case 229: return "ShiftRight"
    default: return nil
    }
}
#endif
