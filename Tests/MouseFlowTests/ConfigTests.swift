import CoreGraphics
import XCTest
@testable import MouseFlow

final class ConfigTests: XCTestCase {
    private var dir: URL!
    private var newURL: URL { dir.appendingPathComponent("MouseFlow/config.json") }
    private var legacyURL: URL { dir.appendingPathComponent("MMFClone/config.json") }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        for u in [newURL, legacyURL] {
            try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
    }

    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    private let legacy = """
    {"general":{"buttonKillSwitch":false,"launchAtLogin":false,"lockPointerDuringDrag":false,"showMenuBarItem":true},
     "pointer":{"acceleration":0.6875,"sensitivity":1,"useSystemAcceleration":true},
     "remaps":[{"id":"6D1C8E0E-5C0B-4B1A-9C55-0B8F0B8B7E11","button":4,"clickEffect":"back","holdEffect":"none",
                "dragEffect":"threeFingerSwipe","scrollModifier":"zoom"}],
     "scroll":{"horizontalModifier":true,"precise":true,"preciseModifier":true,"reverseDirection":true,
               "scrollKillSwitch":false,"smooth":"medium","speed":"low","swiftModifier":true,
               "trackpadSimulation":true,"zoomModifier":true}}
    """

    func testMigratesLegacyConfigAndForcesLaunchAtLogin() throws {
        try Data(legacy.utf8).write(to: legacyURL)
        let store = ConfigStore(fileURL: newURL, legacyURL: legacyURL)
        XCTAssertEqual(store.origin, .migrated)
        let c = store.config
        XCTAssertTrue(c.general.launchAtLogin)
        XCTAssertTrue(c.pointer.useSystemAcceleration)
        XCTAssertEqual(c.pointer.sensitivity, 1)
        XCTAssertEqual(c.scroll, ScrollSettings(smooth: .medium, speed: .low, precise: true))
        XCTAssertEqual(c.remaps.count, 1)
        XCTAssertEqual(c.remaps[0].clickEffect, ButtonAction(.back))
        XCTAssertEqual(c.remaps[0].dragEffect, .threeFingerSwipe)
        XCTAssertEqual(c.remaps[0].scrollModifier, .zoom)
        // Written to disk, legacy file untouched.
        XCTAssertEqual(try JSONDecoder().decode(MouseFlowConfig.self, from: Data(contentsOf: newURL)), c)
        XCTAssertEqual(try String(contentsOf: legacyURL, encoding: .utf8), legacy)
    }

