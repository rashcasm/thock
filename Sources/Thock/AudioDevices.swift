import CoreAudio
import Foundation

/// Is the current output headphones (wired, Bluetooth or USB) rather than speakers?
enum OutputDevice {
    static func isHeadphones() -> Bool {
        var addr = address(kAudioHardwarePropertyDefaultOutputDevice)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &device) == noErr,
              device != 0 else { return false }

        if name(device).lowercased().contains("headphone") { return true }

        var transport: UInt32 = 0
        var tAddr = address(kAudioDevicePropertyTransportType)
        size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &tAddr, 0, nil, &size, &transport) == noErr else { return false }

        switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE, kAudioDeviceTransportTypeUSB:
            return true
        case kAudioDeviceTransportTypeBuiltIn:
            // Intel Macs: one built-in device whose data source flips to 'hdpn' when headphones are plugged in.
            var source: UInt32 = 0
            var sAddr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDataSource,
                                                   mScope: kAudioDevicePropertyScopeOutput,
                                                   mElement: kAudioObjectPropertyElementMain)
            size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(device, &sAddr, 0, nil, &size, &source) == noErr {
                return source == 0x6864_706E  // 'hdpn'
            }
            return false
        default:
            return false
        }
    }

    private static func name(_ device: AudioDeviceID) -> String {
        var addr = address(kAudioObjectPropertyName)
        var cf: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &cf) == noErr, let cf else { return "" }
        return cf.takeRetainedValue() as String
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }
}
