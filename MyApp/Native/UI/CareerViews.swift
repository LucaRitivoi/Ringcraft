#if os(iOS)
import SwiftUI

private let STYLE_BLURBS: [String: String] = [
    "wrestler": "Better takedowns, takedown defence and cardio.",
    "bjj": "Much tighter submissions, better escapes.",
    "mma": "A bit of everything.",
    "pressure": "Cardio and a little extra pop.",
    "brawler": "Big power and chin, less gas.",
    "boxer": "Faster hands.",
    "kicker": "Extra range and speed.",
    "counter": "Sturdier chin.",
    "sniper": "The longest reach.",
]

private let DIV_BLURBS: [String: String] = [
    "flw": "Fastest hands and pace in the sport.",
    "ftw": "Sharp footwork, quick combinations and high volume.",
    "lw": "The deepest, most balanced division in MMA.",
    "ww": "Heavy hitters mixed with elite wrestlers.",
    "mw": "Big frames, knockout power and dangerous submissions.",
    "hw": "One clean shot can end the night at any second.",
]

struct CareerCreateView: View {
    @State private var name = CC2.name
    @State private var nick = CC2.nick
    @State private var div = CC2.div
    @State private var style = CC2.style
    @State private var skin = CC2.skin
    @State private var hair = CC2.hair
    @State private var beard = CC2.beard
    @State private var bald = CC2.bald
    @State private var tr = CC2.tr

