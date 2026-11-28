import AVFoundation

// MARK: - Switch profiles

enum Family: String, CaseIterable {
    case linear = "Linear", tactile = "Tactile", clicky = "Clicky", quiet = "Quiet", playful = "Playful", custom = "Custom"
}

/// A damped sine: one resonance of the keycap / plate / case.
struct Mode {
    var f: Double      // Hz
    var decay: Double  // ms (time constant)
    var amp: Double
}

struct MechParams {
    var modes: [Mode]               // bottom-out body resonances
    var transientFreq: Double       // centre of the noisy impact
    var transientQ = 0.8
    var transientDecay = 1.2        // ms
    var transientAmp = 1.0
    var thud: Mode? = nil           // low thump of the case
    var click = 0.0                 // click-jacket strength (clicky switches)
    var clickFreq = 4500.0
    var bump = 0.0                  // tactile bump strength
    var preDelay = 0.0              // ms from click/bump to bottom-out
    var spring: Mode? = nil         // ringing spring (buckling spring)
    var rattle = 0.25               // stabiliser rattle on big keys
    var releaseGain = 0.4
    var releasePitch = 1.2
    var lowpass = 9000.0
    var bell = false                // ding on return
}

enum Voice {
    case mech(MechParams), bubble, marimba, retro, chime, wood, drip
    case custom(URL)  // the user's own sound pack folder
}

struct SwitchProfile: Identifiable {
    let id: String
    let name: String
    let blurb: String
    let family: Family
    let voice: Voice

    var pitched: Bool {
        switch voice {
        case .marimba, .retro, .chime, .wood: return true
        default: return false
        }
    }

    static func byID(_ id: String) -> SwitchProfile {
        all.first { $0.id == id } ?? builtIn[0]
    }

    /// Built-in switches plus the user's imported packs.
    static var all: [SwitchProfile] { builtIn + CustomPacks.profiles }

