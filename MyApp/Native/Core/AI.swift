import Foundation

// Port of the computer opponent ("the computer on the mat" and "opponent: Dmitri Volkov, a patient counter-puncher").

typealias Combo = [String]

let COMBOS: [Combo] = [["jab", "cross", "hkick"], ["jab", "cross"], ["jab", "jab", "cross"], ["jab", "body"], ["jab", "cross", "hook"], ["cross"], ["leg"],
                       ["jab", "leg"], ["bkick"], ["jab", "cross", "bkick"], ["hkick"], ["jab", "hkick"], ["teep"]]

/// Fighting styles: how each opponent likes to fight. Every roster fighter uses one of these.
struct FightStyle {
    var name: String
    var grap: Double
    var subPref: Double? = nil, gnpPref: Double? = nil
    var aggr: Double, react: Double, side: Double, range: Double
    var combos: [Combo], close: [Combo]
    var punish: Double
}
let STYLES: [String: FightStyle] = [
    "counter": FightStyle(name: "Counter-puncher", grap: 0.12, aggr: 0.5, react: 0.82, side: 0.25, range: 1.1, combos: COMBOS, close: [["hook", "upper"], ["body", "hook"], ["upper"], ["elbow"]], punish: 0.9),
    "pressure": FightStyle(name: "Pressure fighter", grap: 0.34, aggr: 0.9, react: 0.5, side: 0.1, range: 0.95,
        combos: [["jab", "cross", "bhookL"], ["bodyL", "bhookR", "hook"], ["jab", "superman"], ["jab", "overhand", "hook"], ["jab", "cross", "hook"], ["hook", "body"], ["body", "hook", "cross"], ["cross", "hook"], ["jab", "body", "hook"], ["leg"]],
        close: [["hook", "upper", "hook"], ["body", "hook"], ["elbow", "hook"], ["upper", "elbow"], ["knee"], ["hook", "knee"]], punish: 0.6),
    "kicker": FightStyle(name: "Kickboxer", grap: 0.1, aggr: 0.65, react: 0.68, side: 0.2, range: 1.25,
        combos: [["legL"], ["jab", "hkickL"], ["bkickL", "cross"], ["leg"], ["jab", "leg"], ["jab", "cross", "hkick"], ["bkick"], ["hkick"], ["sbk"], ["jab", "shk"], ["jab", "cross", "bkick"], ["teep"], ["jab", "hkick"], ["leg", "hkick"]],
        close: [["teep"], ["bkick"], ["hook", "leg"], ["knee"], ["jab", "knee"], ["fknee"]], punish: 0.7),
    "boxer": FightStyle(name: "Boxer", grap: 0.05, aggr: 0.65, react: 0.82, side: 0.45, range: 1.05,
        combos: [["jab", "cross", "hookR"], ["jab", "upperL", "cross"], ["jab"], ["jab", "jab"], ["jab", "cross"], ["jab", "cross", "hook"], ["jab", "body"], ["cross", "hook", "cross"]],
        close: [["hook", "upper"], ["body", "hook"], ["upper", "hook"]], punish: 0.85),
    "brawler": FightStyle(name: "Brawler", grap: 0.17, aggr: 0.8, react: 0.38, side: 0.05, range: 1.0,
        combos: [["superman"], ["overhand"], ["jab", "overhand"], ["hook"], ["cross", "hook"], ["hook", "hook"], ["upper"], ["hkick"], ["cross"]],
        close: [["hook", "upper"], ["upper"], ["elbow"], ["hook", "elbow"]], punish: 0.5),
    "wrestler": FightStyle(name: "Wrestler", grap: 0.62, subPref: 0.25, gnpPref: 0.8, aggr: 0.72, react: 0.6, side: 0.15, range: 1.0,
        combos: [["jab", "cross"], ["jab"], ["jab", "overhand"], ["leg"], ["jab", "cross", "hook"], ["cross", "hook"]],
        close: [["hook", "upper"], ["knee"], ["elbow"], ["upper"]], punish: 0.6),
    "bjj": FightStyle(name: "Jiu-jitsu ace", grap: 0.48, subPref: 0.85, gnpPref: 0.3, aggr: 0.55, react: 0.62, side: 0.2, range: 1.1,
        combos: [["jab"], ["jab", "cross"], ["teep"], ["leg"], ["jab", "legL"], ["jab", "jab", "cross"]], close: [["knee"], ["upper"], ["hook"]], punish: 0.6),
    "mma": FightStyle(name: "All-rounder", grap: 0.32, subPref: 0.5, gnpPref: 0.6, aggr: 0.7, react: 0.7, side: 0.3, range: 1.05,
        combos: [["jab", "cross", "hkick"], ["jab", "cross"], ["leg"], ["jab", "body"], ["jab", "cross", "hook"], ["bkick"], ["jab", "leg"], ["cross", "hook", "leg"]],
        close: [["hook", "upper"], ["knee"], ["elbow"], ["body", "hook"]], punish: 0.75),
    "sniper": FightStyle(name: "Rangy striker", grap: 0.06, aggr: 0.55, react: 0.75, side: 0.3, range: 1.3,
        combos: [["jab"], ["jab", "cross"], ["teep"], ["leg"], ["jab", "teep"], ["jab", "leg"], ["cross", "hkick"], ["sbk"]], close: [["teep"], ["upper"], ["elbow"]], punish: 0.8)]

