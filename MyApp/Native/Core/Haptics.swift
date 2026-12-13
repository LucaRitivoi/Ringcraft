import Foundation
#if os(iOS)
import UIKit
#endif

// Tactile feedback for impacts, takedowns and knockdowns.

enum HapticsEngine {
    static var installed = false
    #if os(iOS)
    /// One warmed-up generator per strength: making a new one for every hit delays the tap and wakes the Taptic Engine each time.
    private static let gens: [UIImpactFeedbackGenerator] = [.init(style: .light), .init(style: .medium), .init(style: .heavy)]
    #endif

    static func install() {
        guard !installed else { return }
        installed = true
        #if os(iOS)
        gens.forEach { $0.prepare() }
        #endif
        hapticHook = { str, _, f in
            guard f === P || VS != nil else { return }
            #if os(iOS)
            let gen = gens[str > 0.7 ? 2 : str > 0.35 ? 1 : 0]
            gen.impactOccurred(intensity: CGFloat(min(1, max(0.25, str))))
            gen.prepare()
            #endif
        }
    }
}
