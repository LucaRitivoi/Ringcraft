import Foundation

// Port of "CAREER: one fighter, from the regional scene to a world title" and "HALL OF FAME".

let ORG: [String: (name: String, short: String)] = [
    "IC": ("Iron Circuit", "IC"),
    "PG": ("The Proving Ground", "PG"),
    "RFC": ("Ringcraft FC", "RFC"),
]
let CSTYLES = ["counter", "pressure", "kicker", "boxer", "brawler", "sniper", "wrestler", "bjj", "mma"]
let UPG2: [(String, String, String)] = [
    ("power", "Power", "Hits harder, rocks him faster"),
    ("speed", "Speed", "Faster strikes and footwork"),
    ("chin", "Chin", "Takes more before going down"),
    ("cardio", "Cardio", "Stamina lasts longer"),
    ("reach", "Reach", "A little more range"),
    ("wrestling", "Wrestling", "Better takedowns and takedown defence"),
    ("jiujitsu", "Jiu-jitsu", "Tighter submissions, better escapes"),
]

let CAMPS: [(id: String, name: String, txt: String)] = [
    ("balanced", "Balanced camp", "A bit of everything. No surprises."),
    ("striking", "Striking camp", "+5% power and hand speed for this fight."),
    ("wrestling", "Wrestling camp", "+12% takedowns and takedown defence for this fight."),
    ("cardio", "Conditioning camp", "+12% cardio for this fight."),
    ("study", "Study his tape", "You know his habits: he reacts slower to you, and you see his signature coming."),
]

struct CampIntensity { var id, name, txt: String; var stamPen = 0.0, wear = 0.0, power = 0.0, cardio = 0.0 }
let CAMPK: [CampIntensity] = [
    CampIntensity(id: "light", name: "Light camp", txt: "Little work done: you walk in fresh, but the tank runs dry early.", stamPen: 14),
    CampIntensity(id: "normal", name: "Normal camp", txt: "Solid, balanced work. No surprises."),
    CampIntensity(id: "hard", name: "Hard camp", txt: "Big gains, but you may walk in with a niggle and less gas.", stamPen: 6, wear: 10, power: 0.05, cardio: 0.07),
]

struct EventOpt { var label: String; var fans = 0; var morale = 0; var pts = 0; var wear = 0.0; var money = 0 }
struct DilemmaEvent { var t: String; var q: String; var opts: [EventOpt] }
let EVENTS: [DilemmaEvent] = [
    DilemmaEvent(t: "Trash talk", q: "Was heard running his mouth about the next opponent. The clip has 200,000 views.",
                 opts: [EventOpt(label: "Apologise", fans: -3, morale: 8, pts: 1), EventOpt(label: "Double down", fans: 6, morale: -4, wear: 8)]),
    DilemmaEvent(t: "Short notice", q: "A fight is offered on three weeks notice. Short camp, decent money.",
                 opts: [EventOpt(label: "Take it", fans: 5, morale: -5, wear: 14, money: 12000), EventOpt(label: "Turn it down", fans: -2, morale: 4)]),
    DilemmaEvent(t: "Sponsor week", q: "A local brand wants him in a commercial. It pays, but it eats a training week.",
                 opts: [EventOpt(label: "Shoot it", fans: 4, pts: -1, money: 9000), EventOpt(label: "Stay in the gym", morale: 3, pts: 2)]),
    DilemmaEvent(t: "Late again", q: "He came to the gym late three times this week. The team has noticed.",
                 opts: [EventOpt(label: "Fine him and talk", morale: -8, pts: 1), EventOpt(label: "Let it go", fans: -1, morale: 5)]),
]

struct SavedStats: Codable {
    var power = 1.0, speed = 1.0, chin = 1.0, reach = 1.0, cardio = 1.0
    subscript(k: String) -> Double {
        get {
            switch k {
            case "power": return power; case "speed": return speed; case "chin": return chin; case "reach": return reach; default: return cardio
            }
        }
        set {
            switch k {
            case "power": power = newValue; case "speed": speed = newValue; case "chin": chin = newValue; case "reach": reach = newValue; default: cardio = newValue
            }
        }
    }
}

struct SavedLook: Codable { var skin: String; var hair: String; var beard: Bool; var bald: Bool; var tr: Int }

