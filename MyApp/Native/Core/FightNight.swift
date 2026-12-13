import Foundation
import CoreGraphics

// Port of "fight night: the referee, the ring announcer, walkouts, introductions and the result".
// The referee and the announcer are pure presentation, worked out every frame from the fight state.

// MARK: - looks for the people who are not fighters

func registerFightNightLooks() {
    LOOK["REF"] = Look(skin: [205, 160, 125], hair: [45, 32, 26], trunks: [22, 22, 28], glove: [120, 175, 230], shirt: [36, 38, 50], pants: [22, 22, 28], shoe: [14, 14, 18])
    LOOK["ANN"] = Look(skin: [222, 180, 146], hair: [70, 50, 38], trunks: [20, 20, 26], glove: [222, 180, 146], shirt: [24, 24, 34], pants: [24, 24, 34], shoe: [12, 12, 14],
                       front: [242, 242, 246], tie: [190, 28, 38], mic: true)
    // each fighter walks out with his corner: a head coach and two cornermen in team shirts in the corner colour
    for (k, col) in [("B", [40.0, 95, 200]), ("R", [200.0, 45, 45])] {
        LOOK["C1" + k] = Look(skin: [200, 150, 115], hair: [30, 22, 18], beard: true, trunks: [20, 20, 24], glove: [200, 150, 115], shirt: col, pants: [26, 26, 32], shoe: [16, 16, 20])
        LOOK["C2" + k] = Look(skin: [150, 105, 75], hair: [18, 14, 12], trunks: [20, 20, 24], glove: [150, 105, 75], shirt: col.map { $0 * 0.8 }, pants: [30, 30, 36], shoe: [16, 16, 20])
        LOOK["C3" + k] = Look(skin: [230, 190, 160], hair: [120, 80, 40], trunks: [20, 20, 24], glove: [230, 190, 160], shirt: [24, 24, 30], pants: [30, 30, 36], shoe: [16, 16, 20], front: col)
    }
}
private let _looksRegistered: Bool = { registerFightNightLooks(); return true }()
func ensureFightNightLooks() { _ = _looksRegistered }

struct Arms { var L: Vec3? = nil; var R: Vec3? = nil }
/// A standing / walking person: position, facing, walk phase, crouch, and optional hand targets (world points).
final class Person {
    var x = 0.0, z = 0.0, yaw = 0.0
    var walk = 0.0, spd = 0.0, crouch = 0.0
    var arms: Arms? = nil
    var vis = false
    var nod = 0.0
    var bulk = 1.0
    var warnT = -9.0
    var initialised = false
    var rig = Rig()
}

func personRig(_ o: Person, _ g: Rig) {
    let F = Vec2(x: cos(o.yaw), y: sin(o.yaw)), Rt = Vec2(x: -F.y, y: F.x), w = o.walk, sp = o.spd, cr = o.crouch
    let hipY = 0.93 - 0.3 * cr + abs(sin(w)) * 0.025 * sp, lean = 0.05 * sp + 0.2 * cr
    g[.hipC] = Vec3(x: o.x, y: hipY, z: o.z)
    g[.chest] = Vec3(x: o.x + F.x * lean, y: hipY + 0.5 - 0.05 * cr, z: o.z + F.y * lean)
    func off(_ n: Jt, _ c: Vec3, _ k: Double) { g[n] = Vec3(x: c.x + Rt.x * k, y: c.y, z: c.z + Rt.y * k) }
    off(.shL, g[.chest], -0.2); off(.shR, g[.chest], 0.2); off(.hipL, g[.hipC], -0.1); off(.hipR, g[.hipC], 0.1)
    let nod = o.nod, ch = g[.chest]
    g[.head] = Vec3(x: ch.x + F.x * (0.03 + 0.05 * cr + nod), y: ch.y + 0.27, z: ch.z + F.y * (0.03 + 0.05 * cr + nod))
    let hd = g[.head]
    g[.neck] = Vec3(x: ch.x + (hd.x - ch.x) * 0.18, y: ch.y + (hd.y - ch.y) * 0.18, z: ch.z + (hd.z - ch.z) * 0.18)
    for left in [true, false] {
        let sg: Double = left ? -1 : 1, ph = w + (left ? 0 : .pi), H = g[left ? .hipL : .hipR]
        let stride = sin(ph) * 0.25 * sp + (cr > 0.3 ? (left ? 0.18 : -0.12) * cr : 0), lift = max(0, cos(ph)) * 0.1 * sp
        var r = ik3(H, Vec3(x: o.x + F.x * stride + Rt.x * sg * (0.12 + 0.1 * cr), y: 0.085 + lift, z: o.z + F.y * stride + Rt.y * sg * (0.12 + 0.1 * cr)), LEG1, LEG2, Vec3(x: F.x, y: 0.3, z: F.y))
        g[left ? .kneeL : .kneeR] = r.e; g[left ? .ankL : .ankR] = r.w
        let S = g[left ? .shL : .shR], T = left ? o.arms?.L : o.arms?.R
        var b: Vec3
        if let T = T { b = T }
        else if cr > 0.45 { b = Vec3(x: g[.hipC].x + F.x * 0.32 + Rt.x * sg * 0.16, y: hipY - 0.08, z: g[.hipC].z + F.y * 0.32 + Rt.y * sg * 0.16) }       // hands on his knees
        else { let sw = -sin(ph) * 0.17 * sp; b = Vec3(x: S.x + F.x * sw + Rt.x * sg * 0.06, y: S.y - 0.6, z: S.z + F.y * sw + Rt.y * sg * 0.06) }
        r = ik3(S, b, ARM1, ARM2 + 0.02, Vec3(x: -F.x * 0.4 + Rt.x * sg * 0.3, y: -1, z: -F.y * 0.4 + Rt.y * sg * 0.3))
        let el = r.e, wr = r.w, ex = wr.x - el.x, ey = wr.y - el.y, ez = wr.z - el.z, l = max((ex * ex + ey * ey + ez * ez).squareRoot(), 1e-9)
        if left { g[.elL] = el; g[.wrL] = wr; g[.hndL] = Vec3(x: wr.x + ex / l * 0.09, y: wr.y + ey / l * 0.09, z: wr.z + ez / l * 0.09) }
        else { g[.elR] = el; g[.wrR] = wr; g[.hndR] = Vec3(x: wr.x + ex / l * 0.09, y: wr.y + ey / l * 0.09, z: wr.z + ez / l * 0.09) }
    }
    g.fx = F.x; g.fz = F.y; g.rot = 0
}
private let personDummy = Fighter()
func drawPerson(_ o: Person, _ id: String) {
    let g = o.rig
    personRig(o, g)
    let c = proj(Vec3(x: o.x, y: 0, z: o.z)), S = cam.persp != 0 ? c.s : cam.S
    PX.fillEllipse(cx: jsRound(c.x), cy: jsRound(c.y), rx: S * 0.34, ry: S * (cam.persp != 0 ? 0.06 : 0.11), css("rgba(0,0,0,.35)"))
    if cam.persp != 0 { cam.drawS = proj(Vec3(x: o.x, y: 1, z: o.z)).s }
    let f = personDummy
    f.id = id; f.bulk = o.bulk; f.health = 100; f.state = .idle; f.stun = 0; f.wob = 0; f.flash = 0
    drawFighter(f, g, PX); cam.drawS = nil
}

