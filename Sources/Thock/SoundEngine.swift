import AVFoundation

enum SpatialMode: String, CaseIterable {
    case off = "Off", smooth = "Smooth", zones = "L·C·R"
}

/// Plays synthesized switch sounds through a pool of panned voices, then a live tone EQ.
/// `playKey` / `playMouse` are called from the event-tap thread.
final class SoundEngine {
    struct Config {
        var enabled = true
        var volume: Float = 0.6
        var spatial: SpatialMode = .zones
        var keyRelease = true
        var mouse = false
        var humanize = true
        var rhythm = true
        var duck: Float = 1  // 1 = normal, <1 while a call is using the mic
    }

    private let engine = AVAudioEngine()
    /// Key voices mix here, then go through the tone EQ. Ambience joins after the EQ.
    private let keyMixer = AVAudioMixerNode()
    private let ambience = AVAudioPlayerNode()
    private var ambienceBuffer: AVAudioPCMBuffer?
    private var ambienceKind: AmbienceKind = .off
    private let ambienceQueue = DispatchQueue(label: "thock.ambience", qos: .utility)
    private let stereo = AVAudioFormat(standardFormatWithSampleRate: Synth.sampleRate, channels: 2)!
    /// Bands: 0 = low shelf (body), 1 = high shelf (bite), 2 = low-pass (open ↔ felt).
    private let eq = AVAudioUnitEQ(numberOfBands: 3)
    private let format = AVAudioFormat(standardFormatWithSampleRate: Synth.sampleRate, channels: 1)!
    /// Voices grouped by a FIXED speaker position. The mixer smooths pan/volume changes over a few ms,
    /// which smeared each click's attack toward the previous position, so pan is set once at startup
    /// and every key goes to a voice already sitting where that key is.
    private static let panPositions: [Float] = [-1, -0.75, -0.5, -0.25, 0, 0.25, 0.5, 0.75, 1]
    private static let voicesPerPosition = 6
    private var voices: [[AVAudioPlayerNode]] = []
    private var nextVoice = [Int](repeating: 0, count: SoundEngine.panPositions.count)
    private let lock = NSLock()
    private var bank: SoundBank?
    private var config = Config()
    private let genQueue = DispatchQueue(label: "thock.synth", qos: .userInitiated)
    private var genToken = 0
    private var lastDown: CFAbsoluteTime = 0
    private var rhythmGain: Float = 1

