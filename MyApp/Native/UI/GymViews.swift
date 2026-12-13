#if os(iOS)
import SwiftUI

struct GymNewView: View {
    @State private var name = ""
    var body: some View {
        RetroCard(width: 520) {
            Text("GYM MODE").font(Theme.display(8)).foregroundStyle(Theme.dim)
            Text("OPEN YOUR GYM").font(Theme.display(15)).foregroundStyle(Theme.chalk)
            Text("You run a fight team. Sign fighters, book their fights, play the big ones yourself, and build a gym that holds belts in every division.")
                .font(Theme.body(19)).foregroundStyle(Theme.dim)
            RetroTextField(placeholder: "Iron Lion MMA", text: $name, limit: 22)
            HStack(spacing: 10) {
                Button("Open the doors") {
                    AudioEngine.shared.startIfNeeded()
                    newGym(name)
                    ui.show(.gym(note: nil))
                }.buttonStyle(RetroButtonStyle(fill: true))
                Button("Back") { showMenu() }.buttonStyle(RetroButtonStyle(ghost: true, fill: true))
            }
        }
    }
}

private struct GymHeader: View {
    let g: GymSave
    var body: some View {
        let belts = g.ladders.keys.filter { d in if let top = g.ladders[d]?.first { return gf(top) != nil } else { return false } }.count
        VStack(alignment: .leading, spacing: 5) {
            Text("SEASON \(g.season) · WEEK \(g.week)/\(SEASON_WEEKS)").font(Theme.display(8)).foregroundStyle(Theme.dim)
            Text(g.name).font(Theme.display(16)).foregroundStyle(Theme.chalk)
            FlowLayout(spacing: 12) {
                Text(money(g.money)).foregroundStyle(g.money < 0 ? Theme.bad : Theme.gold)
                Text("FANS \(g.fans)%").foregroundStyle(Theme.chalk)
                Text("\(g.wins)-\(g.losses)").foregroundStyle(Theme.chalk)
                Text("BELTS \(belts)").foregroundStyle(Theme.good)
            }.font(Theme.display(8.5))
        }
    }
}

struct GymHubView: View {
    @State var note: String?
    @State private var confirmReleaseId: String? = nil

    var body: some View {
        let _ = ui.rev
        if let g = GYM {
            let anyBooked = !g.booked.isEmpty
            RetroCard(width: 660) {
                GymHeader(g: g)

                if let n = note, !n.isEmpty {
                    RetroCallout(text: n, border: Theme.gold)
                }

                if let evIdx = g.ev, evIdx < EVENTS.count {
                    let ev = EVENTS[evIdx]
                    VStack(alignment: .leading, spacing: 8) {
                        Text("GYM EVENT · \(ev.t.uppercased())").font(Theme.display(8)).foregroundStyle(Theme.gold)
                        Text(ev.q).font(Theme.body(19)).foregroundStyle(Theme.chalk)
                        FlowLayout(spacing: 8) {
                            ForEach(Array(ev.opts.enumerated()), id: \.offset) { idx, opt in
                                Button(opt.label) {
                                    gymEventPick(idx)
                                    note = "\(ev.t): \(opt.label)."
                                    ui.refresh()
                                }.buttonStyle(RetroButtonStyle(ghost: idx > 0, small: true))
                            }
                        }
                    }.padding(11).background(Color.black.opacity(0.28)).overlay(Rectangle().stroke(Theme.gold, lineWidth: 1.5))
                }

                RetroDivider()

                if g.roster.isEmpty {
                    RetroCallout(text: "No fighters on the roster yet. Sign free agents to start booking fights!", border: Theme.line)
                } else {
                    VStack(spacing: 10) {
                        ForEach(g.roster, id: \.id) { f in
                            fighterCard(g, f)
                        }
                    }
                }

                Button(anyBooked ? "Fight night (\(g.booked.count))" : "Next week") {
                    AudioEngine.shared.startIfNeeded()
                    if anyBooked {
                        let n = GymNightState()
                        n.list = g.booked.compactMap { fid, oid in
                            guard let f = gf(fid), f.inj == 0 else { return nil }
                            return GymNightBout(fid: fid, oid: oid)
                        }
                        gymNight = n
                        ui.show(.gymNight)
                    } else {
                        let res = gymAdvanceWeek([])
                        note = res.note
                        if res.bankrupt { ui.show(.gymOver) } else { ui.refresh() }
                    }
                }.buttonStyle(RetroButtonStyle(fill: true))

                FlowLayout(spacing: 8) {
                    Button("Free agents") { ui.show(.gymFA) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                    Button("Facilities") { ui.show(.gymFac) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                    Button("Rankings") { ui.show(.gymRanks(div: g.roster.first?.div ?? "lw")) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                    Button("News") { ui.show(.gymNews) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                    Button("Main menu") { showMenu() }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                }
            }
        } else {
            GymNewView()
        }
    }

    private func fighterCard(_ g: GymSave, _ f: PoolFighter) -> some View {
        let r = rankOf(f.id), opp = g.booked[f.id], o = opp.flatMap { findFighter($0) }
        let moraleCol: Color = f.morale >= 65 ? Theme.good : f.morale >= 35 ? Theme.gold : Theme.bad
        let confirmingRelease = confirmReleaseId == f.id
        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 10) {
                VStack(spacing: 2) {
                    Text("\(ovr(f))").font(Theme.display(14)).foregroundStyle(Theme.gold)
                    Text("OVR").font(Theme.display(6.5)).foregroundStyle(Theme.dim)
                }
                .frame(width: 44)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.3))
                .overlay(Rectangle().stroke(Theme.gold.opacity(0.6), lineWidth: 1))

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(f.first) \(f.last)").font(Theme.display(10.5)).foregroundStyle(Theme.chalk)
                    Text("“\(f.nick)” · \(divOf(f.div).name) · \(rankName(r)) · \(f.rec[0])-\(f.rec[1])")
                        .font(Theme.body(18)).foregroundStyle(Theme.dim)
                }
                Spacer(minLength: 0)
            }

            FlowLayout(spacing: 10) {
                Text("AGE \(f.age)")
                Text("\(f.contract) FIGHTS LEFT")
                Text("\(f.pts) PTS").foregroundStyle(f.pts > 0 ? Theme.gold : Theme.dim)
            }.font(Theme.display(7.5)).foregroundStyle(Theme.dim)

            HStack(spacing: 8) {
                Text("MORALE \(f.morale)%").font(Theme.display(7)).foregroundStyle(moraleCol)
                GeometryReader { geo in
                    Rectangle().fill(moraleCol)
                        .frame(width: geo.size.width * CGFloat(clamp(Double(f.morale) / 100, 0, 1)))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.black.opacity(0.38))
                }.frame(height: 6)
            }

