import Foundation

// Port of "3D combat: fighters live on the ring floor (x,z in metres), always facing each other".

var strikeId = 0
func isGnp(_ k: String) -> Bool { k == "gnpL" || k == "gnpR" || k == "gnpE" }
func dist3(_ a: Vec3, _ b: Vec3) -> Double { ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y) + (a.z - b.z) * (a.z - b.z)).squareRoot() }
func hdist(_ a: Fighter, _ b: Fighter) -> Double { hyp(a.x - b.x, a.z - b.z) }
func angdiff(_ a: Double, _ b: Double) -> Double {
    var d = a - b
    while d > .pi { d -= .pi * 2 }
    while d < -.pi { d += .pi * 2 }
    return d
}
func zr(_ z: Zone) -> Double { ZR[z]! * SC * 1.15 }
func mix3(_ a: Vec3, _ b: Vec3, _ k: Double) -> Vec3 { Vec3(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k, z: a.z + (b.z - a.z) * k) }
let REST_PHI = 0.7

/// Stance twist at the start and end of each strike: [load, throw].
var TW: [String: (Double, Double)] = [
    "jab": (0.6, 1.08), "cross": (1.0, -0.14), "hook": (0.95, 0.1), "upper": (0.95, 0.26), "body": (0.95, 0.2), "leg": (0.85, 0.35),
    "teep": (0.55, 0.8), "gnpL": (0.5, 0.95), "gnpR": (1.0, 0.2), "gnpE": (1.0, 0.1), "hkick": (0.9, 0.15), "legL": (0.6, 0.9),
    "hkickL": (0.55, 1.0), "bkickL": (0.55, 1.0), "bhookL": (0.95, 0.1), "bhookR": (1.0, -0.2), "hookR": (1.0, -0.2),
    "upperL": (0.6, 0.95), "elbowL": (0.55, 1.0), "bodyL": (0.6, 1.0), "shsk": (0.7, 0.7), "fknee": (0.85, 0.3), "kneeB": (0.85, 0.3),
    "kneeH": (0.85, 0.3), "superman": (1.1, -0.2), "overhand": (1.08, -0.3), "sbk": (0.7, 0.7), "shk": (0.7, 0.7), "bkick": (0.9, 0.25),
    "elbow": (1.0, -0.25), "kneeBL": (0.6, 0.95), "kneeHL": (0.6, 0.95)]

func faceFrame(_ f: Fighter) { let c = cos(f.yaw), s = sin(f.yaw); f.Fx = c; f.Fz = s; f.Rx = -s; f.Rz = c }

func twistOf(_ f: Fighter) -> Double {
    guard let s = f.strike, f.state != .down else { return REST_PHI + f.wob * 0.25 * sin(game.t * 3 + f.ph) }
    let tw = TW[s.key] ?? (0.9, 0.2), t = s.t, dw = s.dw, de = s.de, dh = s.def.hold, dr = s.def.ret * s.tm
    if t < dw { return lerp(REST_PHI, tw.0, eOut(clamp(t / dw, 0, 1))) }
    if t < dw + de { let k = clamp((t - dw) / (de * 0.62), 0, 1); return lerp(tw.0, tw.1, eOut(k)) }   // hips and shoulders turn first, the hand arrives after
    if t < dw + de + dh { return tw.1 }
    return lerp(tw.1, REST_PHI, eIO(clamp((t - dw - de - dh) / dr, 0, 1)))
}
func hopOf(_ f: Fighter) -> Double {
    guard let s = f.strike, s.def.hop != 0 else { return 0 }
    let T = s.dw + s.de + s.def.hold * 0.5
    return s.t < T ? s.def.hop * sin(.pi * clamp(s.t / T, 0, 1)) : 0
}
/// How far round a spinning strike has turned the body (radians), by phase.
func spinOf(_ f: Fighter) -> Double {
    guard let s = f.strike, let sp = s.def.spin else { return 0 }
    let t = s.t, dw = s.dw, de = s.de, dh = s.def.hold, dr = s.def.ret * s.tm
    let a: Double
    if t < dw { a = sp[0] * eOut(clamp(t / dw, 0, 1)) }
    else if t < dw + de { a = lerp(sp[0], sp[1], clamp((t - dw) / de, 0, 1)) }
    else if t < dw + de + dh { a = sp[2] }
    else { a = lerp(sp[2], sp[3], eIO(clamp((t - dw - de - dh) / dr, 0, 1))) }
    return -a * .pi
}
/// The slip puts the head well off the line and holds it there for a moment (a flat top, not a spike).
func slipV(_ f: Fighter) -> Double { let s = f.slip; return (s.dir != 0 && s.t < s.dur) ? s.dir * 0.5 * pow(sin(.pi * s.t / s.dur), 0.6) : 0 }

