import Foundation

// Port of "grappling, part 2: the ground game".

/// Joint names of the rig (the web game's `JN`).
let JN = ["hipC", "hipL", "hipR", "kneeL", "kneeR", "ankL", "ankR", "chest", "shL", "shR", "elL", "elR", "hndL", "hndR", "neck", "head", "wrL", "wrR"]

struct GOpt {
    var label: String
    var ch: Double
    var to: String? = nil
    var swap = false, stand = false, getup = false, mount = false
    var sub: String? = nil
}
final class GAttempt {
    let who: Fighter; let dir: String; let opt: GOpt
    var t = 0.0; let dur: Double; let id: Int; var denied = false
    init(who: Fighter, dir: String, opt: GOpt, dur: Double, id: Int) { self.who = who; self.dir = dir; self.opt = opt; self.dur = dur; self.id = id }
}
final class GSub {
    let att: Fighter, def: Fighter, key: String, name: String
    var bar = 0.4, t = 0.0, pid = 0
    var p: String? = nil
    var res: String? = nil          // "att", "def" or "none"
    var resT = 0.0, open = 0.0, next = 1.1
    var wrong = false
    let from: String
    init(att: Fighter, def: Fighter, key: String, name: String, from: String) { self.att = att; self.def = def; self.key = key; self.name = name; self.from = from }
}
struct GEntry { var t = 0.0; var dur = 0.4; var start: [String: [String: Vec3]] = [:] }

final class GroundState {
    var top: Fighter, bot: Fighter
    var pos: String, pose: String
    var ox: Double, oz: Double, ux: Double, uz: Double, vx: Double, vz: Double
    let side: Double
    var t = 0.0, idle = 0.0
    var att: GAttempt? = nil
    var sub: GSub? = nil
    var cd: [String: Double] = ["P": 0, "E": 0]
    var id = 0
    var entry: GEntry? = GEntry()
    init(top: Fighter, bot: Fighter, pos: String, ox: Double, oz: Double, ux: Double, uz: Double, side: Double) {
        self.top = top; self.bot = bot; self.pos = pos; pose = pos; self.ox = ox; self.oz = oz; self.ux = ux; self.uz = uz; self.side = side
        vx = -uz * side; vz = ux * side
    }
}
var GR: GroundState? = nil

/// Positions, in a frame on the mat: x runs from the bottom man's head (-) to his legs (+), z across, y up (metres).
struct GRole { var j: [String: [Double]]; var lat: String? = nil }
struct GPoseDef { var base: String? = nil; var bot: GRole? = nil; var top: GRole? = nil }

