#if os(iOS)
import SwiftUI

// The on-screen controls of the web game: a floating move stick on the left, four limb buttons in a diamond on the right
// (tap = basic strike, slide off the button for the others), and GRAB / DODGE / BLOCK. On the mat, arrow buttons take over.

private let RBN: [String: String] = [
    "jab": "JAB", "hook": "HOOK", "bodyL": "BODY", "upperL": "UPPERCUT", "elbow": "ELBOW", "cross": "CROSS", "overhand": "OVERHAND", "body": "BODY", "upper": "UPPERCUT",
    "superman": "SUPERMAN", "legL": "LEG KICK", "hkickL": "HEAD KICK", "bkickL": "BODY KICK", "teep": "TEEP", "fknee": "FLYING KNEE", "leg": "LEG KICK", "hkick": "HEAD KICK",
    "bkick": "BODY KICK", "knee": "KNEE", "shk": "SPIN KICK", "clinch": "CLINCH", "td": "TAKEDOWN"]

private struct LimbSpec: Identifiable {
    let id: String
    let label: String
    let mv: [String: String]            // tap / up / down / left / right
    let tint: Color
    let pressed: Color
    let pressedText: Color
}
private let limbs: [LimbSpec] = [
    LimbSpec(id: "lh", label: "LEAD\nHAND", mv: ["tap": "jab", "up": "hook", "down": "bodyL", "left": "upperL", "right": "elbow"], tint: Theme.gold, pressed: Theme.gold, pressedText: Color(hex: 0x1a1405)),
    LimbSpec(id: "rh", label: "REAR\nHAND", mv: ["tap": "cross", "up": "overhand", "down": "body", "left": "upper", "right": "superman"], tint: Theme.gold, pressed: Theme.gold, pressedText: Color(hex: 0x1a1405)),
    LimbSpec(id: "ll", label: "LEAD\nLEG", mv: ["tap": "legL", "up": "hkickL", "down": "bkickL", "left": "teep", "right": "fknee"], tint: Theme.red, pressed: Theme.red, pressedText: .white),
    LimbSpec(id: "rl", label: "REAR\nLEG", mv: ["tap": "leg", "up": "hkick", "down": "bkick", "left": "knee", "right": "shk"], tint: Theme.red, pressed: Theme.red, pressedText: .white)]

/// Which fighter these controls drive (single player: the player; a versus half: that side).
struct ControlSide { var fighter: () -> Fighter? }

/// A limb button with its radial of alternatives.
private struct LimbButton: View {
    let spec: LimbSpec
    let size: CGFloat
    let fighter: () -> Fighter?
    @State private var open = false
    @State private var fired: String? = nil
    @State private var began = false

    var body: some View {
        ZStack {
            Circle().fill(open ? spec.pressed : Color(red: 12 / 255, green: 20 / 255, blue: 62 / 255).opacity(0.74))
            Circle().stroke(spec.tint, lineWidth: 2)
            Text(spec.label)
                .font(Theme.display(7.5))
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 4)
                .foregroundStyle(open ? spec.pressedText : Theme.chalk)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.7), radius: 0, x: 2, y: 2)
        .scaleEffect(open ? 0.94 : 1)
        .zIndex(open ? 20 : 1)
        .overlay { if open { radial } }
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                if !began {
                    began = true; open = true; fired = nil; INMODE = .touch
                    guard let f = fighter() else { return }
                    getUpTap(f)
                }
                let dx = v.translation.width, dy = v.translation.height
                if hypot(dx, dy) >= 24 && fired == nil {
                    let d = abs(dx) > abs(dy) ? (dx > 0 ? "right" : "left") : (dy < 0 ? "up" : "down")
                    guard let k = spec.mv[d] else { return }
                    fired = d
                    if let f = fighter() { fireStrike(k, f) }
                }
            }
            .onEnded { _ in
                if fired == nil, let k = spec.mv["tap"], let f = fighter() { fireStrike(k, f) }
                began = false
                let wasFired = fired != nil
                if wasFired { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { open = false; fired = nil } } else { open = false; fired = nil }
            })
    }

    /// The labels that pop up around the button while it is held, nudged inward near screen edges.
    private var radial: some View {
        ZStack {
            ForEach(["up", "down", "left", "right", "tap"], id: \.self) { d in
                if let k = spec.mv[d] {
                    Text(RBN[k] ?? k).font(Theme.display(7.5)).lineLimit(1).fixedSize()
                        .foregroundStyle(Theme.navy)
                        .padding(.horizontal, 6).padding(.vertical, 4)
                        .background(fired == d ? Theme.gold : Color.white)
                        .overlay(Rectangle().stroke(Theme.navy, lineWidth: 2))
                        .background(Color.black.offset(x: 2, y: 2))
                        .opacity(d == "tap" ? 0.88 : 1)
                        .offset(offset(d))
                }
            }
        }
        .allowsHitTesting(false)
    }
    private func offset(_ d: String) -> CGSize {
        let onRightEdge = spec.id == "rl"
        let onBottomEdge = spec.id == "ll"
        switch d {
        case "up": return CGSize(width: onRightEdge ? -size * 0.25 : 0, height: -size * 0.88)
        case "down": return CGSize(width: onRightEdge ? -size * 0.25 : 0, height: onBottomEdge ? size * 0.68 : size * 0.88)
        case "left": return CGSize(width: -size * 1.15, height: 0)
        case "right": return onRightEdge ? CGSize(width: -size * 0.45, height: -size * 1.38) : CGSize(width: size * 1.12, height: 0)
        default: return .zero
        }
    }
}

