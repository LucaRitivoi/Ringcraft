import Foundation

// Port of "camera + projection" and "pixel sprite rasteriser".

/// Canvas size in pixels (square pixels in both landscape and portrait) and safe-area insets in canvas pixels.
var PW = 384, PH = 216
var portrait = false
var safeTopPx = 0.0, safeBottomPx = 0.0, safeLeftPx = 0.0, safeRightPx = 0.0
func applySize(width: Double, height: Double, top: Double = 0, bottom: Double = 0, left: Double = 0, right: Double = 0) {
    guard width > 0 && height > 0 else { return }
    portrait = height > width * 1.05
    if portrait {
        // Keep exact 1:1 square pixels by fixing horizontal resolution and deriving vertical from the screen's aspect ratio.
        PW = 224
        PH = max(240, Int((Double(PW) * height / width).rounded()))
    } else {
        PH = 216
        PW = max(216, Int((Double(PH) * width / height).rounded()))
    }
    let kx = Double(PW) / width, ky = Double(PH) / height
    safeTopPx = (top * ky).rounded()
    safeBottomPx = (bottom * ky).rounded()
    safeLeftPx = (left * kx).rounded()
    safeRightPx = (right * kx).rounded()
}

final class CamState {
    var yaw = 0.0
    var initialized = false
    var rk = 0.0, erk = 0.0
    var cx = 0.0, cz = 0.0
    var S = 36.0
    var persp = 0.0, eye = 0.0, hor = 0.0
    var drawS: Double? = nil
    var beat = false
    /// Whole-picture roll (degrees) and scale applied by the view while he is rocked.
    var tfRoll = 0.0, tfScale = 1.0
}
let cam = CamState()

struct Proj { var x = 0.0, y = 0.0, v = 0.0, s = 0.0 }

func camYaw(_ dt: Double) {
    let ap = P.fall > 0.05 ? downPt(P, 0.9) : Vec3(x: P.x, y: 0, z: P.z), ae = E.fall > 0.05 ? downPt(E, 0.9) : Vec3(x: E.x, y: 0, z: E.z)
    let dx = ae.x - ap.x, dz = ae.z - ap.z, sep = hyp(dx, dz)
    var want = atan2(dz, dx)
    if let G = GR {
        want = atan2(G.uz, G.ux)
        var d0 = cam.yaw - want
        while d0 > .pi { d0 -= .pi * 2 }
        while d0 < -.pi { d0 += .pi * 2 }
        if abs(d0) > .pi / 2 { want += .pi }                      // on the mat: look along the bottom man's body
    }
    if !cam.initialized || dt == 0 { cam.yaw = want; cam.initialized = true; return }
    let k = 1 - exp(-dt * (GR != nil ? 2 : sep < 0.6 ? 0.5 : 2.6))
    var d = cam.yaw - want
    while d > .pi { d -= .pi * 2 }
    while d < -.pi { d += .pi * 2 }
    cam.yaw = want + d * (1 - k)
}

