import Foundation

// Port of "GYM MODE: run a fight team, Retro Bowl style".

let SEASON_WEEKS = 12
let ROSTER_MAX = 8

struct GymFac: Codable { var train = 1, coach = 1, med = 1 }
struct GymNewsItem: Codable, Identifiable { var id = UUID(); var t: String; var w: Int; var s: Int }

final class GymSave: Codable {
    var v = 1
    var name: String
    var money = 60000
    var fans = 15
    var week = 1
    var season = 1
    var fac = GymFac()
    var roster: [PoolFighter] = []
    var news: [GymNewsItem] = []
    var ladders: [String: [String]] = [:]
    var booked: [String: String] = [:]
    var fa: [PoolFighter] = []
    var titles = 0, wins = 0, losses = 0
    var ev: Int? = nil

    init(name: String) { self.name = name }
}

var GYM: GymSave? = { Store.json("gym1", as: GymSave.self) }()
func saveGym() { Store.setJSON("gym1", GYM) }

struct GymNightBout { var fid: String; var oid: String; var done = false }
struct GymNightResult: Identifiable { var id = UUID(); var win: Bool; var line: String }
final class GymNightState { var list: [GymNightBout] = []; var results: [GymNightResult] = [] }
var gymNight: GymNightState? = nil

func gf(_ id: String) -> PoolFighter? { GYM?.roster.first { $0.id == id } }
func ladderOf(_ div: String) -> [String] { GYM?.ladders[div] ?? [] }
func rankOf(_ id: String) -> Int {
    guard let g = GYM else { return 99 }
    for lad in g.ladders.values { if let i = lad.firstIndex(of: id) { return i } }
    return 99
}
func rankName(_ i: Int) -> String { i == 0 ? "CHAMP" : i <= 15 ? "#\(i)" : "NR" }

func gymSpec(_ f: PoolFighter) -> FighterSpec {
    let m = 0.96 + 0.08 * Double(f.morale) / 100
    var s = FighterSpec()
    s.id = f.id; s.name = f.last.uppercased(); s.full = f.first + " " + f.last; s.nick = f.nick; s.from = f.from
    s.style = f.style; s.styleName = STYLES[f.style]?.name ?? f.style; s.rec = f.rec
    s.look = LookSpec(skin: SKINS[f.look.skin]!, hair: HAIRS[f.look.hair]!, beard: f.look.beard, bald: f.look.bald, trunks: TRUNKS[f.look.tr % TRUNKS.count], seed: f.id.count * 13 + 7)
    s.traits = f.traits
    s.stats = FStats(power: f.stats.power * m, speed: f.stats.speed * m, chin: f.stats.chin * m, reach: f.stats.reach * m, cardio: f.stats.cardio * m)
    s.bulk = divOf(f.div).bulk; s.div = f.div; s.skill = clamp(0.45 + Double(ovr(f) - 60) / 100, 0.45, 0.88)
    return s
}

func gymNews(_ t: String) {
    guard let g = GYM else { return }
    g.news.insert(GymNewsItem(t: t, w: g.week, s: g.season), at: 0)
    if g.news.count > 30 { g.news = Array(g.news.prefix(30)) }
}

func refillFA(_ n: Int) {
    guard let g = GYM else { return }
    while g.fa.count < n {
        let d = pick(DIVS).id
        let f = newPoolFighter(d, rnd(0.92, 1.03), existing: g.roster)
        f.ask = Int((Double(f.salary) * 1.1).rounded())
        f.fee = Int((3000 + pow(Double(ovr(f)) / 100, 4) * 80000).rounded())
        g.fa.append(f)
    }
}

func newGym(_ rawName: String) {
    let nm = rawName.trimmingCharacters(in: .whitespaces)
    let g = GymSave(name: String((nm.isEmpty ? "Iron Lion MMA" : nm).prefix(22)))
    for d in DIVS { g.ladders[d.id] = ROSTER[d.id]!.map { $0.id } }
    GYM = g
    for d in ["lw", "ww"] {
        let f = newPoolFighter(d, 0.955, existing: g.roster)
        f.contract = 6
        g.roster.append(f)
        g.ladders[d, default: []].append(f.id)
    }
    refillFA(6)
    gymNews("Welcome to \(g.name). Two prospects signed. Book their first fights!")
    saveGym()
}

func facCost(_ k: String) -> Int {
    guard let g = GYM else { return 40000 }
    let lv = k == "train" ? g.fac.train : k == "coach" ? g.fac.coach : g.fac.med
    return Int((40000 * pow(Double(lv), 1.6)).rounded())
}
func gymUpkeep() -> Int {
    guard let g = GYM else { return 0 }
    return 1000 * (g.fac.train + g.fac.coach + g.fac.med)
}
func purseFor(_ rank: Int) -> Int {
    let fans = Double(GYM?.fans ?? 15)
    return Int(((3000 + pow(Double(max(0, 16 - rank)), 1.6) * 250 + (rank == 0 ? 40000 : 0)) * (1 + fans / 120)).rounded())
}
func renewCost(_ f: PoolFighter) -> Int {
    Int((Double(f.salary) * (1 + Double(max(0, 15 - rankOf(f.id))) * 0.08) * (1 + Double(f.rec[0]) * 0.01)).rounded())
}

