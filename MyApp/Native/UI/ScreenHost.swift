#if os(iOS)
import SwiftUI

/// Shows whichever overlay screen is up (the web game's `ov`).
struct ScreenHost: View {
    var body: some View {
        switch ui.screen {
        case .none: EmptyView()
        default:
            ZStack {
                Color(red: 10 / 255, green: 18 / 255, blue: 68 / 255).opacity(0.52).ignoresSafeArea()
                GeometryReader { geo in
                    // short screens sit in the middle; long ones scroll safely inside the safe area
                    ScrollView {
                        screen
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, minHeight: geo.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollDismissesKeyboard(.immediately)
                }
                .id(String(describing: ui.screen))                      // every new screen opens at the top
            }
        }
    }

    @ViewBuilder private var screen: some View {
        switch ui.screen {
        case .menu: MainMenuView()
        case .quick(let div, let pId, let vs): QuickFightView(div: div, pId: pId, vs: vs)
        case .tape(_, let back): TapeView(back: back)
        case .careerCreate: CareerCreateView()
        case .career(let note): CareerHubView(note: note)
        case .careerVictory: CareerVictoryView()
        case .hof: HOFView()
        case .gymNew: GymNewView()
        case .gym(let note): GymHubView(note: note)
        case .gymBook(let fid): GymBookView(fid: fid)
        case .gymTrain(let fid): GymTrainView(fid: fid)
        case .gymFA: GymFAView()
        case .gymFac: GymFacView()
        case .gymRanks(let div): GymRanksView(div: div)
        case .gymNews: GymNewsView()
        case .gymNight: GymNightView()
        case .gymOver: GymOverView()
        case .versus: VersusView()
        case .settings: SettingsView()
        case .commentary: CommentarySettingsView()
        case .controls: ControlsView()
        case .grappleGuide(let back): GrappleGuideView(back: back)
        case .fightStats(let back): FightStatsView(back: back)
        case .tip(let k): TipOverlayView(key: k)
        case .paused: PausedView()
        case .corner: CornerView()
        case .end(let e): EndView(info: e)
        case .none: EmptyView()
        }
    }
}
#endif
