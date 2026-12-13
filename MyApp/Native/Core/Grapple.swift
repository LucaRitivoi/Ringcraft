import Foundation

// Port of "grappling, part 1: clinch, takedowns, sprawls, top control".

/// [takedown offence, takedown defence] per fighting style.
let GSTYLE: [String: (Double, Double)] = [
    "wrestler": (1.4, 1.32), "bjj": (1.15, 1.05), "mma": (1.12, 1.12), "pressure": (1.18, 1), "brawler": (0.95, 0.95),
    "counter": (1, 1.06), "boxer": (0.85, 1.06), "kicker": (0.9, 0.96), "sniper": (0.86, 1.1)]

func grapStats(_ f: Fighter, _ style: String) {
    let g = GSTYLE[style] ?? (1, 1)
    f.stats.grap = g.0; f.stats.tdd = g.1
    f.stats.sub = ["bjj": 1.35, "mma": 1.08, "wrestler": 0.92][style] ?? 1
}
func grapReset(_ f: Fighter) {
    f.tdDrive = nil; f.gpos = nil; f.gpBlend = 0; f.gjCur = nil; f.gjBase = nil; f.subm = nil; GR = nil
    f.cl = nil; f.clT = 0; f.clEsc = 0; f.clK = 0; f.shoot = nil; f.shK = 0; f.sprT = 0; f.td = false; f.esc = 0; f.tdT = 0; f.clPush = false
    if f.state == .shoot { f.state = .idle }
}