func basePose(_ f: Fighter, _ t: Double) -> Pose {
    let lean = 0.06 + (f.clRole == .def ? f.clK * 0.36 : 0) + f.shK * 0.62 + (f.sprT > 0 ? 0.42 : 0) + f.sad * 0.35 + f.leanA + f.wob * 0.16 * sin(t * 4.2 + f.ph) + f.duck * 0.14 + f.blk * 0.1 + f.gnp * 0.85
    let sway = f.wob * sin(t * 5.5 + f.ph) * 0.11, sv = slipV(f)
    let bounce = f.state == .down ? 0 : (0.012 + 0.006 * (1 - f.stamina / 100)) * sin(t * 6.2 + f.ph) * (1 - f.duck)
    let buck = (f.state == .down && !f.getting && f.fall < 0.05) ? min(1, f.fallT / max(0.05, f.fallDelay)) * 0.24 : 0   // knees buckle before the fall
    let hipY = HIP_H - 0.045 + bounce - f.duck * 0.315 - f.blk * 0.05 - f.gnp * 0.34 + f.hop - buck - f.wob * (0.05 + 0.05 * max(0, sin(t * 3.3 + f.ph)))
    func W(_ u: Double, _ y: Double, _ v: Double) -> Vec3 { Vec3(x: f.x + f.Fx * u + f.Rx * v, y: y, z: f.z + f.Fz * u + f.Rz * v) }
    let hip = W(0, hipY, sway + sv * 0.25), su = sin(lean) * TORS, sy = hipY + cos(lean) * TORS
    let sh = W(su, sy, sway * 0.6 + sv * 0.7)
    let weave = (f.state == .idle && f.blk < 0.3) ? sin(t * 1.25 + f.ph) * 0.024 + sin(t * 2.05 + f.ph * 2) * 0.008 : 0   // slow, smooth head movement
    let head = W(su + sin(lean) * NECKL + f.hd.u - 0.02, sy + cos(lean) * NECKL + f.hd.y - 0.015, sway * 0.4 + sv + f.hd.v + weave)
    let cp = cos(f.phi), sp = sin(f.phi)
    let Fc = Vec2(x: f.Fx * cp + f.Rx * sp, y: f.Fz * cp + f.Rz * sp), Rc = Vec2(x: f.Rx * cp - f.Fx * sp, y: f.Rz * cp - f.Fz * sp)
    let g = f.gv, bk = max(f.blockT > 0 ? 1 : 0, f.blk), bob = sin(t * 3.1 + f.ph) * 3 * SC
    func hand(_ sg: Double, _ fu: Double, _ fy: Double, _ inw: Double) -> Vec3 {
        Vec3(x: sh.x + Rc.x * 0.2 * sg + Fc.x * fu - Rc.x * sg * inw, y: sh.y + fy, z: sh.z + Rc.y * 0.2 * sg + Fc.y * fu - Rc.y * sg * inw)
    }
    func foot(_ u: Double, _ v: Double) -> Vec3 { Vec3(x: f.x + f.Fx * u + f.Rx * v, y: 0, z: f.z + f.Fz * u + f.Rz * v) }   // plantFeet() decides when it steps
    var rest = Rest()
    rest.L = hand(-1, lerp(20, 54 + bk * 14, g) * SC, -lerp(52, -28 - bk * 18, g) * SC - bob, 0.05 + bk * 0.04 + (1 - g) * 0.04)
    rest.R = hand(1, lerp(10, 30 + bk * 12, g) * SC, -lerp(56, -22 - bk * 16, g) * SC + bob, 0.05 + bk * 0.04 + (1 - g) * 0.04)
    rest.FL = foot(0.30, -0.15); rest.FR = foot(-0.26, 0.15)
    if f.lowBlk > 0.02 { let k = f.lowBlk; rest.FL = Vec3(x: rest.FL.x + f.Fx * 0.08 * k, y: 0.3 * k, z: rest.FL.z + f.Fz * 0.08 * k) }
    // clinch: the man with the tie has both hands behind the other's neck; the other frames on his chest. Shooting: hands reach for the hips
    if f.clK > 0.02, let o = f.opp {
        let op = o.pose, k = eIO(min(1, f.clK)), Rx = f.Rx, Rz = f.Rz
        if f.clRole == .att {
            let h = op.head
            rest.L = mix3(rest.L, Vec3(x: h.x - Rx * 0.1 - f.Fx * 0.05, y: h.y - 0.1, z: h.z - Rz * 0.1 - f.Fz * 0.05), k)
            rest.R = mix3(rest.R, Vec3(x: h.x + Rx * 0.1 - f.Fx * 0.05, y: h.y - 0.1, z: h.z + Rz * 0.1 - f.Fz * 0.05), k)
        } else {
            let c = op.sh
            rest.L = mix3(rest.L, Vec3(x: c.x - Rx * 0.14 - f.Fx * 0.08, y: c.y - 0.06, z: c.z - Rz * 0.14 - f.Fz * 0.08), k)
            rest.R = mix3(rest.R, Vec3(x: c.x + Rx * 0.14 - f.Fx * 0.08, y: c.y - 0.06, z: c.z + Rz * 0.14 - f.Fz * 0.08), k)
        }
    }
    if f.shK > 0.02, let o = f.opp {
        let hp = o.pose.hip, k = f.shK
        rest.L = mix3(rest.L, Vec3(x: hp.x - f.Rx * 0.16, y: 0.5, z: hp.z - f.Rz * 0.16), k * 0.9)
        rest.R = mix3(rest.R, Vec3(x: hp.x + f.Rx * 0.16, y: 0.5, z: hp.z + f.Rz * 0.16), k * 0.9)
    }
    if f.cele > 0.01 {
        func up(_ sg: Double) -> Vec3 { Vec3(x: sh.x + Rc.x * 0.34 * sg + Fc.x * 0.05, y: sh.y + 0.58, z: sh.z + Rc.y * 0.34 * sg + Fc.y * 0.05) }   // arms raised
        rest.L = mix3(rest.L, up(-1), f.cele); rest.R = mix3(rest.R, up(1), f.cele)
    }
    /* the guard elbows: hung under the shoulder, a touch forward and close to the ribs; buildFighter blends them out as that arm strikes */
    if f.cl == nil && !(f.cele > 0.01) && !(f.shK > 0.02) {
        func elb(_ sg: Double, _ fu: Double, _ dn: Double, _ out: Double) -> Vec3 {
            Vec3(x: sh.x + Rc.x * sg * out + Fc.x * fu, y: sh.y - dn, z: sh.z + Rc.y * sg * out + Fc.y * fu)
        }
        rest.elL = elb(-1, 0.10, 0.25, 0.16); rest.elR = elb(1, 0.06, 0.22, 0.14); rest.sq = 0.03   // the guard shrugs: shoulders sit up and out
    }
    var pose = Pose()
    pose.hip = hip; pose.sh = sh; pose.head = head; pose.rest = rest; pose.Fc = Fc; pose.Rc = Rc
    return pose
}
/// Where a downed fighter's head / torso lie (the rig rotates about the feet along the fall direction).
func downPt(_ f: Fighter, _ len: Double) -> Vec3 {
    let th = min(f.fall * 1.5, 1.5), h = len * sin(th)
    return Vec3(x: f.x + f.fdx * h, y: max(0.16, len * cos(th) + 0.06), z: f.z + f.fdz * h)
}
func zonePt(_ f: Fighter, _ z: Zone) -> Vec3 {
    if f.gpos != nil && f.gjCur != nil { return groundZone(f, z) }
    if f.fall > 0.05 { return downPt(f, z == .head ? 1.62 : z == .body ? 1.05 : 0.5) }
    let p = f.pose
    switch z {
    case .head: return p.head
    case .body: return Vec3(x: (p.hip.x + p.sh.x) / 2, y: (p.hip.y + p.sh.y) / 2, z: (p.hip.z + p.sh.z) / 2)
    case .leg: return Vec3(x: p.hip.x + f.Fx * 0.04, y: 0.39, z: p.hip.z + f.Fz * 0.04)
    }
}
func originOf(_ f: Fighter, _ d: Strike) -> Vec3 { d.isFoot ? f.pose.hip : f.pose.sh }

func aimTarget(_ f: Fighter, _ d: Strike) -> Vec3 {
    let z = zonePt(f.opp, d.zone), org = originOf(f, d)
    /* the glove ends on the surface of the target, so the arm has to straighten to get there; close in, the elbow stays bent */
    let dx = z.x - org.x, dy = z.y - d.aimDy * SC - org.y, dz = z.z - org.z
    let l = (dx * dx + dy * dy + dz * dz).squareRoot(), l0 = l == 0 ? 1e-4 : l
    let R = RCH(f, d) * 0.99, L = min(max(l0 - 0.06, 0.14), R)
    return Vec3(x: org.x + dx / l0 * L, y: org.y + dy / l0 * L, z: org.z + dz / l0 * L)
}
func inRange(_ f: Fighter, _ key: String) -> Bool {
    let d = SD(key), z = zonePt(f.opp, d.zone), org = originOf(f, d)
    return dist3(z, org) <= RCH(f, d) + zr(d.zone) - 0.1
}

/* ---- combo rhythm ---- */
func SD(_ k: String) -> Strike { S[k] ?? (k == "knee" ? S["kneeB"]! : S["jab"]!) }
func rhythmGap(_ pk: String, _ nk: String) -> Double {
    let p = SD(pk).limb, n = SD(nk).limb, pf = SD(pk).isFoot, nf = SD(nk).isFoot
    var g: Double
    if !pf && !nf {
        g = p != n ? 0.06 : (pk == "jab" && nk == "jab" ? 0.1 : 0.22)
        if pk == "hook" && nk == "hook" { g = 0.34 }
        if pk == "upper" && nk == "upper" { g = 0.34 }
    }
    else if !pf && nf { g = n == .FR ? (p == .L ? 0.12 : 0.1) : (p == .R ? 0.1 : 0.24) }   // punches load the kicks
    else if pf && !nf { g = pk == "hkick" ? 0.32 : 0.22 }                                   // the kicking foot has to land first
    else { g = p == n ? 0.6 : 0.38 }                                                       // same leg again: full reset
    if nk == "hkick" { g += 0.04 }
    if SD(pk).spin != nil { g += 0.25 }
    if SD(nk).spin != nil { g += 0.1 }
    return g
}
let CHAIN_WIN = 1.25
/// Reach: every strike reaches further than it used to, and the reach trait is felt (a long fighter gets ~15% more).
func RCH(_ f: Fighter, _ d: Strike) -> Double {
    let k = d.key
    let kneeOrElbow = k.hasPrefix("knee") || k.contains("elbow") || k.contains("fknee")
    let m = isGnp(k) ? 1.0 : kneeOrElbow ? 1.05 : d.isFoot ? 1.08 : 1.14
    return d.reach * SC * m * (1 + (f.stats.reach - 1) * 2.5)
}
func gapLeft(_ f: Fighter, _ key: String) -> Double {
    if f.lastKey.isEmpty || isGnp(key) || isGnp(f.lastKey) { return 0 }
    let since = f.clk - f.lastImp
    if since > CHAIN_WIN + 0.6 { return 0 }
    let n = since < CHAIN_WIN ? f.chainN + 1 : 1
    var g = rhythmGap(f.lastKey, key) * 1.32 * (1 + 0.22 * Double(max(0, n - 5))) * (f.cl != nil ? 0.7 : 1)   // short strikes in the clinch flow faster
    if n >= 7 { g += 0.35 }                                                                                // varied combos can run six or seven strikes before you need a reset
    let used = since < CHAIN_WIN ? f.chainKeys.filter { $0 == key }.count : 0
    if used >= 2 { g += 0.22 * Double(used - 1) }                                                          // the same strike over and over slows you down
    return g - since
}
let NO_CLINCH: Set<String> = ["hkick", "hkickL", "leg", "legL", "bkick", "bkickL", "sbk", "shk", "shsk", "superman", "fknee", "teep", "overhand"]

