import CoreGraphics
import XCTest
@testable import MouseFlow

final class ConfigTests: XCTestCase {
    private var dir: URL!
    private var fileURL: URL { dir.appendingPathComponent("MouseFlow/config.json") }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    func testExistingConfigIsKeptAndMissingKeysUseDefaults() throws {
        try Data(#"{"general":{"launchAtLogin":false}}"#.utf8).write(to: fileURL)
        let store = ConfigStore(fileURL: fileURL)
        XCTAssertEqual(store.origin, .existing)
        XCTAssertFalse(store.config.general.launchAtLogin, "the user's choice must not be overridden")
        XCTAssertEqual(store.config.scroll, ScrollSettings())
    }

    func testDefaultsWithoutAnyFile() {
        let store = ConfigStore(fileURL: fileURL)
        XCTAssertEqual(store.origin, .defaults)
        XCTAssertTrue(store.config.general.launchAtLogin)
        XCTAssertTrue(store.config.pointer.useSystemAcceleration)
        XCTAssertTrue(store.config.remaps.isEmpty)
    }

    func testUnreadableConfigIsBackedUp() throws {
        try Data("{broken".utf8).write(to: fileURL)
        XCTAssertEqual(ConfigStore(fileURL: fileURL).origin, .recovered)
        let files = try FileManager.default.contentsOfDirectory(atPath: fileURL.deletingLastPathComponent().path)
        XCTAssertTrue(files.contains { $0.hasPrefix("config.unreadable-") })
    }

    func testOnChangeFiresOnlyForRealChanges() {
        let store = ConfigStore(fileURL: fileURL)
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
