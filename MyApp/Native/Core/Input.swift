import Foundation
import GameController

// Port of the input section: stick, strike queue, controller chords, versus routing and the on-mat controls.
// The on-screen touch controls (SwiftUI) write into `InputState`; keyboards and controllers are read here.

enum InMode { case pad, touch, kb }
var INMODE: InMode = .touch

/// Keyboard state (`kb` in the web game).
struct KBState { var l = false, r = false, d = false, u = false, b = false, lo = false, sh = false }
final class InputState {
    var kb = KBState()
    var blockHeld = false
    var dodgeHeld = false
    /// Touch stick: offset of the thumb from its origin, in points. `active` replaces `stick.id !== null`.
    var stickActive = false
    var stickDX = 0.0, stickDY = 0.0
}
let input = InputState()

/// Whether a menu overlay is covering the fight (controller input then belongs to the menu, not the fighter).
var overlayVisible = false

// MARK: - Sources of input per fighter (local versus)

enum SourceKind { case kb, me, pad, kbs, tch, net }
struct InputSource { var kind: SourceKind; var idx = 0; var side = 0; var id = "" }
final class VersusState { var src: [InputSource?]; init(src: [InputSource?]) { self.src = src } }
var VS: VersusState? = nil

final class PadPend { var t: Double; var f: Set<Int>; var m: PadMods
    init(t: Double, f: Set<Int>, m: PadMods) { self.t = t; self.f = f; self.m = m } }
struct PadMods { var lb = false, rb = false, lt = false, rt = false }
class PadState {
    var prev = [Bool]()
    var pend: PadPend? = nil
    var rtUse = 0.0
    var rsHeld = false
    var lx = 0.0, ly = 0.0
    var block = false, low = false, lt = false
}
final class GPState: PadState {
    var on = false
    var idx = -1
}
let GP = GPState()
var PS: [String: PadState] = [:]

/// A normalised controller read: b[0..16] buttons in the standard layout, ax = [left x, left y, right x, right y] (y down is positive).
struct PadNorm { var b = [Bool](repeating: false, count: 17); var ax = [0.0, 0.0, 0.0, 0.0] }

func isHuman(_ f: Fighter) -> Bool { f === P || (VS != nil && f === E) }
func humans() -> [Fighter] { VS != nil ? [P, E] : [P] }
func kbF() -> Fighter? {
    guard let vs = VS else { return P }
    func k(_ i: Int) -> Bool { let s = vs.src[i]?.kind; return s == .kb || s == .me }
    return k(0) ? P : k(1) ? E : nil
}
func pst(_ f: Fighter) -> PadState? {
    guard let vs = VS else { return GP }
    guard let s = vs.src[f === P ? 0 : 1] else { return nil }
    if s.kind == .net { return NET.st }
    let key: String?
    switch s.kind {
    case .me: key = "me"
    case .pad: key = String(s.idx)
    case .kbs: key = "k\(s.side)"
    case .tch: key = "t\(s.side)"
    default: key = nil
    }
    guard let k = key else { return nil }
    if let ps = PS[k] { return ps }
    let ps = PadState(); PS[k] = ps; return ps
}
func padOwner(_ idx: Int) -> Fighter? {
    guard let vs = VS else { return P }
    for k in 0..<2 { if let s = vs.src[k], (s.kind == .pad && s.idx == idx) || s.kind == .me { return k == 1 ? E : P } }
    return nil
}

// MARK: - Strike queue

var QS: [String: [String]] = ["P": [], "E": []]
func qOf(_ f: Fighter) -> [String] { QS[f.id] ?? [] }
func qCount(_ f: Fighter) -> Int { QS[f.id]?.count ?? 0 }
func qClear(_ f: Fighter) { QS[f.id] = [] }

