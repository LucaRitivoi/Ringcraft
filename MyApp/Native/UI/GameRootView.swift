#if os(iOS)
import SwiftUI

/// The whole native game: the pixel canvas, the touch controls over it, and whatever screen is up.
struct GameRootView: View {
    @State private var started = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            PixelGameView()
                .ignoresSafeArea()
            if ui.fightControlsVisible {
                TouchControls()
                FightButtons()
                if TUT != nil { TutorialPanel() }
            }
            ScreenHost()
        }
        .background(Theme.navy.ignoresSafeArea())
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { touchReset() }
        }
        .onAppear {
            guard !started else { return }
            started = true
            AudioEngine.shared.startIfNeeded()
            HapticsEngine.install()
            COMVOICE.warmUp()
            onPauseToggle = { if game.paused { resumeGame() } else { pauseGame() } }
            onShowControls = { if !game.paused { pauseGame() }; ui.show(.controls) }
            makeFighters()
            showMenu()
            #if DEBUG
            if DebugFlags.autofight { showOn = false; game.match = defaultMatch(); newFight() }
            if DebugFlags.autoshow { showOn = true; game.match = defaultMatch(); newFight() }
            DebugSnap.start()
            #endif
        }
    }
}

/// Pause and sound toggle, positioned cleanly below the HUD scoreboard on the top-left while fighting.
private struct FightButtons: View {
    var body: some View {
        let _ = ui.rev
        let soundOff = muted
        GeometryReader { geo in
            let localHudBottom = max(0, ui.hudBottomPt - geo.frame(in: .global).minY)
            HStack(spacing: 8) {
                Button { pauseGame() } label: { icon("pause.fill") }
                Button { toggleMute(); ui.refresh() } label: {
                    icon(soundOff ? "speaker.slash.fill" : "speaker.wave.2.fill").opacity(soundOff ? 0.55 : 1)
                }
            }
            .buttonStyle(.plain)
            .position(x: 10 + 38 + 4, y: localHudBottom + 8 + 19)
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.chalk)
            .frame(width: 38, height: 38)
            .background(Color(red: 14 / 255, green: 22 / 255, blue: 58 / 255).opacity(0.84))
            .overlay(Rectangle().stroke(Theme.line, lineWidth: 1.5))
            .contentShape(Rectangle())
    }
}
func toggleMute() { setMuted(!muted) }
#endif