    static let builtIn: [SwitchProfile] = [
        SwitchProfile(id: "thock", name: "Thock", blurb: "deep, lubed", family: .linear, voice: .mech(MechParams(
            modes: [Mode(f: 210, decay: 18, amp: 1), Mode(f: 470, decay: 12, amp: 0.6),
                    Mode(f: 1050, decay: 6, amp: 0.3), Mode(f: 2300, decay: 3, amp: 0.12)],
            transientFreq: 1800, transientDecay: 1.5, transientAmp: 0.7,
            thud: Mode(f: 105, decay: 24, amp: 0.7),
            rattle: 0.15, releaseGain: 0.32, releasePitch: 1.3, lowpass: 5000))),
        SwitchProfile(id: "silk", name: "Silk", blurb: "creamy", family: .linear, voice: .mech(MechParams(
            modes: [Mode(f: 340, decay: 14, amp: 1), Mode(f: 760, decay: 9, amp: 0.6),
                    Mode(f: 1500, decay: 5, amp: 0.35), Mode(f: 3100, decay: 2.5, amp: 0.15)],
            transientFreq: 2500, transientDecay: 1.2, transientAmp: 0.8,
            thud: Mode(f: 140, decay: 18, amp: 0.4), lowpass: 7000))),
        SwitchProfile(id: "marble", name: "Marble", blurb: "bright clack", family: .linear, voice: .mech(MechParams(
            modes: [Mode(f: 900, decay: 8, amp: 1), Mode(f: 1900, decay: 6, amp: 0.7),
                    Mode(f: 3600, decay: 4, amp: 0.45), Mode(f: 5200, decay: 2, amp: 0.2)],
            transientFreq: 4500, transientQ: 0.7, transientDecay: 0.8, transientAmp: 1.1,
            thud: Mode(f: 180, decay: 10, amp: 0.2), releaseGain: 0.55, lowpass: 12000))),
        SwitchProfile(id: "pebble", name: "Pebble", blurb: "muted bump", family: .tactile, voice: .mech(MechParams(
            modes: [Mode(f: 300, decay: 12, amp: 1), Mode(f: 680, decay: 8, amp: 0.6), Mode(f: 1400, decay: 4, amp: 0.3)],
            transientFreq: 2000, transientDecay: 1.3, transientAmp: 0.8,
            thud: Mode(f: 130, decay: 16, amp: 0.45),
            bump: 0.35, preDelay: 9, lowpass: 6000))),
        SwitchProfile(id: "cocoa", name: "Cocoa", blurb: "rounded bump", family: .tactile, voice: .mech(MechParams(
            modes: [Mode(f: 420, decay: 11, amp: 1), Mode(f: 980, decay: 7, amp: 0.55), Mode(f: 2100, decay: 3.5, amp: 0.3)],
            transientFreq: 2800, transientDecay: 1.0, transientAmp: 0.9,
            thud: Mode(f: 160, decay: 12, amp: 0.35),
            bump: 0.5, preDelay: 11, releaseGain: 0.45, lowpass: 8000))),
        SwitchProfile(id: "bluebird", name: "Bluebird", blurb: "crisp click", family: .clicky, voice: .mech(MechParams(
            modes: [Mode(f: 600, decay: 8, amp: 0.8), Mode(f: 1400, decay: 6, amp: 0.5), Mode(f: 2800, decay: 3, amp: 0.3)],
            transientFreq: 3500, transientAmp: 0.9,
            thud: Mode(f: 150, decay: 10, amp: 0.3),
            click: 1.0, clickFreq: 5200, preDelay: 7, releaseGain: 0.6, lowpass: 11000))),
        SwitchProfile(id: "spring", name: "Spring", blurb: "buckling spring", family: .clicky, voice: .mech(MechParams(
            modes: [Mode(f: 500, decay: 10, amp: 0.8), Mode(f: 1300, decay: 7, amp: 0.5)],
            transientFreq: 3000, transientAmp: 0.9,
            thud: Mode(f: 140, decay: 14, amp: 0.4),
            click: 0.9, clickFreq: 3800, preDelay: 4,
            spring: Mode(f: 2400, decay: 40, amp: 0.18),
            rattle: 0.35, releaseGain: 0.55, lowpass: 10000))),
        SwitchProfile(id: "typewriter", name: "Typewriter", blurb: "bell on return", family: .clicky, voice: .mech(MechParams(
            modes: [Mode(f: 180, decay: 30, amp: 0.8), Mode(f: 420, decay: 20, amp: 0.6),
                    Mode(f: 1200, decay: 10, amp: 0.5), Mode(f: 2600, decay: 6, amp: 0.4)],
            transientFreq: 2800, transientQ: 0.6, transientDecay: 2, transientAmp: 1.2,
            thud: Mode(f: 90, decay: 35, amp: 0.8),
            click: 0.8, clickFreq: 3000, preDelay: 12,
            rattle: 0.6, releaseGain: 0.3, lowpass: 9000, bell: true))),
        SwitchProfile(id: "laptop", name: "Scissor", blurb: "laptop-quiet", family: .quiet, voice: .mech(MechParams(
            modes: [Mode(f: 1200, decay: 4, amp: 0.8), Mode(f: 2600, decay: 3, amp: 0.5)],
            transientFreq: 3800, transientQ: 1, transientDecay: 0.6, transientAmp: 1,
            rattle: 0.1, releaseGain: 0.3, lowpass: 9000))),
        SwitchProfile(id: "felt", name: "Felt", blurb: "soft & dampened", family: .quiet, voice: .mech(MechParams(
            modes: [Mode(f: 260, decay: 9, amp: 1), Mode(f: 620, decay: 5, amp: 0.4)],
            transientFreq: 1200, transientDecay: 1.5, transientAmp: 0.5,
            thud: Mode(f: 120, decay: 12, amp: 0.5),
            rattle: 0.05, releaseGain: 0.2, releasePitch: 1.4, lowpass: 2800))),
        SwitchProfile(id: "ink", name: "Ink", blurb: "dark & dense", family: .linear, voice: .mech(MechParams(
            modes: [Mode(f: 240, decay: 14, amp: 1), Mode(f: 520, decay: 9, amp: 0.55),
                    Mode(f: 1150, decay: 5, amp: 0.25), Mode(f: 2400, decay: 2.5, amp: 0.1)],
            transientFreq: 1500, transientDecay: 1.4, transientAmp: 0.6,
            thud: Mode(f: 95, decay: 20, amp: 0.8),
            rattle: 0.12, releaseGain: 0.28, releasePitch: 1.35, lowpass: 4200))),
        SwitchProfile(id: "glass", name: "Glass", blurb: "ceramic ring", family: .linear, voice: .mech(MechParams(
            modes: [Mode(f: 1300, decay: 10, amp: 1), Mode(f: 2900, decay: 7, amp: 0.6),
                    Mode(f: 4700, decay: 5, amp: 0.4), Mode(f: 6800, decay: 3, amp: 0.2)],
            transientFreq: 5500, transientQ: 0.7, transientDecay: 0.7, transientAmp: 1.2,
            thud: Mode(f: 200, decay: 8, amp: 0.15), releaseGain: 0.5, lowpass: 14000))),
        SwitchProfile(id: "oak", name: "Oak", blurb: "hollow wood", family: .tactile, voice: .mech(MechParams(
            modes: [Mode(f: 380, decay: 22, amp: 1), Mode(f: 820, decay: 14, amp: 0.7), Mode(f: 1650, decay: 7, amp: 0.35)],
            transientFreq: 1600, transientDecay: 1.8, transientAmp: 0.7,
            thud: Mode(f: 120, decay: 20, amp: 0.6),
            bump: 0.3, preDelay: 8, lowpass: 6500))),
        SwitchProfile(id: "thunder", name: "Thunder", blurb: "loud click bar", family: .clicky, voice: .mech(MechParams(
            modes: [Mode(f: 700, decay: 9, amp: 0.9), Mode(f: 1600, decay: 6, amp: 0.6), Mode(f: 3200, decay: 3, amp: 0.35)],
            transientFreq: 3800, transientAmp: 1.1,
            thud: Mode(f: 160, decay: 12, amp: 0.4),
            click: 1.3, clickFreq: 4200, preDelay: 5, releaseGain: 0.8, lowpass: 12000))),
        SwitchProfile(id: "cloud", name: "Cloud", blurb: "dome thup", family: .quiet, voice: .mech(MechParams(
            modes: [Mode(f: 220, decay: 10, amp: 1), Mode(f: 480, decay: 6, amp: 0.5)],
            transientFreq: 900, transientDecay: 2, transientAmp: 0.4,
            thud: Mode(f: 110, decay: 15, amp: 0.7),
            rattle: 0.05, releaseGain: 0.35, releasePitch: 1.5, lowpass: 3200))),
        SwitchProfile(id: "butter", name: "Butter", blurb: "lubed, low & round", family: .linear, voice: .mech(MechParams(
            modes: [Mode(f: 190, decay: 18, amp: 1), Mode(f: 430, decay: 12, amp: 0.55),
                    Mode(f: 950, decay: 6, amp: 0.25), Mode(f: 2000, decay: 3, amp: 0.1)],
            transientFreq: 1300, transientDecay: 1.6, transientAmp: 0.5,
            thud: Mode(f: 90, decay: 26, amp: 0.85),
            rattle: 0.1, releaseGain: 0.25, releasePitch: 1.3, lowpass: 3800))),
        SwitchProfile(id: "slate", name: "Slate", blurb: "dry & dense", family: .linear, voice: .mech(MechParams(
            modes: [Mode(f: 520, decay: 9, amp: 1), Mode(f: 1150, decay: 6, amp: 0.6), Mode(f: 2500, decay: 3.5, amp: 0.3)],
            transientFreq: 2600, transientDecay: 0.9, transientAmp: 0.9,
            thud: Mode(f: 150, decay: 9, amp: 0.35), releaseGain: 0.4, lowpass: 8000))),
        SwitchProfile(id: "nylon", name: "Nylon", blurb: "poppy plastic", family: .linear, voice: .mech(MechParams(
            modes: [Mode(f: 700, decay: 7, amp: 1), Mode(f: 1600, decay: 5, amp: 0.7), Mode(f: 3300, decay: 3, amp: 0.4)],
            transientFreq: 3800, transientQ: 0.9, transientDecay: 0.8, transientAmp: 1.0,
            thud: Mode(f: 170, decay: 8, amp: 0.25), releaseGain: 0.6, releasePitch: 1.15, lowpass: 11000))),
        SwitchProfile(id: "ridge", name: "Ridge", blurb: "sharp bump", family: .tactile, voice: .mech(MechParams(
            modes: [Mode(f: 450, decay: 10, amp: 1), Mode(f: 1050, decay: 7, amp: 0.6), Mode(f: 2300, decay: 3.5, amp: 0.3)],
            transientFreq: 2900, transientAmp: 0.9,
            thud: Mode(f: 150, decay: 12, amp: 0.35),
            bump: 0.7, preDelay: 7, releaseGain: 0.45, lowpass: 8500))),
        SwitchProfile(id: "clay", name: "Clay", blurb: "heavy & sandy", family: .tactile, voice: .mech(MechParams(
            modes: [Mode(f: 260, decay: 15, amp: 1), Mode(f: 600, decay: 10, amp: 0.6), Mode(f: 1300, decay: 5, amp: 0.3)],
            transientFreq: 1700, transientDecay: 1.6, transientAmp: 0.7,
            thud: Mode(f: 110, decay: 18, amp: 0.6),
            bump: 0.55, preDelay: 13, rattle: 0.3, releaseGain: 0.35, lowpass: 5500))),
        SwitchProfile(id: "bamboo", name: "Bamboo", blurb: "bright wood", family: .tactile, voice: .mech(MechParams(
            modes: [Mode(f: 650, decay: 16, amp: 1), Mode(f: 1450, decay: 10, amp: 0.6), Mode(f: 2900, decay: 5, amp: 0.3)],
            transientFreq: 2400, transientDecay: 1.2, transientAmp: 0.8,
            thud: Mode(f: 160, decay: 12, amp: 0.35),
            bump: 0.25, preDelay: 6, releaseGain: 0.5, lowpass: 9000))),
        SwitchProfile(id: "tick", name: "Tick", blurb: "thin & crisp", family: .clicky, voice: .mech(MechParams(
            modes: [Mode(f: 900, decay: 6, amp: 0.7), Mode(f: 2100, decay: 4, amp: 0.5)],
            transientFreq: 4500, transientAmp: 0.8,
            thud: Mode(f: 180, decay: 7, amp: 0.2),
            click: 0.8, clickFreq: 6000, preDelay: 4, releaseGain: 0.55, lowpass: 13000))),
        SwitchProfile(id: "mainframe", name: "Mainframe", blurb: "1970s beam spring", family: .clicky, voice: .mech(MechParams(
            modes: [Mode(f: 420, decay: 14, amp: 0.8), Mode(f: 1000, decay: 9, amp: 0.5), Mode(f: 2200, decay: 5, amp: 0.3)],
            transientFreq: 2600, transientAmp: 1.0,
            thud: Mode(f: 110, decay: 22, amp: 0.6),
            click: 1.0, clickFreq: 3400, preDelay: 3,
            spring: Mode(f: 1800, decay: 60, amp: 0.22),
            rattle: 0.4, releaseGain: 0.7, lowpass: 9500))),
        SwitchProfile(id: "steel", name: "Steel", blurb: "click on metal", family: .clicky, voice: .mech(MechParams(
            modes: [Mode(f: 1100, decay: 12, amp: 0.8), Mode(f: 2600, decay: 9, amp: 0.5), Mode(f: 5100, decay: 6, amp: 0.3)],
            transientFreq: 4200, transientAmp: 1.0,
            thud: Mode(f: 200, decay: 8, amp: 0.2),
            click: 1.0, clickFreq: 4800, preDelay: 6, releaseGain: 0.6, lowpass: 13000))),
        SwitchProfile(id: "foam", name: "Foam", blurb: "gasket hush", family: .quiet, voice: .mech(MechParams(
            modes: [Mode(f: 300, decay: 7, amp: 1), Mode(f: 650, decay: 4, amp: 0.35)],
            transientFreq: 1000, transientDecay: 1.2, transientAmp: 0.35,
            thud: Mode(f: 120, decay: 10, amp: 0.5),
            rattle: 0.03, releaseGain: 0.15, lowpass: 2400))),
        SwitchProfile(id: "whisper", name: "Whisper", blurb: "silent switch", family: .quiet, voice: .mech(MechParams(
            modes: [Mode(f: 400, decay: 5, amp: 1), Mode(f: 900, decay: 3, amp: 0.3)],
            transientFreq: 1400, transientDecay: 0.9, transientAmp: 0.3,
            thud: Mode(f: 130, decay: 7, amp: 0.4),
            rattle: 0.02, releaseGain: 0.1, lowpass: 2000))),
        SwitchProfile(id: "bubble", name: "Bubble", blurb: "pop pop", family: .playful, voice: .bubble),
        SwitchProfile(id: "marimba", name: "Marimba", blurb: "keys play notes", family: .playful, voice: .marimba),
        SwitchProfile(id: "retro", name: "Retro", blurb: "8-bit blips", family: .playful, voice: .retro),
        SwitchProfile(id: "chime", name: "Chime", blurb: "bell tines", family: .playful, voice: .chime),
        SwitchProfile(id: "woodblock", name: "Woodblock", blurb: "hollow knocks", family: .playful, voice: .wood),
        SwitchProfile(id: "drip", name: "Drip", blurb: "water drops", family: .playful, voice: .drip),
    ]
}