    init() {
        engine.attach(keyMixer)
        for _ in Self.panPositions {
            var group: [AVAudioPlayerNode] = []
            for _ in 0..<Self.voicesPerPosition {
                let v = AVAudioPlayerNode()
                engine.attach(v)
                engine.connect(v, to: keyMixer, format: format)
                group.append(v)
            }
            voices.append(group)
        }
        let low = eq.bands[0], high = eq.bands[1], lp = eq.bands[2]
        low.filterType = .lowShelf; low.frequency = 250; low.gain = 0; low.bypass = false
        high.filterType = .highShelf; high.frequency = 2800; high.gain = 0; high.bypass = false
        lp.filterType = .lowPass; lp.frequency = 18000; lp.bandwidth = 0.5; lp.bypass = false
        engine.attach(eq)
        engine.attach(ambience)
        ambience.volume = 0
        wire()

        // Output device changed (headphones plugged in, AirPods connected...): rewire and restart.
        NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            self?.wire()
            self?.start()
        }
        start()
    }

    /// voices → keyMixer → tone EQ → mainMixer → output, with ambience → mainMixer.
    private func wire() {
        engine.connect(keyMixer, to: eq, format: stereo)
        engine.connect(eq, to: engine.mainMixerNode, format: stereo)
        engine.connect(ambience, to: engine.mainMixerNode, format: stereo)
        var hw = engine.outputNode.outputFormat(forBus: 0)
        if hw.channelCount == 0 || hw.sampleRate == 0 { hw = engine.outputNode.inputFormat(forBus: 0) }
        if hw.channelCount > 0 && hw.sampleRate > 0 {
            engine.connect(engine.mainMixerNode, to: engine.outputNode, format: hw)
        }
    }

    func start() {
        do {
            if !engine.isRunning {
                engine.prepare()
                try engine.start()
            }
            applyPositions()
            voices.joined().forEach { $0.play() }
            if let b = ambienceBuffer { loopAmbience(b) }
        } catch {
            NSLog("Thock: audio engine failed to start: \(error)")
        }
    }

    /// (Re)apply each voice's fixed speaker position. Must run after the graph is wired and started:
    /// rewiring the mixer's output resets its input-bus pan settings.
    private func applyPositions() {
        for (group, pos) in zip(voices, Self.panPositions) {
            for v in group {
                v.pan = pos
                v.volume = 1
            }
        }
    }

    /// Switches the background loop. Generated off the main thread; call from main.
    func setAmbience(_ kind: AmbienceKind) {
        guard kind != ambienceKind else { return }
        ambienceKind = kind
        guard kind != .off else {
            ambienceBuffer = nil
            ambience.stop()
            return
        }
        ambienceQueue.async { [self] in
            let b = Ambience.render(kind, sampleRate: Synth.sampleRate)
            DispatchQueue.main.async { [self] in
                guard ambienceKind == kind, let b else { return }
                ambienceBuffer = b
                loopAmbience(b)
            }
        }
    }

    func setAmbienceGain(_ g: Float) { ambience.volume = g }

    private func loopAmbience(_ b: AVAudioPCMBuffer) {
        guard engine.isRunning else { return }
        ambience.stop()
        ambience.scheduleBuffer(b, at: nil, options: .loops, completionHandler: nil)
        ambience.play()
    }

    func setConfig(_ c: Config) {
        lock.lock(); config = c; lock.unlock()
    }

    /// Real-time tone shaping. x: -1 thock (body) … +1 clack (bite). y: -1 felt … +1 open.
    func setTone(x: Double, y: Double) {
        let low = eq.bands[0], high = eq.bands[1], lp = eq.bands[2]
        let lowGain = Float(x < 0 ? -x * 8 : -x * 4)
        let highGain = Float(x > 0 ? x * 7 : x * 5) + Float(max(0, y) * 3)
        low.gain = lowGain
        high.gain = highGain
        lp.frequency = Float(y >= 0 ? 18000 : 18000 * pow(2, y * 3))  // y = -1 → ~2.2 kHz
        eq.globalGain = -max(0, max(lowGain, highGain)) * 0.6  // keep boosts from clipping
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
        lock.lock()
        let c = config
        let b = bank
        if down && !force {
            // Fast bursts land harder, slow typing plays softer.
            let now = CFAbsoluteTimeGetCurrent()
            let dt = now - lastDown
            lastDown = now
            let t = Float(min(max((dt - 0.08) / 0.37, 0), 1))
            rhythmGain += ((1.12 - 0.30 * t) - rhythmGain) * 0.5
        }
        let rg: Float = c.rhythm && !force ? rhythmGain : 1
        lock.unlock()

        guard let b else { return }
        if !force {
            guard c.enabled, c.duck > 0 else { return }
            if !down && !c.keyRelease { return }
        }
        let info = KeyLayout.info(code)
        guard let buf = b.buffer(for: info.category, release: !down, x: info.x) else { return }
        var rate = 1.0
        if !b.pitched {  // melodic voices stay in tune
            rate = KeyLayout.pitch(code)
            if c.humanize { rate *= Double.random(in: 0.985...1.015) }
        }
        let g: Float = c.humanize ? Float.random(in: 0.85...1) : 0.93
        let duck = force ? 1 : c.duck
        let gain = c.volume * c.volume * duck * rg * g * b.level
        trigger(Self.render(buf, rate: rate, gain: gain), pan: Self.pan(x: info.x, mode: c.spatial))
    }

    func playMouse(down: Bool, x: Double) {
        lock.lock(); let c = config; let b = bank; lock.unlock()
        guard let b, c.enabled, c.mouse, c.duck > 0 else { return }
        guard let buf = (down ? b.mouseDown : b.mouseUp).randomElement() else { return }
        trigger(Self.render(buf, rate: 1, gain: c.volume * c.volume * c.duck),
                pan: Self.pan(x: x, mode: c.spatial == .off ? .off : .smooth))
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

    /// Where a key sits between the speakers. Zones: left keys hard left, middle keys centre, right keys hard right.
    static func pan(x: Double, mode: SpatialMode) -> Float {
        switch mode {
        case .off: return 0
        case .smooth: return Float(max(-1, min(1, (x - 0.5) * 2.2)))
        case .zones: return x < 0.36 ? -1 : (x > 0.64 ? 1 : 0)
        }
    }

    /// Copies `src` with `gain` baked in, resampled by `rate` (> 1 = higher and shorter, like a smaller key).
    /// Gain goes into the samples rather than the voice's volume, which would also be smoothed.
    private static func render(_ src: AVAudioPCMBuffer, rate: Double, gain: Float) -> AVAudioPCMBuffer {
        guard let s = src.floatChannelData?[0] else { return src }
        let n = Int(src.frameLength)
        guard n > 1 else { return src }
        let outN = max(1, Int(Double(n) / rate))
        guard let dst = AVAudioPCMBuffer(pcmFormat: src.format, frameCapacity: AVAudioFrameCount(outN)),
              let d = dst.floatChannelData?[0] else { return src }
        dst.frameLength = AVAudioFrameCount(outN)
        for i in 0..<outN {
            let p = Double(i) * rate
            let j = min(Int(p), n - 1)
            let k = min(j + 1, n - 1)
            let f = Float(p - Double(j))
            d[i] = (s[j] + (s[k] - s[j]) * f) * gain
        }
        return dst
    }

    private func trigger(_ buf: AVAudioPCMBuffer, pan: Float) {
        guard engine.isRunning else { return }
        let last = Self.panPositions.count - 1
        let bucket = max(0, min(last, Int(((pan + 1) / 2 * Float(last)).rounded())))
        lock.lock()
        let v = voices[bucket][nextVoice[bucket]]
        nextVoice[bucket] = (nextVoice[bucket] + 1) % Self.voicesPerPosition
        lock.unlock()
        v.scheduleBuffer(buf, at: nil, options: .interrupts, completionHandler: nil)
        if !v.isPlaying { v.play() }
    }
}
