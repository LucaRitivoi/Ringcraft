import Foundation
import AVFoundation

// Port of "commentary: two voices on text-to-speech" and "commentary settings".

var commOn: Bool = { Store.string("comm") != "0" }()
func setComm(_ on: Bool) { commOn = on; if !on { comm.shut() }; Store.set("comm", on ? "1" : "0") }
/// Recorded voice clips (Settings > Commentary). Off by default: the broadcast is the two commentator voices throughout,
/// so a fight never jumps between a recording and a computer voice.
var clipsOn: Bool = { Store.string("clips") == "1" }()
func setClips(_ on: Bool) { clipsOn = on; comm.shut(); Store.set("clips", on ? "1" : "0") }

enum COMVOICE {
    struct Pick: Codable { var A: String?; var B: String?; var N: String? }
    static var pick: Pick = { Store.json("voices", as: Pick.self) ?? Pick() }()
    static var vA: AVSpeechSynthesisVoice? = nil
    static var vB: AVSpeechSynthesisVoice? = nil
    static var vN: AVSpeechSynthesisVoice? = nil

    static func rank(_ v: AVSpeechSynthesisVoice) -> Int {
        var r = 0
        let n = v.name
        if v.quality == .premium { r += 12 } else if v.quality == .enhanced { r += 10 }
        let lo = n.lowercased()
        if ["premium", "enhanced", "natural", "neural", "siri"].contains(where: { lo.contains($0) }) { r += 8 }
        if ["daniel", "arthur", "evan", "nathan", "aaron", "tom", "alex", "guy", "ryan", "christopher", "davis", "andrew", "brian", "eric", "oliver", "jamie", "male"].contains(where: { lo.contains($0) }) { r += 3 }
        if ["en-US", "en-GB", "en-AU", "en-IE"].contains(v.language) { r += 1 }
        if ["whisper", "bad", "bubbles", "zarvox", "trinoids", "bells", "boing", "cellos", "hysterical", "organ", "jester", "superstar", "wobble", "albert", "junior", "ralph", "fred", "kathy", "princess", "grandma", "grandpa", "rocko", "shelley", "sandy", "eddy", "flo", "reed"].contains(where: { lo.contains($0) }) { r -= 30 }
        return r
    }

    /// The device's voice list is slow to read (tens of milliseconds), so it is read once, off the main thread, at launch.
    private static var cached: [AVSpeechSynthesisVoice]? = nil
    static func englishVoices() -> [AVSpeechSynthesisVoice] {
        if let c = cached { return c }
        let list = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.lowercased().hasPrefix("en") }
            .sorted { rank($0) > rank($1) }
        cached = list
        return list
    }

    /// Reads the voices in the background and loads the speech engine with a silent line, so the first real line
    /// (the ring announcer, or the first call of a fight) does not stall a frame.
    static func warmUp() {
        DispatchQueue.global(qos: .utility).async {
            let list = AVSpeechSynthesisVoice.speechVoices()
                .filter { $0.language.lowercased().hasPrefix("en") }
                .sorted { rank($0) > rank($1) }
            DispatchQueue.main.async {
                if cached == nil { cached = list }
                pickVoices()
                Speech.shared.speak(" ", voice: vA, volume: 0)
            }
        }
    }

    static func pickVoices() {
        let vs = englishVoices()
        guard !vs.isEmpty else { return }
        func by(_ idOrName: String?) -> AVSpeechSynthesisVoice? {
            guard let s = idOrName, !s.isEmpty else { return nil }
            return vs.first { $0.identifier == s || $0.name == s }
        }
        // the play-by-play man, the analyst and the ring announcer are three different people: prefer three different voices
        func other(_ not: [AVSpeechSynthesisVoice?]) -> AVSpeechSynthesisVoice? {
            vs.first { v in rank(v) > -5 && !not.contains { $0?.name == v.name } }
        }
        vA = by(pick.A) ?? vs[0]
        vB = by(pick.B) ?? other([vA]) ?? vA
        vN = by(pick.N) ?? other([vA, vB]) ?? vA
    }

    static func setVoice(_ slot: String, _ idOrName: String) {
        switch slot {
        case "A": pick.A = idOrName
        case "B": pick.B = idOrName
        case "N": pick.N = idOrName
        default: break
        }
        Store.setJSON("voices", pick)
        pickVoices()
    }

    static func announcerVoice() -> AVSpeechSynthesisVoice? {
        if vN == nil { pickVoices() }
        return vN ?? vA
    }

    static func test(_ slot: String) {
        comm.shut()
        if slot == "N" {
            annSay("Ladies and gentlemen... this is the main event of the evening!")
            return
        }
        let line = slot == "A" ? "Big right hand! And he is hurt!" : "He has to stop standing in front of that right hand."
        say(line, 3, slot, force: true)
    }
}