final class PoolFighter: Codable {
    var id: String, first: String, last: String, nick: String, from: String, div: String, style: String
    var age: Int
    var stats: SavedStats
    var base: SavedStats
    var pot: Double
    var pts = 0
    var rec: [Int]
    var ko = 0
    var morale = 70
    var salary = 0
    var contract = 0
    var inj = 0
    var idle = 0
    var look: SavedLook
    var traits: [String]
    var org: String? = nil
    var skill = 0.6
    var ask = 0
    var fee = 0
    init(id: String, first: String, last: String, nick: String, from: String, div: String, style: String, age: Int,
         stats: SavedStats, base: SavedStats, pot: Double, rec: [Int], look: SavedLook, traits: [String]) {
        self.id = id; self.first = first; self.last = last; self.nick = nick; self.from = from; self.div = div
        self.style = style; self.age = age; self.stats = stats; self.base = base; self.pot = pot; self.rec = rec
        self.look = look; self.traits = traits
    }
}

struct CarOffer: Codable {
    var id: String, org: String, rounds: Int, title: Bool, why: String
    var rival: Bool = false
    var main: Bool = false
}
struct CarRival: Codable { var w = 0, l = 0, last = 0, heat = 0 }
struct CarHistory: Codable { var opp: String, org: String, win: Bool, how: String, rd: Int, title: Bool }
struct WLRec: Codable { var w = 0, l = 0 }

final class RFCState: Codable {
    var ladder: [String] = []
    var unr: [String] = []
    var wins = 0, streak = 0, lstreak = 0, finStreak = 0, titleCd = 0, defenses = 0, belts = 0
    var lastWin = false, lastFinish = false
    var rematchOk: String? = nil
    var divBelts: [String] = []
}

final class CareerSave: Codable {
    var v = 2
    var name: String, nick: String, div: String, style: String, skin: String, hair: String
    var beard: Bool, bald: Bool, tr: Int
    var ups: [String: Int] = [:]
    var pts = 2, w = 0, l = 0, ko = 0, sub = 0
    var stage = "PG"
    var age = 24.0
    var camp = "balanced", campK = "normal"
    var fans = 0, cash = 0
    var ev: Int? = nil
    var wear = 0.0
    var rivals: [String: CarRival] = [:]
    var icPts = 0.0, icStreak = 0, pgTries = 0
    var recent: [String] = []
    var recs: [String: WLRec] = [:]
    var history: [CarHistory] = []
    var pool: [String: PoolFighter] = [:]
    var ic: [String] = []
    var next: CarOffer? = nil
    var fights = 0
    var news: [String] = []
    var rfc = RFCState()
    var declined = false
    var agedMsg = false, retMsg = false
    var undisputed = false, victory = false

    init(name: String, nick: String, div: String, style: String, skin: String, hair: String, beard: Bool, bald: Bool, tr: Int) {
        self.name = name; self.nick = nick; self.div = div; self.style = style
        self.skin = skin; self.hair = hair; self.beard = beard; self.bald = bald; self.tr = tr
    }
}

struct HOFEntry: Codable, Identifiable {
    var id = UUID()
    var name: String, nick: String, div: String, w: Int, l: Int, ko: Int, sub: Int, cash: Int, fans: Int, belts: Int, defs: Int, age: Int
}

var CAR: CareerSave? = {
    guard let s = Store.json("career2", as: CareerSave.self), s.v == 2 else { return nil }
    return s
}()
func saveCar() { Store.setJSON("career2", CAR) }

var HOF: [HOFEntry] = { Store.json("hof", as: [HOFEntry].self) ?? [] }()
func saveHOF() { Store.setJSON("hof", HOF) }

struct CarDraft {
    var name = "", nick = "", div = "lw", style = "mma", skin = "fair", hair = "dark", beard = false, bald = false, tr = 0
}
var CC2 = CarDraft()

// MARK: - Fighter generation & specs

private let NICKS = ["The Hammer", "Lights Out", "Smooth", "Iron", "Tornado", "The Kid", "Razor", "Ice", "Bulldog", "Hitman",
                     "Thunder", "The Ghost", "Rocket", "Wolf", "Silk", "Viper", "Brick", "The Machine", "Showtime", "Blaze",
                     "Anvil", "Spider", "Cobra", "Mad Dog", "The Saint", "Sparky", "Tank", "Flash", "Bones", "Ace"]