// MARK: - Sound bank

final class SoundBank {
    let pitched: Bool
    /// Overall loudness of this switch (quiet switches really are quieter).
    var level: Float = 1
    let press: [KeyCategory: [AVAudioPCMBuffer]]
    let release: [KeyCategory: [AVAudioPCMBuffer]]
    let mouseDown: [AVAudioPCMBuffer]
    let mouseUp: [AVAudioPCMBuffer]

    init(pitched: Bool, press: [KeyCategory: [AVAudioPCMBuffer]], release: [KeyCategory: [AVAudioPCMBuffer]],
         mouseDown: [AVAudioPCMBuffer], mouseUp: [AVAudioPCMBuffer]) {
        self.pitched = pitched
        self.press = press
        self.release = release
        self.mouseDown = mouseDown
        self.mouseUp = mouseUp
    }

    func buffer(for cat: KeyCategory, release isRelease: Bool, x: Double) -> AVAudioPCMBuffer? {
        guard let list = (isRelease ? release : press)[cat], !list.isEmpty else { return nil }
        if pitched && cat == .normal && !isRelease {
            let i = Int(x * Double(list.count))
            return list[max(0, min(list.count - 1, i))]
        }
        return list.randomElement()
    }
}

// MARK: - Synthesis

enum Synth {
    static let sampleRate = 48000.0

