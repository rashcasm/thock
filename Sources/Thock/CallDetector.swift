import CoreAudio
import Foundation

/// Tells whether another app is currently recording from a microphone (i.e. you're probably on a call).
enum CallDetector {
    static func micInUse() -> Bool {
        if #available(macOS 14.2, *) { return anyOtherProcessRecording() }
        return defaultInputRunning()
    }

    @available(macOS 14.2, *)
    private static func anyOtherProcessRecording() -> Bool {
        var addr = address(kAudioHardwarePropertyProcessObjectList)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return false }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return false }

        let me = getpid()
        for id in ids {
            var running: UInt32 = 0
            var runAddr = address(kAudioProcessPropertyIsRunningInput)
            var s = UInt32(MemoryLayout<UInt32>.size)
            guard AudioObjectGetPropertyData(id, &runAddr, 0, nil, &s, &running) == noErr, running != 0 else { continue }
            var pid: pid_t = 0
            var pidAddr = address(kAudioProcessPropertyPID)
            s = UInt32(MemoryLayout<pid_t>.size)
            AudioObjectGetPropertyData(id, &pidAddr, 0, nil, &s, &pid)
            if pid != me && !isSystemService(pid) { return true }
        }
        return false
    }

    /// macOS daemons (e.g. corespeechd for "Hey Siri", historicalaudiod) keep the mic open all the time.
    /// They aren't calls, so skip anything living in system folders. Apple apps like FaceTime
    /// live in /System/Applications and still count.
    private static func isSystemService(_ pid: pid_t) -> Bool {
        var buf = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 else { return false }
        let path = String(cString: buf)
        if path.hasPrefix("/System/Applications/") { return false }
        return ["/System/", "/usr/", "/Library/Apple/"].contains { path.hasPrefix($0) }
    }

    private static func defaultInputRunning() -> Bool {
        var addr = address(kAudioHardwarePropertyDefaultInputDevice)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &device) == noErr,
              device != 0 else { return false }
        var running: UInt32 = 0
        var runAddr = address(kAudioDevicePropertyDeviceIsRunningSomewhere)
        size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &runAddr, 0, nil, &size, &running) == noErr else { return false }
        return running != 0
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }
}
