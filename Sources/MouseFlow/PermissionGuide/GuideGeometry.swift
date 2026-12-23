import CoreGraphics
import Foundation

/// Placement and tracking maths for the permission guide. AppKit coordinates (origin bottom-left) unless noted.
enum GuideGeometry {
    enum Side: Equatable {
        /// Where the panel sits relative to the System Settings window.
        case right, left
        /// Neither side has room: the panel overlaps the window's right edge.
        case overlapping
    }

    struct Placement: Equatable {
        var origin: CGPoint
        var side: Side
    }

    static let gap: CGFloat = 12

    static func place(panel: CGSize, beside window: CGRect, in visible: CGRect) -> Placement {
        let side: Side
        let x: CGFloat
        if window.maxX + gap + panel.width <= visible.maxX {
            side = .right
            x = window.maxX + gap
        } else if window.minX - gap - panel.width >= visible.minX {
            side = .left
            x = window.minX - gap - panel.width
        } else {
            side = .overlapping
            x = clamp(window.maxX - panel.width - gap, visible.minX, visible.maxX - panel.width)
        }
        // Vertically centred on the window, kept fully on screen.
        let y = clamp(window.midY - panel.height / 2, visible.minY, visible.maxY - panel.height)
        return Placement(origin: CGPoint(x: x, y: y), side: side)
    }

    /// Window-server rects have a top-left origin on the primary screen.
    static func appKitRect(fromWindowServer r: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(x: r.minX, y: primaryScreenHeight - r.maxY, width: r.width, height: r.height)
    }

    /// Visible frame of the screen that shows most of the window.
    static func visibleFrame(for window: CGRect, screens: [(frame: CGRect, visible: CGRect)]) -> CGRect? {
        screens.max { area($0.frame.intersection(window)) < area($1.frame.intersection(window)) }?.visible
    }

    /// One step of an exponential follow; frame-rate independent, snaps when close.
    static func follow(from: CGPoint, to: CGPoint, dt: TimeInterval, timeConstant: TimeInterval = 0.06) -> CGPoint {
        if abs(to.x - from.x) < 0.5 && abs(to.y - from.y) < 0.5 { return to }
        let k = 1 - exp(-dt / timeConstant)
        return CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k)
    }

    private static func area(_ r: CGRect) -> CGFloat { r.isNull ? 0 : r.width * r.height }

    private static func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat { max(lo, min(v, hi)) }
}