private struct CountryPool { var from: String; var first: [String]; var last: [String]; var skin: [String]; var hair: [String] }
private let POOLS: [CountryPool] = {
    var m: [String: (Set<String>, Set<String>, Set<String>, Set<String>)] = [:]
    for d in ROSTER.values {
        for f in d {
            var e = m[f.from] ?? (Set(), Set(), Set(), Set())
            e.0.insert(f.first); e.1.insert(f.last); e.2.insert(f.skin); e.3.insert(f.hair)
            m[f.from] = e
        }
    }
    return m.map { CountryPool(from: $0.key, first: Array($0.value.0), last: Array($0.value.1), skin: Array($0.value.2), hair: Array($0.value.3)) }
}()
private let TAKEN_NAMES: Set<String> = {
    var s = Set<String>()
    for d in ROSTER.values { for f in d { s.insert(f.first + " " + f.last) } }
    return s
}()

func money(_ n: Int) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.locale = Locale(identifier: "en_US")
    return "$" + (f.string(from: NSNumber(value: n)) ?? "\(n)")
}

func newPoolFighter(_ div: String, _ lvl: Double, existing: [PoolFighter] = []) -> PoolFighter {
    let st = pick(Array(STYLES.keys))
    var p = pick(POOLS), first = "", last = "", tries = 0
    repeat {
        p = pick(POOLS); first = pick(p.first); last = pick(p.last); tries += 1
    } while (TAKEN_NAMES.contains(first + " " + last) || existing.contains { $0.first == first && $0.last == last }) && tries < 40
    let b = divOf(div).base, m = STYLE_MOD[st] ?? [:], q = lvl + rnd(-0.04, 0.04)
    var stOut = SavedStats()
    func baseStat(_ k: String) -> Double {
        switch k {
        case "power": return b.power; case "speed": return b.speed; case "chin": return b.chin; case "reach": return b.reach; default: return b.cardio
        }
    }
    for k in ["power", "speed", "chin", "reach", "cardio"] {
        stOut[k] = ((baseStat(k) + (m[k] ?? 0)) * (q + rnd(-0.03, 0.03)) * 1000).rounded() / 1000
    }
    let age = Int(rnd(21, 31).rounded())
    let pot = (clamp(rnd(0.2, 1) * (age < 25 ? 1.15 : age > 29 ? 0.7 : 1), 0, 1) * 100).rounded() / 100
    let id = "g" + String(Int.random(in: 100000...999999))
    let f = PoolFighter(
        id: id, first: first, last: last, nick: pick(NICKS), from: p.from, div: div, style: st, age: age,
        stats: stOut, base: stOut, pot: pot, rec: [Int(rnd(3, 9).rounded()), Int(rnd(0, 3).rounded())],
        look: SavedLook(skin: pick(p.skin), hair: pick(p.hair), beard: Double.random(in: 0..<1) < 0.35, bald: Double.random(in: 0..<1) < 0.2, tr: Int(rnd(0, 10))),
        traits: traitsForId(id, 3)
    )
    f.salary = Int((1000 + pow(Double(ovr(f)) / 100, 4) * 30000).rounded())
    return f
}

func ovr(_ div: String, _ stats: SavedStats) -> Int {
    let b = divOf(div).base
    let s = stats.power / b.power + stats.speed / b.speed + stats.chin / b.chin + stats.reach / b.reach + stats.cardio / b.cardio
    return Int(clamp((40 + (s / 5 - 0.86) * 260).rounded(), 35, 99))
}
func ovr(_ f: PoolFighter) -> Int { ovr(f.div, f.stats) }
func rosterOvr(_ id: String) -> Int {
    guard let r = findFighter(id) else { return 60 }
    let st = rosterStats(r.fd, r.div, r.rank)
    return ovr(r.div, SavedStats(power: st.power, speed: st.speed, chin: st.chin, reach: st.reach, cardio: st.cardio))
}

func carAge() -> Int {
    guard let c = CAR else { return 24 }
    return Int(floor(c.age))
}

func rk(_ i: Int) -> String { i == 0 ? "Champion" : "#\(i)" }

private func genPool(_ c: CareerSave, _ div: String, _ n: Int, _ lvl0: Double, _ lvl1: Double, _ org: String, _ skill0: Double, _ skill1: Double) -> [String] {
    var out: [String] = []
    for i in 0..<n {
        let t = Double(i) / Double(max(1, n - 1))
        let f = newPoolFighter(div, lerp(lvl0, lvl1, t))
        f.org = org
        f.skill = (lerp(skill0, skill1, t) * 1000).rounded() / 1000
        f.rec = [Int(rnd(3, 10).rounded()) + (org == "RFC" ? 4 : 0), Int(rnd(0, 4).rounded())]
        c.pool[f.id] = f
        out.append(f.id)
    }
    return out
}

