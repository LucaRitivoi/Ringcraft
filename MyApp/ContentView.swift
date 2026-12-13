import SwiftUI

/// Flip to false to run the original web version of the game inside the app.
private let useNativeGame = true

struct ContentView: View {
    var body: some View {
        ZStack {
            Color(red: 0x14 / 255, green: 0x20 / 255, blue: 0x5E / 255)
                .ignoresSafeArea()
            #if os(iOS)
            if useNativeGame { GameRootView() } else { GameWebView().ignoresSafeArea(.container) }
            #else
            GameWebView().ignoresSafeArea(.container)
            #endif
        }
        #if os(iOS)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        #endif
    }
}

#Preview {
    ContentView()
}