    static func makeBank(_ p: SwitchProfile, tone: Double, format: AVAudioFormat) -> SoundBank {
        if case .custom(let dir) = p.voice {
            return CustomPacks.loadBank(dir, format: format) ?? makeBank(SwitchProfile.builtIn[0], tone: tone, format: format)
        }
        let bank = makeSynthBank(p, tone: tone, format: format)
        bank.level = p.family == .quiet ? 0.5 : 1
        return bank
    }

    private static func makeSynthBank(_ p: SwitchProfile, tone: Double, format: AVAudioFormat) -> SoundBank {
        var press: [KeyCategory: [AVAudioPCMBuffer]] = [:]
        var release: [KeyCategory: [AVAudioPCMBuffer]] = [:]
        for cat in KeyCategory.allCases {
            if p.pitched && cat == .normal {
                press[cat] = (0..<10).map { pcm(render(p, cat: cat, release: false, note: $0, tone: tone), format) }
            } else {
                press[cat] = (0..<8).map { _ in pcm(render(p, cat: cat, release: false, note: 0, tone: tone), format) }
            }
            release[cat] = (0..<6).map { _ in pcm(render(p, cat: cat, release: true, note: 0, tone: tone), format) }
        }
        return SoundBank(
            pitched: p.pitched, press: press, release: release,
            mouseDown: (0..<3).map { _ in pcm(renderMouse(release: false, tone: tone), format) },
            mouseUp: (0..<3).map { _ in pcm(renderMouse(release: true, tone: tone), format) })
    }