    var body: some View {
        let d = divOf(div)
        RetroCard(width: 620) {
            Text("NEW CAREER").font(Theme.display(8)).foregroundStyle(Theme.dim)
            Text("BUILD YOUR FIGHTER").font(Theme.display(15)).foregroundStyle(Theme.chalk)

            VStack(alignment: .leading, spacing: 8) {
                Text("NAME").font(Theme.display(8)).foregroundStyle(Theme.dim)
                RetroTextField(placeholder: "Your fighter name", text: $name, limit: 22)

                Text("NICKNAME (OPTIONAL)").font(Theme.display(8)).foregroundStyle(Theme.dim)
                RetroTextField(placeholder: "Optional", text: $nick, limit: 18)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("WEIGHT CLASS · \(d.lb) LB").font(Theme.display(8)).foregroundStyle(Theme.dim)
                DivTabs(selected: div) { div = $0 }
                if let blurb = DIV_BLURBS[div] {
                    Text(blurb).font(Theme.body(18)).foregroundStyle(Theme.dim)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("STYLE").font(Theme.display(8)).foregroundStyle(Theme.dim)
                FlowLayout(spacing: 6) {
                    ForEach(CSTYLES, id: \.self) { s in
                        RetroChip(title: STYLES[s]?.name ?? s, selected: s == style) { style = s }
                    }
                }
                Text(STYLE_BLURBS[style] ?? "").font(Theme.body(18)).foregroundStyle(Theme.dim)
            }

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("SKIN").font(Theme.display(8)).foregroundStyle(Theme.dim)
                    FlowLayout(spacing: 8) {
                        ForEach(["pale", "fair", "olive", "tan", "brown", "deep"], id: \.self) { k in
                            swatch(rgb: SKINS[k]!, selected: skin == k) { skin = k }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("HAIR").font(Theme.display(8)).foregroundStyle(Theme.dim)
                    FlowLayout(spacing: 8) {
                        ForEach(["black", "dark", "brown", "light", "red", "grey"], id: \.self) { k in
                            swatch(rgb: HAIRS[k]!, selected: hair == k) { hair = k }
                        }
                    }
                }
                FlowLayout(spacing: 8) {
                    RetroChip(title: beard ? "Beard: on" : "Beard: off", selected: beard) { beard.toggle() }
                    RetroChip(title: bald ? "Shaved head: on" : "Shaved head: off", selected: bald) { bald.toggle() }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("SHORTS").font(Theme.display(8)).foregroundStyle(Theme.dim)
                FlowLayout(spacing: 8) {
                    ForEach(Array(TRUNKS.enumerated()), id: \.offset) { idx, hex in
                        Button { tr = idx } label: {
                            ZStack {
                                Rectangle().fill(colorFromHex(hex))
                                    .frame(width: 28, height: 28)
                                    .overlay(Rectangle().stroke(tr == idx ? Theme.gold : Theme.line, lineWidth: tr == idx ? 3 : 1))
                                if tr == idx {
                                    Image(systemName: "checkmark").font(.system(size: 11, weight: .black)).foregroundStyle(.white)
                                        .shadow(color: .black, radius: 1)
                                }
                            }
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }

            RetroCallout(text: "You start 0-0 on The Proving Ground. A first-round finish earns an instant Ringcraft FC contract.", border: Theme.line)

            HStack(spacing: 10) {
                Button("Start career") {
                    AudioEngine.shared.startIfNeeded()
                    CC2 = CarDraft(name: name, nick: nick, div: div, style: style, skin: skin, hair: hair, beard: beard, bald: bald, tr: tr)
                    carNew()
                    ui.show(.career(note: nil))
                }.buttonStyle(RetroButtonStyle(fill: true))
                Button("Back") { showMenu() }.buttonStyle(RetroButtonStyle(ghost: true, fill: true))
            }
        }
    }

    private func swatch(rgb: [Double], selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Rectangle().fill(Color(red: rgb[0] / 255, green: rgb[1] / 255, blue: rgb[2] / 255))
                    .frame(width: 28, height: 28)
                    .overlay(Rectangle().stroke(selected ? Theme.gold : Theme.line, lineWidth: selected ? 3 : 1))
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .black)).foregroundStyle(.white)
                        .shadow(color: .black, radius: 1)
                }
            }
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func colorFromHex(_ hex: String) -> Color {
        let h = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let n = UInt32(h, radix: 16) ?? 0
        return Color(hex: n)
    }
}

struct CareerHubView: View {
    @State var note: String?
    @State private var confirmRetire = false

    var body: some View {
        let _ = ui.rev
        if let c = CAR {
            if c.victory {
                CareerVictoryView()
            } else {
                hubBody(c)
            }
        } else {
            CareerCreateView()
        }
    }

    private func hubBody(_ c: CareerSave) -> some View {
        let o = carOffer()
        let e = cSpec(o.id)
        let L = c.rfc.ladder
        let myRank = L.firstIndex(of: "you") ?? -1
        let d = divOf(c.div)
        let di = DIVS.firstIndex { $0.id == c.div } ?? 0
        let stageTxt = c.stage == "RFC" ? "Ringcraft FC · " + (myRank < 0 ? "Unranked" : rk(myRank))
            : c.stage == "PG" ? "The Proving Ground" : "Iron Circuit · regional"
        let oRank = o.org == "RFC" ? (L.firstIndex(of: o.id) ?? -1) : -1
        let rivalRec = c.rivals[o.id]

        return RetroCard(width: 660) {
            if confirmRetire {
                Text("RETIRE").font(Theme.display(8)).foregroundStyle(Theme.dim)
                Text("HANG UP THE GLOVES?").font(Theme.display(15)).foregroundStyle(Theme.chalk)
                Text("\(c.name) (\(c.w)-\(c.l)) retires for good and enters the Hall of Fame.").font(Theme.body(20)).foregroundStyle(Theme.dim)
                HStack(spacing: 10) {
                    Button("Retire") { retireToHOF(c); ui.show(.hof) }.buttonStyle(RetroButtonStyle(fill: true, danger: true))
                    Button("Keep fighting") { confirmRetire = false }.buttonStyle(RetroButtonStyle(ghost: true, fill: true))
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    Text("CAREER · \(d.name.uppercased())").font(Theme.display(8)).foregroundStyle(Theme.dim)
                    Text(c.name).font(Theme.display(17)).foregroundStyle(Theme.chalk)
                    if !c.nick.isEmpty { Text("“\(c.nick)”").font(Theme.body(19)).foregroundStyle(Theme.gold) }
                    Text("\(c.w)-\(c.l) · \(c.ko) KO/TKO · \(c.sub) SUB · \(STYLES[c.style]?.name ?? c.style) · Age \(carAge()) · \(c.fans) fans · \(money(c.cash)) earned" + (c.rfc.defenses > 0 ? " · \(c.rfc.defenses) defence\(c.rfc.defenses > 1 ? "s" : "")" : ""))
                        .font(Theme.body(18)).foregroundStyle(Theme.dim)
                    HStack(spacing: 8) {
                        Text(stageTxt).font(Theme.body(20)).foregroundStyle(Theme.chalk)
                        if c.rfc.belts > 0 {
                            Text("CHAMPION").font(Theme.display(7.5)).foregroundStyle(Theme.buttonText)
                                .padding(.horizontal, 7).padding(.vertical, 4).background(Theme.gold)
                        }
                    }
                }

                if let n = note, !n.isEmpty {
                    RetroCallout(text: n, border: Theme.gold)
                }

                if c.stage == "PG" {
                    RetroCallout(text: "The Road: Finish your Proving Ground opponent in Round 1 for an instant Ringcraft FC contract, or win to climb through the Iron Circuit.", border: Theme.line)
                } else if c.stage == "IC" {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("CALL-UP METER").font(Theme.display(8)).foregroundStyle(Theme.gold)
                        GeometryReader { g in
                            Rectangle().fill(Theme.gold).frame(width: g.size.width * CGFloat(min(1, c.icPts / 4)))
                                .frame(maxWidth: .infinity, alignment: .leading).background(Color.black.opacity(0.38))
                        }.frame(height: 10).overlay(Rectangle().stroke(Theme.line, lineWidth: 1))
                        Text("Win on the Iron Circuit to earn a Ringcraft FC call-up. Finishes count double; losses set you back.").font(Theme.body(17)).foregroundStyle(Theme.dim)
                    }
                }

                if let evIdx = c.ev, evIdx < EVENTS.count {
                    let ev = EVENTS[evIdx]
                    VStack(alignment: .leading, spacing: 8) {
                        Text("BETWEEN FIGHTS · \(ev.t.uppercased())").font(Theme.display(8)).foregroundStyle(Theme.gold)
                        Text(ev.q).font(Theme.body(19)).foregroundStyle(Theme.chalk)
                        FlowLayout(spacing: 8) {
                            ForEach(Array(ev.opts.enumerated()), id: \.offset) { idx, opt in
                                Button(opt.label) {
                                    note = carEventPick(idx)
                                    ui.refresh()
                                }.buttonStyle(RetroButtonStyle(ghost: idx > 0, small: true))
                            }
                        }
                    }
                    .padding(11).background(Color.black.opacity(0.28)).overlay(Rectangle().stroke(Theme.gold, lineWidth: 1.5))
                }

                RetroDivider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("NEXT FIGHT · \(ORG[o.org]?.name.uppercased() ?? o.org)" + (o.title ? " · TITLE FIGHT" : "") + " · \(o.rounds) ROUNDS")
                        .font(Theme.display(8)).foregroundStyle(Theme.gold)

                    let rivalBadge: String = {
                        guard let rv = rivalRec, rv.w + rv.l > 0 else { return "" }
                        return " · H2H \(rv.w)-\(rv.l)"
                    }()
                    FighterButtonRow(rank: (oRank >= 0 ? "\(rk(oRank)) · " : "") + e.styleName + rivalBadge,
                                     full: e.full, sub: "“\(e.nick)” · \(e.rec[0])-\(e.rec[1])", highlight: true) {
                        launchFight(c)
                    }
                    if !o.why.isEmpty { Text(o.why).font(Theme.body(18)).foregroundStyle(Theme.dim) }
                    if let sig = e.sig { Text("Watch for: \(sig.name).").font(Theme.body(18)).foregroundStyle(Theme.gold) }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("FIGHT CAMP FOCUS").font(Theme.display(8)).foregroundStyle(Theme.dim)
                    FlowLayout(spacing: 6) {
                        ForEach(CAMPS, id: \.id) { cp in
                            RetroChip(title: cp.name, selected: c.camp == cp.id) { c.camp = cp.id; saveCar(); ui.refresh() }
                        }
                    }
                    Text(CAMPS.first { $0.id == c.camp }?.txt ?? "").font(Theme.body(17)).foregroundStyle(Theme.dim)

                    Text("CAMP INTENSITY").font(Theme.display(8)).foregroundStyle(Theme.dim).padding(.top, 4)
                    FlowLayout(spacing: 6) {
                        ForEach(CAMPK, id: \.id) { ck in
                            RetroChip(title: ck.name, selected: c.campK == ck.id) { c.campK = ck.id; saveCar(); ui.refresh() }
                        }
                    }
                    Text(CAMPK.first { $0.id == c.campK }?.txt ?? "").font(Theme.body(17)).foregroundStyle(Theme.dim)
                }

                Button("To the fight") { launchFight(c) }.buttonStyle(RetroButtonStyle(fill: true))

                FlowLayout(spacing: 8) {
                    if o.org != "PG" && !o.title && !c.declined {
                        Button("Ask for someone else") {
                            c.declined = true
                            c.recent.insert(o.id, at: 0)
                            if c.recent.count > 4 { c.recent = Array(c.recent.prefix(4)) }
                            _ = carOffer(force: true)
                            note = "Your manager makes some calls. New opponent below."
                            ui.refresh()
                        }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                    }
                    if myRank == 0 && di < DIVS.count - 1 {
                        Button("Move up to \(DIVS[di + 1].name)") {
                            carMoveUp(DIVS[di + 1].id)
                            note = "You move up to \(DIVS[di + 1].name). New division, new ladder: you start at #8."
                            ui.refresh()
                        }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                    }
                }

                if c.pts > 0 {
                    RetroDivider()
                    Text("TRAINING CAMP · \(c.pts) POINT" + (c.pts > 1 ? "S" : "")).font(Theme.display(8.5)).foregroundStyle(Theme.gold)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 8)], spacing: 8) {
                        ForEach(UPG2, id: \.0) { k, label, desc in
                            let lv = c.ups[k] ?? 0
                            Button {
                                if c.pts > 0 && lv < 10 { c.ups[k] = lv + 1; c.pts -= 1; saveCar(); ui.refresh() }
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(label.uppercased()).font(Theme.display(8)).foregroundStyle(Theme.chalk)
                                        Spacer()
                                        Text("\(lv)/10").font(Theme.display(8)).foregroundStyle(lv >= 10 ? Theme.good : Theme.gold)
                                    }
                                    RetroPips(filled: lv, total: 10, color: lv >= 10 ? Theme.good : Theme.gold)
                                    Text(desc).font(Theme.body(16)).foregroundStyle(Theme.dim).lineLimit(2)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.black.opacity(0.26))
                                .overlay(Rectangle().stroke(lv >= 10 ? Theme.line : Theme.gold.opacity(0.75), lineWidth: 1))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(lv >= 10)
                            .opacity(lv >= 10 ? 0.5 : 1)
                        }
                    }
                }

                if c.stage == "RFC" {
                    RetroDivider()
                    Text("RINGCRAFT FC \(d.name.uppercased()) RANKINGS").font(Theme.display(8)).foregroundStyle(Theme.dim)
                    VStack(spacing: 3) {
                        ForEach(Array(L.enumerated()), id: \.offset) { idx, fid in
                            let sp = cSpec(fid)
                            HStack {
                                Text(rk(idx)).font(Theme.display(7.5)).frame(width: 72, alignment: .leading)
                                Text(sp.full).font(Theme.body(19)).frame(maxWidth: .infinity, alignment: .leading)
                                Text("\(sp.rec[0])-\(sp.rec[1])").font(Theme.body(18))
                            }
                            .foregroundStyle(fid == "you" ? Theme.gold : fid == o.id ? Theme.good : Theme.chalk)
                            .padding(.vertical, 4).padding(.horizontal, 6)
                            .background(fid == "you" ? Color.black.opacity(0.35) : Color.clear)
                        }
                    }
                }

                if !c.news.isEmpty {
                    RetroDivider()
                    Text("HEADLINES").font(Theme.display(8)).foregroundStyle(Theme.dim)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(c.news.prefix(4).enumerated()), id: \.offset) { _, line in
                            Text("• " + line).font(Theme.body(17)).foregroundStyle(Theme.dim)
                        }
                    }
                }

                if !c.history.isEmpty {
                    RetroDivider()
                    Text("FIGHT HISTORY").font(Theme.display(8)).foregroundStyle(Theme.dim)
                    VStack(spacing: 4) {
                        ForEach(Array(c.history.prefix(6).enumerated()), id: \.offset) { _, h in
                            HStack {
                                Text(h.win ? "W" : "L").font(Theme.display(8)).foregroundStyle(h.win ? Theme.good : Theme.bad).frame(width: 22)
                                Text(h.opp).font(Theme.body(19)).foregroundStyle(Theme.chalk).frame(maxWidth: .infinity, alignment: .leading)
                                Text(ORG[h.org]?.short ?? h.org).font(Theme.body(17)).foregroundStyle(Theme.dim)
                                Text(h.how == "decision" ? "Dec" : "\(h.how) R\(h.rd)").font(Theme.body(17)).foregroundStyle(Theme.dim)
                            }
                        }
                    }
                }

                RetroDivider()

                FlowLayout(spacing: 8) {
                    Button("Main menu") { showMenu() }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                    Button("Retire") { confirmRetire = true }.buttonStyle(RetroButtonStyle(ghost: true, small: true, danger: true))
                }
            }
        }
    }

    private func launchFight(_ c: CareerSave) {
        AudioEngine.shared.startIfNeeded()
        c.declined = false; saveCar()
        let m = carMatch()
        ui.pendingMatch = m; game.match = m; makeFighters(); sfx.react("roar", 0.35)
        ui.show(.tape(id: m.e.id, back: .career))
    }
}

struct CareerVictoryView: View {
    var body: some View {
        if let c = CAR {
            RetroCard(width: 540) {
                Text("UNDISPUTED").font(Theme.display(8)).foregroundStyle(Theme.gold)
                Text("SIX BELTS").font(Theme.display(18)).foregroundStyle(Theme.chalk)
                Text("\(c.name) has held the title in every division: \(c.rfc.divBelts.map { divOf($0).name }.joined(separator: ", ")).")
                    .font(Theme.body(20)).foregroundStyle(Theme.chalk)
                Text("\(c.w)-\(c.l) · \(c.ko) KO · \(c.sub) SUB · \(money(c.cash)) earned · \(c.fans) fans")
                    .font(Theme.body(19)).foregroundStyle(Theme.dim)
                HStack(spacing: 10) {
                    Button("Keep fighting") {
                        c.victory = false; saveCar()
                        ui.show(.career(note: "Undisputed. Now defend them all."))
                    }.buttonStyle(RetroButtonStyle(fill: true))
                    Button("Retire") {
                        retireToHOF(c)
                        ui.show(.hof)
                    }.buttonStyle(RetroButtonStyle(ghost: true, fill: true))
                }
            }
        }
    }
}
#endif
