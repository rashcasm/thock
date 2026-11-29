import Foundation
import os

/// Records why Thock's sound changes (on/off, calls, silenced apps, permission, audio device)
/// to ~/Library/Logs/Thock/Thock.log and to the system log (Console.app, subsystem local.thock.app).
/// It never records which keys you press or anything you type.
enum Log {
    static let fileURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/Thock/Thock.log")

    private static let logger = Logger(subsystem: "local.thock.app", category: "app")
    private static let queue = DispatchQueue(label: "thock.log", qos: .utility)
    private static let maxBytes = 512 * 1024

    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    /// Opened on first use. If the log has grown past `maxBytes`, it is moved to Thock.old.log first.
    private static let handle: FileHandle? = {
        let fm = FileManager.default
        try? fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let size = (try? fm.attributesOfItem(atPath: fileURL.path))?[.size] as? Int, size > maxBytes {
            let old = fileURL.deletingLastPathComponent().appendingPathComponent("Thock.old.log")
            try? fm.removeItem(at: old)
            try? fm.moveItem(at: fileURL, to: old)
        }
        if !fm.fileExists(atPath: fileURL.path) { fm.createFile(atPath: fileURL.path, contents: nil) }
        let h = try? FileHandle(forWritingTo: fileURL)
        _ = try? h?.seekToEnd()
        return h
    }()

    static func info(_ message: String) {
        logger.log("\(message, privacy: .public)")
        let now = Date()
        queue.async {
            let line = "\(stamp.string(from: now))  \(message)\n"
            try? handle?.write(contentsOf: Data(line.utf8))
        }
    }
}