@discardableResult
func startStrike(_ f: Fighter, _ keyIn: String) -> Bool {
    var key = keyIn
    if key == "clinch" || key == "td" { return grappleAct(f, key) }
    if f.cl != nil && NO_CLINCH.contains(key) { return false }                       // no room for kicks and spinning stuff in the clinch
    if key == "knee" && f.cl != nil { f.kAlt.toggle(); key = (f.cl == .att && Double.random(in: 0..<1) < 0.55 ? "kneeH" : "kneeB") + (f.kAlt ? "L" : "") }   // clinch knees alternate legs
    if key == "knee" { key = (f.opp.duck > 0.4 || f.opp.wob > 0.45 || f.opp.leanA > 0.3) ? "kneeH" : "kneeB" }
    if f.state != .idle || f.recover > 0 || f.stun > 0 || f.stamina < 1 || f.fall > 0 || game.state != "fight" { return false }
    if !isGnp(key) && game.t - f.gasT < 1.1 { return false }                         // completely gassed: a moment before the arms will go again
    if f.gpos != nil && (f.gpos != .top || !isGnp(key) || (GR != nil && (GR!.sub != nil || GR!.entry != nil))) { return false }   // on the mat: only the top man strikes
    let od = (f.opp.state == .down && !f.opp.getting) || f.gpos == .top
    if isGnp(key) ? (!od || (f.gnp < 0.6 && f.gpos == nil)) : f.opp.state == .down { return false }
    if gapLeft(f, key) > 0 { return false }
    if isGnp(key) { guard let gp = gnpRule(f, key) else { return false }; if game.t - f.gnpT < gp.cd { return false }; f.gnpT = game.t }
    let d = S[key]!, gas = 1 - f.stamina / 100
    let tm = (1 / f.stats.speed) * (1 + gas * 0.55 + max(0, gas - 0.7) * 1.4) * (1 + (100 - f.hp.leg.cur) / 220)   // tired = slow, gassed = very slow
    strikeId += 1
    let st = StrikeState(def: d, key: key, id: strikeId, tm: tm, from: f.limbs[d.limb])
    f.strike = st
    st.aim = aimTarget(f, d)
    f.chainN = (!f.lastKey.isEmpty && f.clk - f.lastImp < CHAIN_WIN) ? f.chainN + 1 : 1
    if f.chainN == 1 { f.chainKeys = [] }
    f.chainKeys.append(key); f.lastKey = key; f.lastImp = f.clk + 9
    if d.hop != 0 { f.kx += f.Fx * 2.6; f.kz += f.Fz * 2.6 }                          // superman: the hop covers ground before the punch
    if f.chainN > 1 {
        let z = zonePt(f.opp, d.zone), org = originOf(f, d), ex = dist3(z, org) - (RCH(f, d) + zr(d.zone) * 0.5)   // follow him: step in to close the gap
        if ex > 0 { let m = min(ex, 0.4) * 6.5; f.kx += f.Fx * m; f.kz += f.Fz * m }
    }
    f.state = .strike; f.thrown += 1; f.rthrown += 1
    f.fs.thr += 1
    if !isGnp(key) || key == "gnpE" { f.fs.sigA += 1 }
    if !isGnp(key) { switch d.zone { case .head: f.fs.hA += 1; case .body: f.fs.bA += 1; case .leg: f.fs.lA += 1 } }
    /* CARDIO: every strike has a base cost C. Half is paid when you throw it, the rest when it lands or misses:
       landed 1x C, blocked 1.18x, missed 1.8x, slipped or ducked 2.8x. Long combos and high output cost extra. */
    if !isGnp(key) {
        f.outLog = f.outLog.filter { game.t - $0 < 5 }; f.outLog.append(game.t)
        let C = d.st * 1.3 * (1 + 0.14 * Double(max(0, f.chainN - 3))) * (1 + 0.06 * Double(max(0, f.outLog.count - 8)))
        st.cost = C; tire(f, C * 0.5, 0)
        if f.stamina <= 0.5 { f.gasT = game.t; if game.t - f.gasPop > 4 { f.gasPop = game.t; popup(Vec3(x: f.x, y: 2.0, z: f.z), "GASSED", "#ffb347") } }
    }
    f.lastThrowT = game.t
    return true
}
func strikePos(_ f: Fighter) -> Vec3 {
    let s = f.strike!, d = s.def, org = originOf(f, d), tg = s.aim, rest = f.pose.rest[d.limb]
    let foot = d.isFoot, sg: Double = (d.limb == .L || d.limb == .FL) ? -1 : 1
    let bF = foot ? Vec2(x: f.Fx, y: f.Fz) : f.pose.Fc, bR = foot ? Vec2(x: f.Rx, y: f.Rz) : f.pose.Rc, lat = foot ? 0.15 : (0.14 + d.chLat)
    let ch = d.straight ? rest : Vec3(x: org.x + bF.x * d.ch.0 * SC + bR.x * sg * lat, y: org.y - d.ch.1 * SC, z: org.z + bF.y * d.ch.0 * SC + bR.y * sg * lat)
    switch s.phase {
    case .wind: return mix3(s.from, ch, eOut(clamp(s.t / s.dw, 0, 1)))
    case .ext:
        let k = clamp((s.t - s.dw) / s.de, 0, 1), b = sin(.pi * k)
        var p = mix3(ch, tg, eIn(k))
        p.y -= d.bulge * SC * b
        if d.arc != 0 { p.x += bR.x * sg * d.arc * b; p.z += bR.y * sg * d.arc * b }
        return p
    case .hold:
        let stop = s.hold ?? tg                                  // a landed strike stops at the point of contact
        return stop
    case .ret:
        let stop = s.hold ?? tg
        return mix3(stop, rest, eIO(clamp((s.t - s.dw - s.de - d.hold) / (d.ret * s.tm), 0, 1)))
    }
}
func updateStrike(_ f: Fighter, _ dt: Double) {
    guard let s = f.strike else { return }
    let d = s.def, o = f.opp!
    s.t += dt
    let dw = s.dw, de = s.de, dh = d.hold, dr = d.ret * s.tm, t = s.t
    if !s.locked { s.aim = aimTarget(f, d); if t >= dw * 0.35 { s.locked = true } }      // aim locks early: a slip after the wind-up is not tracked
    if t < dw { s.phase = .wind }
    else if t < dw + de {
        if s.phase != .ext {
            s.phase = .ext
            if f.cl == nil { f.kx += f.Fx * d.lunge * SC; f.kz += f.Fz * d.lunge * SC }
            sfx.whoosh(d.pw)
            if f.cl == .att && s.key.hasPrefix("knee") { o.leanV += 5; o.hd.vy -= 90 * SC }   // in the tie he yanks the head down into the knee
        }
    }
    else if t < dw + de + dh { if s.phase != .hold { f.lastImp = f.clk }; s.phase = .hold }
    else if t < dw + de + dh + dr { s.phase = .ret }
    else {
        f.strike = nil; f.state = .idle
        f.recover = max(f.recover, d.rec + (s.hit ? 0 : d.pen))
        if !s.hit {
            let sl = o.slip.dir != 0 && o.slip.t < o.slip.dur + 0.15, dk = o.duck > 0.5, ev = sl || dk || o.dodgeCd > 0.1
            let mul = ev ? 2.8 : 1.8, C = s.cost ?? d.st * 1.3
            tire(f, C * (mul - 0.5), C * mul * 0.042 * (d.spin != nil ? 1.4 : d.hop != 0 ? 1.2 : 1))    // a miss empties you: temporary AND permanent
            if let rd = f.rd, !isGnp(s.key) { rd.miss += 1; if ev { rd.ev += 1 } }
            f.leanV += 1.2
            if ev && o.state == .idle && o.gpos == nil {
                o.cWin = max(o.cWin, 0.55)                                                       // a clean evade is your moment to answer
                if d.pw > 0.75 && Double.random(in: 0..<1) < 0.55 { popup(Vec3(x: o.pose.head.x, y: o.pose.head.y + 0.5, z: o.pose.head.z), dk ? "DUCKED" : "SLIPPED", "#7fe3a8") }
            }
            if !isGnp(s.key) && o.state != .down && hdist(f, o) < 1.6 { comm.miss(f, o, s.key, sl ? "slip" : dk ? "duck" : nil) }
        }
        return
    }
    let pos = strikePos(f)
    if dt > 0, let pv = s.prev { s.spd = lerp(s.spd, dist3(pos, pv) / dt, 0.5) }
    s.pv = s.prev; s.prev = pos
    if !s.hit && ((s.phase == .ext && (t - dw) / de > 0.55) || s.phase == .hold) && (o.state != .down || (isGnp(s.key) && !o.getting)) {
        let z = zonePt(o, d.zone)
        /* a man who has slipped the line or ducked is a smaller target: the glove has to arrive on him, not near him */
        let evd = (o.slip.dir != 0 && o.slip.t < o.slip.dur * 0.92) || o.duck > 0.55
        let rad = zr(d.zone) * (evd ? (d.isFoot ? 0.85 : 0.5) : 1) + (d.isFoot ? 0.03 : 0)
        if dist3(pos, z) < rad { s.hold = pos; resolveHit(f, o, s, pos, z) }
    }
}