    func testExistingConfigWinsOverLegacy() throws {
        try Data(legacy.utf8).write(to: legacyURL)
        try Data(#"{"general":{"launchAtLogin":false}}"#.utf8).write(to: newURL)
        let store = ConfigStore(fileURL: newURL, legacyURL: legacyURL)
        XCTAssertEqual(store.origin, .existing)
        XCTAssertFalse(store.config.general.launchAtLogin, "the user's later choice must not be overridden")
        XCTAssertEqual(store.config.scroll, ScrollSettings())
    }

    func testDefaultsWithoutAnyFile() {
        let store = ConfigStore(fileURL: newURL, legacyURL: legacyURL)
        XCTAssertEqual(store.origin, .defaults)
        XCTAssertTrue(store.config.general.launchAtLogin)
        XCTAssertTrue(store.config.pointer.useSystemAcceleration)
        XCTAssertTrue(store.config.remaps.isEmpty)
    }

    func testUnreadableConfigIsBackedUp() throws {
        try Data("{broken".utf8).write(to: newURL)
        XCTAssertEqual(ConfigStore(fileURL: newURL, legacyURL: nil).origin, .recovered)
        let files = try FileManager.default.contentsOfDirectory(atPath: newURL.deletingLastPathComponent().path)
        XCTAssertTrue(files.contains { $0.hasPrefix("config.unreadable-") })
    }

    func testOnChangeFiresOnlyForRealChanges() {
        let store = ConfigStore(fileURL: newURL, legacyURL: nil)
        var calls = 0
        store.onChange = { _, _ in calls += 1 }
        store.config = store.config
        XCTAssertEqual(calls, 0)
        store.config.scroll.speed = .high
        XCTAssertEqual(calls, 1)
    }

    // MARK: Custom shortcut

    func testShortcutRoundTrip() throws {
        let action = ButtonAction(.keyboardShortcut, shortcut: KeyShortcut(keyCode: 33, modifiers: [.command, .shift]))
        let json = try JSONEncoder().encode(action)
        XCTAssertEqual(try JSONDecoder().decode(ButtonAction.self, from: json), action)
        let text = String(decoding: json, as: UTF8.self)
        XCTAssertTrue(text.contains(#"["shift","command"]"#), text)
    }

    func testShortcutLabelFlagsAndOrder() {
        let s = KeyShortcut(keyCode: 33, modifiers: [.command, .control, .command])
        XCTAssertEqual(s.label, "⌃⌘[")
        XCTAssertEqual(s.flags, [.maskControl, .maskCommand])
        XCTAssertEqual(KeyShortcut(keyCode: 13, modifiers: [.command]).label, "⌘W")
    }

    func testActionDecodesLegacyString() throws {
        let actions = try JSONDecoder().decode([ButtonAction].self, from: Data(#"["smartZoom","unknown"]"#.utf8))
        XCTAssertEqual(actions, [ButtonAction(.smartZoom), .none])
    }

    // MARK: Per-app profiles

    func testProfileResolution() {
        var c = MouseFlowConfig()
        c.scroll.speed = .low
        c.scroll.precise = true
        c.appProfiles = [AppProfile(bundleID: "game", name: "Game", bypass: true),
                         AppProfile(bundleID: "editor", name: "Editor", speed: .high, reverseDirection: false)]
        XCTAssertEqual(c.effective(for: nil), EffectiveProfile(scroll: c.scroll))
        XCTAssertEqual(c.effective(for: "other"), EffectiveProfile(scroll: c.scroll))
        XCTAssertTrue(c.effective(for: "game").bypass)
        let e = c.effective(for: "editor")
        XCTAssertFalse(e.bypass)
        XCTAssertEqual(e.scroll.speed, .high)
        XCTAssertFalse(e.scroll.reverseDirection)
        XCTAssertEqual(e.scroll.smooth, c.scroll.smooth)
        XCTAssertTrue(e.scroll.precise, "settings without an override follow the global value")
    }

    func testProfileDecodesWithMissingKeys() throws {
        let json = #"{"appProfiles":[{"bundleID":"a","speed":"high"}]}"#
        let c = try JSONDecoder().decode(MouseFlowConfig.self, from: Data(json.utf8))
        XCTAssertEqual(c.appProfiles, [AppProfile(bundleID: "a", name: "a", speed: .high)])
    }

    func testBypassToggleKeepsOverridesAndDropsEmptyRules() {
        var c = MouseFlowConfig()
        c.setBypass(true, bundleID: "a", name: "A")
        XCTAssertTrue(c.effective(for: "a").bypass)
        c.setBypass(false, bundleID: "a", name: "A")
        XCTAssertTrue(c.appProfiles.isEmpty)

        c.appProfiles = [AppProfile(bundleID: "b", name: "B", speed: .high)]
        c.setBypass(true, bundleID: "b", name: "B")
        c.setBypass(false, bundleID: "b", name: "B")
        XCTAssertEqual(c.appProfiles.first?.speed, .high)
    }

    // MARK: Mac Mouse Fix import

    func testMacMouseFixImport() {
        var base = MouseFlowConfig()
        base.appProfiles = [AppProfile(bundleID: "x", name: "X", bypass: true)]
        let root: [String: Any] = [
            "Scroll": ["smooth": "regular", "speed": "low"],
            "Pointer": ["useSystemAcceleration": false, "sensitivity": 2.0],
            "Remaps": [
                ["trigger": ["button": 4, "level": 1, "duration": "click"], "effect": ["type": "symbolicHotkey", "variant": 32]],
                ["trigger": ["button": 4, "level": 2, "duration": "click"], "effect": ["type": "smartZoom"]],
                ["modifiers": ["buttonModifiers": [["button": 5, "level": 1]]], "trigger": "dragTrigger",
                 "effect": ["modifiedDragType": "twoFingerSwipe"]]
            ]
        ]
        let c = MacMouseFixImporter.apply(root, to: base)
        XCTAssertEqual(c.scroll.smooth, .medium)
        XCTAssertEqual(c.scroll.speed, .low)
        XCTAssertEqual(c.pointer, base.pointer)
        XCTAssertEqual(c.appProfiles, base.appProfiles)
        XCTAssertEqual(c.remaps.map(\.button), [4, 5])
        XCTAssertEqual(c.remaps[0].clickEffect, ButtonAction(.missionControl))
        XCTAssertEqual(c.remaps[0].doubleClickEffect, ButtonAction(.smartZoom))
        XCTAssertEqual(c.remaps[1].dragEffect, .twoFingerSwipe)
    }
}