            if f.inj > 0 {
                Text("INJURED \(f.inj) WK").font(Theme.display(8)).foregroundStyle(Theme.bad)
            } else if let o = o, let oppId = opp {
                Text("Booked vs \(fullName(o.fd)) (\(rankName(ladderOf(f.div).firstIndex(of: oppId) ?? 99)))")
                    .font(Theme.body(19)).foregroundStyle(Theme.good)
            } else {
                Text("No fight booked").font(Theme.body(18)).foregroundStyle(Theme.dim)
            }

            FlowLayout(spacing: 8) {
                if f.inj == 0 {
                    if opp != nil {
                        Button("Cancel bout") { g.booked.removeValue(forKey: f.id); saveGym(); ui.refresh() }
                            .buttonStyle(RetroButtonStyle(ghost: true, small: true))
                    } else {
                        Button("Book fight") { ui.show(.gymBook(fid: f.id)) }
                            .buttonStyle(RetroButtonStyle(small: true))
                    }
                }
                Button(f.pts > 0 ? "Train (\(f.pts))" : "Train") { ui.show(.gymTrain(fid: f.id)) }
                    .buttonStyle(RetroButtonStyle(ghost: true, small: true))
                if f.contract == 0 {
                    let c = renewCost(f)
                    Button("Renew \(money(c))") {
                        if g.money < c { note = "Not enough money to renew \(f.last)."; ui.refresh(); return }
                        g.money -= c; f.salary = Int((Double(c) / 4).rounded()); f.contract = 6
                        f.morale = Int(clamp(Double(f.morale + 10), 0, 100))
                        gymNews("\(f.last) signed a new 6-fight deal."); saveGym(); ui.refresh()
                    }.buttonStyle(RetroButtonStyle(small: true))
                }
                if confirmingRelease {
                    Button("Confirm release") {
                        note = gymReleaseFighter(f.id)
                        confirmReleaseId = nil
                        ui.refresh()
                    }.buttonStyle(RetroButtonStyle(small: true, danger: true))
                    Button("Keep") { confirmReleaseId = nil }
                        .buttonStyle(RetroButtonStyle(ghost: true, small: true))
                } else {
                    Button("Release") { confirmReleaseId = f.id }
                        .buttonStyle(RetroButtonStyle(ghost: true, small: true, danger: true))
                }
            }
        }
        .padding(11)
        .background(Color.black.opacity(0.28))
        .overlay(Rectangle().stroke(Theme.line, lineWidth: 1))
    }
}

