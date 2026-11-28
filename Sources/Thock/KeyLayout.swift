import Foundation

enum KeyCategory: CaseIterable {
    case normal, big, enter, space
}

struct KeyInfo {
    /// Horizontal position on a laptop keyboard, 0 = far left, 1 = far right.
    let x: Double
    let category: KeyCategory
}

/// Maps macOS virtual key codes (ANSI layout) to a position and a sound category.
enum KeyLayout {
    static func info(_ code: UInt16) -> KeyInfo {
        table[code] ?? KeyInfo(x: 0.5, category: .normal)
    }

    /// A fixed, per-key pitch ratio (about ±3.5%), so every key has its own voice like on a real board.
    static func pitch(_ code: UInt16) -> Double {
        var h = UInt32(code) &+ 0x9E37
        h = (h ^ (h >> 7)) &* 2654435761
        h ^= h >> 15
        let u = Double(h % 1001) / 1000  // 0…1
        return 1 + (u * 2 - 1) * 0.035
    }

    private static let table: [UInt16: KeyInfo] = {
        // (keycode, width in key units) per row, left to right.
        let rows: [[(UInt16, Double)]] = [
            [(53, 1.5), (122, 1), (120, 1), (99, 1), (118, 1), (96, 1), (97, 1), (98, 1),
             (100, 1), (101, 1), (109, 1), (103, 1), (111, 1), (117, 1.5)],
            [(50, 1), (18, 1), (19, 1), (20, 1), (21, 1), (23, 1), (22, 1), (26, 1),
             (28, 1), (25, 1), (29, 1), (27, 1), (24, 1), (51, 2)],
            [(48, 1.5), (12, 1), (13, 1), (14, 1), (15, 1), (17, 1), (16, 1), (32, 1),
             (34, 1), (31, 1), (35, 1), (33, 1), (30, 1), (42, 1.5)],
            [(57, 1.75), (0, 1), (1, 1), (2, 1), (3, 1), (5, 1), (4, 1), (38, 1),
             (40, 1), (37, 1), (41, 1), (39, 1), (36, 2.25)],
            [(56, 2.25), (6, 1), (7, 1), (8, 1), (9, 1), (11, 1), (45, 1), (46, 1),
             (43, 1), (47, 1), (44, 1), (60, 2.75)],
            [(63, 1), (59, 1), (58, 1), (55, 1.25), (49, 5), (54, 1.25), (61, 1),
             (123, 1), (126, 1), (124, 1)],
        ]
        let big: Set<UInt16> = [51, 48, 57, 56, 60]
        let enter: Set<UInt16> = [36, 76]

        func category(_ code: UInt16) -> KeyCategory {
            if code == 49 { return .space }
            if enter.contains(code) { return .enter }
            if big.contains(code) { return .big }
            return .normal
        }

        var t: [UInt16: KeyInfo] = [:]
        for row in rows {
            let total = row.reduce(0) { $0 + $1.1 }
            var acc = 0.0
            for (code, w) in row {
                t[code] = KeyInfo(x: (acc + w / 2) / total, category: category(code))
                acc += w
            }
        }
        t[125] = t[126]  // down arrow sits under up arrow
        t[62] = KeyInfo(x: 0.9, category: .normal)  // right control
        for code: UInt16 in [115, 119, 116, 121] { t[code] = KeyInfo(x: 0.97, category: .normal) }
        t[76] = KeyInfo(x: 1.0, category: .enter)  // keypad enter
        return t
    }()
}