// MARK: - the referee and the announcer

let REF = Person()
let ANN = Person()
func awayVec() -> Vec2 { Vec2(x: sin(cam.yaw), y: -cos(cam.yaw)) }          // the direction going away from the camera
let RESX = 0.62
/// Where the referee holds each man's wrist.
func holdPts(_ res: DecisionRes?) -> (P: Vec3, E: Vec3) {
    func up(_ w: String) -> Bool { res != nil && res!.raised && res!.win == w }
    return (up("P") ? Vec3(x: -0.36, y: 2.06, z: 0.08) : Vec3(x: -0.33, y: 1.0, z: 0.16), up("E") ? Vec3(x: 0.36, y: 2.06, z: 0.08) : Vec3(x: 0.33, y: 1.0, z: 0.16))
}
func refTick(_ dt: Double) {
    ensureFightNightLooks()
    let st = game.state, t = game.t, R = REF
    var tx = R.x, tz = R.z
    var face: Double? = nil, cr = 0.0, arms: Arms? = nil, vis = true
    let mid = Vec2(x: (P.x + E.x) / 2, y: (P.z + E.z) / 2)
    if st == "decisionScene" || st == "koScene" {
        tx = 0; tz = -0.12; face = .pi / 2; let h = holdPts(game.res); arms = Arms(L: h.E, R: h.P)
    } else if st == "announce" {
        let late = game.sh?.tag == "ref"; tx = late ? 0 : -1.1; tz = late ? -0.2 : -1.25; face = .pi / 2
        if late { arms = Arms(L: Vec3(x: -0.25, y: 1.25, z: 0.25), R: Vec3(x: 0.25, y: 1.25, z: 0.25)) }
    } else if st == "intro" {
        tx = mid.x; tz = mid.y - 0.55; face = .pi / 2
        let it = game.introT
        if it < 1.1 { let k = clamp((1.1 - it) / 0.5, 0, 1); arms = Arms(L: nil, R: Vec3(x: tx - 0.2, y: 2.0 - 1.0 * k, z: tz + 0.3 * k)) }
    } else if st == "fight" || st == "roundEnd" || st == "koEnd" {
        var dx = E.x - P.x, dz = E.z - P.z
        let dl = max(hyp(dx, dz), 1e-9); dx /= dl; dz /= dl
        var nx = -dz, nz = dx
        let A = awayVec()
        if nx * A.x + nz * A.y < 0 { nx = -nx; nz = -nz }
        let down = GR != nil || P.state == .down || E.state == .down
        let loser: Fighter? = st == "koEnd" ? (P.final ? P : E.final ? E : nil) : nil
        if let loser = loser {
            let lp: Vec3 = loser.fall > 0.3 ? downPt(loser, 0.7) : Vec3(x: loser.x, y: 0, z: loser.z)
            tx = lp.x + nx * 0.7; tz = lp.z + nz * 0.7; cr = 0.15
            let k = sin(t * 10)
            arms = Arms(L: Vec3(x: R.x + k * 0.25, y: 2.0, z: R.z + 0.05), R: Vec3(x: R.x - k * 0.25, y: 2.0, z: R.z + 0.05))
        } else {
            let pc: Vec2 = GR != nil ? Vec2(x: GR!.ox + GR!.ux * 0.4, y: GR!.oz + GR!.uz * 0.4) : mid, d = down ? 1.45 : 2.25
            tx = pc.x + nx * d; tz = pc.y + nz * d; cr = down ? 0.65 : 0
            if !down && (P.cl != nil || E.cl != nil) { tx = mid.x + nx * 1.35; tz = mid.y + nz * 1.35 }
        }
        // stay inside the fence
        for _ in 0..<4 { let room = ringRoom(tx, tz); if room > 0.45 { break }; let l = max(hyp(tx, tz), 1e-9); tx -= tx / l * 0.35; tz -= tz / l * 0.35 }
        if R.warnT > t - 1.2 { var a = arms ?? Arms(); a.R = Vec3(x: R.x + cos(R.yaw) * 0.55, y: 1.55, z: R.z + sin(R.yaw) * 0.55); arms = a }         // "defend yourself!"
    } else { vis = false }
    R.vis = vis
    if !vis { R.initialised = false; return }
    if !R.initialised { R.x = tx; R.z = tz; R.initialised = true }
    let ex = tx - R.x, ez = tz - R.z, el = hyp(ex, ez), v = min(2.8, el * 3.2)
    if el > 0.03 { R.x += ex / el * v * dt; R.z += ez / el * v * dt }
    R.spd = lerp(R.spd, clamp(v / 1.7, 0, 1), 1 - exp(-dt * 8)); R.walk += v * dt * 5.4
    let want = (face != nil && el < 0.4) ? face! : el > 0.25 ? atan2(ez, ex) : atan2(mid.y - R.z, mid.x - R.x)
    R.yaw += angdiff(want, R.yaw) * (1 - exp(-dt * 6)); R.crouch = lerp(R.crouch, cr, 1 - exp(-dt * 5)); R.arms = arms
}
func annTick(_ dt: Double) {
    let st = game.state, A = ANN
    A.vis = st == "announce" || st == "decisionScene" || st == "koScene"
    if !A.vis { return }
    if st == "announce" { A.x = 0; A.z = 0.55; A.yaw = .pi / 2 } else { A.x = 1.75; A.z = 0.75; A.yaw = .pi / 2 + 0.35 }
    let F = Vec2(x: cos(A.yaw), y: sin(A.yaw)), Rt = Vec2(x: -F.y, y: F.x), hy = 1.62, talk = Speech.shared.isSpeaking
    var arms = Arms(L: nil, R: Vec3(x: A.x + F.x * 0.16 + Rt.x * 0.05, y: hy - 0.04, z: A.z + F.y * 0.16 + Rt.y * 0.05))           // microphone at the mouth
    if let L = game.sh?.point, st == "announce" { let f = L == "P" ? P! : E!; arms.L = Vec3(x: A.x + (f.x - A.x) * 0.3, y: 1.75, z: A.z + (f.z - A.z) * 0.3 + 0.1) }
    else if talk { arms.L = Vec3(x: A.x + Rt.x * -0.3 + F.x * 0.25, y: 1.3 + 0.06 * sin(game.t * 5), z: A.z + Rt.y * -0.3 + F.y * 0.25) }
    A.arms = arms
    A.nod = talk ? 0.02 * sin(game.t * 7) : 0
}
/// The people who are not fighters, in depth order with the fighters.
func showPeople() -> [(Person, String)] {
    var L: [(Person, String)] = []
    if REF.vis { L.append((REF, "REF")) }
    if ANN.vis { L.append((ANN, "ANN")) }
    return L
}

