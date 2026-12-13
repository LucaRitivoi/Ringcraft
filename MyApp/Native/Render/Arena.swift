import Foundation
import CoreGraphics

// Port of "arena": the crowd, lights, eight-sided cage canvas and fence.

func hsl2rgb(_ h: Double, _ s: Double, _ l: Double) -> [Double] {
    func k(_ n: Double) -> Double { (n + h / 30).truncatingRemainder(dividingBy: 12) }
    let a = s * min(l, 1 - l)
    func f(_ n: Double) -> Double { l - a * max(-1, min(k(n) - 3, min(9 - k(n), 1))) }
    return [f(0), f(8), f(4)].map { ($0 * 255).rounded() }
}

struct Fan { var u: Double; var row: Int; var c: [Double]; var skin: [Double]; var ph: Double; var phone: Bool }
/// The crowd, from the web game's fixed-seed generator so the same fans stand in the same places.
let CROWD: [Fan] = {
    var s = 7.0
    func R() -> Double { s = (s * 16807).truncatingRemainder(dividingBy: 2147483647); return s / 2147483647 }
    let skins: [[Double]] = [[230, 190, 160], [200, 150, 115], [150, 105, 75], [100, 70, 50]]
    var a: [Fan] = []
    for _ in 0..<620 {
        let u = R(), row = Int(floor(R() * 5))
        let c: [Double]
        if R() < 0.2 { c = [235, 235, 240] }
        else if R() < 0.18 { c = [30, 32, 40] }
        else { let h = R() * 360, sat = 0.7 + R() * 0.25, lum = 0.42 + R() * 0.16; c = hsl2rgb(h, sat, lum) }
        let skin = skins[Int(floor(R() * 4))], ph = R() * 6.28, phone = R() < 0.04
        a.append(Fan(u: u, row: row, c: c, skin: skin, ph: ph, phone: phone))
    }
    return a
}()

func cornerTop(_ k: Int) -> Vec3 {
    let R0 = CAGE_A / cos(.pi / 8), a = .pi / 8 + Double(k) * .pi / 4
    return Vec3(x: cos(a) * R0, y: 1.9, z: sin(a) * R0)
}
func pt(_ p: Proj) -> CGPoint { CGPoint(x: p.x, y: p.y) }