let GPOSE_BOT = GRole(j: ["head": [-0.86, 0.13, 0], "chest": [-0.52, 0.15, 0], "hip": [0, 0.12, 0]], lat: "z")
let GPOSE: [String: GPoseDef] = [
    "guard": GPoseDef(
        bot: GRole(j: ["elL": [-0.32, 0.42, -0.22], "hndL": [-0.02, 0.66, -0.14], "elR": [-0.32, 0.42, 0.22], "hndR": [-0.02, 0.66, 0.14], "kneeL": [0.3, 0.44, -0.3], "ankL": [0.66, 0.42, 0.06], "kneeR": [0.3, 0.44, 0.3], "ankR": [0.66, 0.42, -0.06]]),
        top: GRole(j: ["head": [-0.1, 0.96, 0], "chest": [0.1, 0.8, 0], "hip": [0.45, 0.52, 0], "elL": [0, 0.52, -0.26], "hndL": [-0.36, 0.22, -0.2], "elR": [0, 0.52, 0.26], "hndR": [-0.36, 0.22, 0.2], "kneeL": [0.42, 0.1, -0.26], "ankL": [0.86, 0.08, -0.22], "kneeR": [0.42, 0.1, 0.26], "ankR": [0.86, 0.08, 0.22]], lat: "z")),
    "half": GPoseDef(
        bot: GRole(j: ["elL": [-0.4, 0.35, -0.25], "hndL": [-0.2, 0.55, -0.1], "elR": [-0.35, 0.3, 0.3], "hndR": [-0.15, 0.5, 0.25], "kneeL": [0.3, 0.35, 0.05], "ankL": [0.6, 0.2, 0.3], "kneeR": [0.25, 0.3, 0.35], "ankR": [0.55, 0.08, 0.45]]),
        top: GRole(j: ["head": [-0.32, 0.68, -0.12], "chest": [-0.05, 0.62, -0.05], "hip": [0.35, 0.46, -0.12], "elL": [-0.2, 0.35, -0.36], "hndL": [-0.55, 0.12, -0.3], "elR": [0, 0.45, 0.25], "hndR": [-0.35, 0.25, 0.2], "kneeL": [0.38, 0.1, -0.4], "ankL": [0.8, 0.08, -0.42], "kneeR": [0.52, 0.12, 0.12], "ankR": [0.88, 0.08, 0.18]], lat: "z")),
    "side": GPoseDef(
        bot: GRole(j: ["elL": [-0.45, 0.35, 0.15], "hndL": [-0.5, 0.5, 0.35], "elR": [-0.3, 0.35, 0.3], "hndR": [-0.45, 0.48, 0.45], "kneeL": [0.35, 0.4, -0.18], "ankL": [0.62, 0.08, -0.22], "kneeR": [0.35, 0.4, 0.18], "ankR": [0.62, 0.08, 0.22]]),
        top: GRole(j: ["head": [-0.62, 0.5, -0.2], "chest": [-0.5, 0.44, 0.14], "hip": [-0.35, 0.42, 0.65], "elL": [-0.85, 0.25, 0.1], "hndL": [-0.95, 0.15, -0.15], "elR": [-0.2, 0.25, 0.15], "hndR": [-0.1, 0.18, -0.18], "kneeL": [-0.6, 0.1, 0.85], "ankL": [-0.5, 0.08, 1.25], "kneeR": [-0.1, 0.1, 0.8], "ankR": [0, 0.08, 1.2]], lat: "x")),
    "mount": GPoseDef(
        bot: GRole(j: ["elL": [-0.6, 0.35, -0.22], "hndL": [-0.78, 0.45, -0.08], "elR": [-0.6, 0.35, 0.22], "hndR": [-0.78, 0.45, 0.08], "kneeL": [0.4, 0.25, -0.15], "ankL": [0.8, 0.08, -0.18], "kneeR": [0.4, 0.25, 0.15], "ankR": [0.8, 0.08, 0.18]]),
        top: GRole(j: ["head": [-0.33, 1.18, 0], "chest": [-0.28, 0.9, 0], "hip": [-0.15, 0.42, 0], "elL": [-0.42, 0.62, -0.28], "hndL": [-0.62, 0.5, -0.18], "elR": [-0.42, 0.62, 0.28], "hndR": [-0.62, 0.5, 0.18], "kneeL": [-0.2, 0.08, -0.38], "ankL": [0.25, 0.07, -0.32], "kneeR": [-0.2, 0.08, 0.38], "ankR": [0.25, 0.07, 0.32]], lat: "z")),
    // submissions: built on a base position, with the limbs that change
    "triangle": GPoseDef(base: "guard",
        bot: GRole(j: ["hip": [0, 0.2, 0], "kneeL": [0, 0.76, -0.3], "ankL": [-0.1, 0.86, 0.2], "kneeR": [0.05, 0.72, 0.3], "ankR": [-0.05, 0.96, -0.15], "hndL": [-0.15, 0.76, -0.1], "hndR": [-0.15, 0.76, 0.1], "elL": [-0.45, 0.4, -0.2], "elR": [-0.45, 0.4, 0.2]]),
        top: GRole(j: ["head": [-0.06, 0.62, 0], "chest": [0.24, 0.7, 0]])),
    "armbarG": GPoseDef(base: "guard",
        bot: GRole(j: ["hip": [0.05, 0.25, 0.12], "kneeL": [0.15, 0.76, -0.25], "ankL": [-0.15, 0.86, -0.45], "kneeR": [0.2, 0.7, 0.25], "ankR": [0.05, 0.96, 0.45], "hndL": [-0.2, 0.5, 0], "hndR": [-0.15, 0.55, 0.05], "elL": [-0.45, 0.35, -0.15], "elR": [-0.4, 0.35, 0.2]]),
        top: GRole(j: ["elR": [0.05, 0.7, 0.1], "hndR": [-0.25, 0.5, 0]])),
    "kimura": GPoseDef(base: "half",
        bot: GRole(j: ["elR": [-0.4, 0.15, 0.45], "hndR": [-0.5, 0.3, 0.5]]),
        top: GRole(j: ["hndL": [-0.55, 0.3, 0.3], "hndR": [-0.45, 0.32, 0.38], "elL": [-0.3, 0.45, 0.1], "elR": [-0.2, 0.45, 0.4]])),
    "armtri": GPoseDef(base: "side",
        bot: GRole(j: ["elR": [-0.75, 0.45, 0.2], "hndR": [-1.05, 0.42, 0.1]]),
        top: GRole(j: ["head": [-0.78, 0.36, -0.05], "hndL": [-0.75, 0.25, -0.05], "hndR": [-0.7, 0.27, 0.05]])),
    "armbarM": GPoseDef(base: "mount",
        bot: GRole(j: ["elR": [-0.45, 0.55, 0.2], "hndR": [-0.35, 0.8, 0.25]]),
        top: GRole(j: ["hip": [-0.35, 0.2, 0.25], "chest": [0.05, 0.22, 0.42], "head": [0.35, 0.16, 0.52], "kneeL": [-0.6, 0.35, 0], "ankL": [-0.95, 0.15, -0.1], "kneeR": [-0.55, 0.3, 0.45], "ankR": [-0.6, 0.1, 0.75], "hndL": [-0.35, 0.75, 0.25], "hndR": [-0.3, 0.7, 0.3], "elL": [-0.1, 0.45, 0.35], "elR": [-0.05, 0.4, 0.4]], lat: "x"))
]
let POSNAME = ["guard": "FULL GUARD", "half": "HALF GUARD", "side": "SIDE CONTROL", "mount": "MOUNT"]

