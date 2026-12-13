import Foundation
import Observation

// Port of "tutorial: a guided practice fight against a dummy".

struct TutorialStep {
    let id: String
    let title: String
    let need: Int?
    let ai: Bool
    let shoot: Bool
    let text: () -> String
    let count: ((TutorialState) -> Int)?
    let done: (TutorialState) -> Bool
}

@Observable
final class TutorialState {
    var i = 0
    var now = 0.0
    var thrown: [String] = []
    var log: [(k: String, t: Double)] = []
    var blocks = 0
    var dodges = 0
    var n = 0
    var n0 = 0
    var groundMoves = 0
    var sprawls = 0
    var lastAI = 0.0
    var doneT = 0.0
    var ok = false
    var dg = false
}

var TUT: TutorialState? = nil
func isTutorialMatch() -> Bool { TUT != nil || game.match?.mode == "tut" }
func tutDone() -> Bool { Store.string("tutDone") == "1" }

private func tk(_ pad: String, _ kbd: String, _ touch: String) -> String {
    INMODE == .pad ? pad : INMODE == .touch ? touch : kbd
}

let TSTEPS: [TutorialStep] = [
    TutorialStep(id: "move", title: "Move", need: nil, ai: false, shoot: false,
                 text: { tk("Push the LEFT STICK toward him.", "Hold D (or the right arrow) to walk toward him.", "Put your left thumb down on the left side of the screen and slide it right.") },
                 count: nil, done: { _ in hdist(P, E) < 1.7 }),
    TutorialStep(id: "jab", title: "Jab", need: nil, ai: false, shoot: false,
                 text: { tk("Press X for a jab.", "Press J for a jab.", "Tap LEAD HAND for a jab.") },
                 count: nil, done: { $0.thrown.contains("jab") }),
    TutorialStep(id: "cross", title: "Cross", need: nil, ai: false, shoot: false,
                 text: { tk("Press Y for the cross, your power hand.", "Press K for the cross, your power hand.", "Tap REAR HAND for the cross, your power hand.") },
                 count: nil, done: { $0.thrown.contains("cross") }),
    TutorialStep(id: "combo", title: "Combo", need: nil, ai: false, shoot: false,
                 text: { tk("Jab, cross, jab: X, Y, X, quickly. Alternating hands is fastest.", "Jab, cross, jab: J, K, J, quickly. Alternating hands is fastest.", "Jab, cross, jab: LEAD, REAR, LEAD, quickly. Alternating hands is fastest.") },
                 count: nil, done: { t in
                     let r = t.log.filter { t.now - $0.t < 2.6 }.map { $0.k }
                     return r.count >= 3 && Array(r.suffix(3)) == ["jab", "cross", "jab"]
                 }),
    TutorialStep(id: "hook", title: "Hook", need: nil, ai: false, shoot: false,
                 text: { tk("Hold LB and press X for a left hook.", "Press U for a left hook.", "Press LEAD HAND and slide your thumb UP for a hook.") },
                 count: nil, done: { $0.thrown.contains { $0 == "hook" || $0 == "hookR" } }),
    TutorialStep(id: "body", title: "Body shot", need: nil, ai: false, shoot: false,
                 text: { tk("Hold LT and press Y to go to the body.", "Press L to go to the body.", "Press REAR HAND and slide DOWN to go to the body.") },
                 count: nil, done: { $0.thrown.contains { $0.hasPrefix("body") || $0.hasPrefix("bhook") } }),
    TutorialStep(id: "kick", title: "Leg kick", need: nil, ai: false, shoot: false,
                 text: { tk("Press B for a leg kick.", "Press / for a leg kick.", "Tap REAR LEG for a leg kick.") },
                 count: nil, done: { $0.thrown.contains { $0 == "leg" || $0 == "legL" } }),
    TutorialStep(id: "block", title: "Block", need: 3, ai: true, shoot: false,
                 text: { tk("He is throwing now. Hold RT to block. Block just as a shot lands to parry it.", "He is throwing now. Hold F to block. Block just as a shot lands to parry it.", "He is throwing now. Hold BLOCK. Block just as a shot lands to parry it.") + " Block 3 shots." },
                 count: { $0.blocks }, done: { $0.blocks >= 3 }),
    TutorialStep(id: "dodge", title: "Dodge", need: 2, ai: true, shoot: false,
                 text: { tk("Flick the RIGHT STICK to slip or duck his punches.", "Press Shift to duck. Hold W or S with it to slip to the side.", "Tap DODGE to duck. Hold the move pad up or down with it to slip.") + " Dodge twice." },
                 count: { $0.dodges }, done: { $0.dodges >= 2 }),
    TutorialStep(id: "stam", title: "Cardio", need: 6, ai: false, shoot: false,
                 text: { "Watch the yellow bar under your health: every strike costs cardio, and misses cost the most. The darker part is cardio you will not get back this round. Throw 6 strikes to see it drain." },
                 count: { $0.n - $0.n0 }, done: { $0.n - $0.n0 >= 6 }),
    TutorialStep(id: "sprawl", title: "Sprawl", need: 2, ai: false, shoot: true,
                 text: { tk("He is shooting for takedowns. Block low to sprawl: hold RT + LT as he comes in. It is the same input that checks a leg kick.", "He is shooting for takedowns. Block low to sprawl: hold F + S (or C) as he comes in. It is the same input that checks a leg kick.", "He is shooting for takedowns. Block low to sprawl: hold BLOCK and drag the move pad DOWN as he comes in. It is the same input that checks a leg kick.") + " Sprawl twice." },
                 count: { $0.sprawls }, done: { $0.sprawls >= 2 }),
    TutorialStep(id: "td", title: "Takedown", need: nil, ai: false, shoot: false,
                 text: { tk("Hold RB and press A to shoot a takedown.", "Press 6 to shoot a takedown (5 is the clinch).", "Press GRAB and slide UP to shoot a takedown (tap it to clinch).") },
                 count: nil, done: { _ in P.shoot != nil || P.gpos != nil || P.td }),
    TutorialStep(id: "ground", title: "On the mat", need: nil, ai: false, shoot: false,
                 text: {
                     if P.gpos != nil {
                         return tk("You are on the mat. Flick the RIGHT STICK toward a move in the white box. Hold LT for submissions.", "You are on the mat. Press W A S D toward a move in the white box. Hold Shift for submissions.", "You are on the mat. Tap an arrow button to try the move written on it. SUBMISSIONS shows your submissions.")
                     }
                     return "Get him down first: shoot another takedown. If he stops it, keep trying."
                 },
                 count: nil, done: { t in (GR?.att?.who === P) || t.groundMoves > 0 }),
]

