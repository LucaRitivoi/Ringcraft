import Foundation

// Port of "divisions and roster" and the spec/difficulty tables from "game modes".

let SKINS: [String: [Double]] = ["pale": [226, 186, 158], "fair": [206, 156, 122], "olive": [184, 138, 100], "tan": [160, 113, 78], "brown": [124, 84, 57], "deep": [88, 58, 42]]
let HAIRS: [String: [Double]] = ["black": [22, 16, 12], "dark": [38, 26, 18], "brown": [78, 52, 32], "light": [150, 112, 70], "red": [128, 58, 30], "grey": [120, 116, 110]]
let TRUNKS = ["#2f64c0", "#b3322b", "#1c1f24", "#e6b04a", "#2e8b57", "#7a3fb0", "#e9eef3", "#d76a1f", "#14707a", "#8a1c3a"]

/// Weight class sets build and baseline attributes: lighter = faster, heavier = harder hitting.
struct Division { var id: String, name: String, lb: Int, bulk: Double, base: FStats }
func base(_ p: Double, _ s: Double, _ c: Double, _ r: Double, _ ca: Double) -> FStats { FStats(power: p, speed: s, chin: c, reach: r, cardio: ca) }
let DIVS: [Division] = [
    Division(id: "fly", name: "Flyweight", lb: 125, bulk: 0.86, base: base(0.88, 1.1, 0.95, 0.97, 1.15)),
    Division(id: "fea", name: "Featherweight", lb: 145, bulk: 0.93, base: base(0.94, 1.06, 0.97, 0.99, 1.08)),
    Division(id: "lw", name: "Lightweight", lb: 155, bulk: 1, base: base(1, 1, 1, 1, 1)),
    Division(id: "ww", name: "Welterweight", lb: 170, bulk: 1.05, base: base(1.05, 0.98, 1.02, 1.01, 0.97)),
    Division(id: "mw", name: "Middleweight", lb: 185, bulk: 1.11, base: base(1.1, 0.95, 1.04, 1.03, 0.93)),
    Division(id: "hw", name: "Heavyweight", lb: 265, bulk: 1.24, base: base(1.24, 0.88, 1.06, 1.05, 0.82))]
func divOf(_ id: String) -> Division { DIVS.first { $0.id == id } ?? DIVS[2] }

let GRAP_BLURB: [String: [String]] = [
    "wrestler": ["Drags you to the mat and keeps you there.", "Relentless takedowns, heavy top pressure.", "Chain wrestler. Stop one shot and the next is already coming."],
    "bjj": ["Black belt. Every mistake on the mat ends in a tap.", "Pulls guard if he has to. Triangles, armbars, kimuras.", "Dangerous off his back, scary on top."],
    "mma": ["Can strike, can wrestle, can finish anywhere.", "No holes. Mixes takedowns into every combination.", "Well-rounded and hard to game-plan for."]]

/// Stable hash used all over the web game: `h=(h*31+charCode)%997` over the UTF-16 units of an id.
func idHash(_ id: String) -> Int { var h = 0; for u in id.utf16 { h = (h * 31 + Int(u)) % 997 }; return h }

/// champion first, then contenders #1..#15. Not everyone is a striker: a share of every division wrestles or hunts submissions
/// (one of the top four, and about a third of the rest); records get thinner further down the top 15.
let ROSTER: [String: [RosterEntry]] = {
    var out = ROSTER_RAW
    for k in out.keys {
        for i in out[k]!.indices {
            let h = idHash(out[k]![i].id)
            let g: String? = i == 3 ? "wrestler" : i == 4 ? "bjj" : (i >= 5 && h % 3 == 0) ? ["wrestler", "bjj", "mma"][h % 9 % 3] : nil
            if let g = g { out[k]![i].style = g; out[k]![i].blurb = GRAP_BLURB[g]![h % 3] }
        }
        for i in out[k]!.indices where i >= 5 {
            let h = idHash(out[k]![i].id)
            out[k]![i].rec = [13 - (i - 5) / 2 + (h % 3) - 1, 2 + (h % 4)]
        }
    }
    return out
}()

