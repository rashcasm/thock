import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

enum CallMode: String, CaseIterable {
    case keep = "Keep", softer = "Softer", mute = "Mute"
    var factor: Float { [.keep: 1, .softer: 0.35, .mute: 0][self]! }
}

final class AppModel: ObservableObject {
    static let shared = AppModel()

    let sound = SoundEngine()
    private let monitor = InputMonitor()
    private let callMonitor = CallMonitor()
    private let defaults = UserDefaults.standard

    // Settings (persisted)
    @Published var enabled: Bool { didSet { save(enabled, "enabled"); push() } }
    @Published var profileID: String { didSet { save(profileID, "profile"); reload(demo: true) } }
    @Published var volume: Double { didSet { save(volume, "volume"); push() } }
    @Published var tone: Double { didSet { save(tone, "tone") } }  // reloaded when the slider is released
    @Published var spatial: Bool { didSet { save(spatial, "spatial"); push() } }
    @Published var keyRelease: Bool { didSet { save(keyRelease, "keyRelease"); push() } }
    @Published var mouseClicks: Bool { didSet { save(mouseClicks, "mouseClicks"); push() } }
    @Published var callMode: CallMode {
        didSet { save(callMode.rawValue, "callMode"); Log.info("When the mic is in use: \(callMode.rawValue)"); push() }
    }
    /// Bundle IDs of apps in which Thock stays silent.
    @Published var mutedApps: [String] { didSet { save(mutedApps, "mutedApps"); push() } }

    // Live state
    @Published private(set) var hasPermission = InputMonitor.hasPermission {
        didSet { if hasPermission != oldValue { Log.info("Input Monitoring permission \(hasPermission ? "granted" : "missing")") } }
    }
    @Published private(set) var needsRelaunch = false {
        didSet { if needsRelaunch && !oldValue { Log.info("Permission granted but the key listener isn't running; relaunch needed") } }
    }
    @Published private(set) var onCall = false
    @Published private(set) var wpm = 0
    @Published private(set) var todayCount = 0
    /// The app you're typing into (the last frontmost app that isn't Thock itself).
    @Published private(set) var currentApp: NSRunningApplication?

    var currentAppMuted: Bool {
        guard let id = currentApp?.bundleIdentifier else { return false }
        return mutedApps.contains(id)
    }

    private var lastSoundState = ""
    private var keyTimes: [Date] = []
    private var ticks = 0

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                Log.info("Launch at login failed: \(error.localizedDescription)")
            }
        }
    }

    private init() {
        let d = UserDefaults.standard
        enabled = d.object(forKey: "enabled") as? Bool ?? true
        profileID = d.string(forKey: "profile") ?? "thock"
        volume = d.object(forKey: "volume") as? Double ?? 0.6
        tone = d.object(forKey: "tone") as? Double ?? 0
        spatial = d.object(forKey: "spatial") as? Bool ?? true
        keyRelease = d.object(forKey: "keyRelease") as? Bool ?? true
        mouseClicks = d.object(forKey: "mouseClicks") as? Bool ?? false
        callMode = CallMode(rawValue: d.string(forKey: "callMode") ?? "") ?? .softer
        mutedApps = d.stringArray(forKey: "mutedApps") ?? []
        if let front = NSWorkspace.shared.frontmostApplication, !Self.isSelf(front) { currentApp = front }
        if d.string(forKey: "countDate") == Self.today { todayCount = d.integer(forKey: "count") }

        push()
        reload(demo: false)

        monitor.handler = { [sound] event in
            switch event {
            case .key(let code, let down):
                sound.playKey(code: code, down: down)
                if down { DispatchQueue.main.async { AppModel.shared.countKey() } }
            case .mouse(let down, let x):
                sound.playMouse(down: down, x: x)
            case .hotkey:
                Log.info("Shortcut ⌃⌥⌘K pressed")
                DispatchQueue.main.async { AppModel.shared.enabled.toggle() }
            }
        }
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        Log.info("Thock started · \(os) · Input Monitoring \(hasPermission ? "granted" : "missing") · silenced apps: \(mutedApps.isEmpty ? "none" : mutedApps.joined(separator: ", "))")
        if hasPermission { monitor.start() } else { InputMonitor.requestPermission() }

        // Captures self rather than AppModel.shared: start() reports the first state
        // synchronously, while `shared` is still being initialised.
        callMonitor.onChange = { [weak self] call in
            self?.onCall = call
            self?.push()
        }
        callMonitor.start()

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  !Self.isSelf(app) else { return }
            AppModel.shared.currentApp = app
            AppModel.shared.push()
        }

        let timer = Timer(timeInterval: 1, repeats: true) { _ in AppModel.shared.tick() }
        RunLoop.main.add(timer, forMode: .common)
    }

    func reload(demo: Bool) {
        sound.load(SwitchProfile.byID(profileID), tone: tone, then: demo ? { [sound] in sound.demo() } : nil)
    }

    func setMuted(_ bundleID: String, _ muted: Bool) {
        if muted {
            guard !mutedApps.contains(bundleID) else { return }
            Log.info("Added \(Self.appName(bundleID)) (\(bundleID)) to silenced apps")
            mutedApps.append(bundleID)
        } else {
            guard mutedApps.contains(bundleID) else { return }
            Log.info("Removed \(Self.appName(bundleID)) (\(bundleID)) from silenced apps")
            mutedApps.removeAll { $0 == bundleID }
        }
    }

    /// Lets you pick one or more apps from /Applications to stay silent in.
    func addMutedAppsFromPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Silence"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let id = Bundle(url: url)?.bundleIdentifier { setMuted(id, true) }
        }
    }

    static func appName(_ bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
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
        c.enabled = enabled
        c.volume = Float(volume)
        c.spatial = spatial
        c.keyRelease = keyRelease
        c.mouse = mouseClicks
        c.duck = currentAppMuted ? 0 : (onCall ? callMode.factor : 1)
        sound.setConfig(c)

        // Log only when the reason for the current sound level changes.
        let state: String
        if !enabled {
            state = "Sound off"
        } else if currentAppMuted {
            state = "Silent: \(currentApp?.localizedName ?? "this app") is on the silenced list"
        } else if onCall && callMode == .mute {
            state = "Muted: another app is using the mic"
        } else if onCall && callMode == .softer {
            state = "Softer (\(Int(CallMode.softer.factor * 100))%): another app is using the mic"
        } else {
            state = "Sound on"
        }
        if state != lastSoundState {
            lastSoundState = state
            Log.info(state)
        }
    }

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

        // Mic changes arrive through CallMonitor's listeners; this is only a slow safety net.
        if ticks % 30 == 0 { callMonitor.refresh() }

        if ticks % 2 == 0 {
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

    private static func isSelf(_ app: NSRunningApplication) -> Bool {
        app.processIdentifier == ProcessInfo.processInfo.processIdentifier
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static var today: String { dayFormatter.string(from: Date()) }
}