func getUpTap(_ f: Fighter? = nil) { let f = f ?? P!; if f.state == .down && !f.final && !f.getting { scramble(f) } }
func fireStrike(_ key: String, _ fIn: Fighter? = nil) {
    guard let f = fIn ?? P else { return }
    if NET.on && NET.g { return }
    let o = f.opp!
    if game.state != "fight" { return }
    if f === P { game.hintT += 1 }
    if (key == "clinch" || key == "td") && (o.state == .down || f.state == .down || f.gpos != nil) { return }
    if f.gpos != nil {
        if f.gpos == .top && !(GR?.sub != nil) {
            let k: String
            if key == "elbow" || key == "elbowL" { k = "gnpE" } else { f.gnpAlt.toggle(); k = f.gnpAlt ? "gnpL" : "gnpR" }
            f.buffer = BufferedStrike(key: k, t: 0.5)
        }
        return
    }
    if o.state == .down && !o.getting && !o.final && f.state != .down {         // opponent on the mat: every strike button becomes ground and pound
        f.gnpOn = true
        let k: String
        if key == "elbow" || key == "elbowL" || key == "hkick" || key == "fknee" { k = "gnpE" } else { f.gnpAlt.toggle(); k = f.gnpAlt ? "gnpL" : "gnpR" }
        f.buffer = BufferedStrike(key: k, t: f.gnp > 0.6 ? 0.25 : 0.9); return
    }
    if (QS[f.id]?.count ?? 0) < 5 { QS[f.id, default: []].append(key) }          // up to five taps are queued in order
}
/// Stick is read relative to the side-on camera: right = toward the right of the screen, up = into the screen.
func localMove(_ mx: Double, _ my: Double, _ fIn: Fighter? = nil) -> (f: Double, s: Double, wx: Double, wz: Double) {
    let f = fIn ?? P!
    let cy = cos(cam.yaw), sy = sin(cam.yaw), wx = cy * mx + sy * my, wz = sy * mx - cy * my
    return (wx * f.Fx + wz * f.Fz, wx * f.Rx + wz * f.Rz, wx, wz)
}
func stickAxes(_ fIn: Fighter? = nil) -> (mf: Double, ms: Double) {
    let f = fIn ?? P!
    var mf = 0.0, ms = 0.0
    let own = f === kbF(), st = pst(f)
    if own && input.stickActive {
        let ax = abs(input.stickDX), ay = abs(input.stickDY)
        ms = ax > 7 ? (input.stickDX < 0 ? -1 : 1) * clamp((ax - 7) / 34, 0, 1) : 0
        mf = ay > 7 ? -(input.stickDY < 0 ? -1 : 1) * clamp((ay - 7) / 34, 0, 1) : 0
    }
    if own { if input.kb.l { ms -= 1 }; if input.kb.r { ms += 1 }; if input.kb.u { mf += 1 }; if input.kb.d { mf -= 1 } }
    if let st = st, VS != nil || GP.on { ms += st.lx; mf -= st.ly }
    return (clamp(mf, -1, 1), clamp(ms, -1, 1))
}
func fireDodge(_ fIn: Fighter? = nil) {
    guard let f = fIn ?? kbF(), game.state == "fight" else { return }
    let a = stickAxes(f), m = localMove(a.ms, a.mf, f)
    doDodge(f, abs(m.s) > 0.3 ? .side(m.s < 0 ? -1 : 1) : .side(0))
}
func subHeld(_ fIn: Fighter? = nil) -> Bool {
    let f = fIn ?? P!, st = pst(f)
    return (st?.lt ?? false) || (f === kbF() && (input.kb.sh || input.dodgeHeld || GPAD.sub))     // on the mat: hold LT (Shift / Dodge on touch) for the submission layer
}
/// On-screen arrow buttons on the mat (touch): whether the submission layer is showing.
enum GPAD { static var sub = false }

