#if os(iOS)
import SwiftUI
import GameController

// MARK: - Shared UI components

struct DivTabs: View {
    let selected: String
    var onSelect: (String) -> Void
    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(DIVS, id: \.id) { d in
                RetroChip(title: d.name, selected: d.id == selected) { onSelect(d.id) }
            }
        }
    }
}

struct FighterButtonRow: View {
    let rank: String
    let full: String
    let sub: String
    var highlight = false
    var disabled = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(rank.uppercased()).font(Theme.display(7.5)).foregroundStyle(highlight ? Theme.gold : Theme.dim)
                Text(full).font(Theme.display(10.5)).foregroundStyle(Theme.chalk)
                Text(sub).font(Theme.body(18)).foregroundStyle(Theme.dim)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(11)
            .background(Color.black.opacity(highlight ? 0.38 : 0.24))
            .overlay(Rectangle().stroke(highlight ? Theme.gold : Theme.line, lineWidth: highlight ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
    }
}

// MARK: - Main Menu

struct MainMenuView: View {
    private var r: QuickRecord { rec() }
    var body: some View {
        let _ = ui.rev
        RetroCard(width: 540) {
            VStack(alignment: .leading, spacing: 5) {
                Text("MMA STRIKING & GRAPPLING").font(Theme.display(8)).foregroundStyle(Theme.dim)
                Text("\(Text("RING").foregroundStyle(Theme.chalk))\(Text("CRAFT").foregroundStyle(Theme.gold))")
                    .font(Theme.display(26))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if r.w + r.l > 0 {
                    Text("Quick fight record: \(r.w)-\(r.l) (\(r.ko) KO)").font(Theme.body(19)).foregroundStyle(Theme.dim)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Button {
                    AudioEngine.shared.startIfNeeded()
                    ui.show(CAR != nil ? .career(note: nil) : .careerCreate)
                } label: {
                    VStack(spacing: 4) {
                        Text(CAR != nil ? "Continue career" : "Career mode")
                        if let c = CAR {
                            Text("\(c.name) · \(c.w)-\(c.l) · \(divOf(c.div).name)")
                                .font(Theme.body(17))
                                .foregroundStyle(Theme.buttonText.opacity(0.85))
                        }
                    }
                }.buttonStyle(RetroButtonStyle(fill: true))

                Button {
                    AudioEngine.shared.startIfNeeded()
                    ui.show(GYM != nil ? .gym(note: nil) : .gymNew)
                } label: {
                    VStack(spacing: 4) {
                        Text(GYM != nil ? "Continue gym" : "Gym mode")
                        if let g = GYM {
                            Text("\(g.name) · S\(g.season) W\(g.week) · \(money(g.money))")
                                .font(Theme.body(17))
                                .foregroundStyle(Theme.dim)
                        }
                    }
                }.buttonStyle(RetroButtonStyle(ghost: true, fill: true))

                HStack(spacing: 10) {
                    Button("Quick fight") {
                        AudioEngine.shared.startIfNeeded()
                        ui.show(.quick(div: "lw", pId: nil, vs: false))
                    }.buttonStyle(RetroButtonStyle(ghost: true, fill: true))

                    Button("Local versus") {
                        AudioEngine.shared.startIfNeeded()
                        VSJ = VersusJoin(); VS = nil
                        ui.show(.versus)
                    }.buttonStyle(RetroButtonStyle(ghost: true, fill: true))
                }

                RetroDivider().padding(.vertical, 2)

                FlowLayout(spacing: 8) {
                    Button(tutDone() ? "Tutorial" : "Tutorial · Start here") {
                        startTutorial()
                    }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                    Button("Controls") { ui.show(.controls) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                    Button("Settings") { ui.show(.settings) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                    if !HOF.isEmpty {
                        Button("Hall of fame") { ui.show(.hof) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                    }
                }
            }
        }
    }
}

// MARK: - Quick Fight / Versus Fighter Picker

struct QuickFightView: View {
    let div: String
    let pId: String?
    let vs: Bool

    var body: some View {
        let _ = ui.rev
        let list = ROSTER[div] ?? []
        let pick = pId == nil
        RetroCard(width: 620) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(vs ? "VERSUS" : "QUICK FIGHT").font(Theme.display(8)).foregroundStyle(Theme.dim)
                    Text(vs ? (pick ? "PLAYER 1: CHOOSE FIGHTER" : "PLAYER 2: CHOOSE FIGHTER")
                            : (pick ? "STEP 1: YOUR FIGHTER" : "STEP 2: OPPONENT"))
                        .font(Theme.display(11)).foregroundStyle(Theme.gold)
                }
                Spacer(minLength: 4)
                Button("Back") { goBack() }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
            }

            if pick || vs {
                DivTabs(selected: div) { newDiv in ui.show(.quick(div: newDiv, pId: pId, vs: vs)) }
            }
            if let pId = pId {
                let pSpec = pId == "you" ? youSpec() : rosterSpec(pId)
                RetroCallout(text: (vs ? "Player 1: " : "Your corner: ") + "\(pSpec.full) (\(divOf(pSpec.div).name))", border: Theme.blue)
            }

            VStack(spacing: 8) {
                if !vs, let c = CAR, c.div == div, pick {
                    let ys = youSpec()
                    FighterButtonRow(rank: "Your career fighter", full: ys.full, sub: "“\(ys.nick)” · \(ys.rec[0])-\(ys.rec[1]) · \(ys.styleName)", highlight: true) {
                        ui.show(.quick(div: div, pId: "you", vs: false))
                    }
                }
                ForEach(Array(list.enumerated()), id: \.element.id) { idx, entry in
                    if entry.id != pId {
                        let sp = rosterSpec(entry.id)
                        FighterButtonRow(rank: rk(idx), full: sp.full, sub: "“\(sp.nick)” · \(sp.rec[0])-\(sp.rec[1]) · \(sp.styleName)") {
                            AudioEngine.shared.startIfNeeded()
                            if pick {
                                ui.show(.quick(div: div, pId: entry.id, vs: vs))
                            } else {
                                let p = pId == "you" ? youSpec() : rosterSpec(pId!)
                                let m = MatchSpec(p: p, e: sp)
                                m.rounds = 3; m.title = false; m.mode = vs ? "vs" : "quick"
                                ui.pendingMatch = m; game.match = m; makeFighters(); sfx.react("roar", 0.35)
                                ui.show(.tape(id: entry.id, back: .quick(div: div, pId: pId, vs: vs)))
                            }
                        }
                    }
                }
            }

            Button("Back") { goBack() }.buttonStyle(RetroButtonStyle(ghost: true))
        }
    }

    private func goBack() {
        if pId != nil { ui.show(.quick(div: div, pId: nil, vs: vs)) }
        else if vs { VSJ = VersusJoin(); VS = nil; ui.show(.versus) }
        else { showMenu() }
    }
}

// MARK: - Tale of the Tape

struct TapeView: View {
    let back: TapeBack

