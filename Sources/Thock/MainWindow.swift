import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The full Thock window. Opened from the menu bar, or by opening Thock again from Applications.
final class MainWindowController {
    static let shared = MainWindowController()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 680),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable],
                             backing: .buffered, defer: false)
            w.title = "Thock"
            w.isReleasedWhenClosed = false
            w.minSize = NSSize(width: 820, height: 560)
            w.contentView = NSHostingView(rootView: MainView(model: AppModel.shared))
            w.center()
            w.setFrameAutosaveName("ThockMainWindow")
            // Back to a menu-bar-only app (no Dock icon) once the window closes.
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
                NSApp.setActivationPolicy(.accessory)
            }
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

enum Page: String, CaseIterable, Identifiable {
    case home = "Home", switches = "Switches", sound = "Sound", settings = "Settings"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .home: return "house"
        case .switches: return "square.grid.3x3"
        case .sound: return "waveform"
        case .settings: return "gearshape"
        }
    }
}

struct MainView: View {
    @ObservedObject var model: AppModel
    @State private var page: Page? = .home

    var body: some View {
        NavigationSplitView {
            List(selection: $page) {
                ForEach(Page.allCases) { p in
                    Label(p.rawValue, systemImage: p.icon).tag(p)
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Image(systemName: model.enabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .foregroundStyle(model.enabled ? Color.accentColor : .secondary)
                    Text(model.enabled ? "Sound on" : "Sound off").font(.callout)
                    Spacer()
                    Toggle("Sound", isOn: $model.enabled).toggleStyle(.switch).labelsHidden().controlSize(.small)
                }
                .padding(12)
            }
        } detail: {
            ScrollView {
                Group {
                    switch page ?? .home {
                    case .home: HomePage(model: model)
                    case .switches: SwitchesPage(model: model)
                    case .sound: SoundPage(model: model)
                    case .settings: SettingsPage(model: model)
                    }
                }
                .padding(28)
                .frame(maxWidth: 920, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - Home

struct HomePage: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let p = model.currentProfile
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.family.rawValue.uppercased())
                        .font(.system(size: 11, weight: .bold)).foregroundStyle(p.family.color)
                    Text(p.name).font(.system(size: 36, weight: .bold))
                    Text(p.blurb.prefix(1).uppercased() + p.blurb.dropFirst())
                        .font(.title3).foregroundStyle(.secondary)
                }
                Spacer()
                HStack(spacing: 22) {
                    stat("\(model.wpm)", "wpm")
                    stat(model.todayCount.formatted(), "keys today")
                }
            }
            if !model.hasPermission || model.needsRelaunch { PermissionCard(model: model) }
            StatusBanner(model: model)

            Card(title: "Presets") { PresetRow(model: model, large: true) }

            Card(title: "Try it — type anywhere, or click a key") {
                KeyboardView(activity: model.activity, spatial: model.spatialMode) { model.preview($0) }
                if model.spatialMode == .zones { ZoneLegend() }
            }

            HStack(alignment: .top, spacing: 16) {
                Card(title: "Switch") { SwitchPicker(model: model) }
                Card(title: "Volume") { VolumeSlider(model: model) }
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(value).font(.system(size: 26, weight: .semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Switches

struct SwitchesPage: View {
    @ObservedObject var model: AppModel
    @State private var filter: Family? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Switches").font(.system(size: 30, weight: .bold))
                Text("\(SwitchProfile.all.count) switches, all synthesized live. Click one to select it and hear it.")
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                chip("All", nil)
                ForEach(Family.allCases.filter { f in f != .custom || !CustomPacks.profiles.isEmpty }, id: \.self) {
                    chip($0.rawValue, $0)
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12)], spacing: 12) {
                ForEach(SwitchProfile.all.filter { filter == nil || $0.family == filter }) { p in
                    card(p)
                }
            }
            PacksCard(model: model)
        }
    }

    private func chip(_ title: String, _ f: Family?) -> some View {
        let on = filter == f
        return Button { filter = f } label: {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(on ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.06)))
                .overlay(Capsule().strokeBorder(on ? Color.accentColor : .clear, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func card(_ p: SwitchProfile) -> some View {
        let on = model.profileID == p.id
        return Button { model.profileID = p.id } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(p.family.rawValue)
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(p.family.color.opacity(0.18)))
                        .foregroundStyle(p.family.color)
                    Spacer()
                    Image(systemName: on ? "checkmark.circle.fill" : "play.circle")
                        .foregroundStyle(on ? Color.accentColor : .secondary)
                }
                Text(p.name).font(.system(size: 17, weight: .semibold))
                Text(p.blurb).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12)
                .fill(on ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 12)
                .strokeBorder(on ? Color.accentColor : Color.primary.opacity(0.06), lineWidth: on ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Sound

struct SoundPage: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Sound").font(.system(size: 30, weight: .bold))

            Card(title: "Tone") {
                HStack(alignment: .top, spacing: 24) {
                    TonePad(x: $model.toneX, y: $model.toneY, height: 210)
                        .frame(maxWidth: 380)
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Drag the dot. Left adds body, right adds bite. Up opens the sound, down wraps it in felt. It changes instantly while you type.")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Button("Reset tone") { model.toneX = 0; model.toneY = 0 }
                        Divider()
                        Text("Pitch").font(.headline)
                        HStack {
                            Text("Low").font(.caption).foregroundStyle(.secondary)
                            Slider(value: $model.tone, in: -1...1) { editing in
                                if !editing { model.reload(demo: true) }
                            }
                            Text("High").font(.caption).foregroundStyle(.secondary)
                        }
                        VolumeSlider(model: model)
                    }
                }
            }

            Card(title: "Spatial audio") {
                HStack {
                    Text("Where each key plays from").foregroundStyle(.secondary)
                    Spacer()
                    Picker("Spatial audio", selection: $model.spatialMode) {
                        ForEach(SpatialMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 240)
                }
                KeyboardView(activity: model.activity, spatial: model.spatialMode) { model.preview($0) }
                Group {
                    switch model.spatialMode {
                    case .zones: ZoneLegend()
                    case .smooth: Text("Each key is placed across the speakers by where it sits, from far left to far right.")
                    case .off: Text("Every key plays from both speakers.")
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }

            Card(title: "Feel") {
                SettingRow(title: "Key release sound", detail: "A separate, softer sound when a key comes back up.", isOn: $model.keyRelease)
                Divider()
                SettingRow(title: "Humanise", detail: "Tiny changes in pitch and loudness so no two presses sound copied.", isOn: $model.humanize)
                Divider()
                SettingRow(title: "Follow my rhythm", detail: "Fast bursts land a little harder, slow typing plays softer.", isOn: $model.rhythm)
                Divider()
                SettingRow(title: "Mouse clicks", detail: "Click sounds for mouse and trackpad buttons.", isOn: $model.mouseClicks)
            }

            Card(title: "Ambience") {
                Text("A seamless loop under your typing, generated live. It has its own volume and isn't affected by the tone pad.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    ForEach(AmbienceKind.allCases, id: \.self) { k in
                        let on = model.ambience == k
                        Button { model.ambience = k } label: {
                            VStack(spacing: 5) {
                                Image(systemName: k.icon).font(.system(size: 18))
                                Text(k.rawValue).font(.system(size: 11, weight: .medium))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 10)
                                .fill(on ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.06)))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(on ? Color.accentColor : .clear, lineWidth: 1))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack(spacing: 8) {
                    Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                    Slider(value: $model.ambienceVolume, in: 0...1)
                    Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
                }
                .disabled(model.ambience == .off)
            }
        }
    }
}

// MARK: - Settings

struct SettingsPage: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Settings").font(.system(size: 30, weight: .bold))

            Card(title: "Permission") {
                if model.hasPermission && !model.needsRelaunch {
                    Label("Input Monitoring is allowed. Thock can hear key presses in every app.", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                } else {
                    PermissionCard(model: model)
                }
            }

            Card(title: "Calls") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("When another app uses the microphone")
                        Text("Zoom, Meet, FaceTime, Slack… System services like Siri are ignored.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("Calls", selection: $model.callMode) {
                        ForEach(CallMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 200)
                }
                if model.onCall {
                    Label("A call is active right now.", systemImage: "phone.fill").font(.caption).foregroundStyle(.orange)
                }
            }

            AppRulesCard(model: model)

            Card(title: "Headphones") {
                SettingRow(title: "Only play with headphones",
                           detail: model.onHeadphones ? "Headphones are connected now." : "Using speakers now, so Thock would stay silent.",
                           isOn: $model.headphonesOnly)
            }

            Card(title: "General") {
                SettingRow(title: "Launch at login", detail: "Start Thock automatically when you log in.", isOn: $model.launchAtLogin)
                Divider()
                HStack {
                    Text("Turn sound on or off from any app")
                    Spacer()
                    Text("⌃ ⌥ ⌘ K").font(.system(.body, design: .monospaced))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.08)))
                }
            }

            Card(title: "About") {
                Text("Thock — mechanical keyboard sounds for your Mac, synthesized live. No recordings, and nothing you type is stored or sent anywhere.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Quit Thock") { NSApp.terminate(nil) }
                }
            }
        }
    }
}

