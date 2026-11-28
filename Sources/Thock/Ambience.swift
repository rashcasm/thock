import AVFoundation

enum AmbienceKind: String, CaseIterable {
    case off = "Off", rain = "Rain", ocean = "Ocean", fire = "Fire", brown = "Brown noise"
    var icon: String {
        switch self {
        case .off: return "speaker.slash"
        case .rain: return "cloud.rain"
        case .ocean: return "water.waves"
        case .fire: return "flame"
        case .brown: return "waveform"
        }
    }
}

/// Seamless, procedurally generated background loops (no recordings).
enum Ambience {
    static let seconds = 16.0

    static func render(_ kind: AmbienceKind, sampleRate sr: Double) -> AVAudioPCMBuffer? {
        guard kind != .off else { return nil }
        let n = Int(seconds * sr), fade = Int(sr), total = n + fade
        var L = [Float](repeating: 0, count: total)
        var R = [Float](repeating: 0, count: total)
        var rng = XorShift(seed: UInt64.random(in: 1...UInt64.max))

        switch kind {
        case .off: return nil
        case .brown:
            brown(&L, &rng); brown(&R, &rng)
        case .rain:
            for ch in 0..<2 {
                var x = [Float](repeating: 0, count: total)
                pink(&x, &rng)
                var lp = Biquad(.lowpass, f: 8000, q: 0.7), hp = Biquad(.highpass, f: 400, q: 0.7)
                for i in 0..<total { x[i] = hp.process(lp.process(x[i])) * 0.35 }
                if ch == 0 { L = x } else { R = x }
            }
            // Individual drops: tiny damped pings scattered across the stereo field.
            let drops = Int(seconds * 70)
            for _ in 0..<drops {
                let at = Int(rng.unit() * Double(total))
                let f = 1800 + rng.unit() * 4500
                let decay = (1.5 + rng.unit() * 3.5) / 1000 * sr
                let amp = Float(pow(rng.unit(), 2) * 0.5)
                let pan = Float(rng.unit())
                let len = min(total - at, Int(decay * 6))
                let w = 2 * Double.pi * f / sr
                for i in 0..<len {
                    let s = amp * Float(exp(-Double(i) / decay) * sin(w * Double(i)))
                    L[at + i] += s * (1 - pan)
                    R[at + i] += s * pan
                }
            }
        case .ocean:
            // Surf: noise whose loudness and brightness swell with each wave (2 waves per loop).
            let period = seconds / 2
            for ch in 0..<2 {
                var x = [Float](repeating: 0, count: total)
                pink(&x, &rng)
                var y: Float = 0
                let offset = ch == 0 ? 0.0 : 0.45
                for i in 0..<total {
                    let t = Double(i) / sr + offset
                    let s = sin(Double.pi * t / period)
                    let env = 0.18 + 0.82 * pow(s * s, 1.6)
                    let fc = 250 + 2600 * env
                    let a = Float(1 - exp(-2 * Double.pi * fc / sr))
                    y += a * (x[i] - y)
                    x[i] = y * Float(env)
                }
                if ch == 0 { L = x } else { R = x }
            }
        case .fire:
            // Low rumble + soft hiss + crackles.
            for ch in 0..<2 {
                var x = [Float](repeating: 0, count: total)
                brown(&x, &rng)
                var hiss = [Float](repeating: 0, count: total)
                pink(&hiss, &rng)
                var lp = Biquad(.lowpass, f: 320, q: 0.7), hp = Biquad(.highpass, f: 2500, q: 0.7)
                for i in 0..<total { x[i] = lp.process(x[i]) * 1.4 + hp.process(hiss[i]) * 0.04 }
                if ch == 0 { L = x } else { R = x }
            }
            let bursts = Int(seconds * 9)
            for _ in 0..<bursts {
                let start = Int(rng.unit() * Double(total))
                let clicks = 1 + Int(rng.unit() * 6)
                let pan = Float(rng.unit())
                for _ in 0..<clicks {
                    let at = start + Int(rng.unit() * 0.04 * sr)
                    guard at < total else { continue }
                    let decay = (0.3 + rng.unit() * 1.7) / 1000 * sr
                    let amp = Float(0.15 + pow(rng.unit(), 3) * 0.9)
                    var bp = Biquad(.bandpass, f: 1200 + rng.unit() * 4000, q: 1.2)
                    let len = min(total - at, Int(decay * 8) + 64)
                    for i in 0..<len {
                        let s = bp.process(Float(rng.signed()) * Float(exp(-Double(i) / decay))) * amp * 3
                        L[at + i] += s * (1 - pan * 0.8)
                        R[at + i] += s * (0.2 + pan * 0.8)
                    }
                }
            }
        }

        // Normalise, then crossfade the tail into the head so the loop has no seam.
        var peak: Float = 0
        for i in 0..<total { peak = max(peak, abs(L[i]), abs(R[i])) }
        guard peak > 0 else { return nil }
        let k = 0.5 / peak
        for i in 0..<fade {
            let t = Float(i) / Float(fade)
            L[i] = L[i] * t + L[n + i] * (1 - t)
            R[i] = R[i] * t + R[n + i] * (1 - t)
        }
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2),
              let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(n)) else { return nil }
        buf.frameLength = AVAudioFrameCount(n)
        let dl = buf.floatChannelData![0], dr = buf.floatChannelData![1]
        for i in 0..<n { dl[i] = L[i] * k; dr[i] = R[i] * k }
        return buf
    }

    private static func brown(_ x: inout [Float], _ rng: inout XorShift) {
        var b: Float = 0
        for i in x.indices {
            b = (b + Float(rng.signed()) * 0.02) * 0.998
            x[i] = b
        }
    }

    /// Paul Kellet's economy pink-noise filter.
    private static func pink(_ x: inout [Float], _ rng: inout XorShift) {
        var b0: Float = 0, b1: Float = 0, b2: Float = 0
        for i in x.indices {
            let w = Float(rng.signed())
            b0 = 0.99765 * b0 + w * 0.0990460
            b1 = 0.96300 * b1 + w * 0.2965164
            b2 = 0.57000 * b2 + w * 1.0526913
            x[i] = (b0 + b1 + b2 + w * 0.1848) * 0.2
        }
    }
}

/// Fast PRNG for generating long noise buffers.
struct XorShift {
    private var s: UInt64
    init(seed: UInt64) { s = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        s ^= s << 13; s ^= s >> 7; s ^= s << 17
        return s
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func signed() -> Double { unit() * 2 - 1 }
}
