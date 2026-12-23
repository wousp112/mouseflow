import AppKit
import XCTest
@testable import MouseFlow

final class ScrollEngineTests: XCTestCase {
    private var now = 100.0
    private var events: [CGEvent] = []
    private var engine: ScrollEngine!

    override func setUp() {
        now = 100
        events = []
        engine = ScrollEngine(usesTimer: false, clock: { [unowned self] in now })
        engine.settings = ScrollSettings(smooth: .medium, speed: .medium, reverseDirection: false)
        engine.output = { [unowned self] in events.append($0) }
    }

    private func scroll(_ dy: Double, dx: Double = 0, flags: CGEventFlags = [], _ mods: ScrollEngine.Modifiers = .init()) {
        engine.handle(dx: dx, dy: dy, flags: flags, mods: mods)
    }

    @discardableResult
    private func drain(fps: Double = 120) -> Int {
        var ticks = 0
        while engine.isActive && ticks < 2000 {
            now += 1 / fps
            engine.tick()
            ticks += 1
        }
        return ticks
    }

    private var phases: [Int64] { events.map { $0.getIntegerValueField(.scrollWheelEventScrollPhase) } }
    private var totalY: Double { events.reduce(0) { $0 + $1.getDoubleValueField(.scrollWheelEventPointDeltaAxis1) } }
    private var totalX: Double { events.reduce(0) { $0 + $1.getDoubleValueField(.scrollWheelEventPointDeltaAxis2) } }

    func testTotalDistanceMatchesCurveAtAnyRefreshRate() {
        for fps in [60.0, 100, 120, 144] {
            events = []
            scroll(3)
            drain(fps: fps)
            XCTAssertEqual(totalY, ScrollEngine.distance(lines: 3, smooth: .medium, speed: .medium), accuracy: 1, "\(fps) Hz")
        }
    }

    func testPhasesBeginChangeEnd() {
        scroll(3)
        drain()
        XCTAssertEqual(phases.first, 1)
        XCTAssertEqual(phases.last, 4)
        XCTAssertTrue(phases.dropFirst().dropLast().allSatisfy { $0 == 2 })
        XCTAssertGreaterThan(phases.count, 10)
        XCTAssertTrue(events.allSatisfy { $0.getIntegerValueField(.scrollWheelEventIsContinuous) == 1 })
        XCTAssertTrue(events.allSatisfy { $0.getIntegerValueField(.eventSourceUserData) == ScrollEngine.magic })
    }

    func testReverseDirection() {
        engine.settings.reverseDirection = true
        scroll(3)
        drain()
        XCTAssertLessThan(totalY, 0)
    }

    func testSpeedLevelsAreOrdered() {
        let d = ThreeLevel.allCases.map { ScrollEngine.distance(lines: 3, smooth: .medium, speed: $0) }
        XCTAssertEqual(d, d.sorted())
        XCTAssertLessThan(d[0], d[2])
    }

    func testSmootherLevelsTakeLonger() {
        let ticks = ThreeLevel.allCases.map { level -> Int in
            engine.settings.smooth = level
            scroll(3)
            return drain()
        }
        XCTAssertLessThan(ticks[0], ticks[1])
        XCTAssertLessThan(ticks[1], ticks[2])
    }

    func testSwiftAndPreciseModifiersScaleAndStripFlags() {
        scroll(3, flags: .maskControl, .init(swift: true))
        drain()
        let fast = totalY
        XCTAssertFalse(events[0].flags.contains(.maskControl))
        events = []
        scroll(3, flags: .maskAlternate, .init(precise: true))
        drain()
        let slow = totalY
        XCTAssertFalse(events[0].flags.contains(.maskAlternate))
        let normal = ScrollEngine.distance(lines: 3, smooth: .medium, speed: .medium)
        XCTAssertEqual(fast, normal * 2.6, accuracy: 1)
        XCTAssertEqual(slow, 3 * 10 * 0.35, accuracy: 1)
    }

    func testHorizontalModifierSwapsAxis() {
        scroll(3, flags: .maskShift, .init(horizontal: true))
        drain()
        XCTAssertEqual(totalY, 0)
        XCTAssertGreaterThan(totalX, 0)
        XCTAssertFalse(events[0].flags.contains(.maskShift))
    }

    func testZoomEmitsMagnifyGestures() throws {
        engine.settings.reverseDirection = true
        scroll(3, flags: .maskCommand, .init(zoom: true))
        drain()
        let ns = try events.map { try XCTUnwrap(NSEvent(cgEvent: $0)) }
        XCTAssertTrue(ns.allSatisfy { $0.type == .magnify })
        XCTAssertEqual(ns.first?.phase, .began)
        XCTAssertEqual(ns.last?.phase, .ended)
        XCTAssertEqual(ns.reduce(0) { $0 + $1.magnification }, 48.0 / 200, accuracy: 0.01)
    }

    func testSmartMagnifyIsRecognisedByAppKit() throws {
        let e = try XCTUnwrap(GestureEvents.smartMagnify().flatMap(NSEvent.init(cgEvent:)))
        XCTAssertEqual(e.type, .smartMagnify)
    }

    func testLineModeKeepsFullDistance() {
        engine.settings.trackpadSimulation = false
        scroll(5) // 5 * 10 * (1 + 0.2 * 5) = 100 px = 10 lines
        drain()
        XCTAssertEqual(events.reduce(0) { $0 + $1.getIntegerValueField(.scrollWheelEventDeltaAxis1) }, 10)
        XCTAssertTrue(events.allSatisfy { $0.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 })
    }

    func testTurningBackStopsOldMotion() {
        scroll(10)
        now += 1 / 120; engine.tick()
        events = []
        scroll(-1)
        drain()
        XCTAssertEqual(totalY, ScrollEngine.distance(lines: -1, smooth: .medium, speed: .medium), accuracy: 1)
    }

    func testCancelEndsGestureWithoutMovement() {
        scroll(10)
        now += 1 / 120; engine.tick()
        events = []
        engine.cancel()
        XCTAssertFalse(engine.isActive)
        XCTAssertEqual(phases, [4])
        XCTAssertEqual(totalY, 0)
    }

    func testRefreshRateIsReadPerAnimationAndClamped() {
        var rate = 120
        engine.refreshRate = { rate }
        scroll(1); drain()
        XCTAssertEqual(engine.currentRefreshRate, 120)
        rate = 60
        scroll(1); drain()
        XCTAssertEqual(engine.currentRefreshRate, 60)
        rate = 0
        scroll(1); drain()
        XCTAssertEqual(engine.currentRefreshRate, 30)
    }

    func testRealTimerStopsWhenIdle() {
        let live = ScrollEngine()
        live.settings = ScrollSettings(smooth: .low)
        XCTAssertFalse(live.isTimerRunning)
        live.handle(dx: 0, dy: 1, flags: [], mods: .init())
        XCTAssertTrue(live.isTimerRunning)
        let idle = expectation(for: NSPredicate { _, _ in !live.isActive }, evaluatedWith: nil)
        wait(for: [idle], timeout: 5)
        XCTAssertFalse(live.isTimerRunning)
        XCTAssertGreaterThan(live.framesPosted, 5)
    }
}