/// How each style carries itself: keep = preferred distance (metres, + is further out), lead = how often he starts the
/// exchange, back = how often he steps out of the pocket instead of staying to trade.
struct StyleFeel { var keep: Double, lead: Double, back: Double }
let STYLE_FEEL: [String: StyleFeel] = [
    "counter": StyleFeel(keep: 0.05, lead: 0.55, back: 0.45), "pressure": StyleFeel(keep: -0.18, lead: 1.35, back: 0.08), "kicker": StyleFeel(keep: 0.22, lead: 1, back: 0.55),
    "boxer": StyleFeel(keep: 0, lead: 1.05, back: 0.35), "brawler": StyleFeel(keep: -0.08, lead: 1.25, back: 0.12), "wrestler": StyleFeel(keep: -0.05, lead: 1, back: 0.2),
    "bjj": StyleFeel(keep: 0, lead: 0.8, back: 0.3), "mma": StyleFeel(keep: 0, lead: 1, back: 0.35), "sniper": StyleFeel(keep: 0.3, lead: 0.9, back: 0.7)]

/// Every fighter has a signature: a favourite weapon he goes back to, and the commentators know it.
struct AISig { var name: String; var combo: Combo }
let SIGS: [String: [(String, Combo)]] = [
    "counter": [("the counter right hand", ["cross"]), ("the pull counter", ["cross", "hook"]), ("the check hook", ["hook"])],
    "pressure": [("the body-head combination", ["body", "hook"]), ("the four-punch flurry", ["jab", "cross", "hook", "cross"]), ("the liver hook", ["bhookL", "hook"])],
    "kicker": [("the head kick", ["jab", "hkick"]), ("the spinning back kick", ["sbk"]), ("the switch kick", ["hkickL"]), ("the calf kick", ["legL", "legL"])],
    "boxer": [("the double jab and right hand", ["jab", "jab", "cross"]), ("the lead uppercut", ["jab", "upperL", "cross"]), ("the left hook", ["jab", "hook"])],
    "brawler": [("the overhand right", ["overhand"]), ("the Superman punch", ["superman"]), ("the looping right hook", ["hookR"])],
    "wrestler": [("the double leg", ["td"]), ("the clinch and trip", ["clinch", "td"]), ("the level change", ["jab", "td"])],
    "bjj": [("the clinch takedown", ["clinch", "td"]), ("the shot off the jab", ["jab", "td"])],
    "mma": [("the one-two head kick", ["jab", "cross", "hkick"]), ("the punch into the takedown", ["cross", "td"])],
    "sniper": [("the teep", ["teep"]), ("the long right hand", ["jab", "cross"]), ("the leg kick", ["leg"])]]