// MARK: - Status

/// Explains silence or an active per-app override.
struct StatusBanner: View {
    @ObservedObject var model: AppModel
    var body: some View {
        if let reason = model.silenceReason, model.hasPermission {
            Label(reason, systemImage: "speaker.slash.fill")
                .font(.callout).foregroundStyle(.orange)
        } else if model.effectiveProfileID != model.profileID, let app = model.frontAppName {
            Label("\(app) plays \(SwitchProfile.byID(model.effectiveProfileID).name) (per-app rule)", systemImage: "app.badge")
                .font(.callout).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Per-app rules

struct AppRulesCard: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Card(title: "Per-app rules") {
            Text("Give an app its own switch, or keep it silent. Applies whenever that app is in front.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if model.appRules.isEmpty {
                Text("No rules yet.").font(.callout).foregroundStyle(.tertiary)
            }
            ForEach(model.appRules) { rule in
                HStack(spacing: 10) {
                    Image(nsImage: icon(rule.bundleID)).resizable().frame(width: 24, height: 24)
                    Text(rule.name)
                    Spacer()
                    Picker(rule.name, selection: Binding(get: { rule.action },
                                                        set: { model.setRule(rule.bundleID, action: $0) })) {
                        Label("Mute", systemImage: "speaker.slash").tag("mute")
                        Divider()
                        ForEach(SwitchProfile.all) { p in Text(p.name).tag(p.id) }
                    }
                    .labelsHidden()
                    .frame(width: 170)
                    Button { model.removeRule(rule.bundleID) } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                        .help("Remove rule")
                }
            }
            Menu {
                ForEach(runningApps, id: \.bundleIdentifier) { app in
                    Button(app.localizedName ?? app.bundleIdentifier ?? "App") {
                        model.addRule(bundleID: app.bundleIdentifier ?? "", name: app.localizedName ?? "App")
                    }
                }
                Divider()
                Button("Choose from Applications…") { pickApp() }
            } label: {
                Label("Add app", systemImage: "plus")
            }
            .fixedSize()
        }
    }

    private var runningApps: [NSRunningApplication] {
        let ruled = Set(model.appRules.map(\.bundleID))
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil
                && $0.bundleIdentifier != Bundle.main.bundleIdentifier && !ruled.contains($0.bundleIdentifier!) }
            .sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
    }

