import Foundation
import AVFoundation

// Port of "recorded commentary: your own voice lines". Clips are named after the moment they are for (kd_1.m4a, bigShot_2.m4a...);
// when a moment has recordings the game plays one of them (never the same twice in a row), otherwise the voice speaks the line.

let VCATS: [(String, String, [String])] = [
    ("round1", "Start of the fight", ["Here we go!", "And we are under way!", "Let's get it on!"]),
    ("roundStart", "Start of a middle round", ["Here comes the next round.", "Back to work for both men."]),
    ("round2", "Start of round 2 (only plays in round 2)", ["Round two!", "Here comes round two."]),
    ("round3", "Start of round 3 (only plays in round 3)", ["Round three!", "On to round three."]),
    ("round4", "Start of round 4 (only plays in round 4)", ["Round four!", "Championship rounds, round four."]),
    ("round5", "Start of round 5 (only plays in round 5)", ["Round five!", "The fifth and final round!"]),
    ("roundFinal", "Start of the final round", ["Final round! Everything on the line!", "This is it, the last round!"]),
    ("bell", "End of a round", ["That's the round!", "There's the horn!"]),
    ("ten", "Ten seconds left", ["Ten seconds left!", "Ten seconds, let it go!"]),
    ("thirty", "Thirty seconds left", ["Thirty seconds to go.", "Half a minute left in the round."]),
    ("bigShot", "A huge punch or kick lands", ["Oh, what a shot!", "He felt that one!", "Big shot!", "Right on the button!"]),
    ("combo", "A clean three-punch combination", ["Beautiful combination!", "He puts it all together!"]),
    ("flurry", "A long flurry lands", ["He is unloading now!", "Combination after combination!", "He's teeing off!"]),
    ("rock", "A fighter is hurt and wobbling", ["He's hurt!", "He's in big trouble!", "His legs are gone!"]),
    ("kd", "A knockdown", ["Down he goes!", "He drops him!", "He's down!"]),
    ("ko", "The fight is over by knockout", ["And it's all over!", "Good night!", "Lights out!"]),
    ("getup", "A fighter gets back up", ["He's back up!", "He beats the scramble and he's on his feet!"]),
    ("blocked", "A big shot gets blocked", ["Blocked, but he felt that.", "Good guard!"]),
    ("slip", "A fighter slips or ducks a big shot", ["Slips it!", "Great head movement!", "Makes him miss!"]),
    ("counter", "A counter punch lands", ["Great counter!", "He made him pay for that!"]),
    ("check", "A leg kick gets checked", ["Checked! That had to hurt.", "Nice check."]),
    ("legHurt", "Leg kicks are adding up", ["That lead leg is compromised!", "He's limping now!"]),
    ("bodyHurt", "Body shots are adding up", ["Those body shots are adding up.", "He's feeling the body work."]),
    ("marked", "A fighter has taken a lot of damage", ["He's marked up badly.", "He's taken a lot of punishment."]),
    ("tired", "A fighter is gassing out", ["He's running on fumes.", "His hands are dropping, he's exhausted."]),
    ("momentum", "One fighter takes over", ["The momentum is shifting!", "He's taking over this fight."]),
    ("comeback", "A hurt fighter turns it around", ["What a comeback!", "He was hurt, and now he's back in it!"]),
    ("shoot", "A takedown attempt", ["He shoots!", "He changes levels!"]),
    ("td", "A takedown lands", ["Takedown!", "He puts him on the mat!", "What a takedown!"]),
    ("sprawl", "A takedown gets sprawled on", ["Stuffed! Great sprawl!", "No way, he stays up!"]),
    ("clinch", "They lock up in the clinch", ["They're tied up now.", "Into the clinch."]),
    ("gnp", "Ground and pound", ["Ground and pound!", "He's raining down shots!", "The ref is taking a close look!"]),
    ("sweep", "A sweep from the bottom", ["Sweep! He reverses it!", "What a sweep!"]),
    ("mountC", "Someone takes the mount", ["He takes the mount!", "Full mount! This is bad news."]),
    ("subOn", "A submission gets locked in", ["He's got it locked in!", "Is it tight? This could be it!", "Submission attempt!"]),
    ("subEsc", "A fighter escapes a submission", ["He's out!", "Great escape!", "He survives!"]),
    ("tap", "A fighter taps out", ["He taps! It's over!", "Tap, tap, tap! What a finish!"]),
    ("standup", "The referee stands them up", ["The ref stands them up.", "Back to the feet."]),
    ("boo", "The crowd is booing a slow fight", ["The crowd wants more action.", "Somebody has to let their hands go."]),
    ("signature", "A fighter lands his signature move", ["There it is, his favourite weapon!", "That's his bread and butter!"]),
    ("chatter", "General talk between big moments", ["What an atmosphere in here tonight.", "Both men trained their whole lives for this.", "Listen to this crowd!", "Every second counts for the judges.", "Patience from both men right now."])]