/// Side-on projection, a little from above, like a retro sports game.
func proj(_ p: Vec3) -> Proj {
    let cy = cos(cam.yaw), sy = sin(cam.yaw), dx = p.x - cam.cx, dz = p.z - cam.cz
    let u = dx * cy + dz * sy, v = -(dx * -sy + dz * cy)          // u: along the fighters' line (screen right), v: away from the viewer
    if cam.persp != 0 {                                              // walkouts: a real eye-level camera with perspective
        let s = cam.S * cam.persp / max(0.25, cam.persp + v)
        return Proj(x: Double(PW) / 2 + u * s, y: cam.hor - (p.y - cam.eye) * s, v: v, s: s)
    }
    return Proj(x: Double(PW) / 2 + u * cam.S, y: Double(PH) * (portrait ? 0.57 : 0.74) - p.y * cam.S - v * cam.S * 0.42, v: v, s: 0)
}
func updateCamera(_ raw: Double) {
    if !cam.initialized { camYaw(0) }
    let ap = P.fall > 0.05 ? downPt(P, 0.9) : Vec3(x: P.x, y: 0, z: P.z), ae = E.fall > 0.05 ? downPt(E, 0.9) : Vec3(x: E.x, y: 0, z: E.z)
    let sep = hyp(ae.x - ap.x, ae.z - ap.z)
    let RS = game.state == "koScene" || game.state == "decisionScene"
    if RS {                                                          // the result: an eye-level shot from in front
        cam.yaw = 0; cam.cx = portrait ? 0.25 : 0.45; cam.cz = 0; cam.persp = 9; cam.eye = 1.3; cam.hor = Double(PH) * (portrait ? 0.42 : 0.38)
        cam.S = min((Double(PH) * (portrait ? 0.68 : 0.8) - cam.hor) / cam.eye, Double(PW) * (portrait ? 0.22 : 0.17)); return
    }
    cam.persp = 0
    let k = 1 - exp(-raw * 5)
    if let FO = showFocus() {
        let k2 = 1 - exp(-raw * 2.2)
        cam.cx = lerp(cam.cx, FO.x, k2); cam.cz = lerp(cam.cz, FO.z, k2); cam.S = lerp(cam.S, FO.S * (portrait ? 0.85 : 1) * (Double(PW) / 384), k2); return
    }
    cam.cx = lerp(cam.cx, (ap.x + ae.x) / 2, k); cam.cz = lerp(cam.cz, (ap.z + ae.z) / 2, k)
    let live = game.state == "fight"
    let pr = live ? clamp(P.wob * 1.1 + max(0, (P.rock - 55) / 45) * 0.5, 0, 1) : 0, erk = live ? clamp(E.wob, 0, 1) : 0
    cam.rk = lerp(cam.rk, pr, 1 - exp(-raw * (pr > cam.rk ? 6 : 1.5))); cam.erk = lerp(cam.erk, erk, 1 - exp(-raw * 3))
    let want = clamp(Double(PW) * (portrait ? 0.45 : 0.5) / (sep + 2.6), portrait ? 24 : 28, portrait ? 46 : 46) * (1 + 0.1 * cam.erk) * (1 + clamp(game.zoomK, 0, 1) * 0.04)
    cam.S = lerp(cam.S, want, 1 - exp(-raw * 3))
}

// MARK: - looks

struct Look {
    var skin: [Double] = [200, 150, 110], hair: [Double] = [30, 20, 15]
    var beard = false, bald = false
    var trunks: [Double] = [50, 100, 200], glove: [Double] = [30, 40, 70]
    var shirt: [Double]? = nil, pants: [Double]? = nil, shoe: [Double]? = nil, front: [Double]? = nil, tie: [Double]? = nil
    var mic = false
}
var LOOK: [String: Look] = [:]
func hexRGB(_ h: String) -> [Double] {
    let n = UInt32(h.dropFirst(), radix: 16) ?? 0
    return [Double((n >> 16) & 255), Double((n >> 8) & 255), Double(n & 255)]
}
func applyLook(_ id: String, skin: [Double], hair: [Double], beard: Bool, bald: Bool, trunks: String, glove: String) {
    LOOK[id] = Look(skin: skin, hair: hair, beard: beard, bald: bald, trunks: hexRGB(trunks), glove: hexRGB(glove))
}

// MARK: - sprite rasteriser

let SPR = SpriteBuffer()
@inline(__always) func rgba(_ c: [Double], _ k: Double) -> UInt32 { packRGBA(c[0] * k, c[1] * k, c[2] * k) }

