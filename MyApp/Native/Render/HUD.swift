import Foundation
import CoreGraphics

// Port of "pixel text", "HUD in pixels" and "the grapple assist".

var PX = PixelCanvas(w: 384, h: 216)
/// Bottom edge of the top HUD scoreboard strip in canvas pixels.
var hudBottomPx = 42.0
/// Recreates the canvas when the screen shape changes.
func resizePixelCanvas() { if PX.w != PW || PX.h != PH { PX = PixelCanvas(w: PW, h: PH) } }

func cap1(_ s: String) -> String { s.isEmpty ? s : s.prefix(1).uppercased() + s.dropFirst().lowercased() }

/// Text over the picture. Positions and sizes are in canvas pixels, but the words are drawn at the screen's full
/// resolution (see `TextOverlay`): scaled up from the tiny canvas, 5-7 px text turned to mush.
func ptxt(_ s: String, _ x: Double, _ y: Double, _ size: Int, _ col: String, _ align: String = "left", _ alpha: Double = 1, shadow: Bool = true, maxW: Double? = nil) {
    if shadow { textOut(s, jsRound(x) + 1, jsRound(y) + 1, size, css("#05060a"), align, alpha, maxW: maxW) }
    textOut(s, jsRound(x), jsRound(y), size, css(col), align, alpha, maxW: maxW)
}
private func textOut(_ s: String, _ x: Double, _ y: Double, _ size: Int, _ c: RGBA, _ align: String, _ alpha: Double, maxW: Double? = nil) {
    if TextOverlay.on {
        if alpha * c.a > 0.01 { TextOverlay.items.append(TextOverlay.Item(s: s, x: x, y: y, size: size, color: c, align: align, alpha: alpha, maxW: maxW)) }
    } else {
        PX.fillText(s, x: x, y: y, size: size, color: c, align: align, alpha: alpha)
    }
}

/// This frame's text, collected while the scene is drawn and shown by the view on top of the canvas.
enum TextOverlay {
    struct Item { var s: String; var x: Double; var y: Double; var size: Int; var color: RGBA; var align: String; var alpha: Double; var maxW: Double? = nil }
    static var on = false
    static var items: [Item] = []
}
func pbar(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ v: Double, _ col: String, right: Bool = false, bg: String? = nil) {
    PX.fillRect(x, y, w, h, bg ?? "#1a1d26")
    let fw = jsRound(w * clamp(v, 0, 1))
    PX.fillRect(right ? x + w - fw : x, y, fw, h, col)
}

