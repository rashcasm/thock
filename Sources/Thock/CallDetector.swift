import CoreAudio
import Foundation

/// Watches whether another app is recording from a microphone (i.e. you're probably on a call).
/// It registers CoreAudio property listeners, so a call is noticed the moment it starts
/// instead of on the next timer tick.
final class CallMonitor {
    var onChange: ((Bool) -> Void)?
    private(set) var micInUse = false
    /// Who is recording, for the log (bundle IDs; "an app" on macOS < 14.2).
    private(set) var micUsers: [String] = []

    private struct Watch {
        let object: AudioObjectID
        var address: AudioObjectPropertyAddress
        /// Structural listeners fire when the set of things to watch changes
        /// (apps opening/closing audio, default input switching) and trigger a rewire.
        let structural: Bool
    }

    private var watches: [Watch] = []
    private var structureListener: AudioObjectPropertyListenerBlock!
    private var valueListener: AudioObjectPropertyListenerBlock!

    init() {
        structureListener = { [weak self] _, _ in
            self?.rewire()
            self?.refresh()
        }
        valueListener = { [weak self] _, _ in self?.refresh() }
    }

    deinit { removeAll() }

    func start() {
        rewire()
        refresh()
    }

    /// Re-reads the mic state and reports it if it changed. Safe to call any time.
    func refresh() {
        let users = CallDetector.micUsers()
        let now = !users.isEmpty
        guard now != micInUse || users != micUsers else { return }
        let changed = now != micInUse
        micInUse = now
        micUsers = users
        Log.info(now ? "Mic in use by \(users.joined(separator: ", "))" : "Mic no longer in use by any app")
        if changed { onChange?(now) }
    }

    private func rewire() {
        removeAll()
        let system = AudioObjectID(kAudioObjectSystemObject)
        if #available(macOS 14.2, *) {
            watch(system, kAudioHardwarePropertyProcessObjectList, structural: true)
            for process in CallDetector.audioProcesses() {
                watch(process, kAudioProcessPropertyIsRunningInput, structural: false)
            }
        } else {
            watch(system, kAudioHardwarePropertyDefaultInputDevice, structural: true)
            if let device = CallDetector.defaultInputDevice() {
                watch(device, kAudioDevicePropertyDeviceIsRunningSomewhere, structural: false)
            }
        }
    }

    private func watch(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, structural: Bool) {
        var address = CallDetector.address(selector)
        let block: AudioObjectPropertyListenerBlock = structural ? structureListener : valueListener
        guard AudioObjectAddPropertyListenerBlock(object, &address, .main, block) == noErr else { return }
        watches.append(Watch(object: object, address: address, structural: structural))
    }

    private func removeAll() {
        for var w in watches {
            let block: AudioObjectPropertyListenerBlock = w.structural ? structureListener : valueListener
            // Fails harmlessly if the object (e.g. a process that quit) is already gone.
            AudioObjectRemovePropertyListenerBlock(w.object, &w.address, .main, block)
        }
        watches.removeAll()
    }
}

/// One-shot queries of the current mic state.
enum CallDetector {
    /// System services that keep the mic open all the time (Hey Siri, dictation, Voice Control,
    /// Sound Recognition). They don't mean you're on a call, so they're ignored.
    static let alwaysListening: Set<String> = [
        "com.apple.CoreSpeech",
        "com.apple.corespeechd",
        "com.apple.assistantd",
        "com.apple.Siri",
        "com.apple.SpeechRecognitionCore.speechrecognitiond",
        "com.apple.accessibility.heard",
        "com.apple.universalaccessd",
    ]

    static func micInUse() -> Bool { !micUsers().isEmpty }

    /// Bundle IDs of the other apps currently recording from a microphone.
    static func micUsers() -> [String] {
        if #available(macOS 14.2, *) { return otherProcessesRecording() }
        return defaultInputRunning() ? ["an app"] : []
    }

    @available(macOS 14.2, *)
    static func audioProcesses() -> [AudioObjectID] {
        var addr = address(kAudioHardwarePropertyProcessObjectList)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    static func defaultInputDevice() -> AudioDeviceID? {
        var addr = address(kAudioHardwarePropertyDefaultInputDevice)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &device) == noErr,
              device != 0 else { return nil }
        return device
    }

    @available(macOS 14.2, *)
    private static func otherProcessesRecording() -> [String] {
        let me = getpid()
        var users: [String] = []
        for id in audioProcesses() {
            var running: UInt32 = 0
            var runAddr = address(kAudioProcessPropertyIsRunningInput)
            var s = UInt32(MemoryLayout<UInt32>.size)
            guard AudioObjectGetPropertyData(id, &runAddr, 0, nil, &s, &running) == noErr, running != 0 else { continue }
            var pid: pid_t = 0
            var pidAddr = address(kAudioProcessPropertyPID)
            s = UInt32(MemoryLayout<pid_t>.size)
            AudioObjectGetPropertyData(id, &pidAddr, 0, nil, &s, &pid)
            guard pid != me else { continue }
            let bundleID = bundleID(of: id) ?? "pid \(pid)"
            if alwaysListening.contains(bundleID) { continue }
            if !users.contains(bundleID) { users.append(bundleID) }
        }
        return users
    }

    @available(macOS 14.2, *)
    private static func bundleID(of process: AudioObjectID) -> String? {
        var addr = address(kAudioProcessPropertyBundleID)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(process, &addr, 0, nil, &size, &value) == noErr,
              let id = value?.takeRetainedValue() as String?, !id.isEmpty else { return nil }
        return id
    }

    private static func defaultInputRunning() -> Bool {
        guard let device = defaultInputDevice() else { return false }
        var running: UInt32 = 0
        var runAddr = address(kAudioDevicePropertyDeviceIsRunningSomewhere)
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &runAddr, 0, nil, &size, &running) == noErr else { return false }
        return running != 0
    }

    static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }
}