func feedQueue(_ f: Fighter) {
    if f.stun > 0 || f.state == .down || game.state != "fight" { qClear(f); return }
    if f.buffer == nil, var Q = QS[f.id], !Q.isEmpty {
        let key = Q.removeFirst(); QS[f.id] = Q
        f.buffer = BufferedStrike(key: key, t: max(0.3, min(0.9, gapLeft(f, key) + 0.25)))             // held until the body is ready for it
    }
}
func readInput() {
    pollPad()
    for f in humans() { readOne(f) }
}
func readOne(_ f: Fighter) {
    feedQueue(f)
    let o = f.opp!, st = pst(f), own = f === kbF(), a = stickAxes(f), live = game.state == "fight" && f.state != .down, m = localMove(a.ms, a.mf, f)
    f.moveF = live ? clamp(m.f, -1, 1) : 0; f.moveS = live ? clamp(m.s, -1, 1) : 0; f.duckIn = 0
    if f.gpos != nil && game.state == "fight" {
        let mg = hyp(a.ms, a.mf)                 // on the mat the left stick / W A S D / touch stick pick transitions too
        if mg > 0.7 && !f.gplHeld {
            f.gplHeld = true
            groundFlick(f, abs(a.mf) >= abs(a.ms) ? (a.mf > 0 ? "up" : "down") : (a.ms > 0 ? "right" : "left"), subHeld(f))
        } else if mg < 0.35 { f.gplHeld = false }
    }
    f.blockIn = game.state == "fight" && ((own && (input.blockHeld || input.kb.b)) || (st?.block ?? false))
    // low block = block + pull down (touch: hold BLOCK and drag the move pad down; keyboard: F + S, or C). Also sprawls a takedown.
    let lowCombo = own && (input.blockHeld || input.kb.b) && a.mf < -0.45
    f.lowIn = game.state == "fight" && ((st?.low ?? false) || (own && input.kb.lo) || lowCombo)
    if lowCombo && f.gpos == nil { f.moveF = 0; f.moveS = 0 }
    if f.gnpOn {
        let ex = o.x - f.x, ez = o.z - f.z, el = max(hyp(ex, ez), 1e-9)
        if (m.wx * ex + m.wz * ez) / el < -0.6 { f.gnpOn = false }                   // pull away to let him up
    }
}

// MARK: - Keyboard

/// Single-player keyboard keys (the web game's `KEYS`, by key code).
let KEYS: [String: String] = [
    "KeyJ": "jab", "KeyK": "cross", "KeyU": "hook", "Digit8": "hookR", "KeyI": "upper", "KeyP": "upperL", "KeyL": "body", "Digit1": "bodyL", "Digit2": "bhookL",
    "Digit3": "bhookR", "KeyO": "elbow", "Comma": "elbowL", "KeyR": "knee", "KeyV": "fknee", "KeyT": "superman", "KeyY": "overhand", "KeyH": "sbk", "KeyG": "shk",
    "Period": "shsk", "Slash": "leg", "KeyQ": "legL", "KeyB": "teep", "KeyN": "bkick", "KeyX": "bkickL", "KeyM": "hkick", "KeyZ": "hkickL", "Digit5": "clinch", "Digit6": "td"]

/// Two players on one keyboard: each half acts like a controller (same chords as the Xbox layout).
struct KBSLayout { var name: String; var move: [String: String]; var b: [Int: String]; var dodge: String }
let KBS: [Int: KBSLayout] = [
    1: KBSLayout(name: "Player 1 (left side)", move: ["up": "KeyW", "down": "KeyS", "left": "KeyA", "right": "KeyD"],
                 b: [2: "KeyR", 3: "KeyT", 0: "KeyF", 1: "KeyG", 4: "KeyQ", 5: "KeyE", 6: "ShiftLeft", 7: "Space"], dodge: "KeyC"),
    2: KBSLayout(name: "Player 2 (right side)", move: ["up": "ArrowUp", "down": "ArrowDown", "left": "ArrowLeft", "right": "ArrowRight"],
                 b: [2: "KeyY", 3: "KeyU", 0: "KeyH", 1: "KeyJ", 4: "KeyI", 5: "KeyO", 6: "KeyK", 7: "ShiftRight"], dodge: "KeyN")]