func drawHUD() {
    let g = PX, pw = Double(PW), ph = Double(PH)
    let padL = max(6.0, safeLeftPx + 4.0), padR = max(6.0, safeRightPx + 4.0)
    let top = max(7.0, safeTopPx + 4.0)
    let centerReserve = portrait ? 68.0 : 92.0
    let bw = max(46, min(150, jsRound((pw - padL - padR - centerReserve) / 2)))
    let stripH = top + 38
    hudBottomPx = stripH
    g.fillRect(0, 0, pw, stripH, "rgba(10,16,52,.78)")                    // scoreboard strip clear of the safe area
    g.fillRect(0, stripH - 1, pw, 1, "rgba(255,255,255,.22)")
    for (f, right, col) in [(P!, false, "#4a86d9"), (E!, true, "#d9534a")] {
        let x = right ? pw - padR - bw : padL
        var label = ""
        if VS != nil { label = (NET.on ? ((right ? NET.g : NET.h) ? "YOU · " : "") : "") + (right ? "P2 " : "P1 ") }
        ptxt(label + f.name, right ? pw - padR : padL, top + 7, portrait ? 6 : 7, right ? "#f0a29c" : "#9cc1f2", right ? "right" : "left", maxW: bw + 6)
        let zs: [(Zone, String)] = [(.head, "H"), (.body, "B"), (.leg, "L")]
        for (i, (k, l)) in zs.enumerated() {
            let z = f.hp[k], y = top + 10 + Double(i) * 5
            g.fillRect(x, y, bw, 4, "#3a1416")
            let wp = jsRound(bw * z.perm / 100), wc = jsRound(bw * z.cur / 100)
            g.fillRect(right ? x + bw - wp : x, y, wp, 4, "#5b6270")
            g.fillRect(right ? x + bw - wc : x, y, wc, 4, (z.cur < 25 && sin(game.t * 12) > 0) ? "#ffffff" : col)
            ptxt(l, right ? x - 2 : x + bw + 2, y + 4, 5, "#b8c7dc", right ? "right" : "left", 1, shadow: false)
        }
        do {
            let sw = jsRound(bw * 0.8), sx = right ? x + bw - sw : x, pm = jsRound(sw * clamp(f.stamMax / 100, 0, 1)), tp = jsRound(sw * clamp(f.stamina / 100, 0, 1))
            g.fillRect(sx, top + 26, sw, 3, "#1a1d26"); g.fillRect(right ? sx + sw - pm : sx, top + 26, pm, 3, "#7d5a16")       // permanent cardio (dark)
            g.fillRect(right ? sx + sw - tp : sx, top + 26, tp, 3, f.stamina < 20 && sin(game.t * 10) > 0 ? "#ff6b5a" : "#ffc23d")  // temporary cardio (bright)
        }
        let gx = right ? x + bw - jsRound(bw * 0.5) : x
        pbar(gx, top + 31, jsRound(bw * 0.5), 2, f.guardBrk > 0 ? 0 : f.guardPts / 100, f.guardBrk > 0 ? "#ff5a50" : "#a9c4dd", right: right,
             bg: (f.guardBrk > 0 && sin(game.t * 16) > 0) ? "#5a1010" : nil)
    }
    let m = max(0, Int(ceil(game.time))), tm = "\(m / 60):" + String(format: "%02d", m % 60)
    ptxt("RD \(game.round)/\(game.rounds)", pw / 2, top + 7, portrait ? 5 : 6, "#b8c7dc", "center", maxW: centerReserve - 8)
    ptxt(tm, pw / 2, top + 19, portrait ? 8 : 10, "#e9eef3", "center", maxW: centerReserve - 16)
    let wobY = stripH + (portrait ? 34 : 10)
    if P.wob > 0.3 && game.state == "fight" { ptxt("WOBBLED", padL, wobY, 7, "#ff8a7a", "left", 0.6 + 0.4 * sin(game.t * 14)) }
    if E.wob > 0.3 && game.state == "fight" { ptxt(VS != nil ? "WOBBLED" : "HE'S HURT", pw - padR, wobY, 7, VS != nil ? "#ff8a7a" : "#f4c25b", "right", 0.6 + 0.4 * sin(game.t * 14)) }
    for p in game.popups {
        let s = proj(Vec3(x: p.x, y: p.y, z: p.z)), a = clamp(1.4 - p.t, 0, 1)
        ptxt(p.txt, clamp(s.x, padL + 16, pw - padR - 16), max(stripH + 14, s.y - p.t * 20), 7, p.col, "center", a, maxW: pw * 0.45)
    }
    let cy = ph * (portrait ? 0.36 : 0.42), big = min(28, Int(jsRound(pw * 0.08)))
    let safeW = pw - padL - padR - 8
    if game.state == "intro" {
        let it = game.introT, long = game.introLen > 3
        if long && it > 3.7 { ptxt("ROUND \(game.round)", pw / 2, cy, big, "#e9eef3", "center", clamp((it - 3.7) * 1.5, 0, 1) + 0.3, maxW: safeW) }
        else if long && it > 0.9 {
            let n = Int(ceil((it - 0.9) / 0.933))
            ptxt(String(n), pw / 2, cy, big + 8, "#e6b04a", "center"); ptxt("GET READY", pw / 2, cy + 16, 7, "#e9eef3", "center")
        }
        else if it > 0.9 { ptxt("ROUND \(game.round)", pw / 2, cy, big, "#e9eef3", "center", maxW: safeW) }
        else { ptxt("FIGHT!", pw / 2, cy, big, "#e6b04a", "center", clamp(it / 0.5 + 0.2, 0, 1), maxW: safeW) }
    }
    if game.state == "fight" {
        let downY = portrait ? stripH + 46 : cy
        if VS != nil {
            for f in [P!, E!] where f.state == .down && !f.final && !f.getting {
                ptxt((f === P ? "P1" : "P2") + " DOWN: BLOCK TO COVER · TAP TO GET UP", pw / 2, downY, 6, "#ff8a7a", "center", 0.75 + 0.25 * sin(game.t * 8), maxW: safeW)
            }
        }
        else if P.state == .down && !P.final && !P.getting { ptxt("HOLD BLOCK TO COVER · TAP TO GET UP", pw / 2, downY, 6, "#ff8a7a", "center", 0.75 + 0.25 * sin(game.t * 8), maxW: safeW) }
        else if E.state == .down && !E.final && !E.getting && !P.gnpOn { ptxt("HE'S DOWN! TAP A STRIKE: GROUND & POUND", pw / 2, downY, 6, "#f4c25b", "center", 0.75 + 0.25 * sin(game.t * 8), maxW: safeW) }
    }
    if game.state == "decisionScene" { drawDecision() }
    if game.state == "koEnd" { ptxt((P.subm != nil || E.subm != nil) ? "TAP OUT" : (P.tko || E.tko) ? "T.K.O." : "K.O.", pw / 2, cy, big + 8, "#ff6b5a", "center", maxW: safeW) }
    if GR != nil && game.state == "fight" { drawGroundHUD(P); if VS != nil { drawGroundHUD(E) } }
    if P.cl != nil && VS == nil && game.state == "fight" {
        let clText: String
        switch INMODE {
        case .touch:
            clText = P.cl == .att ? "REAR LEG: KNEE · HAND: ELBOW · GRAB: BREAK" : "MOVE AWAY TO BREAK · GRAB: FIGHT TIE"
        case .kb:
            clText = P.cl == .att ? "L KNEE · O ELBOW · 6 TRIP · 5 BREAK" : "HOLD AWAY TO BREAK · 5 FIGHT TIE"
        case .pad:
            clText = P.cl == .att ? "B KNEE · RT+X/Y ELBOW · RB+A TRIP · RB+X BREAK" : "HOLD AWAY TO BREAK · RB+X FIGHT TIE"
        }
        let barW = min(210, pw - padL - padR), barX = (pw - barW) / 2
        let barY = portrait ? stripH + 34 : ph - max(24, safeBottomPx + 18)
        g.fillRect(barX, barY, barW, 14, "rgba(8,10,16,.82)")
        g.fillRect(barX, barY, barW, 1, "rgba(255,194,61,.6)")
        ptxt(clText, pw / 2, barY + 10, 5, "#e2e8f2", "center", maxW: barW - 8)
    }
    if game.state == "roundEnd" { ptxt("END OF ROUND", pw / 2, cy, Int(jsRound(Double(big) * 0.75)), "#e9eef3", "center", maxW: safeW) }
    if let t = game.toast, t.life > 0 {
        game.toast = (t.text, t.life - 1.0 / 60)
        let ta = clamp(t.life, 0, 1)
        let ty = portrait ? stripH + 22 : ph - max(10, safeBottomPx + 8)
        let tw = min(200, pw - padL - padR)
        g.fillRect((pw - tw) / 2, ty - 9, tw, 13, "rgba(8,10,16,.78)", alpha: ta)
        ptxt(t.text, pw / 2, ty, 6, "#ffc23d", "center", ta, maxW: tw - 8)
    }
}