let STYLE_MOD: [String: [String: Double]] = [
    "counter": ["chin": 0.05, "speed": 0.01], "pressure": ["cardio": 0.15, "power": 0.03], "kicker": ["reach": 0.04, "speed": 0.02], "boxer": ["speed": 0.05],
    "brawler": ["power": 0.12, "speed": -0.04, "chin": 0.05, "cardio": -0.1], "sniper": ["reach": 0.07, "speed": 0.02], "wrestler": ["cardio": 0.12, "chin": 0.04, "speed": -0.02],
    "bjj": ["cardio": 0.08], "mma": ["cardio": 0.04, "speed": 0.01]]

func findFighter(_ id: String) -> (fd: RosterEntry, div: String, rank: Int)? {
    for k in ["fly", "fea", "lw", "ww", "mw", "hw"] { if let i = ROSTER[k]?.firstIndex(where: { $0.id == id }) { return (ROSTER[k]![i], k, i) } }
    return nil
}
func round3(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }
/// rank 0 = champion, 15 = bottom of the top 15: higher-ranked fighters are a little better at everything, and smarter.
func rosterStats(_ fd: RosterEntry, _ divId: String, _ rank: Int) -> FStats {
    let b = divOf(divId).base, m = STYLE_MOD[fd.style] ?? [:], rb = Double(15 - rank) / 15 * 0.09 - 0.02
    func f(_ v: Double, _ k: String) -> Double { round3((v + (m[k] ?? 0)) * (1 + rb)) }
    return FStats(power: f(b.power, "power"), speed: f(b.speed, "speed"), chin: f(b.chin, "chin"), reach: f(b.reach, "reach"), cardio: f(b.cardio, "cardio"))
}
func fullName(_ fd: RosterEntry) -> String { fd.first + " " + fd.last }
/// 0-100 for the tale-of-the-tape meters.
func statPct(_ v: Double, _ k: String) -> Int {
    let lo = ["power": 0.8, "speed": 0.82, "chin": 0.85, "reach": 0.9, "cardio": 0.7][k]!, hi = ["power": 1.45, "speed": 1.22, "chin": 1.2, "reach": 1.15, "cardio": 1.35][k]!
    return Int((clamp((v - lo) / (hi - lo), 0.05, 1) * 100).rounded())
}
let SKILL_BY_RANK: [Double] = (0..<16).map { round3(0.86 - Double($0) * 0.022) }          // champion .86 down to #15 .53

/// AI difficulty: how often he throws (pace = time between decisions), how well he reads you, and how hard he hits.
struct Difficulty { var name: String; var skill: Double; var react: Double; var aggr: Double; var pace: Double; var power: Double; var chin: Double }
let DIFF_ORDER = ["easy", "normal", "hard", "pro"]
let DIFF: [String: Difficulty] = [
    "easy": Difficulty(name: "Easy", skill: -0.45, react: 0.3, aggr: 0.72, pace: 1.8, power: 0.66, chin: 0.75),
    "normal": Difficulty(name: "Normal", skill: -0.28, react: 0.56, aggr: 0.88, pace: 1.32, power: 0.82, chin: 0.86),
    "hard": Difficulty(name: "Hard", skill: -0.19, react: 0.67, aggr: 0.96, pace: 1.16, power: 0.88, chin: 0.9),
    "pro": Difficulty(name: "Pro", skill: 0.18, react: 1.2, aggr: 1.5, pace: 0.6, power: 1.15, chin: 1.12)]
/// Game speed: the whole fight runs on this clock (strikes, footwork, the computer). The round clock stays in real seconds.
let SPEED_ORDER = ["relaxed", "standard", "arcade"]
let SPEEDS: [String: (name: String, k: Double)] = ["relaxed": ("Relaxed", 0.74), "standard": ("Standard", 0.85), "arcade": ("Arcade", 1)]
let UPG: [(String, String, String)] = [("power", "Power", "Hits harder, rocks him faster"), ("speed", "Hand speed", "Faster strikes and footwork"), ("chin", "Chin", "Takes more before going down"),
                                      ("cardio", "Cardio", "Stamina lasts longer, refills faster"), ("reach", "Reach", "A little more range on everything")]
