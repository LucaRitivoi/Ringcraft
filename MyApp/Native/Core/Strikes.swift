import Foundation

enum Limb: String { case L, R, FL, FR }
enum Zone: String { case head, body, leg }

/// One entry of the strike table (`S` in the web game). Times are seconds, reach/lunge/ch are in old sim units.
struct Strike {
    var label: String
    var limb: Limb
    var zone: Zone
    var wind = 0.0, ext = 0.0, hold = 0.0, ret = 0.0
    var reach = 0.0, pw = 0.0, st = 0.0, rk = 0.0
    var lean = 0.0, bulge = 0.0, pen = 0.0, rec = 0.0, lunge = 0.0
    var ch: (Double, Double) = (0, 0)
    var aimDy = 0.0, pierce = 0.0, push = 0.0
    var arc = 0.0, chLat = 0.0
    var spin: [Double]? = nil
    var hop = 0.0
    var straight = false
    var key = ""
    var isFoot: Bool { limb == .FL || limb == .FR }
}

/// The strike table, built in exactly the order the web game builds it, because several entries are copies of earlier ones
/// taken after some tweaks and before others, and the scaling loops at the end apply to everything.
let S: [String: Strike] = {
    var t: [String: Strike] = [:]

    func mk(_ label: String, _ limb: Limb, _ zone: Zone, _ wind: Double, _ ext: Double, _ hold: Double, _ ret: Double,
            _ reach: Double, _ pw: Double, _ st: Double, _ rk: Double, _ lean: Double, _ bulge: Double,
            _ pen: Double, _ rec: Double, _ lunge: Double, _ ch: (Double, Double)) -> Strike {
        Strike(label: label, limb: limb, zone: zone, wind: wind, ext: ext, hold: hold, ret: ret, reach: reach, pw: pw, st: st, rk: rk,
               lean: lean, bulge: bulge, pen: pen, rec: rec, lunge: lunge, ch: ch)
    }

    t["jab"]   = mk("JAB", .L, .head, 0.14, 0.085, 0.03, 0.18, 112, 0.52, 3.5, 0.9, 0.06, 0, 0.07, 0.03, 55, (30, -24))
    t["cross"] = mk("CROSS", .R, .head, 0.28, 0.10, 0.04, 0.27, 116, 1, 8, 1.15, 0.26, 0, 0.22, 0.05, 120, (-18, -26))
    t["hook"]  = mk("HOOK", .L, .head, 0.34, 0.12, 0.04, 0.30, 100, 1.15, 10, 1.4, 0.2, -38, 0.26, 0.06, 90, (-14, 8))
    t["upper"] = mk("UPPERCUT", .R, .head, 0.32, 0.105, 0.04, 0.28, 92, 1.1, 9, 1.6, -0.04, 22, 0.24, 0.06, 60, (16, 58))
    t["upper"]!.aimDy = 28; t["upper"]!.pierce = 0.5
    t["body"]  = mk("BODY SHOT", .R, .body, 0.30, 0.105, 0.04, 0.28, 100, 0.85, 8, 0, 0.2, 0, 0.22, 0.05, 90, (0, 18))
    t["leg"]   = mk("LEG KICK", .FR, .leg, 0.34, 0.125, 0.05, 0.33, 132, 0.85, 9, 0, -0.05, -34, 0.26, 0.08, 40, (-60, -30))
    t["teep"]  = mk("TEEP", .FL, .body, 0.26, 0.115, 0.05, 0.27, 132, 0.32, 6, 0, -0.1, -10, 0.14, 0.05, 0, (30, -42))
    t["teep"]!.push = 300

    // pace tweaks
    t["leg"]!.reach = 118; t["teep"]!.reach = 118
    for k in t.keys { t[k]!.wind *= 0.72; t[k]!.ret *= 0.78; t[k]!.pen *= 0.7; t[k]!.rec *= 0.8 }

    // responsiveness pass: [wind, ext, hold, ret, rec, pen]
    let fast: [String: [Double]] = [
        "jab": [0.04, 0.06, 0.08, 0.12, 0.02, 0.05], "cross": [0.10, 0.07, 0.10, 0.17, 0.02, 0.08],
        "hook": [0.11, 0.08, 0.10, 0.18, 0.02, 0.08], "upper": [0.10, 0.075, 0.10, 0.17, 0.02, 0.08],
        "body": [0.09, 0.075, 0.10, 0.17, 0.02, 0.08], "leg": [0.1, 0.09, 0.09, 0.2, 0.03, 0.1],
        "teep": [0.08, 0.08, 0.09, 0.18, 0.03, 0.08]]
    for (k, f) in fast { t[k]!.wind = f[0]; t[k]!.ext = f[1]; t[k]!.hold = f[2]; t[k]!.ret = f[3]; t[k]!.rec = f[4]; t[k]!.pen = f[5] }
    t["hook"]!.bulge = 0; t["hook"]!.ch = (-16, -24); t["hook"]!.arc = 0.26; t["hook"]!.chLat = 0.3
    t["leg"]!.arc = 0.3

    // round 3D additions
    t["hkick"] = mk("HEAD KICK", .FR, .head, 0.14, 0.12, 0.04, 0.26, 152, 1.9, 14, 2.3, -0.28, -20, 0.22, 0.06, 30, (-36, -44))
    t["hkick"]!.arc = 0.45; t["hkick"]!.pierce = 0.35
    t["bkick"] = mk("BODY KICK", .FR, .body, 0.11, 0.10, 0.04, 0.22, 136, 1.15, 10, 0, -0.16, -12, 0.18, 0.05, 30, (-44, -30))
    t["bkick"]!.arc = 0.4
    t["overhand"] = mk("OVERHAND", .R, .head, 0.1, 0.11, 0.03, 0.22, 114, 1.35, 10, 1.8, 0.36, -24, 0.3, 0.06, 130, (-22, -46))
    t["overhand"]!.arc = 0.12; t["overhand"]!.pierce = 0.35
    t["sbk"] = mk("SPIN BACK KICK", .FR, .body, 0.2, 0.1, 0.05, 0.3, 150, 1.5, 12, 0, -0.1, 0, 0.38, 0.08, 60, (10, -28))
    t["sbk"]!.push = 170; t["sbk"]!.pierce = 0.4; t["sbk"]!.spin = [0.9, 1, 1, 2]
    t["shk"] = mk("SPIN HEEL KICK", .FR, .head, 0.24, 0.12, 0.04, 0.26, 155, 2.0, 15, 2.6, -0.22, -20, 0.42, 0.08, 40, (-30, -60))
    t["shk"]!.arc = 0.6; t["shk"]!.pierce = 0.3; t["shk"]!.spin = [1.1, 1.8, 1.8, 2]
    t["kneeB"] = mk("KNEE", .FR, .body, 0.08, 0.09, 0.04, 0.18, 94, 1.25, 8, 0, -0.16, -20, 0.2, 0.05, 90, (0, -24))
    t["kneeH"] = mk("KNEE", .FR, .head, 0.08, 0.1, 0.04, 0.2, 132, 1.6, 10, 2.2, -0.22, -34, 0.24, 0.05, 100, (0, -30))
    t["superman"] = mk("SUPERMAN", .R, .head, 0.16, 0.1, 0.03, 0.24, 122, 1.45, 12, 1.9, 0.3, -10, 0.4, 0.08, 300, (-12, -32))
    t["superman"]!.hop = 0.2

    // mirrored versions so both hands can throw every punch, plus spinning and flying strikes
    var hookR = t["hook"]!; hookR.label = "RIGHT HOOK"; hookR.limb = .R; hookR.wind = t["hook"]!.wind * 1.2; hookR.pw = 1.22; hookR.lunge = 100
    t["hookR"] = hookR
    var upperL = t["upper"]!; upperL.label = "LEFT UPPERCUT"; upperL.limb = .L; upperL.pw = 0.95; upperL.wind = t["upper"]!.wind * 0.85
    t["upperL"] = upperL
    var bodyL = t["body"]!; bodyL.label = "LEFT BODY SHOT"; bodyL.limb = .L; bodyL.pw = 0.72; bodyL.wind = t["body"]!.wind * 0.85
    t["bodyL"] = bodyL
    var shsk = t["sbk"]!; shsk.label = "SPINNING SIDE KICK"; shsk.zone = .head; shsk.reach = 162; shsk.pw = 1.65; shsk.rk = 2.4
    shsk.st = 15; shsk.push = 110; shsk.ch = (10, -52); shsk.bulge = -14
    t["shsk"] = shsk
    t["fknee"] = mk("FLYING KNEE", .FR, .head, 0.15, 0.11, 0.04, 0.24, 136, 1.75, 14, 2.5, -0.2, -36, 0.36, 0.08, 240, (0, -34))
    t["fknee"]!.hop = 0.32
    t["gnpL"] = mk("GROUND PUNCH", .L, .head, 0.05, 0.08, 0.03, 0.15, 124, 0.7, 4, 0, 0.05, 0, 0.04, 0.03, 0, (12, -34))
    t["gnpR"] = mk("GROUND PUNCH", .R, .head, 0.07, 0.08, 0.03, 0.16, 124, 0.85, 5, 0, 0.08, 0, 0.04, 0.03, 0, (0, -40))
    t["gnpE"] = mk("GROUND ELBOW", .R, .head, 0.1, 0.08, 0.03, 0.18, 110, 1.15, 7, 0, 0.12, 0, 0.06, 0.05, 0, (-6, -50))
    t["elbow"] = mk("ELBOW", .R, .head, 0.06, 0.07, 0.03, 0.16, 86, 1.25, 8, 1.9, 0.22, 0, 0.14, 0.04, 70, (0, -34))
    t["elbow"]!.arc = 0.22; t["elbow"]!.chLat = 0.18
    var elbowL = t["elbow"]!; elbowL.label = "LEFT ELBOW"; elbowL.limb = .L; elbowL.pw = 1.12
    t["elbowL"] = elbowL

    // lead-leg kicks: quicker and lighter than the rear leg
    var legL = t["leg"]!; legL.label = "LEFT LEG KICK"; legL.limb = .FL; legL.pw = 0.7; legL.wind = t["leg"]!.wind * 0.75; legL.lunge = 20
    t["legL"] = legL
    var hkickL = t["hkick"]!; hkickL.label = "LEFT HEAD KICK"; hkickL.limb = .FL; hkickL.pw = 1.45; hkickL.wind = t["hkick"]!.wind * 0.8; hkickL.reach = 145
    t["hkickL"] = hkickL
    var bkickL = t["bkick"]!; bkickL.label = "LEFT BODY KICK"; bkickL.limb = .FL; bkickL.pw = 0.85; bkickL.wind = t["bkick"]!.wind * 0.8
    t["bkickL"] = bkickL

    // hooks to the body
    var bhookL = t["hook"]!; bhookL.label = "LEFT BODY HOOK"; bhookL.zone = .body; bhookL.pw = 1.0; bhookL.ch = (6, 10)
    t["bhookL"] = bhookL
    var bhookR = t["hook"]!; bhookR.label = "RIGHT BODY HOOK"; bhookR.limb = .R; bhookR.zone = .body; bhookR.pw = 1.1
    bhookR.wind = t["hook"]!.wind * 1.15; bhookR.ch = (6, 10)
    t["bhookR"] = bhookR

    // straight punches fire from the guard
    for k in ["jab", "cross", "body", "bodyL", "gnpL", "gnpR", "gnpE"] where t[k] != nil { t[k]!.straight = true }
    for k in t.keys { t[k]!.st *= 0.5 }
    for k in t.keys { t[k]!.wind *= 1.15; t[k]!.ext *= 1.4 }

    // clinch knees with both legs (added after the scaling above, so they copy the already-scaled knees)
    var kneeBL = t["kneeB"]!; kneeBL.label = "LEFT KNEE"; kneeBL.limb = .FL; kneeBL.pw = 1.1
    var kneeHL = t["kneeH"]!; kneeHL.label = "LEFT KNEE"; kneeHL.limb = .FL; kneeHL.pw = 1.4
    t["kneeBL"] = kneeBL; t["kneeHL"] = kneeHL
    for k in t.keys { t[k]!.key = k }          // every strike knows its own name
    return t
}()

/// Zone radii (old sim units).
let ZR: [Zone: Double] = [.head: 38, .body: 46, .leg: 38]