struct GymBookView: View {
    let fid: String
    var body: some View {
        if let g = GYM, let f = gf(fid) {
            let opts = gymOffers(f)
            RetroCard(width: 560) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("BOOK A FIGHT").font(Theme.display(8)).foregroundStyle(Theme.dim)
                        Text("\(f.first) \(f.last) · \(ovr(f)) OVR · \(rankName(rankOf(fid)))")
                            .font(Theme.display(9.5)).foregroundStyle(Theme.gold)
                    }
                    Spacer(minLength: 4)
                    Button("Back") { ui.show(.gym(note: nil)) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                }
                VStack(spacing: 8) {
                    ForEach(opts) { o in
                        if let r = findFighter(o.id) {
                            let sp = rosterSpec(o.id)
                            FighterButtonRow(
                                rank: "\(o.tag) · \(rankName(o.rank)) · \(rosterOvr(o.id)) OVR",
                                full: fullName(r.fd),
                                sub: "“\(r.fd.nick)” · \(sp.rec[0])-\(sp.rec[1]) · \(sp.styleName) · purse \(money(purseFor(o.rank)))"
                            ) {
                                g.booked[fid] = o.id; saveGym(); ui.show(.gym(note: nil))
                            }
                        }
                    }
                }
                Button("Back") { ui.show(.gym(note: nil)) }.buttonStyle(RetroButtonStyle(ghost: true))
            }
        }
    }
}

struct GymTrainView: View {
    let fid: String
    var body: some View {
        let _ = ui.rev
        if let g = GYM, let f = gf(fid) {
            let cap: (String) -> Double = { k in f.base[k] * (1 + 0.06 + 0.22 * f.pot) }
            let step = 0.012 * (1 + Double(g.fac.coach - 1) * 0.35)
            RetroCard(width: 540) {
                Text("TRAINING CAMP · \(f.first) \(f.last)").font(Theme.display(8)).foregroundStyle(Theme.dim)
                Text("\(f.pts) POINTS · \(ovr(f)) OVR").font(Theme.display(14)).foregroundStyle(Theme.chalk)
                Text("Points come from fights (better training facilities give more). Potential: \(Int((f.pot * 100).rounded()))%.")
                    .font(Theme.body(18)).foregroundStyle(Theme.dim)
                VStack(spacing: 8) {
                    ForEach(UPG, id: \.0) { k, label, desc in
                        let at = f.stats[k] >= cap(k)
                        FighterButtonRow(rank: "RATING \(statPct(f.stats[k], k))", full: label, sub: at ? "MAXED for his potential" : desc, disabled: f.pts < 1 || at) {
                            guard f.pts >= 1 else { return }
                            f.pts -= 1
                            f.stats[k] = (min(cap(k), f.stats[k] * (1 + step)) * 10000).rounded() / 10000
                            saveGym(); ui.refresh()
                        }
                    }
                }
                Button("Back") { ui.show(.gym(note: nil)) }.buttonStyle(RetroButtonStyle(ghost: true))
            }
        }
    }
}