private struct RoundHold: View {
    let label: String
    let tint: Color
    let size: CGFloat
    let held: Bool
    var body: some View {
        ZStack {
            Circle().fill(held ? tint : Color(red: 12 / 255, green: 20 / 255, blue: 62 / 255).opacity(0.74))
            Circle().stroke(tint, lineWidth: 2)
            Text(label)
                .font(Theme.display(7))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .padding(.horizontal, 3)
                .foregroundStyle(held ? Color(hex: 0x06121d) : Theme.chalk)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.7), radius: 0, x: 2, y: 2)
        .scaleEffect(held ? 0.94 : 1)
        .contentShape(Circle())
    }
}

/// The right-thumb cluster, laid out like the web game's `#btns` with clean spacing on narrow portrait screens.
struct ButtonCluster: View {
    let bs: CGFloat
    let fighter: () -> Fighter?
    var onBlock: (Bool) -> Void
    var onDodge: (Bool) -> Void
    @State private var blockHeld = false
    @State private var dodgeHeld = false
    @State private var grabHeld = false
    @State private var grabFired = false
    @State private var grabBegan = false

    var body: some View {
        let W = bs * 4.14, H = bs * 3.05, small = bs * 0.78
        // positions are (right offset, bottom offset) of each button
        func place<V: View>(_ v: V, right: CGFloat, bottom: CGFloat, size: CGFloat) -> some View {
            v.position(x: W - right - size / 2, y: H - bottom - size / 2)
        }
        return ZStack {
            place(LimbButton(spec: limbs[1], size: bs, fighter: fighter), right: bs * 1.05, bottom: bs * 2.02, size: bs)   // rear hand
            place(LimbButton(spec: limbs[0], size: bs, fighter: fighter), right: bs * 2.12, bottom: bs * 1.01, size: bs)   // lead hand
            place(LimbButton(spec: limbs[3], size: bs, fighter: fighter), right: 0, bottom: bs * 1.01, size: bs)           // rear leg
            place(LimbButton(spec: limbs[2], size: bs, fighter: fighter), right: bs * 1.05, bottom: 0, size: bs)           // lead leg
            place(grab(small), right: bs * 3.36, bottom: bs * 2.1, size: small)
            place(dodge(small), right: bs * 3.36, bottom: bs * 1.08, size: small)
            place(block(small), right: bs * 3.36, bottom: bs * 0.06, size: small)
        }
        .frame(width: W, height: H)
        .onDisappear { onBlock(false); onDodge(false) }
    }