enum COM {
    static var prio = 0
    static var until = 0.0
    static var last = 0.0
    static var sigT = -99.0
    static var recent: [String] = []
    static var t = 0.0
    static var flags: [String: Int] = [:]
    static var momLead: String? = nil
    static var mom: [(t: Double, w: Double)] = []
    static var cd: [String: Double] = [:]
    static var lastSpk = "A"
    static var hype = 0.0
}

/// The commentators talk while a fight is live (and over the bell): not over menus, the pause screen or the announcer.
private let LIVE_STATES: Set<String> = ["intro", "fight", "roundEnd", "koEnd"]
@discardableResult
func say(_ text: String, _ prio: Int, _ whoIn: String? = nil, _ cat: String? = nil, force: Bool = false) -> Bool {
    netEv("say")
    if !force {
        if TUT != nil || game.paused || !LIVE_STATES.contains(game.state) { return false }   // delayed lines land after the moment has passed
    }
    let clip = clipsOn && cat != nil && VOICE.has(cat!)
    if !commOn || muted || text.isEmpty { return false }
    let now = nowSec()
    let busy = (Speech.shared.isSpeaking || VOICE.playing) && now < COM.until
    if busy && prio <= COM.prio { return false }
    if !busy && prio <= 1 && now - COM.last < 2.4 { return false }
    if !busy && prio == 2 && now - COM.last < 1.8 { return false }
    if busy && prio < 3 && now - COM.last < 1.2 { return false }
    if busy { Speech.shared.cancel(); VOICE.stop() }
    let who = whoIn ?? (prio >= 2 ? "A" : "B")
    if clip, let c = cat {
        let d = VOICE.play(c)
        if d > 0 { COM.prio = prio; COM.until = now + d + 0.15; COM.last = now; COM.lastSpk = who; return true }
    }
    if COMVOICE.vA == nil { COMVOICE.pickVoices() }
    let hype = clamp(COM.hype + (prio >= 3 ? 0.5 : 0), 0, 1)
    let v = who == "A" ? COMVOICE.vA : COMVOICE.vB
    let rate = (who == "A" ? 1.04 : 0.98) + hype * 0.1
    let pitch = (COMVOICE.vA === COMVOICE.vB && who == "B") ? 0.9 : 1.0
    COM.prio = prio; COM.until = now + 0.6 + Double(text.count) * 0.062 / rate; COM.last = now; COM.lastSpk = who
    Speech.shared.speak(text, voice: v, rate: rate, pitch: pitch, volume: 0.95) {
        COM.prio = 0; COM.until = 0
    }
    return true
}

private func nm(_ f: Fighter?, _ plain: Bool = false) -> String {
    guard let f = f, !f.name.isEmpty else { return "he" }
    let sp = f === P ? game.match?.p : f === E ? game.match?.e : nil
    if f.name.lowercased() == "you" { return f === P ? "the blue corner" : "the red corner" }
    let last = cap1(f.name)
    if plain || sp == nil { return last }
    let r = Double.random(in: 0..<1)
    if let nick = sp?.nick, !nick.isEmpty, r < 0.14 {
        return nick.lowercased().hasPrefix("the ") ? "the " + nick.dropFirst(4) : nick
    }
    if let full = sp?.full, !full.isEmpty, r < 0.3 { return full }
    return last
}

private func pickFresh(_ arr: [String]) -> String {
    let fresh = arr.filter { !COM.recent.contains($0) }
    let t = pick(fresh.isEmpty ? arr : fresh)
    COM.recent.append(t)
    if COM.recent.count > 40 { COM.recent.removeFirst() }
    return t
}

private func fill(_ arr: [String], _ a: Fighter?, _ o: Fighter?, _ x: String? = nil) -> String {
    var t = pickFresh(arr)
    t = t.replacingOccurrences(of: "{a}", with: nm(a))
    t = t.replacingOccurrences(of: "{o}", with: nm(o))
    t = t.replacingOccurrences(of: "{x}", with: x ?? "")
    guard let first = t.first else { return t }
    return first.uppercased() + t.dropFirst()
}

private let NUM_WORDS = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                         "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty"]
private func nw(_ n: Int) -> String { n >= 0 && n <= 20 ? NUM_WORDS[n] : String(n) }

