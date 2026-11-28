import AppKit
import ServiceManagement
import SwiftUI

enum CallMode: String, CaseIterable {
    case keep = "Keep", softer = "Softer", mute = "Mute"
    var factor: Float { [.keep: 1, .softer: 0.35, .mute: 0][self]! }
}

/// Per-app behaviour: a different switch, or silence, while that app is in front.
struct AppRule: Codable, Identifiable, Equatable {
    var bundleID: String
    var name: String
    /// "mute", or a switch id.
    var action: String
    var id: String { bundleID }
}

/// A one-tap bundle of settings for a situation.
struct Preset: Identifiable {
    let id: String
    let name: String
    let icon: String
    let profileID: String
    let volume: Double
    let pitch: Double
    let toneX: Double
    let toneY: Double
    let spatial: SpatialMode
    let keyRelease: Bool
    let mouseClicks: Bool
    let callMode: CallMode

    static let all: [Preset] = [
        Preset(id: "office", name: "Office", icon: "briefcase.fill", profileID: "felt", volume: 0.35, pitch: 0,
               toneX: -0.2, toneY: -0.6, spatial: .zones, keyRelease: false, mouseClicks: false, callMode: .mute),
        Preset(id: "home", name: "Home", icon: "house.fill", profileID: "thock", volume: 0.65, pitch: -0.1,
               toneX: -0.4, toneY: 0.1, spatial: .zones, keyRelease: true, mouseClicks: true, callMode: .softer),
        Preset(id: "focus", name: "Focus", icon: "moon.fill", profileID: "silk", volume: 0.45, pitch: 0,
               toneX: -0.1, toneY: -0.3, spatial: .zones, keyRelease: true, mouseClicks: false, callMode: .mute),
        Preset(id: "clacky", name: "Clacky", icon: "bolt.fill", profileID: "bluebird", volume: 0.85, pitch: 0.2,
               toneX: 0.6, toneY: 0.6, spatial: .zones, keyRelease: true, mouseClicks: true, callMode: .keep),
        Preset(id: "playful", name: "Playful", icon: "gamecontroller.fill", profileID: "marimba", volume: 0.6, pitch: 0,
               toneX: 0, toneY: 0.2, spatial: .zones, keyRelease: false, mouseClicks: false, callMode: .softer),
    ]
}

final class AppModel: ObservableObject {
    static let shared = AppModel()

    let sound = SoundEngine()
    /// Which keys are held right now, for the on-screen keyboard.
    let activity = KeyActivity()
    private let monitor = InputMonitor()
    private let defaults = UserDefaults.standard

    // Settings (persisted)
    @Published var enabled: Bool { didSet { save(enabled, "enabled"); push() } }
    @Published var profileID: String { didSet { save(profileID, "profile"); touched(); evaluateApp(reloadNow: false); reload(demo: true) } }
    @Published var volume: Double { didSet { save(volume, "volume"); touched(); push() } }
    /// Pitch of the synthesized switch (-1 low … +1 high). Re-synthesized when the slider is released.
    @Published var tone: Double { didSet { save(tone, "tone"); touched() } }
    /// Live tone pad: x = thock ↔ clack, y = felt ↔ open.
    @Published var toneX: Double { didSet { save(toneX, "toneX"); touched(); applyTone() } }
    @Published var toneY: Double { didSet { save(toneY, "toneY"); touched(); applyTone() } }
    @Published var spatialMode: SpatialMode { didSet { save(spatialMode.rawValue, "spatialMode"); touched(); push() } }
    @Published var keyRelease: Bool { didSet { save(keyRelease, "keyRelease"); touched(); push() } }
    @Published var mouseClicks: Bool { didSet { save(mouseClicks, "mouseClicks"); touched(); push() } }
    @Published var humanize: Bool { didSet { save(humanize, "humanize"); push() } }
    @Published var rhythm: Bool { didSet { save(rhythm, "rhythm"); push() } }
    @Published var callMode: CallMode { didSet { save(callMode.rawValue, "callMode"); touched(); push() } }
    @Published private(set) var activePreset: String? { didSet { save(activePreset ?? "", "preset") } }
    private var applyingPreset = false
    @Published var ambience: AmbienceKind { didSet { save(ambience.rawValue, "ambience"); sound.setAmbience(ambience); push() } }
    @Published var ambienceVolume: Double { didSet { save(ambienceVolume, "ambienceVolume"); push() } }
    @Published var headphonesOnly: Bool { didSet { save(headphonesOnly, "headphonesOnly"); push() } }
    @Published var appRules: [AppRule] {
        didSet {
            if let data = try? JSONEncoder().encode(appRules) { defaults.set(data, forKey: "appRules") }
            evaluateApp(reloadNow: true)
        }
    }
    /// Bumped when sound packs are imported or deleted, so views refresh.
    @Published private(set) var packsVersion = 0