    var body: some View {
        let m = ui.pendingMatch ?? defaultMatch()
        let d = divOf(m.e.div)
        let orgPrefix = m.org.flatMap { ORG[$0]?.name }.map { $0 + " · " } ?? ""
        let boutLabel = m.title ? "\(d.name) title fight" : "\(d.name) bout"
        let modeLabel = m.mode == "vs" ? "2 players" : (DIFF[diff]?.name ?? "Normal")

        RetroCard(width: 580) {
            Text("\(orgPrefix)\(boutLabel) · \(m.rounds) rounds · \(modeLabel)".uppercased())
                .font(Theme.display(8)).foregroundStyle(Theme.dim)

            HStack(alignment: .top, spacing: 8) {
                tapeSide(m.p, align: .leading, color: Theme.blue)
                Text("VS").font(Theme.display(13)).foregroundStyle(Theme.gold).padding(.top, 18)
                tapeSide(m.e, align: .trailing, color: Theme.red)
            }

            RetroDivider()

            VStack(spacing: 8) {
                ForEach(UPG, id: \.0) { k, label, _ in
                    let pVal = statVal(m.p.stats, k), eVal = statVal(m.e.stats, k)
                    let pPct = CGFloat(statPct(pVal, k)) / 100, ePct = CGFloat(statPct(eVal, k)) / 100
                    HStack(spacing: 8) {
                        GeometryReader { g in
                            HStack { Spacer(minLength: 0); Rectangle().fill(Theme.blue).frame(width: g.size.width * pPct) }
                                .background(Color.black.opacity(0.38))
                        }.frame(height: 9)
                        Text(label.uppercased())
                            .font(Theme.display(7.5))
                            .foregroundStyle(Theme.dim)
                            .frame(width: 96)
                            .multilineTextAlignment(.center)
                        GeometryReader { g in
                            HStack { Rectangle().fill(Theme.red).frame(width: g.size.width * ePct); Spacer(minLength: 0) }
                                .background(Color.black.opacity(0.38))
                        }.frame(height: 9)
                    }
                }
            }

            if !m.e.blurb.isEmpty {
                RetroCallout(text: m.e.blurb, border: Theme.line)
            }

            HStack(spacing: 10) {
                Button("Fight") {
                    AudioEngine.shared.startIfNeeded()
                    game.match = m
                    newFight()
                }.buttonStyle(RetroButtonStyle(fill: true))
                Button("Back") {
                    AudioEngine.shared.startIfNeeded()
                    switch back {
                    case .quick(let div, let pId, let vs): ui.show(.quick(div: div, pId: pId, vs: vs))
                    case .career: ui.show(.career(note: nil))
                    }
                }.buttonStyle(RetroButtonStyle(ghost: true, fill: true))
            }
        }
    }