    private func icon(_ bundleID: String) -> NSImage {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return NSImage(systemSymbolName: "app", accessibilityDescription: nil) ?? NSImage()
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    private func pickApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        guard panel.runModal() == .OK, let url = panel.url,
              let id = Bundle(url: url)?.bundleIdentifier else { return }
        model.addRule(bundleID: id, name: FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""))
    }
}

// MARK: - Sound packs

struct PacksCard: View {
    @ObservedObject var model: AppModel
    @State private var error: String?

    var body: some View {
        Card(title: "Your sound packs") {
            Text("Import a folder of your own recordings. Name files by role and number them for variety:")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                row("down1.wav  down2.wav …", "letter keys, press (required)")
                row("up1.wav …", "letter keys, release")
                row("space1.wav  spaceup1.wav", "space bar")
                row("mod1.wav  modup1.wav", "return, shift, delete and other big keys")
            }
            Text("WAV, AIFF, MP3, M4A, FLAC and CAF all work.").font(.caption).foregroundStyle(.secondary)
            let _ = model.packsVersion
            ForEach(CustomPacks.profiles) { p in
                HStack {
                    Image(systemName: "folder.fill").foregroundStyle(Family.custom.color)
                    Text(p.name)
                    Text(p.blurb).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Use") { model.profileID = p.id }.disabled(model.profileID == p.id)
                    Button { model.deletePack(p.id) } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless).help("Move pack to Trash")
                }
            }
            HStack {
                Button { importPack() } label: { Label("Import folder…", systemImage: "square.and.arrow.down") }
                if let error { Text(error).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }

    private func row(_ files: String, _ what: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(files).font(.system(.callout, design: .monospaced)).frame(width: 220, alignment: .leading)
            Text(what).font(.callout).foregroundStyle(.secondary)
        }
    }

    private func importPack() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Import"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try model.importPack(from: url)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