struct GymFAView: View {
    var body: some View {
        let _ = ui.rev
        if let g = GYM {
            RetroCard(width: 600) {
                HStack(alignment: .top) {
                    GymHeader(g: g)
                    Spacer(minLength: 6)
                    Button("Back") { ui.show(.gym(note: nil)) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                }
                Text("FREE AGENTS · ROSTER \(g.roster.count)/\(ROSTER_MAX)").font(Theme.display(8.5)).foregroundStyle(Theme.gold)
                if g.fa.isEmpty {
                    RetroCallout(text: "No free agents available right now. Advance a week to scout new talent.", border: Theme.line)
                } else {
                    VStack(spacing: 8) {
                        ForEach(Array(g.fa.enumerated()), id: \.element.id) { idx, f in
                            FighterButtonRow(
                                rank: "\(ovr(f)) OVR · \(divOf(f.div).name) · age \(f.age) · pot \(Int((f.pot * 100).rounded()))%",
                                full: "\(f.first) \(f.last)",
                                sub: "“\(f.nick)” · \(f.from) · \(STYLES[f.style]?.name ?? f.style) · \(f.rec[0])-\(f.rec[1]) · fee \(money(f.fee)) · \(money(f.ask))/fight",
                                disabled: g.roster.count >= ROSTER_MAX || g.money < f.fee
                            ) {
                                guard g.money >= f.fee && g.roster.count < ROSTER_MAX else { return }
                                g.money -= f.fee; f.salary = f.ask; f.contract = 6
                                g.fa.remove(at: idx); g.roster.append(f)
                                g.ladders[f.div, default: []].append(f.id)
                                gymNews("Signed \(f.first) \(f.last) (\(divOf(f.div).name)).")
                                saveGym(); ui.refresh()
                            }
                        }
                    }
                }
                Button("Back") { ui.show(.gym(note: nil)) }.buttonStyle(RetroButtonStyle(ghost: true))
            }
        }
    }
}

struct GymFacView: View {
    var body: some View {
        let _ = ui.rev
        if let g = GYM {
            RetroCard(width: 560) {
                GymHeader(g: g)
                Text("FACILITIES · UPKEEP \(money(gymUpkeep()))/WK").font(Theme.display(8.5)).foregroundStyle(Theme.gold)
                VStack(spacing: 10) {
                    facRow(g, key: "train", lv: g.fac.train, name: "Training room", desc: "More training points from every fight") { g.fac.train += 1 }
                    facRow(g, key: "coach", lv: g.fac.coach, name: "Coaching staff", desc: "Each training point improves fighters more") { g.fac.coach += 1 }
                    facRow(g, key: "med", lv: g.fac.med, name: "Medical team", desc: "Fewer injuries, faster recovery") { g.fac.med += 1 }
                }
                Button("Back") { ui.show(.gym(note: nil)) }.buttonStyle(RetroButtonStyle(ghost: true))
            }
        }
    }

    private func facRow(_ g: GymSave, key: String, lv: Int, name: String, desc: String, onUpgrade: @escaping () -> Void) -> some View {
        let c = facCost(key)
        let disabled = lv >= 5 || g.money < c
        return Button {
            guard g.money >= c && lv < 5 else { return }
            g.money -= c; onUpgrade()
            gymNews("Upgraded \(name.lowercased()) to level \(lv + 1).")
            saveGym(); ui.refresh()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(name).font(Theme.display(10.5)).foregroundStyle(Theme.chalk)
                    Spacer()
                    Text(lv >= 5 ? "MAXED" : "LV \(lv)/5 · \(money(c))").font(Theme.display(8)).foregroundStyle(lv >= 5 ? Theme.good : Theme.gold)
                }
                RetroPips(filled: lv, total: 5, color: lv >= 5 ? Theme.good : Theme.gold)
                Text(desc).font(Theme.body(18)).foregroundStyle(Theme.dim)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black.opacity(0.28))
            .overlay(Rectangle().stroke(disabled ? Theme.line : Theme.gold.opacity(0.8), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
    }
}

struct GymRanksView: View {
    @State var div: String
    var body: some View {
        let lad = ladderOf(div)
        let shown = Array(lad.prefix(16)) + lad.dropFirst(16).filter { gf($0) != nil }
        RetroCard(width: 600) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("RANKINGS").font(Theme.display(8)).foregroundStyle(Theme.dim)
                    Text(divOf(div).name.uppercased()).font(Theme.display(14)).foregroundStyle(Theme.gold)
                }
                Spacer(minLength: 4)
                Button("Back") { ui.show(.gym(note: nil)) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
            }
            DivTabs(selected: div) { div = $0 }
            VStack(spacing: 3) {
                ForEach(shown, id: \.self) { id in
                    let f = gf(id), r = f == nil ? findFighter(id) : nil
                    let real = lad.firstIndex(of: id) ?? 99
                    HStack {
                        Text(rankName(real)).font(Theme.display(7.5)).frame(width: 58, alignment: .leading)
                        Text(f != nil ? "\(f!.first) \(f!.last)" : (r.map { fullName($0.fd) } ?? id)).font(Theme.body(19)).frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(f != nil ? ovr(f!) : rosterOvr(id)) OVR").font(Theme.body(17))
                        Text(f != nil ? "\(f!.rec[0])-\(f!.rec[1])" : "\(rosterSpec(id).rec[0])-\(rosterSpec(id).rec[1])").font(Theme.body(17)).frame(width: 50, alignment: .trailing)
                    }
                    .foregroundStyle(f != nil ? Theme.gold : Theme.chalk)
                    .padding(.vertical, 4).padding(.horizontal, 6)
                    .background(f != nil ? Color.black.opacity(0.35) : Color.clear)
                }
            }
            Button("Back") { ui.show(.gym(note: nil)) }.buttonStyle(RetroButtonStyle(ghost: true))
        }
    }
}