/// Paced by the announcer: each judge's card appears as it is read.
func drawDecision() {
    guard let R = game.res, let D = game.dec else { return }
    let T = R.T, g = PX, pw = Double(PW), ph = Double(PH)
    let padL = max(8.0, safeLeftPx + 6.0), padR = max(8.0, safeRightPx + 6.0)
    let w = min(300, pw - padL - padR), x = (pw - w) / 2, y = jsRound(ph * (portrait ? 0.44 : 0.42))
    if R.raised {
        if let win = D.win {
            let a = clamp((T - (R.raiseT ?? 0)) * 3, 0, 1)
            let wy = max(safeTopPx + 24, ph * 0.2)
            ptxt(win ? P.name : E.name, pw / 2, wy, portrait ? 13 : 16, win ? "#9cc1f2" : "#f0a29c", "center", a, maxW: w)
            ptxt(D.how.uppercased(), pw / 2, wy + 15, 7, "#e6b04a", "center", a, maxW: w)
        }
        return
    }
    let pa = clamp(T * 3, 0, 1)
    g.fillRect(x, y - 22, w, 86, "#07090e", alpha: pa * 0.92); g.fillRect(x, y - 22, w, 2, "#e6b04a", alpha: pa * 0.92)
    ptxt("TO THE JUDGES' SCORECARDS", pw / 2, y - 10, 7, "#cdd6df", "center", pa, maxW: w - 12)
    let rev = R.revealT != nil
    for (i, j) in D.J.enumerated() {
        if i >= R.jShown { continue }
        let a = clamp((T - (i < R.jT.count ? R.jT[i] : 0)) * 3, 0, 1), hi = max(j.p, j.e), lo = min(j.p, j.e), pwn = j.p > j.e, ewn = j.e > j.p
        ptxt(j.name.uppercased(), x + 8, y + 6 + Double(i) * 12, 6, "#93a3b3", "left", a, maxW: w * 0.48)
        ptxt("\(hi)-\(lo)" + (rev && (pwn || ewn) ? " " + (pwn ? P.name : E.name) : ""), x + w - 8, y + 6 + Double(i) * 12, 6, rev ? (pwn ? "#9cc1f2" : ewn ? "#f0a29c" : "#e9eef3") : "#e9eef3", "right", a, maxW: w * 0.48)
    }
    if rev, let rt = R.revealT { ptxt(D.win == nil ? "IT IS A " + D.how.uppercased() : "WINNER BY " + D.how.uppercased(), pw / 2, y + 54, 6, "#e6b04a", "center", clamp((T - rt) * 3, 0, 1), maxW: w - 12) }
}

