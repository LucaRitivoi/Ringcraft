import Foundation

// Port of "grappling help: shown once the first time each thing happens, and any time from the pause menu".

var TIPS: [String: Int] = { Store.json("tips", as: [String: Int].self) ?? [:] }()

let TIP_TITLES: [String: String] = [
    "ground": "On the ground",
    "sub": "Submissions",
    "clinch": "The clinch",
    "touch": "Touch controls",
]

func tipLines(_ k: String) -> [String] {
    let V = verbs(), pad = INMODE == .pad, touch = INMODE == .touch
    switch k {
    case "ground":
        return [
            "You are on the mat. The white box shows what you can do from this position: pass, mount, get up, sweep and more.",
            (touch ? "Tap the arrow button with the move written on it" : V.flick + " toward a move") + " to try it. It takes a second, and he can stop it.",
            "When HE tries something, that arrow flashes red. " + (touch ? "Tap the red button" : pad ? "Flick the right stick the same way" : "Press that same direction") + " before his bar fills to stop it.",
            touch ? "Tap SUBMISSIONS to see your submissions." : pad ? "Hold LT to see your submissions." : "Hold Shift to see your submissions.",
            "On top: " + (pad ? "X / Y punch, RT + X / Y elbow" : touch ? "the strike buttons punch" : "J / K punch, O elbow") + ". You cannot strike from inside his full guard: pass first. Half guard allows short punches, side control adds elbows, mount hits hardest. Strikes come slower on the mat, so make each one count. On the bottom: " + (pad ? "hold RT" : touch ? "hold Block" : "hold F") + " to cover up. A cover that is already set blocks shots outright, and the referee only steps in if you are badly hurt and stop defending.",
        ]
    case "sub":
        return [
            "Submission! One arrow pops up for BOTH of you, and it is a race.",
            (pad ? "Flick the right stick" : touch ? "Tap the glowing arrow button" : "Press the matching W A S D key") + " that way first to win the exchange. The wrong way hands it to him.",
            "If you have the hold, winning fills the bar toward TAP. If you are caught, winning pushes it back toward OUT, and if you survive the clock, you escape.",
        ]
    case "touch":
        return [
            "The four round buttons are your limbs: lead hand, rear hand, lead leg, rear leg.",
            "Tap one for its basic strike: jab, cross, and a leg kick with either leg.",
            "Slide your thumb off a button for everything else: UP goes to the head (hook, overhand, head kicks), DOWN goes to the body, LEFT and RIGHT are uppercuts, the Superman punch, teep, knees and spinning kicks.",
            "Hold BLOCK to cover up. Hold BLOCK and drag the move pad DOWN to block low: it checks leg kicks and sprawls on takedowns.",
            "The moves pop up around the button while your thumb is on it. GRAB: tap to clinch, slide up to shoot a takedown.",
        ]
    case "clinch":
        return [
            "Clinch! In here only short strikes work: knees, elbows, uppercuts, short hooks.",
            pad ? "Knees: B or RT + B. Trip him to the mat: RB + A. Let go: RB + X." : touch ? "Knees: the Knee button. Trip him to the mat: Takedown. Let go: Clinch." : "Knees: R. Trip him to the mat: 6. Let go: 5.",
            "If HE has you tied up: " + (pad ? "hold the left stick away from him to break free, or RB + X to fight for the tie." : touch ? "drag the move stick away from him to break free, or tap Clinch to fight for the tie." : "hold the key that walks away from him to break free, or press 5 to fight for the tie."),
        ]
    default:
        return []
    }
}

func tipOnce(_ k: String) {
    if TIPS[k] != nil || VS != nil || game.state != "fight" || game.paused || (k == "touch" && TUT != nil) { return }
    TIPS[k] = 1
    Store.setJSON("tips", TIPS)
    comm.shut(); game.paused = true
    ui.show(.tip(k))
}