func cSpec(_ id: String) -> FighterSpec {
    if id == "you" { return youSpec() }
    if let p = CAR?.pool[id] {
        var s = FighterSpec()
        s.id = id; s.name = p.last.uppercased(); s.full = p.first + " " + p.last; s.nick = p.nick; s.from = p.from
        s.style = p.style; s.styleName = STYLES[p.style]?.name ?? p.style; s.rec = p.rec
        s.sig = sigFor(id, p.style); s.traits = p.traits
        s.look = LookSpec(skin: SKINS[p.look.skin]!, hair: HAIRS[p.look.hair]!, beard: p.look.beard, bald: p.look.bald, trunks: TRUNKS[p.look.tr % TRUNKS.count], seed: id.count * 13 + 7)
        s.stats = FStats(power: p.stats.power, speed: p.stats.speed, chin: p.stats.chin, reach: p.stats.reach, cardio: p.stats.cardio)
        s.bulk = divOf(p.div).bulk; s.div = p.div; s.skill = p.skill
        return s
    }
    var s = rosterSpec(id)
    if let r = CAR?.recs[id] { s.rec = [s.rec[0] + r.w, s.rec[1] + r.l] }
    if let rkIdx = CAR?.rfc.ladder.firstIndex(of: id), rkIdx < SKILL_BY_RANK.count { s.skill = SKILL_BY_RANK[rkIdx] }
    return s
}

func youSpec() -> FighterSpec {
    guard let c = CAR else { return defaultMatch().p }
    let b = divOf(c.div).base, m = STYLE_MOD[c.style] ?? [:]
    let age = carAge(), dec = age > 32 ? max(0.8, 1 - 0.014 * Double(age - 32)) : 1.0
    func calc(_ baseVal: Double, _ key: String, _ scaleAge: Bool) -> Double {
        let up = Double(c.ups[key] ?? 0)
        return round3((baseVal + (m[key] ?? 0)) * (0.96 + up * 0.035) * (scaleAge ? dec : 1))
    }
    let last = (c.name.trimmingCharacters(in: .whitespaces).split(whereSeparator: { $0.isWhitespace }).last.map(String.init) ?? "YOU").uppercased()
    var s = FighterSpec()
    s.id = "you"; s.name = String(last.prefix(12)); s.full = c.name; s.nick = c.nick
    s.style = c.style; s.styleName = STYLES[c.style]?.name ?? c.style; s.rec = [c.w, c.l]
    s.look = LookSpec(skin: SKINS[c.skin]!, hair: HAIRS[c.hair]!, beard: c.beard, bald: c.bald, trunks: TRUNKS[c.tr % TRUNKS.count], seed: 7)
    s.stats = FStats(power: calc(b.power, "power", false), speed: calc(b.speed, "speed", true), chin: calc(b.chin, "chin", true), reach: calc(b.reach, "reach", false), cardio: calc(b.cardio, "cardio", true))
    s.bulk = divOf(c.div).bulk; s.div = c.div
    s.gx = ["grap": 1 + 0.045 * Double(c.ups["wrestling"] ?? 0), "tdd": 1 + 0.045 * Double(c.ups["wrestling"] ?? 0), "sub": 1 + 0.06 * Double(c.ups["jiujitsu"] ?? 0)]
    return s
}

func carNews(_ t: String) {
    guard let c = CAR else { return }
    c.news.insert(t, at: 0)
    if c.news.count > 8 { c.news = Array(c.news.prefix(8)) }
}

func carNew() {
    let d = CC2
    let nm = d.name.trimmingCharacters(in: .whitespaces)
    let nk = d.nick.trimmingCharacters(in: .whitespaces)
    let c = CareerSave(name: String((nm.isEmpty ? "The Prospect" : nm).prefix(22)), nick: String(nk.prefix(18)),
                       div: d.div, style: d.style, skin: d.skin, hair: d.hair, beard: d.beard, bald: d.bald, tr: d.tr)
    c.rfc.ladder = ROSTER[d.div]!.map { $0.id }
    c.rfc.unr = genPool(c, d.div, 14, 0.9, 0.96, "RFC", 0.5, 0.6)
    c.ic = genPool(c, d.div, 10, 0.8, 0.9, "IC", 0.38, 0.52)
    CAR = c
    carNews("You sign with a management team. They got you a spot on The Proving Ground: finish your man in the first round and Ringcraft FC signs you on the spot.")
    saveCar()
}

