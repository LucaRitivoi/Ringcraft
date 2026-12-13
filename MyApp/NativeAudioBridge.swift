import AVFoundation
import WebKit

/// Plays the game's final WebAudio mix through a native `AVAudioEngine`.
/// WebAudio inside a web view is muted by the iPhone silent switch no matter how the app's audio session is configured,
/// so the page streams its mixed output here (`webkit.messageHandlers.pcm`) as 16-bit interleaved stereo and
/// the native engine, which follows the app's playback session, renders it.
final class NativeAudioBridge: NSObject, WKScriptMessageHandler {
    static let handlerName = "pcm"

    private let engine = AVAudioEngine()
    private var sampleRate = 0.0

    // Queue shared with the render thread.
    private let lock = NSLock()
    private var left = [Float]()
    private var right = [Float]()
    private var readPos = 0
    private var primed = false

    /// Audio buffered before playback starts, and the most it may hold before the oldest samples are dropped (keeps latency bounded).
    private var primeFrames: Int { Int(sampleRate * 0.1) }
    private var maxFrames: Int { Int(sampleRate * 0.4) }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let rate = body["sr"] as? Double, rate > 0,
              let b64 = body["d"] as? String,
              let data = Data(base64Encoded: b64) else { return }
        if engine.isRunning == false || rate != sampleRate { start(sampleRate: rate) }

        let count = data.count / 4   // frames of interleaved Int16 stereo
        guard count > 0 else { return }
        var l = [Float](repeating: 0, count: count)
        var r = [Float](repeating: 0, count: count)
        data.withUnsafeBytes { raw in
            let s = raw.bindMemory(to: Int16.self)
            for i in 0..<count {
                l[i] = Float(Int16(littleEndian: s[2 * i])) / 32768
                r[i] = Float(Int16(littleEndian: s[2 * i + 1])) / 32768
            }
        }
        lock.lock()
        left.append(contentsOf: l)
        right.append(contentsOf: r)
        let queued = left.count - readPos
        if queued > maxFrames {
            readPos += queued - maxFrames
        }
        if readPos > 44_100 {   // compact the consumed part now and then
            left.removeFirst(readPos)
            right.removeFirst(readPos)
            readPos = 0
        }
        lock.unlock()
    }

    private func start(sampleRate rate: Double) {
        engine.stop()
        if let old = sourceNode { engine.detach(old) }
        sampleRate = rate
        lock.lock(); left = []; right = []; readPos = 0; primed = false; lock.unlock()

        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 2, interleaved: false) else { return }
        let node = AVAudioSourceNode(format: format) { [weak self] _, _, frames, audioBufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let n = Int(frames)
            guard buffers.count >= 2,
                  let outL = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let outR = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            guard let self else {
                outL.update(repeating: 0, count: n); outR.update(repeating: 0, count: n)
                return noErr
            }
            self.lock.lock()
            defer { self.lock.unlock() }
            var avail = self.left.count - self.readPos
            if !self.primed && avail >= self.primeFrames { self.primed = true }
            guard self.primed else {
                outL.update(repeating: 0, count: n); outR.update(repeating: 0, count: n)
                return noErr
            }
            let take = min(n, avail)
            for i in 0..<take {
                outL[i] = self.left[self.readPos + i]
                outR[i] = self.right[self.readPos + i]
            }
            if take < n {   // underrun: pad with silence and re-prime
                for i in take..<n { outL[i] = 0; outR[i] = 0 }
                self.primed = false
            }
            self.readPos += take
            avail -= take
            return noErr
        }
        sourceNode = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.prepare()
        do { try engine.start() } catch { print("[audio] engine failed to start:", error) }
    }

    private var sourceNode: AVAudioSourceNode?
}
