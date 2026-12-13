import Foundation

// Port of "rig: the same joint solver the 3D version used (IK arms and legs, knockdown rotation)".

let ARM1 = 0.43, ARM2 = 0.37, LEG1 = 0.44, LEG2 = 0.44      // arms a touch longer so the reach you see matches the reach you get

/// Joints, in the same order as `JN`.
enum Jt: Int, CaseIterable { case hipC, hipL, hipR, kneeL, kneeR, ankL, ankR, chest, shL, shR, elL, elR, hndL, hndR, neck, head, wrL, wrR }

final class Rig {
    var j = [Vec3](repeating: Vec3(x: 0, y: 0, z: 0), count: 18)
    var fx = 0.0, fz = 0.0
    var rot = 0.0, kx = 0.0, kz = 0.0
    subscript(_ k: Jt) -> Vec3 {
        get { j[k.rawValue] }
        set { j[k.rawValue] = newValue }
    }
    /// Joint by the web game's name ('hipC', 'shL', 'elR'...).
    subscript(name name: String) -> Vec3 {
        get { j[Rig.index(name)] }
        set { j[Rig.index(name)] = newValue }
    }
    static let indexByName: [String: Int] = { var d: [String: Int] = [:]; for (i, n) in JN.enumerated() { d[n] = i }; return d }()
    static func index(_ n: String) -> Int { indexByName[n]! }
}
let RG = [Rig(), Rig()]

/// The joint position of a fighter's rig by name (the ground code reads the standing pose when a takedown starts).
func rigJoint(_ f: Fighter, _ joint: String) -> Vec3? {
    guard f === P || f === E else { return nil }
    let g = RG[f === P ? 0 : 1]
    return g[name: joint]
}

struct IKResult { var e: Vec3; var w: Vec3 }
func ik3(_ S: Vec3, _ T: Vec3, _ l1: Double, _ l2: Double, _ pole: Vec3) -> IKResult {
    let dx = T.x - S.x, dy = T.y - S.y, dz = T.z - S.z
    let dd0 = (dx * dx + dy * dy + dz * dz).squareRoot(), dd = dd0 == 0 ? 1e-6 : dd0
    let ux = dx / dd, uy = dy / dd, uz = dz / dd, d = clamp(dd, abs(l1 - l2) + 1e-3, l1 + l2 - 1e-3)
    let a = (l1 * l1 - l2 * l2 + d * d) / (2 * d), h = max(0, l1 * l1 - a * a).squareRoot()
    let pd = pole.x * ux + pole.y * uy + pole.z * uz
    var px = pole.x - ux * pd, py = pole.y - uy * pd, pz = pole.z - uz * pd
    var pl = (px * px + py * py + pz * pz).squareRoot()
    if pl < 1e-5 { px = 0; py = 0; pz = 1; pl = 1 }
    px /= pl; py /= pl; pz /= pl
    return IKResult(e: Vec3(x: S.x + ux * a + px * h, y: S.y + uy * a + py * h, z: S.z + uz * a + pz * h),
                    w: Vec3(x: S.x + ux * d, y: S.y + uy * d, z: S.z + uz * d))
}
@inline(__always) func lerp3(_ a: Vec3, _ b: Vec3, _ t: Double) -> Vec3 { Vec3(x: lerp(a.x, b.x, t), y: lerp(a.y, b.y, t), z: lerp(a.z, b.z, t)) }

/// How much of the guard elbow this arm still holds: full in the guard, gone once the strike is out, back as the hand returns.
func guardW(_ hs: StrikeState?, _ limb: Limb) -> Double {
    guard let hs = hs, hs.def.limb == limb else { return 1 }
    let t = hs.t, tA = hs.dw + hs.de * 0.4, tB = hs.dw + hs.de + hs.def.hold, dr = hs.def.ret * hs.tm
    let k = t < tA ? eIO(clamp(t / tA, 0, 1)) : t < tB ? 1 : 1 - eIO(clamp((t - tB) / dr, 0, 1))
    return 1 - clamp(k, 0, 1)
}