// MARK: - Matchmaking

func carOffer(force: Bool = false) -> CarOffer {
    let c = CAR!
    if let n = c.next, !force { return n }
    let o: CarOffer
    if c.stage == "PG" {
        let id = genPool(c, c.div, 1, 0.92, 0.92, "PG", 0.55, 0.55)[0]
        c.pool[id]?.rec = [Int(rnd(5, 9).rounded()), Int(rnd(0, 2).rounded())]
        o = CarOffer(id: id, org: "PG", rounds: 3, title: false, why: "Contract on the line: finish him in round one.")
    } else if c.stage == "IC" {
        let pool = c.ic.filter { !c.recent.contains($0) }
        let sliceCount = min(pool.count, 4 + c.icStreak * 2)
        let id = pool.isEmpty ? pick(c.ic) : pick(Array(pool.prefix(sliceCount)))
        o = CarOffer(id: id, org: "IC", rounds: 3, title: false, why: "Win big and the big show will hear about it.")
    } else {
        o = rfcOffer()
    }
    c.next = o
    saveCar()
    return o
}

private func rfcOffer() -> CarOffer {
    let c = CAR!, R = c.rfc, L = R.ladder, me = L.firstIndex(of: "you") ?? -1, rec = c.recent
    func ok(_ i: Int) -> Bool { i >= 0 && i < L.count && L[i] != "you" && !rec.contains(L[i]) }
    if me == 0 {
        if let rm = R.rematchOk, let ri = L.firstIndex(of: rm), ri > 0, ri <= 3 {
            return CarOffer(id: rm, org: "RFC", rounds: 5, title: true, why: "Immediate rematch: the first one was too close to call.")
        }
        for i in 1...min(6, L.count - 1) where ok(i) {
            return CarOffer(id: L[i], org: "RFC", rounds: 5, title: true, why: "Title defence against the \(rk(i)) contender.")
        }
    }
    if me > 0 {
        if R.titleCd == 0 && ((me <= 3 && R.streak >= 2) || (me == 1 && R.streak >= 1)) && L[0] != "you" {
            return CarOffer(id: L[0], org: "RFC", rounds: 5, title: true, why: "TITLE SHOT. You earned it: \(rk(me)) on a \(R.streak)-fight streak.")
        }
        for (id, r) in c.rivals {
            if let i = L.firstIndex(of: id), r.l > r.w && R.lastWin && i > 0 && abs(i - me) <= 4 && rec.first != id && Double.random(in: 0..<1) < 0.45 {
                return CarOffer(id: id, org: "RFC", rounds: min(i, me) <= 5 ? 5 : 3, title: false, why: "REVENGE. \(cSpec(id).full) beat you last time. The fans want the rematch, and so do you.", rival: true)
            }
        }
        let target: Int
        if R.lastWin { target = max(1, me - (R.lastFinish ? 2 + Int.random(in: 0..<3) : 1 + Int.random(in: 0..<2))) }
        else { target = min(15, me + 1 + Int.random(in: 0..<3)) }
        for d in [0, -1, 1, -2, 2, -3, 3, 4, -4, 5] {
            let i = target + d
            if i >= 1 && ok(i) {
                let why = R.lastWin ? (i < me ? "A step up: \(rk(i)). Win and you take his spot." : "Stay busy against \(rk(i)).") : "Coming off a loss, they give you \(rk(i)) to get back on track."
                return CarOffer(id: L[i], org: "RFC", rounds: min(i, me) <= 5 ? 5 : 3, title: false, why: why, main: min(i, me) <= 5)
            }
        }
    }
    for (id, r) in c.rivals where r.l > r.w && R.lastWin && R.unr.contains(id) && rec.first != id && Double.random(in: 0..<1) < 0.45 {
        return CarOffer(id: id, org: "RFC", rounds: 3, title: false, why: "REVENGE. \(cSpec(id).full) beat you last time. Run it back.", rival: true)
    }
    let due = (R.wins >= 3 && R.streak >= 2) || (R.wins >= 2 && R.finStreak >= 2)
    if due && Double.random(in: 0..<1) < 0.7 {
        let cand = [15, 14, 13, 12].filter { ok($0) }
        if !cand.isEmpty {
            let i = pick(cand)
            return CarOffer(id: L[i], org: "RFC", rounds: 3, title: false, why: "Your first ranked opponent: beat \(rk(i)) and you are in the top 15.")
        }
    }
    let un = R.unr.filter { !rec.contains($0) }
    let id = un.isEmpty ? pick(R.unr) : pick(Array(un.prefix(8)))
    return CarOffer(id: id, org: "RFC", rounds: 3, title: false, why: R.wins == 0 ? "Your Ringcraft FC debut. Make a statement." : "Another unranked test. Build the streak.")
}

