import Foundation
import AVFoundation

/// Text-to-speech (the web game's `speechSynthesis`), used by the announcer and the commentators.
final class Speech: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    static let shared = Speech()
    private let synth = AVSpeechSynthesizer()
    private var done: [ObjectIdentifier: () -> Void] = [:]
    override init() { super.init(); synth.delegate = self }

    var isSpeaking: Bool { synth.isSpeaking }

    /// `rate` and `pitch` use the web scale (1 = normal); the result is mapped onto AVSpeechUtterance's range.
    @discardableResult
    func speak(_ text: String, voice: AVSpeechSynthesisVoice? = nil, rate: Double = 1, pitch: Double = 1, volume: Double = 1, onDone: (() -> Void)? = nil) -> Bool {
        let u = AVSpeechUtterance(string: text)
        u.voice = voice ?? AVSpeechSynthesisVoice(language: "en-US")
        u.rate = Float(max(Double(AVSpeechUtteranceMinimumSpeechRate), min(Double(AVSpeechUtteranceMaximumSpeechRate), Double(AVSpeechUtteranceDefaultSpeechRate) * rate)))
        u.pitchMultiplier = Float(max(0.5, min(2, pitch)))
        u.volume = Float(clamp(volume * volM, 0, 1))
        if let d = onDone { done[ObjectIdentifier(u)] = d }
        synth.speak(u)
        return true
    }
    func cancel() { synth.stopSpeaking(at: .immediate) }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { fire(u) }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) { fire(u) }
    private func fire(_ u: AVSpeechUtterance) {
        if let d = done.removeValue(forKey: ObjectIdentifier(u)) { DispatchQueue.main.async { d() } }
    }
}

