import Foundation

struct Popup { var x: Double, y: Double, z: Double; var txt: String; var col: String; var t = 0.0 }
struct Particle {
    var x: Double, y: Double, z: Double
    var vx: Double, vy: Double, vz: Double
    var life: Double, t = 0.0, sz: Double
    var kind: Int
    var blk: Bool
}

/// The global `game` object of the web game.
final class GameState {
    var state = "menu"
    var round = 1
    var time = ROUND_T
    var hitstop = 0.0, shake = 0.0, slow = 1.0, zoomK = 0.0
    var popups: [Popup] = []
    var parts: [Particle] = []
    var introT = 0.0, endT = 0.0
    var t = 0.0, s = 0.0
    var fightCall = false
    var hintT = 0.0
    var energy = 0.0
    var paused = false
    var rounds = 3
    var cd = false
    var seg = (t: 0.0, n: 0, len: 0.0)
    var cards: [RoundCard] = []
    var note = ""
    var decT = 0.0
    var match: MatchSpec? = nil
    var introLen = 0.0
    var toast: (text: String, life: Double)? = nil
    var res: DecisionRes? = nil
    var sh: ShowState? = nil
    var dec: DecisionData? = nil
}

let game = GameState()
var P: Fighter!
var E: Fighter!

/// The cage: its half-width (metres) used for room checks.
let CAGE_A = 4.3

func burst(_ pos: Vec3, _ blocked: Bool, _ pw: Double) {
    netEv("burst")
    let n = Int((8 + pw * 10).rounded())
    for i in 0..<n {
        let a = Double.random(in: 0..<1) * 6.283, e = Double.random(in: 0..<1) * 3.14 - 1.57, v = rnd(0.6, 2.4) * (0.5 + pw * 0.5)
        game.parts.append(Particle(x: pos.x, y: pos.y, z: pos.z, vx: cos(a) * cos(e) * v, vy: sin(e) * v + 0.3, vz: sin(a) * cos(e) * v,
                                   life: rnd(0.25, 0.6), sz: rnd(0.04, 0.09), kind: i % 3 != 0 ? 0 : 1, blk: blocked))
    }
    game.parts.append(Particle(x: pos.x, y: pos.y, z: pos.z, vx: 0, vy: 0, vz: 0, life: 0.12, sz: blocked ? 0.7 : 1.1, kind: 2, blk: blocked))
}

func popup(_ p: Vec3, _ txt: String, _ col: String) {
    if let tut = TUT {
        if txt == "BLOCKED" || txt == "PARRY" { tut.blocks += 1 }
        if txt == "SPRAWL" { tut.sprawls += 1 }
    }
    netEv("pop")
    game.popups.append(Popup(x: p.x, y: p.y, z: p.z, txt: txt, col: col))
}
