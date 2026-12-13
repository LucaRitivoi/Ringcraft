import SwiftUI
import Observation

enum TapeBack: Equatable { case quick(div: String, pId: String?, vs: Bool), career }
enum GuideBack: Equatable { case paused, controls }
enum StatsBack: Equatable { case end(EndInfo), paused }

/// What is covering the fight right now. `.none` = the fight itself is showing, with its touch controls.
enum Screen: Equatable {
    case none, menu
    case quick(div: String, pId: String?, vs: Bool)
    case tape(id: String, back: TapeBack)
    case careerCreate
    case career(note: String?)
    case careerVictory
    case hof
    case gymNew
    case gym(note: String?)
    case gymBook(fid: String)
    case gymTrain(fid: String)
    case gymFA
    case gymFac
    case gymRanks(div: String)
    case gymNews
    case gymNight
    case gymOver
    case versus
    case settings
    case commentary
    case controls
    case grappleGuide(back: GuideBack)
    case fightStats(back: StatsBack)
    case tip(String)
    case paused, corner
    case end(EndInfo)
}
struct EndInfo: Equatable { var headline: String; var sub: String; var win: Bool? }

/// The state the SwiftUI layer reads.
@Observable
final class UIModel {
    var screen: Screen = .menu
    var fightControlsVisible = false
    var rev = 0
    var pendingMatch: MatchSpec? = nil
    /// Bottom edge of the top HUD scoreboard in screen points, so FightButtons always clear it.
    var hudBottomPt: CGFloat = 0
    /// Fight state the touch controls depend on, mirrored from the game every frame (see `syncFightHUD`).
    /// Index 0 is the single player (or versus player 1), index 1 is versus player 2.
    var onMat: [Bool] = [false, false]
    var subRace = false
    var stickActive = false

    func show(_ s: Screen) {
        screen = s
        overlayVisible = s != .none
        fightControlsVisible = s == .none
        if s != .none { touchReset() }
        rev &+= 1
    }
    func showNone() { show(.none) }
    func refresh() { rev &+= 1 }
}
let ui = UIModel()

/// Copies the game state the touch controls care about into `ui`, so SwiftUI swaps the move stick and the
/// mat arrows the moment a fighter goes down or gets back up. Only writes on change: every write redraws the controls.
func syncFightHUD() {
    func mat(_ f: Fighter?) -> Bool { f?.gpos != nil && GR != nil && game.state == "fight" && !game.paused }
    let m = duoOn() ? [mat(P), mat(E)] : [mat(kbF()), false]
    let race = (m[0] || m[1]) && GR?.sub != nil
    if ui.onMat != m {
        // the stick is swapped for the mat arrows (or back): a thumb still on it must not keep steering
        if m[0] != ui.onMat[0] { input.stickActive = false; input.stickDX = 0; input.stickDY = 0; DUO[1]?.stickActive = false }
        if m[1] != ui.onMat[1] { DUO[2]?.stickActive = false }
        ui.onMat = m
        if ui.stickActive { ui.stickActive = false }
    }
    if ui.subRace != race { ui.subRace = race }
}