private let COM_LINES: [String: [String]] = [
    "hkick": ["Head kick lands!", "Big head kick from {a}!", "Oh, a kick upstairs!", "{a} goes high and finds the chin!", "Head kick! He did not see that coming!"],
    "hkickL": ["Left head kick, right on the money!", "Lead leg high kick, and it lands!", "Switch kick upstairs from {a}!"],
    "shk": ["Spinning heel kick! Did you see that?", "Spinning heel kick lands! Unbelievable!", "Oh my, spinning heel kick from {a}!"],
    "shsk": ["Spinning side kick to the head!", "{a} spins and finds the head!"],
    "sbk": ["Spinning back kick to the body!", "Ooh, spinning kick right in the gut.", "Spinning back kick folds him!"],
    "overhand": ["Overhand right lands flush!", "Big overhand from {a}!", "He looped it over the top!", "Overhand! Right on the button!"],
    "superman": ["Superman punch!", "{a} flies in with the Superman punch!", "Superman punch, and it lands clean!"],
    "fknee": ["Flying knee!", "Oh! Flying knee from {a}!", "He launched himself with that knee!"],
    "kneeH": ["Knee to the head!", "Huge knee!", "Knee comes up the middle!"],
    "kneeB": ["Knee to the body.", "Knee to the midsection."],
    "upper": ["Uppercut splits the guard!", "Big uppercut!", "Right uppercut, snapped his head back!"],
    "upperL": ["Left uppercut lands.", "Short uppercut inside."],
    "hook": ["Big left hook!", "Left hook lands clean!", "Hooks off the jab and lands!"],
    "hookR": ["Right hook connects!", "Big right hook!"],
    "cross": ["Straight right hand lands!", "Clean cross from {a}.", "One-two, and the right hand gets in!", "Right hand down the pipe!"],
    "jab": ["Snapping jab.", "Stiff jab from {a}."],
    "elbow": ["Nasty elbow!", "Elbow in close!", "Ooh, that elbow could cut him."],
    "elbowL": ["Short elbow lands.", "Left elbow in the pocket."],
    "body": ["Shot to the body.", "{a} digs to the body.", "Right hand to the body."],
    "bodyL": ["Left to the liver!", "Jab to the body."],
    "bhookL": ["Left hook to the liver!", "Big body hook!", "Liver shot! He felt that one!"],
    "bhookR": ["Right hook to the body!", "Hook to the ribs."],
    "bkick": ["Body kick, that one echoed!", "Hard kick to the ribs.", "You could hear that body kick all the way up here."],
    "bkickL": ["Kick to the body.", "Lead leg to the ribs."],
    "leg": ["Leg kick.", "Chopping at the lead leg.", "Hard kick to the thigh.", "Calf kick lands."],
    "legL": ["Inside leg kick.", "Kick to the inside of the thigh."],
]

private let CLR_LINES: [String: [String]] = [
    "bodyAdd": ["Those body shots are adding up on {o}.", "Watch {o} drop his elbows now, the body work is paying off.", "Invest in the body, and the head will open up. That is what {a} is doing."],
    "legAdd": ["That lead leg is compromised!", "{o} is limping, the leg kicks are adding up!", "He can barely put weight on that leg."],
    "headAdd": ["{o} is marked up. He has taken a lot of punishment.", "{o} is starting to look a little glassy."],
    "tired": ["{a} is breathing heavy.", "The gas tank is running low for {a}.", "{a} has slowed down a lot, hands are dropping."],
    "fresh": ["{a} still looks fresh.", "Great cardio from {a}, still pushing the pace."],
    "momentumA": ["{a} is taking over now.", "The momentum has swung to {a}.", "{a} is starting to find his rhythm."],
    "comeback": ["What a turnaround! {a} was in trouble, now he is the one pressing!", "{a} has weathered the storm, and he is coming back!"],
    "stats": ["{a} has landed {x} significant strikes this round.", "{a} is outlanding {o}, {x} this round."],
    "even": ["Very close round. The judges will have a tough time with this one.", "Hard to split them so far.", "Both men having their moments."],
    "quiet": ["Feeling each other out here.", "Patient work in the centre.", "Both fighters looking for an opening.", "Lots of feints, not much landing.", "Somebody needs to commit."],
    "lead": ["{a} is controlling this round.", "{a} is landing the cleaner shots.", "{a} is finding a home for that jab.", "{a} is dictating where this fight takes place."],
    "urgency": ["{a} needs a finish, he is down on the cards.", "If I am in {a}'s corner, I am telling him he needs this round."],
]

