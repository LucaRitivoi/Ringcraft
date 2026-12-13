import SwiftUI
import AVFoundation

@main struct MyApp: App {
    init() {
        registerPixelFont()
        #if os(iOS) || os(visionOS)
        // The game uses WebAudio; without a playback session, iOS mutes it whenever the silent switch is on.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
