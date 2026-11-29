import SwiftUI

@main
struct ThockApp: App {
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            MenuView(model: model)
        } label: {
            Image(systemName: model.enabled ? "keyboard.fill" : "keyboard")
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if !model.hasPermission || model.needsRelaunch { permissionCard }
            switches
            Divider()
            sliders
            Divider()
            toggles
            Divider()
            silentApps
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 340)
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Thock").font(.system(size: 15, weight: .semibold))
                Text(statusLine).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer()
            Toggle("Sound on", isOn: $model.enabled).toggleStyle(.switch).labelsHidden()
        }
    }

    private var statusLine: String {
        var s = "\(model.wpm) wpm · \(model.todayCount.formatted()) keys today"
        if model.currentAppMuted, let app = model.currentApp {
            s += " · silent in \(app.localizedName ?? "this app")"
        } else if model.onCall && model.callMode != .keep {
            s += model.callMode == .mute ? " · muted for call" : " · softer for call"
        }
        return s
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(model.needsRelaunch ? "Permission granted" : "Allow Input Monitoring",
                  systemImage: "keyboard.badge.exclamationmark")
                .font(.system(size: 12, weight: .semibold))
            Text(model.needsRelaunch
                 ? "Relaunch Thock so it can start listening for key presses."
                 : "Thock needs this to hear key presses in other apps. It only reads which key went down, never what you type.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button(model.needsRelaunch ? "Relaunch" : "Open System Settings") {
                model.needsRelaunch ? model.relaunch() : model.openInputMonitoringSettings()
            }
            .controlSize(.small)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.12)))
    }

    private var switches: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Family.allCases, id: \.self) { family in
                VStack(alignment: .leading, spacing: 4) {
                    Text(family.rawValue.uppercased())
                        .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                        ForEach(SwitchProfile.all.filter { $0.family == family }) { profile in
                            switchButton(profile)
                        }
                    }
                }
            }
        }
    }

    private func switchButton(_ p: SwitchProfile) -> some View {
        let selected = p.id == model.profileID
        return Button {
            model.profileID = p.id  // also plays a short demo
        } label: {
            VStack(spacing: 1) {
                Text(p.name).font(.system(size: 12, weight: .medium))
                Text(p.blurb).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7)
                .fill(selected ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 7)
                .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(p.name): click to select and hear it")
    }

    private var sliders: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "speaker.fill").frame(width: 34)
                Slider(value: $model.volume, in: 0...1)
                Image(systemName: "speaker.wave.3.fill").frame(width: 34)
            }
            HStack(spacing: 8) {
                Text("Warm").frame(width: 34)
                Slider(value: $model.tone, in: -1...1) { editing in
                    if !editing { model.reload(demo: true) }
                }
                Text("Bright").frame(width: 34)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private var toggles: some View {
        VStack(spacing: 6) {
            row("Spatial audio", $model.spatial)
            row("Key release sound", $model.keyRelease)
            row("Mouse clicks", $model.mouseClicks)
            row("Launch at login", $model.launchAtLogin)
            HStack {
                Text("When the mic is in use")
                Spacer()
                Picker("When the mic is in use", selection: $model.callMode) {
                    ForEach(CallMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 160)
            }
        }
        .font(.system(size: 12))
    }

    private var silentApps: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Silent in apps")
                Spacer()
                Button("Add…") { model.addMutedAppsFromPanel() }
                    .controlSize(.mini)
                    .help("Pick apps where Thock should stay quiet")
            }
            if let app = model.currentApp, let id = app.bundleIdentifier {
                row("Silent in \(app.localizedName ?? AppModel.appName(id))", Binding(
                    get: { model.mutedApps.contains(id) },
                    set: { model.setMuted(id, $0) }))
            }
            ForEach(model.mutedApps.filter { $0 != model.currentApp?.bundleIdentifier }, id: \.self) { id in
                HStack {
                    Text(AppModel.appName(id)).foregroundStyle(.secondary)
                    Spacer()
                    Button { model.setMuted(id, false) } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Play sounds in \(AppModel.appName(id)) again")
                }
            }
        }
        .font(.system(size: 12))
    }

    private func row(_ title: String, _ binding: Binding<Bool>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Toggle(title, isOn: binding).toggleStyle(.switch).controlSize(.mini).labelsHidden()
        }
    }

    private var footer: some View {
        HStack {
            Text("⌃⌥⌘K turns sound on or off").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Log") { NSWorkspace.shared.open(Log.fileURL) }
                .controlSize(.small)
                .help("Open Thock's log: why sound turned on, off or softer")
            Button("Quit") { NSApp.terminate(nil) }.controlSize(.small)
        }
    }
}