private let EV_LINES: [String: ([String], Int, String)] = [
    "rock": (["{o} is hurt!", "He's wobbled!", "{o} is in trouble!", "{a} has him hurt!", "His legs are gone! {o} is on wobbly legs!", "{o} is out on his feet!"], 2, "A"),
    "kd": (["Down goes {o}!", "{a} drops him!", "He's down!", "{o} hits the canvas!", "Oh! {a} puts him down!"], 3, "A"),
    "ko": (["And it's all over!", "Oh, good night!", "That's it! {a} finishes it!", "The referee waves it off! {a} gets it done!", "Lights out!"], 3, "A"),
    "gnp": (["{a} is all over him on the ground!", "Ground and pound!", "{a} is raining down shots!", "The referee is taking a close look here!"], 2, "A"),
    "guard": (["The guard is broken!", "{o} can't keep his hands up!", "The arms have given out on {o}!"], 2, "A"),
    "check": (["Nice check from {a}.", "{a} checks the kick.", "Checked! That had to hurt the shin."], 1, "B"),
    "counter": (["Great counter!", "{a} times him beautifully.", "Counter right on the button!", "{a} made him pay for that."], 1, "A"),
    "parry": (["Parried, and {a} punishes it!"], 1, "A"),
    "boo": (["The crowd wants more action.", "Somebody needs to let their hands go.", "The fans are letting them know."], 1, "B"),
    "ten": (["Ten seconds left in the round!", "Ten seconds! Final flurry!"], 1, "A"),
    "thirty": (["Thirty seconds to go in the round.", "Half a minute left here."], 1, "A"),
    "bell": (["That's the round.", "There's the horn.", "And that will end the round."], 1, "A"),
    "getup": (["{a} beats the scramble and is back on his feet!", "He's back up! {a} survives!"], 2, "A"),
    "shoot": (["{a} shoots!", "He changes levels!", "{a} goes for the legs!"], 2, "A"),
    "td": (["Takedown! {a} puts him on the mat!", "Beautiful double leg from {a}!", "{a} gets him down!", "And {o} is on his back!", "What a takedown!"], 2, "A"),
    "sprawl": (["Stuffed! Great sprawl from {a}!", "{a} sprawls and shuts it down!", "No way, {a} is not going down!"], 2, "A"),
    "stuff": (["{a} defends the takedown.", "{a} stays on his feet.", "Takedown denied."], 1, "A"),
    "missShot": (["{a} shoots from way too far.", "He telegraphed that shot."], 1, "B"),
    "clinch": (["{a} ties him up in the clinch.", "They are locked up now.", "{a} grabs the collar tie."], 1, "A"),
    "pummel": (["{a} wins the inside position.", "Nice pummel from {a}, he takes over the clinch."], 1, "B"),
    "refbreak": (["Referee breaks them up.", "The ref wants work, and he separates them."], 1, "A"),
    "clEscape": (["{o} breaks free.", "{o} pushes off and gets out."], 1, "A"),
    "escape": (["{a} scrambles back to his feet!", "{a} is back up, great wrestling!", "He gets back to his feet!"], 2, "A"),
    "standup": (["The referee stands them up.", "Not enough happening down there, the ref stands them up."], 1, "A"),
    "pass": (["{a} passes to {x}.", "Nice pass from {a}, now in {x}.", "{a} slices through to {x}."], 2, "A"),
    "mountC": (["{a} takes the mount! This is bad news for {o}.", "Full mount for {a}!", "He's mounted! {o} in deep trouble."], 2, "A"),
    "recover": (["{a} recovers {x}.", "Good hips from {a}, back to {x}."], 1, "B"),
    "sweep": (["Sweep! {a} reverses it!", "What a sweep from {a}!", "{a} turns it around, now he's on top!"], 2, "A"),
    "gStand": (["{a} decides to stand it back up.", "{a} gets up and lets him up."], 1, "B"),
    "trans": (["{a} looking to work here.", "{a} trying to improve position."], 1, "B"),
    "subTry": (["{a} hunting for a submission.", "Watch for the submission attempt here."], 1, "B"),
    "denied": (["{a} shuts that down.", "Good defence from {a}.", "{a} blocks the transition."], 1, "B"),
    "subOn": (["{a} goes for the {x}!", "{x}! {a} has it locked in!", "Oh, he's got the {x}! Is it tight?", "{x} attempt from {a}! This could be it!"], 3, "A"),
    "tap": (["He taps! {a} wins by {x}!", "{o} taps out! What a {x} from {a}!", "It's over! {a} gets the tap!"], 3, "A"),
    "subEsc": (["{a} escapes the {x}!", "He's out! {a} survives the {x}!", "Great defence, {a} pulls free!"], 3, "A"),
    "cage": (["{a} pins him against the cage.", "Clinch work up against the fence.", "{o} trapped on the cage here."], 1, "B"),
    "judges": (["We go to the judges' scorecards.", "After {x} hard rounds, we go to the judges.", "This one is in the hands of the judges."], 3, "A"),
]

