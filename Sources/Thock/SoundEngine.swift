import AVFoundation

/// Plays synthesized switch sounds through a pool of panned voices.
/// `playKey` / `playMouse` are called from the event-tap thread.
final class SoundEngine {
    struct Config {
        var enabled = true
        var volume: Float = 0.6
        var spatial = true
        var keyRelease = true
        var mouse = false
        var duck: Float = 1  // 1 = normal, <1 while a call is using the mic
    }

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: Synth.sampleRate, channels: 1)!
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private let lock = NSLock()
    private var bank: SoundBank?
    private var config = Config()
    private let genQueue = DispatchQueue(label: "thock.synth", qos: .userInitiated)
    private var genToken = 0

    init() {
        for _ in 0..<24 {
            let v = AVAudioPlayerNode()
            engine.attach(v)
            engine.connect(v, to: engine.mainMixerNode, format: format)
            voices.append(v)
        }
        // Output device changed (headphones plugged in, AirPods connected...): restart.
        NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            Log.info("Audio output changed (e.g. headphones); restarting audio")
            self?.start()
        }
        start()
    }

    func start() {
        do {
            if !engine.isRunning {
                engine.prepare()
                try engine.start()
            }
            voices.forEach { $0.play() }
        } catch {
            Log.info("Audio engine failed to start: \(error.localizedDescription)")
        }
    }

    func setConfig(_ c: Config) {
        lock.lock(); config = c; lock.unlock()
    }

    /// Re-synthesizes the sound bank off the main thread. Latest request wins.
    func load(_ profile: SwitchProfile, tone: Double, then done: (() -> Void)? = nil) {
        lock.lock(); genToken += 1; let token = genToken; lock.unlock()
        genQueue.async { [self] in
            let b = Synth.makeBank(profile, tone: tone, format: format)
            lock.lock()
            let current = token == genToken
            if current { bank = b }
            lock.unlock()
            if current, let done { DispatchQueue.main.async(execute: done) }
        }
    }

    func playKey(code: UInt16, down: Bool, force: Bool = false) {
        lock.lock(); let c = config; let b = bank; lock.unlock()
        guard let b else { return }
        if !force {
            guard c.enabled, c.duck > 0 else { return }
            if !down && !c.keyRelease { return }
        }
        let info = KeyLayout.info(code)
        guard let buf = b.buffer(for: info.category, release: !down, x: info.x) else { return }
        let pan = c.spatial ? Float((info.x - 0.5) * 1.6) : 0
        let duck = force ? 1 : c.duck
        trigger(buf, pan: pan, gain: c.volume * c.volume * duck * Float.random(in: 0.88...1))
    }

    func playMouse(down: Bool, x: Double) {
        lock.lock(); let c = config; let b = bank; lock.unlock()
        guard let b, c.enabled, c.mouse, c.duck > 0 else { return }
        guard let buf = (down ? b.mouseDown : b.mouseUp).randomElement() else { return }
        let pan = c.spatial ? Float((x - 0.5) * 1.6) : 0
        trigger(buf, pan: pan, gain: c.volume * c.volume * c.duck)
    }

    /// Types "hello world" so you can hear the current switch.
    func demo() {
        let keys: [UInt16] = [4, 14, 37, 37, 31, 49, 13, 31, 15, 37, 2, 36]
        var t = 0.0
        for code in keys {
            t += 0.1 + Double.random(in: 0...0.04)
            let at = t
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { self.playKey(code: code, down: true, force: true) }
            DispatchQueue.main.asyncAfter(deadline: .now() + at + 0.06) { self.playKey(code: code, down: false, force: true) }
        }
    }

    private func trigger(_ buf: AVAudioPCMBuffer, pan: Float, gain: Float) {
        guard engine.isRunning else { return }
        lock.lock()
        let v = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        lock.unlock()
        v.pan = pan
        v.volume = gain
        v.scheduleBuffer(buf, at: nil, options: .interrupts, completionHandler: nil)
        if !v.isPlaying { v.play() }
    }
}