func sigFor(_ id: String, _ style: String) -> AISig {
    let L = SIGS[style] ?? SIGS["mma"]!
    var h = 0
    for u in id.unicodeScalars { h = (h * 31 + Int(u.value)) % 997 }
    let s = L[h % L.count]
    return AISig(name: s.0, combo: s.1)
}

struct AIHist { var t: Double; var key: String; var zone: Zone }

/// The `AI` object of the web game.
final class AIState {
    var t = 0.5
    var seen = 0
    var combo: Combo = []
    var moveT = 0.0, mF = 0.0, mS = 0.0
    var circ = 1.0, circT = 1.0
    var st = STYLES["counter"]!
    var styleKey = "counter"
    var pace = 1.0
    var sided = false
    var hitRoll = false
    var lastDodge = -9.0
    var covT = 0.0
    var cover = false
    var gT = 0.0
    var dodge: String? = nil
    var dodgeT = 0.0, dodgeDelay = 0.0
    var react = 0.5, aggr = 0.5, skill = 0.5
    var tapT = 0.0
    var read = 0.0
    var seenK = 0, seenSh = 0
    var hist: [AIHist] = []
    var pSeq: [String] = []
    var clT = 0.0, push = 0.0
    var gdT = 0.0, gCd = 0.0
    var sig: AISig? = nil
    var sigT = -9.0
    var subSeen = -1, subT = 0.0, subOk = false
    var attSeen = -1, denyT = 0.0, denyOk = false
}
let AI = AIState()

func groundAI(_ f: Fighter, _ dt: Double) {
    guard let G = GR else { return }
    let o = f.opp!
    if let s = G.sub {
        if f !== s.att && f !== s.def { return }
        if s.p != nil && s.res == nil && AI.subSeen != s.pid {
            AI.subSeen = s.pid; AI.subT = rnd(0.34, 0.75) / (0.5 + 0.6 * AI.skill + 0.3 * AI.react); AI.subOk = Double.random(in: 0..<1) < 0.82 + 0.12 * AI.skill
        }
        if let p = s.p, s.res == nil, AI.subT > 0 {
            AI.subT -= dt
            if AI.subT <= 0 { subInput(f, AI.subOk ? p : pick(DIRS.filter { $0 != p })) }
        }
        return
    }
    if let A = G.att, A.who !== f {                                                             // stop his transition
        if AI.attSeen != A.id {
            AI.attSeen = A.id; AI.denyT = rnd(0.18, 0.5) / (0.5 + AI.react); AI.denyOk = Double.random(in: 0..<1) < AI.react * 0.5 * f.stats.tdd * (f.gpos == .bot ? 1 : 0.85)
        }
        if AI.denyOk { AI.denyT -= dt; if AI.denyT <= 0 { AI.denyOk = false; groundFlick(f, A.dir, false) } }
    }
    if f.gpos == .bot, let os = o.strike, os.phase != .ret, Double.random(in: 0..<1) < 0.7 + 0.25 * AI.skill { f.blockIn = true }
    AI.gdT -= dt
    if AI.gdT > 0 || G.att != nil { return }
    AI.gdT = rnd(0.45, 1) * AI.pace
    let gp = AI.st.grap, role = f.gpos!, opts = gopts(G.pos, role, false), so = gopts(G.pos, role, true), r = Double.random(in: 0..<1)
    if role == .top {
        let sp = AI.st.subPref ?? 0.4, gnp = AI.st.gnpPref ?? 0.55
        if r < (0.3 * AI.aggr + 0.1) * (0.6 + gnp) { if f.state == .idle && f.recover <= 0 { startStrike(f, pick(["gnpL", "gnpR", "gnpR", "gnpE"])) }; return }
        if gp < 0.08 && Double.random(in: 0..<1) < 0.35 && opts["right"] != nil { tryTrans(f, "right", false); return }
        let subs = DIRS.filter { so[$0] != nil }, adv = DIRS.filter { opts[$0]?.to != nil }
        if !subs.isEmpty && Double.random(in: 0..<1) < sp * (0.35 + gp) + (G.pos == "mount" ? 0.12 : 0) { tryTrans(f, pick(subs), true) }
        else if !adv.isEmpty { tryTrans(f, pick(adv), false) }                                // jiu-jitsu men hunt the tap, wrestlers advance and pound
    } else {
        let subs = DIRS.filter { so[$0] != nil }, other = DIRS.filter { opts[$0] != nil && (opts[$0]!.to != nil || opts[$0]!.swap) }
        if r < 0.42 { tryTrans(f, "up", false) }
        else if !subs.isEmpty && r < 0.42 + (AI.st.subPref ?? 0.4) * 0.6 { tryTrans(f, pick(subs), true) }
        else if !other.isEmpty { tryTrans(f, pick(other), false) }
    }
}