private let SHOT_NOUN: [String: String] = [
    "body": "body shot", "bodyL": "body shot", "bhookL": "body hook", "bhookR": "body hook", "jab": "jab", "cross": "cross",
    "hook": "hook", "hookR": "hook", "upper": "uppercut", "upperL": "uppercut", "overhand": "overhand", "superman": "Superman punch",
    "elbow": "elbow", "elbowL": "elbow", "knee": "knee", "kneeB": "knee", "kneeH": "knee", "leg": "leg kick", "legL": "leg kick",
    "bkick": "body kick", "bkickL": "body kick", "hkick": "head kick", "hkickL": "head kick", "teep": "teep",
    "shk": "spinning kick", "sbk": "spinning kick", "shsk": "spinning kick", "fknee": "flying knee",
]

enum comm {
    static func resetFlags() {
        COM.flags.removeAll(); COM.momLead = nil; COM.mom.removeAll(); COM.cd.removeAll(); COM.sigT = -99; COM.t = 0
    }

    static func shut() {
        netEv("shut")
        Speech.shared.cancel()
        VOICE.stop()
        COM.prio = 0; COM.until = 0
    }

    static func hit(_ a: Fighter, _ o: Fighter, _ key: String, _ pw: Double, _ blocked: Bool, _ landedRow: Double) {
        guard game.state == "fight" else { return }
        let k = key == "knee" ? "kneeB" : key
        COM.mom.append((game.t, a === P ? pw : -pw))
        if blocked {
            if pw > 1.3 && Double.random(in: 0..<1) < 0.4 {
                say(fill(["Blocked, but he felt that one.", "{o} gets the arms up just in time.", "Good guard from {o}."], a, o), 1, "B", "blocked")
            }
            return
        }
        if COM.flags["leg" + o.id] == nil && o.hp.leg.perm < 62 && (k == "leg" || k == "legL") {
            COM.flags["leg" + o.id] = 1; say(fill(CLR_LINES["legAdd"]!, a, o), 2, "B", "legHurt"); return
        }
        if COM.flags["body" + o.id] == nil && o.hp.body.perm < 64 {
            COM.flags["body" + o.id] = 1; say(fill(CLR_LINES["bodyAdd"]!, a, o), 2, "B", "bodyHurt"); return
        }
        if landedRow >= 4 && pw > 0.5 {
            say(fill(["What a flurry from {a}!", "{a} is unloading!", "He is teeing off now!", "Combination after combination!"], a, o), 2, nil, "flurry"); return
        }
        if landedRow == 3 && pw > 0.6 {
            say(fill(["Beautiful combination from {a}!", "{a} puts it together!", "Three-punch combination, all of them land!"], a, o), 2, nil, "combo"); return
        }
        if pw > 1.25, let lines = COM_LINES[k] { say(fill(lines, a, o), 2, nil, "bigShot") }
        else if pw > 0.85, let lines = COM_LINES[k], Double.random(in: 0..<1) < 0.3 { say(fill(lines, a, o), 1, "A") }
    }

    static func miss(_ a: Fighter, _ o: Fighter, _ key: String, _ dodge: String?) {
        guard game.state == "fight", let d = S[key] else { return }
        if dodge == "slip" && d.pw > 0.9 && Double.random(in: 0..<1) < 0.5 {
            say(fill(["Slips it!", "Great head movement from {o}.", "{o} slips under it and makes him miss.", "Nice slip from {o}!"], a, o), 1, "A", "slip")
        } else if dodge == "duck" && d.pw > 1.2 {
            say(fill(["Ducks under the big shot!", "{o} rolls under it!"], a, o), 1, "A", "slip")
        } else if d.pw > 1.35 && Double.random(in: 0..<1) < 0.55 {
            say(fill(["Big swing and a miss!", "{a} lets it go, but finds nothing but air.", "That would have ended it if it landed!", "He loaded up on that one and missed."], a, o), 1, "A")
        }
    }

    static func ev(_ kind: String, _ a: Fighter? = nil, _ o: Fighter? = nil, _ x: String? = nil) {
        guard let L = EV_LINES[kind] else { return }
        say(fill(L.0, a, o, kind == "judges" ? nw(game.rounds) : x), L.1, L.2, kind)
    }