    private func grab(_ s: CGFloat) -> some View {
        let tint = Color(hex: 0x7fe3a8)
        return ZStack {
            Circle().fill(grabHeld ? tint : Color(red: 12 / 255, green: 20 / 255, blue: 62 / 255).opacity(0.74))
            Circle().stroke(tint, lineWidth: 2)
            Text("GRAB")
                .font(Theme.display(7))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(grabHeld ? Color(hex: 0x06121d) : Theme.chalk)
        }
        .frame(width: s, height: s)
        .shadow(color: .black.opacity(0.7), radius: 0, x: 2, y: 2)
        .scaleEffect(grabHeld ? 0.94 : 1)
        .zIndex(grabHeld ? 20 : 1)
        .overlay {
            if grabHeld {
                ZStack {
                    Text("▲ TAKEDOWN").font(Theme.display(7)).lineLimit(1).fixedSize()
                        .foregroundStyle(Theme.navy)
                        .padding(.horizontal, 6).padding(.vertical, 4)
                        .background(grabFired ? Theme.gold : Color.white)
                        .overlay(Rectangle().stroke(Theme.navy, lineWidth: 2))
                        .background(Color.black.offset(x: 2, y: 2))
                        .offset(y: -s * 0.98)
                    Text("CLINCH").font(Theme.display(7)).lineLimit(1).fixedSize()
                        .foregroundStyle(Theme.navy)
                        .padding(.horizontal, 5).padding(.vertical, 3)
                        .background(Color.white.opacity(0.92))
                        .overlay(Rectangle().stroke(Theme.navy, lineWidth: 1.5))
                        .offset(y: s * 0.72)
                }
                .allowsHitTesting(false)
            }
        }
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                if !grabBegan { grabBegan = true; grabHeld = true; grabFired = false; INMODE = .touch; if let f = fighter() { getUpTap(f) } }
                if !grabFired && v.translation.height < -24 && abs(v.translation.height) > abs(v.translation.width) {
                    grabFired = true; if let f = fighter() { fireStrike("td", f) }
                }
            }
            .onEnded { _ in
                if !grabFired, let f = fighter() { fireStrike("clinch", f) }
                grabBegan = false; grabHeld = false
            })
    }
    private func dodge(_ s: CGFloat) -> some View {
        RoundHold(label: "DODGE", tint: Color(hex: 0x7fb4e8), size: s, held: dodgeHeld)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !dodgeHeld { dodgeHeld = true; onDodge(true); if let f = fighter() { getUpTap(f); fireDodge(f) } }
                }
                .onEnded { _ in dodgeHeld = false; onDodge(false) })
    }
    private func block(_ s: CGFloat) -> some View {
        RoundHold(label: "BLOCK", tint: Color(hex: 0x7fb4e8), size: s, held: blockHeld)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if !blockHeld { blockHeld = true; onBlock(true) } }
                .onEnded { _ in blockHeld = false; onBlock(false) })
    }
}

/// The floating move stick: appears under the thumb, follows it when dragged beyond its reach.
struct MoveStick: View {
    /// Called with the thumb offset from the stick origin (points), and whether a thumb is down.
    var onChange: (_ active: Bool, _ dx: Double, _ dy: Double) -> Void
    @State private var origin: CGPoint? = nil
    @State private var thumb: CGPoint = .zero

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Color.clear.contentShape(Rectangle())
                if let o = origin {
                    let dx = thumb.x - o.x, dy = thumb.y - o.y, d = max(hypot(dx, dy), 0.001), k = min(1, 52 / d)
                    Circle().fill(Color(red: 12 / 255, green: 20 / 255, blue: 52 / 255).opacity(0.55))
                        .overlay(Circle().stroke(Color(red: 233 / 255, green: 238 / 255, blue: 243 / 255).opacity(0.65), lineWidth: 2))
                        .frame(width: 116, height: 116)
                        .overlay(Circle().fill(Color(red: 233 / 255, green: 238 / 255, blue: 243 / 255).opacity(0.65)).frame(width: 50, height: 50).offset(x: dx * k, y: dy * k))
                        .position(x: o.x, y: o.y)
                        .allowsHitTesting(false)
                }
            }
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if origin == nil { origin = v.startLocation; INMODE = .touch }
                    thumb = v.location
                    var o = origin!
                    var dx = v.location.x - o.x, dy = v.location.y - o.y
                    let d = hypot(dx, dy)
                    if d > 90 { o.x += dx * (d - 90) / d; o.y += dy * (d - 90) / d; origin = o; dx = v.location.x - o.x; dy = v.location.y - o.y }
                    onChange(true, Double(dx), Double(dy))
                }
                .onEnded { _ in origin = nil; onChange(false, 0, 0) })
            .onChange(of: geo.size) { _, _ in
                if origin != nil { origin = nil; onChange(false, 0, 0) }
            }
        }
        .onDisappear { if origin != nil { origin = nil; onChange(false, 0, 0) } }
    }
}

/// The resting move stick's label: MOVE with an arrow on each side.
private struct MoveHint: View {
    var body: some View {
        let a = Font.system(size: 9, weight: .black)
        VStack(spacing: 6) {
            Image(systemName: "arrowtriangle.up.fill").font(a)
            HStack(spacing: 6) {
                Image(systemName: "arrowtriangle.left.fill").font(a)
                Text("MOVE").font(Theme.display(8))
                Image(systemName: "arrowtriangle.right.fill").font(a)
            }
            Image(systemName: "arrowtriangle.down.fill").font(a)
        }
    }
}