struct BookOffer: Identifiable { var id: String; var rank: Int; var tag: String }
func gymOffers(_ f: PoolFighter) -> [BookOffer] {
    let lad = ladderOf(f.div)
    let i = lad.firstIndex(of: f.id) ?? (lad.count - 1)
    var opts: [BookOffer] = [], used = Set<String>()
    func add(_ jIn: Int, _ tag: String) {
        let j = max(0, min(lad.count - 1, jIn))
        var k = j
        while k < lad.count && (used.contains(lad[k]) || lad[k] == f.id || gf(lad[k]) != nil) { k += 1 }
        if k >= lad.count {
            k = j
            while k >= 0 && (used.contains(lad[k]) || lad[k] == f.id || gf(lad[k]) != nil) { k -= 1 }
        }
        if k < 0 { return }
        used.insert(lad[k])
        opts.append(BookOffer(id: lad[k], rank: k, tag: tag))
    }
    let step = i > 10 ? 4 : i > 5 ? 3 : 2
    if i <= 5 && i > 0 && gf(lad[0]) == nil { add(0, "TITLE SHOT") } else { add(i - step, "STEP UP") }
    add(i - 1, "FAIR FIGHT"); add(i + 1, "TUNE-UP")
    let me = ovr(f)
    for idx in opts.indices where opts[idx].tag != "TITLE SHOT" {
        let d = rosterOvr(opts[idx].id) - me
        opts[idx].tag = d > 7 ? "STEP UP" : d < -2 ? "TUNE-UP" : "FAIR FIGHT"
    }
    return opts.sorted { $0.rank < $1.rank }
}

private func rating(_ s: FighterSpec) -> Double {
    s.stats.power * 0.3 + s.stats.speed * 0.26 + s.stats.chin * 0.2 + s.stats.cardio * 0.12 + s.stats.reach * 0.12 + s.skill * 0.3
}
func simFight(_ a: FighterSpec, _ b: FighterSpec, _ rounds: Int) -> (win: Bool, how: String, rd: Int) {
    let p = 1 / (1 + exp(-(rating(a) - rating(b)) * 12))
    let win = Double.random(in: 0..<1) < p
    let w = win ? a : b
    let finish = Double.random(in: 0..<1) < clamp(0.3 + (w.stats.power - 1) * 1.2, 0.15, 0.7)
    return (win, finish ? (Double.random(in: 0..<1) < 0.6 ? "KO" : "TKO") : "decision", finish ? 1 + Int.random(in: 0..<rounds) : rounds)
}

func gymApplyResult(_ fid: String, _ oid: String, _ win: Bool, _ how: String, _ rd: Int, _ title: Bool) -> String {
    guard let g = GYM, let f = gf(fid) else { return "" }
    var lad = ladderOf(f.div)
    let i = lad.firstIndex(of: fid) ?? (lad.count - 1)
    let oi = lad.firstIndex(of: oid) ?? (lad.count - 1)
    let purse = purseFor(oi)
    let oname = findFighter(oid).map { fullName($0.fd) } ?? oid
    var line = ""
    if win {
        f.rec[0] += 1; if how != "decision" { f.ko += 1 }; g.wins += 1
        let earn = purse * 2
        g.money += earn
        g.fans = Int(clamp(Double(g.fans + (how != "decision" ? 5 : 3) + (title ? 8 : 0)), 0, 100))
        f.morale = Int(clamp(Double(f.morale + 12), 0, 100))
        if oi < i { lad.remove(at: i); lad.insert(fid, at: oi); g.ladders[f.div] = lad }
        let ni = lad.firstIndex(of: fid) ?? i
        if ni == 0 { g.titles += 1; line = "\(f.first) \(f.last) is the NEW \(divOf(f.div).name.uppercased()) CHAMPION! (+\(money(earn)))" }
        else { line = "\(f.last) beat \(oname) by " + (how == "decision" ? "decision" : "\(how) in round \(rd)") + ". Now \(rankName(ni)). +\(money(earn))" }
        f.pts += 2 + g.fac.train - 1
    } else {
        f.rec[1] += 1; g.losses += 1
        g.money += purse
        g.fans = Int(clamp(Double(g.fans - 2), 0, 100))
        f.morale = Int(clamp(Double(f.morale - 14), 0, 100))
        if i == 0 {
            lad[0] = oid; lad[oi] = fid; g.ladders[f.div] = lad
            line = "\(f.last) LOST THE BELT to \(oname)."
        } else {
            if i < lad.count - 1 { lad.swapAt(i, i + 1); g.ladders[f.div] = lad }
            line = "\(f.last) lost to \(oname) by " + (how == "decision" ? "decision" : how) + ". +\(money(purse)) show money"
        }
        f.pts += 1
    }
    g.money -= f.salary
    f.contract = max(0, f.contract - 1)
    let injP = (win ? 0.1 : 0.3) * (how != "decision" && !win ? 1.6 : 1) * (1.15 - Double(g.fac.med) * 0.15)
    if Double.random(in: 0..<1) < injP {
        f.inj = max(1, Int((rnd(1, 4) - Double(g.fac.med) * 0.5).rounded()))
        line += " Injured: out \(f.inj) wk."
    }
    f.idle = 0
    gymNews(line)
    return line
}