/// The moment a clip file is named after: 'kd_2.m4a', 'big shot 1', 'kd (2)'... -> 'kd'.
func vKey(_ t: String) -> String { t.lowercased().filter { $0.isLetter && $0.isASCII || $0.isNumber && $0.isASCII } }
func vCat(_ name: String) -> String? {
    var b = (name.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? name).lowercased()
    let exts = ["m4a", "mp3", "wav", "ogg", "oga", "aac", "qta", "caf", "mp4", "webm", "opus", "flac", "aif", "aiff", "m4r", "3gp", "amr"]
    for _ in 0..<3 { for e in exts where b.trimmingCharacters(in: .whitespaces).hasSuffix("." + e) { b = String(b.trimmingCharacters(in: .whitespaces).dropLast(e.count + 1)); break } }
    b = b.replacingOccurrences(of: "copy", with: " ").replacingOccurrences(of: "kopie", with: " ").trimmingCharacters(in: .whitespaces)
    func find(_ x: String) -> String? { let k = vKey(x); if k.isEmpty { return nil }; return VCATS.first { vKey($0.0) == k }?.0 }
    var t = b
    for _ in 0..<4 {
        if let r = find(t) { return r }
        // strip a trailing number: 'kd_2', 'kd 2', 'kd-2', 'kd (2)'
        var nt = t.trimmingCharacters(in: .whitespaces)
        while let last = nt.last, last == ")" || last.isNumber || last == "(" { nt.removeLast() }
        nt = nt.trimmingCharacters(in: CharacterSet(charactersIn: " _-.")).trimmingCharacters(in: .whitespaces)
        if nt == t { break }
        t = nt
    }
    var stripped = b; while let last = stripped.last, last.isNumber { stripped.removeLast() }
    return find(stripped)
}

enum VOICE {
    static var files: [String: [URL]] = [:]
    static var count = 0
    static var last: [String: Int] = [:]
    static var player: AVAudioPlayer? = nil
    static var loaded = false
    static var playing: Bool { player?.isPlaying ?? false }

    /// Finds the bundled recordings (the web game's `voice/pack.json` list) and any the player added to Documents/voice.
    static func load() {
        if loaded { return }
        loaded = true
        var urls: [URL] = []
        let fm = FileManager.default
        if let root = Bundle.main.resourceURL, let en = fm.enumerator(at: root, includingPropertiesForKeys: nil) {
            for case let u as URL in en where ["m4a", "mp3", "wav", "aac", "caf"].contains(u.pathExtension.lowercased()) { urls.append(u) }
        }
        if let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("voice"), let items = try? fm.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil) {
            urls += items
        }
        for u in urls { if let c = vCat(u.lastPathComponent) { files[c, default: []].append(u); count += 1 } }
    }
    static func has(_ c: String) -> Bool { guard clipsOn else { return false }; load(); return !(files[c]?.isEmpty ?? true) }
    static func names() -> [String: Int] { load(); return files.mapValues { $0.count } }
    static func stop() { player?.stop(); player = nil }
    /// Plays one recording for the moment; returns its length in seconds (0 when there is none).
    static func play(_ c: String) -> Double {
        guard has(c), let L = files[c] else { return 0 }
        var i = Int.random(in: 0..<L.count)
        if L.count > 1 && i == last[c] { i = (i + 1) % L.count }
        last[c] = i
        stop()
        guard let p = try? AVAudioPlayer(contentsOf: L[i]) else { return 0 }
        p.volume = muted ? 0 : Float(volM)
        p.prepareToPlay()
        p.play()
        player = p
        return p.duration
    }
}