@discardableResult
func grappleAct(_ f: Fighter, _ key: String) -> Bool {
    let o = f.opp!
    if game.state != "fight" || f.state == .down || o.state == .down || o.fall > 0 || f.gpos != nil || GR != nil || f.tdDrive != nil { return false }
    if f.state != .idle || f.recover > 0 || f.stun > 0 { return false }
    let d = hdist(f, o)
    if key == "clinch" {
        if f.cl == .att { clinchBreak(f, "release"); return true }                        // let go
        if f.cl == .def {                                                                  // fight for the inside tie
            f.stamina = max(0, f.stamina - 3)
            if Double.random(in: 0..<1) < 0.32 + 0.2 * (f.stamina - o.stamina) / 100 {
                f.cl = .att; o.cl = .def; f.clEsc = 0; o.clEsc = 0; popup(Vec3(x: f.x, y: 1.9, z: f.z), "REVERSAL", "#7fe3a8"); comm.ev("pummel", f, o)
            } else { f.clEsc += 0.22 }
            f.recover = 0.25; return true
        }
        if d > 1.18 || f.stamina < 6 { return false }
        f.stamina -= 4; f.recover = 0.2
        let ch = (o.state == .strike ? 0.85 : 0.66) * (o.blk > 0.5 ? 0.8 : 1) * (o.wob > 0.3 ? 1.25 : 1) * (o.slip.t < o.slip.dur ? 0.5 : 1)
        if Double.random(in: 0..<1) < ch {
            f.cl = .att; o.cl = .def; f.clT = 0; o.clT = 0; f.clEsc = 0; o.clEsc = 0
            if let os = o.strike, !os.hit, NO_CLINCH.contains(os.key) { o.strike = nil; o.state = .idle }
            popup(Vec3(x: o.x, y: 1.9, z: o.z), "CLINCH", "#cfd8e2"); comm.ev("clinch", f, o)
            if f === P || o === P { setTimeout(400) { tipOnce("clinch") } }
        } else { popup(Vec3(x: o.x, y: 1.9, z: o.z), "NO TIE", "#cfd8e2"); f.recover = 0.45 }
        return true
    }
    if key == "td" {
        if f.stamina < 10 { return false }
        if f.cl != nil { f.stamina -= 9; f.fs.tdA += 1; resolveShoot(f, o, true); return true }                       // trip from the clinch
        if d > 2.15 { return false }
        strikeId += 1
        f.state = .shoot; f.shoot = ShootState(t: 0, id: strikeId, hit: false); tire(f, 8, 1.6); f.thrown += 1; f.rd?.tdA += 1; f.fs.tdA += 1
        if f === P || Double.random(in: 0..<1) < 0.5 { comm.ev("shoot", f, o) }
        return true
    }
    return false
}
func resolveShoot(_ a: Fighter, _ o: Fighter, _ fromClinch: Bool) {
    let spr = (o.lowBlk > 0.3 || o.lowIn) && o.stun <= 0, cov = o.blk > 0.5
    let kneeing = o.strike != nil && ["kneeB", "kneeH", "fknee"].contains(o.strike!.key) && o.strike!.phase != .ret
    var ch = (fromClinch ? 0.5 : 0.58) * a.stats.grap / o.stats.tdd * (0.55 + 0.45 * a.stamina / 100) * (1.2 - 0.2 * o.stamina / 100)
    if o.wob > 0.3 { ch *= 1.35 }
    if o.state == .strike && !kneeing { ch *= 1.3 }
    if o.stun > 0 { ch *= 1.25 }
    if spr { ch *= fromClinch ? 0.45 : 0.16 } else if cov { ch *= 0.75 }
    if kneeing { ch = 0 }
    a.shoot = nil; if a.state == .shoot { a.state = .idle }
    if Double.random(in: 0..<1) < ch { takedownLand(a, o, fromClinch) }
    else {                                                                              // stuffed: the shooter is left bent over and open
        a.stun = max(a.stun, fromClinch ? 0.3 : 0.65); a.recover = max(a.recover, fromClinch ? 0.3 : 0.55); tire(a, 6, 2.5)
        if spr { o.rd?.spr += 1 }
        if spr { o.sprT = 0.55; a.kx -= a.Fx * 0.6; a.kz -= a.Fz * 0.6 }
        popup(Vec3(x: a.x, y: 1.5, z: a.z), spr ? "SPRAWL" : "STUFFED", "#7fe3a8"); comm.ev(spr ? "sprawl" : "stuff", o, a)
        if fromClinch { clinchBreak(a, "stuff") }
    }
}
func takedownLand(_ a: Fighter, _ o: Fighter, _ fromClinch: Bool) {
    // he has the legs: a short drive (both men moving, the other tipping backwards), then both go to the mat in a position
    if a.cl != nil { clinchBreak(a, "td") }
    a.fs.td += 1
    a.state = .shoot; a.shoot = nil; a.tdDrive = TdDrive(t: 0, fc: fromClinch); o.strike = nil; o.buffer = nil; o.stun = max(o.stun, 0.5); o.leanV -= 6
    if let rd = a.rd { rd.td += 1; rd.dmg += 3 }
    a.landed += 1; a.rlanded += 1
    popup(Vec3(x: o.x, y: 1.6, z: o.z), "TAKEDOWN", "#f4c25b"); game.shake = max(game.shake, 5)
    sfx.react("ooh", 0.7); comm.ev("td", a, o); rumble(0.5, 220, a); rumble(0.5, 220, o)
}
func tdDriveStep(_ a: Fighter, _ dt: Double) {
    guard var d = a.tdDrive else { return }
    let o = a.opp!
    d.t += dt
    // he's got the legs: drive him back a couple of steps, his upper body tipping over the top, before the weight comes down
    let k = min(1, d.t / 0.5)
    a.moveF = 0.55; a.moveS = 0; o.moveF = -0.6; o.moveS = 0
    o.kx += a.Fx * dt * 4.2 * (1 - k * 0.6); o.kz += a.Fz * dt * 4.2 * (1 - k * 0.6); o.leanV -= dt * 65; o.stun = max(o.stun, 0.3)
    if d.t >= 0.5 {
        a.tdDrive = nil; a.state = .idle
        let r = Double.random(in: 0..<1)
        let pos = d.fc ? (r < 0.45 ? "half" : r < 0.7 ? "side" : "guard") : (r < 0.7 * (1 / o.stats.tdd) ? "guard" : "half")
        startGround(a, o, pos)
    } else { a.tdDrive = d }
}
func clinchBreak(_ f: Fighter, _ why: String) {
    let o = f.opp!
    if f.cl == nil && o.cl == nil { return }
    f.cl = nil; o.cl = nil; f.clEsc = 0; o.clEsc = 0
    if why != "td" && why != "kd" {
        let dx = o.x - f.x, dz = o.z - f.z, l = max(hyp(dx, dz), 1e-9)
        f.kx -= dx / l * 1.6; f.kz -= dz / l * 1.6; o.kx += dx / l * 1.6; o.kz += dz / l * 1.6
    }
    if why == "ref" { popup(Vec3(x: (f.x + o.x) / 2, y: 1.9, z: (f.z + o.z) / 2), "BREAK", "#cfd8e2"); comm.ev("refbreak", f, o) }
    else if why == "escape" { popup(Vec3(x: f.x, y: 1.9, z: f.z), "BREAKS FREE", "#cfd8e2"); comm.ev("clEscape", o, f) }
}
/// Bottom man scrambling up after a takedown (each tap of a strike button).
func scramble(_ f: Fighter) {
    if NET.on && NET.g { return }
    if f.state != .down || f.final || f.getting { return }
    if !f.td { f.downT += 0.18; return }
    let top = f.opp!, held = top.gnp > 0.5
    f.esc += 0.062 * (0.45 + 0.55 * f.stamina / 100) * (held ? 0.6 : 2.2) * (1 / top.stats.grap); f.stamina = max(0, f.stamina - 1)
}
/// Before the fighters move: shooting and clinching override what the sticks / AI asked for.
func grapplePre(_ dt: Double) {
    groundPre(dt)
    for f in [P!, E!] {
        let o = f.opp!
        if f.tdDrive != nil { tdDriveStep(f, dt); continue }
        if f.cl != nil { f.clRole = f.cl }
        f.clK += ((f.cl != nil ? 1 : 0) - f.clK) * (1 - exp(-dt * 12))
        f.shK += ((f.state == .shoot ? 1 : 0) - f.shK) * (1 - exp(-dt * 16)); f.sprT = max(0, f.sprT - dt)
        if f.state == .shoot, var s = f.shoot {
            s.t += dt; f.moveS = 0; f.blockIn = false
            if s.t < 0.3 { f.moveF = 0.1 }                                                           // level change: sink the hips first
            else { if !s.drive { s.drive = true; f.kx += f.Fx * 2.6; f.kz += f.Fz * 2.6 }; f.moveF = 0.85 }   // then drive off the back foot
            f.shoot = s
            if s.t > 0.3 && hdist(f, o) < 1.0 && o.state != .down { resolveShoot(f, o, false) }
            else if s.t > 0.85 { f.state = .idle; f.shoot = nil; f.recover = 0.7; f.stun = 0.3; popup(Vec3(x: f.x, y: 1.4, z: f.z), "MISSED SHOT", "#cfd8e2"); comm.ev("missShot", f, o) }
        }
        if f.cl == .def {
            let cage = ringRoom(f.x, f.z) < 0.6
            if cage && !f.cageSaid { f.cageSaid = true; comm.ev("cage", o, f) }
            f.clPush = f.moveF < -0.4
            if f.clPush { f.clEsc += dt * (0.5 + 0.4 * f.stamina / 100) * (o.stamina < 30 ? 1.4 : 1) * (cage ? 0.55 : 1) }
            f.moveF = 0; f.moveS = 0
        }
        if f.cl == .att {
            f.moveF *= 0.5; f.moveS *= 0.5
            if f.moveF < -0.45 { f.clRel += dt; if f.clRel > 0.3 { f.clRel = 0; clinchBreak(f, "release") } } else { f.clRel = 0 }
        }
    }
}
/// After they move: hold the clinch together, run the clinch and ground clocks.
func grapplePost(_ dt: Double) {
    groundPost(dt)
    for f in [P!, E!] {
        let o = f.opp!
        if f.cl == .att {
            f.clT += dt; o.clT = f.clT; if game.state == "fight" { f.fs.ctrl += dt }
            let dx = o.x - f.x, dz = o.z - f.z, d = max(hyp(dx, dz), 1e-4)
            if d > 0.64 { let p = min(1, dt * 12) * (d - 0.62); o.x -= dx / d * p * 0.7; o.z -= dz / d * p * 0.7; f.x += dx / d * p * 0.3; f.z += dz / d * p * 0.3 }
            o.x += f.vx * dt * 0.9; o.z += f.vz * dt * 0.9                                           // he drags the other man where he goes
            tire(o, dt * 1.6, dt * 0.25); tire(f, dt * 0.8, dt * 0.1)
            if o.clEsc >= 1 { clinchBreak(o, "escape") }
            else if f.clT > 7 && game.t - max(f.lastLandT, o.lastLandT) > 2.5 { clinchBreak(f, "ref") }
            else if f.state == .down || o.state == .down || f.wob > 0.6 { clinchBreak(f, "kd") }
        }
        if f.state == .down && f.td {
            f.tdT += dt; let held = o.gnp > 0.5
            f.esc += dt * (held ? 0.035 : 0.6)
            if let rd = o.rd, held { rd.ctrl += dt }
            if f.esc >= 1 && !f.getting { f.getting = true; comm.ev("escape", f, o) }
            else if f.tdT > 14 && game.t - o.lastGnpT > 4 && !f.getting { f.getting = true; popup(Vec3(x: f.x, y: 1.4, z: f.z), "STAND UP", "#cfd8e2"); comm.ev("standup", o, f) }
        }
    }
}
