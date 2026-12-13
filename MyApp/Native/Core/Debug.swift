import Foundation

#if DEBUG
/// Launch arguments for testing without touching the screen:
///   -autofight   start a quick fight immediately (no walkouts)
///   -autoplay    the player throws random strikes and walks toward the opponent
enum DebugFlags {
    static let autofight = CommandLine.arguments.contains("-autofight")
    static let autoshow = CommandLine.arguments.contains("-autoshow")
    static let autoplay = CommandLine.arguments.contains("-autoplay")
    static var timer = 0.0
}
func debugAutoplay(_ dt: Double) {
    guard DebugFlags.autoplay, game.state == "fight", let p = P else { return }
    DebugFlags.timer -= dt
    let d = hdist(P, E)
    input.kb.r = d > 1.5 && Double.random(in: 0..<1) < 0.9; input.kb.l = d < 1.0
    if DebugFlags.timer <= 0 {
        DebugFlags.timer = rnd(0.15, 0.5)
        let keys = ["jab", "cross", "hook", "leg", "body", "upper", "teep", "bkick", "hkick", "knee", "elbow", "clinch", "td", "overhand", "legL"]
        if p.state == .down { getUpTap(p) } else { fireStrike(pick(keys), p) }
        if Double.random(in: 0..<1) < 0.08 { doDodge(p, .side(Double.random(in: 0..<1) < 0.5 ? -1 : 1)) }
    }
    if GR != nil, let G = GR, p.gpos != nil, G.att == nil, G.sub == nil { groundFlick(p, pick(DIRS), Double.random(in: 0..<1) < 0.3) }
    if let G = GR, let s = G.sub, let dir = s.p, s.res == nil, Double.random(in: 0..<1) < 0.3 { groundFlick(p, dir, false) }
}
#else
func debugAutoplay(_ dt: Double) {}
#endif

/// `-perf` (any build): prints the main-thread cost of each display frame (simulation + drawing) every two seconds.
enum PerfLog {
    static let on = CommandLine.arguments.contains("-perf")
    static var n = 0, sum = 0.0, worst = 0.0, slow = 0, since = 0.0
    static func add(_ dt: Double) {
        n += 1; sum += dt; worst = max(worst, dt); if dt > 1.0 / 60 { slow += 1 }
        let now = Date().timeIntervalSinceReferenceDate
        if since == 0 { since = now }
        if now - since >= 2 {
            print(String(format: "PERF state=%@ frames=%d avg=%.2fms worst=%.2fms over16ms=%d", game.state, n, sum / Double(max(1, n)) * 1000, worst * 1000, slow))
            n = 0; sum = 0; worst = 0; slow = 0; since = now
        }
    }
}

#if DEBUG && os(iOS)
import UIKit
/// `-snap`: saves a screenshot of the app to Documents/snap_N.png every 2.5 seconds (for checking layouts on a device).
/// `-screen careerCreate` opens that screen at launch.
enum DebugSnap {
    static var n = 0
    static func start() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "-screen"), i + 1 < args.count, args[i + 1] == "careerCreate" { ui.show(.careerCreate) }
        guard args.contains("-snap") else { return }
        Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { t in
            guard n < 24, let win = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { t.invalidate(); return }
            let img = UIGraphicsImageRenderer(bounds: win.bounds).image { _ in win.drawHierarchy(in: win.bounds, afterScreenUpdates: false) }
            let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("snap_\(n).png")
            try? img.pngData()?.write(to: url)
            n += 1
        }
    }
}
#endif
