import Foundation

// Port of "fight flow, overlays, main loop" and the scoring / corner / decision logic.

// MARK: - persistent settings

enum Store {
    static let d = UserDefaults.standard
    static func string(_ k: String) -> String? { d.string(forKey: "ringcraft." + k) }
    static func set(_ k: String, _ v: String?) { d.set(v, forKey: "ringcraft." + k) }
    static func json<T: Decodable>(_ k: String, as: T.Type) -> T? {
        guard let data = d.data(forKey: "ringcraft." + k) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
    static func setJSON<T: Encodable>(_ k: String, _ v: T?) {
        if let v = v, let data = try? JSONEncoder().encode(v) { d.set(data, forKey: "ringcraft." + k) } else { d.removeObject(forKey: "ringcraft." + k) }
    }
    static func eraseAll() { for k in d.dictionaryRepresentation().keys where k.hasPrefix("ringcraft.") { d.removeObject(forKey: k) } }
}
var diff: String = { let v = Store.string("diff"); return v != nil && DIFF[v!] != nil ? v! : "normal" }()
var gspeed: String = { let v = Store.string("speed"); return v != nil && SPEEDS[v!] != nil ? v! : "standard" }()

struct QuickRecord: Codable { var w = 0, l = 0, ko = 0 }
func rec() -> QuickRecord { Store.json("rec", as: QuickRecord.self) ?? QuickRecord() }
func saveRec(_ r: QuickRecord) { Store.setJSON("rec", r) }

// MARK: - fighters

/// What a trait does to the man in the cage. Every trait is a trade: an edge here costs something there.
func applyTraits(_ f: Fighter, _ list: [String]) {
    for t in list {
        switch t {
        case "chin": f.stats.chin *= 1.17; f.permMul = 1.2                 // hard to drop, but permanent damage builds faster
        case "cannon": f.stats.power *= 1.15; f.stats.chin *= 0.85
        case "cardio": f.stats.cardio *= 1.18
        case "reach": f.stats.reach *= 1.12
        case "hands": f.stats.speed *= 1.1; f.stats.power *= 0.95
        case "heavy": f.stats.power *= 1.1; f.stats.speed *= 0.94
        default: break
        }
    }
}
func makeFighters() {
    let m = game.match ?? defaultMatch()
    func make(_ id: String, _ spec: FighterSpec, x: Double, yaw: Double, side: Double) -> Fighter {
        let f = Fighter()
        f.id = id; f.name = spec.name; f.x = x; f.yaw = yaw; f.side = side
        f.stats = FStats(power: spec.stats.power, speed: spec.stats.speed, chin: spec.stats.chin, reach: spec.stats.reach, cardio: spec.stats.cardio)
        f.bulk = spec.bulk
        return f
    }
    P = make("P", m.p, x: -3.3, yaw: 0, side: 1)
    E = make("E", m.e, x: 3.3, yaw: .pi, side: -1)
    P.opp = E; E.opp = P
    grapStats(P, m.p.style); grapStats(E, m.e.style)
    applyTraits(P, m.p.traits); applyTraits(E, m.e.traits)
    if let gx = m.p.gx {                                                       // career training: wrestling and jiu-jitsu
        for (k, v) in gx {
            switch k {
            case "grap": P.stats.grap *= v
            case "tdd": P.stats.tdd *= v
            case "sub": P.stats.sub *= v
            case "power": P.stats.power *= v
            case "speed": P.stats.speed *= v
            case "chin": P.stats.chin *= v
            case "reach": P.stats.reach *= v
            case "cardio": P.stats.cardio *= v
            default: break
            }
        }
    }
    func look(_ id: String, _ s: LookSpec, _ glove: String) {
        applyLook(id, skin: s.skin, hair: s.hair, beard: s.beard, bald: s.bald, trunks: s.trunks, glove: glove)
    }
    look("P", m.p.look, "#22314f"); look("E", m.e.look, "#4a1a1c")             // dark MMA gloves with a hint of corner colour
    if m.mode != "vs" { let D = DIFF[diff]!; E.stats.power *= D.power; E.stats.chin *= D.chin }   // difficulty only changes the computer
    for f in [P!, E!] { f.pose = basePose(f, 0); computeLimbs(f) }
}
func beginRound() {
    cam.initialized = false
    game.state = "intro"; game.introT = game.cd ? 4.5 : 2.6; game.introLen = game.introT; game.cd = false; game.time = ROUND_T; game.slow = 1; game.paused = false
    for f in [P!, E!] {
        f.x = f === P ? -3.3 : 3.3; f.z = 0; f.gnp = 0; f.gnpOn = false; f.gpDmg = 0; f.tko = false; f.fdx = -1; f.fdz = 0; f.yaw = f === P ? 0 : .pi
        f.vx = 0; f.vz = 0; f.kx = 0; f.kz = 0; f.moveF = 0; f.moveS = 0; f.slip.t = 9; f.dodgeCd = 0; f.phi = 0.7; f.state = .idle; f.strike = nil; f.buffer = nil
        f.recover = 0; f.stun = 0; f.fall = 0; f.downT = 0; f.getting = false; f.final = false
        f.rock = 0; f.wob = 0; f.duck = 0; f.duckIn = 0; f.lastKey = ""; f.chainN = 0; f.lastImp = -9; f.ft = nil; f.guardPts = 100; f.guardBrk = 0; f.gHitT = 9
        grapReset(f); f.rscore = 0; f.rkd = 0; f.rlanded = 0; f.rthrown = 0; f.rtaken = 0
        f.rd = RoundData()
        f.hd = HeadSpring(); f.leanA = 0.08; f.leanV = 0; f.unans = 0; f.unN = 0; f.outLog = []; f.lastThrowT = -9
        if game.round > 1 {                                                      // the corner patches up some damage between rounds
            f.stamMax = min(100, f.stamMax + 7); f.stamina = f.stamMax
            for z in [Zone.head, .body, .leg] { f.hp[z].perm = min(100, f.hp[z].perm + 4); f.hp[z].cur = f.hp[z].perm; f.hp[z].t = 9 }
        } else {
            f.stamina = 100; f.stamMax = 100
            for z in [Zone.head, .body, .leg] { f.hp[z] = ZoneHP(cur: 100, perm: 100, t: 9) }
        }
        f.health = f.hp.head.cur; f.rd!.sm0 = f.stamMax
    }
    let mp = game.match?.p
    if game.round == 1, let mp = mp, mp.stamPen != 0 || mp.wear != 0 {             // what the camp cost: a shorter tank or a body that is already marked
        if mp.stamPen != 0 { P.stamMax = max(45, P.stamMax - mp.stamPen); P.stamina = min(P.stamina, P.stamMax) }
        if mp.wear != 0 {
            for z in [Zone.head, .body, .leg] { P.hp[z].perm = max(38, P.hp[z].perm - mp.wear); P.hp[z].cur = P.hp[z].perm }
            P.health = P.hp.head.cur
        }
    }
    let em = (game.match ?? defaultMatch()).e, st = STYLES[em.style] ?? STYLES["counter"]!, sk = em.skill, rr = Double(game.round - 1)
    let D = DIFF[diff]!
    AI.st = st; AI.styleKey = STYLES[em.style] != nil ? em.style : "counter"
    AI.sig = em.sig ?? (em.id.isEmpty ? nil : sigFor(em.id, AI.styleKey)); AI.sigT = -9; AI.combo = []; AI.dodgeT = 0; AI.dodgeDelay = 0; AI.moveT = 0; AI.mF = 0; AI.mS = 0
    AI.sided = false; AI.hitRoll = false; AI.pace = D.pace
    AI.skill = clamp(sk + 0.06 + 0.04 * rr + D.skill, 0.15, 0.98)
    AI.react = clamp((st.react * (0.8 + 0.45 * sk) + 0.04 * rr) * D.react, 0.1, 0.97)
    AI.aggr = (st.aggr * (0.8 + 0.3 * sk) + 0.04 * rr) * D.aggr
    if game.match?.camp == "study" { AI.react *= 0.85; AI.skill *= 0.95 }
    if game.round == 1 { comm.resetFlags() }
    comm.round(game.round, game.round == game.rounds && game.rounds > 1)
    game.seg = (0, 0, 0); game.popups.removeAll(); game.parts.removeAll(); sfx.bell(1)
    ui.fightControlsVisible = true
}
func newFight() {
    game.dec = nil
    if game.match == nil { game.match = defaultMatch() }
    game.rounds = game.match!.rounds; game.round = 1; game.cards = []; game.hintT = 0
    makeFighters(); ui.showNone()
    if showOn && game.match!.mode != "tut" { startShow(); return }
    game.cd = true; beginRound()
}

func pauseGame() {
    if NET.on && NET.g { return }
    if game.paused || (game.state != "intro" && game.state != "fight") { return }
    comm.shut(); game.paused = true
    ui.show(.paused)
}
func resumeGame() {
    if NET.on && NET.g { return }
    if !game.paused { return }
    game.paused = false; ui.showNone(); gameLoop.resetClock()
}
func toMenu() {
    if TUT != nil { tutEnd() }
    comm.shut(); game.paused = false; game.state = "menu"; game.slow = 1; game.match = nil; makeFighters(); game.parts.removeAll(); game.popups.removeAll(); showMenu()
}
func showMenu() {
    VS = nil; VSJ = nil; gymNight = nil; game.match = nil
    if game.state != "menu" { game.state = "menu" }
    makeFighters()
    ui.show(.menu)
}

// MARK: - scoring: the 10-point must system as the Unified Rules of MMA define it

/* Damage is weighted most (immediate over cumulative), then dominance, then duration. Aggression only breaks a round the judge
   can't separate on effectiveness. 10-9 = won the round. 10-8 = the winner caused damage that could have ended the fight
   (knockdowns, rocking him, long stretches hurt) and was in charge. 10-7 = overwhelming damage AND domination for the whole round:
   almost never seen. 10-10 is treated as a failure to judge, so it isn't used. */
struct RoundPack {
    var dmg = 0.0, sig = 0.0, rocks = 0.0, hurtT = 0.0, segs = 0.0, td = 0.0, ctrl = 0.0
    var kdGiven = 0.0, thrown = 0.0, landed = 0.0
}
struct RoundCard { var p = 0, e = 0; var P = RoundPack(), E = RoundPack(); var n = 0; var len = 60.0 }
struct Judging { var n1 = 0.0, n2 = 0.0, n3 = 0.0, close = 1.0, lib = 1.0 }

func roundData() -> RoundCard {
    func pack(_ f: Fighter, _ o: Fighter) -> RoundPack {
        let r = f.rd ?? RoundData()
        return RoundPack(dmg: r.dmg, sig: r.sig, rocks: r.rocks, hurtT: r.hurtT, segs: r.segs, td: r.td, ctrl: r.ctrl, kdGiven: Double(o.rkd), thrown: f.rthrown, landed: f.rlanded)
    }
    var c = RoundCard(); c.P = pack(P, E); c.E = pack(E, P); c.n = game.seg.n; c.len = game.seg.len == 0 ? 60 : game.seg.len
    return c
}
func scoreCard(_ c: RoundCard, _ j: Judging = Judging()) -> (p: Int, e: Int) {
    let RL = c.len
    func imp(_ r: RoundPack) -> Double { r.dmg + r.kdGiven * 14 + r.rocks * 6 + r.hurtT * 0.6 * 60 / RL + r.td * 5 + r.ctrl * 0.3 }      // grappling counts too
    let ip = imp(c.P) * (1 + j.n1), ie = imp(c.E) * (1 + j.n2)
    var pWin = ip > ie
    if abs(ip - ie) < (2 + 0.04 * (ip + ie)) * j.close { pWin = c.P.thrown * (1 + j.n3) >= c.E.thrown }                // too close to call on effect: aggression decides
    let W = pWin ? c.P : c.E, L = pWin ? c.E : c.P
    let share = W.dmg / (W.dmg + L.dmg + 1e-6), seg = c.n != 0 ? W.segs / Double(c.n) : 0
    var s = 9
    let kdD = W.kdGiven - L.kdGiven, rkD = W.rocks - L.rocks, huD = W.hurtT - L.hurtT
    if kdD >= 1 || rkD >= 2 || huD >= 12 * RL / 60 {                                         // he did damage that could have finished it, and more of it
        let pts = kdD * 0.85 + rkD * 0.15 + huD / RL * 0.8 + max(0, share - 0.65) * 2.5 + max(0, seg - 0.5) * 1.2
        if pts >= 2 * j.lib { s = 8 }
        if kdD >= 3 && share > 0.85 && seg >= 0.8 && L.kdGiven == 0 { s = 7 }                // overwhelming damage and domination, start to finish
    }
    return pWin ? (10, s) : (s, 10)
}
func scoreRound() {
    var c = roundData(); let sc = scoreCard(c); c.p = sc.p; c.e = sc.e
    game.cards.append(c)
}
/// Called every fight frame: how long each man spends hurt, and who wins each 6-second stretch.
func trackRound(_ dt: Double) {
    for f in [P!, E!] where (f.state == .down && !f.td) || (GR?.sub?.def === f) || f.wob > 0.3 || f.rock > 60 { f.opp.rd?.hurtT += dt }
    game.seg.t += dt; game.seg.len += dt
    if game.seg.t >= 6 {
        game.seg.t = 0; game.seg.n += 1
        let dp = P.rd!.dmg - P.rd!.s0, de = E.rd!.dmg - E.rd!.s0
        if dp > de + 2 { P.rd!.segs += 1 } else if de > dp + 2 { E.rd!.segs += 1 }
        P.rd!.s0 = P.rd!.dmg; E.rd!.s0 = E.rd!.dmg
    }
}
func endRound() {
    comm.ev("bell"); game.state = "roundEnd"; game.endT = 2.4; sfx.bell(2); scoreRound()
    if game.round < game.rounds { comm.roundEnd(game.cards[game.cards.count - 1]) }
}
func totals() -> (p: Int, e: Int) { game.cards.reduce((0, 0)) { ($0.0 + $1.p, $0.1 + $1.e) } }

// MARK: - the corner between rounds

func KEYNAME(_ k: String) -> String { S[k]?.label.lowercased() ?? k }
func counterFor(_ k: String, _ f: Fighter?) -> String {
    let pad = INMODE == .pad, touch = INMODE == .touch
    let low = pad ? "RT + LT" : touch ? "BLOCK + drag down" : "F + S", blk = pad ? "RT" : touch ? "BLOCK" : "F", dodge = pad ? "flick the right stick" : touch ? "DODGE" : "Shift"
    func any(_ parts: [String]) -> Bool { parts.contains { k.contains($0) } }
    if k.hasPrefix("leg") { return "Check those kicks: block low (\(low)) as the kick comes, and his shin takes the damage instead." }
    if any(["body", "bkick", "bhook", "sbk", "teep", "kneeB"]) { return "He is going to the body and taking your wind. Keep the guard tight (\(blk)) and step off at an angle after you throw." }
    if k.hasPrefix("hook") || any(["hookR", "overhand", "hkick", "shk", "superman"]) { return "He is looping big shots over the top. Hold \(blk) as he loads up, or \(dodge) and come back with a straight right while he is open." }
    if k.hasPrefix("upper") || k.contains("knee") { return "You keep dipping into his uppercut. Slip to the side instead of ducking straight down, and get your hands up after you punch." }
    if k.hasPrefix("elbow") { return "He is catching you with elbows up close. Do not stand in front of him: jab and move off the line." }
    return "He is beating you to the punch with the \(KEYNAME(k)). Move your head (\(dodge)) and counter after it, not at the same time."
}
struct CornerAdvice { var tips: [String]; var cond: [(String, String)] }
func cornerAdvice(_ f: Fighter) -> CornerAdvice {
    let o = f.opp!, r = f.rd ?? RoundData(), ro = o.rd ?? RoundData()
    var tips: [(Int, String)] = []
    func add(_ p: Int, _ t: String) { tips.append((p, t)) }
    let thrown = f.rthrown, miss = r.miss, ev = r.ev, _ = r.lk.values.reduce(0, +)
    let lostMax = Int((((r.sm0 == 0 ? f.stamMax : r.sm0) - f.stamMax)).rounded()), card = Int(f.stamMax.rounded())
    var best: String? = nil, bn = 0
    for (k, v) in ro.lk where v > bn { bn = v; best = k }
    func times(_ n: Double) -> String { n == 1 ? "once" : "\(Int(n)) times" }
    if f.rkd > 0 { add(98, "You got dropped. When you are hurt, stop trading: cover up and back out until your head clears. A tired fighter gets hurt more easily, so watch the yellow bar.") }
    if lostMax >= 14 || f.stamina < 30 { add(92, "You are gassing: your cardio tops out at \(card)% now, and most of that will not come back this fight. Every miss costs nearly double, and nothing refills while you keep throwing. Throw two or three, then reset.") }
    if thrown >= 12 && miss / thrown > 0.42 { add(84, "Too many misses: \(Int(miss)) of your \(Int(thrown)) strikes hit nothing" + (ev >= 4 ? " and he slipped \(Int(ev)) of them" : "") + ". Missing is the most expensive thing in the cage. Get closer with the jab before you throw the big ones.") }
    if let b = best, bn >= 4 { add(80, "He landed the \(KEYNAME(b)) \(bn) times. " + counterFor(b, f)) }
    if ro.td >= 1 { add(78, "He took you down " + (ro.td == 1 ? "once" : "\(Int(ro.td)) times") + ". Block low as he shoots and you will sprawl on it" + (r.spr != 0 ? " like you did " + times(r.spr) : "") + ".") }
    else if ro.tdA >= 2 { add(55, "He keeps shooting for the legs. Stay ready to block low, and make him pay with a knee as he comes in.") }
    if r.botT > 18 { add(74, "You spent \(Int(r.botT.rounded())) seconds on your back. Hold block to cover, then go for GET UP or a sweep: every punch he throws opens a little space.") }
    if f.hp.leg.cur < 55 { add(72, "Your lead leg is chewed up and it is slowing your feet. Check the kicks (block low) and circle away from his power side.") }
    if f.hp.body.cur < 55 { add(70, "Your body is hurt and it is draining your cardio faster. Elbows tight, and do not stand square in front of him.") }
    if o.stamina < 38 || o.stamMax < 72 { add(66, "He is tiring (\(Int(o.stamMax.rounded()))% cardio left at most). Push the pace now: a tired man blocks worse and gets hurt more easily.") }
    if o.rkd > 0 || o.hp.head.perm < 62 { add(64, "You hurt him. Make him miss, then go back to the head with your power hand. Do not throw yourself out chasing the finish.") }
    if thrown < 10 { add(60, "You were too quiet: only \(Int(thrown)) strikes. Judges score effective striking first, so let your hands go in short, sharp bursts.") }
    if tips.isEmpty && r.dmg > ro.dmg * 1.4 { add(40, "You are getting the better of the exchanges. Keep doing it: jab to find him, then the right hand when he resets.") }
    if tips.isEmpty { add(30, "Close round. Find your range with the jab, chop at the legs, and pick one big shot when he resets.") }
    tips.sort { $0.0 > $1.0 }
    func hp(_ v: Double) -> String { v > 80 ? "fresh" : v > 58 ? "marked up" : v > 35 ? "hurt" : "badly hurt" }
    return CornerAdvice(tips: tips.prefix(3).map { $0.1 }, cond: [("Cardio", "\(card)%"), ("Head", hp(f.hp.head.perm)), ("Body", hp(f.hp.body.perm)), ("Legs", hp(f.hp.leg.perm))])
}

// MARK: - the end of a fight

func tmStr(_ sec: Double) -> String { let m = max(0, Int(floor(sec))); return "\(m / 60):" + String(format: "%02d", m % 60) }
func finishKO() {
    let loser = P.final ? P! : E!, youWin = loser === E
    var r = rec()
    let mode = game.match?.mode ?? "menu"
    let q = !(mode == "career" || mode == "career2"), vs = mode == "vs"
    if q && !vs && mode != "gym" { if youWin { r.w += 1; r.ko += 1 } else { r.l += 1 }; saveRec(r) }
    game.state = "over"; game.slow = 1
    let how = loser.subm != nil ? "Submission" : loser.tko ? "TKO" : "KO"
    game.note = mode == "career2" ? carResult(youWin, how, game.round) : mode == "gym" ? gymFightDone(youWin, how, game.round) : ""
    let sub = loser.subm != nil ? " (" + loser.subm!.lowercased() + ")" : ""
    if vs {
        let w = youWin ? P! : E!
        showEnd((youWin ? "Player 1" : "Player 2") + " wins by " + how + sub, cap1(w.name) + " · Round \(game.round) · " + tmStr(ROUND_T - game.time), youWin); return
    }
    showEnd((youWin ? "You win by " + how : cap1(E.name) + " wins by " + how) + sub, "Round \(game.round) · " + tmStr(ROUND_T - game.time), youWin)
}
let JUDGES = ["Rosa Castillo", "Mark Brennan", "Ken Laurent"]
func judgeCards() -> [DecisionJudge] {
    JUDGES.map { name in
        let lib = rnd(0.9, 1.12)                                               // some judges hand out 10-8s more readily than others
        var p = 0, e = 0
        for c in game.cards {
            let sc = scoreCard(c, Judging(n1: rnd(-0.12, 0.12), n2: rnd(-0.12, 0.12), n3: rnd(-0.2, 0.2), close: rnd(0.8, 1.2), lib: lib))
            p += sc.p; e += sc.e
        }
        let j = DecisionJudge(); j.name = name; j.p = p; j.e = e
        return j
    }
}
func beginDecision() {
    let J = judgeCards(), pj = J.filter { $0.p > $0.e }.count, ej = J.filter { $0.e > $0.p }.count
    var win: Bool? = nil, how = "draw"
    if pj > ej { win = true; how = pj == 3 ? "unanimous decision" : ej == 1 ? "split decision" : "majority decision" }
    else if ej > pj { win = false; how = ej == 3 ? "unanimous decision" : pj == 1 ? "split decision" : "majority decision" }
    else { how = pj == 0 && ej == 0 ? "unanimous draw" : pj == 1 && ej == 1 ? "split draw" : "majority draw" }
    comm.ev("judges")
    let D = DecisionData(); D.J = J; D.win = win; D.how = how
    game.dec = D; game.decT = 0; startRes("dec"); game.state = "decisionScene"; game.slow = 1
}
func decision() {
    guard let D = game.dec else { return }
    var r = rec()
    let win = D.win, mode = game.match?.mode ?? "menu", vs = mode == "vs", q = !(mode == "career" || mode == "career2") && !vs && mode != "gym"
    var head = "The fight is a draw"
    if win == true { head = (vs ? "Player 1 wins by " : "You win by ") + D.how }
    else if win == false { head = (vs ? "Player 2" : cap1(E.name)) + " wins by " + D.how }
    if q { if win == true { r.w += 1 } else if win == false { r.l += 1 }; saveRec(r) }
    game.state = "over"
    game.note = mode == "career2" ? carResult(win == true, "decision", game.rounds) : mode == "gym" ? gymFightDone(win == true, "decision", game.rounds) : ""
    let first = D.how.split(separator: " ").first.map(String.init) ?? D.how
    showEnd(head, cap1(first) + " · " + D.J.map { "\(max($0.p, $0.e))–\(min($0.p, $0.e))" }.joined(separator: ", "), win)
}
func showEnd(_ headline: String, _ sub: String, _ win: Bool?) { ui.show(.end(EndInfo(headline: headline, sub: sub, win: win))) }

// MARK: - the main step

func step(_ raw: Double) {
    game.t += raw; game.shake *= exp(-raw * 9); game.zoomK *= exp(-raw * 5); game.energy *= exp(-raw * 0.5)
    if game.hitstop > 0 { game.hitstop -= raw; return }
    game.slow = game.state == "koEnd" ? lerp(game.slow, 0.25, 0.2) : lerp(game.slow, 1, 1 - exp(-raw * 2.5))
    let dt = raw * game.slow * SPEEDS[gspeed]!.k, t = game.t
    debugAutoplay(raw)
    readInput()
    simulate(dt, t, game.state == "fight"); camYaw(dt)
    if TUT != nil && game.state == "fight" { tutTick(dt) }
    for i in game.parts.indices {
        game.parts[i].t += dt; game.parts[i].x += game.parts[i].vx * dt; game.parts[i].y += game.parts[i].vy * dt; game.parts[i].z += game.parts[i].vz * dt; game.parts[i].vy -= 3.9 * dt
        if game.parts[i].y < 0.02 { game.parts[i].y = 0.02; game.parts[i].vy *= -0.2; game.parts[i].vx *= 0.6; game.parts[i].vz *= 0.6 }
    }
    game.parts.removeAll { $0.t >= $0.life }
    for i in game.popups.indices { game.popups[i].t += dt }
    game.popups.removeAll { $0.t >= 1.4 }
    switch game.state {
    case "intro": game.introT -= raw; if game.introT <= 0 { game.state = "fight" }
    case "fight":
        let gstep = raw * game.slow * CLOCK_K                                   // the clock shows 5:00 rounds that take 2.5 real minutes
        if game.time > 10 && game.time - gstep <= 10 { comm.ev("ten") }
        if game.time > 30 && game.time - gstep <= 30 { comm.ev("thirty") }
        game.time -= gstep; trackRound(dt)
        if P.final || E.final { game.state = "koEnd"; game.endT = 4.6 }
        else if game.time <= 0 { game.time = 0; endRound() }
    case "roundEnd":
        game.endT -= raw
        if game.endT <= 0 { if game.round < game.rounds { game.state = "break"; ui.show(.corner) } else { beginDecision() } }
    case "koEnd":
        game.endT -= raw
        if game.endT <= 0 { if showOn { startRes("ko"); game.state = "koScene" } else { finishKO() } }
    case "koScene": resTick(raw); if let r = game.res, let e = r.end, r.T >= e { finishKO() }
    case "walkout", "announce": showTick(raw)
    case "decisionScene": resTick(raw); if let r = game.res, let e = r.end, r.T >= e { decision() }
    default: break
    }
    sfx.crowd(game.state == "fight" ? game.energy : 0)
}

/// The fixed 60 Hz simulation clock (the web game's `frame`).
final class GameLoop {
    static let STEP = 1.0 / 60
    private var acc = 0.0
    private var last: Double? = nil
    private var errN = 0.0
    func resetClock() { acc = 0; last = nil }
    /// Called once per display refresh with a monotonically increasing time in seconds. Returns the raw frame time.
    @discardableResult
    func frame(_ now: Double) -> Double {
        let ms = last.map { (now - $0) * 1000 } ?? 16.7
        last = now
        let raw = min(ms / 1000, 0.25)
        if game.paused { acc = 0; pollPad(); renderScene(raw); AudioEngine.shared.tick(); return raw }          // the controller still drives the pause menu
        acc += raw
        var n = 0
        while acc >= GameLoop.STEP && n < 5 { step(GameLoop.STEP); acc -= GameLoop.STEP; n += 1 }       // fixed 60 Hz simulation at real-time speed
        if n >= 5 { acc = 0 }
        renderScene(raw)
        AudioEngine.shared.tick()
        return raw
    }
}
let gameLoop = GameLoop()