// MARK: - the ring announcer's voice

/// Every line waits for the one before it to FINISH (the voice's own 'done' signal, or reading time when the sound is off).
enum ANNQ { static var pend = false, id = 0; static var endT = 0.0 }
func voiceOn() -> Bool { !muted && commOn }
func estD(_ t: String) -> Double { 1.3 + Double(t.count) * 0.07 }                          // roughly how long a line takes to say or read
func nowSec() -> Double { Date().timeIntervalSinceReferenceDate }
@discardableResult
func annSay(_ text: String) -> Bool {
    if !voiceOn() || text.isEmpty { return false }
    ANNQ.id += 1
    let id = ANNQ.id
    ANNQ.pend = true
    return Speech.shared.speak(text, voice: COMVOICE.announcerVoice(), rate: 0.9, pitch: 0.92, volume: 1) {
        if id == ANNQ.id { ANNQ.pend = false; ANNQ.endT = nowSec() }
    }
}
func annStop() { ANNQ.id += 1; ANNQ.pend = false; Speech.shared.cancel() }

struct SeqLine { var text: String; var tag: String?; var speak = true }
/// A list of lines said one after another (the announcement, the result).
class LineSeq {
    var T = 0.0
    var li = 0
    var L: [SeqLine] = []
    var cap = ""
    var tag: String? = nil
    var lineT = 0.0
    var est = 0.0
    var lead = 0.3
    var spoke = false
    var doneT: Double? = nil
    func lineDone() -> Bool {
        let el = T - lineT
        if spoke { return (el > 1 && !ANNQ.pend && nowSec() - ANNQ.endT > 0.4) || el > est * 1.6 + 1.5 }    // the voice has finished (with a fallback if the device never says so)
        return el >= est
    }
    func seqTick(_ raw: Double, _ onStart: ((SeqLine, Int) -> Void)? = nil) {
        T += raw
        if li >= L.count { if doneT == nil && lineDone() { doneT = T }; return }
        if li == 0 ? T >= lead : lineDone() {
            let l = L[li]
            cap = l.text; tag = l.tag; lineT = T; est = l.speak ? estD(l.text) : min(3.4, estD(l.text)); spoke = l.speak && annSay(l.text); li += 1
            onStart?(l, li - 1)
        }
    }
}
func capWrap(_ s: String, _ n: Int) -> [String] {
    var out: [String] = [], cur = ""
    for x in s.split(separator: " ") {
        if (cur + " " + x).trimmingCharacters(in: .whitespaces).count > n { out.append(cur.trimmingCharacters(in: .whitespaces)); cur = String(x) } else { cur += " " + x }
    }
    if !cur.trimmingCharacters(in: .whitespaces).isEmpty { out.append(cur.trimmingCharacters(in: .whitespaces)) }
    return out
}
func drawCaption() {
    guard let txt = game.sh?.cap, !txt.isEmpty else { return }
    let padL = max(8.0, safeLeftPx + 6.0), padR = max(8.0, safeRightPx + 6.0)
    let boxW = Double(PW) - padL - padR
    let n = portrait ? 28 : 48, lines = capWrap(txt, n), h = Double(lines.count) * 10 + 10, y = Double(PH) - h - max(8, safeBottomPx + 6)
    PX.fillRect(padL, y, boxW, h, "rgba(6,9,30,.88)"); PX.fillRect(padL, y, 3, h, "#ffc23d")
    for (i, l) in lines.enumerated() { ptxt(l, padL + boxW / 2, y + 12 + Double(i) * 10, 6, "#f2f4f8", "center", maxW: boxW - 14) }
}
func spellRec(_ s: FighterSpec) -> String {
    guard s.rec.count == 2 else { return "" }
    return "\(s.rec[0]) win" + (s.rec[0] == 1 ? "" : "s") + " and \(s.rec[1]) loss" + (s.rec[1] == 1 ? "" : "es")
}
/// "with a record of 12 wins and 3 losses", or "making his professional debut" for an 0-0 fighter.
func recPhrase(_ s: FighterSpec) -> String {
    s.rec.count == 2 && s.rec[0] + s.rec[1] == 0 ? "making his professional debut" : "with a record of " + spellRec(s)
}
/// First name, nickname, surname: "Tomas... Mosquito... Rivera!"
func callName(_ s: FighterSpec) -> String {
    let parts = s.full.split(separator: " ", maxSplits: 1).map(String.init)
    if s.nick.isEmpty { return s.full }
    if parts.count < 2 { return s.nick + "... " + s.full }
    return parts[0] + "... " + s.nick + "... " + parts[1]
}