var KSD: [String: Bool] = [:]                                   // which shared-keyboard keys are held
let KSCODES: Set<String> = {
    var s = Set<String>()
    for k in [1, 2] { let m = KBS[k]!; for c in m.move.values { s.insert(c) }; for c in m.b.values { s.insert(c) }; s.insert(m.dodge) }
    return s
}()
func kbsOn() -> Bool { VS?.src.contains { $0?.kind == .kbs } ?? false }
func kbsNorm(_ side: Int) -> PadNorm {
    let m = KBS[side]!
    func h(_ c: String) -> Bool { KSD[c] ?? false }
    var N = PadNorm()
    for i in 0..<17 { N.b[i] = m.b[i].map(h) ?? false }
    let lx = (h(m.move["right"]!) ? 1.0 : 0) - (h(m.move["left"]!) ? 1.0 : 0), ly = (h(m.move["down"]!) ? 1.0 : 0) - (h(m.move["up"]!) ? 1.0 : 0)
    var rx = 0.0, ry = 0.0
    if h(m.dodge) { if ly < 0 { ry = -1 } else if ly > 0 { ry = 1 } else { rx = 1 } }               // dodge: with up / down = slip, alone = duck
    N.ax = [lx, ly, rx, ry]
    return N
}
/// Key down / up from a hardware keyboard (`code` is the web-style key code, e.g. "KeyJ").
func keyDown(_ code: String, repeat isRepeat: Bool) {
    if kbsOn() && KSCODES.contains(code) { KSD[code] = true; return }       // shared keyboard: these keys belong to the two players
    if isRepeat { return }
    if !GP.on { INMODE = .kb }
    switch code {
    case "KeyA", "ArrowLeft": input.kb.l = true
    case "KeyD", "ArrowRight": input.kb.r = true
    case "KeyS", "ArrowDown": input.kb.d = true
    case "KeyW", "ArrowUp": input.kb.u = true
    case "KeyF", "Semicolon", "Space": input.kb.b = true
    case "KeyC": input.kb.lo = true
    case "ShiftLeft", "ShiftRight", "KeyE": input.kb.sh = true; fireDodge()
    default:
        if let k = KEYS[code], let kf = kbF() { getUpTap(kf); fireStrike(k, kf) }
    }
}
func keyUp(_ code: String) {
    if KSCODES.contains(code) { KSD[code] = false }
    switch code {
    case "KeyA", "ArrowLeft": input.kb.l = false
    case "KeyD", "ArrowRight": input.kb.r = false
    case "KeyS", "ArrowDown": input.kb.d = false
    case "KeyW", "ArrowUp": input.kb.u = false
    case "KeyF", "Semicolon", "Space": input.kb.b = false
    case "KeyC": input.kb.lo = false
    case "ShiftLeft", "ShiftRight", "KeyE": input.kb.sh = false
    default: break
    }
}

// MARK: - Game controller

let CHORD_MS = 45.0
/// m = held modifiers, f = set of face buttons in this chord. LB = hooks/head kicks, LT = to the body.
func padStrike(_ m: PadMods, _ f: Set<Int>) -> String? {
    let X = f.contains(2), Y = f.contains(3), A = f.contains(0), B = f.contains(1)
    if Y {
        if m.lb && m.rb { return "shk" }; if m.lb && B { return "superman" }; if B { return "upper" }; if m.rt { return "elbow" }; if m.rb { return "overhand" }
        if m.lt && m.lb { return "bhookR" }; if m.lb { return "hookR" }; if m.lt { return "body" }; return "cross"
    }
    if X {
        if A { return "upperL" }; if m.rt { return "elbowL" }; if m.lt && m.lb { return "bhookL" }; if m.lb { return "hook" }; if m.rb { return "clinch" }; if m.lt { return "bodyL" }; return "jab"
    }
    if A {
        if m.lb && m.rb { return "shsk" }; if m.lt && m.lb { return "sbk" }; if m.lb { return "hkickL" }; if m.rb { return "td" }; if m.lt { return "bkickL" }; return "legL"
    }
    if B {
        if m.lb && m.rt { return "fknee" }; if m.rt { return "knee" }; if m.lt { return "teep" }; if m.lb { return "hkick" }; if m.rb { return "bkick" }; return "leg"
    }
    return nil
}
func padDeadzone(_ v: Double) -> Double { abs(v) < 0.18 ? 0 : (v < 0 ? -1 : 1) * min(1, (abs(v) - 0.18) / 0.7) }