/// Fighter traits: a small permanent edge that makes two men at the same rank feel different.
let TRAITS: [String: (name: String, txt: String)] = [
    "chin": ("Iron Chin", "Hard to knock out, but the damage adds up faster."), "cannon": ("Glass Cannon", "Big power, and a soft chin to go with it."),
    "cardio": ("Cardio Machine", "His gas tank lasts all night."), "reach": ("Long Frame", "More range on everything he throws."),
    "hands": ("Fast Hands", "Quicker shots, at the cost of a little power."), "heavy": ("Heavy Hands", "Real power, a little slower to get there.")]
let TRAIT_IDS = ["chin", "cannon", "cardio", "reach", "hands", "heavy"]            // object key order in the web game
func traitsForId(_ id: String, _ rank: Int) -> [String] {                          // stable per fighter, so a name always brings the same traits
    let h = idHash(id)
    var out = [TRAIT_IDS[h % TRAIT_IDS.count]]
    let t2 = TRAIT_IDS[(h >> 3) % TRAIT_IDS.count]
    if t2 != out[0] && (h % 3 == 0 || rank <= 1) { out.append(t2) }
    return out
}

// MARK: - specs

struct LookSpec { var skin: [Double]; var hair: [Double]; var beard: Bool; var bald: Bool; var trunks: String; var seed: Int }
struct FighterSpec {
    var id = "", name = "", full = "", nick = "", from = "", style = "", styleName = "", blurb = ""
    var rec: [Int] = [0, 0]
    var sig: AISig? = nil
    var traits: [String] = []
    var look = LookSpec(skin: SKINS["fair"]!, hair: HAIRS["black"]!, beard: false, bald: false, trunks: TRUNKS[0], seed: 7)
    var stats = FStats()
    var bulk = 1.0
    var skill = 0.7
    var div = "lw"
    var stamPen = 0.0, wear = 0.0
    var gx: [String: Double]? = nil
}
func rosterLook(_ fd: RosterEntry) -> LookSpec {
    LookSpec(skin: SKINS[fd.skin]!, hair: HAIRS[fd.hair]!, beard: fd.beard, bald: fd.bald, trunks: TRUNKS[fd.tr], seed: fd.id.count * 37 + Int(fd.id.utf16.first ?? 0))
}
func rosterSpec(_ id: String) -> FighterSpec {
    let r = findFighter(id)!, fd = r.fd, rk = r.rank
    var s = FighterSpec()
    s.id = id; s.name = fd.last.uppercased(); s.full = fullName(fd); s.nick = fd.nick; s.from = fd.from; s.style = fd.style; s.styleName = STYLES[fd.style]!.name; s.blurb = fd.blurb
    s.rec = [fd.rec[0], fd.rec[1]]
    s.sig = sigFor(id, fd.style); s.traits = traitsForId(id, rk); s.look = rosterLook(fd); s.stats = rosterStats(fd, r.div, rk)
    s.bulk = divOf(r.div).bulk * (fd.style == "brawler" ? 1.04 : fd.style == "sniper" ? 0.96 : 1); s.skill = SKILL_BY_RANK[rk]; s.div = r.div
    return s
}

/// The match about to be fought (`game.match`).
final class MatchSpec {
    var p: FighterSpec, e: FighterSpec
    var rounds = 3
    var title = false
    var mode = "menu"                  // menu, career, career2, gym, vs, tut
    var camp: String? = nil
    var org: String? = nil
    var rival = false
    var gymId: String? = nil
    init(p: FighterSpec, e: FighterSpec) { self.p = p; self.e = e }
}
func defaultMatch() -> MatchSpec {
    var p = rosterSpec("brooks"); p.name = "YOU"
    return MatchSpec(p: p, e: rosterSpec("volkov"))
}