/// One arrow button on the mat. It fires on touch-down, like the web game's pointerdown.
private struct ArrowButton: View {
    let symbol: String
    let label: String
    let bg: Color, fg: Color, border: Color
    let opacity: Double
    let action: () -> Void
    @State private var down = false
    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: symbol).font(.system(size: 14, weight: .black))
            if !label.isEmpty {
                Text(label)
                    .font(Theme.display(7))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.68)
            }
        }
        .foregroundStyle(fg)
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(4)
        .background(bg)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(border, lineWidth: 2))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .shadow(color: .black, radius: 0, x: 2, y: 2)
        .opacity(opacity)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in if !down { down = true; action() } }
            .onEnded { _ in down = false })
    }
}

/// The arrow buttons that replace the stick on the mat (the web `#gpad`).
struct GroundPad: View {
    let fighter: () -> Fighter?
    @Binding var subLayer: Bool
    var syncGlobalSub: Bool = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 20)) { _ in
            let f = fighter()
            let G = GR
            let live = G != nil && f?.gpos != nil
            let opts = live ? gopts(G!.pos, f!.gpos!, subLayer) : [:]
            let hasSubs = live ? !gopts(G!.pos, f!.gpos!, true).isEmpty : false
            let s = G?.sub
            let theirs = (G?.att != nil && G!.att!.who !== f) ? G!.att!.dir : ""
            let mine = (G?.att != nil && G!.att!.who === f) ? G!.att!.dir : ""
            let flash = Int(game.t * 8) % 2 == 0
            Grid(horizontalSpacing: 5, verticalSpacing: 5) {
                GridRow { Color.clear; arrow("up", opts, s, theirs, mine, flash); Color.clear }
                GridRow {
                    arrow("left", opts, s, theirs, mine, flash)
                    if s == nil && hasSubs {
                        Button {
                            subLayer.toggle()
                            if syncGlobalSub { GPAD.sub = subLayer }
                        } label: {
                            Text(subLayer ? "BACK TO\nMOVES" : "SUBS")
                                .font(Theme.display(7))
                                .multilineTextAlignment(.center)
                                .minimumScaleFactor(0.7)
                                .padding(3)
                                .foregroundStyle(subLayer ? .white : Color(hex: 0xd62828))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(subLayer ? Color(hex: 0xd62828) : .white)
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: 0xd62828), lineWidth: 2))
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .shadow(color: .black, radius: 0, x: 2, y: 2)
                        }.buttonStyle(.plain)
                    } else { Color.clear }
                    arrow("right", opts, s, theirs, mine, flash)
                }
                GridRow { Color.clear; arrow("down", opts, s, theirs, mine, flash); Color.clear }
            }
        }
        .onDisappear { if syncGlobalSub { GPAD.sub = false } }
    }
    private func arrow(_ d: String, _ opts: [String: GOpt], _ s: GSub?, _ theirs: String, _ mine: String, _ flash: Bool) -> some View {
        let o = opts[d]
        let symbol = "arrowtriangle.\(d).fill"
        var bg = Color.white, fg = Theme.navy, border = Theme.navy, opacity = 1.0
        if let s = s {
            if s.p == d && s.res == nil { bg = flash ? Color(hex: 0xffc23d) : Color(hex: 0xffe08a); border = .black }
        } else if theirs == d { bg = flash ? Color(hex: 0xff3b30) : Color(hex: 0xc42a22); fg = .white }
        else if mine == d { bg = Color(hex: 0x18a058); fg = .white }
        else if let o = o { if o.sub != nil { fg = Color(hex: 0xd62828); border = Color(hex: 0xd62828) } }
        else { opacity = 0.35 }
        let layer = subLayer
        return ArrowButton(symbol: symbol, label: s != nil ? "" : (o?.label ?? ""), bg: bg, fg: fg, border: border, opacity: opacity) {
            INMODE = .touch
            if let kf = fighter(), kf.gpos != nil { groundFlick(kf, d, layer) }
        }
    }
}

