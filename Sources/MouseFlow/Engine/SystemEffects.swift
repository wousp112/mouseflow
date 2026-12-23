import AppKit
import CoreGraphics

/// Real implementation of the side effects: posts events into the login session.
final class SystemEffects: EffectPerforming {
    func post(_ event: CGEvent) {
        event.post(tap: .cgSessionEventTap)
    }

    func perform(_ action: ButtonAction) {
        switch action.type {
        case .none: break
        case .keyboardShortcut:
            if let s = action.shortcut { key(s.keyCode, s.flags) }
        case .primaryClick: click(button: 1)
        case .secondaryClick: click(button: 2)
        case .middleClick: click(button: 3)
        case .missionControl: symbolicHotKey(32) { self.key(126, .maskControl) }
        case .appExpose: symbolicHotKey(33) { self.key(125, .maskControl) }
        case .showDesktop: symbolicHotKey(36) { self.key(103, []) }
        case .launchpad: symbolicHotKey(160) { Self.openAppsLauncher() }
        case .lookUp: symbolicHotKey(70) { self.key(2, [.maskCommand, .maskControl]) }
        case .leftSpace: symbolicHotKey(79) { self.key(123, .maskControl) }
        case .rightSpace: symbolicHotKey(81) { self.key(124, .maskControl) }
        case .back: key(33, .maskCommand)
        case .forward: key(30, .maskCommand)
        case .smartZoom:
            if let e = GestureEvents.smartMagnify() { postTagged(e) }
        }
    }

    /// 1 = left, 2 = right, 3 = middle, 4+ = side buttons.
    func click(button: Int) {
        let types: (CGEventType, CGEventType, CGMouseButton)
        switch button {
        case 1: types = (.leftMouseDown, .leftMouseUp, .left)
        case 2: types = (.rightMouseDown, .rightMouseUp, .right)
        default: types = (.otherMouseDown, .otherMouseUp, .center)
        }
        let location = CGEvent(source: nil)?.location ?? .zero
        for type in [types.0, types.1] {
            guard let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: location,
                                  mouseButton: types.2) else { return }
            e.setIntegerValueField(.mouseEventButtonNumber, value: Int64(button - 1))
            e.setIntegerValueField(.mouseEventClickState, value: 1)
            postTagged(e)
        }
    }

    func setPointerLocked(_ locked: Bool) {
        CGAssociateMouseAndMouseCursorPosition(locked ? 0 : 1)
    }

    private func postTagged(_ event: CGEvent) {
        event.setIntegerValueField(.eventSourceUserData, value: ScrollEngine.magic)
        post(event)
    }

    // MARK: Keyboard

    /// Real keyboards set these flags on arrows and function keys, and system hotkeys check them.
    static func implicitFlags(for keyCode: UInt16) -> CGEventFlags {
        switch keyCode {
        case 123...126: return [.maskSecondaryFn, .maskNumericPad]
        case 96...101, 103, 105...107, 109, 111, 113...122: return .maskSecondaryFn
        default: return []
        }
    }

    private func key(_ keyCode: UInt16, _ flags: CGEventFlags) {
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: down) else { return }
            e.flags = flags.union(Self.implicitFlags(for: keyCode))
            postTagged(e)
        }
    }

    // MARK: Symbolic hotkeys

    private typealias GetHotKey = @convention(c) (
        Int32, UnsafeMutablePointer<UInt16>, UnsafeMutablePointer<UInt16>, UnsafeMutablePointer<UInt32>) -> Int32

    private static let getHotKey: GetHotKey? = {
        guard let lib = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let sym = dlsym(lib, "CGSGetSymbolicHotKeyValue") else { return nil }
        return unsafeBitCast(sym, to: GetHotKey.self)
    }()

    /// Replays whatever key combination the user has bound to a system feature.
    private func symbolicHotKey(_ id: Int32, fallback: () -> Void) {
        var char: UInt16 = 0, code: UInt16 = 0, mods: UInt32 = 0
        guard let get = Self.getHotKey, get(id, &char, &code, &mods) == 0, code != .max else {
            fallback()
            return
        }
        key(code, CGEventFlags(rawValue: UInt64(mods)))
    }

    /// Launchpad became Apps.app in macOS 26.
    private static func openAppsLauncher() {
        for path in ["/System/Applications/Apps.app", "/System/Applications/Launchpad.app"]
        where FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init())
            return
        }
    }
}