/// How the computer answers a shot it has read: duck under the hook, sway back from the uppercut, check the kick, then counter.
func aiPunish(_ f: Fighter, _ key: String) {
    let foot = ["leg", "hkick", "bkick", "teep", "shk", "sbk", "fknee", "knee"].contains { key.hasPrefix($0) }
    let body = key.hasPrefix("body") || key.hasPrefix("bhook")
    let upper = key.hasPrefix("upper")
    let hook = key.hasPrefix("hook") || key.hasPrefix("overhand") || key.hasPrefix("elbow")
    /* the answer depends on the shot, not just on the timing: an uppercut or an elbow is a short punch, so step out of
       its range and cross over the top; a hook can be ducked and answered with the uppercut; a kick gets checked. */
    AI.dodge = foot ? "check" : upper ? "back" : hook ? "duck" : body ? "block" : "back"
    AI.dodgeDelay = 0; AI.dodgeT = 0.85; AI.sided = false
    AI.combo = []
    let counter: Combo = upper ? ["cross"] : hook ? ["upper"] : foot ? ["cross"] : ["cross", "hook"]
    if f.strike == nil && f.buffer == nil && f.gpos == nil && f.stamina > 12 { f.buffer = BufferedStrike(key: counter[0], t: 0.45) }    // he answers straight away, not after a pause
    if Double.random(in: 0..<1) < 0.6 + AI.skill * 0.3 { AI.combo = counter }
    popup(Vec3(x: f.pose.head.x, y: f.pose.head.y + 0.62, z: f.pose.head.z), "READ IT", "#f4c25b")
}
func aiThink(_ f: Fighter, _ dt: Double, _ t: Double) {
    let o = f.opp!, d = hdist(f, o)
    AI.read = max(0, AI.read - dt * 0.05)                    // he forgets a pattern slowly, so you can change it up
    f.duckIn = 0; f.blockIn = false; f.lowIn = false; f.moveF = 0; f.moveS = 0
    if f.state == .down {
        if f.final { return }
        AI.tapT -= dt; if AI.tapT <= 0 { scramble(f); AI.tapT = rnd(0.25, 0.5) / AI.skill }          // scrambling to get back up
        AI.covT -= dt; if AI.covT <= 0 { AI.covT = rnd(0.4, 0.9); AI.cover = Double.random(in: 0..<1) < 0.6 + AI.skill * 0.25 }
        f.blockIn = o.gnp > 0.4 && AI.cover; return
    }
    if f.state == .shoot || f.tdDrive != nil { return }
    if f.gpos != nil { groundAI(f, dt); return }
    if o.state == .down {
        AI.combo = []
        if !o.getting && !o.final {
            f.gnpOn = true                                                                      // jump on him: ground and pound
            if f.gnp > 0.6 && f.state == .idle && f.recover <= 0 {
                AI.gT -= dt
                if AI.gT <= 0 { AI.gT = rnd(0.15, 0.4) / (0.7 + AI.aggr * 0.4); startStrike(f, pick(["gnpL", "gnpR", "gnpR", "gnpE"])) }
            }
        }
        return
    }
    // circling: pick a direction, switch every so often, head for the middle when pushed to the fence
    AI.circT -= dt; if AI.circT <= 0 { AI.circT = rnd(1.2, 2.6); AI.circ = Double.random(in: 0..<1) < 0.5 ? -1 : 1 }
    let r = hyp(f.x, f.z)
    var circ = AI.circ
    if r > 3.2 { let cross = f.Fx * f.z - f.Fz * f.x; circ = cross > 0 ? 1 : -1 }       // slide along the wall toward open space
    // dodge in progress
    if AI.dodgeDelay > 0 { AI.dodgeDelay -= dt }
    else if AI.dodgeT > 0 {
        AI.dodgeT -= dt
        // the shot is over: drop the defence and, if the attacker is still recovering, punish
        if AI.dodge != "side" && o.state != .shoot && (o.strike == nil || o.strike!.phase == .ret) && AI.dodgeT > 0.04 {
            AI.dodgeT = 0
            if AI.combo.isEmpty && inRange(f, "cross") && Double.random(in: 0..<1) < 0.35 + AI.skill * 0.45 { AI.combo = pick([["cross"], ["jab", "cross"], ["hook"], ["cross", "hook"], ["upper"]]) }
        }
        switch AI.dodge {
        case "check": f.lowIn = true
        case "duck": f.duckIn = 1
        case "block": if f.guardPts < 25 { f.moveF = -1 } else { f.blockIn = true }      // arms are gone: get out instead of covering
        case "back": f.moveF = -1
        case "side":
            if !AI.sided {
                AI.sided = true
                if doDodge(f, .side(circ)) && Double.random(in: 0..<1) < 0.4 + AI.skill * 0.4 { AI.combo = pick([["cross"], ["hook"], ["cross", "hook"], ["body", "hook"]]) }   // slip and fire back
            }
        default: break
        }
    }
    if f.hitT > 0.55 && !AI.hitRoll { AI.hitRoll = true; if Double.random(in: 0..<1) < 0.3 + AI.react * 0.6 { AI.dodge = "block"; AI.dodgeDelay = 0; AI.dodgeT = 0.7; AI.combo = [] } }
    if f.hitT <= 0 { AI.hitRoll = false }
    /* anti-spam: the computer remembers what you throw. Three of the same shot in a row, or four of the same kind inside
       three seconds, and it reads that shot: it slips off the line on the wind-up and answers with its own. */
    if let os = o.strike, os.id != AI.seenK {
        AI.seenK = os.id
        let key = os.key, zone = os.def.zone
        AI.hist.append(AIHist(t: game.t, key: key, zone: zone))
        AI.hist = AI.hist.filter { game.t - $0.t < 2.6 }
        let sameKey = AI.hist.filter { $0.key == key }.count, sameZone = AI.hist.filter { $0.zone == zone }.count
        if sameKey >= 3 || (sameKey >= 2 && sameZone >= 6) { AI.read = min(1, AI.read + 0.34) }   // a real combination is fine; the same shot over and over is not
        if AI.read > 0.12 && f.state == .idle && f.stun <= 0 && f.recover <= 0 && Double.random(in: 0..<1) < AI.read * (0.5 + AI.skill * 0.45) {
            aiPunish(f, key); AI.read = max(0, AI.read - 0.4); AI.hist = []; AI.pSeq = []
        }
    }
    if f.cWin > 0 && f.state == .idle && f.recover <= 0 && f.stun <= 0 && AI.combo.isEmpty && Double.random(in: 0..<1) < (0.5 + AI.skill * 0.4) * dt * 12 && inRange(f, "cross") {
        AI.combo = pick([["cross"], ["jab", "cross"], ["hook"], ["cross", "hook"]]); f.cWin = 0
    }
    // hurt: shell up whenever something is coming (unless the guard is about to give)
    if f.wob > 0.3 && f.guardPts > 25, let os = o.strike, os.phase != .ret, f.state == .idle, Double.random(in: 0..<1) < 0.65 + AI.skill * 0.3 {
        AI.dodge = "block"; AI.dodgeDelay = 0; AI.dodgeT = max(AI.dodgeT, 0.35)
    }
    // he shoots: sprawl (low block) if we read it, sometimes meet him with a knee
    if o.state == .shoot, let sh = o.shoot, sh.id != AI.seenSh {
        AI.seenSh = sh.id
        if f.state == .idle && f.stun <= 0 {
            let r = Double.random(in: 0..<1), rd = AI.react * (0.6 + 0.35 * AI.skill) * f.stats.tdd
            if r < rd { AI.dodge = "check"; AI.dodgeDelay = rnd(0.05, 0.2); AI.dodgeT = 1; AI.combo = [] }
            else if r < rd + 0.12 * AI.skill && hdist(f, o) < 1.5 { AI.combo = ["knee"] }
        }
    }
    // in the clinch
    if f.cl != nil && f.state == .idle && f.stun <= 0 {
        AI.clT -= dt
        if f.cl == .def {
            if AI.push > 0 { AI.push -= dt; f.moveF = -1 }
            if AI.clT <= 0 && AI.combo.isEmpty {
                AI.clT = rnd(0.35, 0.8) * AI.pace; let r = Double.random(in: 0..<1)
                if r < 0.4 + 0.25 * AI.skill { AI.push = rnd(0.6, 1.4) } else if r < 0.62 { grappleAct(f, "clinch") } else { AI.combo = pick([["knee"], ["upper"], ["elbow"], ["hook"]]) }
            }
        } else {
            if AI.clT <= 0 && AI.combo.isEmpty {
                AI.clT = rnd(0.35, 0.75) * AI.pace; let r = Double.random(in: 0..<1)
                if f.clT > rnd(3.5, 6) { grappleAct(f, "clinch") }
                else if r < AI.st.grap * 0.5 { grappleAct(f, "td") }
                else if r < 0.85 { AI.combo = pick([["knee"], ["knee", "knee"], ["elbow"], ["upper", "knee"], ["hook", "elbow"], ["knee", "elbow"]]) }
            }
        }
    }
    if let os = o.strike, os.id != AI.seen {
        AI.seen = os.id
        if f.state == .idle && Double.random(in: 0..<1) < AI.react * (game.t - AI.lastDodge < 0.7 ? 0.35 : 1) && dist3(f.pose.head, originOf(o, os.def)) < os.def.reach * SC + zr(.head) + 0.08 {
            let rr = Double.random(in: 0..<1), sd = AI.st.side
            let dodge: String
            if os.def.zone == .body { dodge = rr < 0.7 ? "block" : "back" }
            else if os.def.zone == .leg { dodge = rr < 0.45 + AI.skill * 0.3 ? "check" : "back" }
            else if os.key == "hkick" || os.key == "shk" { dodge = rr < 0.5 ? "duck" : rr < 0.8 ? "back" : "block" }
            else if os.key == "overhand" { dodge = rr < 0.4 ? "side" : rr < 0.7 ? "block" : "back" }
            else { dodge = rr < sd ? "side" : rr < sd + 0.3 ? "duck" : rr < sd + 0.6 ? "block" : "back" }
            AI.dodge = dodge
            AI.sided = false; AI.lastDodge = game.t
            AI.dodgeDelay = rnd(0.08, 0.2); AI.dodgeT = dodge == "check" ? 0.45 : dodge == "duck" ? 0.42 : dodge == "block" ? 0.5 : dodge == "side" ? 0.1 : 0.3
        }
    }
    if AI.moveT > 0 { AI.moveT -= dt; if f.moveF == 0 && f.moveS == 0 { f.moveF = AI.mF; f.moveS = AI.mS * circ } }
    if !AI.combo.isEmpty && f.state == .idle && f.recover <= 0 && f.stun <= 0 && f.wob < 0.4 && AI.dodgeT <= 0 {
        let key = AI.combo[0]
        if inRange(f, key) { if startStrike(f, key) { AI.combo.removeFirst() } }
        else if d > 1.45 { AI.combo = [] } else { f.moveF = 0.7 }
    }
    AI.t -= dt; if AI.t > 0 { return }
    AI.t = rnd(0.14, 0.38) / (0.75 + AI.aggr * 0.5) * AI.pace
    aiDecide(f, o, d)
}
func aiMove(_ F: Double, _ S: Double, _ t: Double) { AI.mF = F; AI.mS = S; AI.moveT = t }
func aiDecide(_ f: Fighter, _ o: Fighter, _ d: Double) {
    if f.state != .idle || f.stun > 0 || !AI.combo.isEmpty { return }
    if f.wob > 0.35 { aiMove(-1, Double.random(in: 0..<1) < 0.5 ? 0.8 : -0.8, rnd(0.3, 0.6)); return }   // hurt: get out of the pocket at an angle
    if f.cl != nil { return }
    let gp = AI.st.grap * (0.7 + 0.5 * AI.skill)
    if game.t > AI.gCd && f.stamina > 30 && o.state != .down {                    // grapplers mix in clinches and level changes
        if d < 1.12 && Double.random(in: 0..<1) < gp * 0.3 { AI.gCd = game.t + rnd(4, 8); grappleAct(f, "clinch"); return }
        if d > 0.85 && d < 1.9 && Double.random(in: 0..<1) < gp * 0.2 * ((o.state == .strike || o.recover > 0.1) ? 2.5 : 1) {
            AI.gCd = game.t + rnd(4, 9) * (1.3 - gp * 0.6); grappleAct(f, "td"); return     // real wrestlers shoot often, and again soon after
        }
    }
    // pacing: a real fighter manages his gas tank. Below his reserve he stops starting exchanges and circles to breathe
    let reserve = (38 - 14 * AI.skill) * (f.stamMax / 100), tired = f.stamina < reserve
    let hurt = f.hp.head.cur < 35 || f.hp.body.cur < 30 || f.rock > 55, ag = AI.aggr * (hurt ? 0.55 : 1) * clamp((f.stamina - reserve * 0.5) / 45, 0.12, 1)
    let vulnerable = (o.state == .strike && o.strike?.phase == .ret) || o.recover > 0.15 || o.stun > 0.1
    if tired && !(vulnerable && f.stamina > 14) {
        if d < 1.9 { aiMove(-0.7, Double.random(in: 0..<1) < 0.5 ? 0.9 : -0.9, rnd(0.4, 0.8)) } else { aiMove(0, 0.9, rnd(0.4, 0.8)) }
        return
    }
    if vulnerable && d <= 1.3 && Double.random(in: 0..<1) < (0.5 + AI.skill * 0.4) * AI.st.punish { AI.combo = pick([["cross"], ["cross", "hook"], ["hook", "cross"], ["jab", "cross"], ["body", "hook"]]); return }
    let FE = STYLE_FEEL[AI.styleKey] ?? STYLE_FEEL["mma"]!, R0 = AI.st.range * 1.12 + FE.keep      // each style has its own range
    if d > R0 + 0.55 { aiMove(1, 0.4, rnd(0.35, 0.8)); return }
    if d > R0 + 0.15 {
        if Double.random(in: 0..<1) < 0.55 + ag * 0.3 { aiMove(0.6, 0.9, rnd(0.2, 0.5)) } else { aiMove(-0.3, 0.9, rnd(0.15, 0.35)) }
        return
    }
    if d > R0 - 0.15 {
        let r = Double.random(in: 0..<1)
        if r < ag * FE.lead {
            if let sig = AI.sig, Double.random(in: 0..<1) < 0.3 { AI.combo = sig.combo; AI.sigT = game.t } else { AI.combo = pick(AI.st.combos) }
        }
        else if r < ag + 0.2 { aiMove(-0.5, 1, rnd(0.25, 0.5)) }
        else { AI.combo = Double.random(in: 0..<1) < 0.6 ? ["jab"] : ["jab", "cross"] }
        return
    }
    if Double.random(in: 0..<1) < 1 - FE.back { AI.combo = pick(AI.st.close) }
    else { aiMove(-0.8, 0.6, rnd(0.25, 0.5)) }          // rangy fighters prefer to step back out
}