/// Reads a GameController gamepad into the standard layout.
func padNorm(_ c: GCController) -> PadNorm? {
    guard let g = c.extendedGamepad else { return nil }
    var N = PadNorm()
    N.b[0] = g.buttonA.isPressed; N.b[1] = g.buttonB.isPressed; N.b[2] = g.buttonX.isPressed; N.b[3] = g.buttonY.isPressed
    N.b[4] = g.leftShoulder.isPressed; N.b[5] = g.rightShoulder.isPressed
    N.b[6] = g.leftTrigger.value > 0.35; N.b[7] = g.rightTrigger.value > 0.35         // triggers need a real half-pull
    N.b[8] = g.buttonOptions?.isPressed ?? false; N.b[9] = g.buttonMenu.isPressed
    N.b[10] = g.leftThumbstickButton?.isPressed ?? false; N.b[11] = g.rightThumbstickButton?.isPressed ?? false
    N.b[12] = g.dpad.up.isPressed; N.b[13] = g.dpad.down.isPressed; N.b[14] = g.dpad.left.isPressed; N.b[15] = g.dpad.right.isPressed
    N.ax = [Double(g.leftThumbstick.xAxis.value), -Double(g.leftThumbstick.yAxis.value), Double(g.rightThumbstick.xAxis.value), -Double(g.rightThumbstick.yAxis.value)]
    return N
}
func connectedPads() -> [GCController] { GCController.controllers().filter { $0.extendedGamepad != nil } }

var onPauseToggle: (() -> Void)? = nil
var onShowControls: (() -> Void)? = nil

func pollPad() {
    let pads = connectedPads()
    if let vs = VS, !overlayVisible {
        for (i, c) in pads.enumerated() {
            guard let f = padOwner(i), let N = padNorm(c) else { continue }
            if vs.src[f === P ? 0 : 1]?.kind == .me, N.b.contains(true) || hyp(N.ax[0], N.ax[1]) > 0.35 { INMODE = .pad; GP.on = true }
            if let st = pst(f) { padFight(N, st, f) }
        }
        for k in 0..<2 { if let s = vs.src[k], s.kind == .kbs, let st = pst(k == 1 ? E : P) { padFight(kbsNorm(s.side), st, k == 1 ? E : P) } }
        duoPoll()
        return
    }
    if VS != nil { return }
    guard let c = pads.first, let N = padNorm(c) else { GP.lx = 0; GP.ly = 0; GP.block = false; GP.low = false; return }
    GP.idx = 0
    let B: (Int) -> Bool = { N.b[$0] }
    let anyInput = N.b.contains(true) || hyp(N.ax[0], N.ax[1]) > 0.35
    if anyInput { INMODE = .pad; GP.on = true }
    GP.lx = padDeadzone(N.ax[0]); GP.ly = padDeadzone(N.ax[1])
    if B(12) { GP.ly = -1 }; if B(13) { GP.ly = 1 }; if B(14) { GP.lx = -1 }; if B(15) { GP.lx = 1 }          // d-pad also moves
    if overlayVisible { GP.prev = N.b; GP.block = false; GP.low = false; GP.pend = nil; return }
    padFight(N, GP, P)
}
/// One controller driving one fighter in a fight.
func padFight(_ N: PadNorm, _ st: PadState, _ f: Fighter) {
    func B(_ i: Int) -> Bool { N.b[i] }
    func was(_ i: Int) -> Bool { i < st.prev.count && st.prev[i] }
    func down(_ i: Int) -> Bool { B(i) && !was(i) }
    if st !== GP {
        st.lx = padDeadzone(N.ax[0]); st.ly = padDeadzone(N.ax[1])
        if B(12) { st.ly = -1 }; if B(13) { st.ly = 1 }; if B(14) { st.lx = -1 }; if B(15) { st.lx = 1 }
    }
    if down(9) { onPauseToggle?() }
    if down(8) && !game.paused { onShowControls?() }                     // View/Back: straight to the controls sheet
    let m = PadMods(lb: B(4), rb: B(5), lt: B(6), rt: B(7)), now = Date().timeIntervalSinceReferenceDate * 1000
    /* chords. Only real two-button strikes wait for a partner (A+X, B+Y, LB+B+Y); anything else fires on its own, so a fast
       X,Y (jab-cross) is two strikes, not one swallowed into the other. A modifier counts if it was held at any point in the chord window. */
    func fire() {
        guard let p = st.pend else { return }
        st.pend = nil
        if let key = padStrike(p.m, p.f) { getUpTap(f); fireStrike(key, f); if p.m.rt { st.rtUse = now + 450 } }
    }
    let PAIR = [0: 2, 2: 0, 1: 3, 3: 1]
    for i in 0...3 where down(i) {
        if let p = st.pend {
            if p.f.count == 1 && p.f.contains(PAIR[i]!) { p.f.insert(i); fire(); continue }
            fire()
        }
        st.pend = PadPend(t: now, f: [i], m: m)
    }
    if let p = st.pend {
        p.m.lb = p.m.lb || m.lb; p.m.rb = p.m.rb || m.rb; p.m.lt = p.m.lt || m.lt; p.m.rt = p.m.rt || m.rt
        if now - p.t >= CHORD_MS { fire() }
    }
    // RT blocks high, RT+LT checks low (leg kicks)
    let rtFree = now > st.rtUse && st.pend == nil
    st.block = m.rt && !m.lt && rtFree; st.low = m.rt && m.lt && rtFree; st.lt = m.lt
    // right stick flick: up = slip left, down = slip right, right = duck, left = sway back. On the mat: transitions
    let rx = N.ax[2], ry = N.ax[3], rm = hyp(rx, ry)
    if rm > 0.7 && !st.rsHeld {
        st.rsHeld = true
        if game.state == "fight" && f.gpos != nil {
            groundFlick(f, abs(ry) >= abs(rx) ? (ry < 0 ? "up" : "down") : (rx > 0 ? "right" : "left"), subHeld(f))
        } else if game.state == "fight" {
            if abs(ry) >= abs(rx) { doDodge(f, .side(ry < 0 ? -1 : 1)) } else if rx > 0 { doDodge(f, .side(0)) } else { doDodge(f, .back) }
        }
    }
    if rm < 0.35 { st.rsHeld = false }
    if down(10) || down(11) { getUpTap(f) }
    st.prev = N.b
}