    // MARK: Renderers

    private static func render(_ p: SwitchProfile, cat: KeyCategory, release: Bool, note: Int, tone: Double) -> [Float] {
        switch p.voice {
        case .mech(let m): return renderMech(m, cat: cat, release: release, tone: tone)
        case .bubble: return renderBubble(cat: cat, release: release, tone: tone)
        case .marimba: return renderMarimba(cat: cat, release: release, note: note, tone: tone)
        case .retro: return renderRetro(cat: cat, release: release, note: note, tone: tone)
        case .chime: return renderChime(cat: cat, release: release, note: note, tone: tone)
        case .wood: return renderWood(cat: cat, release: release, note: note, tone: tone)
        case .drip: return renderDrip(cat: cat, release: release, tone: tone)
        case .custom: return [0]  // loaded from files in makeBank
        }
    }

    private static func renderMech(_ p: MechParams, cat: KeyCategory, release: Bool, tone: Double) -> [Float] {
        let ringsLong = p.bell && cat == .enter && !release
        var out = [Float](repeating: 0, count: ms(ringsLong ? 1600 : 350))
        let toneMul = pow(2, tone * 0.6)
        var fMul = toneMul * jit(0.035)
        var dMul = 1.0
        var gain = 1.0
        switch cat {
        case .normal: break
        case .big, .enter: fMul *= 0.8; dMul = 1.35; gain = 1.05
        case .space: fMul *= 0.68; dMul = 1.6; gain = 1.1
        }

        func impact(at t0: Int, thud: Bool) {
            addNoise(&out, at: t0, decay: p.transientDecay * dMul, amp: p.transientAmp * 3,
                     filter: Biquad(.bandpass, f: p.transientFreq * fMul, q: p.transientQ))
            for m in p.modes {
                addMode(&out, at: t0, f: m.f * fMul * jit(0.02), decay: m.decay * dMul, amp: m.amp * jit(0.1))
            }
            if thud, let t = p.thud {
                addMode(&out, at: t0, f: t.f * fMul, decay: t.decay * dMul, amp: t.amp)
            }
        }

        if release {
            fMul *= p.releasePitch
            dMul *= 0.7
            var t0 = 0
            if p.click > 0 {
                addClick(&out, at: 0, freq: p.clickFreq * toneMul * 1.1 * jit(0.05), amp: p.click * 0.6)
                t0 = ms(3)
            }
            impact(at: t0, thud: false)
            if let s = p.spring { addMode(&out, at: t0, f: s.f * toneMul * jit(0.03), decay: s.decay, amp: s.amp * 1.2) }
            gain *= p.releaseGain
        } else {
            var t0 = 0
            if p.click > 0 {
                addClick(&out, at: 0, freq: p.clickFreq * toneMul * jit(0.05), amp: p.click)
                t0 = ms(p.preDelay * jit(0.15))
            } else if p.bump > 0 {
                addNoise(&out, at: 0, decay: 3, amp: p.bump * 2, filter: Biquad(.lowpass, f: 1200 * toneMul, q: 0.7))
                addMode(&out, at: 0, f: 250 * fMul, decay: 5, amp: p.bump * 0.5)
                t0 = ms(p.preDelay * jit(0.15))
            }
            impact(at: t0, thud: true)
            if let s = p.spring { addMode(&out, at: t0, f: s.f * toneMul * jit(0.03), decay: s.decay * dMul, amp: s.amp) }
            if cat != .normal && p.rattle > 0 {
                for _ in 0..<3 {
                    addNoise(&out, at: t0 + ms(Double.random(in: 3...14)), decay: 0.6,
                             amp: p.rattle * Double.random(in: 0.6...1.4) * 3,
                             filter: Biquad(.bandpass, f: 3500 * toneMul, q: 1.5))
                }
            }
            if ringsLong {
                let b = 2093 * toneMul
                addMode(&out, at: t0 + ms(40), f: b, decay: 450, amp: 0.35)
                addMode(&out, at: t0 + ms(40), f: b * 2.76, decay: 150, amp: 0.12)
            }
        }
        return finish(out, gain: gain, lowpass: p.lowpass * pow(2, tone))
    }

