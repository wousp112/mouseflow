import XCTest
@testable import MouseFlow

final class ButtonMachineTests: XCTestCase {
    private func machine(double: Bool = false, hold: Bool = false, drag: Bool = false) -> ButtonMachine {
        ButtonMachine(mapping: ButtonMapping(
            button: 4, clickEffect: ButtonAction(.back),
            doubleClickEffect: double ? ButtonAction(.forward) : .none,
            holdEffect: hold ? ButtonAction(.lookUp) : .none,
            dragEffect: drag ? .threeFingerSwipe : .none), doubleClickWindow: 0.3)
    }

    func testClickIsImmediateWithoutDoubleClick() {
        var m = machine()
        XCTAssertEqual(m.down(at: 0), [])
        XCTAssertEqual(m.up(at: 0.05), [.click])
        XCTAssertNil(m.deadline)
        XCTAssertTrue(m.isIdle)
    }

    func testDoubleClick() {
        var m = machine(double: true)
        _ = m.down(at: 0)
        XCTAssertEqual(m.up(at: 0.05), [])
        XCTAssertEqual(m.down(at: 0.2), [])
        XCTAssertEqual(m.up(at: 0.25), [.doubleClick])
        XCTAssertTrue(m.isIdle)
    }

    func testSingleClickFiresOnceWindowCloses() {
        var m = machine(double: true)
        _ = m.down(at: 0)
        _ = m.up(at: 0.05)
        XCTAssertEqual(m.deadline!, 0.35, accuracy: 1e-9)
        XCTAssertEqual(m.advance(to: 0.34), [])
        XCTAssertEqual(m.advance(to: 0.36), [.click])
        XCTAssertEqual(m.advance(to: 1), [])
    }

    func testLateSecondPressIsTwoSingleClicks() {
        var m = machine(double: true)
        _ = m.down(at: 0)
        _ = m.up(at: 0.05)
        XCTAssertEqual(m.down(at: 0.5), [.click])
        XCTAssertEqual(m.up(at: 0.55), [])
        XCTAssertEqual(m.advance(to: 1), [.click])
    }

    func testTripleClickIsDoublePlusSingle() {
        var m = machine(double: true)
        var out: [ButtonMachine.Output] = []
        for t in [0.0, 0.1, 0.2] { out += m.down(at: t) + m.up(at: t + 0.05) }
        out += m.advance(to: 2)
        XCTAssertEqual(out, [.doubleClick, .click])
    }

    func testHoldFiresWhileStillPressed() {
        var m = machine(hold: true)
        _ = m.down(at: 0)
        XCTAssertEqual(m.advance(to: 0.36), [.hold])
        XCTAssertEqual(m.up(at: 1), [])
    }

    func testHoldStillFiresWhenTimerIsLate() {
        var m = machine(hold: true)
        _ = m.down(at: 0)
        XCTAssertEqual(m.up(at: 0.5), [.hold])
    }

    func testLongPressWithoutHoldActionIsAClick() {
        var m = machine()
        _ = m.down(at: 0)
        XCTAssertEqual(m.up(at: 2), [.click])
    }

    func testDragNeedsThresholdAndSuppressesClick() {
        var m = machine(drag: true)
        _ = m.down(at: 0)
        XCTAssertEqual(m.move(dx: 3, dy: 0), [])
        XCTAssertEqual(m.move(dx: 3, dy: 0), [.dragBegan, .dragMoved(dx: 6, dy: 0)])
        XCTAssertEqual(m.move(dx: 1, dy: 2), [.dragMoved(dx: 1, dy: 2)])
        XCTAssertEqual(m.up(at: 1), [.dragEnded])
    }

    func testScrollWhileHeldSuppressesClick() {
        var m = machine()
        _ = m.down(at: 0)
        XCTAssertEqual(m.scrolled(), [])
        XCTAssertEqual(m.up(at: 0.1), [])
    }

    func testClickThenDragDeliversTheFirstClick() {
        var m = machine(double: true, drag: true)
        _ = m.down(at: 0)
        _ = m.up(at: 0.05)
        _ = m.down(at: 0.1)
        XCTAssertEqual(m.move(dx: 0, dy: 9), [.click, .dragBegan, .dragMoved(dx: 0, dy: 9)])
    }

    func testFlushDeliversPendingClick() {
        var m = machine(double: true)
        _ = m.down(at: 0)
        _ = m.up(at: 0.05)
        XCTAssertEqual(m.flush(), [.click])
        XCTAssertEqual(m.flush(), [])
    }
}