// MARK: - Rumble (controller haptics)

func rumble(_ str: Double, _ dur: Double, _ fIn: Fighter? = nil) {
    // Controller haptics are driven by the platform layer once it is attached (see HapticsEngine); no-op until then.
    hapticHook?(str, dur, fIn ?? P)
}
var hapticHook: ((Double, Double, Fighter) -> Void)? = nil

// MARK: - One touchscreen, two players

/// Each half of the screen acts like a controller's left stick, RT (block) and LT (submission layer).
final class DuoSide { var stickActive = false; var dx = 0.0, dy = 0.0; var block = false; var sub = false }
var DUO: [Int: DuoSide] = [1: DuoSide(), 2: DuoSide()]
func duoOn() -> Bool { VS?.src[0]?.kind == .tch }
func duoF(_ side: Int) -> Fighter { side == 1 ? P : E }
func duoPoll() {
    guard duoOn() else { return }
    for side in [1, 2] {
        guard let S = DUO[side] else { continue }
        let f = duoF(side)
        guard let st = pst(f) else { continue }
        let ax = abs(S.dx), ay = abs(S.dy), on = S.stickActive
        st.lx = on && ax > 7 ? (S.dx < 0 ? -1 : 1) * clamp((ax - 7) / 30, 0, 1) : 0
        st.ly = on && ay > 7 ? (S.dy < 0 ? -1 : 1) * clamp((ay - 7) / 30, 0, 1) : 0
        st.block = S.block; st.low = false; st.lt = S.sub && f.gpos != nil
    }
}
/// Resets every held touch (the web game does this when controls hide or the app loses focus).
func touchReset() {
    input.stickActive = false; input.stickDX = 0; input.stickDY = 0; input.blockHeld = false; input.dodgeHeld = false
    for (_, s) in DUO { s.stickActive = false; s.dx = 0; s.dy = 0; s.block = false }
}