func buildFighter(_ f: Fighter, _ g: Rig, _ idx: Int) {
    let p = f.pose, L = f.limbs, Rc = p.Rc
    let phiH = REST_PHI + (f.phi - REST_PHI) * 0.45, ch = cos(phiH), sh = sin(phiH)
    let FF = p.F, RR = p.R, Rhx = RR.x * ch - FF.x * sh, Rhz = RR.y * ch - FF.y * sh
    g[.hipC] = p.hip; g[.chest] = Vec3(x: p.sh.x, y: p.sh.y - 0.03, z: p.sh.z)
    let sq = p.rest.sq, dS = 0.2 + sq * 0.9, dH = 0.1       // lead (left) side is -R, rear (right) side is +R
    let chest = g[.chest], hipC = g[.hipC]
    g[.shL] = Vec3(x: chest.x - Rc.x * dS, y: chest.y + sq, z: chest.z - Rc.y * dS)
    g[.shR] = Vec3(x: chest.x + Rc.x * dS, y: chest.y + sq, z: chest.z + Rc.y * dS)
    g[.hipL] = Vec3(x: hipC.x - Rhx * dH, y: hipC.y, z: hipC.z - Rhz * dH)
    g[.hipR] = Vec3(x: hipC.x + Rhx * dH, y: hipC.y, z: hipC.z + Rhz * dH)
    g[.head] = Vec3(x: p.head.x, y: p.head.y - 0.09, z: p.head.z)
    g.fx = Rhz; g.fz = -Rhx                                  // body forward before any fall rotation = cross(up, hip line)
    let hs = f.strike
    for i in 0..<2 {
        let lead = i == 0
        let S = lead ? g[.shL] : g[.shR], tgt = lead ? L.L : L.R, sg: Double = lead ? -1 : 1
        let hkW: Double = {
            guard let hs = hs, ["hook", "hookR", "bhookL", "bhookR"].contains(hs.key), hs.def.limb == (lead ? .L : .R) else { return 0 }
            return hs.t < hs.dw ? eOut(clamp(hs.t / hs.dw, 0, 1)) : hs.t < hs.dw + hs.de ? 1 - eIn(clamp((hs.t - hs.dw) / hs.de, 0, 1)) : 0
        }()
        /* on a straight punch the arm goes all the way to the hand target, so the elbow locks out at full stretch;
           the other arm keeps the 9 cm that stops it reaching past its own glove. */
        let strt = hs != nil && hs!.def.straight && hs!.def.limb == (lead ? .L : .R) && hs!.phase != .wind && hs!.phase != .ret
        let dx = tgt.x - S.x, dy = tgt.y - S.y, dz = tgt.z - S.z
        let dl0 = (dx * dx + dy * dy + dz * dz).squareRoot(), dl = dl0 == 0 ? 1e-5 : dl0
        let k = max(0.05, min(dl - (strt ? 0 : 0.09), ARM1 + ARM2 - 0.01)) / dl
        let bend = 1 - clamp(dl / (ARM1 + ARM2), 0, 1), ow = lerp(0.12 + 0.18 * bend, 1, hkW)     // the elbow points down and in, not out to the side
        let r = ik3(S, Vec3(x: S.x + dx * k, y: S.y + dy * k, z: S.z + dz * k), ARM1, ARM2, Vec3(x: Rc.x * sg * ow, y: lerp(-1, 0.35, hkW), z: Rc.y * sg * ow))
        var el = r.e, wr = r.w
        if let gEl = lead ? p.rest.elL : p.rest.elR {                               // guard elbow, blended out while this arm strikes
            let gw = guardW(hs, lead ? .L : .R)
            if gw > 0.001 { el = lerp3(el, gEl, gw) }
        }
        if let hs = hs, ((hs.key == "elbow" || hs.key == "gnpE") && !lead) || (hs.key == "elbowL" && lead) {
            // elbow: the strike point is the elbow itself, the forearm folds back across the chin
            let t = hs.t, dh = hs.dw + hs.de + hs.def.hold
            let w = t < hs.dw ? eOut(clamp(t / hs.dw, 0, 1)) : t < dh ? 1 : 1 - eIO(clamp((t - dh) / (hs.def.ret * hs.tm), 0, 1))
            var ux = tgt.x - S.x, uy = tgt.y - S.y, uz = tgt.z - S.z
            let ul0 = (ux * ux + uy * uy + uz * uz).squareRoot(), ul = ul0 == 0 ? 1 : ul0
            ux /= ul; uy /= ul; uz /= ul
            let hd = g[.head]
            let Ex = S.x + ux * ARM1, Ey = S.y + uy * ARM1, Ez = S.z + uz * ARM1, cx = hd.x - Rc.x * 0.06, cy = hd.y - 0.14, cz = hd.z - Rc.y * 0.06
            let vx = cx - Ex, vy = cy - Ey, vz = cz - Ez
            let vl0 = (vx * vx + vy * vy + vz * vz).squareRoot(), vl = vl0 == 0 ? 1 : vl0
            el = Vec3(x: lerp(el.x, Ex, w), y: lerp(el.y, Ey, w), z: lerp(el.z, Ez, w))
            wr = Vec3(x: lerp(wr.x, Ex + vx / vl * ARM2, w), y: lerp(wr.y, Ey + vy / vl * ARM2, w), z: lerp(wr.z, Ez + vz / vl * ARM2, w))
        }
        let ex = wr.x - el.x, ey = wr.y - el.y, ez = wr.z - el.z, el_ = max((ex * ex + ey * ey + ez * ez).squareRoot(), 1e-9)
        if lead { g[.elL] = el; g[.wrL] = wr; g[.hndL] = Vec3(x: wr.x + ex / el_ * 0.09, y: wr.y + ey / el_ * 0.09, z: wr.z + ez / el_ * 0.09) }
        else { g[.elR] = el; g[.wrR] = wr; g[.hndR] = Vec3(x: wr.x + ex / el_ * 0.09, y: wr.y + ey / el_ * 0.09, z: wr.z + ez / el_ * 0.09) }
    }
    for i in 0..<2 {
        let lead = i == 0
        var Hp = lead ? g[.hipL] : g[.hipR]
        let ft = lead ? L.FL : L.FR, sg: Double = lead ? -1 : 1
        if let hs = hs, hs.def.limb == (lead ? .FL : .FR) {
            // kicks: the pelvis turns over and lifts, carrying the hip joint toward the target so the leg can reach
            let dx = ft.x - Hp.x, dy = ft.y + 0.085 - Hp.y, dz = ft.z - Hp.z
            let dl0 = (dx * dx + dy * dy + dz * dz).squareRoot(), dl = dl0 == 0 ? 1 : dl0, ex = min(0.32, max(0, dl - (LEG1 + LEG2 - 0.03)))
            if ex > 0 { Hp = Vec3(x: Hp.x + dx / dl * ex, y: Hp.y + dy / dl * ex, z: Hp.z + dz / dl * ex); if lead { g[.hipL] = Hp } else { g[.hipR] = Hp } }
        }
        let r = ik3(Hp, Vec3(x: ft.x, y: ft.y + 0.085, z: ft.z), LEG1, LEG2, Vec3(x: FF.x + RR.x * sg * 0.15, y: 0.5, z: FF.y + RR.y * sg * 0.15))
        var kn = r.e, an = r.w
        if let hs = hs, (hs.key.hasPrefix("knee") || hs.key.hasPrefix("fknee")), (hs.def.limb == .FL) == lead {
            let t = hs.t, dh = hs.dw + hs.de + hs.def.hold
            let w = t < hs.dw ? eOut(clamp(t / hs.dw, 0, 1)) : t < dh ? 1 : 1 - eIO(clamp((t - dh) / (hs.def.ret * hs.tm), 0, 1))
            let ux = ft.x - Hp.x, uy = ft.y - Hp.y, uz = ft.z - Hp.z
            let ul0 = (ux * ux + uy * uy + uz * uz).squareRoot(), ul = ul0 == 0 ? 1 : ul0
            let Kx = Hp.x + ux / ul * LEG1, Ky = Hp.y + uy / ul * LEG1, Kz = Hp.z + uz / ul * LEG1                 // knee drives into the target
            let Ax = Kx - FF.x * 0.18, Ay = max(0.08, Ky - LEG2 * 0.95), Az = Kz - FF.y * 0.18                       // shin hangs down and back
            kn = Vec3(x: lerp(kn.x, Kx, w), y: lerp(kn.y, Ky, w), z: lerp(kn.z, Kz, w)); an = Vec3(x: lerp(an.x, Ax, w), y: lerp(an.y, Ay, w), z: lerp(an.z, Az, w))
        }
        if lead { g[.kneeL] = kn; g[.ankL] = an } else { g[.kneeR] = kn; g[.ankR] = an }
    }
    let c = g[.chest], hd = g[.head]
    g[.neck] = Vec3(x: c.x + (hd.x - c.x) * 0.18, y: c.y + (hd.y - c.y) * 0.18, z: c.z + (hd.z - c.z) * 0.18)
    // on the mat: the body comes from the ground position (blended in and out); a striking arm still reaches its target
    if let J = f.gjCur, f.gpBlend > 0.001 {
        let k = f.gpBlend
        var sl: String? = nil
        if let hs = hs, isGnp(hs.key) { sl = hs.def.limb == .L ? "L" : "R" }
        for n in JN {
            if let sl = sl, n == "el" + sl || n == "wr" + sl || n == "hnd" + sl { continue }
            let q = g[name: n], t = J[n]!
            g[name: n] = Vec3(x: q.x + (t.x - q.x) * k, y: q.y + (t.y - q.y) * k, z: q.z + (t.z - q.z) * k)
        }
        if let sl = sl {
            let S = g[name: "sh" + sl], T = sl == "L" ? L.L : L.R
            let r = ik3(S, T, ARM1, ARM2, Vec3(x: 0, y: 1, z: 0))
            g[name: "el" + sl] = r.e; g[name: "wr" + sl] = r.w
            let wr = r.w, el = r.e, ex = wr.x - el.x, ey = wr.y - el.y, ez = wr.z - el.z, l = max((ex * ex + ey * ey + ez * ez).squareRoot(), 1e-9)
            g[name: "hnd" + sl] = Vec3(x: wr.x + ex / l * 0.09, y: wr.y + ey / l * 0.09, z: wr.z + ez / l * 0.09)
        }
        g.rot = 0; return
    }
    if f.armOv != nil && (game.state == "decisionScene" || game.state == "koScene") { applyArmOv(f, g) }
    /* fall: not a cardboard cut-out any more. The body goes limp before it goes down:
       knees buckle and the hips drop first; legs rotate about the feet, the upper body folds back about the hips;
       arms go limp and trail; a full knockout throws the lead arm up (the 'fencing response'); the head lags and bounces. */
    if f.fall > 0.001 || (f.state == .down && f.fallT < f.fallDelay + 0.05) { fallPose(f, g) } else { g.rot = 0 }
}
/// Rotates a point about the axis through (px,py,pz) with horizontal direction (kx,kz), by th radians.
func rotAbout(_ q: inout Vec3, _ px: Double, _ py: Double, _ pz: Double, _ kx: Double, _ kz: Double, _ th: Double) {
    let cs = cos(th), sn = sin(th), vx = q.x - px, vy = q.y - py, vz = q.z - pz, kv = kx * vx + kz * vz
    q.x = px + vx * cs - kz * vy * sn + kx * kv * (1 - cs)
    q.y = py + vy * cs + (kz * vx - kx * vz) * sn
    q.z = pz + vz * cs + kx * vy * sn + kz * kv * (1 - cs)
}
let UPPER: [Jt] = [.chest, .shL, .shR, .elL, .elR, .wrL, .wrR, .hndL, .hndR, .neck, .head]