let ZDMG: [Zone: Double] = [.head: 0.55, .body: 0.62, .leg: 0.95]
let PERMF: [Zone: Double] = [.head: 0.32, .body: 0.3, .leg: 0.35]

func resolveHit(_ a: Fighter, _ o: Fighter, _ s: StrikeState, _ pos: Vec3, _ z: Vec3) {
    let d = s.def; s.hit = true
    if o.state == .down || o.gpos != nil { groundHit(a, o, s, pos, z); return }
    let org = originOf(a, d), R = RCH(a, d), l = dist3(org, z)
    let q = clamp(1.1 - abs(l / R - 0.8) * 1.6, 0.45, 1)
    let spd = clamp(s.spd / (d.isFoot ? 4.9 : 4.2), 0.55, 1.25)
    let sf = (0.42 + 0.58 * a.stamina / 100) * (a.stamina < 15 ? 0.65 + 0.35 * a.stamina / 15 : 1)      // gassed shots are arm punches
    let isKneeOrElbow = s.key.hasPrefix("knee") || s.key.contains("elbow")
    let pw = d.pw * q * spd * sf * a.stats.power * (a.cl == .att ? (isKneeOrElbow ? 1.22 : 1.1) : 1)
    var dmg = pw * 9
    let exposed = (o.state == .strike && (o.strike?.phase == .wind || o.strike?.phase == .ext)) || o.recover > 0.12 || o.state == .shoot
    if exposed { dmg *= 1.3; a.counters += 1 }
    let ready = o.state == .idle && o.stun <= 0.14                       // a light sting does not stop you getting the guard up
    let gOK = o.guardBrk <= 0, active = ready && o.blk > 0.6 && o.stamina > 6 && gOK, passive = ready && o.gv > 0.6 && o.wob < 0.5 && gOK
    var red = 0.0, parry = false
    let check = d.zone == .leg && ready && o.lowBlk > 0.5 && gOK          // low block: lead leg up to check the kick
    if check { red = 0.8 }
    if d.zone != .leg && o.lowBlk < 0.5 {
        if active {
            red = (d.zone == .head ? 0.8 : 0.66) * (1 - d.pierce * 0.6) * (1 - o.wob * 0.8) * (0.6 + 0.4 * o.stamina / 100)
            parry = o.blkAge < 0.16 && !d.isFoot
        } else if passive { red = (d.zone == .head ? 0.25 : 0.2) * (1 - d.pierce) * (1 - o.wob) }
    }
    let blocked = (active && red > 0.15) || check
    if check { zoneDmg(a, .leg, d.pw * 9 * 0.35); popup(Vec3(x: z.x, y: z.y + 0.6, z: z.z), "CHECKED", "#7fe3a8"); comm.ev("check", o, a) }
    if parry { dmg *= 0.2 }
    if !blocked { o.cc = o.ccT > 0 ? o.cc + 1 : 1; o.ccT = 1.0; dmg *= max(0.5, 1 - 0.11 * (o.cc - 1)) }
    else { o.ccT = max(o.ccT, 0.4) }
    let zm: Double = d.zone == .head ? 1 : d.zone == .body ? 0.85 : 0.5, k: Double = blocked ? 0.3 : 1
    let tough = 1 - 0.35 * o.wob                                         // survival instinct: a wobbled fighter tucks his chin
    dmg *= tough
    zoneDmg(o, d.zone, dmg * ZDMG[d.zone]!)
    let sc = dmg * zm * (blocked ? 0.4 : 1); a.score += sc; a.rscore += sc; o.rtaken += dmg; a.landed += 1; a.rlanded += 1
    if !blocked && VS == nil && a === E && pw > 0.6 && game.t - AI.sigT < 2.2 && AI.sig != nil && game.t - COM.sigT > 18 { COM.sigT = game.t; comm.sig(a, o, AI.sig!.name) }
    if !blocked {
        a.fs.lnd += 1; a.fs.sigL += 1
        switch d.zone { case .head: a.fs.hL += 1; case .body: a.fs.bL += 1; case .leg: a.fs.lL += 1 }
    }
    if let rd = a.rd {
        if !blocked { rd.lk[s.key, default: 0] += 1 } else { rd.blk += 1 }
        if !blocked { rd.dmg += dmg * zm; if pw > 0.85 { rd.sig += 1 } }
    }
    do { let C = s.cost ?? d.st * 1.3, mul = blocked ? 1.18 : 1.0; tire(a, C * (mul - 0.5), C * mul * 0.03) }          // the rest of the strike's cost
    if !blocked { a.lastLandT = game.t }
    if o.state == .shoot && !blocked && (d.zone == .head || pw > 0.7) { o.state = .idle; o.shoot = nil; o.stun = max(o.stun, 0.5); popup(Vec3(x: o.x, y: 1.6, z: o.z), "STUFFED", "#7fe3a8") }   // caught coming in
    var ax = o.x - a.x, az = o.z - a.z; let al = hyp(ax, az) == 0 ? 1 : hyp(ax, az); ax /= al; az /= al
    var hx = ax, hz = az
    if let pv = s.pv { let gx = pos.x - pv.x, gz = pos.z - pv.z, gl = hyp(gx, gz); if gl > 1e-4 { hx = gx / gl; hz = gz / gl } }
    let mxd = ax * 0.55 + hx * 0.45, mzd = az * 0.55 + hz * 0.45, ml = hyp(mxd, mzd) == 0 ? 1 : hyp(mxd, mzd), dx = mxd / ml, dz = mzd / ml
    _ = dx * o.Fx + dz * o.Fz; _ = dx * o.Rx + dz * o.Rz
    let rockBefore = o.rock
    if d.zone == .head {
        o.rock += dmg * (d.rk == 0 ? 1 : d.rk) * 1.6 * (blocked ? 0.25 : 1) * (1 - 0.15 * o.wob) * (1 + 0.6 * (1 - o.stamina / 100))     // a tired fighter is easier to hurt
        /* the head goes where the punch was travelling: straight shots snap it straight back, hooks and kicks carry it
           across, uppercuts lift it. The more hurt he is, the bigger it gets. */
        let key = s.key, side: Double = (d.limb == .L || d.limb == .FL) ? 1 : -1
        let arcTable: [String: Double] = ["hook": 1, "hookR": 1, "overhand": 0.75, "hkick": 1, "hkickL": 1, "elbow": 0.85, "elbowL": 0.85, "shk": 1.1, "shsk": 0.45, "kneeH": 0.1, "kneeHL": 0.1]
        let arc = arcTable[key] ?? 0
        let up: Double = (key == "upper" || key == "upperL" || key.hasPrefix("knee") || key.contains("fknee")) ? 1 : 0
        let rag = clamp(1 + (1 - o.hp.head.cur / 100) * 1.5 + o.wob * 0.9 + (o.rock > 60 ? 0.4 : 0), 1, 3.4)
        let lx = a.Rx * side, lz = a.Rz * side, wx = ax * (1 - arc * 0.75) + lx * arc, wz = az * (1 - arc * 0.75) + lz * arc
        let du2 = wx * o.Fx + wz * o.Fz, dv2 = wx * o.Rx + wz * o.Rz, K = pw * k * rag
        o.hd.vu += du2 * 330 * SC * K; o.hd.vv += dv2 * 400 * SC * K; o.hd.vy += (up != 0 ? 220 : arc != 0 ? -30 : 18) * SC * K   // the head travels a few centimetres, not a foot
        o.leanV -= pw * k * rag * (up != 0 ? 9 : 7 * (1 - arc * 0.55))                                   // snapped back by straight shots and uppercuts
        o.htwV += dv2 * K * (arc != 0 ? 9 : 3)                                                           // shoulders turn with a hook
        if rag > 1.6 && !blocked { o.kx += wx * pw * rag * 0.55; o.kz += wz * pw * rag * 0.55 }           // badly hurt: the punch moves his whole body
        o.lastBlow = Vec2(x: wx, y: wz)
    } else if d.zone == .body {
        tire(o, dmg * 1.7, dmg * 0.25); o.leanV += pw * 4; o.hd.vy -= 110 * SC * pw             // body shots take wind out for good
    } else { o.leanV += pw * 1.2 }                                                                       // leg kick: the knee gives and his weight sinks
    /* what the whole body takes: a head shot rocks the head and chest, a body shot folds the hips and shoves him back,
       a leg kick only sinks him. A man with a set guard gives less. */
    let A = pw * (blocked ? 25 : (d.zone == .leg ? 55 : d.zone == .body ? 190 : 140)) * SC * (o.blk > 0.45 ? 0.7 : 1)
    o.kx += dx * A; o.kz += dz * A
    if d.push != 0 { o.kx += ax * d.push * SC; o.kz += az * d.push * SC; a.kx -= ax * 60 * SC; a.kz -= az * 60 * SC }
    let tip = Vec3(x: z.x, y: z.y + 0.35, z: z.z)
    if !blocked {
        o.stun = max(o.stun, clamp(pw * 0.34 - 0.03, 0.05, 0.42) * max(0.3, 1 - 0.22 * (o.cc - 1)) * (a.stamina < 20 ? 0.45 : 1))     // light shots barely interrupt; a flurry can't stun-lock you
        if o.state == .strike && (exposed || pw > 0.8) { o.strike = nil; o.state = .idle; o.recover = max(o.recover, 0.25) }
    } else {
        o.blockT = 0.22; o.cWin = parry ? 0.8 : 0.4; o.stamina = max(0, o.stamina - d.st * (parry ? 0.1 : 0.9))
        // guard health: every blocked shot wears the arms down; heavy shots and kicks wear them faster
        if !parry {
            o.guardPts -= d.pw * 14 * (d.isFoot ? 1.3 : 1) * (1 + d.pierce); o.gHitT = 0
            if o.guardPts <= 0 {
                o.guardPts = 0; o.guardBrk = 1.6; o.cWin = 0; o.stun = max(o.stun, 0.4); o.leanV -= 3; o.hd.vu -= 120 * SC
                zoneDmg(o, d.zone, dmg * ZDMG[d.zone]! * 1.5)                                            // the shot that breaks the guard gets through
                popup(Vec3(x: z.x, y: z.y + 0.5, z: z.z), "GUARD BROKEN", "#ff8a7a"); comm.ev("guard", a, o); game.shake = max(game.shake, 6)
            }
        }
        if parry {
            a.recover = max(a.recover, 0.6); a.stun = max(a.stun, 0.3); a.kx -= ax * 90 * SC; a.kz -= az * 90 * SC; a.leanV -= 2
            o.stamina = min(100, o.stamina + 10); popup(Vec3(x: z.x, y: z.y + 0.5, z: z.z), "PARRY", "#7fe3a8"); comm.ev("parry", o, a); game.slow = 0.5
        }
    }
    o.flash = 0.12; o.hitT = 0.6
    rumble(blocked ? 0.25 : 0.35 + pw * 0.4, blocked ? 80 : 140 + pw * 80, o); if !blocked { rumble(0.15 + pw * 0.2, 70, a) }
    /* impact frames: heavier shots freeze the whole game for longer; a clean counter or the shot that rocks him freezes it longer still */
    let rocks = !blocked && d.zone == .head && rockBefore < 60 && o.rock >= 60
    let hs = blocked ? clamp(0.012 + pw * 0.012, 0.012, 0.028) : clamp(0.02 + pw * 0.055, 0.02, 0.115)
    game.hitstop = max(game.hitstop, min(hs * (rocks ? 1.5 : exposed ? 1.3 : 1), 0.18))
    game.shake = max(game.shake, pw * (blocked ? 3 : 9)); game.zoomK = max(game.zoomK, pw * (blocked ? 0.2 : 0.6))
    burst(pos, blocked, pw); sfx.hit(pw, blocked, d.zone, d.isFoot)
    if !blocked { a.rowN = (a.clk - a.rowT < 1.3) ? a.rowN + 1 : 1; a.rowT = a.clk } else { a.rowN = 0 }
    comm.hit(a, o, s.key, pw, blocked, a.rowN); if exposed && !blocked && pw > 0.7 { comm.ev("counter", a, o) }; game.energy = min(1, game.energy + 0.25)
    if blocked && !parry && o.guardBrk <= 0 { popup(tip, "BLOCKED", "#cfd8e2") }
    else if exposed { popup(tip, "COUNTER", "#f4c25b") }
    if d.zone == .head && rockBefore < 60 && o.rock >= 60 && o.rock < 100 {
        sfx.react("roar", 0.8); a.rd?.rocks += 1; comm.ev("rock", a, o)
        popup(Vec3(x: o.pose.head.x, y: o.pose.head.y + 0.55, z: o.pose.head.z), "ROCKED", "#ff8a7a")
    }
    /* flash knockout: a perfect heavy shot on a tired man or a man caught lunging can switch the lights off outright.
       Rare on purpose: about one in fifty clean power shots, more when he is gassed or wide open. */
    if !blocked && o.state != .down && d.zone != .leg && pw >= 1.02
        && Double.random(in: 0..<1) < clamp((pw - 1) * 0.026 + clamp((55 - o.stamina) / 55, 0, 1) * 0.014 + (exposed ? 0.02 : 0), 0, 0.06) {
        o.flashKO = true; knockDown(o, true, d.zone); return
    }
    if o.state != .down {
        let zn = o.hp[d.zone]
        if zn.cur <= 0 {
            let fin = zn.perm <= (d.zone == .head ? 30 : 20); knockDown(o, fin, d.zone)
            if !fin { o.hp[d.zone].cur = max(zn.perm * 0.5, 18) }                                        // emptied a bar: down, and out if the permanent damage is too deep
        } else if o.rock >= 100 && d.zone == .head { knockDown(o, false, .head) }
    }
}

