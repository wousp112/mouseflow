import CoreGraphics
import Foundation

// MARK: - Scroll

enum ThreeLevel: String, Codable, CaseIterable, Identifiable {
    case low, medium, high

    var id: String { rawValue }

    /// Mac Mouse Fix writes "regular" for the middle setting.
    init(lenient raw: String) {
        switch raw.lowercased() {
        case "low": self = .low
        case "high": self = .high
        default: self = .medium
        }
    }

    init(from decoder: Decoder) throws {
        self.init(lenient: try decoder.singleValueContainer().decode(String.self))
    }

    var label: String {
        switch self {
        case .low: return "低"
        case .medium: return "中"
        case .high: return "高"
        }
    }
}

struct ScrollSettings: Codable, Equatable {
    var smooth: ThreeLevel = .medium
    var speed: ThreeLevel = .medium
    var reverseDirection = true
    var trackpadSimulation = true
    var precise = false
    var scrollKillSwitch = false
    var swiftModifier = true
    var preciseModifier = true
    var horizontalModifier = true
    var zoomModifier = true
}

struct PointerSettings: Codable, Equatable {
    var acceleration = 0.6875
    var sensitivity = 1.0
    var useSystemAcceleration = true
}

struct GeneralSettings: Codable, Equatable {
    var showMenuBarItem = true
    var buttonKillSwitch = false
    var lockPointerDuringDrag = false
    var launchAtLogin = true
}

// MARK: - Buttons

enum EffectType: String, Codable, CaseIterable, Identifiable {
    case none
    case keyboardShortcut
    case middleClick, primaryClick, secondaryClick
    case missionControl, appExpose, showDesktop, launchpad
    case smartZoom, lookUp
    case back, forward
    case leftSpace, rightSpace

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: return "默认（不改变）"
        case .keyboardShortcut: return "自定义快捷键"
        case .middleClick: return "点击中键"
        case .primaryClick: return "点击主键"
        case .secondaryClick: return "点击辅键"
        case .missionControl: return "调度中心"
        case .appExpose: return "应用程序窗口"
        case .showDesktop: return "显示桌面"
        case .launchpad: return "启动台 / 应用程序"
        case .smartZoom: return "智能缩放"
        case .lookUp: return "查询与快速查看"
        case .back: return "后退"
        case .forward: return "前进"
        case .leftSpace: return "切换到左侧空间"
        case .rightSpace: return "切换到右侧空间"
        }
    }
}

enum DragEffect: String, Codable, CaseIterable, Identifiable {
    case none, threeFingerSwipe, twoFingerSwipe

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: return "无"
        case .threeFingerSwipe: return "空间与调度中心"
        case .twoFingerSwipe: return "滚动与导航"
        }
    }
}

enum ScrollModifier: String, Codable, CaseIterable, Identifiable {
    case none, zoom, fourFingerPinch, spaces, horizontal, swift, precise

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: return "无"
        case .zoom: return "放大或缩小"
        case .fourFingerPinch: return "桌面与启动台"
        case .spaces: return "切换空间"
        case .horizontal: return "水平滚动"
        case .swift: return "快速滚动"
        case .precise: return "精准滚动"
        }
    }
}

struct KeyShortcut: Codable, Equatable {
    enum Modifier: String, Codable, CaseIterable, Identifiable {
        case control, option, shift, command

        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .control: return "⌃"
            case .option: return "⌥"
            case .shift: return "⇧"
            case .command: return "⌘"
            }
        }

        var flag: CGEventFlags {
            switch self {
            case .control: return .maskControl
            case .option: return .maskAlternate
            case .shift: return .maskShift
            case .command: return .maskCommand
            }
        }
    }

    let keyCode: UInt16
    /// Always unique and in canonical ⌃⌥⇧⌘ order.
    let modifiers: [Modifier]

    init(keyCode: UInt16, modifiers: [Modifier]) {
        self.keyCode = keyCode
        self.modifiers = Modifier.allCases.filter(modifiers.contains)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(keyCode: try c.decode(UInt16.self, forKey: .keyCode),
                  modifiers: try c.decode([Modifier].self, forKey: .modifiers))
    }

    var flags: CGEventFlags {
        modifiers.reduce(into: CGEventFlags()) { $0.insert($1.flag) }
    }

    var label: String {
        modifiers.map(\.symbol).joined() + KeyNames.name(for: keyCode)
    }
}

struct ButtonAction: Codable, Equatable {
    var type: EffectType
    var shortcut: KeyShortcut?

    init(_ type: EffectType, shortcut: KeyShortcut? = nil) {
        self.type = type
        self.shortcut = shortcut
    }

    static let none = ButtonAction(.none)

    /// Accepts both our object form and MMFClone's bare string form.
    init(from decoder: Decoder) throws {
        if let raw = try? decoder.singleValueContainer().decode(String.self) {
            self.init(EffectType(rawValue: raw) ?? .none)
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try c.decode(EffectType.self, forKey: .type),
                  shortcut: try c.decodeIfPresent(KeyShortcut.self, forKey: .shortcut))
    }

    var isNone: Bool { type == .none }
}

struct ButtonMapping: Codable, Identifiable, Equatable {
    var id = UUID()
    /// 1 = left, 2 = right, 3 = middle, 4+ = side buttons.
    var button: Int
    var clickEffect = ButtonAction.none
    var doubleClickEffect = ButtonAction.none
    var holdEffect = ButtonAction.none
    var dragEffect = DragEffect.none
    var scrollModifier = ScrollModifier.none

