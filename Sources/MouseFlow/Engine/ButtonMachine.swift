import Foundation

/// Click / double-click / hold / drag recogniser for one mouse button.
/// Pure: time is passed in, results are returned.
struct ButtonMachine {
    enum Output: Equatable {
        case click, doubleClick, hold
        case dragBegan
        case dragMoved(dx: Double, dy: Double)
        case dragEnded
    }

    private enum State: Equatable {
        case idle
        case pressed(level: Int, since: TimeInterval)
        /// Down, but the press was already used by a hold or a scroll.
        case consumed
        case dragging
        /// First click done, waiting to see whether a second one follows.
        case awaitingSecond(until: TimeInterval)
    }

    static let holdDelay: TimeInterval = 0.35
    static let dragThreshold = 5.0

    let hasDouble: Bool
    let hasHold: Bool
    let hasDrag: Bool
    let doubleClickWindow: TimeInterval

    private var state = State.idle
    private var travel = (x: 0.0, y: 0.0)

    init(mapping: ButtonMapping, doubleClickWindow: TimeInterval = 0.28) {
        hasDouble = !mapping.doubleClickEffect.isNone
        hasHold = !mapping.holdEffect.isNone
        hasDrag = mapping.dragEffect != .none
        self.doubleClickWindow = doubleClickWindow
    }

    var isDown: Bool {
        switch state {
        case .pressed, .consumed, .dragging: return true
        case .idle, .awaitingSecond: return false
        }
    }

    var isIdle: Bool { state == .idle }

    /// When `advance` must be called next, if at all.
    var deadline: TimeInterval? {
        switch state {
        case .pressed(_, let since) where hasHold: return since + Self.holdDelay
        case .awaitingSecond(let until): return until
        default: return nil
        }
    }

    mutating func down(at t: TimeInterval) -> [Output] {
        travel = (0, 0)
        if case .awaitingSecond(let until) = state {
            if t <= until {
                state = .pressed(level: 2, since: t)
                return []
            }
            state = .pressed(level: 1, since: t)
            return [.click]
        }
        state = .pressed(level: 1, since: t)
        return []
    }

    mutating func up(at t: TimeInterval) -> [Output] {
        let early = advance(to: t) // the hold timer may be running late
        switch state {
        case .pressed(level: 1, _) where hasDouble:
            state = .awaitingSecond(until: t + doubleClickWindow)
            return early
        case .pressed(let level, _):
            state = .idle
            return early + [level == 1 ? .click : .doubleClick]
        case .dragging:
            state = .idle
            return early + [.dragEnded]
        case .consumed:
            state = .idle
            return early
        case .idle, .awaitingSecond:
            return early
        }
    }

    mutating func move(dx: Double, dy: Double) -> [Output] {
        switch state {
        case .dragging:
            return [.dragMoved(dx: dx, dy: dy)]
        case .pressed where hasDrag:
            travel.x += dx
            travel.y += dy
            guard (travel.x * travel.x + travel.y * travel.y).squareRoot() >= Self.dragThreshold else { return [] }
            let pending = pendingFirstClick
            state = .dragging
            return pending + [.dragBegan, .dragMoved(dx: travel.x, dy: travel.y)]
        default:
            return []
        }
    }

    /// The wheel was turned while this button was held.
    mutating func scrolled() -> [Output] {
        guard case .pressed = state else { return [] }
        let pending = pendingFirstClick
        state = .consumed
        return pending
    }

    mutating func advance(to t: TimeInterval) -> [Output] {
        guard let deadline, t >= deadline else { return [] }
        if case .awaitingSecond = state {
            state = .idle
            return [.click]
        }
        let pending = pendingFirstClick
        state = .consumed
        return pending + [.hold]
    }

    /// Ends the double-click wait now, e.g. because another button was pressed.
    mutating func flush() -> [Output] {
        guard case .awaitingSecond = state else { return [] }
        state = .idle
        return [.click]
    }

    /// The second press became a hold/drag/scroll, so the first click still has to be delivered.
    private var pendingFirstClick: [Output] {
        if case .pressed(level: 2, _) = state { return [.click] }
        return []
    }
}