/* cardio has two layers: stamina (temporary, refills) can never go above stamMax (permanent, only goes down) */
func tire(_ f: Fighter, _ temp: Double, _ perm: Double) {
    let cd = f.stats.cardio
    f.stamMax = max(18, f.stamMax - perm / cd)
    f.stamina = max(0, min(f.stamMax, f.stamina - temp / cd))
}
/* zone damage: each zone has a bar that refills (temporary damage) up to a ceiling that only goes down (permanent) */
func zoneDmg(_ o: Fighter, _ zone: Zone, _ amt: Double) {
    let was = o.hp[zone].cur
    o.hp[zone].perm = max(0, o.hp[zone].perm - amt * PERMF[zone]! * o.permMul)
    o.hp[zone].cur = max(0, min(o.hp[zone].perm, o.hp[zone].cur - amt)); o.hp[zone].t = 0
    let cur = o.hp[zone].cur
    if (zone == .leg || zone == .body) && o.opp != nil && ((was >= 50 && cur < 50) || (was >= 25 && cur < 25)) {   // a leg or body 'event': he is visibly compromised
        if zone == .leg { o.opp.fs.legEv += 1 } else { o.opp.fs.bodyEv += 1 }
    }
    o.health = o.hp.head.cur
}

/* ground and pound rules: which strikes are allowed from where, and how fast they can come. */
struct GnpRule { var cd: Double; var keys: Set<String>; var pw: Double }
let GNPR: [String: GnpRule] = [
    "half": GnpRule(cd: 1.25, keys: ["gnpL", "gnpR"], pw: 0.6),
    "side": GnpRule(cd: 1.0, keys: ["gnpL", "gnpR", "gnpE"], pw: 0.85),
    "mount": GnpRule(cd: 0.8, keys: ["gnpL", "gnpR", "gnpE"], pw: 1),
    "down": GnpRule(cd: 0.85, keys: ["gnpL", "gnpR", "gnpE"], pw: 0.9)]
