import SwiftUI

@main
struct ThockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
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

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = AppModel.shared
        // Show the window once on first launch so people find it.
        if !UserDefaults.standard.bool(forKey: "seenMainWindow") {
            UserDefaults.standard.set(true, forKey: "seenMainWindow")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { MainWindowController.shared.show() }
        }
    }

    /// Opening Thock again (Finder, Spotlight, Dock) brings up the window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainWindowController.shared.show()
        return true
    }
}

/// Quick controls in the menu bar. Everything else lives in the Thock window.
struct MenuView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Thock").font(.system(size: 15, weight: .semibold))
                    Text(statusLine).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                Spacer()
                Toggle("Sound on", isOn: $model.enabled).toggleStyle(.switch).labelsHidden()
            }
            if !model.hasPermission || model.needsRelaunch { PermissionCard(model: model) }
            PresetRow(model: model)
            SwitchPicker(model: model)
            VolumeSlider(model: model).font(.caption)
            Divider()
            HStack {
                Button {
                    MainWindowController.shared.show()
                } label: {
                    Label("Open Thock…", systemImage: "macwindow")
                }
                .controlSize(.small)
                Spacer()
                Text("⌃⌥⌘K").font(.caption).foregroundStyle(.secondary)
                Button("Quit") { NSApp.terminate(nil) }.controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 340)
    }

    private var statusLine: String {
        var s = "\(model.wpm) wpm · \(model.todayCount.formatted()) keys today"
        if let p = model.activePresetName { s = "\(p) · " + s }
        if let r = model.silenceReason, r != "Sound off" {
            s = r + " · " + s
        } else if model.onCall && model.callMode == .softer {
            s += " · softer for call"
        }
        return s
    }
}