// MARK: - walkouts and introductions (before round one)

var showOn: Bool = { Store.string("show") != "0" }()
func setShow(_ on: Bool) { showOn = on; Store.set("show", on ? "1" : "0") }

final class ShowState: LineSeq {
    var ph = "walk"              // walk, ann
    var who = "E"
    var dur = 6.5
    var point: String? = nil
}
func startShow() {
    let S = ShowState(); S.ph = "walk"; S.who = "E"; S.dur = 6.5
    game.sh = S
    game.state = "walkout"; cam.initialized = false; ui.show(.none); ui.fightControlsVisible = false
    sfx.react("roar", 0.6)
}
func showNext() {
    guard let S = game.sh else { return }
    if S.ph == "walk" && S.who == "E" { let n = ShowState(); n.ph = "walk"; n.who = "P"; n.dur = 6.5; game.sh = n; sfx.react("roar", 0.7); return }
    if S.ph == "walk" { startAnnounce(); return }
    if S.ph == "ann" { endShow() }
}
func startAnnounce() {
    guard let m = game.match else { return }
    let p = m.p, e = m.e, d = divOf(e.div), main = m.title ? "for the " + d.name.lowercased() + " championship" : "the main event of the evening"
    let S = ShowState(); S.ph = "ann"
    S.L = [SeqLine(text: "Ladies and gentlemen... this is " + main + "! Scheduled for \(m.rounds) rounds, in the " + d.name.lowercased() + " division!", tag: nil),
           SeqLine(text: "Introducing first, fighting out of the blue corner" + (p.from.isEmpty ? "" : ", from " + p.from) + ", " + recPhrase(p) + "... " + callName(p) + "!", tag: "P"),
           SeqLine(text: "And his opponent, fighting out of the red corner" + (e.from.isEmpty ? "" : ", from " + e.from) + ", " + recPhrase(e) + "... " + callName(e) + "!", tag: "E"),
           SeqLine(text: "Referee: Protect yourselves at all times. Touch gloves... and let's fight!", tag: "ref", speak: false)]
    S.lead = 0.6
    game.sh = S
    game.state = "announce"; cam.initialized = false; ui.fightControlsVisible = false
    for f in [P!, E!] { f.x = f === P ? -2.5 : 2.5; f.z = 0; f.yaw = f === P ? 0 : .pi; faceFrame(f); f.state = .idle; f.cele = 0 }
}
func endShow() { annStop(); game.sh = nil; game.cd = true; beginRound(); ui.showNone() }
func showTick(_ raw: Double) {
    guard let S = game.sh else { return }
    if S.ph == "walk" { S.T += raw; if S.T >= S.dur { showNext() }; return }
    if S.ph == "ann" {
        S.seqTick(raw) { l, _ in
            S.point = (l.tag == "P" || l.tag == "E") ? l.tag : nil
            if l.tag == "P" || l.tag == "E" { sfx.react("roar", 0.6) }
            if l.tag == "ref" { sfx.react("roar", 0.8) }
        }
        for f in [P!, E!] {
            let me = S.point == (f === P ? "P" : "E") && S.T - S.lineT > S.est * 0.6
            f.cele += ((me ? 1 : 0) - f.cele) * (1 - exp(-raw * 4))
        }
        if S.point != nil && S.li == S.L.count { S.point = nil }
        if let d = S.doneT, S.T > d + 0.5 { endShow() }
    }
}
/// A tap during the show or the result. Returns whether it was used.
@discardableResult
func showSkip() -> Bool {
    if game.state == "walkout" || game.state == "announce" { annStop(); showNext(); return true }
    if game.state == "decisionScene" || game.state == "koScene" {
        if let R = game.res {
            if !R.raised {
                annStop()
                let k = R.L.firstIndex { $0.tag == "name" || $0.tag == "draw" }
                R.jShown = game.dec?.J.count ?? 0
                if R.revealT == nil { R.revealT = R.T }
                R.li = k ?? R.L.count; R.lineT = -99; R.spoke = false; R.est = 0
            } else { R.end = R.T }
        }
        return true
    }
    return false
}
/// The announcer scene's camera: the announcer, then each fighter as he is introduced.
func showFocus() -> (x: Double, z: Double, S: Double)? {
    guard game.state == "announce", let S = game.sh else { return nil }
    if S.point == "P" { return (P.x * 0.8, 0, 46) }
    if S.point == "E" { return (E.x * 0.8, 0, 46) }
    if S.tag == "ref" { return (0, 0, 40) }
    return (0, 0.3, 52)
}