    static func round(_ n: Int, _ last: Bool) {
        shut()
        let ord = ["one", "two", "three", "four", "five"]
        let w = (n >= 1 && n <= ord.count) ? ord[n - 1] : "\(n)"
        let t: String
        if n == 1 { t = pickFresh(["Here we go! Round one!", "Touch gloves, and we're under way!", "Round one, let's get it on!"]) }
        else if last { t = pickFresh(["Final round! Everything on the line!", "This is it, final round!", "Last round. Who wants it more?"]) }
        else { t = pickFresh(["Round \(w)!", "Here we go, round \(w)."]) }
        let cat = n == 1 ? "round1" : !clipsOn ? "roundStart" : (VOICE.has("round\(n)") && !(last && VOICE.has("roundFinal") && Double.random(in: 0..<1) < 0.5)) ? "round\(n)" : last ? "roundFinal" : "roundStart"
        say(t, 3, "A", cat)
        if n > 1 && !game.cards.isEmpty {
            let tp = game.cards.reduce(0) { $0 + $1.p }, te = game.cards.reduce(0) { $0 + $1.e }
            if tp != te {
                setTimeout(2600) {
                    let lead: Fighter = tp > te ? P : E, trail: Fighter = lead === P ? E : P
                    let lines = last ? CLR_LINES["urgency"]! : ["I have {a} up on my card.", "{a} is ahead going into this round."]
                    say(fill(lines, last ? trail : lead, last ? lead : trail), 1, "B")
                }
            }
        }
    }

    static func roundEnd(_ card: RoundCard?) {
        guard let card = card else { return }
        guard let w: Fighter = card.p > card.e ? P : card.e > card.p ? E : nil else { return }
        let l: Fighter = w === P ? E : P
        let lo = min(card.p, card.e)
        let lines: [String]
        if lo <= 7 { lines = ["That might be a ten seven round. Total domination from {a}.", "You almost never see a ten seven, but that round could be one for {a}."] }
        else if lo <= 8 { lines = ["That's a ten eight round for {a}, no question.", "Dominant round for {a}. Could be ten eight."] }
        else { lines = ["I gave that round to {a}.", "Round goes to {a} on my card.", "Close, but I lean {a} there."] }
        setTimeout(1600) { say(fill(lines, w, l), 3, "B") }
    }

    static func sig(_ a: Fighter, _ o: Fighter, _ name: String) {
        say(fill(["There it is! {a} lands \(name)!", "That is his signature, \(name), and it found the target!", "We talked about \(name) before the fight, and there it is!", "{a} goes back to \(name). He loves that shot."], a, o), 2, "A", "signature")
    }

    static func chat() {
        let sp: (Fighter) -> FighterSpec? = { $0 === P ? game.match?.p : game.match?.e }
        let rn = game.round, rs = game.rounds, left = max(1, Int(ceil(game.time / 60)))
        let f: Fighter = Double.random(in: 0..<1) < 0.5 ? P : E, o = f.opp!
        let s = sp(f), so = sp(o)
        let d = hdist(P, E), wall = hyp(f.x, f.z) > 3.2
        var L: [(String, String)] = []
        if let from = s?.from, !from.isEmpty {
            L.append(("A", "{a} comes to us out of \(from)."))
            L.append(("B", "You can tell where {a} learned to fight. \(from) produces tough, tough people."))
        }
        if let rec = s?.rec, rec.count == 2 {
            L.append(("A", "{a} came in at \(nw(rec[0])) and \(nw(rec[1])). " + (rec[0] > rec[1] * 5 ? "He is used to winning." : "He has been in some wars.")))
        }
        if let nick = s?.nick, !nick.isEmpty {
            L.append(("A", "They do not call him \(nick) for nothing."))
            L.append(("B", "\(nick). I love that name. He has to live up to it tonight."))
        }
        if let sn = s?.styleName, !sn.isEmpty {
            L.append(("B", "{a} is a \(sn.lowercased()) by trade, and you can see it in everything he does."))
            L.append(("B", "Styles make fights. \(sn) against \(so?.styleName ?? "his style"), that is a fascinating matchup."))
        }
        if let blurb = s?.blurb, !blurb.isEmpty { L.append(("B", blurb)) }
        if let sig = s?.sig {
            L.append(("B", "Watch for {a}'s favourite weapon, \(sig.name)."))
            L.append(("A", "Everyone in this division knows about \(sig.name) from {a}. Knowing it is coming is one thing, stopping it is another."))
        }
        L.append(contentsOf: [
            ("A", "Listen to this crowd. They are on their feet."),
            ("A", "What an atmosphere in here tonight."),
            ("B", "Both men have trained their whole lives for nights like this."),
            ("B", "The jab is the most important punch in this sport, and whoever owns it, owns the fight."),
            ("B", "Feints, feints, feints. Make him react, then take what he gives you."),
            ("A", "Round \(nw(rn)) of \(nw(rs)), and about \(nw(left)) minute" + (left == 1 ? "" : "s") + " to go in it."),
            ("B", "Every second of this round matters for the judges."),
            ("B", "You can see the cardio tanks being managed out there. Nobody wants to empty the gas too early."),
            ("A", "Patience from both men right now."),
            ("B", "Watch the feet. The feet tell you everything about who is in control."),
            ("A", "The referee is watching closely, keeping it clean."),
            ("B", "{a} needs to be careful about overcommitting. Miss big in there and you pay for it."),
            ("B", "Head movement, then counter. That is the recipe against a pressure fighter."),
        ])
        if d > 2.2 { L.append(("A", "A bit of a feeling out process now.")); L.append(("B", "Lots of distance between them. Somebody has to take the center.")) }
        if d < 1.3 { L.append(("A", "They are right in each others face now!")); L.append(("B", "This is the pocket. You have to be brave in here.")) }
        if wall { L.append(("B", "{a} is getting backed up to the fence. He does not want to live there.")) }
        if rn == rs { L.append(("A", "The final round! It all comes down to this.")); L.append(("B", "If you think you are behind, now is the time to go get it.")) }
        if game.time < 60 { L.append(("A", "Under a minute left in the round!")); L.append(("B", "Steal the round now. Finish strong.")) }
        if f.stamina > 80 && o.stamina < 45 { L.append(("B", "{a} looks much the fresher man right now.")) }
        let chosen = pick(L)
        say(fill([chosen.1], f, o), 1, chosen.0)
    }