func startTutorial() {
    AudioEngine.shared.startIfNeeded()
    var p = rosterSpec("brooks"); p.name = "YOU"
    var e = rosterSpec("volkov"); e.name = "DUMMY"
    TUT = TutorialState()
    let m = MatchSpec(p: p, e: e)
    m.rounds = 1; m.title = false; m.mode = "tut"
    game.match = m
    newFight()
}

func tutNext() {
    guard let T = TUT else { return }
    T.i += 1; T.ok = false; T.doneT = 0; T.thrown = []; T.log = []; T.n0 = T.n
    T.blocks = 0; T.dodges = 0; T.sprawls = 0; T.groundMoves = 0
    if T.i >= TSTEPS.count { Store.set("tutDone", "1"); sfx.bell(2) } else { sfx.react("pop", 0.5) }
}

func tutEnd() {
    if let T = TUT, T.i >= TSTEPS.count { Store.set("tutDone", "1") }
    TUT = nil
}

func tutTick(_ dt: Double) {
    guard let T = TUT, game.match?.mode == "tut" else { if TUT != nil { tutEnd() }; return }
    T.now += dt; game.time = ROUND_T
    for f in [P!, E!] {
        for z in [Zone.head, .body, .leg] {
            if f === P { f.hp[z].cur = max(f.hp[z].cur, 100); f.hp[z].perm = 100 }
            else { f.hp[z].perm = max(f.hp[z].perm, 75); f.hp[z].cur = max(f.hp[z].cur, 60) }
        }
        f.health = f.hp.head.cur
        if f === E { E.stamina = 100; E.stamMax = 100 }
        f.final = false
    }
    if T.i < TSTEPS.count && TSTEPS[T.i].id != "stam" {
        P.stamina = max(P.stamina, 60); P.stamMax = max(P.stamMax, 85)
    }
    if P.state == .down && !P.getting { scramble(P) }
    if E.state == .down && E.downT > 1.5 && !E.getting { scramble(E) }
    if Int(P.thrown) > T.n {
        T.n = Int(P.thrown)
        if !P.lastKey.isEmpty { T.thrown.append(P.lastKey); T.log.append((P.lastKey, T.now)) }
    }
    if P.dodgeCd > 0 && !T.dg { T.dodges += 1; T.dg = true }
    if P.dodgeCd <= 0 { T.dg = false }
    if GR?.att?.who === P { T.groundMoves += 1 }
    if T.i < TSTEPS.count {
        let s = TSTEPS[T.i]
        if s.shoot && E.state == .idle && E.shoot == nil && GR == nil && E.tdDrive == nil && T.now - T.lastAI > 2.2 {
            let d = hdist(P, E)
            if d < 2.1 && d > 0.8 { T.lastAI = T.now; E.recover = 0; E.stun = 0; grappleAct(E, "td") }
        }
        if s.shoot && GR != nil { endGround("stand") }
        if s.ai && E.state == .idle && E.strike == nil && T.now - T.lastAI > 1.6 && hdist(P, E) < 2.2 && P.gpos == nil {
            T.lastAI = T.now; startStrike(E, Double.random(in: 0..<1) < 0.65 ? "jab" : "cross")
        }
        if !T.ok && s.done(T) { T.ok = true; T.doneT = T.now; sfx.react("pop", 0.7) }
        if T.ok && T.now - T.doneT > 1.1 { tutNext() }
    }
}