// MARK: - the walkout picture

private struct WalkFan { var x: Double, z: Double; var c: [Double]; var skin: [Double]; var ph: Double; var phone: Bool; var arm: Bool }
private let WCROWD: [WalkFan] = {
    var s = 11.0
    func R() -> Double { s = (s * 16807).truncatingRemainder(dividingBy: 2147483647); return s / 2147483647 }
    let skins: [[Double]] = [[230, 190, 160], [200, 150, 115], [150, 105, 75], [100, 70, 50]]
    var a: [WalkFan] = []
    for _ in 0..<300 {
        let side: Double = R() < 0.5 ? -1 : 1
        let x = side * (1.9 + R() * 5), z = -16 + R() * 20
        let c: [Double]
        if R() < 0.15 { c = [230, 230, 235] } else { let h = R() * 360, sat = 0.55, l = 0.4 + R() * 0.15; c = hsl2rgb(h, sat, l) }
        let skin = skins[Int(floor(R() * 4))], ph = R() * 6.28, phone = R() < 0.12, arm = R() < 0.35
        a.append(WalkFan(x: x, z: z, c: c, skin: skin, ph: ph, phone: phone, arm: arm))
    }
    return a.sorted { $0.z < $1.z }
}()
private let walker = Person()
private struct TeamMate { var dx: Double, dz: Double; var id: String; var ph: Double; let person = Person() }
private let TEAM: [TeamMate] = [TeamMate(dx: -0.62, dz: -1.15, id: "C1", ph: 1.1), TeamMate(dx: 0.66, dz: -1.25, id: "C2", ph: 2.3), TeamMate(dx: 0.05, dz: -2.1, id: "C3", ph: 0.4)]