func gnpRule(_ f: Fighter, _ key: String) -> GnpRule? {
    let pos: String? = (f.gpos == .top && GR != nil) ? GR!.pos : (f.opp.state == .down ? "down" : nil)
    guard let p = pos, let r = GNPR[p], r.keys.contains(key) else { return nil }
    return r
}
/* the bottom man is not helpless: covering takes most of it, a cover held as the shot comes in blocks it outright */
func groundHit(_ a: Fighter, _ o: Fighter, _ s: StrikeState, _ pos: Vec3, _ z: Vec3) {
    let d = s.def, sf = 0.42 + 0.58 * a.stamina / 100, cover = o.blockIn && o.stamina > 4, rule = gnpRule(a, s.key) ?? GnpRule(cd: 0, keys: [], pw: 0.8)
    let held = cover && o.gBlkT > 0.25 && Double.random(in: 0..<1) < 0.35 + 0.45 * o.stamina / 100                 // a cover that was already set: full block
    let posMul: Double = (o.gpos != nil && GR != nil) ? (POSMUL[GR!.pos] ?? 1) : 1
    let dmg = held ? 0 : d.pw * 9 * sf * a.stats.power / o.stats.chin * (cover ? 0.3 : 1) * rule.pw * posMul
    do { let C = d.st * 2; tire(a, C * (held ? 1.6 : 1), C * 0.12) }
    if !held { a.fs.lnd += 1; if s.key == "gnpE" { a.fs.sigL += 1 } }
    GR?.idle = 0
    zoneDmg(o, .head, dmg * 0.55); o.stamina = max(0, o.stamina - (cover ? 2.5 : 1.5))
    if game.t - o.unT > 3 { o.unN = 0 }; o.unT = game.t                                                          // unanswered strikes in a row (a 3-second pause resets it)
    if !cover { o.unN += 1 } else { o.unN = max(0, o.unN - 0.5) }
    let sc = dmg * (cover ? 0.5 : 1); a.score += sc; a.rscore += sc; o.rtaken += dmg; a.landed += 1; a.rlanded += 1; a.rd?.dmg += sc
    o.getup = min(o.getup + (cover ? 0.12 : 0.3), o.downT + 2.2)                                                  // every clean shot keeps him pinned a little longer
    o.hd.vy -= (cover ? 60 : 200) * SC * d.pw; o.hd.vu += (Double.random(in: 0..<1) - 0.5) * 300 * SC * d.pw; o.flash = 0.12; o.hitT = 0.6
    game.hitstop = max(game.hitstop, cover ? 0.012 : 0.03); game.shake = max(game.shake, cover ? 2 : 6)
    burst(pos, cover, d.pw); sfx.hit(d.pw, cover, .head, false); if !cover && Double.random(in: 0..<1) < 0.2 { comm.ev("gnp", a, o) }; game.energy = min(1, game.energy + 0.2)
    if held { popup(Vec3(x: z.x, y: z.y + 0.5, z: z.z), "BLOCKED", "#cfd8e2") }
    else if cover && Double.random(in: 0..<1) < 0.2 { popup(Vec3(x: z.x, y: z.y + 0.5, z: z.z), "COVERING", "#cfd8e2") }
    if let G = GR, o.gpos == .bot { G.cd[o.id] = min(G.cd[o.id] ?? 0, game.t) }                                  // every shot he throws opens a little space to escape
    a.lastGnpT = game.t; a.lastLandT = game.t
    refWatch(o, cover)
}
/* the referee: stops it on HEAD HEALTH and DEFENCE, never on a fixed count. */
func refWatch(_ o: Fighter, _ cover: Bool) {
    let h = o.hp.head.cur
    let def = cover || (GR?.att?.who === o) || game.t - o.lastAttT < 2 || game.t - o.lastThrowT < 1.5 || o.getting
    if h <= 0 { stoppage(o, o.hp.head.perm <= 30 ? "K.O." : "REF STOPS IT"); return }
    if h < 22 && !def && o.unN >= 4 { stoppage(o, "REF STOPS IT"); return }                        // hurt, not defending, eating shot after shot
    if h < 10 && o.unN >= 2.5 { stoppage(o, "REF STOPS IT"); return }                              // nothing left: covering is not enough any more
    if h < 30 && !def && o.unN >= 2 && REF.warnT < game.t - 2 { REF.warnT = game.t; popup(Vec3(x: o.x, y: 1.9, z: o.z), "DEFEND YOURSELF!", "#ffd166") }
}
func stoppage(_ f: Fighter, _ txt: String) {
    if f.final { return }
    f.final = true; f.tko = txt != "K.O."; f.getting = false; f.getup = 99
    popup(Vec3(x: f.x, y: 1.3, z: f.z), txt, "#ff6b5a"); sfx.thud(); comm.ev("ko", f.opp, f); sfx.react("roar", 1.3)
    setTimeout(700) { sfx.react("clapBig", 1) }
    game.slow = 0.35; game.shake = 12
}
func knockDown(_ f: Fighter, _ final: Bool, _ zone: Zone) {
    if f.cl != nil { clinchBreak(f, "kd") }
    f.shoot = nil; f.td = false
    f.fallT = 0; f.fallDelay = final ? 0.12 : 0.18
    f.fallDur = (final ? 0.5 : 0.56) * (zone == .body ? 1.2 : zone == .leg ? 0.85 : 1)   // a body shot folds him over, a leg shot drops him fast
    f.state = .down; f.strike = nil; f.downT = 0; f.kd += 1; f.rkd += 1; if f.opp != nil { f.opp.fs.kd += 1 }; f.final = final; f.getting = false; f.getT = 0; f.gpDmg = 0; f.tko = false
    f.getup = final ? 99 : clamp(2.1 + Double(f.kd) * 0.4 + (f.hp.head.cur < 25 ? 0.6 : 0), 2.1, 3.4); f.tko = final && (zone == .body || zone == .leg)
    f.rock = min(f.rock, 60); f.stun = 0; f.moveF = 0; f.moveS = 0; f.duckIn = 0; f.buffer = nil
    // fall backwards if there is room, otherwise pick the direction with the most open canvas (never into the fence)
    var cands: [(Double, Double)] = [(-1, 0), (-0.7, -0.7), (-0.7, 0.7), (0, -1), (0, 1), (0.7, -0.7), (0.7, 0.7)]
    /* the zone decides which way the body goes: a head shot sends him backwards, a body shot folds him forward over the
       shot, a leg shot drops him down and to the side of the leg that went. */
    let lb: Vec2? = zone == .body ? Vec2(x: f.Fx, y: f.Fz) : zone == .leg ? Vec2(x: -f.Rx, y: -f.Rz) : f.lastBlow
    if let lb = lb {
        func sc(_ c: (Double, Double)) -> Double { (f.Fx * c.0 + f.Rx * c.1) * lb.x + (f.Fz * c.0 + f.Rz * c.1) * lb.y }
        cands.sort { sc($0) > sc($1) }
    }
    var best = (0.0, 0.0), bestRoom = -1e9
    for c in cands {
        let dx = f.Fx * c.0 + f.Rx * c.1, dz = f.Fz * c.0 + f.Rz * c.1, room = ringRoom(f.x + dx * 2.1, f.z + dz * 2.1)
        let oc = (f.opp.x - f.x) * dx + (f.opp.z - f.z) * dz > 0.3 ? -0.6 : 0.0        // don't land on the other fighter
        if room + oc >= 0 { best = (dx, dz); break }
        if room + oc > bestRoom { bestRoom = room + oc; best = (dx, dz) }
    }
    f.fdx = best.0; f.fdz = best.1; f.fkx = f.fdz; f.fkz = -f.fdx          // rotation axis = horizontal perpendicular of the fall direction
    f.hd.vu -= 150 * SC                                                     // no slide is added on top: the body turns about the feet
    let label = final ? (f.flashKO ? "FLASH K.O." : f.tko ? "T.K.O." : "K.O.") : zone == .body ? "BODY SHOT DROPS HIM" : zone == .leg ? "THE LEG GIVES OUT" : "KNOCKDOWN"
    popup(Vec3(x: f.pose.head.x, y: f.pose.head.y + 0.65, z: f.pose.head.z), label, "#ff6b5a")
    comm.ev(final ? "ko" : "kd", f.opp, f)
    sfx.thud(); sfx.react("roar", final ? 1.3 : 1); if final { setTimeout(700) { sfx.react("clapBig", 1) } }
    game.shake = 14; game.hitstop = 0.14; game.zoomK = 1
    if final { game.slow = 0.35 }
}
/// How far a point is inside the cage padding (negative = outside).
func ringRoom(_ x: Double, _ z: Double) -> Double {
    var m = 1e9
    for k in 0..<8 { let a = Double(k) * .pi / 4; m = min(m, CAGE_A - 0.3 - (x * cos(a) + z * sin(a))) }
    return m
}
enum DodgeDir { case back, side(Double) }
@discardableResult
func doDodge(_ f: Fighter, _ dir: DodgeDir) -> Bool {
    if NET.on && NET.g { return false }       // online guests send the request to the host instead (handled by the net layer)
    if f.gpos != nil || f.dodgeCd > 0 || f.state != .idle || f.stun > 0 || f.stamina < 6 || game.state != "fight" { return false }
    switch dir {
    case .back:
        f.dodgeCd = 0.36; f.stamina -= 3; f.kx -= f.Fx * 3.4; f.kz -= f.Fz * 3.4; f.leanV -= 9; return true     // sway back: lean away and hop out of range
    case .side(let d):
        f.slip.dir = d; f.slip.t = 0; f.slip.dur = d != 0 ? 0.36 : 0.44; f.dodgeCd = 0.4; tire(f, 3.5, 0.12)
        if d != 0 { f.kx += f.Rx * d * 2.6; f.kz += f.Rz * d * 2.6 }                                            // a real step off the line, not a lean
        return true
    }
}

