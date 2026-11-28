import SwiftUI

/// Keys currently held, published on the main thread.
final class KeyActivity: ObservableObject {
    @Published private(set) var down: Set<UInt16> = []

    func key(_ code: UInt16, _ isDown: Bool) {
        if isDown { down.insert(code) } else { down.remove(code) }
        if code == 57 { flashOff(code) }  // caps lock only reports toggles
    }

    func flash(_ code: UInt16) {
        down.insert(code)
        flashOff(code)
    }

    private func flashOff(_ code: UInt16) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.down.remove(code) }
    }
}

/// A Mac keyboard that lights up as you type, tinted by which speaker each key plays from.
struct KeyboardView: View {
    @ObservedObject var activity: KeyActivity
    var spatial: SpatialMode
    var onTap: (UInt16) -> Void

    private struct Cap: Identifiable {
        let label: String
        let code: UInt16
        let w: Double
        var below: (String, UInt16)? = nil
        var id: String { "\(code)-\(label)" }
    }

    private static func row(_ s: [(String, UInt16)], w: Double = 1) -> [Cap] { s.map { Cap(label: $0.0, code: $0.1, w: w) } }

    private static let rows: [[Cap]] = [
        [Cap(label: "esc", code: 53, w: 1.5)]
            + row([("F1", 122), ("F2", 120), ("F3", 99), ("F4", 118), ("F5", 96), ("F6", 97),
                   ("F7", 98), ("F8", 100), ("F9", 101), ("F10", 109), ("F11", 103), ("F12", 111)])
            + [Cap(label: "del", code: 117, w: 1.5)],
        row([("`", 50), ("1", 18), ("2", 19), ("3", 20), ("4", 21), ("5", 23), ("6", 22), ("7", 26),
             ("8", 28), ("9", 25), ("0", 29), ("-", 27), ("=", 24)])
            + [Cap(label: "delete", code: 51, w: 2)],
        [Cap(label: "tab", code: 48, w: 1.5)]
            + row([("Q", 12), ("W", 13), ("E", 14), ("R", 15), ("T", 17), ("Y", 16), ("U", 32), ("I", 34),
                   ("O", 31), ("P", 35), ("[", 33), ("]", 30)])
            + [Cap(label: "\\", code: 42, w: 1.5)],
        [Cap(label: "caps", code: 57, w: 1.75)]
            + row([("A", 0), ("S", 1), ("D", 2), ("F", 3), ("G", 5), ("H", 4), ("J", 38), ("K", 40),
                   ("L", 37), (";", 41), ("'", 39)])
            + [Cap(label: "return", code: 36, w: 2.25)],
        [Cap(label: "shift", code: 56, w: 2.25)]
            + row([("Z", 6), ("X", 7), ("C", 8), ("V", 9), ("B", 11), ("N", 45), ("M", 46), (",", 43),
                   (".", 47), ("/", 44)])
            + [Cap(label: "shift", code: 60, w: 2.75)],
        [Cap(label: "fn", code: 63, w: 1), Cap(label: "⌃", code: 59, w: 1), Cap(label: "⌥", code: 58, w: 1),
         Cap(label: "⌘", code: 55, w: 1.25), Cap(label: "", code: 49, w: 5.5), Cap(label: "⌘", code: 54, w: 1.25),
         Cap(label: "⌥", code: 61, w: 1), Cap(label: "←", code: 123, w: 1),
         Cap(label: "↑", code: 126, w: 1, below: ("↓", 125)), Cap(label: "→", code: 124, w: 1)],
    ]

    var body: some View {
        GeometryReader { g in
            let unit = g.size.width / 15
            let gap = max(2, unit * 0.08)
            VStack(spacing: gap) {
                ForEach(Array(Self.rows.enumerated()), id: \.offset) { i, row in
                    let h = unit * (i == 0 ? 0.6 : 0.9)
                    HStack(spacing: gap) {
                        ForEach(row) { cap in
                            if let below = cap.below {
                                VStack(spacing: gap / 2) {
                                    key(cap.label, cap.code, w: cap.w * unit - gap, h: (h - gap / 2) / 2)
                                    key(below.0, below.1, w: cap.w * unit - gap, h: (h - gap / 2) / 2)
                                }
                            } else {
                                key(cap.label, cap.code, w: cap.w * unit - gap, h: h)
                            }
                        }
                    }
                }
            }
            .frame(width: g.size.width, alignment: .leading)
        }
        .aspectRatio(15 / 5.3, contentMode: .fit)
    }

    private func key(_ label: String, _ code: UInt16, w: CGFloat, h: CGFloat) -> some View {
        let pressed = activity.down.contains(code)
        return RoundedRectangle(cornerRadius: min(6, h * 0.18))
            .fill(pressed ? Color.accentColor : tint(code))
            .overlay(RoundedRectangle(cornerRadius: min(6, h * 0.18)).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
            .overlay(Text(label)
                .font(.system(size: max(8, min(13, h * 0.32)), weight: .medium))
                .foregroundStyle(pressed ? Color.white : Color.primary.opacity(0.75)))
            .frame(width: max(1, w), height: max(1, h))
            .scaleEffect(pressed ? 0.94 : 1)
            .animation(.easeOut(duration: 0.08), value: pressed)
            .contentShape(Rectangle())
            .onTapGesture { onTap(code) }
    }

    private func tint(_ code: UInt16) -> Color {
        let x = KeyLayout.info(code).x
        switch spatial {
        case .off: return Color.primary.opacity(0.07)
        case .smooth: return Color(hue: 0.62 - x * 0.55, saturation: 0.55, brightness: 0.9).opacity(0.2)
        case .zones: return Zone.of(x).color.opacity(0.18)
        }
    }
}

enum Zone: CaseIterable {
    case left, center, right
    static func of(_ x: Double) -> Zone { x < 0.36 ? .left : (x > 0.64 ? .right : .center) }
    var color: Color { [.left: Color.blue, .center: Color.purple, .right: Color.orange][self]! }
    var label: String { [.left: "Left speaker", .center: "Both speakers", .right: "Right speaker"][self]! }
}

struct ZoneLegend: View {
    var body: some View {
        HStack(spacing: 16) {
            ForEach(Zone.allCases, id: \.self) { z in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 3).fill(z.color.opacity(0.5)).frame(width: 12, height: 12)
                    Text(z.label).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}