    private static func renderBubble(cat: KeyCategory, release: Bool, tone: Double) -> [Float] {
        var out = [Float](repeating: 0, count: ms(200))
        let catMul: Double = [.normal: 1, .big: 0.8, .enter: 0.75, .space: 0.6][cat] ?? 1
        let base = Double.random(in: 480...760) * pow(2, tone * 0.6) * catMul
        if release {
            addSweep(&out, at: 0, from: base * 1.6, to: base * 2.4, sweep: 8, decay: 18, amp: 1)
            return finish(out, gain: 0.35, lowpass: 8000)
        }
        addSweep(&out, at: 0, from: base, to: base * 1.9, sweep: 14, decay: 38, amp: 1)
        addNoise(&out, at: 0, decay: 0.4, amp: 1.2, filter: Biquad(.bandpass, f: 2500, q: 1))
        return finish(out, gain: 1, lowpass: 8000)
    }

    private static let pentatonic = [0, 2, 4, 7, 9]
    private static func noteFreq(_ i: Int) -> Double {
        523.25 * pow(2, Double(pentatonic[i % 5] + 12 * (i / 5)) / 12)
    }

    private static func renderMarimba(cat: KeyCategory, release: Bool, note: Int, tone: Double) -> [Float] {
        var out = [Float](repeating: 0, count: ms(release ? 100 : 1200))
        let toneMul = pow(2, tone * 0.5)
        if release {
            addNoise(&out, at: 0, decay: 0.8, amp: 0.8, filter: Biquad(.bandpass, f: 1800, q: 1))
            return finish(out, gain: 0.12, lowpass: 6000)
        }
        func bar(_ f: Double, at t: Int, amp: Double = 1) {
            addMode(&out, at: t, f: f, decay: 300, amp: amp)
            addMode(&out, at: t, f: f * 3.93, decay: 70, amp: 0.28 * amp)
            addMode(&out, at: t, f: f * 9.1, decay: 18, amp: 0.07 * amp)
            addNoise(&out, at: t, decay: 1.5, amp: 1.2 * amp, filter: Biquad(.lowpass, f: 2500, q: 0.7))
        }
        switch cat {
        case .normal: bar(noteFreq(note) * toneMul, at: 0)
        case .big: bar(392 * toneMul, at: 0)
        case .space: bar(261.63 * toneMul, at: 0)
        case .enter:
            for (k, mult) in [1.0, 1.26, 1.5, 2.0].enumerated() {
                bar(523.25 * mult * toneMul, at: ms(Double(k) * 45), amp: 0.8)
            }
        }
        return finish(out, gain: 1, lowpass: 9000)
    }

    private static func renderRetro(cat: KeyCategory, release: Bool, note: Int, tone: Double) -> [Float] {
        var out = [Float](repeating: 0, count: ms(release ? 60 : 400))
        let toneMul = pow(2, tone * 0.5)
        if release {
            addSweep(&out, at: 0, from: 1400 * toneMul, to: 1400 * toneMul, sweep: 1, decay: 6, amp: 1, square: true)
            return finish(out, gain: 0.15, lowpass: 5500)
        }
        func blip(_ f: Double, at t: Int) {
            addSweep(&out, at: t, from: f * 1.5, to: f, sweep: 8, decay: 45, amp: 1, square: true)
        }
        switch cat {
        case .normal: blip(noteFreq(note) * toneMul, at: 0)
        case .big: blip(392 * toneMul, at: 0)
        case .space: addSweep(&out, at: 0, from: 330 * toneMul, to: 160 * toneMul, sweep: 30, decay: 60, amp: 1, square: true)
        case .enter:
            for (k, mult) in [1.0, 1.26, 1.5, 2.0].enumerated() { blip(523.25 * mult * toneMul, at: ms(Double(k) * 40)) }
        }
        return finish(out, gain: 0.8, lowpass: 5500)
    }