/// Everything the touch player sees on top of the fight (single player or two-player split touchscreen).
struct TouchControls: View {
    @State private var subLayer1 = false
    @State private var subLayer2 = false
    var body: some View {
        GeometryReader { geo in
            // geo.size is already strictly inside the device safe area (no Dynamic Island or home-bar overlap)
            let W = geo.size.width, H = geo.size.height
            let portrait = H > W
            if duoOn() {
                let bs = min(46, max(34, min(W * 0.062, H * 0.125)))
                ZStack(alignment: .topLeading) {
                    Rectangle().fill(Theme.line).frame(width: 2, height: H).position(x: W / 2, y: H / 2)
                    duoSideView(side: 1, x0: 0, w: W / 2, H: H, bs: bs, subLayer: $subLayer1)
                    duoSideView(side: 2, x0: W / 2, w: W / 2, H: H, bs: bs, subLayer: $subLayer2)
                }
                .frame(width: W, height: H)
                .onChange(of: ui.onMat) { _, now in
                    if !now[0] { subLayer1 = false }
                    if !now[1] { subLayer2 = false }
                }
            } else {
                let bs = portrait ? min(52, max(44, W * 0.122)) : min(62, max(48, H * 0.155))
                let stickSz: CGFloat = portrait ? 112 : 124
                let onMat = ui.onMat[0]
                let subRace = ui.subRace
                let bottomPad: CGFloat = portrait ? 14 : 10
                ZStack(alignment: .topLeading) {
                    if !onMat {
                        MoveStick { active, dx, dy in
                            input.stickActive = active; input.stickDX = dx; input.stickDY = dy
                            if ui.stickActive != active { ui.stickActive = active }
                        }
                            .frame(width: W * 0.44, height: H * 0.62)
                            .position(x: W * 0.22, y: H * 0.38 + H * 0.31)
                        if !ui.stickActive {
                            Circle().fill(Color(red: 12 / 255, green: 20 / 255, blue: 52 / 255).opacity(0.62))
                                .overlay(Circle().stroke(Color(red: 233 / 255, green: 238 / 255, blue: 243 / 255).opacity(0.65), lineWidth: 2))
                                .overlay(MoveHint().foregroundStyle(Color(red: 233 / 255, green: 238 / 255, blue: 243 / 255).opacity(0.85)))
                                .frame(width: stickSz, height: stickSz)
                                .position(x: 12 + stickSz / 2, y: H - bottomPad - stickSz / 2 - 4)
                                .allowsHitTesting(false)
                        }
                    } else {
                        let gpW = min(W * (portrait ? 0.50 : 0.42), 270), gpH = min(H * 0.50, 200)
                        GroundPad(fighter: { kbF() }, subLayer: $subLayer1, syncGlobalSub: true)
                            .frame(width: gpW, height: gpH)
                            .position(x: 10 + gpW / 2, y: H - bottomPad - gpH / 2)
                    }
                    if !subRace {
                        ButtonCluster(bs: bs, fighter: { kbF() },
                                      onBlock: { input.blockHeld = $0 }, onDodge: { input.dodgeHeld = $0 })
                            .position(x: W - 10 - bs * 4.14 / 2, y: H - bottomPad - bs * 3.05 / 2)
                    }
                }
                .frame(width: W, height: H)
                .onChange(of: onMat) { _, now in
                    if !now { subLayer1 = false; GPAD.sub = false }
                }
            }
        }
    }

    @ViewBuilder
    private func duoSideView(side: Int, x0: CGFloat, w: CGFloat, H: CGFloat, bs: CGFloat, subLayer: Binding<Bool>) -> some View {
        let onMat = ui.onMat[side - 1]
        let subRace = ui.subRace
        let bottomPad: CGFloat = 10
        ZStack(alignment: .topLeading) {
            if !onMat {
                MoveStick { active, dx, dy in
                    DUO[side]?.stickActive = active; DUO[side]?.dx = dx; DUO[side]?.dy = dy
                }
                .frame(width: w * 0.45, height: H * 0.6)
                .position(x: x0 + w * 0.225, y: H * 0.7)
            } else {
                GroundPad(fighter: { duoF(side) }, subLayer: subLayer)
                    .frame(width: min(w * 0.55, 200), height: min(H * 0.48, 170))
                    .position(x: x0 + 8 + min(w * 0.55, 200) / 2, y: H - bottomPad - min(H * 0.48, 170) / 2)
            }
            if !subRace {
                ButtonCluster(bs: bs, fighter: { duoF(side) },
                              onBlock: { DUO[side]?.block = $0 },
                              onDodge: { DUO[side]?.sub = $0 })
                    .position(x: x0 + w - 8 - bs * 4.14 / 2, y: H - bottomPad - bs * 3.05 / 2)
            }
        }
    }
}
#endif
