import CoreGraphics
import Foundation

enum InputEvent {
    case key(code: UInt16, down: Bool)
    case mouse(down: Bool, x: Double)
    case hotkey
}

/// Listen-only global event tap (needs Input Monitoring permission).
/// It only reads key codes for sound; it never sees or stores what you type as text.
final class InputMonitor {
    var handler: ((InputEvent) -> Void)?
    private var tap: CFMachPort?
    private var heldModifiers = Set<UInt16>()

    static var hasPermission: Bool { CGPreflightListenEventAccess() }
    static func requestPermission() { _ = CGRequestListenEventAccess() }

    var isRunning: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged,
                                    .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
                                    .otherMouseDown, .otherMouseUp]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: mask, callback: tapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            Log.info("Couldn't start the key listener (is Thock allowed in Input Monitoring?)")
            return false
        }
        self.tap = tap
        Log.info("Listening for key presses")

        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            CFRunLoopRun()
        }
        thread.name = "Thock event tap"
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    private static let modifierFlags: [UInt16: CGEventFlags] = [
        56: .maskShift, 60: .maskShift, 59: .maskControl, 62: .maskControl,
        58: .maskAlternate, 61: .maskAlternate, 55: .maskCommand, 54: .maskCommand,
        63: .maskSecondaryFn,
    ]

    fileprivate func handle(_ type: CGEventType, _ event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            Log.info("macOS paused the key listener (\(type == .tapDisabledByTimeout ? "timeout" : "user input")); resuming it")
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }

        case .keyDown:
            guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return }
            let code = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            if code == 40, event.flags.contains([.maskControl, .maskAlternate, .maskCommand]) {
                handler?(.hotkey)  // ⌃⌥⌘K
                return
            }
            handler?(.key(code: code, down: true))

        case .keyUp:
            handler?(.key(code: UInt16(event.getIntegerValueField(.keyboardEventKeycode)), down: false))

        case .flagsChanged:
            let code = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            if code == 57 {  // caps lock only reports the toggle
                handler?(.key(code: code, down: true))
                return
            }
            guard let flag = Self.modifierFlags[code] else { return }
            let down = event.flags.contains(flag) && !heldModifiers.contains(code)
            if down { heldModifiers.insert(code) } else { heldModifiers.remove(code) }
            handler?(.key(code: code, down: down))

        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            handler?(.mouse(down: true, x: Self.screenX(event)))

        case .leftMouseUp, .rightMouseUp, .otherMouseUp:
            handler?(.mouse(down: false, x: Self.screenX(event)))

        default:
            break
        }
    }

    private static func screenX(_ event: CGEvent) -> Double {
        let b = CGDisplayBounds(CGMainDisplayID())
        guard b.width > 0 else { return 0.5 }
        return min(1, max(0, (event.location.x - b.minX) / b.width))
    }
}

private let tapCallback: CGEventTapCallBack = { _, type, event, refcon in
    if let refcon {
        Unmanaged<InputMonitor>.fromOpaque(refcon).takeUnretainedValue().handle(type, event)
    }
    return Unmanaged.passUnretained(event)
}
