import Foundation
import AVFoundation

// Port of "audio: everything is synthesized in code" (sfx, crowd, menu music, volume/mute).

var muted: Bool = { Store.string("muted") == "1" }()
var musicOn: Bool = { Store.string("music") != "0" }()

struct VolSave: Codable { var m = 1.0, s = 1.0 }
private var volSave: VolSave = { Store.json("vol", as: VolSave.self) ?? VolSave() }()
var volM: Double {
    get { volSave.m }
    set { volSave.m = clamp(newValue, 0, 1); saveVol(); AudioEngine.shared.applyVol() }
}
var volS: Double {
    get { volSave.s }
    set { volSave.s = clamp(newValue, 0, 1); saveVol(); AudioEngine.shared.applyVol() }
}
func saveVol() { Store.setJSON("vol", volSave) }

func setMuted(_ m: Bool) {
    muted = m
    Store.set("muted", m ? "1" : "0")
    AudioEngine.shared.applyVol()
    if m { comm.shut() }
}
func setMusic(_ on: Bool) {
    musicOn = on
    Store.set("music", on ? "1" : "0")
}

// MARK: - RBJ Biquad filter for offline synthesis

private final class Biquad {
    enum Kind { case lp, hp, bp }
    let kind: Kind
    let sr: Double
    var b0 = 0.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
    var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

    init(_ kind: Kind, _ f: Double, _ q: Double, _ sr: Double) {
        self.kind = kind; self.sr = sr
        set(f, q)
    }

    func set(_ fr: Double, _ qq: Double = 0.8) {
        let w = 2 * Double.pi * min(fr, sr * 0.45) / sr
        let cs = cos(w), al = sin(w) / (2 * qq), a0 = 1 + al
        switch kind {
        case .lp: b0 = (1 - cs) / 2; b1 = 1 - cs; b2 = b0
        case .hp: b0 = (1 + cs) / 2; b1 = -(1 + cs); b2 = b0
        case .bp: b0 = al; b1 = 0; b2 = -al
        }
        b0 /= a0; b1 /= a0; b2 /= a0; a1 = -2 * cs / a0; a2 = (1 - al) / a0
    }

    @inline(__always)
    func process(_ x: Double) -> Double {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1; x1 = x; y2 = y1; y1 = y
        return y
    }
}

// MARK: - Audio Engine

final class AudioEngine {
    static let shared = AudioEngine()

    private let engine = AVAudioEngine()
    private let sfxMixer = AVAudioMixerNode()
    private let crowdMixer = AVAudioMixerNode()
    private let musMixer = AVAudioMixerNode()
    private let bedEQ = AVAudioUnitEQ(numberOfBands: 1)
    private let bedPlayer = AVAudioPlayerNode()
    private var pool: [AVAudioPlayerNode] = []
    private var poolIdx = 0
    private var crowdPool: [AVAudioPlayerNode] = []
    private var crowdIdx = 0
    private let musPlayer = AVAudioPlayerNode()
    private var musLoop: AVAudioPCMBuffer? = nil

    private let sr = 44100.0
    private let csr = 16000.0
    private let fmtMono: AVAudioFormat
    private let fmtStereo: AVAudioFormat
    private let fmtCrowd: AVAudioFormat

    private var ready = false
    private var started = false
    private var sb: [String: [AVAudioPCMBuffer]] = [:]
    private var cb: [String: AVAudioPCMBuffer] = [:]
    private var bellBufs: [AVAudioPCMBuffer] = []

    // Crowd & music state
    private var lastReact: [String: Double] = [:]
    var hype = 0.0
    var lastLand = 0.0
    private var lastBoo = -99.0
    private var lastWhistle = 0.0
    private var lastTick = 0.0

    private var musOn = false
    private var bedStarted = false