func clampRing(_ f: Fighter) {
    for k in 0..<8 {
        let a = Double(k) * .pi / 4, nx = cos(a), nz = sin(a), over = f.x * nx + f.z * nz - RLIM
        if over > 0 {
            f.x -= nx * over; f.z -= nz * over
            let vn = f.vx * nx + f.vz * nz; if vn > 0 { f.vx -= nx * vn; f.vz -= nz * vn }
            let kn = f.kx * nx + f.kz * nz; if kn > 0 { f.kx -= nx * kn; f.kz -= nz * kn }
        }
    }
}
func separate(_ a: Fighter, _ b: Fighter) {
    if GR != nil && (a.gpos != nil || b.gpos != nil) { return }
    if a.state == .down || b.state == .down { clampRing(a); clampRing(b); return }
    for _ in 0..<3 {
        let dx = b.x - a.x, dz = b.z - a.z, d = max(hyp(dx, dz), 1e-4)
        let ms = (a.cl != nil && b.cl != nil) ? 0.6 : (a.state == .shoot || b.state == .shoot) ? 0.78 : MIN_SEP
        if d < ms { let p = (ms - d) / 2, nx = dx / d, nz = dz / d; a.x -= nx * p; a.z -= nz * p; b.x += nx * p; b.z += nz * p }
        clampRing(a); clampRing(b)
    }
}