/// Draws the sky, crowd, lights and cage canvas; returns the projected corners of the canvas.
@discardableResult
func drawArena(_ g: PixelCanvas) -> [Proj] {
    let pw = Double(PW), ph = Double(PH)
    g.fillVerticalGradient(stops: [(0, "#15206b"), (0.36, "#2d4fd0"), (0.6, "#3a66e6"), (1, "#2a3f9e")])
    // crowd: rows of pixel fans that scroll as the camera turns, and bounce when the fight heats up
    let scroll = (cam.yaw / (.pi * 2)) * pw * 3, horizon = jsRound(ph * (portrait ? 0.27 : 0.3)), en = game.energy
    let span = pw * 3
    for p in CROWD {
        let rowY = horizon - 22 + Double(p.row) * 8
        var x = (p.u * span - scroll).truncatingRemainder(dividingBy: span)
        x = (x + span).truncatingRemainder(dividingBy: span) - pw
        let bob = jsRound(max(0, sin(game.t * (4 + en * 6) + p.ph)) * en * 2)
        if x < -4 || x > pw + 4 { continue }
        let rf = Double(p.row)
        let cc = p.c.map { min(255, ($0 * (0.82 + rf * 0.07)).rounded()) }
        g.fillRect(x, rowY + 3 - bob, 4, 6, RGBA(r: cc[0], g: cc[1], b: cc[2], a: 1))
        let sc = p.skin.map { min(255, ($0 * (1.02 + rf * 0.05)).rounded()) }
        g.fillRect(x + 1, rowY - bob, 2, 3, RGBA(r: sc[0], g: sc[1], b: sc[2], a: 1))
        if p.phone && sin(game.t * 3 + p.ph * 9) > 0.97 { g.fillRect(x + 1, rowY - 3, 2, 2, "#ffffff") }
    }
    // overhead lights
    for i in 0..<7 {
        let x = jsRound(pw * (0.08 + Double(i) * 0.14))
        g.fillPolygon([CGPoint(x: x - 5, y: 8), CGPoint(x: x + 5, y: 8), CGPoint(x: x + 22, y: ph * 0.32), CGPoint(x: x - 22, y: ph * 0.32)],
                      css(i % 2 != 0 ? "rgba(255,245,210,.2)" : "rgba(170,220,255,.18)"))
        g.fillRect(x - 7, 3, 14, 4, "#202a55"); g.fillRect(x - 5, 7, 10, 2, "#ffffff"); g.fillRect(x - 7, 9, 14, 1, "rgba(255,250,220,.35)")
    }
    // canvas (eight-sided cage)
    let R0 = CAGE_A / cos(.pi / 8)
    var V: [Proj] = []
    for k in 0..<8 { let a = .pi / 8 + Double(k) * .pi / 4; V.append(proj(Vec3(x: cos(a) * R0, y: 0, z: sin(a) * R0))) }
    // apron outside the cage, then the light grey canvas the way a real cage looks under the lights
    let RA = R0 + 0.9
    var VA: [Proj] = []
    for k in 0..<8 { let a = .pi / 8 + Double(k) * .pi / 4; VA.append(proj(Vec3(x: cos(a) * RA, y: 0, z: sin(a) * RA))) }
    g.fillPolygon(VA.map(pt), css("#14205e"))
    g.fillPolygon(V.map(pt), css("#eef1f6"))
    // light pool in the middle of the canvas
    let c = proj(Vec3(x: 0, y: 0, z: 0))
    g.fillEllipse(cx: c.x, cy: c.y, rx: CAGE_A * cam.S * 0.75, ry: CAGE_A * cam.S * 0.32, css("rgba(255,255,255,.35)"))
    g.fillEllipse(cx: c.x, cy: c.y, rx: CAGE_A * cam.S * 0.42, ry: CAGE_A * cam.S * 0.18, css("rgba(255,255,255,.3)"))
    // sponsor decals on the canvas (made-up brands)
    if cam.persp == 0 {
        for (ang, col) in [(0.55, "rgba(228,40,40,.85)"), (2.6, "rgba(30,90,230,.85)"), (3.7, "rgba(255,190,40,.9)"), (5.6, "rgba(20,170,120,.8)")] {
            let q = proj(Vec3(x: cos(ang) * CAGE_A * 0.66, y: 0, z: sin(ang) * CAGE_A * 0.66))
            g.fillRect(jsRound(q.x - cam.S * 0.45), jsRound(q.y - cam.S * 0.07), jsRound(cam.S * 0.9), max(2, jsRound(cam.S * 0.14)), col)
        }
        var ring: [CGPoint] = []
        for k in 0..<8 {
            let a = .pi / 8 + Double(k) * .pi / 4, q = proj(Vec3(x: cos(a) * (R0 - 0.25), y: 0, z: sin(a) * (R0 - 0.25)))
            ring.append(CGPoint(x: jsRound(q.x) + 0.5, y: jsRound(q.y) + 0.5))
        }
        g.strokePolygon(ring, css("#ff3b30"), width: 1)
        g.fillText("RINGCRAFT", x: c.x, y: c.y + 4, size: max(8, Int(jsRound(cam.S * 0.55))), color: css("rgba(220,40,40,.28)"), align: "center", antialias: false)
    }
    return V
}

func drawFence(_ g: PixelCanvas, _ V: [Proj], front: Bool) {
    for k in 0..<8 {
        let a = V[k], b = V[(k + 1) % 8], mvv = (a.v + b.v) / 2, isFront = mvv < -0.5
        if isFront != front { continue }
        let at = proj(cornerTop(k)), bt = proj(cornerTop((k + 1) % 8))
        if !front {                                           // chain-link mesh as a sparse pixel diamond pattern
            let n = Int(ceil(hyp(b.x - a.x, b.y - a.y) / 3))
            if n >= 0 {
                for i in 0...n {
                    let t = n == 0 ? 0 : Double(i) / Double(n), x0 = lerp(a.x, b.x, t), y0 = lerp(a.y, b.y, t), x1 = lerp(at.x, bt.x, t), y1 = lerp(at.y, bt.y, t)
                    var j = i & 1
                    while j < 12 { let s = Double(j) / 12; g.fillRect(jsRound(lerp(x0, x1, s)), jsRound(lerp(y0, y1, s)), 1, 1, "rgba(30,34,42,.45)"); j += 2 }
                }
            }
        }
        g.strokeLine(pt(at), pt(bt), css(front ? "rgba(28,32,40,.85)" : "#2a2f3a"), width: front ? 2 : 1)                         // top rail
        g.fillRect(jsRound(a.x) - 1, jsRound(at.y), front ? 3 : 2, jsRound(a.y - at.y), front ? "rgba(20,24,30,.85)" : "#11151c")  // post
        g.fillPolygon([CGPoint(x: a.x, y: a.y), CGPoint(x: b.x, y: b.y), CGPoint(x: b.x, y: b.y - 3), CGPoint(x: a.x, y: a.y - 3)], css("#1c1f26"))   // padding
        if k % 2 == 0 { let mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2; g.fillRect(jsRound(mx - 3), jsRound(my - 3), 6, 2, "rgba(201,48,44,.85)") }
    }
}
