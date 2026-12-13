import Foundation

// Placeholders for systems that are ported in later passes. Each is replaced by the real implementation as that
// part of the web game is ported; nothing here should outlive the port.

/// Online play (PeerJS in the web game). Not ported yet.
enum NET { static var on = false, h = false, g = false; static var st = PadState() }
func netEv(_ kind: String) {}

func setTimeout(_ ms: Double, _ fn: @escaping () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + ms / 1000) { fn() }
}

// Decision scene data.
final class DecisionJudge { var name = ""; var p = 0; var e = 0 }
final class DecisionData { var J: [DecisionJudge] = []; var win: Bool? = nil; var how = "" }
