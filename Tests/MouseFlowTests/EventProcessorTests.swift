import CoreGraphics
import XCTest
@testable import MouseFlow

private final class Recorder: EffectPerforming {
    var actions: [ButtonAction] = []
    var clicks: [Int] = []
    var locks: [Bool] = []
    var posted: [CGEvent] = []
    func perform(_ action: ButtonAction) { actions.append(action) }
    func click(button: Int) { clicks.append(button) }
    func setPointerLocked(_ locked: Bool) { locks.append(locked) }
    func post(_ event: CGEvent) { posted.append(event) }
}

final class EventProcessorTests: XCTestCase {
    private var now = 100.0
    private var effects: Recorder!
    private var engine: ScrollEngine!
    private var processor: EventProcessor!

    override func setUp() {
        now = 100
        effects = Recorder()
        engine = ScrollEngine(usesTimer: false, clock: { [unowned self] in now })
        processor = EventProcessor(engine: engine, effects: effects, clock: { [unowned self] in now })
    }

    // MARK: Helpers

    private func wheel(_ dy: Int32, flags: CGEventFlags = []) -> CGEvent {
        let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: dy, wheel2: 0, wheel3: 0)!
        e.flags = flags
        return e
    }

    private func mouse(_ type: CGEventType, button: Int = 1, dx: Double = 0, dy: Double = 0) -> CGEvent {
        let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: 300, y: 200), mouseButton: .center)!
        e.setIntegerValueField(.mouseEventButtonNumber, value: Int64(button - 1))
        e.setDoubleValueField(.mouseEventDeltaX, value: dx)
        e.setDoubleValueField(.mouseEventDeltaY, value: dy)
        return e
    }

    private func send(_ e: CGEvent) -> EventProcessor.Verdict { processor.handle(type: e.type, event: e) }

    @discardableResult
    private func press(_ button: Int, for duration: Double = 0.05) -> [EventProcessor.Verdict] {
        let down = send(mouse(.otherMouseDown, button: button))
        now += duration
        return [down, send(mouse(.otherMouseUp, button: button))]
    }

    private func drain() {
        while engine.isActive { now += 1.0 / 120; engine.tick() }
    }

    // MARK: Pointer safety

    func testSystemAccelerationLeavesPointerEventsUntouched() {
        var c = MouseFlowConfig()
        c.pointer = PointerSettings(acceleration: 2, sensitivity: 3, useSystemAcceleration: true)
        c.remaps = [ButtonMapping(button: 4, clickEffect: ButtonAction(.back), dragEffect: .threeFingerSwipe)]
        processor.update(config: c, frontmost: nil)
        XCTAssertFalse(processor.needsMotion, "pointer movement must not even be tapped")
        for type in [CGEventType.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged] {
            let e = mouse(type, dx: 12, dy: -7)
            let before = e.data! as Data
            XCTAssertEqual(send(e), .pass)
            XCTAssertEqual(e.data! as Data, before, "event bytes must be identical")
        }
        XCTAssertTrue(effects.posted.isEmpty)
    }

    func testOwnAccelerationScalesOnlyWhenEnabled() {
        var c = MouseFlowConfig()
        c.pointer = PointerSettings(acceleration: 0, sensitivity: 2, useSystemAcceleration: false)
        processor.update(config: c, frontmost: nil)
        XCTAssertTrue(processor.needsMotion)
        XCTAssertEqual(send(mouse(.mouseMoved, dx: 10)), .swallow)
        XCTAssertEqual(effects.posted.first?.location.x, 310)
    }

    // MARK: Scroll

    func testWheelIsReplacedBySmoothEvents() {
        processor.update(config: MouseFlowConfig(), frontmost: nil)
        XCTAssertEqual(send(wheel(3)), .swallow)
        drain()
        XCTAssertGreaterThan(effects.posted.count, 10)
        XCTAssertTrue(effects.posted.allSatisfy { send($0) == .pass }, "own events must pass")
        XCTAssertEqual(processor.stats.wheelEvents, 1)
    }

    func testTrackpadEventsPass() {
        processor.update(config: MouseFlowConfig(), frontmost: nil)
        let e = wheel(3)
        e.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        XCTAssertEqual(send(e), .pass)
        XCTAssertFalse(engine.isActive)
    }

    func testKillSwitchPasses() {
        var c = MouseFlowConfig()
        c.scroll.scrollKillSwitch = true
        processor.update(config: c, frontmost: nil)
        XCTAssertEqual(send(wheel(3)), .pass)
    }

    func testBypassAppPassesEverythingUntouched() {
        var c = MouseFlowConfig()
        c.pointer.useSystemAcceleration = false
        c.remaps = [ButtonMapping(button: 4, clickEffect: ButtonAction(.back))]
        c.appProfiles = [AppProfile(bundleID: "game", name: "Game", bypass: true)]
        processor.update(config: c, frontmost: "game")
        XCTAssertFalse(processor.needsMotion)
        for e in [wheel(3), mouse(.otherMouseDown, button: 4), mouse(.otherMouseUp, button: 4), mouse(.mouseMoved, dx: 9)] {
            let before = e.data! as Data
            XCTAssertEqual(send(e), .pass)
            XCTAssertEqual(e.data! as Data, before)
        }
        XCTAssertTrue(effects.actions.isEmpty)
        processor.update(config: c, frontmost: "other")
        XCTAssertEqual(send(wheel(3)), .swallow)
    }

    func testSwitchingToBypassAppStopsRunningScroll() {
        var c = MouseFlowConfig()
        c.appProfiles = [AppProfile(bundleID: "game", name: "Game", bypass: true)]
        processor.update(config: c, frontmost: "other")
        _ = send(wheel(10))
        XCTAssertTrue(engine.isActive)
        processor.update(config: c, frontmost: "game")
        XCTAssertFalse(engine.isActive)
    }

    func testPerAppOverrideReachesEngine() {
        var c = MouseFlowConfig()
        c.appProfiles = [AppProfile(bundleID: "a", name: "A", smooth: .high, speed: .high, reverseDirection: false)]
        processor.update(config: c, frontmost: "a")
        _ = send(wheel(1))
        XCTAssertEqual(engine.settings.speed, .high)
        XCTAssertEqual(engine.settings.smooth, .high)
        XCTAssertFalse(engine.settings.reverseDirection)
    }

    // MARK: Buttons

    func testUnmappedButtonPasses() {
        processor.update(config: MouseFlowConfig(), frontmost: nil)
        XCTAssertEqual(press(4), [.pass, .pass])
    }

    func testDoubleClickShortcut() {
        let shortcut = ButtonAction(.keyboardShortcut, shortcut: KeyShortcut(keyCode: 13, modifiers: [.command]))
        var c = MouseFlowConfig()
        c.remaps = [ButtonMapping(button: 4, clickEffect: ButtonAction(.back), doubleClickEffect: shortcut)]
        processor.update(config: c, frontmost: nil)
        XCTAssertEqual(press(4), [.swallow, .swallow])
        XCTAssertTrue(effects.actions.isEmpty)
        now += 0.05
        press(4)
        XCTAssertEqual(effects.actions, [shortcut])
        now += 1
        press(4)
        now += 1
        processor.advanceDeadlines()
        XCTAssertEqual(effects.actions, [shortcut, ButtonAction(.back)])
    }

    func testDefaultClickIsReplayed() {
        var c = MouseFlowConfig()
        c.remaps = [ButtonMapping(button: 3, dragEffect: .twoFingerSwipe)]
        processor.update(config: c, frontmost: nil)
        press(3)
        XCTAssertEqual(effects.clicks, [3])
    }

    func testReleaseIsSwallowedAfterRulesChangeMidPress() {
        var c = MouseFlowConfig()
        c.remaps = [ButtonMapping(button: 4, clickEffect: ButtonAction(.back))]
        c.appProfiles = [AppProfile(bundleID: "game", name: "Game", bypass: true)]
        processor.update(config: c, frontmost: nil)
        XCTAssertEqual(send(mouse(.otherMouseDown, button: 4)), .swallow)
        processor.update(config: c, frontmost: "game")
        XCTAssertEqual(send(mouse(.otherMouseUp, button: 4)), .swallow)
    }

    func testDragSwipeFiresOnceAndMotionIsReleased() {
        var c = MouseFlowConfig()
        c.general.lockPointerDuringDrag = true
        c.remaps = [ButtonMapping(button: 4, dragEffect: .threeFingerSwipe)]
        processor.update(config: c, frontmost: nil)
        _ = send(mouse(.otherMouseDown, button: 4))
        XCTAssertTrue(processor.needsMotion)
        for _ in 0..<10 { XCTAssertEqual(send(mouse(.otherMouseDragged, button: 4, dy: -20)), .swallow) }
        _ = send(mouse(.otherMouseUp, button: 4))
        XCTAssertEqual(effects.actions, [ButtonAction(.missionControl)])
        XCTAssertEqual(effects.locks, [true, false])
        XCTAssertTrue(effects.clicks.isEmpty)
        XCTAssertFalse(processor.needsMotion)
    }

    func testHeldButtonTurnsScrollIntoSpacesOncePerInterval() {
        var c = MouseFlowConfig()
        c.remaps = [ButtonMapping(button: 5, scrollModifier: .spaces)] // the only thing configured
        processor.update(config: c, frontmost: nil)
        _ = send(mouse(.otherMouseDown, button: 5))
        for _ in 0..<5 { XCTAssertEqual(send(wheel(1)), .swallow); now += 0.02 }
        _ = send(mouse(.otherMouseUp, button: 5))
        XCTAssertEqual(effects.actions, [ButtonAction(.leftSpace)])
        XCTAssertTrue(effects.clicks.isEmpty)
        XCTAssertFalse(engine.isActive)
    }

    func testResetReleasesPointerLock() {
        var c = MouseFlowConfig()
        c.general.lockPointerDuringDrag = true
        c.remaps = [ButtonMapping(button: 4, dragEffect: .twoFingerSwipe)]
        processor.update(config: c, frontmost: nil)
        _ = send(mouse(.otherMouseDown, button: 4))
        _ = send(mouse(.otherMouseDragged, button: 4, dx: 20))
        processor.reset()
        XCTAssertEqual(effects.locks, [true, false])
        XCTAssertFalse(engine.isActive)
    }
}