/// What each stick direction does, per position and role. ch = base success chance.
let GOPT: [String: [GPos: [String: GOpt]]] = [
    "guard": [.top: ["up": GOpt(label: "PASS TO HALF", ch: 0.72, to: "half"), "right": GOpt(label: "STAND UP", ch: 0.95, stand: true)],
              .bot: ["up": GOpt(label: "GET UP", ch: 0.48, getup: true), "left": GOpt(label: "SWEEP", ch: 0.38, to: "half", swap: true)]],
    "half": [.top: ["up": GOpt(label: "PASS TO SIDE", ch: 0.64, to: "side"), "down": GOpt(label: "MOUNT", ch: 0.38, to: "mount"), "right": GOpt(label: "STAND UP", ch: 0.95, stand: true)],
             .bot: ["up": GOpt(label: "GET UP", ch: 0.42, getup: true), "left": GOpt(label: "SWEEP", ch: 0.36, to: "half", swap: true), "right": GOpt(label: "FULL GUARD", ch: 0.6, to: "guard")]],
    "side": [.top: ["up": GOpt(label: "MOUNT", ch: 0.6, to: "mount"), "right": GOpt(label: "STAND UP", ch: 0.95, stand: true)],
             .bot: ["up": GOpt(label: "GET UP", ch: 0.34, getup: true), "right": GOpt(label: "HALF GUARD", ch: 0.58, to: "half"), "left": GOpt(label: "RECOVER GUARD", ch: 0.42, to: "guard")]],
    "mount": [.top: ["right": GOpt(label: "STAND UP", ch: 0.95, stand: true)],
              .bot: ["up": GOpt(label: "BRIDGE AND ROLL", ch: 0.34, to: "guard", swap: true), "right": GOpt(label: "ESCAPE TO HALF", ch: 0.5, to: "half")]]]
/// The submission layer: shown while LT is held (Shift on the keyboard, Dodge on touch).
let GSUB: [String: [GPos: [String: GOpt]]] = [
    "guard": [.bot: ["up": GOpt(label: "TRIANGLE", ch: 0.6, sub: "Triangle"), "down": GOpt(label: "ARMBAR", ch: 0.55, sub: "Armbar")]],
    "half": [.top: ["left": GOpt(label: "KIMURA", ch: 0.55, sub: "Kimura")]],
    "side": [.top: ["left": GOpt(label: "ARM TRIANGLE", ch: 0.55, sub: "Arm triangle"), "down": GOpt(label: "KIMURA", ch: 0.5, sub: "Kimura")]],
    "mount": [.top: ["left": GOpt(label: "ARMBAR", ch: 0.55, mount: true, sub: "Armbar"), "up": GOpt(label: "ARM TRIANGLE", ch: 0.5, sub: "Arm triangle")]]]
func gopts(_ pos: String, _ role: GPos, _ layer: Bool) -> [String: GOpt] { (layer ? GSUB : GOPT)[pos]?[role] ?? [:] }
let SUBPOSE = ["Triangle": "triangle", "Armbar": "armbarG", "Arm triangle": "armtri", "Kimura": "kimura", "ArmbarM": "armbarM"]
let DIRS = ["up", "down", "left", "right"]
let POSMUL: [String: Double] = ["guard": 0.55, "half": 0.75, "side": 0.9, "mount": 1.25]