    @discardableResult
    static func analysis() -> Bool {
        guard game.state == "fight", let P = P, let E = E, P.rd != nil else { return false }
        let t = game.t
        func cd(_ k: String) -> Bool { t - (COM.cd[k] ?? -99) > 9 }
        func noun(_ k: String) -> String { SHOT_NOUN[k] ?? "shot" }
        func topKey(_ f: Fighter) -> (k: String, n: Int)? {
            guard let l = f.rd?.lk else { return nil }
            var bestK: String? = nil, bestN = 0
            for (q, v) in l where v > bestN { bestN = v; bestK = q }
            return bestN >= 3 ? (bestK!, bestN) : nil
        }
        func ac(_ f: Fighter) -> Double { f.rthrown > 0 ? f.rlanded / f.rthrown : 0 }
        let dist = hdist(P, E)
        var C: [(key: String, who: String, prio: Int, fn: () -> String)] = []
        for f in [P, E] {
            let o = f.opp!, rd = f.rd ?? RoundData(), th = Int(f.rthrown), oth = Int(o.rthrown)
            if let b = topKey(f), cd("shot" + f.id) {
                C.append(("shot" + f.id, "B", 1, { fill(["{a} keeps going back to the \(noun(b.k)): \(nw(b.n)) of them this round.", "That \(noun(b.k)) is the shot for {a} right now. He has landed \(nw(b.n)) of them."], f, o) }))
            }
            if o.stamina < 26 && cd("gas" + o.id) {
                C.append(("gas" + o.id, "B", 2, { fill(["{a} is running on empty. Look at the hands, they are down by his waist.", "The tank is dry for {a}. Everything he throws now is arm only."], o, f) }))
            }
            if o.guardPts < 32 && cd("guard" + o.id) {
                C.append(("guard" + o.id, "B", 2, { fill(["The guard is coming apart on {a}. He cannot keep those hands up much longer.", "{a} is taking shots on the gloves now, and the arms are giving out."], o, f) }))
            }
            if th >= 10 && oth >= 4 && Double(th) > Double(oth) * 1.8 && cd("poke" + f.id) {
                C.append(("poke" + f.id, "A", 1, { fill(["{a} is the busier man: \(nw(th)) strikes thrown this round, to \(nw(oth)) from {o}.", "Output from {a}: \(nw(th)) thrown against \(nw(oth)). That gap adds up on the cards."], f, o) }))
            }
            if Int(rd.miss) >= 8 && cd("miss" + f.id) {
                C.append(("miss" + f.id, "B", 1, { fill(["{a} has missed with \(nw(Int(rd.miss))) shots this round. That is gas he will not get back.", "The misses are piling up for {a}, and every one of them costs him."], f, o) }))
            }
            if th >= 12 && ac(f) - ac(o) > 0.22 && cd("acc" + f.id) {
                C.append(("acc" + f.id, "B", 2, { fill(["The accuracy tells the story: {a} is landing about \(Int((ac(f) * 100).rounded())) percent of his strikes, {o} is at \(Int((ac(o) * 100).rounded())) percent.", "{a} is hitting the target. {o} is hitting air at about \(Int((ac(o) * 100).rounded())) percent."], f, o) }))
            }
            if rd.dmg > 45 && cd("dmgr" + f.id) {
                C.append(("dmgr" + f.id, "B", 1, { fill(["{a} has done real damage this round. That is a lot of clean work.", "That is a big round for {a}, and the damage shows it."], f, o) }))
            }
            if f.hp.body.perm < 72 && cd("body" + f.id) {
                C.append(("body" + f.id, "B", 2, { fill(["The body work is paying off. {a} is dropping his elbows now.", "{a} has been hurt to the body, and it is slowing him down."], f, o) }))
            }
            if f.hp.leg.perm < 68 && cd("leg" + f.id) {
                C.append(("leg" + f.id, "B", 1, { fill(["{a} is dragging that lead leg. The kicks are working.", "The lead leg of {a} is marked up, and he is not moving the same way."], f, o) }))
            }
        }
        let standing = GR == nil && P.state != .down && E.state != .down
        if standing && dist > 2.5 && cd("range") {
            C.append(("range", "A", 1, { let f: Fighter = P.rscore >= E.rscore ? P : E; return fill(["They are fighting at range now, and that suits {a}.", "Lots of space between them. {a} is happy on the outside."], f, f.opp) }))
        }
        if standing && dist < 1.25 && cd("pocket") {
            C.append(("pocket", "A", 1, { let f: Fighter = P.rscore >= E.rscore ? P : E; return fill(["This is pocket work now, and {a} is getting the better of it.", "Nobody is backing up. They are trading in the phone booth."], f, f.opp) }))
        }
        if Int(P.fs.tdA) >= 3 && Int(P.fs.td) == 0 && cd("td") {
            C.append(("td", "B", 1, { fill(["{a} is nought for \(nw(Int(P.fs.tdA))) on the takedowns. He needs another way into this fight."], P, E) }))
        }
        guard !C.isEmpty else { return false }
        let chosen = pick(C)
        if say(chosen.fn(), chosen.prio, chosen.who, chosen.key) {
            COM.cd[chosen.key] = t
            if Double.random(in: 0..<1) < 0.45 {
                let other = chosen.who == "A" ? "B" : "A"
                let line = chosen.who == "A"
                    ? pickFresh(["And it is showing on him.", "That is the detail that decides rounds.", "You called it early."])
                    : pickFresh(["Exactly right.", "And it is working for him.", "That is the fight right there."])
                setTimeout(1700) { say(line, 1, other, "echo") }
            }
            return true
        }
        return false
    }

