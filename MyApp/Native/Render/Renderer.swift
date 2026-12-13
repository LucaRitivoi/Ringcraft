import Foundation
import CoreGraphics

// Port of "frame": the whole picture for one tick.

func renderScene(_ raw: Double) {
    resizePixelCanvas()
    TextOverlay.items.removeAll(keepingCapacity: true)
    if walkoutActive() { drawWalkout(raw); cam.tfRoll = 0; cam.tfScale = 1; return }
    updateCamera(raw)
    refTick(min(raw, 0.1)); annTick(raw)
    let g = PX
    let V = drawArena(g)
    drawFence(g, V, front: false)
    // shadows. (In the web game the standing shadow is positioned with an undefined height, so it never draws: only a fighter
    // who is lying down or on the bottom of a ground position casts one. Same here.)
    for f in [P!, E!] {
        let lie = f.fall > 0.05 || f.gpos == .bot
        if !lie { continue }
        let at: Vec3 = (f.gpos == .bot && f.gjCur != nil) ? mix3(f.gjCur!["chest"]!, f.gjCur!["hipC"]!, 0.4) : downPt(f, 0.9)
        let c = proj(at)
        g.fillEllipse(cx: jsRound(c.x), cy: jsRound(c.y), rx: cam.S * 0.9, ry: cam.S * 0.22, css("rgba(0,0,0,.4)"))
    }
    // fighters, far one first
    buildFighter(P, RG[0], 0); buildFighter(E, RG[1], 1)
    func dep(_ x: Double, _ z: Double) -> Double { proj(Vec3(x: x, y: 0, z: z)).v }          // fighters, referee and announcer, far ones first
    var items: [(Double, () -> Void)] = []
    if lyingScene() { items.append(((dep(P.x, P.z) + dep(E.x, E.z)) / 2, { drawTangle([(P, RG[0], 0), (E, RG[1], 1)], g) })) }
    else {
        items.append((dep(P.x, P.z), { drawFighter(P, RG[0], g) }))
        items.append((dep(E.x, E.z), { drawFighter(E, RG[1], g) }))
    }
    for (person, id) in showPeople() { items.append((dep(person.x, person.z) + 0.01, { drawPerson(person, id) })) }
    items.sort { $0.0 > $1.0 }
    for it in items { it.1() }
    // hit sparks as chunky pixels
    for q in game.parts {
        let k = 1 - q.t / q.life, s = proj(Vec3(x: q.x, y: q.y, z: q.z)), sz = q.kind == 2 ? Int(jsRound(4 * k + 2)) : 2
        let col = q.blk ? RGBA(r: 200, g: 215, b: 230, a: k) : (q.kind == 1 ? RGBA(r: 255, g: 190, b: 80, a: k) : RGBA(r: 255, g: 245, b: 220, a: k))
        g.fillRect(jsRound(s.x) - Double(sz >> 1), jsRound(s.y) - Double(sz >> 1), Double(sz), Double(sz), col)
    }
    if !(cam.persp != 0 && (game.state == "koScene" || game.state == "decisionScene")) { drawFence(g, V, front: true) }
    let skipX = Double(PW) - max(6, safeRightPx + 6), skipY = max(10, safeTopPx + 10)
    if game.state == "announce" { drawCaption(); ptxt("TAP TO SKIP", skipX, skipY, 5, "#93a3b3", "right", 0.75) }
    else if game.state == "koScene" || game.state == "decisionScene" { ptxt("TAP TO SKIP", skipX, skipY, 5, "#93a3b3", "right", 0.65) }
    else if game.state != "menu" { drawHUD() }                // no scoreboard behind the menus
    // rocked: the whole picture tilts and doubles up
    let rk = cam.rk
    if rk > 0.03 {
        g.overlaySelf(dx: Int(jsRound(sin(game.t * 1.7) * 4 * rk)), dy: Int(jsRound(cos(game.t * 1.3) * 2 * rk)), alpha: 0.35 * rk)
        let beat = pow(max(0, sin(game.t * .pi * 1.7)), 8)
        g.fillRadialVignette(cx: Double(PW) / 2, cy: Double(PH) / 2, r0: Double(PH) * (0.35 - 0.1 * rk), r1: Double(PW) * 0.65,
                             inner: RGBA(r: 0, g: 0, b: 0, a: 0), outer: RGBA(r: (60 + 120 * beat).rounded(), g: 4, b: 4, a: rk * (0.7 + 0.2 * beat)))
        if beat > 0.9 && !cam.beat { cam.beat = true; sfx.heart(rk) } else if beat < 0.5 { cam.beat = false }
    }
    let roll = rk * (sin(game.t * 1.3) * 4.5 + sin(game.t * 3.1) * 1.2)
    cam.tfRoll = rk > 0.03 ? roll : 0
    cam.tfScale = rk > 0.03 ? 1.04 + 0.02 * rk : 1
}