    private func statVal(_ s: FStats, _ k: String) -> Double {
        switch k {
        case "power": return s.power; case "speed": return s.speed; case "chin": return s.chin; case "reach": return s.reach; default: return s.cardio
        }
    }

    private func tapeSide(_ s: FighterSpec, align: HorizontalAlignment, color: Color) -> some View {
        VStack(alignment: align, spacing: 4) {
            Text(s.nick.isEmpty ? " " : "“\(s.nick)”").font(Theme.body(17)).foregroundStyle(Theme.gold)
                .lineLimit(1).minimumScaleFactor(0.8)
            Text(s.full).font(Theme.display(10.5)).foregroundStyle(color)
                .multilineTextAlignment(align == .leading ? .leading : .trailing)
                .lineLimit(2).minimumScaleFactor(0.75)
            Text("\(s.rec[0])-\(s.rec[1])" + (s.from.isEmpty ? "" : " · \(s.from)")).font(Theme.body(18)).foregroundStyle(Theme.dim)
                .multilineTextAlignment(align == .leading ? .leading : .trailing)
            Text(s.styleName).font(Theme.body(18)).foregroundStyle(Theme.dim)
            if !s.traits.isEmpty {
                Text(s.traits.compactMap { TRAITS[$0]?.name }.joined(separator: " · "))
                    .font(Theme.body(17)).foregroundStyle(Theme.chalk)
                    .multilineTextAlignment(align == .leading ? .leading : .trailing)
            }
        }
        .frame(maxWidth: .infinity, alignment: align == .leading ? .leading : .trailing)
    }
}

// MARK: - Local Versus Setup

struct VersusView: View {
    var body: some View {
        let _ = ui.rev
        let j = VSJ ?? VersusJoin()
        let ready = j.src[0] != nil && j.src[1] != nil
        let anyJoined = j.src[0] != nil || j.src[1] != nil
        let pads = connectedPads()

        RetroCard(width: 560) {
            Text("LOCAL VERSUS").font(Theme.display(8)).foregroundStyle(Theme.dim)
            Text("TWO PLAYERS").font(Theme.display(15)).foregroundStyle(Theme.chalk)

            HStack(alignment: .top, spacing: 10) {
                slotView(title: "PLAYER 1", sub: "Blue", color: Theme.blue, src: j.src[0])
                slotView(title: "PLAYER 2", sub: "Red", color: Theme.red, src: j.src[1])
            }

            if j.src[0]?.kind == .tch && j.src[1]?.kind == .tch {
                RetroCallout(text: "Ready: both players on this touchscreen. Turn the screen sideways — P1 plays on the left half, P2 on the right half.", border: Theme.good)
            } else if j.src[0]?.kind == .kbs && j.src[1]?.kind == .kbs {
                RetroCallout(text: "Ready: both players on one keyboard (P1: WASD + R/T/F/G/Q/E, P2: Arrows + Y/U/H/J/I/O).", border: Theme.good)
            } else {
                Text(pads.isEmpty ? "No controllers detected yet. Connect controllers or pick touchscreen / keyboard below." : "Controllers detected: \(pads.count). Tap Join on a controller or pick a mode below.")
                    .font(Theme.body(19)).foregroundStyle(Theme.dim)
            }

            Button("Choose fighters" + (ready ? " (Ready)" : "")) {
                if vsStart() { ui.show(.quick(div: "lw", pId: nil, vs: true)) }
            }
            .buttonStyle(RetroButtonStyle(fill: true))
            .disabled(!ready)
            .opacity(ready ? 1 : 0.45)

            FlowLayout(spacing: 8) {
                Button("Both on touchscreen") {
                    if VSJ == nil { VSJ = VersusJoin() }
                    VSJ?.src = [InputSource(kind: .tch, side: 1), InputSource(kind: .tch, side: 2)]
                    ui.refresh()
                }.buttonStyle(RetroButtonStyle(ghost: true, small: true))

                Button("Both on keyboard") {
                    if VSJ == nil { VSJ = VersusJoin() }
                    VSJ?.src = [InputSource(kind: .kbs, side: 1), InputSource(kind: .kbs, side: 2)]
                    ui.refresh()
                }.buttonStyle(RetroButtonStyle(ghost: true, small: true))

                if !pads.isEmpty {
                    ForEach(Array(pads.enumerated()), id: \.offset) { idx, pad in
                        Button("Join Pad \(idx + 1)") {
                            if VSJ == nil { VSJ = VersusJoin() }
                            _ = vsJoin(InputSource(kind: .pad, idx: idx, id: pad.vendorName ?? "Controller"))
                            ui.refresh()
                        }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                    }
                }

                if anyJoined {
                    Button("Clear slots") {
                        VSJ = VersusJoin()
                        ui.refresh()
                    }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                }

                Button("Back") { VSJ = nil; showMenu() }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
            }
        }
    }