    // Live state
    @Published private(set) var hasPermission = InputMonitor.hasPermission
    @Published private(set) var needsRelaunch = false
    @Published private(set) var onCall = false
    @Published private(set) var wpm = 0
    @Published private(set) var todayCount = 0
    @Published private(set) var onHeadphones = OutputDevice.isHeadphones()
    @Published private(set) var frontAppName: String?
    @Published private(set) var appMuted = false
    /// The switch actually playing: the selected one, unless a per-app rule overrides it.
    @Published private(set) var effectiveProfileID = "thock"
    private var frontBundleID: String?

    private var keyTimes: [Date] = []
    private var ticks = 0

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Thock: launch at login failed: \(error)")
            }
        }
    }

    private init() {
        let d = UserDefaults.standard
        enabled = d.object(forKey: "enabled") as? Bool ?? true
        profileID = d.string(forKey: "profile") ?? "thock"
        volume = d.object(forKey: "volume") as? Double ?? 0.6
        tone = d.object(forKey: "tone") as? Double ?? 0
        toneX = d.object(forKey: "toneX") as? Double ?? 0
        toneY = d.object(forKey: "toneY") as? Double ?? 0
        spatialMode = SpatialMode(rawValue: d.string(forKey: "spatialMode") ?? "")
            ?? ((d.object(forKey: "spatial") as? Bool) == false ? .off : .zones)
        humanize = d.object(forKey: "humanize") as? Bool ?? true
        rhythm = d.object(forKey: "rhythm") as? Bool ?? true
        if let p = d.string(forKey: "preset"), !p.isEmpty { activePreset = p }
        keyRelease = d.object(forKey: "keyRelease") as? Bool ?? true
        mouseClicks = d.object(forKey: "mouseClicks") as? Bool ?? false
        callMode = CallMode(rawValue: d.string(forKey: "callMode") ?? "") ?? .softer
        if d.string(forKey: "countDate") == Self.today { todayCount = d.integer(forKey: "count") }
        ambience = AmbienceKind(rawValue: d.string(forKey: "ambience") ?? "") ?? .off
        ambienceVolume = d.object(forKey: "ambienceVolume") as? Double ?? 0.4
        headphonesOnly = d.object(forKey: "headphonesOnly") as? Bool ?? false
        appRules = (d.data(forKey: "appRules")).flatMap { try? JSONDecoder().decode([AppRule].self, from: $0) } ?? []
        effectiveProfileID = profileID

        let front = NSWorkspace.shared.frontmostApplication
        frontBundleID = front?.bundleIdentifier
        frontAppName = front?.localizedName
        evaluateApp(reloadNow: false)

        push()
        applyTone()
        sound.setAmbience(ambience)
        reload(demo: false)

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            AppModel.shared.frontChanged(app)
        }

        monitor.handler = { [sound] event in
            switch event {
            case .key(let code, let down):
                sound.playKey(code: code, down: down)
                DispatchQueue.main.async {
                    AppModel.shared.activity.key(code, down)
                    if down { AppModel.shared.countKey() }
                }
            case .mouse(let down, let x):
                sound.playMouse(down: down, x: x)
            case .hotkey:
                DispatchQueue.main.async { AppModel.shared.enabled.toggle() }
            }
        }
        if hasPermission { monitor.start() } else { InputMonitor.requestPermission() }

        let timer = Timer(timeInterval: 1, repeats: true) { _ in AppModel.shared.tick() }
        RunLoop.main.add(timer, forMode: .common)
    }

    func apply(_ p: Preset) {
        applyingPreset = true
        tone = p.pitch  // before profileID, whose didSet re-synthesizes with it
        volume = p.volume
        toneX = p.toneX
        toneY = p.toneY
        spatialMode = p.spatial
        keyRelease = p.keyRelease
        mouseClicks = p.mouseClicks
        callMode = p.callMode
        profileID = p.profileID
        applyingPreset = false
        activePreset = p.id
    }

    var currentProfile: SwitchProfile { SwitchProfile.byID(profileID) }

    /// Plays one key (press + release) from the on-screen keyboard.
    func preview(_ code: UInt16) {
        sound.playKey(code: code, down: true, force: true)
        activity.flash(code)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { [sound] in
            sound.playKey(code: code, down: false, force: true)
        }
    }

    var activePresetName: String? { Preset.all.first { $0.id == activePreset }?.name }

    func reload(demo: Bool) {
        sound.load(SwitchProfile.byID(effectiveProfileID), tone: tone, then: demo ? { [sound] in sound.demo() } : nil)
    }

    // MARK: Per-app rules

    func addRule(bundleID: String, name: String) {
        guard !appRules.contains(where: { $0.bundleID == bundleID }) else { return }
        appRules.append(AppRule(bundleID: bundleID, name: name, action: "mute"))
    }

    func setRule(_ bundleID: String, action: String) {
        guard let i = appRules.firstIndex(where: { $0.bundleID == bundleID }) else { return }
        appRules[i].action = action
    }

    func removeRule(_ bundleID: String) {
        appRules.removeAll { $0.bundleID == bundleID }
    }

    private func frontChanged(_ app: NSRunningApplication?) {
        // Thock's own window shouldn't change what plays.
        guard let app, app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        frontBundleID = app.bundleIdentifier
        frontAppName = app.localizedName
        evaluateApp(reloadNow: true)
    }

    /// Applies the rule (if any) for the frontmost app.
    private func evaluateApp(reloadNow: Bool) {
        let rule = appRules.first { $0.bundleID == frontBundleID }
        let muted = rule?.action == "mute"
        var eff = profileID
        if let a = rule?.action, a != "mute", SwitchProfile.all.contains(where: { $0.id == a }) { eff = a }
        if muted != appMuted { appMuted = muted }
        if eff != effectiveProfileID {
            effectiveProfileID = eff
            if reloadNow { reload(demo: false) }
        }
        push()
    }

    var activeRule: AppRule? { appRules.first { $0.bundleID == frontBundleID } }

    // MARK: Sound packs

    @discardableResult
    func importPack(from url: URL) throws -> String {
        let id = try CustomPacks.importFolder(url)
        packsVersion += 1
        profileID = id
        return id
    }

    func deletePack(_ id: String) {
        CustomPacks.delete(id)
        packsVersion += 1
        if profileID == id { profileID = SwitchProfile.builtIn[0].id }
        appRules = appRules.map { var r = $0; if r.action == id { r.action = "mute" }; return r }
    }

    /// Why sound is silent right now, if it is.
    var silenceReason: String? {
        if !enabled { return "Sound off" }
        if headphonesOnly && !onHeadphones { return "Waiting for headphones" }
        if appMuted { return "Muted in \(frontAppName ?? "this app")" }
        if onCall && callMode == .mute { return "Muted for call" }
        return nil
    }

    func openInputMonitoringSettings() {
        InputMonitor.requestPermission()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    // MARK: - Private

    private func push() {
        var c = SoundEngine.Config()
        let audible = enabled && (!headphonesOnly || onHeadphones)
        c.enabled = audible && !appMuted
        c.volume = Float(volume)
        c.spatial = spatialMode
        c.humanize = humanize
        c.rhythm = rhythm
        c.keyRelease = keyRelease
        c.mouse = mouseClicks
        c.duck = onCall ? callMode.factor : 1
        sound.setConfig(c)
        let amb = audible && ambience != .off ? Float(ambienceVolume * ambienceVolume) * c.duck : 0
        sound.setAmbienceGain(amb)
    }

    /// Any manual change means we're no longer exactly on a preset.
    private func touched() {
        if !applyingPreset && activePreset != nil { activePreset = nil }
    }

    private func applyTone() { sound.setTone(x: toneX, y: toneY) }

    private func countKey() {
        keyTimes.append(Date())
        todayCount += 1
    }

    private func tick() {
        ticks += 1
        let now = Date()
        keyTimes.removeAll { now.timeIntervalSince($0) > 10 }
        let newWPM = keyTimes.count * 6 / 5  // chars in last 10s → words per minute
        if newWPM != wpm { wpm = newWPM }

        if defaults.string(forKey: "countDate") != Self.today {
            defaults.set(Self.today, forKey: "countDate")
            if ticks > 1 { todayCount = 0 }
        }
        if ticks % 5 == 0 { defaults.set(todayCount, forKey: "count") }

        if ticks % 2 == 0 {
            let call = CallDetector.micInUse()
            if call != onCall { onCall = call; push() }
            let hp = OutputDevice.isHeadphones()
            if hp != onHeadphones { onHeadphones = hp; push() }

            if !monitor.isRunning {
                hasPermission = InputMonitor.hasPermission
                if hasPermission { monitor.start() }
                needsRelaunch = hasPermission && !monitor.isRunning
            } else if needsRelaunch || !hasPermission {
                hasPermission = true
                needsRelaunch = false
            }
        }
    }

    private func save(_ value: Any, _ key: String) { defaults.set(value, forKey: key) }

    private static var today: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}