    /// Bell-like tines: long, slightly inharmonic ring. Keys play a pentatonic scale left to right.
    private static func renderChime(cat: KeyCategory, release: Bool, note: Int, tone: Double) -> [Float] {
        var out = [Float](repeating: 0, count: ms(release ? 80 : 1500))
        let toneMul = pow(2, tone * 0.5)
        if release {
            addNoise(&out, at: 0, decay: 0.5, amp: 0.5, filter: Biquad(.bandpass, f: 4000, q: 1))
            return finish(out, gain: 0.08, lowpass: 9000)
        }
        func tine(_ f: Double, at t: Int, amp: Double = 1) {
            addMode(&out, at: t, f: f, decay: 480, amp: amp)
            addMode(&out, at: t, f: f * 2.76, decay: 150, amp: 0.3 * amp)
            addMode(&out, at: t, f: f * 5.4, decay: 50, amp: 0.1 * amp)
            addNoise(&out, at: t, decay: 0.5, amp: 0.5 * amp, filter: Biquad(.bandpass, f: 3500, q: 1))
        }
        switch cat {
        case .normal: tine(noteFreq(note) * toneMul, at: 0)
        case .big: tine(392 * toneMul, at: 0, amp: 0.8)
        case .space: tine(261.63 * toneMul, at: 0, amp: 0.8)
        case .enter:
            for (k, mult) in [1.0, 1.5, 2.0].enumerated() { tine(523.25 * mult * toneMul, at: ms(Double(k) * 70), amp: 0.7) }
        }
        return finish(out, gain: 0.9, lowpass: 11000)
    }

    /// Hollow wood block: short knock with a woody overtone. Pitched by key position.
    private static func renderWood(cat: KeyCategory, release: Bool, note: Int, tone: Double) -> [Float] {
        var out = [Float](repeating: 0, count: ms(release ? 60 : 300))
        let toneMul = pow(2, tone * 0.5)
        if release {
            addNoise(&out, at: 0, decay: 0.4, amp: 0.6, filter: Biquad(.bandpass, f: 2500, q: 1.2))
            return finish(out, gain: 0.12, lowpass: 7000)
        }
        func block(_ f: Double, amp: Double = 1) {
            addMode(&out, at: 0, f: f, decay: 38, amp: amp)
            addMode(&out, at: 0, f: f * 2.62, decay: 16, amp: 0.45 * amp)
            addMode(&out, at: 0, f: f * 4.3, decay: 7, amp: 0.2 * amp)
            addNoise(&out, at: 0, decay: 0.8, amp: 1.4 * amp, filter: Biquad(.bandpass, f: f * 3, q: 0.9))
        }
        switch cat {
        case .normal: block(noteFreq(note) * 0.75 * toneMul)
        case .big, .enter: block(330 * toneMul)
        case .space: block(220 * toneMul)
        }
        return finish(out, gain: 1, lowpass: 9000)
    }

    /// Water droplet: a fast upward sine glide.
    private static func renderDrip(cat: KeyCategory, release: Bool, tone: Double) -> [Float] {
        var out = [Float](repeating: 0, count: ms(150))
        let catMul: Double = [.normal: 1, .big: 0.8, .enter: 0.7, .space: 0.6][cat] ?? 1
        let base = Double.random(in: 850...1350) * pow(2, tone * 0.6) * catMul
        if release {
            addSweep(&out, at: 0, from: base * 1.8, to: base * 3, sweep: 4, decay: 10, amp: 1)
            return finish(out, gain: 0.25, lowpass: 9000)
        }
        addSweep(&out, at: 0, from: base, to: base * 2.6, sweep: 6, decay: 24, amp: 1)
        addNoise(&out, at: 0, decay: 0.3, amp: 0.6, filter: Biquad(.bandpass, f: 3000, q: 1))
        return finish(out, gain: 0.9, lowpass: 9000)
    }

    private static func renderMouse(release: Bool, tone: Double) -> [Float] {
        var out = [Float](repeating: 0, count: ms(60))
        let f = pow(2, tone * 0.5) * (release ? 1.15 : 1) * jit(0.04)
        addNoise(&out, at: 0, decay: 0.5, amp: 3, filter: Biquad(.bandpass, f: 5000 * f, q: 1))
        addMode(&out, at: 0, f: 3200 * f, decay: 1.8, amp: 1)
        addMode(&out, at: 0, f: 6100 * f, decay: 1.0, amp: 0.4)
        addMode(&out, at: 0, f: 1400 * f, decay: 3, amp: 0.3)
        return finish(out, gain: release ? 0.35 : 0.6, lowpass: 12000)
    }

    // MARK: Building blocks

    private static func ms(_ v: Double) -> Int { Int(v * sampleRate / 1000) }
    private static func jit(_ amount: Double) -> Double { 1 + Double.random(in: -amount...amount) }