    private func slotView(title: String, sub: String, color: Color, src: InputSource?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(Text(title).font(Theme.display(9)).foregroundStyle(color)) \(Text("(\(sub))").font(Theme.body(17)).foregroundStyle(Theme.dim))")
            Text(labelFor(src)).font(Theme.body(18)).foregroundStyle(src == nil ? Theme.dim : Theme.chalk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.black.opacity(0.28))
        .overlay(Rectangle().stroke(src != nil ? color : Theme.line, lineWidth: src != nil ? 1.5 : 1))
    }

    private func labelFor(_ s: InputSource?) -> String {
        guard let s = s else { return "Waiting for input..." }
        switch s.kind {
        case .tch: return "Touch, \(s.side == 1 ? "left" : "right") half"
        case .kbs: return "Keyboard, \(s.side == 1 ? "left" : "right") side"
        case .kb: return "Keyboard"
        case .pad: return "Controller \(s.idx + 1)"
        default: return "Connected"
        }
    }
}

// MARK: - Hall of Fame

struct HOFView: View {
    var body: some View {
        RetroCard(width: 560) {
            Text("HALL OF FAME").font(Theme.display(8)).foregroundStyle(Theme.dim)
            Text("LEGENDS").font(Theme.display(16)).foregroundStyle(Theme.gold)

            if HOF.isEmpty {
                Text("Nobody yet. Retire a career and its record lives here.").font(Theme.body(20)).foregroundStyle(Theme.dim)
            } else {
                VStack(spacing: 8) {
                    ForEach(HOF) { h in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("\(h.w)-\(h.l)").font(Theme.display(10)).foregroundStyle(Theme.gold)
                                Text(h.name).font(Theme.display(10)).foregroundStyle(Theme.chalk)
                                Spacer()
                                Text(h.belts > 0 ? "CHAMPION" : "No belt").font(Theme.display(7.5)).foregroundStyle(h.belts > 0 ? Theme.good : Theme.dim)
                            }
                            Text((h.nick.isEmpty ? "" : "“\(h.nick)” · ") + "\(divOf(h.div).name) · retired at \(h.age)")
                                .font(Theme.body(18)).foregroundStyle(Theme.dim)
                            Text("\(h.ko) KO · \(h.sub) SUB · \(money(h.cash)) earned")
                                .font(Theme.body(18)).foregroundStyle(Theme.chalk)
                        }
                        .padding(10)
                        .background(Color.black.opacity(0.28))
                        .overlay(Rectangle().stroke(Theme.line, lineWidth: 1))
                    }
                }
            }

            Button("Back") { showMenu() }.buttonStyle(RetroButtonStyle())
        }
    }
}
#endif
