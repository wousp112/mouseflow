import CoreGraphics
import XCTest
@testable import MouseFlow

final class GuideGeometryTests: XCTestCase {
    private let panel = CGSize(width: 300, height: 380)
    private let screen = CGRect(x: 0, y: 0, width: 1920, height: 1050)

    func testDocksRightWhenThereIsRoom() {
        let p = GuideGeometry.place(panel: panel, beside: CGRect(x: 400, y: 200, width: 700, height: 600), in: screen)
        XCTAssertEqual(p, .init(origin: CGPoint(x: 1112, y: 310), side: .right))
    }

    func testDocksLeftWhenRightIsFull() {
        let p = GuideGeometry.place(panel: panel, beside: CGRect(x: 1100, y: 200, width: 700, height: 600), in: screen)
        XCTAssertEqual(p, .init(origin: CGPoint(x: 788, y: 310), side: .left))
    }

    func testExactFitStaysRight() {
        let window = CGRect(x: 0, y: 200, width: 1920 - 300 - GuideGeometry.gap, height: 600)
        XCTAssertEqual(GuideGeometry.place(panel: panel, beside: window, in: screen).side, .right)
    }

    func testOverlapsWhenNeitherSideFits() {
        let p = GuideGeometry.place(panel: panel, beside: screen, in: screen)
        XCTAssertEqual(p.side, .overlapping)
        XCTAssertTrue(screen.contains(CGRect(origin: p.origin, size: panel)))
    }

    func testStaysOnScreenVertically() {
        for y in [-500.0, 900] {
            let p = GuideGeometry.place(panel: panel, beside: CGRect(x: 400, y: y, width: 700, height: 600), in: screen)
            XCTAssertTrue(screen.contains(CGRect(origin: p.origin, size: panel)))
        }
    }

    func testDocksOnSecondaryScreenWithNegativeOrigin() {
        let second = CGRect(x: -1470, y: 100, width: 1470, height: 900)
        let p = GuideGeometry.place(panel: panel, beside: CGRect(x: -800, y: 200, width: 700, height: 600), in: second)
        XCTAssertEqual(p, .init(origin: CGPoint(x: -1112, y: 310), side: .left))
    }

    func testCoordinateConversion() {
        XCTAssertEqual(GuideGeometry.appKitRect(fromWindowServer: CGRect(x: 10, y: 50, width: 700, height: 600), primaryScreenHeight: 1080),
                       CGRect(x: 10, y: 430, width: 700, height: 600))
    }

    func testChoosesScreenWithLargestOverlap() {
        let a = CGRect(x: 0, y: 0, width: 1000, height: 1000), b = CGRect(x: 1000, y: 0, width: 1000, height: 1000)
        let window = CGRect(x: 900, y: 100, width: 600, height: 500)
        XCTAssertEqual(GuideGeometry.visibleFrame(for: window, screens: [(a, a), (b, b)]), b)
    }

    func testFollowConvergesWithoutOvershoot() {
        var p = CGPoint.zero
        let target = CGPoint(x: 200, y: -80)
        var steps = 0
        while p != target && steps < 200 {
            let next = GuideGeometry.follow(from: p, to: target, dt: 1.0 / 60)
            XCTAssertGreaterThan(next.x, p.x)
            XCTAssertLessThanOrEqual(next.x, target.x)
            p = next
            steps += 1
        }
        XCTAssertEqual(p, target)
        XCTAssertLessThan(steps, 45)
    }

    func testPicksLargestVisibleSettingsWindow() {
        func window(_ id: Int, pid: Int = 7, layer: Int = 0, w: Int = 700, h: Int = 600, onScreen: Bool = true) -> [String: Any] {
            ["kCGWindowNumber": id, "kCGWindowOwnerPID": pid, "kCGWindowLayer": layer, "kCGWindowIsOnscreen": onScreen,
             "kCGWindowBounds": ["X": 1, "Y": 2, "Width": w, "Height": h]]
        }
        let list = [window(1, pid: 8, w: 2000), window(2, layer: 25, w: 2000), window(3, w: 200, h: 100),
                    window(4, w: 1500, onScreen: false), window(5), window(6, w: 500)]
        let found = SettingsWindowLocator.pick(from: list, ownedBy: [7])
        XCTAssertEqual(found?.id, 5)
        XCTAssertEqual(found?.bounds, CGRect(x: 1, y: 2, width: 700, height: 600))
        XCTAssertNil(SettingsWindowLocator.pick(from: list, ownedBy: [99]))
    }
}