private func placeYou(_ i: Int) {
    guard let c = CAR else { return }
    var L = c.rfc.ladder
    L.removeAll { $0 == "you" }
    L.insert("you", at: min(i, L.count))
    while L.count > 16 {
        let out = L.removeLast()
        if out != "you" { c.rfc.unr.insert(out, at: 0) }
    }
    c.rfc.ladder = L
}

private func dropOut() {
    guard let c = CAR else { return }
    var L = c.rfc.ladder
    if let at = L.firstIndex(of: "you") {
        L.remove(at: at)
        if !c.rfc.unr.isEmpty { L.append(c.rfc.unr.removeFirst()) }
    }
    c.rfc.ladder = L
}

private func rfcChurn() {
    guard let c = CAR else { return }
    var L = c.rfc.ladder
    for _ in 0..<3 {
        let i = 1 + Int.random(in: 0..<max(1, min(13, L.count - 2)))
        if i + 1 < L.count && L[i] != "you" && L[i + 1] != "you" && Double.random(in: 0..<1) < 0.5 { L.swapAt(i, i + 1) }
    }
    if L.count > 1 && L[0] != "you" && L[1] != "you" && Double.random(in: 0..<1) < 0.07 {
        L.swapAt(0, 1)
        carNews("\(cSpec(L[0]).full) wins the \(divOf(c.div).name) title from \(cSpec(L[1]).full).")
    }
    if Double.random(in: 0..<1) < 0.25, !c.rfc.unr.isEmpty {
        let i = 13 + Int.random(in: 0..<3)
        if i < L.count && L[i] != "you" {
            let nu = c.rfc.unr.removeFirst()
            c.rfc.unr.append(L[i])
            L[i] = nu
        }
    }
    c.rfc.ladder = L
}