    /// Damped sine with a very short attack so it doesn't pop.
    private static func addMode(_ out: inout [Float], at start: Int, f: Double, decay: Double, amp: Double) {
        guard start < out.count, f < sampleRate * 0.45 else { return }
        let len = min(out.count - start, ms(decay * 7))
        let w = 2 * Double.pi * f / sampleRate
        let phase = Double.random(in: 0..<(2 * .pi))
        let dk = exp(-1000 / (decay * sampleRate))
        let ak = exp(-1000 / (0.12 * sampleRate))
        var env = 1.0, att = 1.0
        for i in 0..<len {
            out[start + i] += Float(amp * (1 - att) * env * sin(w * Double(i) + phase))
            env *= dk
            att *= ak
        }
    }

    /// Exponentially decaying filtered noise burst.
    private static func addNoise(_ out: inout [Float], at start: Int, decay: Double, amp: Double, filter: Biquad) {
        guard start < out.count else { return }
        var flt = filter
        let len = min(out.count - start, ms(decay * 8) + 256)
        let dk = exp(-1000 / (decay * sampleRate))
        var env = 1.0
        for i in 0..<len {
            out[start + i] += Float(amp) * flt.process(Float(Double.random(in: -1...1) * env))
            env *= dk
        }
    }

    /// Click-jacket snap: a very short bright noise burst plus a tiny ping.
    private static func addClick(_ out: inout [Float], at start: Int, freq: Double, amp: Double) {
        addNoise(&out, at: start, decay: 0.7, amp: amp * 4, filter: Biquad(.bandpass, f: freq, q: 2))
        addMode(&out, at: start, f: freq, decay: 2.5, amp: amp * 0.5)
    }

    /// Tone gliding exponentially from one frequency to another.
    private static func addSweep(_ out: inout [Float], at start: Int, from f0: Double, to f1: Double,
                                 sweep: Double, decay: Double, amp: Double, square: Bool = false) {
        guard start < out.count else { return }
        let len = min(out.count - start, ms(decay * 7))
        let dk = exp(-1000 / (decay * sampleRate))
        let sk = exp(-1000 / (sweep * sampleRate))
        let ak = exp(-1000 / (0.3 * sampleRate))
        var env = 1.0, sw = 1.0, att = 1.0, phase = 0.0
        for i in 0..<len {
            let f = f1 + (f0 - f1) * sw
            phase += 2 * .pi * f / sampleRate
            var s = sin(phase)
            if square { s = s >= 0 ? 0.5 : -0.5 }
            out[start + i] += Float(amp * (1 - att) * env * s)
            env *= dk
            sw *= sk
            att *= ak
        }
    }

    /// Filter, normalise, trim silence and fade the tail.
    private static func finish(_ input: [Float], gain: Double, lowpass: Double) -> [Float] {
        var lp = Biquad(.lowpass, f: lowpass, q: 0.707)
        var hp = Biquad(.highpass, f: 40, q: 0.707)
        var out = input
        var peak: Float = 0
        for i in out.indices {
            out[i] = hp.process(lp.process(out[i]))
            peak = max(peak, abs(out[i]))
        }
        guard peak > 0 else { return [0] }
        var end = out.count
        let threshold = peak * 0.0005
        while end > 1 && abs(out[end - 1]) < threshold { end -= 1 }
        end = min(out.count, end + ms(2))
        out.removeSubrange(end...)
        let k = Float(0.75 * gain) / peak
        let fade = min(out.count, ms(3))
        for i in out.indices {
            let fromEnd = out.count - 1 - i
            out[i] *= fromEnd < fade ? k * Float(fromEnd) / Float(fade) : k
        }
        return out
    }

    private static func pcm(_ samples: [Float], _ format: AVAudioFormat) -> AVAudioPCMBuffer {
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        buf.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buf.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        return buf
    }
}

// MARK: - Biquad (RBJ cookbook)

struct Biquad {
    enum Kind { case lowpass, highpass, bandpass }

    private var b0: Float, b1: Float, b2: Float, a1: Float, a2: Float
    private var z1: Float = 0, z2: Float = 0

    init(_ kind: Kind, f: Double, q: Double) {
        let f = min(max(f, 20), Synth.sampleRate * 0.45)
        let w = 2 * Double.pi * f / Synth.sampleRate
        let cw = cos(w), alpha = sin(w) / (2 * q)
        let a0 = 1 + alpha
        let (nb0, nb1, nb2): (Double, Double, Double)
        switch kind {
        case .lowpass: (nb0, nb1, nb2) = ((1 - cw) / 2, 1 - cw, (1 - cw) / 2)
        case .highpass: (nb0, nb1, nb2) = ((1 + cw) / 2, -(1 + cw), (1 + cw) / 2)
        case .bandpass: (nb0, nb1, nb2) = (alpha, 0, -alpha)
        }
        b0 = Float(nb0 / a0); b1 = Float(nb1 / a0); b2 = Float(nb2 / a0)
        a1 = Float(-2 * cw / a0); a2 = Float((1 - alpha) / a0)
    }

    mutating func process(_ x: Float) -> Float {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }
}