    /// False when nothing is configured: the button is then left to the system.
    var isActive: Bool {
        !clickEffect.isNone || !doubleClickEffect.isNone || !holdEffect.isNone
            || dragEffect != .none || scrollModifier != .none
    }
}

// MARK: - Per-app rules

struct AppProfile: Codable, Identifiable, Equatable {
    var bundleID: String
    var name: String
    /// Pass every wheel / button event through untouched while this app is frontmost.
    var bypass = false
    /// nil = follow the global setting.
    var smooth: ThreeLevel?
    var speed: ThreeLevel?
    var reverseDirection: Bool?

    var id: String { bundleID }

    var summary: String {
        if bypass { return "直通" }
        var parts: [String] = []
        if let smooth { parts.append("平滑度 \(smooth.label)") }
        if let speed { parts.append("速度 \(speed.label)") }
        if let reverseDirection { parts.append(reverseDirection ? "反向" : "不反向") }
        return parts.isEmpty ? "跟随全局" : parts.joined(separator: " · ")
    }
}

struct EffectiveProfile: Equatable {
    var scroll: ScrollSettings
    var bypass = false
    var matched: AppProfile?
}

// MARK: - Root

struct MouseFlowConfig: Codable, Equatable {
    var general = GeneralSettings()
    var scroll = ScrollSettings()
    var pointer = PointerSettings()
    var remaps: [ButtonMapping] = []
    var appProfiles: [AppProfile] = []

    func effective(for bundleID: String?) -> EffectiveProfile {
        guard let bundleID, let p = appProfiles.first(where: { $0.bundleID == bundleID }) else {
            return EffectiveProfile(scroll: scroll)
        }
        var s = scroll
        if let v = p.smooth { s.smooth = v }
        if let v = p.speed { s.speed = v }
        if let v = p.reverseDirection { s.reverseDirection = v }
        return EffectiveProfile(scroll: s, bypass: p.bypass, matched: p)
    }

    mutating func setBypass(_ on: Bool, bundleID: String, name: String) {
        if let i = appProfiles.firstIndex(where: { $0.bundleID == bundleID }) {
            appProfiles[i].bypass = on
            // Drop rules that no longer do anything.
            if !on && appProfiles[i].summary == "跟随全局" { appProfiles.remove(at: i) }
        } else if on {
            appProfiles.append(AppProfile(bundleID: bundleID, name: name, bypass: true))
        }
    }
}

// MARK: - Lenient decoding (missing keys fall back to defaults)

private extension KeyedDecodingContainer {
    func read<T: Decodable>(_ key: Key, into value: inout T) throws {
        if let v = try decodeIfPresent(T.self, forKey: key) { value = v }
    }
}

extension ScrollSettings {
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try c.read(.smooth, into: &smooth)
        try c.read(.speed, into: &speed)
        try c.read(.reverseDirection, into: &reverseDirection)
        try c.read(.trackpadSimulation, into: &trackpadSimulation)
        try c.read(.precise, into: &precise)
        try c.read(.scrollKillSwitch, into: &scrollKillSwitch)
        try c.read(.swiftModifier, into: &swiftModifier)
        try c.read(.preciseModifier, into: &preciseModifier)
        try c.read(.horizontalModifier, into: &horizontalModifier)
        try c.read(.zoomModifier, into: &zoomModifier)
    }
}

extension PointerSettings {
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try c.read(.acceleration, into: &acceleration)
        try c.read(.sensitivity, into: &sensitivity)
        try c.read(.useSystemAcceleration, into: &useSystemAcceleration)
    }
}

extension GeneralSettings {
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try c.read(.showMenuBarItem, into: &showMenuBarItem)
        try c.read(.buttonKillSwitch, into: &buttonKillSwitch)
        try c.read(.lockPointerDuringDrag, into: &lockPointerDuringDrag)
        try c.read(.launchAtLogin, into: &launchAtLogin)
    }
}

extension ButtonMapping {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(button: try c.decode(Int.self, forKey: .button))
        try c.read(.id, into: &id)
        try c.read(.clickEffect, into: &clickEffect)
        try c.read(.doubleClickEffect, into: &doubleClickEffect)
        try c.read(.holdEffect, into: &holdEffect)
        try c.read(.dragEffect, into: &dragEffect)
        try c.read(.scrollModifier, into: &scrollModifier)
    }
}

extension AppProfile {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decode(String.self, forKey: .bundleID)
        self.init(bundleID: id, name: try c.decodeIfPresent(String.self, forKey: .name) ?? id)
        try c.read(.bypass, into: &bypass)
        smooth = try c.decodeIfPresent(ThreeLevel.self, forKey: .smooth)
        speed = try c.decodeIfPresent(ThreeLevel.self, forKey: .speed)
        reverseDirection = try c.decodeIfPresent(Bool.self, forKey: .reverseDirection)
    }
}

extension MouseFlowConfig {
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try c.read(.general, into: &general)
        try c.read(.scroll, into: &scroll)
        try c.read(.pointer, into: &pointer)
        try c.read(.remaps, into: &remaps)
        try c.read(.appProfiles, into: &appProfiles)
    }
}