func carResult(_ win: Bool, _ how: String, _ rd: Int) -> String {
    guard let c = CAR, let o = c.next else { return "" }
    let oid = o.id, finish = how != "decision", R = c.rfc
    let D = game.dec
    let wide = D != nil && !D!.J.isEmpty && D!.J.allSatisfy { abs($0.p - $0.e) >= 3 }
    let split = D != nil && (D!.how.contains("split") || D!.how.contains("majority"))
    c.fights += 1; c.age += 0.45
    c.recent.insert(oid, at: 0)
    if c.recent.count > 4 { c.recent = Array(c.recent.prefix(4)) }
    var rv = c.rivals[oid] ?? CarRival()
    if win { rv.w += 1 } else { rv.l += 1 }
    rv.last = c.fights
    rv.heat = (!win || split) ? rv.heat + 1 : max(0, rv.heat - 1)
    c.rivals[oid] = rv

    if win { c.w += 1; if how == "Submission" { c.sub += 1 } else if finish { c.ko += 1 } } else { c.l += 1 }
    if let p = c.pool[oid] {
        if win { p.rec[1] += 1 } else { p.rec[0] += 1 }
    } else {
        var wr = c.recs[oid] ?? WLRec()
        if win { wr.l += 1 } else { wr.w += 1 }
        c.recs[oid] = wr
    }
    c.pts += 1 + (win && finish ? 1 : 0) + (win && o.title ? 2 : 0)
    let purseBase = o.org == "RFC" ? (o.title ? 60000.0 : 26000.0) : o.org == "IC" ? 8000.0 : 4000.0
    let earn = Int((purseBase * (win ? 1.0 : 0.45) * (1 + Double(c.fans) / 200)).rounded())
    c.cash += earn
    c.fans = max(0, c.fans + (win ? (finish ? 4 : 2) + (o.title ? 8 : 0) : -1))
    let res = (win ? "W " : "L ") + (finish ? "\(how) R\(rd)" : (D?.how ?? "decision"))
    c.history.insert(CarHistory(opp: cSpec(oid).full, org: o.org, win: win, how: how, rd: rd, title: o.title), at: 0)
    if c.history.count > 14 { c.history = Array(c.history.prefix(14)) }

    var note = ""
    if o.org == "PG" {
        let signed = win && ((finish && rd == 1) ? true : finish ? Double.random(in: 0..<1) < 0.45 : wide ? Double.random(in: 0..<1) < 0.15 : false)
        if signed {
            c.stage = "RFC"
            note = (finish && rd == 1 ? "First-round finish! " : "") + "Ringcraft FC offers you a contract on the spot. Welcome to the big show: you start unranked."
            carNews("SIGNED: \(c.name) earns a Ringcraft FC contract on The Proving Ground.")
        } else {
            c.stage = "IC"; c.icPts = 0; c.icStreak = 0
            note = win ? "You won, but it was not enough for a contract: they wanted a first-round finish. Back to the Iron Circuit to build your case."
                       : "A loss on the big stage. You head to the Iron Circuit to rebuild."
        }
    } else if o.org == "IC" {
        if win { c.icStreak += 1; c.icPts += finish ? 2 : wide ? 1.5 : 1 } else { c.icStreak = 0; c.icPts = max(0, c.icPts - 2) }
        if c.icPts >= 4 {
            c.stage = "RFC"
            note = "The phone rings: Ringcraft FC wants you. Your Iron Circuit run earned a call-up. You start unranked."
            carNews("CALL-UP: \(c.name) signs with Ringcraft FC after a run on the Iron Circuit.")
        } else if win && c.icStreak >= 2 && c.pgTries < 2 && Double.random(in: 0..<1) < 0.5 {
            c.stage = "PG"; c.pgTries += 1
            note = "Your run got noticed: you are invited back to The Proving Ground for another shot at a contract."
        } else {
            let ptsStr = c.icPts.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(c.icPts))" : String(format: "%.1f", c.icPts)
            note = win ? (finish ? "Statement win. " : "A win, but they want to see finishes. ") + "Call-up meter: \(min(4, c.icPts)) / 4."
                       : "A setback. The scouts want decisive wins. Call-up meter: \(ptsStr) / 4."
        }
    } else {
        let me = R.ladder.firstIndex(of: "you") ?? -1
        let oi = R.ladder.firstIndex(of: oid) ?? -1
        R.lastWin = win; R.lastFinish = win && finish
        if win { R.wins += 1; R.streak += 1; R.lstreak = 0; R.finStreak = finish ? R.finStreak + 1 : 0; if R.titleCd > 0 { R.titleCd -= 1 } }
        else { R.streak = 0; R.lstreak += 1; R.finStreak = 0 }
        R.rematchOk = nil
        if o.title {
            if win {
                if me == 0 {
                    R.defenses += 1
                    note = "Title defended" + (R.defenses > 1 ? " (\(R.defenses) defences)" : "") + "."
                } else {
                    placeYou(0); R.belts += 1; R.defenses = 0
                    note = "AND NEW! You are the Ringcraft FC \(divOf(c.div).name) champion!"
                    carNews("\(c.name) wins the \(divOf(c.div).name) title.")
                    if !R.divBelts.contains(c.div) { R.divBelts.append(c.div) }
                    if R.divBelts.count >= DIVS.count && !c.undisputed { c.undisputed = true; c.victory = true }
                }
            } else if me == 0 {
                if let idx = R.ladder.firstIndex(of: oid) { R.ladder.remove(at: idx) }
                R.ladder.insert(oid, at: 0)
                placeYou(min(15, finish ? 2 : 1))
                R.titleCd = 2
                if split { R.rematchOk = oid }
                note = "You lose the belt to \(cSpec(oid).full). " + (split ? "It was close enough that a rematch could be next." : "You will need wins before another shot.")
            } else {
                R.titleCd = 2
                if me > 0 && finish { placeYou(min(15, me + 1)) }
                note = "Came up short in the title fight. No immediate rematch: you will need two wins to earn another shot."
            }
        } else if win {
            if oi > 0 && (me < 0 || me > oi) { placeYou(finish ? oi : min(15, oi + (me < 0 ? 1 : 0))) }
            else if oi > 0 && finish && me > 1 { placeYou(me - 1) }
            else if me < 0 && R.wins >= 4 && R.streak >= 3 { placeYou(15) }
            let nowIdx = R.ladder.firstIndex(of: "you") ?? -1
            note = nowIdx < 0 ? "Win number \(R.wins) in Ringcraft FC. Keep stacking them to get a ranked opponent."
                : (nowIdx < me || me < 0) ? "You move up to \(rk(nowIdx)) in the rankings." : "You hold \(rk(nowIdx))."
        } else {
            if me > 0 {
                let lower = oi < 0 || oi > me
                if lower && oi > 0 { R.ladder[me] = oid; R.ladder[oi] = "you" }
                let cur = R.ladder.firstIndex(of: "you") ?? me
                placeYou(min(15, cur + 1))
                let after = R.ladder.firstIndex(of: "you") ?? 15
                if R.lstreak >= 2 && after >= 12 { dropOut(); note = "Two losses in a row: you fall out of the rankings." }
                else { note = "You slip to \(rk(after))." }
            } else if R.lstreak >= 3 || (R.wins == 0 && R.lstreak >= 2) {
                c.stage = "IC"; c.icPts = 0; c.icStreak = 0
                note = "Ringcraft FC releases you after the losing streak. Back to the Iron Circuit: win your way back."
                carNews("\(c.name) is released by Ringcraft FC.")
            } else {
                note = "A loss as an unranked fighter. One more bad night could cost you your contract."
            }
        }
        rfcChurn()
    }
    let age = carAge()
    if age == 33 && !c.agedMsg { c.agedMsg = true; note += " At 33 your body is starting to feel the miles: speed, chin and cardio will slowly fade from here." }
    if age >= 37 && !c.retMsg { c.retMsg = true; note += " Thirty-seven. People are asking how long you will keep going." }
    c.camp = "balanced"; c.next = nil; c.wear = 0
    if Double.random(in: 0..<1) < 0.55 { c.ev = Int.random(in: 0..<EVENTS.count) }
    saveCar()
    return "\(note) (\(res)) · \(money(earn))"
}

