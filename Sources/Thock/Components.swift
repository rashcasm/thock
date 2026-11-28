import SwiftUI

extension Family {
    var color: Color {
        switch self {
        case .linear: return .blue
        case .tactile: return .orange
        case .clicky: return .teal
        case .quiet: return .gray
        case .playful: return .pink
        case .custom: return .purple
        }
    }
}

/// One-tap presets (Office, Home…). `large` is the window version.
struct PresetRow: View {
    @ObservedObject var model: AppModel
    var large = false

    var body: some View {
        HStack(spacing: large ? 10 : 6) {
            ForEach(Preset.all) { p in
                let on = model.activePreset == p.id
                let r: CGFloat = large ? 10 : 7
                Button { model.apply(p) } label: {
                    VStack(spacing: large ? 6 : 3) {
                        Image(systemName: p.icon).font(.system(size: large ? 20 : 13))
                        Text(p.name).font(.system(size: large ? 13 : 10, weight: .medium))
                        if large {
                            Text(SwitchProfile.byID(p.profileID).name).font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, large ? 12 : 6)
                    .background(RoundedRectangle(cornerRadius: r)
                        .fill(on ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: r).strokeBorder(on ? Color.accentColor : .clear, lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("\(p.name) preset")
            }
        }
    }
}

/// Dropdown of every switch grouped by family, plus ◀ ▶ to audition neighbours.
struct SwitchPicker: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 6) {
            Text("Switch").font(.system(size: 12))
            Picker("Switch", selection: $model.profileID) {
                ForEach(Family.allCases.filter { f in SwitchProfile.all.contains { $0.family == f } }, id: \.self) { family in
                    Section(family.rawValue) {
                        ForEach(SwitchProfile.all.filter { $0.family == family }) { p in
                            Text("\(p.name) · \(p.blurb)").tag(p.id)
                        }
                    }
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            Button { step(-1) } label: { Image(systemName: "chevron.left") }
                .controlSize(.small).help("Previous switch")
            Button { step(1) } label: { Image(systemName: "chevron.right") }
                .controlSize(.small).help("Next switch")
        }
    }

    private func step(_ d: Int) {
        let all = SwitchProfile.all
        let i = all.firstIndex { $0.id == model.profileID } ?? 0
        model.profileID = all[(i + d + all.count) % all.count].id  // also plays a short demo
    }
}

struct VolumeSlider: View {
    @ObservedObject var model: AppModel
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "speaker.fill").foregroundStyle(.secondary)
            Slider(value: $model.volume, in: 0...1)
            Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
        }
    }
}

struct PermissionCard: View {
    @ObservedObject var model: AppModel
    var body: some View {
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
}

/// Drag the dot: left adds body (thock), right adds bite (clack), up opens the sound, down wraps it in felt.
struct TonePad: View {
    @Binding var x: Double
    @Binding var y: Double
    var height: CGFloat = 96

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.06))
                Path { p in
                    p.move(to: CGPoint(x: w / 2, y: 0)); p.addLine(to: CGPoint(x: w / 2, y: h))
                    p.move(to: CGPoint(x: 0, y: h / 2)); p.addLine(to: CGPoint(x: w, y: h / 2))
                }
                .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                label("Thock").position(x: 24, y: h / 2 - 9)
                label("Clack").position(x: w - 24, y: h / 2 - 9)
                label("Open").position(x: w / 2 + 20, y: 10)
                label("Felt").position(x: w / 2 + 16, y: h - 10)
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: height > 120 ? 20 : 14, height: height > 120 ? 20 : 14)
                    .shadow(radius: 2)
                    .position(x: (x + 1) / 2 * w, y: (1 - (y + 1) / 2) * h)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                x = max(-1, min(1, v.location.x / w * 2 - 1))
                y = max(-1, min(1, 1 - v.location.y / h * 2))
            })
        }
        .frame(height: height)
    }

    private func label(_ s: String) -> some View {
        Text(s).font(.system(size: height > 120 ? 11 : 9)).foregroundStyle(.secondary)
    }
}

struct SettingRow: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool
    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle(title, isOn: $isOn).toggleStyle(.switch).labelsHidden()
        }
    }
}

struct Card<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title.uppercased()).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.primary.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.06), lineWidth: 1))
    }
}
