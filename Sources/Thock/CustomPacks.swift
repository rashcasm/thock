import AVFoundation

/// Sound packs made from the user's own audio files.
///
/// A pack is a folder of audio files named by role, numbered for variations:
///   down1.wav down2.wav …   letter keys, press      (required)
///   up1.wav …               letter keys, release
///   space1.wav / spaceup1   space bar
///   mod1.wav / modup1       return, shift, delete and other big keys
/// WAV, AIFF, MP3, M4A, FLAC and CAF all work.
enum CustomPacks {
    static let extensions: Set<String> = ["wav", "aif", "aiff", "mp3", "m4a", "flac", "caf"]

    static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Thock/Packs", isDirectory: true)
    }

    private(set) static var profiles: [SwitchProfile] = scan()

    static func rescan() { profiles = scan() }

    private static func scan() -> [SwitchProfile] {
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey]) else { return [] }
        return dirs
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
            .map { dir in
                let count = audioFiles(in: dir).count
                return SwitchProfile(id: "custom:" + dir.lastPathComponent, name: dir.lastPathComponent,
                                     blurb: "\(count) sound\(count == 1 ? "" : "s")", family: .custom, voice: .custom(dir))
            }
    }

    enum ImportError: LocalizedError {
        case noPressSounds
        var errorDescription: String? {
            "That folder has no press sounds. Name them down1.wav, down2.wav… (any of WAV, AIFF, MP3, M4A, FLAC, CAF)."
        }
    }

    /// Copies a folder into Thock's packs. Returns the new profile id.
    static func importFolder(_ src: URL) throws -> String {
        let files = audioFiles(in: src)
        guard files.contains(where: { role($0) == .down }) else { throw ImportError.noPressSounds }
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var name = src.lastPathComponent
        var i = 2
        while fm.fileExists(atPath: folder.appendingPathComponent(name).path) {
            name = "\(src.lastPathComponent) \(i)"; i += 1
        }
        let dst = folder.appendingPathComponent(name, isDirectory: true)
        try fm.createDirectory(at: dst, withIntermediateDirectories: true)
        for f in files { try fm.copyItem(at: f, to: dst.appendingPathComponent(f.lastPathComponent)) }
        rescan()
        return "custom:" + name
    }

    static func delete(_ id: String) {
        guard let p = profiles.first(where: { $0.id == id }), case .custom(let dir) = p.voice else { return }
        try? FileManager.default.trashItem(at: dir, resultingItemURL: nil)
        rescan()
    }

    // MARK: Loading

    private enum Role { case down, up, space, spaceUp, mod, modUp }

    private static func audioFiles(in dir: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .filter { extensions.contains($0.pathExtension.lowercased()) }
    }

    private static func role(_ url: URL) -> Role? {
        let base = url.deletingPathExtension().lastPathComponent.lowercased()
            .trimmingCharacters(in: .decimalDigits.union(.whitespaces).union(CharacterSet(charactersIn: "-_")))
        switch base {
        case "down", "press", "key": return .down
        case "up", "release", "keyup": return .up
        case "spaceup": return .spaceUp
        case "space": return .space
        case "modup", "enterup", "returnup": return .modUp
        case "mod", "enter", "return": return .mod
        default: return nil
        }
    }

    static func loadBank(_ dir: URL, format: AVAudioFormat) -> SoundBank? {
        var byRole: [Role: [AVAudioPCMBuffer]] = [:]
        for f in audioFiles(in: dir).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            guard let r = role(f), let b = load(f, format: format) else { continue }
            byRole[r, default: []].append(b)
        }
        guard let down = byRole[.down], !down.isEmpty else { return nil }
        let up = byRole[.up] ?? []
        let mod = byRole[.mod] ?? down
        let modUp = byRole[.modUp] ?? up
        let press: [KeyCategory: [AVAudioPCMBuffer]] = [.normal: down, .big: mod, .enter: mod, .space: byRole[.space] ?? mod]
        let release: [KeyCategory: [AVAudioPCMBuffer]] = [.normal: up, .big: modUp, .enter: modUp, .space: byRole[.spaceUp] ?? modUp]
        return SoundBank(pitched: false, press: press, release: release, mouseDown: down, mouseUp: up)
    }

    /// Reads any audio file into a mono buffer in `format`, at most 1.5 s, peak-normalised.
    private static func load(_ url: URL, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let file = try? AVAudioFile(forReading: url),
              let src = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                         frameCapacity: AVAudioFrameCount(min(file.length, Int64(file.processingFormat.sampleRate * 1.5)))),
              (try? file.read(into: src, frameCount: src.frameCapacity)) != nil,
              let conv = AVAudioConverter(from: file.processingFormat, to: format) else { return nil }
        conv.downmix = true
        let ratio = format.sampleRate / file.processingFormat.sampleRate
        guard let dst = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(src.frameLength) * ratio) + 1024) else { return nil }
        var fed = false
        var err: NSError?
        conv.convert(to: dst, error: &err) { _, status in
            if fed { status.pointee = .endOfStream; return nil }
            fed = true
            status.pointee = .haveData
            return src
        }
        guard err == nil, dst.frameLength > 0, let d = dst.floatChannelData?[0] else { return nil }
        var peak: Float = 0
        for i in 0..<Int(dst.frameLength) { peak = max(peak, abs(d[i])) }
        if peak > 0 { let k = 0.8 / peak; for i in 0..<Int(dst.frameLength) { d[i] *= k } }
        return dst
    }
}