func walkoutActive() -> Bool { game.state == "walkout" && game.sh != nil }
func drawWalkout(_ raw: Double) {
    ensureFightNightLooks()
    guard let S = game.sh, let m = game.match else { return }
    let f = S.who == "P" ? P! : E!, spec = S.who == "P" ? m.p : m.e, T = S.T, g = PX, corner = S.who == "P" ? "B" : "R"
    let pw = Double(PW), ph = Double(PH)
    let save = (yaw: cam.yaw, cx: cam.cx, cz: cam.cz, S: cam.S)
    let z = -7.2 + T * 0.95, x = sin(T * 0.9) * 0.06
    // an eye-level camera a few metres in front of him, backing down the aisle as he walks
    cam.yaw = 0; cam.cx = x * 0.4; cam.cz = z; cam.persp = 4.4; cam.eye = 1.38; cam.hor = ph * (portrait ? 0.36 : 0.3)
    cam.S = min((ph * (portrait ? 0.72 : 0.7) - cam.hor) / cam.eye, pw * (portrait ? 0.38 : 0.28))
    g.fillVerticalGradient(stops: [(0, "#04050c"), (0.34, "#0c1440"), (0.36, "#090d26"), (1, "#05070f")])
    // the arena at the end of the aisle: a glow, the cage lights, the big screen
    g.fillRadialGlow(cx: pw / 2, cy: cam.hor, r0: 4, r1: pw * 0.45, inner: css(corner == "B" ? "rgba(90,150,255,.7)" : "rgba(255,90,80,.7)"), outer: css("rgba(0,0,0,0)"), clip: CGRect(x: 0, y: 0, width: pw, height: ph * 0.7))
    for i in 0..<5 {
        let a = sin(game.t * 0.6 + Double(i) * 1.4) * 0.5, x0 = pw * (0.18 + Double(i) * 0.16)
        g.fillPolygon([CGPoint(x: x0 - 3, y: 0), CGPoint(x: x0 + 3, y: 0), CGPoint(x: x0 + sin(a) * pw * 0.35 + 26, y: ph), CGPoint(x: x0 + sin(a) * pw * 0.35 - 26, y: ph)], css("rgba(210,225,255,.07)"))
    }
    // floor: the aisle carpet in perspective, the stripes stream toward us
    func q(_ xx: Double, _ yy: Double, _ zz: Double) -> Proj { proj(Vec3(x: xx, y: yy, z: zz)) }
    let near = z + 2.6, far = z - 26
    func quad(_ a: Proj, _ b: Proj, _ c: Proj, _ d: Proj, _ col: String) { g.fillPolygon([pt(a), pt(b), pt(c), pt(d)], css(col)) }
    quad(q(-14, 0, far), q(14, 0, far), q(14, 0, near), q(-14, 0, near), "#0b0e1e")
    var k = floor(far)
    while k < near { let k2 = min(k + 1, near); quad(q(-1.2, 0, k), q(1.2, 0, k), q(1.2, 0, k2), q(-1.2, 0, k2), Int(k) % 2 != 0 ? "#242b52" : "#1b2146"); k += 1 }
    for sx in [-1.2, 1.2] { g.strokeLine(pt(q(sx, 0, far)), pt(q(sx, 0, near)), css("rgba(255,200,60,.65)"), width: 2) }
    // everything standing (crowd, barriers, the team, the fighter) drawn far to near
    var items: [(Double, () -> Void)] = []
    for p in WCROWD {
        var zz = (p.z - z).truncatingRemainder(dividingBy: 22); zz = (zz + 22).truncatingRemainder(dividingBy: 22) + z - 19
        if zz > z + 0.6 { continue }
        items.append((cam.cz - zz, {
            let b = q(p.x, 0, zz)
            if b.s < 2 || b.s > cam.S * 1.15 { return }
            let s = b.s, hgt = s * 1.62, bw = max(2, s * 0.36), bob = max(0, sin(game.t * 7 + p.ph)) * s * 0.06, top = b.y - hgt - bob
            g.fillRect(b.x - bw / 2, top + hgt * 0.2, bw, hgt * 0.42, RGBA(r: p.c[0], g: p.c[1], b: p.c[2], a: 1))
            let sk = RGBA(r: p.skin[0], g: p.skin[1], b: p.skin[2], a: 1)
            g.fillRect(b.x - bw * 0.3, top, bw * 0.6, hgt * 0.17, sk)
            if p.arm { g.fillRect(b.x + (p.x > 0 ? -1 : 1) * bw * 0.55, top - hgt * 0.12 - sin(game.t * 9 + p.ph) * s * 0.05, max(1, bw * 0.2), hgt * 0.34, sk) }
            if p.phone && sin(game.t * 2 + p.ph * 5) > 0.3 { g.fillRect(b.x - 1, top - hgt * 0.16, max(2, s * 0.05), max(2, s * 0.07), "#ffffff") }
        }))
    }
    for sx in [-1.45, 1.45] {
        var kk = ceil(far)
        while kk < near - 1 {
            let k0 = kk
            items.append((cam.cz - k0 - 0.5, {
                let a = q(sx, 0, k0), b = q(sx, 0, k0 + 1), at = q(sx, 0.95, k0), bt = q(sx, 0.95, k0 + 1)
                quad(a, b, bt, at, "#141830")
                g.fillRect(min(at.x, bt.x), min(at.y, bt.y) - 1, abs(bt.x - at.x) + 1, 2, "#f4c25b")
            }))
            kk += 1
        }
    }
    for t in TEAM {
        let o = t.person
        o.x = x + t.dx; o.z = z + t.dz; o.yaw = .pi / 2; o.walk = T * 5.2 + t.ph; o.spd = 0.7; o.bulk = t.id == "C1" ? 1.08 : 1; o.nod = 0; o.crouch = 0; o.arms = nil
        if t.id == "C1" && T > 2.2 { o.arms = Arms(L: Vec3(x: o.x + 0.32, y: 1.48, z: o.z + 0.35), R: nil) }                  // the coach has a hand on his shoulder
        items.append((cam.cz - o.z, { drawPerson(o, t.id + corner) }))
    }
    let o = walker
    o.x = x; o.z = z; o.yaw = .pi / 2; o.walk = T * 5.2; o.spd = 0.75; o.crouch = 0; o.bulk = f.bulk; o.nod = max(0, sin(T * 1.3)) * 0.04
    o.arms = (T > 3.6 && T < 5) ? Arms(L: nil, R: Vec3(x: x - 0.32, y: 2.0, z: z + 0.12)) : nil
    items.append((cam.cz - z, {
        let sp = q(x, 0, z)
        g.fillEllipse(cx: sp.x, cy: sp.y, rx: sp.s * 0.75, ry: sp.s * 0.12, css("rgba(255,255,235,.16)"))
        drawPerson(o, f.id)
    }))
    items.sort { $0.0 > $1.0 }
    for it in items { it.1() }
    // haze rolling across the floor
    for i in 0..<8 {
        let hx = (Double(i * 97) + game.t * 14).truncatingRemainder(dividingBy: pw + 80) - 40, hy = ph - 10 - Double((i * 37) % 26)
        g.fillEllipse(cx: hx, cy: hy, rx: 50, ry: 10, css("rgba(200,210,255,.07)"))
    }
    // name banner
    let fd = clamp(T * 2.5, 0, 1) * clamp((S.dur - T) * 2.5, 0, 1)
    let a = clamp((T - 0.6) * 2, 0, 1) * clamp((S.dur - T) * 2, 0, 1), col = S.who == "P" ? "#4a86d9" : "#d9534a"
    if a > 0 {
        let bh = portrait ? 44.0 : 38.0, by = ph - bh - max(10, safeBottomPx + 8)
        let maxTextW = pw - max(16, safeLeftPx + safeRightPx + 16)
        g.fillRect(0, by, pw, bh, "rgba(6,9,30,.88)", alpha: a); g.fillRect(0, by, pw, 2, col, alpha: a)
        ptxt((S.who == "P" ? "BLUE" : "RED") + " CORNER" + (spec.from.isEmpty ? "" : " · " + spec.from.uppercased()), pw / 2, by + 12, 5, "#c9d3ff", "center", a * fd, maxW: maxTextW)
        ptxt((spec.nick.isEmpty ? "" : "\"" + spec.nick.uppercased() + "\" ") + spec.full.uppercased(), pw / 2, by + 25, portrait ? 7 : 9, "#ffffff", "center", a * fd, maxW: maxTextW)
        ptxt("\(spec.rec[0])-\(spec.rec[1])" + (spec.styleName.isEmpty ? "" : " · " + spec.styleName.uppercased()), pw / 2, by + 36, 5, "#ffc23d", "center", a * fd, maxW: maxTextW)
    }
    ptxt("TAP TO SKIP", pw - max(6, safeRightPx + 6), max(10, safeTopPx + 10), 5, "#93a3b3", "right", 0.75 * fd)
    if fd < 1 { g.fillRect(0, 0, pw, ph, RGBA(r: 0, g: 0, b: 0, a: 1 - fd)) }
    cam.persp = 0; cam.drawS = nil; cam.yaw = save.yaw; cam.cx = save.cx; cam.cz = save.cz; cam.S = save.S
}

