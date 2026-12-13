#if os(iOS)
import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

// MARK: - Settings

struct SettingsView: View {
    @State private var curDiff = diff
    @State private var curSpeed = gspeed
    @State private var curShow = showOn
    @State private var curMusic = musicOn
    @State private var soundOn = !muted
    @State private var mVol = volM
    @State private var sVol = volS
    @State private var confirmErase = false

    var body: some View {
        RetroCard(width: 560) {
            Text("SETTINGS").font(Theme.display(8)).foregroundStyle(Theme.dim)
            Text("MATCH & AUDIO").font(Theme.display(15)).foregroundStyle(Theme.chalk)

            VStack(alignment: .leading, spacing: 8) {
                Text("DIFFICULTY").font(Theme.display(8)).foregroundStyle(Theme.dim)
                FlowLayout(spacing: 6) {
                    ForEach(DIFF_ORDER, id: \.self) { k in
                        RetroChip(title: DIFF[k]?.name ?? k, selected: curDiff == k) {
                            curDiff = k; diff = k; Store.set("diff", k)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("GAME SPEED").font(Theme.display(8)).foregroundStyle(Theme.dim)
                FlowLayout(spacing: 6) {
                    ForEach(SPEED_ORDER, id: \.self) { k in
                        RetroChip(title: SPEEDS[k]?.name ?? k, selected: curSpeed == k) {
                            curSpeed = k; gspeed = k; Store.set("speed", k)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("PRESENTATION & AUDIO").font(Theme.display(8)).foregroundStyle(Theme.dim)
                FlowLayout(spacing: 6) {
                    RetroChip(title: "Walkouts: " + (curShow ? "on" : "off"), selected: curShow) {
                        curShow.toggle(); setShow(curShow)
                    }
                    RetroChip(title: "Menu music: " + (curMusic ? "on" : "off"), selected: curMusic) {
                        curMusic.toggle(); setMusic(curMusic)
                    }
                    RetroChip(title: "Sound: " + (soundOn ? "on" : "off"), selected: soundOn) {
                        soundOn.toggle(); setMuted(!soundOn); ui.refresh()
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("MASTER VOLUME: \(Int((mVol * 100).rounded()))%").font(Theme.display(8)).foregroundStyle(Theme.dim)
                Slider(value: $mVol, in: 0...1).tint(Theme.gold)
                    .onChange(of: mVol) { _, v in volM = v }

                Text("SFX & CROWD VOLUME: \(Int((sVol * 100).rounded()))%").font(Theme.display(8)).foregroundStyle(Theme.dim)
                Slider(value: $sVol, in: 0...1).tint(Theme.gold)
                    .onChange(of: sVol) { _, v in volS = v }
            }

            RetroDivider()

            FlowLayout(spacing: 8) {
                Button("Commentary & voices") { ui.show(.commentary) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                if confirmErase {
                    Button("Confirm erase all") {
                        Store.eraseAll(); CAR = nil; GYM = nil; HOF = []; TIPS = [:]; confirmErase = false; showMenu()
                    }.buttonStyle(RetroButtonStyle(small: true, danger: true))
                    Button("Cancel") { confirmErase = false }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                } else {
                    Button("Reset all saves") { confirmErase = true }.buttonStyle(RetroButtonStyle(ghost: true, small: true, danger: true))
                }
            }

            Button("Back") { showMenu() }.buttonStyle(RetroButtonStyle(fill: true))
        }
    }
}

// MARK: - Commentary Settings

struct CommentarySettingsView: View {
    @State private var on = commOn
    @State private var clips = clipsOn
    @State private var voices = COMVOICE.englishVoices()
    @State private var vA = COMVOICE.pick.A ?? COMVOICE.vA?.identifier ?? ""
    @State private var vB = COMVOICE.pick.B ?? COMVOICE.vB?.identifier ?? ""
    @State private var vN = COMVOICE.pick.N ?? COMVOICE.vN?.identifier ?? ""
    @State private var importing = false
    @State private var status = ""

    var body: some View {
        let _ = ui.rev
        let counts = VOICE.names()
        RetroCard(width: 580) {
            Text("COMMENTARY").font(Theme.display(8)).foregroundStyle(Theme.dim)
            Text("THE VOICES").font(Theme.display(15)).foregroundStyle(Theme.chalk)

            FlowLayout(spacing: 8) {
                RetroChip(title: "Commentary: " + (on ? "on" : "off"), selected: on) {
                    on.toggle(); setComm(on)
                }
                RetroChip(title: "Recorded clips: " + (clips ? "on" : "off"), selected: clips) {
                    clips.toggle(); setClips(clips)
                }
            }

            if !voices.isEmpty {
                VStack(spacing: 8) {
                    voiceRow("Play-by-play", sel: $vA, slot: "A")
                    voiceRow("Analyst", sel: $vB, slot: "B")
                    voiceRow("Announcer", sel: $vN, slot: "N")
                }
            } else {
                Text("No English system voices found.").font(Theme.body(18)).foregroundStyle(Theme.dim)
            }

            RetroDivider()

            Text("RECORDED COMMENTARY").font(Theme.display(8)).foregroundStyle(Theme.gold)
            Text(VOICE.count > 0
                 ? "\(VOICE.count) recordings across \(counts.count) moments. When clips are on, matching moments play the recording and other moments use system voices."
                 : "No recordings yet. Name audio files after moments (kd_1.m4a, bigShot_2.m4a...) and load them here.")
                .font(Theme.body(18)).foregroundStyle(Theme.dim)

            if VOICE.count > 0 {
                Text(VCATS.compactMap { c in counts[c.0].map { "\(c.0) ×\($0)" } }.joined(separator: " · "))
                    .font(Theme.body(17)).foregroundStyle(Theme.chalk)
            }

            FlowLayout(spacing: 8) {
                Button("Load recordings") { importing = true }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                if VOICE.count > 0 {
                    Button("Remove custom") {
                        removeDocumentsVoice()
                        status = "Removed custom recordings from Documents/voice."
                        ui.refresh()
                    }.buttonStyle(RetroButtonStyle(ghost: true, small: true, danger: true))
                }
            }
            if !status.isEmpty { RetroCallout(text: status, border: Theme.good) }

            Button("Back") { ui.show(.settings) }.buttonStyle(RetroButtonStyle(fill: true))
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            importRecordings(result)
        }
    }

    private func voiceRow(_ label: String, sel: Binding<String>, slot: String) -> some View {
        HStack(spacing: 8) {
            Text(label).font(Theme.body(19)).foregroundStyle(Theme.chalk).frame(width: 96, alignment: .leading)
            Picker(label, selection: sel) {
                ForEach(voices, id: \.identifier) { v in
                    Text(v.name + (v.quality == .premium ? " (Premium)" : v.quality == .enhanced ? " (Enhanced)" : "")).tag(v.identifier)
                }
            }
            .pickerStyle(.menu)
            .tint(Theme.gold)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onChange(of: sel.wrappedValue) { _, newId in COMVOICE.setVoice(slot, newId) }
            Button("Test") { COMVOICE.test(slot) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(Color.black.opacity(0.24))
        .overlay(Rectangle().stroke(Theme.line, lineWidth: 1))
    }

    private func importRecordings(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { status = "Could not open files."; return }
        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let dir = docs.appendingPathComponent("voice", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var added = 0, skipped = 0
        for u in urls {
            let scoped = u.startAccessingSecurityScopedResource()
            defer { if scoped { u.stopAccessingSecurityScopedResource() } }
            if vCat(u.lastPathComponent) != nil {
                let dst = dir.appendingPathComponent(u.lastPathComponent)
                try? fm.removeItem(at: dst)
                if (try? fm.copyItem(at: u, to: dst)) != nil { added += 1 }
            } else { skipped += 1 }
        }
        VOICE.files = [:]; VOICE.count = 0; VOICE.loaded = false; VOICE.load()
        status = "Added \(added) recording(s)." + (skipped > 0 ? " \(skipped) skipped (unrecognised name)." : "")
        ui.refresh()
    }

    private func removeDocumentsVoice() {
        let fm = FileManager.default
        if let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("voice") {
            try? fm.removeItem(at: docs)
        }
        VOICE.files = [:]; VOICE.count = 0; VOICE.loaded = false; VOICE.load()
    }
}

// MARK: - Controls & Grappling Guide

struct ControlsView: View {
    var body: some View {
        let pads = connectedPads()
        RetroCard(width: 600) {
            Text("CONTROLS").font(Theme.display(8)).foregroundStyle(Theme.dim)
            Text("HOW TO FIGHT").font(Theme.display(15)).foregroundStyle(Theme.chalk)

            controlGroup("TOUCHSCREEN", accent: Theme.gold, rows: [
                ("Left side", "Drag anywhere for the floating move stick"),
                ("Hand / Leg", "Tap for basic strike; slide UP/DOWN/LEFT/RIGHT for hooks, uppercuts, body shots & kicks"),
                ("BLOCK", "Hold to cover up; hold BLOCK + drag move stick DOWN to check kicks & sprawl"),
                ("DODGE", "Tap to slip or duck incoming shots"),
                ("GRAB", "Tap to clinch; slide UP to shoot a takedown"),
                ("On the mat", "Tap arrow buttons to transition; tap SUBS for submissions"),
            ])

            controlGroup("CONTROLLER (" + (pads.isEmpty ? "NONE CONNECTED" : "\(pads.count) CONNECTED") + ")",
                         accent: pads.isEmpty ? Theme.dim : Theme.good, rows: [
                ("Sticks", "Left stick moves · Right stick flicks to slip/duck or transition on the mat"),
                ("Strikes", "X/Y/A/B basic · LB + face hooks/head kicks · LT + face body shots"),
                ("Defense", "RT block · RT + LT low block / sprawl"),
                ("Grappling", "RB + X clinch · RB + A takedown · Hold LT on mat for submissions"),
            ])

            controlGroup("KEYBOARD", accent: Theme.gold, rows: [
                ("Move / Guard", "W A S D or Arrows move · F / Space block · C (or F + S) low block · Shift / E dodge"),
                ("Strikes", "J/K jab/cross · U/8 hooks · I/P uppercuts · L/1/2/3 body · Q/M/Z/N/X kicks"),
                ("Grapple / Pause", "5 clinch · 6 takedown · P / Esc pause"),
            ])

            FlowLayout(spacing: 8) {
                Button("Grappling guide") { ui.show(.grappleGuide(back: .controls)) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                Button("Back") { if game.paused { ui.show(.paused) } else { showMenu() } }.buttonStyle(RetroButtonStyle())
            }
        }
    }

    private func controlGroup(_ title: String, accent: Color, rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Theme.display(8.5)).foregroundStyle(accent)
            VStack(alignment: .leading, spacing: 5) {
                ForEach(rows, id: \.0) { k, v in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(k.uppercased()).font(Theme.display(7.5)).foregroundStyle(Theme.chalk)
                        Text(v).font(Theme.body(18)).foregroundStyle(Theme.dim)
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black.opacity(0.24))
            .overlay(Rectangle().stroke(Theme.line, lineWidth: 1))
        }
    }
}

struct GrappleGuideView: View {
    let back: GuideBack
    var body: some View {
        RetroCard(width: 600) {
            Text("GRAPPLING GUIDE").font(Theme.display(9)).foregroundStyle(Theme.gold)
            ForEach(["clinch", "ground", "sub"], id: \.self) { k in
                VStack(alignment: .leading, spacing: 5) {
                    Text(TIP_TITLES[k] ?? k).font(Theme.display(10.5)).foregroundStyle(Theme.chalk)
                    ForEach(tipLines(k), id: \.self) { line in
                        Text("• " + line).font(Theme.body(19)).foregroundStyle(Theme.dim)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.black.opacity(0.24))
                .overlay(Rectangle().stroke(Theme.line, lineWidth: 1))
            }
            Button("Back") {
                ui.show(back == .paused ? .paused : .controls)
            }.buttonStyle(RetroButtonStyle(fill: true))
        }
    }
}

struct TipOverlayView: View {
    let key: String
    var body: some View {
        RetroCard(width: 540) {
            Text("QUICK TIP").font(Theme.display(8)).foregroundStyle(Theme.dim)
            Text(TIP_TITLES[key] ?? "Tip").font(Theme.display(14)).foregroundStyle(Theme.gold)
            ForEach(tipLines(key), id: \.self) { line in
                Text("• " + line).font(Theme.body(19)).foregroundStyle(Theme.chalk)
            }
            Button("Got it") { resumeGame() }.buttonStyle(RetroButtonStyle(fill: true))
        }
    }
}

// MARK: - Tutorial Panel (in-fight overlay)

struct TutorialPanel: View {
    var body: some View {
        if let T = TUT {
            let last = T.i >= TSTEPS.count
            GeometryReader { geo in
                let localHudBottom = max(0, ui.hudBottomPt - geo.frame(in: .global).minY)
                let topOffset = localHudBottom + 54
                VStack {
                    HStack {
                        Spacer(minLength: 0)
                        VStack(alignment: .leading, spacing: 6) {
                            if last {
                                Text("TUTORIAL COMPLETE").font(Theme.display(9.5)).foregroundStyle(Theme.gold)
                                Text("That is the whole game in a nutshell. Hold your own in a Quick fight, then start a Career.")
                                    .font(Theme.body(19)).foregroundStyle(Theme.chalk)
                                FlowLayout(spacing: 8) {
                                    Button("Quick fight") { tutEnd(); ui.show(.quick(div: "lw", pId: nil, vs: false)) }
                                        .buttonStyle(RetroButtonStyle(small: true))
                                    Button("Main menu") { tutEnd(); toMenu() }
                                        .buttonStyle(RetroButtonStyle(ghost: true, small: true))
                                }
                            } else {
                                let s = TSTEPS[T.i]
                                Text("STEP \(T.i + 1) OF \(TSTEPS.count)").font(Theme.display(7.5)).foregroundStyle(Theme.dim)
                                HStack(spacing: 6) {
                                    Text(s.title).font(Theme.display(10.5))
                                    if T.ok { Image(systemName: "checkmark").font(.system(size: 11, weight: .black)) }
                                }.foregroundStyle(T.ok ? Theme.good : Theme.gold)
                                let cntText = s.need.map { n in " (\(min(n, s.count?(T) ?? 0)) / \(n))" } ?? ""
                                Text(s.text() + cntText).font(Theme.body(19)).foregroundStyle(Theme.chalk)
                                FlowLayout(spacing: 8) {
                                    Button("Skip step") { tutNext() }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                                    Button("End tutorial") { tutEnd(); toMenu() }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: min(360, geo.size.width - 24), alignment: .leading)
                        .background(Theme.panel.opacity(0.95))
                        .overlay(Rectangle().stroke(Theme.gold, lineWidth: 2))
                        .background(Color.black.offset(x: 3, y: 3))
                        .padding(.top, topOffset)
                        .padding(.horizontal, 12)
                    }
                    Spacer()
                }
            }
        }
    }
}

// MARK: - Paused, Corner, Fight Stats & End-of-fight

struct PausedView: View {
    var body: some View {
        RetroCard(width: 520) {
            Text("PAUSED").font(Theme.display(8.5)).foregroundStyle(Theme.dim)
            Text("TAKE A BREATH").font(Theme.display(15)).foregroundStyle(Theme.chalk)

            Button("Resume") { resumeGame() }.buttonStyle(RetroButtonStyle(fill: true))

            FlowLayout(spacing: 8) {
                Button("Fight stats") { ui.show(.fightStats(back: .paused)) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                Button("Controls") { ui.show(.controls) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                Button("Grappling guide") { ui.show(.grappleGuide(back: .paused)) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                Button("Main menu") { toMenu() }.buttonStyle(RetroButtonStyle(ghost: true, small: true, danger: true))
            }
        }
    }
}

struct CornerView: View {
    var body: some View {
        let finalNext = game.round + 1 == game.rounds
        RetroCard(width: 580) {
            Text("END OF ROUND \(game.round) OF \(game.rounds)").font(Theme.display(8.5)).foregroundStyle(Theme.dim)
            Text(finalNext ? "FINAL ROUND COMING UP" : (VS != nil ? "IN THE CORNERS" : "IN YOUR CORNER"))
                .font(Theme.display(14)).foregroundStyle(Theme.gold)

            if VS != nil {
                cornerBlock(title: "PLAYER 1 · \(cap1(P.name).uppercased())", color: Theme.blue, advice: cornerAdvice(P))
                cornerBlock(title: "PLAYER 2 · \(cap1(E.name).uppercased())", color: Theme.red, advice: cornerAdvice(E))
            } else {
                cornerBlock(title: nil, color: Theme.blue, advice: cornerAdvice(P))
            }

            Text("The judges' scores stay secret until the end of the fight.")
                .font(Theme.body(17)).foregroundStyle(Theme.dim)

            Button("Ring the bell") {
                game.round += 1; ui.showNone(); beginRound()
            }.buttonStyle(RetroButtonStyle(fill: true))
        }
    }

    private func cornerBlock(title: String?, color: Color, advice: CornerAdvice) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title = title {
                Text(title).font(Theme.display(8.5)).foregroundStyle(color)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 6)], spacing: 6) {
                ForEach(advice.cond, id: \.0) { label, val in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(label.uppercased()).font(Theme.display(7)).foregroundStyle(Theme.dim)
                        Text(val).font(Theme.body(19)).foregroundStyle(Theme.chalk)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(Color.black.opacity(0.28))
                    .overlay(Rectangle().stroke(Theme.line, lineWidth: 1))
                }
            }
            ForEach(advice.tips, id: \.self) { tip in
                Text("• " + tip).font(Theme.body(19)).foregroundStyle(Theme.chalk)
            }
        }
    }
}

struct EndView: View {
    let info: EndInfo
    var body: some View {
        let mode = game.match?.mode ?? "menu"
        let r = rec()
        RetroCard(width: 560) {
            Text(info.sub.uppercased()).font(Theme.display(8.5)).foregroundStyle(Theme.dim)
            Text(info.headline.uppercased()).font(Theme.display(14))
                .foregroundStyle(info.win == true ? Theme.gold : info.win == false ? Theme.red : Theme.chalk)

            if !game.note.isEmpty {
                RetroCallout(text: game.note, border: Theme.gold)
            }

            if let D = game.dec, !D.J.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("JUDGES' SCORECARDS").font(Theme.display(8)).foregroundStyle(Theme.dim)
                    VStack(spacing: 4) {
                        HStack {
                            Text("JUDGE").frame(maxWidth: .infinity, alignment: .leading)
                            Text(cap1(P.name).uppercased()).foregroundStyle(Theme.blue).frame(width: 72, alignment: .trailing)
                            Text(cap1(E.name).uppercased()).foregroundStyle(Theme.red).frame(width: 72, alignment: .trailing)
                        }.font(Theme.display(7)).foregroundStyle(Theme.dim)
                        ForEach(Array(D.J.enumerated()), id: \.offset) { _, j in
                            HStack {
                                Text(j.name).font(Theme.body(19)).foregroundStyle(Theme.chalk).frame(maxWidth: .infinity, alignment: .leading)
                                Text("\(j.p)").font(Theme.display(9.5)).foregroundStyle(j.p >= j.e ? Theme.gold : Theme.dim).frame(width: 72, alignment: .trailing)
                                Text("\(j.e)").font(Theme.display(9.5)).foregroundStyle(j.e >= j.p ? Theme.gold : Theme.dim).frame(width: 72, alignment: .trailing)
                            }
                        }
                    }
                    .padding(10)
                    .background(Color.black.opacity(0.28))
                    .overlay(Rectangle().stroke(Theme.line, lineWidth: 1))
                }
            }

            if !game.cards.isEmpty {
                RoundScoresTable()
            }

            if mode == "quick" && r.w + r.l > 0 {
                Text("Quick fight record: \(r.w)-\(r.l) (\(r.ko) KO)").font(Theme.body(18)).foregroundStyle(Theme.dim)
            }

            if mode == "career2" {
                Button("Back to career") {
                    game.state = "menu"
                    ui.show(.career(note: game.note))
                }.buttonStyle(RetroButtonStyle(fill: true))
            } else if mode == "gym" {
                Button("Continue fight night") {
                    game.state = "menu"
                    ui.show(.gymNight)
                }.buttonStyle(RetroButtonStyle(fill: true))
            } else {
                Button("Rematch") { newFight() }.buttonStyle(RetroButtonStyle(fill: true))
            }

            FlowLayout(spacing: 8) {
                Button("Fight stats") { ui.show(.fightStats(back: .end(info))) }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                if mode == "quick" || mode == "vs" {
                    Button("New opponent") {
                        game.state = "menu"
                        let d = game.match?.e.div ?? "lw"
                        ui.show(.quick(div: d, pId: nil, vs: mode == "vs"))
                    }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
                }
                Button("Main menu") { toMenu() }.buttonStyle(RetroButtonStyle(ghost: true, small: true))
            }
        }
    }
}

private struct RoundScoresTable: View {
    var body: some View {
        let tot = totals()
        VStack(alignment: .leading, spacing: 6) {
            Text("ROUND BY ROUND").font(Theme.display(8)).foregroundStyle(Theme.dim)
            VStack(spacing: 4) {
                HStack {
                    Text("ROUND").frame(maxWidth: .infinity, alignment: .leading)
                    Text(cap1(P.name).uppercased()).foregroundStyle(Theme.blue).frame(width: 72, alignment: .trailing)
                    Text(cap1(E.name).uppercased()).foregroundStyle(Theme.red).frame(width: 72, alignment: .trailing)
                }.font(Theme.display(7)).foregroundStyle(Theme.dim)
                ForEach(Array(game.cards.enumerated()), id: \.offset) { idx, c in
                    HStack {
                        Text("Round \(idx + 1)").font(Theme.body(18)).foregroundStyle(Theme.chalk).frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(c.p)").font(Theme.display(9)).foregroundStyle(c.p >= c.e ? Theme.chalk : Theme.dim).frame(width: 72, alignment: .trailing)
                        Text("\(c.e)").font(Theme.display(9)).foregroundStyle(c.e >= c.p ? Theme.chalk : Theme.dim).frame(width: 72, alignment: .trailing)
                    }
                }
                RetroDivider()
                HStack {
                    Text("TOTAL").font(Theme.display(8)).foregroundStyle(Theme.gold).frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(tot.p)").font(Theme.display(9.5)).foregroundStyle(tot.p >= tot.e ? Theme.gold : Theme.chalk).frame(width: 72, alignment: .trailing)
                    Text("\(tot.e)").font(Theme.display(9.5)).foregroundStyle(tot.e >= tot.p ? Theme.gold : Theme.chalk).frame(width: 72, alignment: .trailing)
                }
            }
            .padding(10)
            .background(Color.black.opacity(0.28))
            .overlay(Rectangle().stroke(Theme.line, lineWidth: 1))
        }
    }
}

// MARK: - Fight Statistics

struct FightStatsView: View {
    let back: StatsBack

    var body: some View {
        let ps = P.fs, es = E.fs
        RetroCard(width: 580) {
            Text("FIGHT STATISTICS").font(Theme.display(8)).foregroundStyle(Theme.dim)
            Text("BY THE NUMBERS").font(Theme.display(15)).foregroundStyle(Theme.gold)

            HStack {
                Text(cap1(P.name).uppercased()).font(Theme.display(9.5)).foregroundStyle(Theme.blue).frame(maxWidth: .infinity, alignment: .leading)
                Text("STAT").font(Theme.display(7.5)).foregroundStyle(Theme.dim).frame(width: 112)
                Text(cap1(E.name).uppercased()).font(Theme.display(9.5)).foregroundStyle(Theme.red).frame(maxWidth: .infinity, alignment: .trailing)
            }

            VStack(spacing: 6) {
                statRow("TOTAL STRIKES", left: pctStr(ps.lnd, ps.thr), right: pctStr(es.lnd, es.thr), lWin: ps.lnd > es.lnd, rWin: es.lnd > ps.lnd)
                statRow("SIGNIFICANT", left: pctStr(ps.sigL, ps.sigA), right: pctStr(es.sigL, es.sigA), lWin: ps.sigL > es.sigL, rWin: es.sigL > ps.sigL)
                statRow("HEAD", left: "\(Int(ps.hL))/\(Int(ps.hA))", right: "\(Int(es.hL))/\(Int(es.hA))", lWin: ps.hL > es.hL, rWin: es.hL > ps.hL)
                statRow("BODY", left: "\(Int(ps.bL))/\(Int(ps.bA))", right: "\(Int(es.bL))/\(Int(es.bA))", lWin: ps.bL > es.bL, rWin: es.bL > ps.bL)
                statRow("LEGS", left: "\(Int(ps.lL))/\(Int(ps.lA))", right: "\(Int(es.lL))/\(Int(es.lA))", lWin: ps.lL > es.lL, rWin: es.lL > ps.lL)
                RetroDivider()
                statRow("KNOCKDOWNS", left: "\(Int(ps.kd))", right: "\(Int(es.kd))", lWin: ps.kd > es.kd, rWin: es.kd > ps.kd)
                statRow("ROCKED OPP.", left: "\(Int(ps.wob))", right: "\(Int(es.wob))", lWin: ps.wob > es.wob, rWin: es.wob > ps.wob)
                statRow("TAKEDOWNS", left: "\(Int(ps.td))/\(Int(ps.tdA))", right: "\(Int(es.td))/\(Int(es.tdA))", lWin: ps.td > es.td, rWin: es.td > ps.td)
                statRow("SUB ATTEMPTS", left: "\(Int(ps.subA))", right: "\(Int(es.subA))", lWin: ps.subA > es.subA, rWin: es.subA > ps.subA)
                statRow("CONTROL TIME", left: tmStr(ps.ctrl), right: tmStr(es.ctrl), lWin: ps.ctrl > es.ctrl, rWin: es.ctrl > ps.ctrl)
            }
            .padding(10)
            .background(Color.black.opacity(0.28))
            .overlay(Rectangle().stroke(Theme.line, lineWidth: 1))

            if !game.cards.isEmpty {
                RoundScoresTable()
            }

            Button("Back") {
                switch back {
                case .end(let info): ui.show(.end(info))
                case .paused: ui.show(.paused)
                }
            }.buttonStyle(RetroButtonStyle(fill: true))
        }
    }

    private func pctStr(_ landed: Double, _ thrown: Double) -> String {
        let l = Int(landed), t = Int(thrown)
        let pct = t > 0 ? Int((Double(l) * 100.0 / Double(t)).rounded()) : 0
        return "\(l)/\(t) (\(pct)%)"
    }

    private func statRow(_ label: String, left: String, right: String, lWin: Bool, rWin: Bool) -> some View {
        HStack {
            Text(left).font(Theme.body(19)).foregroundStyle(lWin ? Theme.gold : Theme.chalk).frame(maxWidth: .infinity, alignment: .leading)
            Text(label).font(Theme.display(7)).foregroundStyle(Theme.dim).frame(width: 112).multilineTextAlignment(.center)
            Text(right).font(Theme.body(19)).foregroundStyle(rWin ? Theme.gold : Theme.chalk).frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}
#endif