func stepFighter(_ f: Fighter, _ dt: Double, _ t: Double) {
    let o = f.opp!
    f.clk += dt
    if f.strike == nil && f.lastImp > f.clk { f.lastImp = f.clk }
    if (f.state != .down || f.getting) && game.state != "decisionScene" && game.state != "koScene" {
        let tp = o.fall > 0.05 ? downPt(o, 1.05) : Vec3(x: o.x, y: 0, z: o.z), ty = atan2(tp.z - f.z, tp.x - f.x)
        f.yaw += angdiff(ty, f.yaw) * (1 - exp(-dt * (f.state == .strike ? 6 : 10)))
    }
    faceFrame(f)
    f.recover = max(0, f.recover - dt); f.stun = max(0, f.stun - dt); f.ccT = max(0, f.ccT - dt); f.hitT = max(0, f.hitT - dt); f.cWin = max(0, f.cWin - dt)
    f.blockT = max(0, f.blockT - dt); f.flash = max(0, f.flash - dt); f.dodgeCd = max(0, f.dodgeCd - dt); f.slip.t += dt
    if var b = f.buffer { b.t -= dt; f.buffer = b.t <= 0 ? nil : b }
    for z in [Zone.head, .body, .leg] {
        f.hp[z].t += dt
        if f.hp[z].t > 2.2 && f.hp[z].cur < f.hp[z].perm { f.hp[z].cur = min(f.hp[z].perm, f.hp[z].cur + dt * (f.state == .down ? 1 : 2.2)) }   // temporary damage recovers
    }
    f.health = f.hp.head.cur
    f.rock = max(0, f.rock - dt * (f.state == .down ? 0 : 2.4 + f.wob * 2.2))     // clears faster once he gets on his bike
    f.wob = lerp(f.wob, clamp((f.rock - 45) / 35, 0, 1), 1 - exp(-dt * 4))
    if f.wob > 0.3 && !f.wobOn { f.wobOn = true; if game.state == "fight" { o.fs.wob += 1 } } else if f.wob < 0.15 { f.wobOn = false }
    if f.state == .down {
        f.downT += dt; f.vx = 0; f.vz = 0; f.moveF = 0; f.moveS = 0
        if !f.final {
            if f.downT >= f.getup && !(o.gnp > 0.5 && o.state == .strike) { f.getting = true }
            else if f.fall >= 0.98 && f.downT > 1.2 && !o.gnpOn && o.gnp < 0.2 && hyp(o.x - f.x, o.z - f.z) > 2.2 { f.downT += dt * 0.5 }     // he is being left alone: up a bit sooner
        }
        if f.getting {
            f.getT += dt; f.fall = max(0, 1 - eIO(clamp(f.getT / 1.5, 0, 1)))
            if f.getT >= 1.5 {
                f.fall = 0; f.getT = 0; f.state = .idle; f.getting = false
                if f.td { f.td = false; f.esc = 0; f.stun = 0.12; f.gv = 1; f.opp.gnpOn = false }
                else { f.stun = 0.5; f.rock = max(30, f.rock * 0.6); f.gv = 1 }
                if Double.random(in: 0..<1) < 0.6 { comm.ev("getup", f, f.opp) }
            }   // up in about a second and a half: the hips come first, then the stand
        } else {
            f.fallT += dt; let u = clamp((f.fallT - f.fallDelay) / f.fallDur, 0, 1); f.fall = max(f.fall, u * u * (1.3 - 0.3 * u))   // slow at first, then gravity takes over
        }
        // keep the whole body (not just the feet) inside the fence while lying down
        let ext = 1.85 * sin(min(f.fall * 1.5, 1.5)), hx = f.x + f.fdx * ext, hz = f.z + f.fdz * ext
        for k in 0..<8 {
            let a = Double(k) * .pi / 4, nx = cos(a), nz = sin(a), over = hx * nx + hz * nz - (CAGE_A - 0.3)
            if over > 0 { let m = min(over, dt * 3); f.x -= nx * m; f.z -= nz * m }
        }
    } else {
        var sp = 1.72 * f.stats.speed.squareRoot() * (0.6 + 0.4 * f.stamina / 100) * (1 - clamp((100 - f.hp.leg.cur) / 170, 0, 0.45))
        if f.state == .strike { sp *= 0.55 }
        if f.state == .shoot { sp *= 1.35 }
        if f.stun > 0 { sp *= 0.15 }
        if f.duck > 0.4 { sp *= 0.55 }
        if f.blk > 0.5 { sp *= 0.5 }
        var mf = f.moveF + f.wob * sin(t * 2.7 + f.ph) * 0.5, ms = f.moveS + f.wob * cos(t * 2.3 + f.ph) * 0.7
        let ml = hyp(mf, ms); if ml > 1 { mf /= ml; ms /= ml }
        let tf = mf * (mf < 0 ? 0.85 : 1) * sp, ts = ms * 0.9 * sp
        var wvx = f.Fx * tf + f.Rx * ts, wvz = f.Fz * tf + f.Rz * ts, gnpTarget = 0.0
        if f.gnpOn && o.state == .down && !o.getting && !o.final {
            // walk to the downed fighter's head and drop into top position beside it
            let hp = downPt(o, 1.62), px = -o.fdz, pz = o.fdx
            let sd: Double = ringRoom(hp.x + px * 0.6, hp.z + pz * 0.6) >= ringRoom(hp.x - px * 0.6, hp.z - pz * 0.6) ? 1 : -1
            let tx = hp.x + px * sd * 0.55 - o.fdx * 0.1, tz = hp.z + pz * sd * 0.55 - o.fdz * 0.1, ex = tx - f.x, ez = tz - f.z, el = hyp(ex, ez)
            if el > 0.08 { let v = min(2.4, el * 6); wvx = ex / el * v; wvz = ez / el * v } else { wvx = 0; wvz = 0 }
            gnpTarget = el < 0.35 ? 1 : 0
        } else { f.gnpOn = false }
        f.gnp += (gnpTarget - f.gnp) * (1 - exp(-dt * 7))
        f.vx = lerp(f.vx, wvx, 1 - exp(-dt * 15)); f.vz = lerp(f.vz, wvz, 1 - exp(-dt * 15))
        f.walk += hyp(f.vx, f.vz) / SC * dt * 0.06
        let act = abs(f.moveF) + abs(f.moveS)
        // recovery: an empty bar comes back in about 6 seconds standing still, about 8 moving around, slower behind a held guard
        var regen: Double = (f.state == .idle && f.recover <= 0 && act < 0.3 && f.duckIn < 0.5 && !f.blockIn) ? 20 : f.blockIn ? 8 : act > 0.3 ? 15 : 12
        let sinceT = game.t - f.lastThrowT; regen *= sinceT < 0.7 ? 0 : sinceT < 1.3 ? (sinceT - 0.7) / 0.6 : 1      // no recovery while you keep throwing
        let cd = f.stats.cardio; regen *= cd.squareRoot() * (0.5 + 0.5 * f.hp.body.cur / 100)                          // a battered body refills stamina slower
        f.stamina = clamp(f.stamina + (regen - (act * 0.4 + f.duckIn * 1.2) / cd) * dt, 0, f.stamMax)               // the temporary bar only refills up to the permanent one
    }
    f.x += (f.vx + f.kx) * dt; f.z += (f.vz + f.kz) * dt
    /* how fast a sliding body stops: a man with his feet set kills the slide at once, a hurt or winded one skates,
       a man on the floor keeps going, and a man in the air has nothing to push against. */
    let fr: Double = f.state == .down ? (f.fall < 0.97 ? 24 : 4.5) : f.hop > 0.02 ? 2.6 : (f.stun > 0 || f.wob > 0.5 || f.recover > 0.25) ? 3.4 : (f.blk > 0.45 || f.duck > 0.4) ? 9 : 6
    let kdv = exp(-dt * fr); f.kx *= kdv; f.kz *= kdv
    let dIn: Double = (f.state == .down) ? 0 : ((f.duckIn != 0 || (f.slip.dir == 0 && f.slip.t < f.slip.dur) || f.state == .shoot || f.sprT > 0) ? 1 : 0)
    f.duck += (dIn - f.duck) * (1 - exp(-dt * 13))
    // guard recovers when you stop eating shots on it; a broken guard comes back after a moment
    f.gHitT += dt
    if f.guardBrk > 0 { f.guardBrk -= dt; if f.guardBrk <= 0 { f.guardPts = 35 } }
    else if f.gHitT > 0.6 { f.guardPts = min(100, f.guardPts + dt * (f.blk > 0.5 ? 4 : 12)) }
    f.lowBlk += (((f.lowIn && f.state == .idle && f.stun <= 0) ? 1 : 0) - f.lowBlk) * (1 - exp(-dt * 16))
    f.gBlkT = f.blockIn ? f.gBlkT + dt : 0                                       // how long the cover has been set (a set cover blocks ground strikes)
    let wantBlk: Double = (f.blockIn && !f.lowIn && ((f.state == .idle && f.stun <= 0.14 && f.stamina > 3 && f.guardBrk <= 0) || f.state == .down)) ? 1 : 0
    if wantBlk != 0 && f.blk < 0.3 { f.blkAge = 0 }
    f.blkAge += dt
    f.blk += (wantBlk - f.blk) * (1 - exp(-dt * 18))
    let gt: Double = f.state == .down ? (f.blockIn ? 1 : 0) : f.stun > 0 ? 0.15 : f.state == .strike ? 0.5 : f.recover > 0.2 ? 0.55 : f.wob > 0.5 ? 0.3 : f.stamina < 3 ? 0.4 : 1
    f.gv = lerp(f.gv, gt, 1 - exp(-dt * 12))
    if f.wob > 0.25 { f.hd.vv += sin(t * 4.1 + f.ph) * f.wob * 0.9 * dt * 60 * SC * 6; f.hd.vy += cos(t * 3.3) * f.wob * 0.5 * dt * 60 * SC * 6 }   // head lolls when he is out on his feet
    let hk = 150 - 60 * f.wob, hd2 = 2 * hk.squareRoot() * (0.82 - 0.25 * f.wob)          // softer, near-critically damped neck
    f.hd.vu += (-f.hd.u * hk - f.hd.vu * hd2) * dt; f.hd.vv += (-f.hd.v * hk - f.hd.vv * hd2) * dt; f.hd.vy += (-f.hd.y * hk - f.hd.vy * hd2) * dt
    f.hd.u = clamp(f.hd.u + f.hd.vu * dt, -0.2, 0.2); f.hd.v = clamp(f.hd.v + f.hd.vv * dt, -0.2, 0.2); f.hd.y = clamp(f.hd.y + f.hd.vy * dt, -0.14, 0.11)
    f.htwV += (-f.htw * 110 - f.htwV * 15) * dt; f.htw = clamp(f.htw + f.htwV * dt, -0.9, 0.9)
    var lt = 0.08
    if let s = f.strike { let d = s.def; lt = s.phase == .wind ? 0.08 - d.lean * 0.5 : s.phase == .ret ? 0.08 : 0.08 + d.lean * 2 }   // the chest drives over the front foot on the way out, and rocks back on the return
    f.leanT = lt; f.leanV += ((f.leanT - f.leanA) * 110 - f.leanV * 13) * dt; f.leanA = clamp(f.leanA + f.leanV * dt, -0.7, 0.8)
}
/* footwork: feet stay planted on the canvas and step (one at a time, with a little lift) when the body has moved too far from them */
func plantFeet(_ f: Fighter, _ dt: Double) {
    let R = f.pose.rest, sp = hyp(f.vx + f.kx, f.vz + f.kz)
    if f.ft == nil || f.state == .down || f.fall > 0 || f.spin != 0 || f.gnp > 0.4 {
        f.ft = Feet(L: FootStep(x: R.FL.x, z: R.FL.z, fx: R.FL.x, fz: R.FL.z, tx: 0, tz: 0, t: 1), R: FootStep(x: R.FR.x, z: R.FR.z, fx: R.FR.x, fz: R.FR.z, tx: 0, tz: 0, t: 1))
        return
    }
    var ft = f.ft!
    let dur = sp > 1.2 ? 0.13 : 0.17
    let stepping = ft.L.t < 1 || ft.R.t < 1
    if !stepping {
        var best = -1, be = sp > 0.6 ? 0.06 : 0.13
        let eL = hyp(ft.L.x - R.FL.x, ft.L.z - R.FL.z); if eL > be { be = eL; best = 0 }
        let eR = hyp(ft.R.x - R.FR.x, ft.R.z - R.FR.z); if eR > be { be = eR; best = 1 }
        let lead = 0.09
        if best == 0 { ft.L.fx = ft.L.x; ft.L.fz = ft.L.z; ft.L.tx = R.FL.x + (f.vx + f.kx) * lead; ft.L.tz = R.FL.z + (f.vz + f.kz) * lead; ft.L.t = 0 }
        if best == 1 { ft.R.fx = ft.R.x; ft.R.fz = ft.R.z; ft.R.tx = R.FR.x + (f.vx + f.kx) * lead; ft.R.tz = R.FR.z + (f.vz + f.kz) * lead; ft.R.t = 0 }
    }
    func advance(_ s: inout FootStep) -> Double {
        var y = 0.0
        if s.t < 1 { s.t = min(1, s.t + dt / dur); let e = eIO(s.t); s.x = lerp(s.fx, s.tx, e); s.z = lerp(s.fz, s.tz, e); y = sin(.pi * s.t) * (0.05 + min(sp, 2) * 0.02) }
        return y
    }
    let yL = advance(&ft.L), yR = advance(&ft.R)
    f.pose.rest.FL = Vec3(x: ft.L.x, y: f.lowBlk > 0.02 ? max(yL, 0.3 * f.lowBlk) : yL, z: ft.L.z)
    f.pose.rest.FR = Vec3(x: ft.R.x, y: yR, z: ft.R.z)
    f.ft = ft
    if f.hop > 0.01 { let lift = f.hop * 0.85; f.pose.rest.FL.y = max(f.pose.rest.FL.y, lift); f.pose.rest.FR.y = max(f.pose.rest.FR.y, lift) }   // in the air: the feet come off the canvas with the hips
}
func computeLimbs(_ f: Fighter) {
    let r = f.pose.rest
    f.limbs = Limbs(L: r.L, R: r.R, FL: r.FL, FR: r.FR)
    if let s = f.strike { f.limbs[s.def.limb] = strikePos(f) }
}
func simulate(_ dt: Double, _ t: Double, _ active: Bool) {
    let fs = [P!, E!]
    grapplePre(dt)
    for f in fs { stepFighter(f, dt, t) }
    separate(P, E)
    grapplePost(dt)
    for f in fs {
        faceFrame(f); f.phi = twistOf(f) + f.htw; f.hop = hopOf(f); let sp = spinOf(f); f.spin = sp
        if sp != 0 { f.yaw += sp; faceFrame(f) }                    // the body turns; the strike itself is still aimed from the real facing
        f.pose = basePose(f, t); f.pose.F = Vec2(x: f.Fx, y: f.Fz); f.pose.R = Vec2(x: f.Rx, y: f.Rz)
        if sp != 0 { f.yaw -= sp; faceFrame(f) }
    }
    groundPose()
    if active && VS == nil && !isTutorialMatch() { aiThink(E, dt, t) }
    for f in fs {
        if f.state == .strike, let s = f.strike,
           (f.blockIn || f.duckIn != 0 || (isHuman(f) && abs(f.moveS) + abs(f.moveF) > 0.7 && f.buffer == nil && qCount(f) == 0)),
           (s.phase == .ret || s.phase == .hold) {
            f.strike = nil; f.state = .idle; f.recover = 0; f.buffer = nil; if isHuman(f) { qClear(f) }       // walking only cancels the tail when no combo is queued
        }
        if let b = f.buffer, f.state == .strike, let s = f.strike, s.phase == .ret, (s.hit || isHuman(f)), gapLeft(f, b.key) <= 0 {
            let k = (s.t - s.dw - s.de - s.def.hold) / (s.def.ret * s.tm)
            if k > 0.3 { f.strike = nil; f.state = .idle; f.recover = 0 }
        }
        if let b = f.buffer, f.state == .idle, f.recover <= 0, f.stun <= 0, startStrike(f, b.key) { f.buffer = nil }
    }
    for f in fs { plantFeet(f, dt) }
    for f in fs { updateStrike(f, dt) }
    for f in fs { computeLimbs(f) }
}
