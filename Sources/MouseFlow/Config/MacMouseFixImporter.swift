import Foundation

/// Maps the config.plist of an installed Mac Mouse Fix onto our schema.
enum MacMouseFixImporter {
    static let defaultURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/com.nuebling.mac-mouse-fix/config.plist")

    /// Returns `base` with scroll and button settings replaced, or nil when no config is readable.
    /// Pointer settings are left alone: the user's pointer feel must never change as a side effect.
    static func importConfig(into base: MouseFlowConfig, from url: URL = defaultURL) -> MouseFlowConfig? {
        guard let data = try? Data(contentsOf: url),
              let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        return apply(root, to: base)
    }

    static func apply(_ root: [String: Any], to base: MouseFlowConfig) -> MouseFlowConfig {
        var c = base
        if let s = root["Scroll"] as? [String: Any] {
            if let v = s["smooth"] as? String { c.scroll.smooth = ThreeLevel(lenient: v) }
            if let v = s["speed"] as? String { c.scroll.speed = ThreeLevel(lenient: v) }
            if let v = s["reverseDirection"] as? Bool { c.scroll.reverseDirection = v }
            if let v = s["trackpadSimulation"] as? Bool { c.scroll.trackpadSimulation = v }
            if let v = s["precise"] as? Bool { c.scroll.precise = v }
        }
        if let g = root["General"] as? [String: Any] {
            if let v = g["buttonKillSwitch"] as? Bool { c.general.buttonKillSwitch = v }
            if let v = g["scrollKillSwitch"] as? Bool { c.scroll.scrollKillSwitch = v }
            if let v = g["lockPointerDuringDrag"] as? Bool { c.general.lockPointerDuringDrag = v }
        }
        if let remaps = root["Remaps"] as? [[String: Any]] { c.remaps = mappings(from: remaps) }
        return c
    }

    private static func mappings(from remaps: [[String: Any]]) -> [ButtonMapping] {
        var byButton: [Int: ButtonMapping] = [:]
        for r in remaps {
            guard let effect = r["effect"] as? [String: Any] else { continue }
            if let t = r["trigger"] as? [String: Any], let button = t["button"] as? Int,
               let duration = t["duration"] as? String {
                let action = action(from: effect)
                guard !action.isNone else { continue }
                var m = byButton[button] ?? ButtonMapping(button: button)
                switch (duration, t["level"] as? Int ?? 1) {
                case ("click", 1): m.clickEffect = action
                case ("click", 2): m.doubleClickEffect = action
                case ("hold", 1): m.holdEffect = action
                default: continue
                }
                byButton[button] = m
                continue
            }
            let mods = r["modifiers"] as? [String: Any]
            guard let button = (mods?["buttonModifiers"] as? [[String: Any]])?.first?["button"] as? Int else { continue }
            var m = byButton[button] ?? ButtonMapping(button: button)
            if let raw = effect["modifiedDragType"] as? String, let d = DragEffect(rawValue: raw) {
                m.dragEffect = d
            } else if let raw = effect["modifiedScrollEffectModification"] as? String,
                      let s = ScrollModifier(rawValue: raw) {
                m.scrollModifier = s
            } else { continue }
            byButton[button] = m
        }
        return byButton.values.sorted { $0.button < $1.button }
    }

    private static func action(from effect: [String: Any]) -> ButtonAction {
        if effect["type"] as? String == "symbolicHotkey" {
            switch effect["variant"] as? Int {
            case 70: return ButtonAction(.lookUp)
            case 36: return ButtonAction(.showDesktop)
            case 32: return ButtonAction(.missionControl)
            case 33: return ButtonAction(.appExpose)
            case 160: return ButtonAction(.launchpad)
            case 79: return ButtonAction(.leftSpace)
            case 81: return ButtonAction(.rightSpace)
            default: return .none
            }
        }
        if let raw = effect["type"] as? String, let type = EffectType(rawValue: raw), type != .keyboardShortcut {
            return ButtonAction(type)
        }
        return .none
    }
}