/// Capsule from a to b with radii ra, rb; three-tone shading lit from the upper left.
func sprCap(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ ra: Double, _ rb: Double, _ col: [Double], _ tone: Double = 1, _ tag: UInt8 = 1) {
    let w = SPR.w, h = SPR.h
    let x0 = max(0, Int(floor(min(ax - ra, bx - rb)))), x1 = min(w - 1, Int(ceil(max(ax + ra, bx + rb))))
    let y0 = max(0, Int(floor(min(ay - ra, by - rb)))), y1 = min(h - 1, Int(ceil(max(ay + ra, by + rb))))
    if x1 < x0 || y1 < y0 { return }
    let dx = bx - ax, dy = by - ay, L2 = (dx * dx + dy * dy) == 0 ? 1e-6 : dx * dx + dy * dy
    let c0 = rgba(col, 0.68 * tone), c1 = rgba(col, tone), c2 = rgba(col, 1.18 * tone)
    for y in y0...y1 {
        for x in x0...x1 {
            let px = Double(x) + 0.5 - ax, py = Double(y) + 0.5 - ay, t = clamp((px * dx + py * dy) / L2, 0, 1), qx = px - dx * t, qy = py - dy * t
            let r = ra + (rb - ra) * t, d2 = qx * qx + qy * qy
            if d2 <= r * r {
                let l = (-qx * 0.6 - qy * 0.8) / (r == 0 ? 1 : r), i = y * w + x
                SPR.u32[i] = l > 0.35 ? c2 : l < -0.45 ? c0 : c1; SPR.id[i] = tag
            }
        }
    }
}
func sprCapFlat(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ ra: Double, _ rb: Double, _ c: UInt32, _ tag: UInt8) {
    let w = SPR.w, h = SPR.h
    let x0 = max(0, Int(floor(min(ax - ra, bx - rb)))), x1 = min(w - 1, Int(ceil(max(ax + ra, bx + rb))))
    let y0 = max(0, Int(floor(min(ay - ra, by - rb)))), y1 = min(h - 1, Int(ceil(max(ay + ra, by + rb))))
    if x1 < x0 || y1 < y0 { return }
    let dx = bx - ax, dy = by - ay, L2 = (dx * dx + dy * dy) == 0 ? 1e-6 : dx * dx + dy * dy
    for y in y0...y1 {
        for x in x0...x1 {
            let px = Double(x) + 0.5 - ax, py = Double(y) + 0.5 - ay, t = clamp((px * dx + py * dy) / L2, 0, 1), qx = px - dx * t, qy = py - dy * t, r = ra + (rb - ra) * t
            if qx * qx + qy * qy <= r * r { let i = y * w + x; SPR.u32[i] = c; SPR.id[i] = tag }
        }
    }
}
func sprPix(_ x: Double, _ y: Double, _ c: UInt32) {
    let xi = Int(x), yi = Int(y)
    if xi >= 0 && yi >= 0 && xi < SPR.w && yi < SPR.h { SPR.u32[yi * SPR.w + xi] = c; SPR.id[yi * SPR.w + xi] = 1 }
}
/// One-pixel dark outline around the whole silhouette.
func sprOutline(_ col: [Double]) {
    let w = SPR.w, h = SPR.h, id = SPR.id, u = SPR.u32, oc = rgba(col, 1)
    if w == 0 || h == 0 { return }
    for y in 0..<h {
        for x in 0..<w {
            let i = y * w + x
            if id[i] != 0 { continue }
            if (x > 0 && id[i - 1] == 1) || (x < w - 1 && id[i + 1] == 1) || (y > 0 && id[i - w] == 1) || (y < h - 1 && id[i + w] == 1) { u[i] = oc; id[i] = 2 }
        }
    }
}
func V2lerp(_ a: Vec2, _ b: Vec2, _ t: Double) -> Vec2 { Vec2(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }

/// Damage on screen: bruises come with permanent damage, a cut opens over the brow once the head is marked up, and the face
/// swells in the last rounds. Drawn on fixed spots so the marks do not flicker from frame to frame.
let BRU: [(Double, Double)] = [(0.52, 0.28), (0.18, 0.46), (0.62, -0.04), (0.06, 0.14), (0.34, 0.6)]
let CUT: [(Double, Double)] = [(0.46, -0.38), (0.62, -0.31)]
func faceMarks(_ f: Fighter, _ hd: Vec2, _ hr2: Double, _ facing: Double) {
    let p = f.hp.head.perm
    if p >= 80 { return }
    let k = clamp((80 - p) / 55, 0, 1), br = rgba([170, 56, 52], 1), dk = rgba([112, 32, 42], 1), cut = rgba([204, 34, 36], 1)
    let n = Int((1 + k * 4).rounded())
    for i in 0..<n {
        let m = BRU[i % BRU.count]
        sprPix(hd.x + facing * hr2 * m.0 * (1 + Double(i) * 0.1), hd.y + hr2 * m.1 * (1 + Double(i) * 0.08), i % 2 != 0 ? dk : br)
    }
    if p < 58 { for m in CUT { sprPix(hd.x + facing * hr2 * m.0, hd.y + hr2 * m.1, cut) } }
}

/// Draw one fighter as a pixel sprite.
func drawFighter(_ f: Fighter, _ g: Rig, _ PX: PixelCanvas) {
    let L = LOOK[f.id] ?? Look()
    var pts = [Proj](repeating: Proj(), count: 18)
    var mnx = 1e9, mny = 1e9, mxx = -1e9, mxy = -1e9
    for k in Jt.allCases { let q = proj(g[k]); pts[k.rawValue] = q; mnx = min(mnx, q.x); mny = min(mny, q.y); mxx = max(mxx, q.x); mxy = max(mxy, q.y) }
    let S = cam.drawS ?? cam.S, pad = Int(ceil(S * 0.3)) + 3, ox = Int(floor(mnx)) - pad, oy = Int(floor(mny)) - pad
    SPR.begin(Int(ceil(mxx - mnx)) + pad * 2, Int(ceil(mxy - mny)) + pad * 2)
    func P2(_ k: Jt) -> Vec2 { Vec2(x: pts[k.rawValue].x - Double(ox), y: pts[k.rawValue].y - Double(oy)) }
    func r(_ m: Double) -> Double { max(1, m * S * f.bulk * 1.3) }                  // chunky retro proportions
    let nearL = pts[Jt.shL.rawValue].v < pts[Jt.shR.rawValue].v                     // which arm/leg is closer to the viewer
    let skin = L.skin, far = 0.8, hurt = clamp((100 - f.health) / 80, 0, 1)
    let sk = [skin[0] * (1 + 0.12 * hurt), skin[1] * (1 - 0.1 * hurt), skin[2] * (1 - 0.12 * hurt)]
    let shirt = L.shirt ?? sk, pants = L.pants
    func arm(_ left: Bool, _ tone: Double) {
        let a = P2(left ? .shL : .shR), e = P2(left ? .elL : .elR), w = P2(left ? .wrL : .wrR), hn = P2(left ? .hndL : .hndR)
        let sm = L.shirt != nil ? 1.1 : 1.0
        sprCap(a.x, a.y, e.x, e.y, r(0.069) * sm, r(0.05) * sm, shirt, tone)
        sprCap(e.x, e.y, w.x, w.y, r(0.05), r(0.04), sk, tone)
        sprCap(hn.x, hn.y, hn.x, hn.y, r(0.07) / f.bulk * 1.05, 0, L.glove, tone * 1.15)
    }
    func leg(_ left: Bool, _ tone: Double) {
        let hp = P2(left ? .hipL : .hipR), kn = P2(left ? .kneeL : .kneeR), an = P2(left ? .ankL : .ankR)
        let pf = pants != nil
        sprCap(hp.x, hp.y, kn.x, kn.y, r(0.085) * (pf ? 1.05 : 1), r(0.06) * (pf ? 1.1 : 1), pants ?? sk, tone)
        sprCap(kn.x, kn.y, an.x, an.y, r(0.058) * (pf ? 1.1 : 1), r(0.04) * (pf ? 1.25 : 1), pants ?? sk, tone)
        let A = g[left ? .ankL : .ankR]
        let tdir = proj(Vec3(x: A.x + g.fx * 0.2, y: max(0, A.y - 0.06), z: A.z + g.fz * 0.2))
        sprCap(an.x, an.y + 1, tdir.x - Double(ox), tdir.y - Double(oy), r(0.035), r(0.03), L.shoe ?? sk, tone * 0.95)
        if !pf { let sh = V2lerp(hp, kn, 0.5); sprCap(hp.x, hp.y, sh.x, sh.y, r(0.105), r(0.095), L.trunks, tone) }          // shorts leg
    }
    let farLeft = !nearL, nearLeft = nearL
    arm(farLeft, far); leg(farLeft, far)
    // torso: spine capsule plus shoulder and hip bars
    let hc = P2(.hipC), ch = P2(.chest), hl = P2(.hipL), hr = P2(.hipR), sl = P2(.shL), sr = P2(.shR), nk = P2(.neck), hd = P2(.head)
    sprCap(hc.x, hc.y, ch.x, ch.y, r(0.15), r(0.135), shirt, 1)                      // a touch narrower at the top, so the deltoids make the shoulder line
    sprCap(sl.x, sl.y, sr.x, sr.y, r(0.07), r(0.07), shirt, 1)
    sprCap(hd.x, hd.y, sl.x, sl.y, r(0.06), r(0.088), shirt, 1); sprCap(hd.x, hd.y, sr.x, sr.y, r(0.06), r(0.088), shirt, far)       // trap slope from the neck out to each shoulder
    sprCap(sl.x, sl.y, sl.x, sl.y, r(0.098), r(0.098), shirt, 1.02); sprCap(sr.x, sr.y, sr.x, sr.y, r(0.098), r(0.098), shirt, far)   // round deltoids
    if let front = L.front { let a = V2lerp(ch, hc, 0.05), b = V2lerp(ch, hc, 0.5); sprCap(a.x, a.y, b.x, b.y, r(0.055), r(0.035), front, 1.05) }
    sprCap(nk.x, nk.y, hd.x, hd.y, r(0.055), r(0.055), sk, 0.95)
    sprCap(hl.x, hl.y, hr.x, hr.y, r(0.12), r(0.12), pants ?? L.trunks, 1)           // shorts waist
    if let tie = L.tie { let q = V2lerp(nk, ch, 0.35); sprCap(q.x - r(0.05), q.y, q.x + r(0.05), q.y, r(0.025), r(0.025), tie, 1) }
    // muscle definition on the front of the torso: a couple of shadow pixels for pecs and abs
    let fw: Double = nearL ? -1 : 1, mid = V2lerp(hc, ch, 0.62), dark = rgba(sk, 0.7)
    if S > 26 && L.shirt == nil {
        for i in 0..<3 { let q = V2lerp(hc, ch, 0.3 + Double(i) * 0.13); sprPix(q.x + fw * r(0.05), q.y, dark) }
        sprPix(mid.x - fw * r(0.02), mid.y + 1, dark); sprPix(mid.x + fw * r(0.08), mid.y + 1, dark)
    }
    // ribs and flanks bruise from body work
    do { let bp = f.hp.body.perm
        if bp < 80 && S > 20 { let c = rgba([150, 60, 56], 1), n = Int(clamp((80 - bp) / 20, 0, 3).rounded()); for i in 0..<n { let q = V2lerp(hc, ch, 0.34 + Double(i) * 0.14); sprPix(q.x + fw * r(0.062), q.y, c) } } }
    leg(nearLeft, 1.04)
    // head with hair, beard, eye and nose facing the opponent
    let hr2 = r(0.115) / f.bulk * 1.12
    let hproj = proj(Vec3(x: g[.head].x + g.fx, y: g[.head].y, z: g[.head].z + g.fz))
    let facing: Double = (hproj.x - pts[Jt.head.rawValue].x) >= 0 ? 1 : -1
    sprCap(hd.x, hd.y, hd.x, hd.y, hr2, 0, sk, 1.02)
    let hairC = rgba(L.hair, 1), hairD = rgba(L.hair, 0.7), beardC = rgba(L.hair, 0.9)
    var y = floor(hd.y - hr2 - 1)
    while y <= hd.y + hr2 + 1 {
        var x = floor(hd.x - hr2 - 1)
        while x <= hd.x + hr2 + 1 {
            let dx = x + 0.5 - hd.x, dy = y + 0.5 - hd.y, d = hyp(dx, dy)
            if d <= hr2 {
                let back = dx * facing < -hr2 * 0.15
                if !L.bald && (dy < -hr2 * 0.28 || (back && dy < hr2 * 0.2)) { sprPix(x, y, dy < -hr2 * 0.7 ? hairD : hairC) }
                else if L.beard && dy > hr2 * 0.25 && dx * facing > -hr2 * 0.5 { sprPix(x, y, beardC) }
            }
            x += 1
        }
        y += 1
    }
    sprPix(hd.x + facing * hr2 * 0.45, hd.y - hr2 * 0.1, rgba([20, 14, 10], 1))                   // eye
    sprPix(hd.x + facing * (hr2 - 0.5), hd.y + hr2 * 0.15, rgba(sk, 0.75))                      // nose shadow
    faceMarks(f, hd, hr2, facing)
    if L.mic { let hn = P2(.hndR); sprCap(hn.x, hn.y - r(0.02), hn.x, hn.y - r(0.11), r(0.022), r(0.03), [30, 30, 36], 1) }
    if f.state == .down || f.stun > 0 || f.wob > 0.5 { sprPix(hd.x + facing * hr2 * 0.45, hd.y - hr2 * 0.1, rgba([90, 30, 30], 1)) }
    arm(nearLeft, 1.06)
    sprOutline([14, 12, 16])
    if f.flash > 0.05 {                                                                         // hit flash: checkerboard white
        for i in 0..<(SPR.w * SPR.h) where SPR.id[i] == 1 && ((i + i / SPR.w) & 1) != 0 { SPR.u32[i] = 0xffffffff }
    }
    PX.blit(SPR, ox: ox, oy: oy)
}

/* On the mat (and when someone is knocked flat) the fixed standing draw order is wrong: so here every limb of BOTH fighters is a
   separate piece, sorted by real depth along the camera's line of sight, and each piece gets its own outline. */
func lyingScene() -> Bool { GR != nil || P.fall > 0.3 || E.fall > 0.3 || P.gpBlend > 0.3 || E.gpBlend > 0.3 }
func vdepth(v: Double, y: Double) -> Double { v - 0.42 * y }                       // larger = farther from the camera

private struct Cap { var ax: Double, ay: Double, bx: Double, by: Double, ra: Double, rb: Double, col: [Double], tone: Double }
private struct Unit { var d: Double; var caps: [Cap]; var after: (() -> Void)?; var tag: UInt8 }

func drawTangle(_ list: [(Fighter, Rig, Int)], _ PX: PixelCanvas) {
    let S = cam.S
    var units: [Unit] = []
    var allPts: [[Proj]] = [], allY: [[Double]] = []
    var mnx = 1e9, mny = 1e9, mxx = -1e9, mxy = -1e9
    for (_, g, _) in list {
        var pts = [Proj](repeating: Proj(), count: 18), ys = [Double](repeating: 0, count: 18)
        for k in Jt.allCases { let q = proj(g[k]); pts[k.rawValue] = q; ys[k.rawValue] = g[k].y; mnx = min(mnx, q.x); mny = min(mny, q.y); mxx = max(mxx, q.x); mxy = max(mxy, q.y) }
        allPts.append(pts); allY.append(ys)
    }
    let pad = Int(ceil(S * 0.35)) + 4, ox = Int(floor(mnx)) - pad, oy = Int(floor(mny)) - pad
    SPR.begin(Int(ceil(mxx - mnx)) + pad * 2, Int(ceil(mxy - mny)) + pad * 2)
    for (n, entry) in list.enumerated() {
        let (f, g, idx) = entry
        let L = LOOK[f.id] ?? Look(), pts = allPts[n], ys = allY[n], tag = UInt8(10 + idx)
        func P2(_ k: Jt) -> Vec2 { Vec2(x: pts[k.rawValue].x - Double(ox), y: pts[k.rawValue].y - Double(oy)) }
        func r(_ m: Double) -> Double { max(1, m * S * f.bulk * 1.3) }
        let hurt = clamp((100 - f.health) / 80, 0, 1)
        let sk = [L.skin[0] * (1 + 0.12 * hurt), L.skin[1] * (1 - 0.1 * hurt), L.skin[2] * (1 - 0.12 * hurt)]
        func D(_ ks: [Jt]) -> Double { var d = 0.0; for k in ks { d += vdepth(v: pts[k.rawValue].v, y: ys[k.rawValue]) }; return d / Double(ks.count) }
        for left in [true, false] {
            let a = P2(left ? .shL : .shR), e = P2(left ? .elL : .elR), w = P2(left ? .wrL : .wrR), hn = P2(left ? .hndL : .hndR)
            units.append(Unit(d: D(left ? [.elL, .wrL, .hndL] : [.elR, .wrR, .hndR]), caps: [
                Cap(ax: a.x, ay: a.y, bx: e.x, by: e.y, ra: r(0.062), rb: r(0.052), col: sk, tone: 1),
                Cap(ax: e.x, ay: e.y, bx: w.x, by: w.y, ra: r(0.05), rb: r(0.04), col: sk, tone: 1),
                Cap(ax: hn.x, ay: hn.y, bx: hn.x, by: hn.y, ra: r(0.07) / f.bulk * 1.05, rb: 0, col: L.glove, tone: 1.15)], after: nil, tag: tag))
            let hp = P2(left ? .hipL : .hipR), kn = P2(left ? .kneeL : .kneeR), an = P2(left ? .ankL : .ankR), A = g[left ? .ankL : .ankR]
            let td = proj(Vec3(x: A.x + g.fx * 0.2, y: max(0, A.y - 0.06), z: A.z + g.fz * 0.2)), sh = V2lerp(hp, kn, 0.5)
            units.append(Unit(d: D(left ? [.kneeL, .ankL, .hipL] : [.kneeR, .ankR, .hipR]), caps: [
                Cap(ax: hp.x, ay: hp.y, bx: kn.x, by: kn.y, ra: r(0.085), rb: r(0.06), col: sk, tone: 1),
                Cap(ax: kn.x, ay: kn.y, bx: an.x, by: an.y, ra: r(0.058), rb: r(0.04), col: sk, tone: 1),
                Cap(ax: an.x, ay: an.y + 1, bx: td.x - Double(ox), by: td.y - Double(oy), ra: r(0.035), rb: r(0.03), col: sk, tone: 0.95),
                Cap(ax: hp.x, ay: hp.y, bx: sh.x, by: sh.y, ra: r(0.105), rb: r(0.095), col: L.trunks, tone: 1)], after: nil, tag: tag))
        }
        let hc = P2(.hipC), ch = P2(.chest), hl = P2(.hipL), hr = P2(.hipR), sl = P2(.shL), sr = P2(.shR), nk = P2(.neck), hd = P2(.head)
        units.append(Unit(d: D([.hipC, .chest, .shL, .shR]), caps: [
            Cap(ax: hc.x, ay: hc.y, bx: ch.x, by: ch.y, ra: r(0.15), rb: r(0.165), col: sk, tone: 1),
            Cap(ax: sl.x, ay: sl.y, bx: sr.x, by: sr.y, ra: r(0.07), rb: r(0.07), col: sk, tone: 1),
            Cap(ax: nk.x, ay: nk.y, bx: hd.x, by: hd.y, ra: r(0.055), rb: r(0.055), col: sk, tone: 0.95),
            Cap(ax: hl.x, ay: hl.y, bx: hr.x, by: hr.y, ra: r(0.12), rb: r(0.12), col: L.trunks, tone: 1)], after: nil, tag: tag))
        let hr2 = r(0.115) / f.bulk * 1.12
        units.append(Unit(d: D([.head]) - 0.02, caps: [Cap(ax: hd.x, ay: hd.y, bx: hd.x, by: hd.y, ra: hr2, rb: 0, col: sk, tone: 1.02)], after: {
            let hp = proj(Vec3(x: g[.head].x + g.fx, y: g[.head].y, z: g[.head].z + g.fz))
            let facing: Double = (hp.x - pts[Jt.head.rawValue].x) >= 0 ? 1 : -1
            let hairC = rgba(L.hair, 1), hairD = rgba(L.hair, 0.7), beardC = rgba(L.hair, 0.9)
            var y = floor(hd.y - hr2)
            while y <= hd.y + hr2 {
                var x = floor(hd.x - hr2)
                while x <= hd.x + hr2 {
                    let dx = x + 0.5 - hd.x, dy = y + 0.5 - hd.y
                    if hyp(dx, dy) <= hr2 - 0.5 {
                        let back = dx * facing < -hr2 * 0.15
                        if !L.bald && (dy < -hr2 * 0.28 || (back && dy < hr2 * 0.2)) { sprPix(x, y, dy < -hr2 * 0.7 ? hairD : hairC) }
                        else if L.beard && dy > hr2 * 0.25 && dx * facing > -hr2 * 0.5 { sprPix(x, y, beardC) }
                    }
                    x += 1
                }
                y += 1
            }
            sprPix(hd.x + facing * hr2 * 0.45, hd.y - hr2 * 0.1, rgba(f.state == .down || f.stun > 0 ? [90, 30, 30] : [20, 14, 10], 1))
            faceMarks(f, hd, hr2, facing)
        }, tag: tag))
    }
    units.sort { $0.d > $1.d }                                   // farthest first
    let oc = rgba([14, 12, 16], 1)
    for u in units {
        for c in u.caps { sprCapFlat(c.ax, c.ay, c.bx, c.by, c.ra + 1, c.rb > 0 ? c.rb + 1 : 0, oc, 2) }       // this piece's outline...
        for c in u.caps { sprCap(c.ax, c.ay, c.bx, c.by, c.ra, c.rb, c.col, c.tone, u.tag) }                   // ...then the piece itself
        u.after?()
    }
    for (f, _, idx) in list where f.flash > 0.05 {
        let tg = UInt8(10 + idx)
        for i in 0..<(SPR.w * SPR.h) where SPR.id[i] == tg && ((i + i / SPR.w) & 1) != 0 { SPR.u32[i] = 0xffffffff }
    }
    PX.blit(SPR, ox: ox, oy: oy)
}