func gymFightDone(_ win: Bool, _ how: String, _ round: Int) -> String {
    guard let m = game.match, let gid = m.gymId, let gn = gymNight,
          let idx = gn.list.firstIndex(where: { $0.fid == gid && !$0.done }) else { return "" }
    gn.list[idx].done = true
    let b = gn.list[idx]
    let line = gymApplyResult(b.fid, b.oid, win, how == "decision" ? "decision" : how, round, m.title)
    gn.results.append(GymNightResult(win: win, line: line))
    saveGym()
    return line
}

func gymEventPick(_ i: Int) {
    guard let g = GYM, let evIdx = g.ev, evIdx < EVENTS.count else { return }
    let e = EVENTS[evIdx], o = e.opts[i]
    g.money += o.money
    g.fans = Int(clamp(Double(g.fans + o.fans), 0, 100))
    if o.morale != 0 { for f in g.roster { f.morale = Int(clamp(Double(f.morale + o.morale), 0, 100)) } }
    if o.pts != 0, let first = g.roster.first { first.pts = max(0, first.pts + o.pts) }
    g.ev = nil
    gymNews("\(e.t): \(o.label).")
    saveGym()
}

/// Releases a fighter from the gym roster to reduce upkeep, removing them from bookings and ladders.
@discardableResult
func gymReleaseFighter(_ fid: String) -> String {
    guard let g = GYM, let idx = g.roster.firstIndex(where: { $0.id == fid }) else { return "" }
    let f = g.roster.remove(at: idx)
    g.booked.removeValue(forKey: fid)
    for d in g.ladders.keys { g.ladders[d]?.removeAll { $0 == fid } }
    let msg = "Released \(f.first) \(f.last)."
    gymNews(msg)
    saveGym()
    return msg
}

/// Advances the gym week. Returns `(note, isBankrupt)`.
func gymAdvanceWeek(_ results: [GymNightResult]) -> (note: String, bankrupt: Bool) {
    guard let g = GYM else { return ("", false) }
    g.booked = [:]
    g.ev = Double.random(in: 0..<1) < 0.5 ? Int.random(in: 0..<EVENTS.count) : nil
    g.money -= gymUpkeep()
    for f in g.roster {
        if f.inj > 0 { f.inj -= 1 }
        f.idle += 1
        if f.idle > 2 { f.morale = Int(clamp(Double(f.morale - 4), 0, 100)) }
    }
    for d in g.ladders.keys {
        var lad = g.ladders[d]!
        for _ in 0..<2 {
            let i = 1 + Int.random(in: 0..<max(1, lad.count - 2))
            if i + 1 < lad.count && gf(lad[i]) == nil && gf(lad[i + 1]) == nil && Double.random(in: 0..<1) < 0.35 {
                lad.swapAt(i, i + 1)
            }
        }
        g.ladders[d] = lad
    }
    if Double.random(in: 0..<1) < 0.5 && !g.fa.isEmpty {
        g.fa.remove(at: Int.random(in: 0..<g.fa.count))
        refillFA(6)
    }
    var note = results.isEmpty ? "A quiet week of training." : results.map { $0.line }.joined(separator: " ")
    if g.money < 0 { note += " The gym is in debt: win fights or release fighters!" }
    if g.money < -25000 { saveGym(); return (note, true) }
    g.week += 1
    if g.week > SEASON_WEEKS { note = gymEndSeason() + " " + note }
    saveGym()
    return (note, false)
}

private func gymEndSeason() -> String {
    guard let g = GYM else { return "" }
    let belts = g.ladders.keys.filter { d in if let top = g.ladders[d]?.first { return gf(top) != nil } else { return false } }.count
    var msg = "SEASON \(g.season) OVER: \(g.wins)-\(g.losses), \(belts) belt" + (belts == 1 ? "" : "s") + "."
    g.season += 1; g.week = 1; g.money += g.fans * 800
    for f in g.roster {
        f.age += 1
        if f.age >= 30 {
            let decay = 1 - Double(f.age - 29) * 0.006
            for k in ["power", "speed", "chin", "reach", "cardio"] {
                f.stats[k] = (f.stats[k] * decay * 10000).rounded() / 10000
            }
        }
        if f.age >= 35 && Double.random(in: 0..<1) < 0.4 {
            g.roster.removeAll { $0 === f }
            for d in g.ladders.keys { g.ladders[d]?.removeAll { $0 == f.id } }
            msg += " \(f.first) \(f.last) retired."
        }
    }
    g.fa = []; refillFA(6)
    gymNews(msg)
    return msg
}