// MARK: - the grapple assist

func parrow(_ x: Double, _ y: Double, _ dir: String, _ sz: Double, _ col: String) {
    let pts: [CGPoint]
    switch dir {
    case "up": pts = [CGPoint(x: x, y: y - sz), CGPoint(x: x + sz, y: y + sz * 0.6), CGPoint(x: x - sz, y: y + sz * 0.6)]
    case "down": pts = [CGPoint(x: x, y: y + sz), CGPoint(x: x + sz, y: y - sz * 0.6), CGPoint(x: x - sz, y: y - sz * 0.6)]
    case "left": pts = [CGPoint(x: x - sz, y: y), CGPoint(x: x + sz * 0.6, y: y - sz), CGPoint(x: x + sz * 0.6, y: y + sz)]
    default: pts = [CGPoint(x: x + sz, y: y), CGPoint(x: x - sz * 0.6, y: y - sz), CGPoint(x: x - sz * 0.6, y: y + sz)]
    }
    PX.fillPolygon(pts, css(col))
}
/// Words for the thing to press, matching what the player is holding.
struct Verbs { var flick: String; var dir: (String) -> String; var subs: String; var race: String; var cover: String; var hit: String }
func verbs() -> Verbs {
    switch INMODE {
    case .pad: return Verbs(flick: "FLICK THE RIGHT STICK", dir: { _ in "FLICK" }, subs: "HOLD LT FOR SUBMISSIONS", race: "FLICK IT FIRST", cover: "HOLD RT TO COVER UP", hit: "X / Y PUNCH   RT + X / Y ELBOW")
    case .touch: return Verbs(flick: "TAP AN ARROW BUTTON", dir: { _ in "TAP" }, subs: "TAP SUBMISSIONS FOR SUBMISSIONS", race: "TAP THE GLOWING ARROW FIRST", cover: "HOLD BLOCK TO COVER UP", hit: "STRIKE BUTTONS PUNCH")
    case .kb: return Verbs(flick: "PRESS W A S D", dir: { "PRESS " + ["up": "W", "down": "S", "left": "A", "right": "D"][$0]! }, subs: "HOLD SHIFT FOR SUBMISSIONS", race: "PRESS THE KEY FIRST", cover: "HOLD F TO COVER UP", hit: "J / K PUNCH   O ELBOW")
    }
}
func drawGroundHUD(_ Fin: Fighter) {
    guard let G = GR, Fin.gpos != nil else { return }
    let g = PX, F = Fin, pw = Double(PW), ph = Double(PH)
    let padL = max(6.0, safeLeftPx + 4.0), padR = max(6.0, safeRightPx + 4.0)
    let vs = VS != nil, tag = vs ? (F === P ? "P1" : "P2") : "YOU", V = verbs(), touch = !vs && INMODE == .touch
    let NAVY = "#14205e", RED = "#d62828", GREEN = "#18a058", GREY = "#8d96ad"
    let CX = vs ? jsRound(pw * (F === P ? 0.25 : 0.75)) : portrait ? pw / 2 : (touch ? jsRound(pw * 0.62) : pw / 2)
    let top = portrait ? hudBottomPx + 34 : max(hudBottomPx + 6, ph * 0.2)
    func panel(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ edge: String? = nil) {
        g.fillRect(x + 2, y + 2, w, h, "rgba(0,0,0,.35)"); g.fillRect(x, y, w, h, "rgba(255,255,255,.96)"); g.fillRect(x, y, w, 2, edge ?? NAVY)
    }
    func T(_ s: String, _ x: Double, _ y: Double, _ sz: Int, _ col: String, _ al: String = "center", maxW: Double? = nil) {
        ptxt(s, x, y, sz, col, al, 1, shadow: false, maxW: maxW)
    }
    if G.entry != nil { return }
    if let s = G.sub {
        if vs && F !== P { return }                                                     // one shared panel in versus
        let C = (vs || portrait) ? pw / 2 : CX
        let w = portrait ? (pw - padL - padR - 16) : min(pw * (touch ? 0.56 : 0.62), 230)
        let x = jsRound(C - w / 2), y = jsRound(portrait ? top + 28 : ph * 0.29)
        let me: String? = vs ? nil : (F === s.att ? "att" : "def")
        func nm(_ f: Fighter) -> String { vs ? (f === P ? "P1" : "P2") : f === P ? "YOU" : cap1(f.name).uppercased() }
        panel(x - 6, y - 26, w + 12, 86, RED)
        T(s.name.uppercased(), C, y - 13, 8, RED, maxW: w)
        T(vs ? nm(s.att) + " HAS " + nm(s.def) : me == "att" ? "YOU HAVE HIM - MAKE HIM TAP" : "HE HAS YOU - GET OUT", C, y - 2, 5, NAVY, maxW: w)
        let bx = x + 24, bwid = max(40, w - 48)
        g.fillRect(bx, y + 4, bwid, 9, "#d9dee9"); g.fillRect(bx, y + 13, bwid, 1, NAVY)
        let fw = jsRound(bwid * clamp(s.bar, 0, 1))
        g.fillHorizontalGradient(x: bx, y: y + 4, w: bwid, h: 9, fillWidth: fw, from: css("#ffc23d"), to: css("#ff2b2b"))
        T("OUT", x + 1, y + 12, 5, GREEN, "left"); T("TAP", x + w - 1, y + 12, 5, RED, "right")
        let left = max(0, Int(ceil(SUB_TIME - s.t)))
        T(me == "def" ? "HOLD ON: \(left)s" : me == "att" ? "\(left)s TO FINISH IT" : "\(left)s LEFT", C, y + 23, 5, "#4a5578", maxW: w)
        if let p = s.p, s.res == nil {
            let k = clamp(1 - (s.t - s.open) / SUB_WIN, 0, 1)
            parrow(C, y + 37, p, 7 + jsRound(sin(game.t * 16) * 1.2), "#ff9f1c")
            g.fillRect(jsRound(C - 26 * k), y + 47, jsRound(52 * k), 2, "#ff9f1c")
            T((vs ? "RACE! " : "") + V.race + (INMODE == .kb ? ": " + ["up": "W", "down": "S", "left": "A", "right": "D"][p]! : ""), C, y + 56, 5, NAVY, maxW: w)
        } else if let res = s.res {
            let wonBy: Fighter? = res == "att" ? s.att : res == "def" ? s.def : nil
            var t2: String, col: String
            if wonBy == nil { t2 = "NOBODY GOT IT"; col = GREY }
            else if vs { t2 = nm(wonBy!) + (res == "att" ? " CRANKS IT" : " FIGHTS IT OFF"); col = wonBy === P ? "#2f6fe0" : RED }
            else if wonBy === F { t2 = res == "att" ? "TIGHTER!" : "LOOSER!"; col = GREEN }
            else { t2 = (s.wrong ? "WRONG WAY - " : "TOO SLOW - ") + (res == "att" ? "HE CRANKS IT" : "HE FIGHTS IT"); col = RED }
            T(t2, C, y + 44, 6, col, maxW: w)
        } else { T("GET READY...", C, y + 44, 6, "#4a5578", maxW: w) }
        return
    }
    let layer = subHeld(F), opts = gopts(G.pos, F.gpos!, layer), hasSubs = !gopts(G.pos, F.gpos!, true).isEmpty
    let theirs: GAttempt? = (G.att != nil && G.att!.who !== F) ? G.att : nil, mineA: GAttempt? = (G.att != nil && G.att!.who === F) ? G.att : nil
    let cd = game.t < (G.cd[F.id] ?? 0)
    // header: where you are, and what to do about it
    let hw = vs ? min(170, pw * 0.46) : portrait ? (pw - padL - padR) : min(260, pw * (touch ? 0.62 : 0.7))
    let hx = jsRound(CX - hw / 2), hy = jsRound(top - 4)
    if touch {
        // the arrow buttons carry the options; up here just say where you are and what's happening
        panel(hx, hy, hw, theirs != nil ? 36 : 26, theirs != nil ? RED : NAVY)
        T(POSNAME[G.pos]! + " - " + tag + (F.gpos == .top ? " ON TOP" : " ON BOTTOM"), CX, hy + 11, 6, NAVY, maxW: hw - 10)
        T(layer ? "SUBMISSIONS: TAP ONE" : "TAP A BUTTON TO TRY IT", CX, hy + 20, 5, layer ? RED : "#4a5578", maxW: hw - 10)
        if let th = theirs {
            T("HE IS GOING FOR \(th.opt.label)! TAP RED", CX, hy + 30, 5, RED, maxW: hw - 10)
            g.fillRect(hx + 4, hy + 33, jsRound((hw - 8) * clamp(th.t / th.dur, 0, 1)), 2, RED)
        }
        if let m = mineA { g.fillRect(hx + 4, hy + 23, jsRound((hw - 8) * clamp(m.t / m.dur, 0, 1)), 2, GREEN) }
        return
    }
    let dx = vs ? min(46, pw * 0.11) : min(72, pw * 0.2), dyy = 14.0, cy = hy + 42, phh = dyy * 2 + 50
    panel(hx, hy, hw, phh + (theirs != nil ? 10 : 0), theirs != nil ? RED : NAVY)
    T(POSNAME[G.pos]! + " - " + tag + (F.gpos == .top ? " ON TOP" : " ON BOTTOM"), CX, hy + 10, 6, NAVY, maxW: hw - 10)
    T(layer ? (hasSubs ? "SUBMISSIONS - " + V.flick : "NO SUBMISSIONS FROM HERE") : V.flick + " TO TRY ONE", CX, hy + 19, 5, layer ? RED : "#4a5578", maxW: hw - 10)
    let pos: [String: (Double, Double)] = ["up": (CX, cy - dyy), "down": (CX, cy + dyy), "left": (CX - dx, cy), "right": (CX + dx, cy)]
    for d in DIRS {
        let o = opts[d], (x, y) = pos[d]!
        let hot = theirs?.dir == d, act = mineA?.dir == d
        let col = hot ? (sin(game.t * 20) > 0 ? RED : "#ff9f1c") : act ? GREEN : o != nil ? (cd ? GREY : (o!.sub != nil ? RED : NAVY)) : "#c3c9d8"
        guard let op = o else { parrow(x, y, d, 2, col); continue }
        let wdt = Double(op.label.count) * 5 + 10, x0 = jsRound(x - wdt / 2)
        parrow(x0 + 3, y, d, 3, col); T(op.label, x0 + 10, y + 3, 5, col, "left")
    }
    if let m = mineA { g.fillRect(hx + 6, hy + 23, jsRound((hw - 12) * clamp(m.t / m.dur, 0, 1)), 2, GREEN) }
    var fy = cy + dyy + 13
    if let th = theirs {
        T("HE IS GOING FOR \(th.opt.label)! \(V.dir(th.dir)) THE SAME WAY TO STOP IT", CX, fy, 5, RED, maxW: hw - 12)
        g.fillRect(hx + 6, fy + 2, jsRound((hw - 12) * clamp(th.t / th.dur, 0, 1)), 2, RED); fy += 10
    }
    T(F.gpos == .top ? (G.pos == "guard" ? "IN HIS GUARD: PASS TO STRIKE" : G.pos == "half" ? "HALF GUARD: SHORT PUNCHES ONLY" : V.hit) : V.cover, CX, fy, 5,
      F.gpos == .top && G.pos == "guard" ? "#c0392b" : "#4a5578", maxW: hw - 12); fy += 8
    if !layer && hasSubs { T(V.subs, CX, fy, 5, RED, maxW: hw - 12) }
}
