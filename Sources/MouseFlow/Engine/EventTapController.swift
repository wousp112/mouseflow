import AppKit
import CoreGraphics

/// Owns the two HID event taps:
///  - main: wheel + extra buttons, always on while authorised
///  - motion: pointer movement, enabled only while something needs it
final class EventTapController {
    let processor: EventProcessor
    private let effects = SystemEffects()

    private var mainTap: CFMachPort?
    private var motionTap: CFMachPort?
    private var sources: [CFRunLoopSource] = []

    /// Called when macOS disables a tap because the permission was revoked.
    var onPermissionLost: (() -> Void)?

    var isInstalled: Bool { mainTap != nil }
    var isMotionTapEnabled: Bool { motionTap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    init() {
        let engine = ScrollEngine()
        engine.refreshRate = Displays.refreshRateUnderPointer
        processor = EventProcessor(engine: engine, effects: effects)
        processor.onMotionNeedChanged = { [weak self] in self?.setMotionTap(enabled: $0) }
    }

    @discardableResult
    func install() -> Bool {
        guard mainTap == nil else { return true }
        guard let main = makeTap([.scrollWheel, .otherMouseDown, .otherMouseUp]),
              let motion = makeTap([.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged])
        else {
            uninstall()
            NSLog("MouseFlow: creating the event tap failed")
            return false
        }
        mainTap = main
        motionTap = motion
        CGEvent.tapEnable(tap: motion, enable: processor.needsMotion)
        return true
    }

    func uninstall() {
        for tap in [mainTap, motionTap].compactMap({ $0 }) {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        for s in sources { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes) }
        sources = []
        mainTap = nil
        motionTap = nil
        processor.reset()
    }

    private func makeTap(_ types: [CGEventType]) -> CFMachPort? {
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                let controller = Unmanaged<EventTapController>.fromOpaque(refcon!).takeUnretainedValue()
                return controller.handle(type: type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()),
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        else { return nil }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        sources.append(source)
        return tap
    }

    private func setMotionTap(enabled: Bool) {
        guard let motionTap, CGEvent.tapIsEnabled(tap: motionTap) != enabled else { return }
        CGEvent.tapEnable(tap: motionTap, enable: enabled)
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // Also sent when we switch the motion tap off ourselves; only restore what should be on.
            if AXIsProcessTrusted() {
                if let mainTap { CGEvent.tapEnable(tap: mainTap, enable: true) }
                setMotionTap(enabled: processor.needsMotion)
            } else {
                DispatchQueue.main.async { [weak self] in self?.onPermissionLost?() }
            }
            return Unmanaged.passUnretained(event)
        }
        return processor.handle(type: type, event: event) == .pass ? Unmanaged.passUnretained(event) : nil
    }
}