// MARK: - the result: the announcer reads it, the referee raises the winner's hand

final class DecisionRes: LineSeq {
    var kind = "dec"
    var win: String? = nil
    var jShown = 0
    var jT: [Double] = []
    var revealT: Double? = nil
    var raiseT: Double? = nil
    var raised = false
    var end: Double? = nil
}
func resLines(_ kind: String, win: String?) -> [SeqLine] {
    guard let m = game.match else { return [] }
    let ws: FighterSpec? = win == "P" ? m.p : win == "E" ? m.e : nil, rn = game.round
    var L: [SeqLine] = []
    func nm(_ s: FighterSpec?) -> String { s.map(callName) ?? "" }
    if kind == "dec", let D = game.dec {
        let mins = game.rounds * 5
        L.append(SeqLine(text: "Ladies and gentlemen, after \(mins) minutes of action, we go to the judges' scorecards.", tag: "intro"))
        for j in D.J { L.append(SeqLine(text: j.name + " scores the contest \(max(j.p, j.e)) to \(min(j.p, j.e))" + (j.p == j.e ? ", a draw." : "."), tag: "judge")) }
        if win != nil { L.append(SeqLine(text: "For the winner, by " + D.how + "...", tag: "reveal")); L.append(SeqLine(text: nm(ws) + "!", tag: "name")) }
        else { L.append(SeqLine(text: "This contest is declared a " + D.how + "!", tag: "draw")) }
    } else {
        let loser = P.final ? P! : E!, how = loser.subm != nil ? "submission" : loser.tko ? "technical knockout" : "knockout", tm = tmStr(ROUND_T - game.time)
        L.append(SeqLine(text: "Ladies and gentlemen, the referee calls a stop to this contest at " + tm + " of round number \(rn). Your winner, by " + how + (loser.subm != nil ? " with a " + loser.subm!.lowercased() : "") + "...", tag: "reveal"))
        L.append(SeqLine(text: nm(ws) + "!", tag: "name"))
    }
    return L
}
func startRes(_ kind: String) {
    let loser: Fighter? = P.final ? P : E.final ? E : nil, subm = [P.subm, E.subm]
    let win: String? = kind == "dec" ? (game.dec?.win == true ? "P" : game.dec?.win == false ? "E" : nil) : (loser === E ? "P" : "E")
    let R = DecisionRes(); R.kind = kind; R.win = win; R.lead = 0.4
    R.L = resLines(kind, win: win)
    game.res = R
    for f in [P!, E!] {
        grapReset(f); f.x = f === P ? -RESX : RESX; f.z = 0; f.yaw = .pi / 2; faceFrame(f); f.state = .idle; f.strike = nil; f.buffer = nil; f.fall = 0; f.downT = 0; f.getting = false; f.gnp = 0; f.gnpOn = false
        f.vx = 0; f.vz = 0; f.kx = 0; f.kz = 0; f.cele = 0; f.sad = 0; f.stun = 0; f.recover = 0; f.gv = 1; f.ft = nil; f.rock = min(f.rock, 40); f.wob = f === loser ? 0.35 : 0
    }
    P.subm = subm[0]; E.subm = subm[1]
    annStop(); VOICE.stop()                                                          // the commentators stop: this is the announcer's moment
    cam.initialized = false; ui.fightControlsVisible = false; game.slow = 1
}
func resTick(_ raw: Double) {
    guard let R = game.res else { return }
    R.seqTick(raw) { l, _ in
        if l.tag == "judge" { if R.jT.count <= R.jShown { R.jT.append(R.T) } else { R.jT[R.jShown] = R.T }; R.jShown += 1 }
        if l.tag == "reveal" || l.tag == "draw" { R.revealT = R.T }
        if l.tag == "name" { R.raiseT = R.T; if R.revealT == nil { R.revealT = R.T }; R.jShown = game.dec?.J.count ?? 0 }
    }
    game.decT = R.T
    if R.raiseT != nil && !R.raised {
        R.raised = true; sfx.react("roar", 1.3); setTimeout(500) { sfx.react("clapBig", 1) }; game.energy = 1
    }
    if R.doneT != nil && R.end == nil { R.end = R.T + (R.raised ? 3.2 : 2) }
    let h = holdPts(R)
    for f in [P!, E!] {
        let me = f === P ? "P" : "E", won = R.raised && R.win == me, lost = R.raised && R.win != nil && R.win != me
        f.yaw = .pi / 2; faceFrame(f); f.x = me == "P" ? -RESX : RESX; f.z = 0; f.vx = 0; f.vz = 0; f.kx = 0; f.kz = 0; f.moveF = 0; f.moveS = 0; f.ft = nil; f.wob = min(f.wob, 0.12)      // posed: no stepping about
        f.cele += ((won ? 1 : 0) - f.cele) * (1 - exp(-raw * 5)); f.sad += ((lost ? 1 : 0) - f.sad) * (1 - exp(-raw * 3))
        f.armOv = ArmOv(side: me == "P" ? "L" : "R", pt: me == "P" ? h.P : h.E, other: won ? "up" : "down")
    }
}
/// The referee holding the wrists: override the arm nearest him (called from buildFighter).
func applyArmOv(_ f: Fighter, _ g: Rig) {
    guard let A = f.armOv else { return }
    for sd in ["L", "R"] {
        let S = g[name: "sh" + sd], held = sd == A.side
        let T: Vec3 = held ? A.pt : A.other == "up" ? Vec3(x: S.x + (f === P ? -0.22 : 0.22), y: S.y + 0.62, z: S.z + 0.05) : Vec3(x: S.x + (f === P ? -0.06 : 0.06), y: S.y - 0.58, z: S.z + 0.04)
        let r = ik3(S, T, ARM1, ARM2, Vec3(x: 0, y: -1, z: -0.3))
        g[name: "el" + sd] = r.e; g[name: "wr" + sd] = r.w
        let wr = r.w, el = r.e, ex = wr.x - el.x, ey = wr.y - el.y, ez = wr.z - el.z, l = max((ex * ex + ey * ey + ez * ez).squareRoot(), 1e-9)
        g[name: "hnd" + sd] = Vec3(x: wr.x + ex / l * 0.09, y: wr.y + ey / l * 0.09, z: wr.z + ez / l * 0.09)
    }
}