func gpTarget(_ G: GroundState, _ role: GPos, _ pose: String, _ t: Double, _ f: Fighter, _ off: [String: [Double]]? = nil) -> [String: Vec3] {
    let P0 = GPOSE[pose]!, base = P0.base != nil ? GPOSE[P0.base!]! : P0
    var R: [String: [Double]] = [:], lat: String? = nil
    func merge(_ r: GRole?) { guard let r = r else { return }; for (k, v) in r.j { R[k] = v }; if let l = r.lat { lat = l } }
    if role == .bot { merge(GPOSE_BOT) }
    merge(role == .bot ? base.bot : base.top)
    if P0.base != nil { merge(role == .bot ? P0.bot : P0.top) }
    if let off = off { for (k, o) in off { if let a = R[k] { R[k] = [a[0] + o[0], a[1] + o[1], a[2] + o[2]] } } }
    func W(_ p: [Double]) -> Vec3 { Vec3(x: G.ox + G.ux * p[0] + G.vx * p[2], y: p[1], z: G.oz + G.uz * p[0] + G.vz * p[2]) }
    let br = sin(t * 2.2 + f.ph) * 0.012, l: [Double] = lat == "x" ? [1, 0, 0] : [0, 0, 1]
    let ch = [R["chest"]![0], R["chest"]![1] + br, R["chest"]![2]]
    var J: [String: Vec3] = [:]
    let hd = R["head"]!, hp = R["hip"]!
    J["head"] = W([hd[0], hd[1] + br * 0.6, hd[2]]); J["chest"] = W(ch); J["hipC"] = W(hp)
    J["shL"] = W([ch[0] - l[0] * 0.2, ch[1], ch[2] - l[2] * 0.2]); J["shR"] = W([ch[0] + l[0] * 0.2, ch[1], ch[2] + l[2] * 0.2])
    J["hipL"] = W([hp[0] - l[0] * 0.1, hp[1], hp[2] - l[2] * 0.1]); J["hipR"] = W([hp[0] + l[0] * 0.1, hp[1], hp[2] + l[2] * 0.1])
    for k in ["elL", "hndL", "elR", "hndR", "kneeL", "ankL", "kneeR", "ankR"] { J[k] = W(R[k]!) }
    J["wrL"] = mix3(J["elL"]!, J["hndL"]!, 0.78); J["wrR"] = mix3(J["elR"]!, J["hndR"]!, 0.78); J["neck"] = mix3(J["chest"]!, J["head"]!, 0.25)
    return J
}
func startGround(_ top: Fighter, _ bot: Fighter, _ pos: String) {
    if top.cl != nil { clinchBreak(top, "td") }
    var ux = top.x - bot.x, uz = top.z - bot.z
    let ul = max(hyp(ux, uz), 1e-9); ux /= ul; uz /= ul
    var ox = bot.x, oz = bot.z
    for _ in 0..<6 {
        let need = min(ringRoom(ox - ux * 1.0, oz - uz * 1.0), ringRoom(ox + ux * 1.2, oz + uz * 1.2), ringRoom(ox, oz))
        if need >= 0.25 { break }
        let l = max(hyp(ox, oz), 1e-9); ox -= ox / l * 0.3; oz -= oz / l * 0.3
    }
    let side: Double = ringRoom(ox - uz * 0.9, oz + ux * 0.9) >= ringRoom(ox + uz * 0.9, oz - ux * 0.9) ? 1 : -1
    let G = GroundState(top: top, bot: bot, pos: pos, ox: ox, oz: oz, ux: ux, uz: uz, side: side)
    GR = G
    for f in [top, bot] {
        var cur: [String: Vec3] = [:]
        for k in JN { cur[k] = rigJoint(f, k) ?? Vec3(x: f.x, y: 0.8, z: f.z) }
        f.gjCur = cur
        G.entry!.start[f.id] = cur
        f.gjBase = nil; f.gpos = f === top ? .top : .bot; f.gpBlend = 1; f.state = .idle; f.strike = nil; f.buffer = nil; f.shoot = nil; f.cl = nil; f.td = true; f.fall = 0; f.gpDmg = 0
        f.stun = 0; f.recover = 0.2; f.gnpOn = false; f.gnp = 0; f.moveF = 0; f.moveS = 0
        f.gplHeld = true                                                // a stick still pushed from standing must come back to centre before it picks a move
    }
    qClear(P); qClear(E)
    popup(Vec3(x: ox, y: 1.2, z: oz), POSNAME[pos]!, "#f4c25b")
}
func setGroundPos(_ to: String, _ swap: Bool) {
    guard let G = GR else { return }
    if swap {
        let t = G.top; G.top = G.bot; G.bot = t; G.top.gpos = .top; G.bot.gpos = .bot
        let h = G.bot.gjCur!["hipC"]!, tp = G.top.gjCur!["hipC"]!
        let ux = tp.x - h.x, uz = tp.z - h.z, l = max(hyp(ux, uz), 1e-9)
        G.ux = ux / l; G.uz = uz / l; G.ox = h.x; G.oz = h.z; G.vx = -G.uz * G.side; G.vz = G.ux * G.side
    }
    G.pos = to; G.pose = to; G.idle = 0
    popup(Vec3(x: G.ox, y: 1.2, z: G.oz), POSNAME[to]!, "#f4c25b")
}
func endGround(_ kind: String) {
    guard let G = GR else { return }
    GR = nil
    let top = G.top, bot = G.bot
    for f in [top, bot] { f.gpos = nil; f.td = false; f.state = .idle; f.strike = nil; f.buffer = nil; f.gpDmg = 0 }
    bot.x = G.ox; bot.z = G.oz; top.x = G.ox + G.ux * 1.05; top.z = G.oz + G.uz * 1.05
    bot.yaw = atan2(top.z - bot.z, top.x - bot.x); top.yaw = bot.yaw + .pi; faceFrame(bot); faceFrame(top)
    bot.stun = kind == "getup" ? 0.15 : 0; top.recover = 0.25; bot.recover = 0.2
    for f in [top, bot] { f.unans = 0; f.unN = 0 }
    qClear(P); qClear(E)
    if kind == "ref" { popup(Vec3(x: G.ox, y: 1.6, z: G.oz), "STAND UP", "#cfd8e2") }
}
/// A flick on the mat: start a transition, stop his, or answer a submission prompt.
func groundFlick(_ f: Fighter, _ dir: String, _ layer: Bool) {
    if NET.on && NET.g { return }
    guard let G = GR, f.gpos != nil, game.state == "fight" else { return }
    if G.sub != nil { subInput(f, dir); return }
    if let A = G.att, A.who !== f {
        if A.dir == dir { A.denied = true; f.stamina = max(0, f.stamina - 2); popup(Vec3(x: G.ox, y: 1.4, z: G.oz), "DENIED", "#7fe3a8"); comm.ev("denied", f, A.who); resolveAttempt() }
        else { G.cd[f.id] = game.t + 0.35 }
        return
    }
    tryTrans(f, dir, layer)
}
@discardableResult
func tryTrans(_ f: Fighter, _ dir: String, _ layer: Bool) -> Bool {
    guard let G = GR, G.att == nil, G.sub == nil, game.t >= (G.cd[f.id] ?? 0), f.stamina >= 5, f.strike == nil else { return false }
    guard let opt = gopts(G.pos, f.gpos!, layer)[dir] else { return false }
    if G.entry != nil { return false }
    f.lastAttT = game.t; G.id += 1
    G.att = GAttempt(who: f, dir: dir, opt: opt, dur: opt.sub != nil ? 1.5 : 1.3, id: G.id); tire(f, 5, 0.8)
    if f === E { comm.ev(opt.sub != nil ? "subTry" : "trans", f, f.opp, opt.label.lowercased()) }
    return true
}
func resolveAttempt() {
    guard let G = GR, let A = G.att else { return }
    G.att = nil; G.idle = 0
    let f = A.who, o = f.opp!, opt = A.opt
    if A.denied { G.cd[f.id] = game.t + 1; f.stamina = max(0, f.stamina - 4); return }
    let hurt = o.hp.head.cur < 40 ? 1.3 : 1.0
    let ch = opt.ch * pow(f.stats.grap / o.stats.tdd, 1.5) * (0.55 + 0.45 * f.stamina / 100) * (1.25 - 0.25 * o.stamina / 100) * hurt
    if Double.random(in: 0..<1) > ch { G.cd[f.id] = game.t + 0.9; popup(Vec3(x: G.ox, y: 1.4, z: G.oz), "STALLED", "#cfd8e2"); return }
    f.rd?.dmg += opt.sub != nil ? 2 : 1.5
    if opt.stand { endGround("stand"); comm.ev("gStand", f, o) }
    else if opt.getup { endGround("getup"); comm.ev("escape", f, o) }
    else if let sub = opt.sub { startSub(f, o, opt.mount ? "ArmbarM" : sub, sub) }
    else {
        let adv = G.top === f, to = opt.to!
        setGroundPos(to, opt.swap)
        comm.ev(opt.swap ? "sweep" : adv ? (to == "mount" ? "mountC" : "pass") : "recover", f, o, POSNAME[to]!.lowercased())
    }
}
/* the submission scramble: ONE arrow for both men, and whoever flicks it first wins that exchange. */
let SUB_TIME = 15.0, SUB_WIN = 1.7
func startSub(_ att: Fighter, _ def: Fighter, _ key: String, _ name: String) {
    att.fs.subA += 1
    guard let G = GR else { return }
    G.sub = GSub(att: att, def: def, key: key, name: name, from: G.pos)
    G.pose = SUBPOSE[key]!
    popup(Vec3(x: G.ox, y: 1.5, z: G.oz), name.uppercased() + "!", "#ff8a7a"); comm.ev("subOn", att, def, name.lowercased()); sfx.react("ooh", 0.8)
    if att === P || def === P { setTimeout(300) { tipOnce("sub") } }
}
func subInput(_ f: Fighter, _ dir: String) {
    guard let s = GR?.sub, let p = s.p, s.res == nil, f === s.att || f === s.def else { return }
    let winner = dir == p ? f : f.opp!
    subResolve(winner === s.att ? "att" : "def", dir != p)
}
func subResolve(_ who: String, _ wrong: Bool) {
    guard let s = GR?.sub else { return }
    s.res = who; s.wrong = wrong; s.resT = s.t; s.next = s.t + 0.8
    if who == "att" { let a = s.att; s.bar += 0.17 * a.stats.sub * (0.55 + 0.45 * a.stamina / 100); sfx.react("pop", 0.7) }
    else if who == "def" { let d = s.def; s.bar -= 0.16 * d.stats.tdd * (0.5 + 0.5 * d.stamina / 100) * (0.55 + 0.45 * d.hp.head.cur / 100) }
}
func subStep(_ dt: Double) {
    guard let G = GR, let s = G.sub else { return }
    s.t += dt
    s.bar += dt * (0.01 + 0.025 * (1 - s.def.stamina / 100))                                 // the hold sinks in slowly on its own
    tire(s.def, dt * 3, dt * 0.6); tire(s.att, dt * 2, dt * 0.3)
    if s.p == nil && s.t >= s.next { s.pid += 1; s.p = pick(DIRS); s.res = nil; s.open = s.t }
    else if s.p != nil && s.res == nil && s.t - s.open > SUB_WIN { subResolve("none", false) }
    if s.p != nil && s.res != nil && s.t >= s.next { s.p = nil }
    if s.bar >= 1 {                                                                         // tap
        s.att.fs.sub += 1; s.def.final = true; s.def.subm = s.name; s.def.tko = false; G.sub = nil
        popup(Vec3(x: G.ox, y: 1.6, z: G.oz), "TAP OUT!", "#ff6b5a"); sfx.thud(); sfx.react("roar", 1.3)
        setTimeout(600) { sfx.react("clapBig", 1) }
        comm.ev("tap", s.att, s.def, s.name.lowercased()); game.slow = 0.5
    } else if s.bar <= 0 || s.t > SUB_TIME {                                                // he's out
        G.sub = nil; G.pose = G.pos; G.cd[s.att.id] = game.t + 1.5; s.att.stamina = max(0, s.att.stamina - 10)
        popup(Vec3(x: G.ox, y: 1.4, z: G.oz), "ESCAPED", "#7fe3a8"); comm.ev("subEsc", s.def, s.att, s.name.lowercased())
        if s.key == "ArmbarM" { setGroundPos("guard", true) }                                // fell back for it and lost the top
    }
}
/// Runs before the fighters move.
func groundPre(_ dt: Double) {
    for f in [P!, E!] where f.gpos == nil && f.gpBlend > 0 { f.gpBlend = max(0, f.gpBlend - dt * 1.7) }       // getting up takes a moment too
    guard let G = GR else { return }
    G.t += dt; G.idle += dt
    for f in [G.top, G.bot] { f.moveF = 0; f.moveS = 0; f.duckIn = 0; f.lowIn = false; if f.gpos == .top { f.blockIn = false } }
    if G.entry != nil { for f in [G.top, G.bot] { f.blockIn = false }; return }
    if let A = G.att, G.sub == nil { A.t += dt; if A.t >= A.dur { resolveAttempt() } }
    if G.sub != nil { subStep(dt) }
    if let G = GR {
        G.top.rd?.ctrl += dt
        G.top.fs.ctrl += dt
        G.bot.rd?.botT += dt
        if G.idle > 12 && G.sub == nil && G.att == nil { endGround("ref"); comm.ev("standup", P, E) }
    }
}
/* nobody lies still on the mat: on top of the held position the bodies keep working */
func ease(_ u: Double) -> Double { u * u * (3 - 2 * u) }
func groundWob(_ G: GroundState, _ f: Fighter, _ role: GPos, _ t: Double) -> [String: [Double]] {
    let ph = f.ph, s = G.sub, A = G.att
    var O: [String: [Double]] = [:]
    func add(_ k: String, _ x: Double, _ y: Double, _ z: Double) { var o = O[k] ?? [0, 0, 0]; o[0] += x; o[1] += y; o[2] += z; O[k] = o }
    var I = 1.0, sp = 1.0
    if let A = A, s == nil { let p = clamp(A.t / A.dur, 0, 1); if A.who === f { I = 1.6 + 1.2 * p; sp = 1.5 } else { I = 1.3 + 0.9 * p; sp = 1.35 } }
    if let s = s { I = s.att === f ? 1.7 : 2.3; sp = 1.9 }
    func w(_ fr: Double, _ a: Double) -> Double { sin(t * fr * sp + ph + a) }
    if role == .top {
        add("hip", 0.03 * w(1.1, 0) * I, 0.015 * w(2.3, 1) * I, 0.05 * w(0.8, 2) * I); add("chest", 0.04 * w(1.6, 0.5) * I, 0.02 * w(2.1, 0) * I, 0.03 * w(1.2, 1) * I); add("head", 0.03 * w(1.4, 2) * I, 0.025 * w(1.9, 0.3) * I, 0.04 * w(1.1, 1.5) * I)
        add("hndL", 0.07 * w(2.2, 0) * I, 0.04 * w(3.1, 1) * I, 0.05 * w(1.7, 2) * I); add("hndR", 0.07 * w(2.0, 2) * I, 0.04 * w(2.7, 0) * I, 0.05 * w(1.5, 1) * I)
        add("elL", 0.03 * w(2.2, 0) * I, 0.02 * w(3, 1) * I, 0); add("elR", 0.03 * w(2, 2) * I, 0.02 * w(2.7, 0) * I, 0)
        add("kneeL", 0.02 * w(1, 1) * I, 0, 0.03 * w(0.9, 0) * I); add("kneeR", 0.02 * w(1.1, 2) * I, 0, 0.03 * w(0.8, 1) * I)
    } else {
        add("hip", 0.02 * w(0.9, 1) * I, 0.03 * max(0, w(1.3, 0)) * I, 0.06 * w(0.7, 0) * I); add("chest", 0.02 * w(1.2, 2) * I, 0.02 * w(1.7, 1) * I, 0.04 * w(0.9, 0.5) * I); add("head", 0, 0.03 * w(1.5, 1) * I, 0.05 * w(1, 2) * I)
        add("hndL", 0.06 * w(2.4, 1) * I, 0.06 * w(1.9, 0) * I, 0.04 * w(2.1, 2) * I); add("hndR", 0.06 * w(2.1, 0) * I, 0.06 * w(2.3, 2) * I, 0.04 * w(1.8, 1) * I)
        add("kneeL", 0.03 * w(1.3, 0) * I, 0.03 * w(1.7, 1) * I, 0.06 * w(1.5, 2) * I); add("kneeR", 0.03 * w(1.4, 2) * I, 0.03 * w(1.6, 0) * I, -0.06 * w(1.5, 2) * I)
        add("ankL", 0.03 * w(1.2, 1) * I, 0.02 * w(1.9, 2) * I, 0.03 * w(1.4, 0) * I); add("ankR", 0.03 * w(1.3, 0) * I, 0.02 * w(1.8, 1) * I, -0.03 * w(1.4, 0) * I)
    }
    if let s = s {                                                                          // the submission fight
        let since = s.t - s.resT, dec = (s.res != nil && s.res != "none") ? exp(-since * 3.2) : 0
        if f === s.att {
            let sq = max(0, sin(t * 5 + ph)) * 0.05
            add("hip", 0, sq, 0); add("kneeL", 0, sq * 0.8, 0); add("kneeR", 0, sq * 0.8, 0); add("hndL", 0, -sq * 0.6, 0); add("hndR", 0, -sq * 0.6, 0)
            if s.res == "att" { add("hip", 0, 0.08 * dec, 0); add("chest", -0.06 * dec, -0.04 * dec, 0) }
        } else {
            add("chest", 0.03 * sin(t * 6.2 + 1), 0.04 * sin(t * 4.4), 0.06 * sin(t * 3.3)); add("head", 0.04 * sin(t * 5.1), 0.05 * sin(t * 3.9 + 1), 0.07 * sin(t * 2.9))
            if s.res == "att" { add("head", 0, -0.09 * dec, 0); add("chest", 0, -0.05 * dec, 0) }
            if s.res == "def" { add("chest", 0, 0.08 * dec, 0.12 * dec); add("head", 0, 0.1 * dec, 0.14 * dec); add("hip", 0, 0.04 * dec, 0.08 * dec) }
        }
    }
    if let A = A, s == nil {                                                                // the move he is trying starts to happen
        let p = ease(clamp(A.t / A.dur, 0, 1)), o = A.opt
        if o.getup && f === A.who { add("head", 0.25 * p, 0.45 * p, 0); add("chest", 0.15 * p, 0.3 * p, 0); add("hndL", -0.1 * p, 0.05 * p, 0) }
        if o.getup && f !== A.who { add("chest", -0.08 * p, 0.08 * p, 0); add("head", -0.08 * p, 0.1 * p, 0) }
        if o.stand && f === A.who { for k in ["head", "chest", "hip"] { add(k, 0.08 * p, 0.3 * p, 0) } }
        if o.swap && f === A.who { add("hip", 0, 0.12 * p, 0.15 * p); add("kneeL", 0, 0.15 * p, 0.1 * p) }
        if o.swap && f !== A.who { add("chest", 0, 0.08 * p, 0.22 * p); add("head", 0, 0.05 * p, 0.28 * p); add("hip", 0, 0, 0.12 * p) }
    }
    return O
}
/// After they move: pin them to the position and ease the bodies toward it.
func groundPost(_ dt: Double) {
    guard let G = GR else { return }
    let hadEntry = G.entry != nil
    if var en = G.entry {
        en.t += dt
        if en.t >= en.dur {
            G.entry = nil                                                                   // the weight lands
            sfx.thud(); game.shake = max(game.shake, 10); game.hitstop = max(game.hitstop, 0.07); rumble(0.7, 200, G.top); rumble(0.8, 240, G.bot)
            burst(Vec3(x: G.ox, y: 0.1, z: G.oz), true, 1.2)
            if G.top === P || G.bot === P { setTimeout(250) { tipOnce("ground") } }
        } else { G.entry = en }
    }
    for f in [G.top, G.bot] {
        var T = gpTarget(G, f.gpos!, G.pose, game.t, f)
        // a transition being attempted: the bodies start to move toward where it would put them (and spring back if stopped)
        if let A = G.att, G.sub == nil, !hadEntry {
            let o = A.opt, p = ease(clamp(A.t / A.dur, 0, 1)) * 0.4
            let to: String? = o.sub != nil ? SUBPOSE[o.mount ? "ArmbarM" : o.sub!] : (o.to != nil && !o.swap ? o.to : nil)
            if let to = to, GPOSE[to] != nil {
                let T2 = gpTarget(G, f.gpos!, to, game.t, f)
                for n in JN { var a = T[n]!; let b = T2[n]!; a.x += (b.x - a.x) * p; a.y += (b.y - a.y) * p; a.z += (b.z - a.z) * p; T[n] = a }
            }
        }
        if f.gjBase == nil { f.gjBase = f.gjCur }
        var B = f.gjBase!
        if let en = G.entry {
            // falling: slow at first, then gravity takes over (eased in), so it lands with weight
            let u = clamp(en.t / en.dur, 0, 1), k = f === G.bot ? u * u * u : pow(u, 2.2), S0 = en.start[f.id]!
            for n in JN { let a = S0[n]!, t = T[n]!; B[n] = Vec3(x: a.x + (t.x - a.x) * k, y: a.y + (t.y - a.y) * k, z: a.z + (t.z - a.z) * k) }
            f.gjBase = B
            f.gjCur = B
        } else {
            let k = 1 - exp(-dt * 3.6)                                                      // position changes take real effort: bodies move over about a second
            for n in JN { let c = B[n]!, t = T[n]!; B[n] = Vec3(x: c.x + (t.x - c.x) * k, y: c.y + (t.y - c.y) * k, z: c.z + (t.z - c.z) * k) }
            f.gjBase = B
            // the living layer: added on top of the smoothed body so it stays lively (it is not smoothed away)
            let W = gpTarget(G, f.gpos!, G.pose, game.t, f, groundWob(G, f, f.gpos!, game.t)), T0 = gpTarget(G, f.gpos!, G.pose, game.t, f)
            var cur = f.gjCur!
            for n in JN { cur[n] = Vec3(x: B[n]!.x + W[n]!.x - T0[n]!.x, y: max(0.04, B[n]!.y + W[n]!.y - T0[n]!.y), z: B[n]!.z + W[n]!.z - T0[n]!.z) }
            f.gjCur = cur
        }
        f.x = f.gjBase!["hipC"]!.x; f.z = f.gjBase!["hipC"]!.z; f.vx = 0; f.vz = 0; f.kx = 0; f.kz = 0
    }
}
/// After basePose: the pose the strike code reads comes from the ground body.
func groundPose() {
    guard GR != nil else { return }
    for f in [P!, E!] {
        guard f.gpos != nil, let J = f.gjCur else { continue }
        f.pose.hip = J["hipC"]!; var sh = J["chest"]!; sh.y += 0.03; f.pose.sh = sh; var hd = J["head"]!; hd.y += 0.09; f.pose.head = hd
        f.pose.rest.L = J["hndL"]!; f.pose.rest.R = J["hndR"]!; f.pose.rest.FL = J["ankL"]!; f.pose.rest.FR = J["ankR"]!
    }
}
func groundZone(_ f: Fighter, _ z: Zone) -> Vec3 {
    let J = f.gjCur!
    switch z {
    case .head: return J["head"]!
    case .body: return mix3(J["chest"]!, J["hipC"]!, 0.5)
    case .leg: return J["kneeL"]!
    }
}
func groundReset() { GR = nil; for f in [P, E] { if let f = f { f.gpos = nil; f.gpBlend = 0; f.gjCur = nil; f.gjBase = nil } } }