func fallPose(_ f: Fighter, _ g: Rig) {
    let u = clamp(f.fall, 0, 1), t = f.fallT, ko = f.final && !f.getting, kx = f.fkx, kz = f.fkz, px = f.x, pz = f.z
    let Fx = -f.fdx, Fz = -f.fdz                                          // the body's front, away from the way he is falling
    let limp = clamp(t * 4, 0, 1) * (f.getting ? min(1, u * 2) : 1), early = clamp(t / max(0.05, f.fallDelay), 0, 1)
    // 1. limp arms: hands drop and drift outward; on a knockout the lead arm locks up and out in front of him
    for sd in ["L", "R"] {
        let S = g[name: "sh" + sd], out: Double = sd == "L" ? -1 : 1, Rx = -Fz * out, Rz = Fx * out, fence = ko && sd == "L"
        let H = fence ? Vec3(x: S.x + Fx * 0.6, y: S.y + 0.12, z: S.z + Fz * 0.6) : Vec3(x: S.x + Rx * 0.16 + Fx * 0.06, y: S.y - 0.5, z: S.z + Rz * 0.16 + Fz * 0.06)
        var hn = g[name: "hnd" + sd]
        let k = limp * (fence ? min(1, u * 1.6) : 1)
        hn = Vec3(x: hn.x + (H.x - hn.x) * k, y: hn.y + (H.y - hn.y) * k, z: hn.z + (H.z - hn.z) * k)
        g[name: "hnd" + sd] = hn
        let r = ik3(S, hn, ARM1, ARM2 + 0.07, Vec3(x: Rx, y: fence ? -0.3 : -1, z: Rz))
        g[name: "el" + sd] = r.e; g[name: "wr" + sd] = r.w
    }
    // 2. legs give: the hips (and everything above) sink, the knees bend forward
    let flat = u > 0.72 ? min(1, (u - 0.72) / 0.28) : 0, crumple = (ko ? 0.35 : 1) * (1 - 0.85 * flat * flat * (3 - 2 * flat)), drop = (early * 0.1 + min(1, u * 2.6) * 0.3) * crumple
    for n in [Jt.hipC, .hipL, .hipR] + UPPER { var q = g[n]; q.y -= drop; g[n] = q }
    for sd in ["L", "R"] {
        let Hp = g[name: "hip" + sd], An = g[name: "ank" + sd]
        let r = ik3(Hp, An, LEG1, LEG2, Vec3(x: Fx, y: 0.2, z: Fz))
        g[name: "knee" + sd] = r.e
    }
    // 3. the fall itself: legs about the feet, the upper body folds back about the hips and leads the way down
    let th = 1.5 * u, thL = ko ? th * 0.96 : 1.5 * pow(u, 1.5) * 0.93, thU = max(0, th - thL) + (ko ? 0 : 0.1 * sin(.pi * u))
    for k in Jt.allCases { var q = g[k]; rotAbout(&q, px, 0, pz, kx, kz, thL); g[k] = q }
    let H = g[.hipC]
    for n in UPPER { var q = g[n]; rotAbout(&q, H.x, H.y, H.z, kx, kz, thU); g[n] = q }
    // 4. the head trails, then bounces off the canvas
    let land = f.fallDelay + f.fallDur, sinceLand = t - land, N = g[.neck]
    var lag = -0.45 * sin(.pi * u) * (f.getting ? 0 : 1)
    if sinceLand > 0 && !f.getting { lag += exp(-sinceLand * 6) * sin(sinceLand * 22) * 0.35 }
    var hq = g[.head]; rotAbout(&hq, N.x, N.y, N.z, kx, kz, lag); g[.head] = hq
    // one leg slides up into a bent knee once he is flat (people rarely lie perfectly straight)
    if u > 0.7 && !f.getting {
        let k = (u - 0.7) / 0.3 * 0.25
        var A = g[.ankR], K = g[.kneeR]
        A.x -= f.fdx * k; A.z -= f.fdz * k; K.y += k * 0.8
        g[.ankR] = A; g[.kneeR] = K
    }
    // whole-body bounce on impact
    let bounce: Double = sinceLand > 0 && !f.getting ? max(0, exp(-sinceLand * 8) * sin(sinceLand * 18)) * 0.06 : 0
    if sinceLand > 0 && !f.getting {
        let bt = max(0, exp(-sinceLand * 9) * sin(sinceLand * 20)) * 0.05                  // the chest and head rebound an instant after the hit, then settle
        for n in [Jt.chest, .neck, .head, .shL, .shR] { var q = g[n]; q.y += bt; g[n] = q }
    }
    var minY = 1e9
    for k in [Jt.head, .shL, .shR, .hndL, .hndR, .hipC, .ankL, .ankR, .kneeL, .kneeR, .elL, .elR, .chest] { minY = min(minY, g[k].y - (k == .head ? 0.12 : 0.07)) }
    let lift = max(0, -minY) + bounce
    if lift > 0 { for k in Jt.allCases { var q = g[k]; q.y += lift; g[k] = q } }
    g.rot = th; g.kx = f.fkx; g.kz = f.fkz
}