    static func tick() {
        guard game.state == "fight", let P = P, let E = E, P.rd != nil else { return }
        let t = game.t
        COM.mom.removeAll { t - $0.t >= 10 }
        for f in [P, E] {
            if f.stamina < 22 && COM.flags["tired" + f.id + "\(game.round)"] == nil {
                COM.flags["tired" + f.id + "\(game.round)"] = 1; say(fill(CLR_LINES["tired"]!, f, f.opp), 1, "B", "tired"); return
            }
            if f.hp.head.perm < 55 && COM.flags["head" + f.id] == nil {
                COM.flags["head" + f.id] = 1; say(fill(CLR_LINES["headAdd"]!, f.opp, f), 1, "B", "marked"); return
            }
        }
        let m = COM.mom.reduce(0.0) { $0 + $1.w }
        let lead: Fighter? = m > 3 ? P : m < -3 ? E : nil
        if let lead = lead, COM.momLead != lead.id {
            let prev = COM.momLead; COM.momLead = lead.id
            if prev != nil && prev != lead.id && (lead.rd?.hurtT ?? 0) > 2 {
                say(fill(CLR_LINES["comeback"]!, lead, lead.opp), 2, "B", "comeback")
            } else {
                say(fill(CLR_LINES["momentumA"]!, lead, lead.opp), 1, "B", "momentum")
            }
            return
        }
        if t - COM.t < rnd(4, 6.5) { return }
        COM.t = t
        if Speech.shared.isSpeaking { return }
        if analysis() { return }
        if Double.random(in: 0..<1) < 0.45 {
            if clipsOn && VOICE.has("chatter") && Double.random(in: 0..<1) < 0.5 { say("(chatter)", 1, "B", "chatter"); return }
            chat(); return
        }
        let lp = P.rlanded, le = E.rlanded
        let r = Double.random(in: 0..<1)
        if r < 0.12 && max(lp, le) >= 8 {
            let a: Fighter = lp >= le ? P : E
            say(fill(CLR_LINES["stats"]!, a, a.opp, nw(Int(max(lp, le)))), 1, "B")
            return
        }
        if abs(P.rscore - E.rscore) < 4 {
            say(fill(CLR_LINES[lp + le < 6 ? "quiet" : "even"]!, P, E), 1, "B")
        } else {
            let a: Fighter = P.rscore > E.rscore ? P : E
            say(fill(CLR_LINES["lead"]!, a, a.opp), 1, "B")
        }
    }
}