struct GymNewsView: View {
    var body: some View {
        if let g = GYM {
            RetroCard(width: 560) {
                Text("GYM NEWS").font(Theme.display(12)).foregroundStyle(Theme.gold)
                if g.news.isEmpty {
                    Text("No headlines yet. Book fights and advance weeks to make news.").font(Theme.body(19)).foregroundStyle(Theme.dim)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(g.news) { n in
                            Text("\(Text("S\(n.s) W\(n.w) ").foregroundStyle(Theme.dim))\(Text(n.t).foregroundStyle(Theme.chalk))")
                                .font(Theme.body(19))
                        }
                    }
                }
                Button("Back") { ui.show(.gym(note: nil)) }.buttonStyle(RetroButtonStyle(ghost: true))
            }
        }
    }
}

struct GymNightView: View {
    var body: some View {
        let _ = ui.rev
        if let g = GYM, let gn = gymNight {
            if let next = gn.list.first(where: { !$0.done }), let f = gf(next.fid), let o = findFighter(next.oid) {
                let oi = ladderOf(f.div).firstIndex(of: next.oid) ?? 15
                let title = oi == 0
                RetroCard(width: 560) {
                    Text("FIGHT NIGHT · WEEK \(g.week)").font(Theme.display(8)).foregroundStyle(Theme.dim)
                    ForEach(gn.results) { r in
                        Text(r.line).font(Theme.body(18)).foregroundStyle(r.win ? Theme.good : Theme.bad)
                    }
                    Text("\(f.last) vs \(o.fd.last)").font(Theme.display(15)).foregroundStyle(Theme.chalk)
                    Text((title ? "TITLE FIGHT · 5 ROUNDS" : "\(divOf(f.div).name) · 3 rounds") + " · purse \(money(purseFor(oi)))")
                        .font(Theme.body(19)).foregroundStyle(title ? Theme.good : Theme.dim)
                    HStack(spacing: 10) {
                        Button("Play it") {
                            AudioEngine.shared.startIfNeeded()
                            let m = MatchSpec(p: gymSpec(f), e: rosterSpec(next.oid))
                            m.rounds = title ? 5 : 3; m.title = title; m.mode = "gym"; m.gymId = next.fid
                            game.match = m
                            newFight()
                        }.buttonStyle(RetroButtonStyle(fill: true))
                        Button("Sim it") {
                            let res = simFight(gymSpec(f), rosterSpec(next.oid), title ? 5 : 3)
                            if let idx = gn.list.firstIndex(where: { $0.fid == next.fid && !$0.done }) {
                                gn.list[idx].done = true
                            }
                            let line = gymApplyResult(next.fid, next.oid, res.win, res.how, res.rd, title)
                            gn.results.append(GymNightResult(win: res.win, line: line))
                            saveGym(); ui.refresh()
                        }.buttonStyle(RetroButtonStyle(ghost: true, fill: true))
                    }
                }
            } else {
                RetroCard(width: 520) {
                    Text("FIGHT NIGHT COMPLETE").font(Theme.display(11)).foregroundStyle(Theme.gold)
                    ForEach(gn.results) { r in
                        Text(r.line).font(Theme.body(19)).foregroundStyle(r.win ? Theme.good : Theme.bad)
                    }
                    Button("Continue") {
                        let r = gn.results
                        gymNight = nil
                        let res = gymAdvanceWeek(r)
                        if res.bankrupt { ui.show(.gymOver) } else { ui.show(.gym(note: res.note)) }
                    }.buttonStyle(RetroButtonStyle(fill: true))
                }
            }
        }
    }
}

struct GymOverView: View {
    var body: some View {
        if let g = GYM {
            RetroCard(width: 520) {
                Text("GAME OVER").font(Theme.display(8)).foregroundStyle(Theme.bad)
                Text("THE GYM IS BROKE").font(Theme.display(15)).foregroundStyle(Theme.chalk)
                Text("\(g.name) ran out of money in season \(g.season). Record: \(g.wins)-\(g.losses).")
                    .font(Theme.body(20)).foregroundStyle(Theme.chalk)
                Text("A gym needs money for the rent, the coaches and the fighters. Book fights, win purses, and keep the upkeep low.")
                    .font(Theme.body(18)).foregroundStyle(Theme.dim)
                HStack(spacing: 10) {
                    Button("Start a new gym") {
                        GYM = nil; Store.set("gym1", nil); ui.show(.gymNew)
                    }.buttonStyle(RetroButtonStyle(fill: true))
                    Button("Main menu") { showMenu() }.buttonStyle(RetroButtonStyle(ghost: true, fill: true))
                }
            }
        }
    }
}
#endif