    private init() {
        fmtMono = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1)!
        fmtStereo = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2)!
        fmtCrowd = AVAudioFormat(standardFormatWithSampleRate: csr, channels: 2)!
    }

    func startIfNeeded() {
        guard !started else { return }
        started = true
        setupGraph()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.buildBuffers()
        }
    }

    private func setupGraph() {
        let rev = AVAudioUnitReverb()
        rev.loadFactoryPreset(.largeHall)
        rev.wetDryMix = 18

        engine.attach(sfxMixer)
        engine.attach(crowdMixer)
        engine.attach(musMixer)
        engine.attach(bedEQ)
        engine.attach(bedPlayer)
        engine.attach(rev)

        if let band = bedEQ.bands.first {
            band.filterType = .lowPass
            band.frequency = 1100
            band.bypass = false
        }

        // every voice is wired up once, here: attaching nodes to a running engine stalls the main thread
        for _ in 0..<24 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: sfxMixer, format: fmtStereo)
            pool.append(p)
        }
        for _ in 0..<10 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: crowdMixer, format: fmtCrowd)
            crowdPool.append(p)
        }
        engine.attach(musPlayer)
        engine.connect(musPlayer, to: musMixer, format: fmtMono)

        engine.connect(bedPlayer, to: bedEQ, format: fmtCrowd)
        engine.connect(bedEQ, to: crowdMixer, format: fmtCrowd)
        engine.connect(sfxMixer, to: rev, format: fmtStereo)
        engine.connect(rev, to: engine.mainMixerNode, format: fmtStereo)
        engine.connect(crowdMixer, to: engine.mainMixerNode, format: fmtCrowd)
        engine.connect(musMixer, to: engine.mainMixerNode, format: fmtStereo)

        applyVol()
        do {
            try engine.start()
            ready = true
        } catch {
            ready = false
        }
    }

    func applyVol() {
        engine.mainMixerNode.outputVolume = Float(muted ? 0 : volM)
        sfxMixer.outputVolume = Float(volS)
        crowdMixer.outputVolume = Float(volS)
    }

    /// Plays a buffer on the next voice of a pool. The oldest sound on that voice is cut, never queued behind.
    private func playBuf(_ buf: AVAudioPCMBuffer, gain: Double, pan: Double = 0, toCrowd: Bool = false) {
        guard ready, engine.isRunning else { return }
        let node: AVAudioPlayerNode
        if toCrowd {
            guard !crowdPool.isEmpty, buf.format == fmtCrowd else { return }
            node = crowdPool[crowdIdx % crowdPool.count]; crowdIdx += 1
        } else {
            guard !pool.isEmpty, buf.format == fmtStereo else { return }
            node = pool[poolIdx % pool.count]; poolIdx += 1
            node.pan = Float(clamp(pan, -1, 1))
        }
        node.volume = Float(clamp(gain, 0, 1))
        node.scheduleBuffer(buf, at: nil, options: .interrupts)
        if !node.isPlaying { node.play() }
    }

    // MARK: - Buffer synthesis

    private func mkStereoBuf(sec: Double, sampleRate: Double, fill: ([UnsafeMutablePointer<Float>], Int) -> Void) -> AVAudioPCMBuffer {
        let n = max(1, Int(ceil(sec * sampleRate)))
        let fmt = sampleRate == csr ? fmtCrowd : fmtStereo
        let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(n))!
        b.frameLength = AVAudioFrameCount(n)
        let l = b.floatChannelData![0], r = b.floatChannelData![1]
        fill([l, r], n)
        return b
    }

    private struct ImpactSpec {
        let dur, f0, f1, fd, ta, td, lp0, lp1, ba, bd, hp, sa, sd, cr, ca, cd, drive: Double
    }

    private func makeImpact(_ o: ImpactSpec) -> AVAudioPCMBuffer {
        let rate = sr
        return mkStereoBuf(sec: o.dur, sampleRate: rate) { ch, n in
            let lp = Biquad(.lp, o.lp0, 0.8, rate)
            let hp = Biquad(.hp, o.hp, 0.7, rate)
            let bp = Biquad(.bp, o.cr, 1.4, rate)
            let lo = Biquad(.lp, o.cr * 2, 0.7, rate)
            var ph = 0.0, peak = 0.0
            let j = 1 + (Double.random(in: 0..<1) - 0.5) * 0.14
            var tmp = [Double](repeating: 0, count: n)
            for i in 0..<n {
                let t = Double(i) / rate
                if (i & 31) == 0 {
                    lp.set(o.lp0 * pow(o.lp1 / o.lp0, min(1, t / (o.dur * 0.6))))
                }
                let noise = Double.random(in: -1...1)
                let f = (o.f1 + (o.f0 - o.f1) * exp(-t / o.fd)) * j
                ph += 2 * .pi * f / rate
                let att = 1 - exp(-t / 0.0012)
                var v = sin(ph) * exp(-t / o.td) * o.ta * att
                v += lp.process(noise) * exp(-t / o.bd) * o.ba * att
                v += hp.process(noise) * exp(-t / o.sd) * o.sa
                v += lo.process(bp.process(noise)) * exp(-t / o.cd) * o.ca
                v = tanh(v * o.drive)
                tmp[i] = v
                peak = max(peak, abs(v))
            }
            let g = Float(0.95 / (peak > 0 ? peak : 1))
            for i in 0..<n {
                let s = Float(tmp[i]) * g
                ch[0][i] = s; ch[1][i] = s
            }
        }
    }

    private func buildBuffers() {
        let specs: [(String, ImpactSpec)] = [
            ("hitHead", ImpactSpec(dur: 0.34, f0: 170, f1: 58, fd: 0.025, ta: 1, td: 0.06, lp0: 2600, lp1: 220, ba: 1.4, bd: 0.04, hp: 2600, sa: 1.0, sd: 0.008, cr: 1400, ca: 0.8, cd: 0.022, drive: 2.4)),
            ("hitBody", ImpactSpec(dur: 0.42, f0: 125, f1: 46, fd: 0.04, ta: 1.4, td: 0.11, lp0: 1300, lp1: 160, ba: 1.6, bd: 0.075, hp: 2200, sa: 0.55, sd: 0.007, cr: 650, ca: 0.5, cd: 0.035, drive: 2.6)),
            ("kick", ImpactSpec(dur: 0.42, f0: 150, f1: 52, fd: 0.03, ta: 1.1, td: 0.085, lp0: 3200, lp1: 260, ba: 1.3, bd: 0.05, hp: 1700, sa: 1.6, sd: 0.016, cr: 1900, ca: 1.0, cd: 0.03, drive: 2.8)),
            ("kickHead", ImpactSpec(dur: 0.48, f0: 180, f1: 55, fd: 0.03, ta: 1.2, td: 0.08, lp0: 3600, lp1: 260, ba: 1.4, bd: 0.05, hp: 1900, sa: 1.7, sd: 0.018, cr: 1500, ca: 1.3, cd: 0.04, drive: 3.2)),
            ("block", ImpactSpec(dur: 0.22, f0: 210, f1: 95, fd: 0.02, ta: 0.7, td: 0.035, lp0: 950, lp1: 220, ba: 1.1, bd: 0.03, hp: 3200, sa: 0.3, sd: 0.005, cr: 620, ca: 0.6, cd: 0.02, drive: 1.7)),
            ("thud", ImpactSpec(dur: 0.9, f0: 75, f1: 32, fd: 0.08, ta: 1.5, td: 0.24, lp0: 700, lp1: 80, ba: 1.3, bd: 0.12, hp: 2400, sa: 0.4, sd: 0.012, cr: 320, ca: 0.4, cd: 0.06, drive: 2.2)),
        ]
        var localSB: [String: [AVAudioPCMBuffer]] = [:]
        for (k, sp) in specs {
            localSB[k] = (0..<4).map { _ in makeImpact(sp) }
        }
        for (i, p) in WHOOSH_PW.enumerated() { localSB["whoosh\(i)"] = (0..<2).map { _ in makeWhoosh(p) } }
        localSB["heart"] = [makeHeart()]
        let whistles = (0..<3).map { _ in makeWhistle() }
        localSB["exhale"] = (0..<3).map { v in
            mkStereoBuf(sec: 0.13, sampleRate: sr) { ch, n in
                let b = Biquad(.bp, 3800 + Double(v) * 700, 1.1, sr)
                for i in 0..<n {
                    let t = Double(i) / sr
                    let s = Float(b.process(Double.random(in: -1...1)) * min(1, t / 0.006) * exp(-t / 0.035) * 2.2)
                    ch[0][i] = s; ch[1][i] = s
                }
            }
        }
        let bell = mkStereoBuf(sec: 1.65, sampleRate: sr) { ch, n in
            var p1 = 0.0, p2 = 0.0, p3 = 0.0
            for i in 0..<n {
                let t = Double(i) / sr
                let f1 = 1180 * pow(1150.0 / 1180.0, min(1, t / 1.6))
                let f2 = 2360 * pow(2300.0 / 2360.0, min(1, t / 1.1))
                let f3 = 3540 * pow(3500.0 / 3540.0, min(1, t / 0.7))
                p1 += f1 / sr; p1 -= floor(p1)
                p2 += 2 * .pi * f2 / sr
                p3 += 2 * .pi * f3 / sr
                let tri = 1 - 4 * abs(p1 - 0.5)
                let v = Float(tri * 0.2 * exp(-t / 0.5) + sin(p2) * 0.06 * exp(-t / 0.35) + sin(p3) * 0.03 * exp(-t / 0.22))
                ch[0][i] = v; ch[1][i] = v
            }
        }

        // Crowd buffers (16 kHz)
        let localCB: [String: AVAudioPCMBuffer] = [
            "ooh": makeCrowdBuf(sec: 2.0, voices: 24) { VoiceCfg(start: rnd(0, 0.12), len: rnd(1.3, 1.8), pitch: rnd(110, 260), pitchEnd: rnd(90, 200), vowels: ["u", "o"], amp: rnd(0.5, 1), attack: rnd(0.08, 0.2), release: rnd(0.6, 1.1), syl: 0, breath: 0.06, form: rnd(0.92, 1.1)) },
            "roar": makeCrowdBuf(sec: 3.4, voices: 28) { VoiceCfg(start: rnd(0, 0.25), len: rnd(2.4, 3.1), pitch: rnd(130, 330), pitchEnd: rnd(150, 380), vowels: ["a", "ah", "e"], amp: rnd(0.5, 1), attack: rnd(0.06, 0.25), release: rnd(0.8, 1.4), syl: Double.random(in: 0..<1) < 0.5 ? 0 : rnd(0.6, 1.2), breath: 0.12, form: rnd(0.95, 1.2)) },
            "pop0": makeCrowdBuf(sec: 1.1, voices: 18) { VoiceCfg(start: rnd(0, 0.06), len: rnd(0.45, 0.9), pitch: rnd(140, 300), pitchEnd: rnd(170, 360), vowels: ["o", "a"], amp: rnd(0.4, 1), attack: rnd(0.02, 0.06), release: rnd(0.3, 0.5), syl: 0, breath: 0.08, form: rnd(0.95, 1.15)) },
            "pop1": makeCrowdBuf(sec: 1.1, voices: 18) { VoiceCfg(start: rnd(0, 0.06), len: rnd(0.45, 0.9), pitch: rnd(140, 300), pitchEnd: rnd(170, 360), vowels: ["a", "e"], amp: rnd(0.4, 1), attack: rnd(0.02, 0.06), release: rnd(0.3, 0.5), syl: 0, breath: 0.08, form: rnd(0.95, 1.15)) },
            "pop2": makeCrowdBuf(sec: 1.1, voices: 18) { VoiceCfg(start: rnd(0, 0.06), len: rnd(0.45, 0.9), pitch: rnd(140, 300), pitchEnd: rnd(170, 360), vowels: ["o", "a"], amp: rnd(0.4, 1), attack: rnd(0.02, 0.06), release: rnd(0.3, 0.5), syl: 0, breath: 0.08, form: rnd(0.95, 1.15)) },
            "clap": makeApplauseBuf(sec: 4, dens: 800),
            "clapBig": makeApplauseBuf(sec: 6, dens: 1500),
            "boo": makeCrowdBuf(sec: 2.8, voices: 20) { VoiceCfg(start: rnd(0, 0.4), len: rnd(1.8, 2.3), pitch: rnd(85, 150), pitchEnd: rnd(80, 140), vowels: ["u"], amp: rnd(0.5, 1), attack: rnd(0.2, 0.4), release: rnd(0.5, 0.9), syl: 0, breath: 0.05, form: rnd(0.9, 1.05)) },
            "bed": makeCrowdBuf(sec: 5.4, voices: 22) { VoiceCfg(start: 0, len: 5.4, pitch: rnd(100, 230), pitchEnd: rnd(100, 230), vowels: ["a", "e", "i", "o", "u", "ah"], amp: rnd(0.25, 1), attack: 0.05, release: 0.05, syl: rnd(0.9, 1.6), breath: 0.05, form: rnd(0.9, 1.12)) },
        ]

        var crowd = localCB
        for (i, w) in whistles.enumerated() { crowd["whistle\(i)"] = w }
        let song = renderSong()

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.sb = localSB
            self.cb = crowd
            self.bellBufs = [bell]
            self.musLoop = song
            if self.ready, let bed = localCB["bed"], !self.bedStarted {
                self.bedStarted = true
                self.bedPlayer.volume = 0.08
                self.bedPlayer.scheduleBuffer(bed, at: nil, options: .loops)
                self.bedPlayer.play()
            }
        }
    }

    private struct VoiceCfg {
        let start, len, pitch, pitchEnd: Double
        let vowels: [String]
        let amp, attack, release, syl, breath, form: Double
    }
    private let vow: [String: (Double, Double)] = ["a": (730, 1090), "e": (530, 1840), "i": (300, 2200), "o": (520, 860), "u": (320, 800), "ah": (680, 1220)]

    private func makeCrowdBuf(sec: Double, voices: Int, cfg: () -> VoiceCfg) -> AVAudioPCMBuffer {
        mkStereoBuf(sec: sec, sampleRate: csr) { ch, total in
            for c in 0..<2 {
                var acc = [Double](repeating: 0, count: total)
                for _ in 0..<voices {
                    let o = cfg()
                    let s0 = Int(o.start * csr), n = Int(o.len * csr)
                    let f1 = Biquad(.bp, 600, 5, csr), f2 = Biquad(.bp, 1100, 6, csr), f3 = Biquad(.bp, 2600, 4, csr)
                    var ph = 0.0, vi = 0, nextSyl = 0.0, sylEnv = 1.0, sylLen = 1.0, sylT = 0.0
                    let vib = Double.random(in: 0..<6)
                    for i in 0..<n where s0 + i < total {
                        let t = Double(i) / csr, k = t / o.len
                        if (i & 63) == 0 {
                            if o.syl > 0 && t >= nextSyl {
                                sylT = t; sylLen = rnd(0.08, 0.26) / o.syl; nextSyl = t + sylLen + rnd(0.02, 0.2)
                                vi = Int.random(in: 0..<o.vowels.count)
                            }
                            let v = vow[o.vowels[vi]] ?? (730, 1090)
                            f1.set(v.0 * o.form); f2.set(v.1 * o.form); f3.set(2600 * o.form)
                            sylEnv = o.syl > 0 ? (t - sylT < sylLen ? sin(.pi * min(1, (t - sylT) / sylLen)) : 0) : 1
                        }
                        let pf = (o.pitch + (o.pitchEnd - o.pitch) * sin(.pi * min(1, k * 1.1) * 0.5)) * (1 + 0.012 * sin(t * 5.5 + vib))
                        ph += pf / csr; ph -= floor(ph)
                        let src = (1 - 2 * ph) * 0.7 + Double.random(in: -1...1) * o.breath
                        let env = min(1, t / max(0.001, o.attack)) * min(1, (o.len - t) / max(0.001, o.release)) * sylEnv
                        acc[s0 + i] += (f1.process(src) * 1.1 + f2.process(src) * 0.7 + f3.process(src) * 0.25) * env * o.amp
                    }
                }
                let pk = acc.reduce(0.0) { max($0, abs($1)) }
                let norm = pk > 0 ? pk : 1
                for i in 0..<total { ch[c][i] = Float(tanh(acc[i] / norm * 1.4) * 0.9) }
            }
        }
    }

    private func makeApplauseBuf(sec: Double, dens: Double) -> AVAudioPCMBuffer {
        var claps: [[Double]] = []
        for _ in 0..<48 {
            let L = Int(csr * rnd(0.004, 0.012))
            let hp = Biquad(.bp, rnd(1100, 2600), 0.9, csr)
            claps.append((0..<L).map { i in hp.process(Double.random(in: -1...1)) * exp(-Double(i) / (Double(L) * 0.3)) })
        }
        return mkStereoBuf(sec: sec, sampleRate: csr) { ch, total in
            for c in 0..<2 {
                var acc = [Double](repeating: 0, count: total)
                for _ in 0..<Int(dens * sec) {
                    let t = Double.random(in: 0..<sec)
                    let g = rnd(0.3, 1) * min(1, t / 0.25) * min(1, (sec - t) / 1.2)
                    let s0 = Int(t * csr), cl = claps[Int.random(in: 0..<claps.count)]
                    for i in 0..<cl.count where s0 + i < total { acc[s0 + i] += cl[i] * g }
                }
                let pk = acc.reduce(0.0) { max($0, abs($1)) }
                let norm = pk > 0 ? pk : 1
                for i in 0..<total { ch[c][i] = Float(acc[i] / norm * 0.8) }
            }
        }
    }

    // MARK: - SFX triggers

    func hit(_ p: Double, _ blocked: Bool, _ zone: Zone, _ foot: Bool) {
        startIfNeeded()
        let pw = clamp(p, 0, 2.2), pan = (Double.random(in: 0..<1) - 0.5) * 0.5
        if blocked {
            if let b = sb["block"]?.randomElement() { playBuf(b, gain: clamp(0.35 + pw * 0.25, 0.3, 0.8), pan: pan) }
            return
        }
        let key = foot ? (zone == .head ? "kickHead" : "kick") : (zone == .body ? "hitBody" : "hitHead")
        if let b = sb[key]?.randomElement() { playBuf(b, gain: clamp(0.4 + pw * 0.32, 0.4, 1.15), pan: pan) }
        if pw > 1.3, let b = sb["hitBody"]?.randomElement() { playBuf(b, gain: 0.35, pan: pan) }
        lastLand = game.t
        if pw > 1.05 { react(pw > 1.6 ? "roar" : "ooh", clamp((pw - 0.8) * 0.7, 0.25, 1)) }
        else if pw > 0.35 { react("pop", 0.35 + pw * 0.45) }
    }

    private let WHOOSH_PW = [0.3, 0.6, 0.9, 1.2, 1.5, 1.8, 2.1]
    private func makeWhoosh(_ p: Double) -> AVAudioPCMBuffer {
        let dur = 0.16 + p * 0.04, g = 0.05 + p * 0.05
        return mkStereoBuf(sec: dur, sampleRate: sr) { ch, n in
            let bp = Biquad(.bp, 1400, 1.1, sr)
            for i in 0..<n {
                let t = Double(i) / sr
                if (i & 31) == 0 { bp.set(600 * pow(2600.0 / 600.0, min(1, t / dur)), 1.1) }
                let env = min(1, t / min(0.04, dur * 0.35)) * exp(-t / (dur * 0.4))
                let s = Float(bp.process(Double.random(in: -1...1)) * env * g * 2.5)
                ch[0][i] = s; ch[1][i] = s
            }
        }
    }

    func whoosh(_ p: Double) {
        startIfNeeded()
        var bi = 0
        for (i, w) in WHOOSH_PW.enumerated() where abs(w - p) < abs(WHOOSH_PW[bi] - p) { bi = i }
        if let b = sb["whoosh\(bi)"]?.randomElement() { playBuf(b, gain: 1) }
        if Double.random(in: 0..<1) < 0.85, let ex = sb["exhale"]?.randomElement() {
            playBuf(ex, gain: 0.12 + p * 0.06, pan: (Double.random(in: 0..<1) - 0.5) * 0.5)
        }
    }

    func thud() {
        startIfNeeded()
        if let b = sb["thud"]?.randomElement() { playBuf(b, gain: 1) }
    }

    func bell(_ n: Int) {
        startIfNeeded()
        for i in 0..<n {
            setTimeout(Double(i) * 360) { [weak self] in
                if let b = self?.bellBufs.first { self?.playBuf(b, gain: 1) }
            }
        }
        if n >= 2 { react("clap", 0.8) } else { react("roar", 0.45) }
    }

    func heart(_ k: Double) {
        startIfNeeded()
        if let b = sb["heart"]?.first { playBuf(b, gain: clamp(k, 0, 1)) }
    }
    private func makeHeart() -> AVAudioPCMBuffer {
        let k = 1.0
        return mkStereoBuf(sec: 0.36, sampleRate: sr) { ch, n in
            var ph1 = 0.0, ph2 = 0.0
            for i in 0..<n {
                let t = Double(i) / sr
                var v = 0.0
                if t < 0.18 {
                    let f = 62 * pow(40.0 / 62.0, t / 0.18)
                    ph1 += 2 * .pi * f / sr
                    v += sin(ph1) * 0.35 * k * exp(-t / 0.08)
                }
                if t >= 0.17 {
                    let t2 = t - 0.17
                    let f = 55 * pow(36.0 / 55.0, min(1, t2 / 0.16))
                    ph2 += 2 * .pi * f / sr
                    v += sin(ph2) * 0.25 * k * exp(-t2 / 0.07)
                }
                ch[0][i] = Float(v); ch[1][i] = Float(v)
            }
        }
    }

    func react(_ kind: String, _ amt: Double) {
        startIfNeeded()
        let now = nowSec()
        if kind == "pop" {
            if now - (lastReact["pop"] ?? -9) < 0.3 || now - (lastReact["ooh"] ?? -9) < 0.5 { return }
            lastReact["pop"] = now
            if let b = cb["pop\(Int.random(in: 0..<3))"] { playBuf(b, gain: clamp(amt, 0, 1) * 0.32, toCrowd: true) }
            hype = min(1, hype + amt * 0.15)
            return
        }
        guard let b = cb[kind] else { return }
        let gap: Double = ["ooh": 0.9, "roar": 1.2, "boo": 6, "clap": 1.5, "clapBig": 2][kind] ?? 1
        if now - (lastReact[kind] ?? -9) < gap { return }
        lastReact[kind] = now
        let mul: Double = ["ooh": 0.5, "roar": 0.75, "boo": 0.4, "clap": 0.35, "clapBig": 0.5][kind] ?? 0.5
        playBuf(b, gain: clamp(amt, 0, 1.4) * mul, toCrowd: true)
        hype = min(1, hype + amt * 0.5)
    }

    private func whistle() {
        if let b = cb["whistle\(Int.random(in: 0..<3))"] { playBuf(b, gain: 1, toCrowd: true) }
    }
    private func makeWhistle() -> AVAudioPCMBuffer {
        let f0 = rnd(1900, 2800)
        return mkStereoBuf(sec: 0.85, sampleRate: csr) { ch, n in
            var ph = 0.0
            for i in 0..<n {
                let t = Double(i) / csr
                let f = t < 0.12 ? lerp(f0, f0 * 1.25, t / 0.12) : t < 0.5 ? lerp(f0 * 1.25, f0 * 1.05, (t - 0.12) / 0.38) : lerp(f0 * 1.05, f0 * 1.3, min(1, (t - 0.5) / 0.25))
                ph += 2 * .pi * f / csr
                let env = t < 0.04 ? t / 0.04 : t < 0.65 ? 1 : max(0, 1 - (t - 0.65) / 0.2)
                let s = Float(sin(ph) * env * 0.05)
                ch[0][i] = s; ch[1][i] = s
            }
        }
    }

    // MARK: - Periodic audioTick (crowd bed, commentary, menu music)

    private let arenaStates: Set<String> = ["intro", "fight", "roundEnd", "koEnd", "break", "decisionScene", "koScene", "walkout", "announce"]
    private let sps = 60.0 / 118.0 / 4.0
    private let chords: [String: (Int, [Int])] = [
        "Am": (45, [57, 60, 64]), "F": (41, [53, 57, 60]), "C": (48, [55, 60, 64]),
        "G": (43, [55, 59, 62]), "E": (40, [56, 59, 64]), "Dm": (38, [57, 62, 65]),
    ]
    private let song = ["Am", "F", "C", "G", "Am", "F", "C", "G", "Am", "F", "C", "G", "Am", "F", "Dm", "E"]
    private let lead: [[(Int, Int, Int)]] = [
        [(0, 69, 3), (3, 72, 3), (6, 76, 2), (8, 74, 2), (10, 72, 2), (12, 71, 2), (14, 72, 2)],
        [(0, 69, 6), (6, 65, 2), (8, 69, 2), (10, 72, 4), (14, 74, 2)],
        [(0, 76, 3), (3, 74, 3), (6, 72, 2), (8, 67, 4), (12, 72, 2), (14, 74, 2)],
        [(0, 71, 6), (6, 67, 2), (8, 74, 4), (12, 71, 4)],
        [(0, 76, 3), (3, 79, 3), (6, 81, 2), (8, 79, 2), (10, 76, 2), (12, 74, 2), (14, 76, 2)],
        [(0, 77, 6), (6, 76, 2), (8, 74, 2), (10, 72, 4), (14, 69, 2)],
        [(0, 74, 3), (3, 72, 3), (6, 74, 2), (8, 77, 4), (12, 76, 2), (14, 74, 2)],
        [(0, 76, 4), (4, 71, 4), (8, 68, 8)],
    ]

    private var lastRestart = 0.0
    /// A phone call, Siri or a trip to the home screen stops the engine. Bring it, the crowd bed and the music back.
    private func recoverIfStopped(_ now: Double) {
        guard ready, !engine.isRunning, now - lastRestart > 1 else { return }
        lastRestart = now
        try? AVAudioSession.sharedInstance().setActive(true)
        guard (try? engine.start()) != nil else { return }
        if bedStarted, let bed = cb["bed"] { bedPlayer.stop(); bedPlayer.scheduleBuffer(bed, at: nil, options: .loops); bedPlayer.play() }
        musOn = false
    }

    func tick() {
        let now = nowSec()
        guard now - lastTick >= 0.03 else { return }
        lastTick = now
        startIfNeeded()
        recoverIfStopped(now)

        let st = game.state
        let arena = arenaStates.contains(st)
        hype *= 0.985
        COM.hype = hype
        let hurt = (P != nil && E != nil) ? max(P.wob, E.wob, P.rock / 100, E.rock / 100) : 0
        let lvl = arena ? (st == "fight" ? 0.42 + game.energy * 0.35 + hurt * 0.35 + hype * 0.3 : (st == "koEnd" || st == "decisionScene") ? 0.85 : 0.5) : 0
        let talking = (Speech.shared.isSpeaking && commOn) || VOICE.playing
        let targetCrowd = arena ? (game.paused ? 0.25 : 1.0) * (talking ? 0.42 : 1.0) : 0.0
        crowdMixer.outputVolume = Float(volS * targetCrowd)
        bedPlayer.volume = Float(0.06 + lvl * 0.16)
        bedEQ.bands.first?.frequency = Float(900 + lvl * 700)

        if st == "fight" && !game.paused {
            if game.t - lastLand > 11 && game.t - lastBoo > 14 && game.t > 8 {
                lastBoo = game.t; react("boo", 0.7); comm.ev("boo")
            }
            comm.tick()
            if lvl > 0.75 && now - lastWhistle > 3 && Double.random(in: 0..<1) < 0.02 {
                lastWhistle = now; whistle()
            }
        }

        let wantM = musicOn && (!arena || st == "walkout") && ready && musLoop != nil
        musMixer.outputVolume = wantM ? 0.5 : 0
        if wantM && !musOn, let loop = musLoop {
            musOn = true
            musPlayer.stop()
            musPlayer.scheduleBuffer(loop, at: nil, options: .loops)
            musPlayer.play()
        } else if !wantM && musOn {
            musOn = false
            musPlayer.stop()
        }
    }

    /// The menu tune: all 16 bars rendered once (in the background) into a buffer that loops seamlessly.
    /// Each sixteenth-note step is synthesized and saturated on its own, and its ring-out wraps round to the top of the loop.
    private func renderSong() -> AVAudioPCMBuffer {
        let steps = song.count * 16
        let total = Int((Double(steps) * sps * sr).rounded())
        let buf = AVAudioPCMBuffer(pcmFormat: fmtMono, frameCapacity: AVAudioFrameCount(total))!
        buf.frameLength = AVAudioFrameCount(total)
        let out = buf.floatChannelData![0]
        out.initialize(repeating: 0, count: total)
        let n = Int(ceil(sps * 4 * sr))
        var acc = [Double](repeating: 0, count: n)
        for idx in 0..<steps {
            let b = idx / 16, s = idx % 16, ch = chords[song[b]]!, sec = b < 4 ? 0 : b < 8 ? 1 : 2
            for i in 0..<n { acc[i] = 0 }
            func addNote(_ midi: Int, _ len: Double, _ gain: Double, _ duty: Double) {
                let freq = 440 * pow(2, Double(midi - 69) / 12)
                let cnt = min(n, Int(len * sr))
                var ph = 0.0
                for i in 0..<cnt {
                    let t = Double(i) / sr
                    ph += freq / sr; ph -= floor(ph)
                    let wave = duty < 0 ? (1 - 4 * abs(ph - 0.5)) : (ph < duty ? 1.0 : -1.0)
                    let env = min(1, t / 0.006) * (t > len * 0.85 ? max(0, 1 - (t - len * 0.85) / (len * 0.15)) : 1)
                    acc[i] += wave * gain * env
                }
            }
            func addKick(_ gain: Double) {
                var ph = 0.0
                let cnt = min(n, Int(0.18 * sr))
                for i in 0..<cnt {
                    let t = Double(i) / sr
                    let f = 160 * pow(42.0 / 160.0, min(1, t / 0.11))
                    ph += 2 * .pi * f / sr
                    acc[i] += sin(ph) * gain * exp(-t / 0.05)
                }
            }
            func addSnare(_ gain: Double) {
                let bp = Biquad(.bp, 1800, 0.8, sr)
                let cnt = min(n, Int(0.16 * sr))
                for i in 0..<cnt {
                    let t = Double(i) / sr
                    acc[i] += bp.process(Double.random(in: -1...1)) * gain * exp(-t / 0.045)
                }
            }
            func addHat(_ gain: Double, _ len: Double) {
                let hp = Biquad(.hp, 7000, 0.7, sr)
                let cnt = min(n, Int(len * sr))
                for i in 0..<cnt {
                    let t = Double(i) / sr
                    acc[i] += hp.process(Double.random(in: -1...1)) * gain * exp(-t / (len * 0.35))
                }
            }
            if s % 8 == 0 || (sec > 0 && s == 10) { addKick(0.55) }
            if s == 4 || s == 12 { addSnare(0.28) }
            if sec > 0 && b % 4 == 3 && s >= 12 { addSnare(0.16 + Double(s - 12) * 0.04) }
            if s % 2 == 0 { addHat(0.07, 0.035) }
            if s == 14 { addHat(0.08, 0.14) }
            let bp: [Int?] = [0, nil, 0, nil, 12, nil, 0, 0, nil, 0, 12, nil, 7, nil, 12, nil]
            if let off = bp[s] {
                addNote(ch.0 + off, sps * 1.6, 0.16, -1)
                addNote(ch.0 + off, sps * 1.2, 0.035, 0.25)
            }
            if sec >= 1 {
                let tones = ch.1
                let m = tones[s % 3] + (s % 6 >= 3 ? 12 : 0)
                addNote(m, sps * 0.9, 0.035, 0.125)
            }
            if sec == 2 {
                for (st, m, l) in lead[b - 8] where st == s { addNote(m, sps * Double(l), 0.075, 0.25) }
            } else if sec == 1 && s == 0 {
                addNote(ch.1[2] + 12, sps * 4, 0.03, 0.25)
            }
            let at = Int((Double(idx) * sps * sr).rounded())
            for i in 0..<n where acc[i] != 0 { out[(at + i) % total] += Float(tanh(acc[i])) }
        }
        return buf
    }
}

enum sfx {
    static func hit(_ p: Double, _ blocked: Bool, _ zone: Zone, _ foot: Bool) { AudioEngine.shared.hit(p, blocked, zone, foot) }
    static func whoosh(_ p: Double) { AudioEngine.shared.whoosh(p) }
    static func thud() { AudioEngine.shared.thud() }
    static func react(_ kind: String, _ amt: Double) { AudioEngine.shared.react(kind, amt) }
    static func heart(_ k: Double) { AudioEngine.shared.heart(k) }
    static func crowd(_ e: Double) {}
    static func bell(_ n: Int) { AudioEngine.shared.bell(n) }
}