func carEventPick(_ i: Int) -> String? {
    guard let c = CAR, let evIdx = c.ev, evIdx < EVENTS.count else { return nil }
    let e = EVENTS[evIdx], o = e.opts[i]
    c.fans = max(0, c.fans + o.fans); c.pts = max(0, c.pts + o.pts); c.cash = max(0, c.cash + o.money)
    if o.wear != 0 { c.wear += o.wear }
    c.ev = nil
    carNews("\(e.t): \(o.label).")
    saveCar()
    return "“\(e.t)” — you chose: \(o.label)."
}

func carMoveUp(_ nd: String) {
    guard let c = CAR else { return }
    let R = c.rfc
    c.div = nd
    R.ladder = ROSTER[nd]!.map { $0.id }
    R.ladder.insert("you", at: min(8, R.ladder.count))
    R.unr = genPool(c, nd, 14, 0.9, 0.96, "RFC", 0.5, 0.6)
    R.wins = 0; R.streak = 0; R.lstreak = 0; R.finStreak = 0; R.titleCd = 0; R.rematchOk = nil; R.defenses = 0
    c.recent = []; c.next = nil; c.camp = "balanced"; c.campK = "normal"
    saveCar()
}

func carMatch() -> MatchSpec {
    let c = CAR!, o = carOffer()
    var p = youSpec()
    let cp = c.camp
    if cp == "striking" { p.stats.power *= 1.05; p.stats.speed *= 1.05 }
    else if cp == "cardio" { p.stats.cardio *= 1.12 }
    else if cp == "wrestling" {
        var gx = p.gx ?? [:]
        gx["grap"] = (gx["grap"] ?? 1) * 1.12
        gx["tdd"] = (gx["tdd"] ?? 1) * 1.12
        p.gx = gx
    }
    if let ck = CAMPK.first(where: { $0.id == c.campK }) {
        if ck.power != 0 { p.stats.power *= 1 + ck.power }
        if ck.cardio != 0 { p.stats.cardio *= 1 + ck.cardio }
        if ck.stamPen != 0 { p.stamPen = ck.stamPen }
        let wear = ck.wear + c.wear
        if wear != 0 { p.wear = wear }
    }
    let m = MatchSpec(p: p, e: cSpec(o.id))
    m.rounds = o.rounds; m.title = o.title; m.mode = "career2"; m.org = o.org; m.camp = cp; m.rival = o.rival
    return m
}

func retireToHOF(_ c: CareerSave) {
    HOF.insert(HOFEntry(name: c.name, nick: c.nick, div: c.div, w: c.w, l: c.l, ko: c.ko, sub: c.sub,
                        cash: c.cash, fans: c.fans, belts: c.rfc.belts, defs: c.rfc.defenses, age: carAge()), at: 0)
    if HOF.count > 60 { HOF = Array(HOF.prefix(60)) }
    saveHOF()
    CAR = nil
    Store.set("career2", nil)
}
