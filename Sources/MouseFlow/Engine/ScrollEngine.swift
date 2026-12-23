import CoreGraphics
import Foundation
import QuartzCore

/// Turns wheel ticks into pixel distances, drains them with an exponential
/// smoother at the display's refresh rate, and emits trackpad-like events.
/// The timer exists only while an animation is running.
final class ScrollEngine {
    struct Modifiers: Equatable {
        var zoom = false
        var horizontal = false
        var swift = false
        var precise = false
    }

    enum Mode { case scroll, zoom }

    /// Tags every event MouseFlow synthesises.
    static let magic: Int64 = 0x4D46_4C4F // "MFLO"

    private static let linePixels = 10.0
    private static let pixelsPerZoomUnit = 200.0

    var settings = ScrollSettings()
    var output: ((CGEvent) -> Void)?
    /// Sampled once at the start of each animation.
    var refreshRate: () -> Int = { 60 }

    private let clock: () -> TimeInterval
    /// Tests drive `tick()` by hand.
    private let usesTimer: Bool

    private var remaining = CGVector.zero
    private var carry = CGVector.zero
    private var mode = Mode.scroll
    private var flags: CGEventFlags = []
    private var began = false
    private var lastTick: TimeInterval = 0
    private var lastInput: TimeInterval = 0
    private var timer: DispatchSourceTimer?
    private var activity: NSObjectProtocol?

    private(set) var isActive = false
    private(set) var currentRefreshRate = 0
    private(set) var framesPosted = 0
    private(set) var pixelsPosted = CGVector.zero

    var isTimerRunning: Bool { timer != nil }

    init(usesTimer: Bool = true, clock: @escaping () -> TimeInterval = CACurrentMediaTime) {
        self.usesTimer = usesTimer
        self.clock = clock
    }

    // MARK: Curve

    static func timeConstant(_ smooth: ThreeLevel) -> Double {
        switch smooth {
        case .low: return 0.055
        case .medium: return 0.100
        case .high: return 0.170
        }
    }

    /// Pixels produced by one wheel event of `lines` lines, before modifiers.
    static func distance(lines: Double, smooth: ThreeLevel, speed: ThreeLevel, precise: Bool = false) -> Double {
        let base: Double
        switch speed {
        case .low: base = 0.55
        case .medium: base = 1.0
        case .high: base = 1.6
        }
        let gain: Double
        switch smooth {
        case .low: gain = 0.10
        case .medium: gain = 0.20
        case .high: gain = 0.32
        }
        let factor = precise ? base * 0.35 : base * (1 + gain * min(abs(lines), 30))
        return lines * linePixels * factor
    }

    // MARK: Input

    func handle(dx: Double, dy: Double, flags inputFlags: CGEventFlags, mods: Modifiers) {
        let raw = max(abs(dx), abs(dy))
        guard raw > 0 else { return }
        // "Precise" makes slow wheel movement precise; ⌥ forces it at any speed.
        let precise = mods.precise || (settings.precise && raw <= 2)
        var perLine = Self.distance(lines: raw, smooth: settings.smooth, speed: settings.speed, precise: precise) / raw
        if mods.swift { perLine *= 2.6 }
        // Zoom direction is fixed (wheel up = zoom in), whatever the scroll direction.
        if settings.reverseDirection && !mods.zoom { perLine = -perLine }

        var v = CGVector(dx: dx * perLine, dy: dy * perLine)
        if mods.zoom {
            v = CGVector(dx: 0, dy: v.dy)
        } else if mods.horizontal && v.dx == 0 {
            v = CGVector(dx: v.dy, dy: 0)
        }

        var f = inputFlags
        if mods.swift { f.remove(.maskControl) }
        if mods.precise { f.remove(.maskAlternate) }
        if mods.horizontal { f.remove(.maskShift) }
        if mods.zoom { f.remove(.maskCommand) }
        enqueue(v, mode: mods.zoom ? .zoom : .scroll, flags: f)
    }

    /// Adds raw pixels; used by drag-to-scroll.
    func injectPixels(dx: Double, dy: Double) {
        guard dx != 0 || dy != 0 else { return }
        enqueue(CGVector(dx: dx, dy: dy), mode: .scroll, flags: [])
    }

    private func enqueue(_ v: CGVector, mode newMode: Mode, flags newFlags: CGEventFlags) {
        if isActive && newMode != mode { finish() }
        // Turning the wheel back stops the old motion at once.
        if v.dx * remaining.dx < 0 { remaining.dx = 0; carry.dx = 0 }
        if v.dy * remaining.dy < 0 { remaining.dy = 0; carry.dy = 0 }
        mode = newMode
        flags = newFlags
        remaining.dx += v.dx
        remaining.dy += v.dy
        lastInput = clock()
        guard !isActive else { return }
        isActive = true
        lastTick = lastInput
        startTimer()
    }

    // MARK: Animation

    private func startTimer() {
        currentRefreshRate = min(max(refreshRate(), 30), 240)
        guard usesTimer else { return }
        // Keeps App Nap from throttling the timer; released when the animation ends.
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Smooth scrolling")
        let t = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
        t.schedule(deadline: .now(), repeating: .nanoseconds(1_000_000_000 / currentRefreshRate),
                   leeway: .microseconds(500))
        t.setEventHandler { [weak self] in self?.tick() }
        t.resume()
        timer = t
    }

    func tick() {
        guard isActive else { return }
        let now = clock()
        let dt = min(max(now - lastTick, 0.002), 0.05)
        lastTick = now

        let k = 1 - exp(-dt / Self.timeConstant(settings.smooth))
        let step = CGVector(dx: remaining.dx * k, dy: remaining.dy * k)
        remaining.dx -= step.dx
        remaining.dy -= step.dy
        carry.dx += step.dx
        carry.dy += step.dy

        if abs(remaining.dx) + abs(remaining.dy) < 0.75 && now - lastInput > 0.055 {
            finish()
        } else {
            emit(phase: began ? 2 : 1, flush: false)
            began = true
        }
    }

    /// Emits what is left as the closing event and goes idle.
    private func finish() {
        carry.dx += remaining.dx
        carry.dy += remaining.dy
        if !began { emit(phase: 1, flush: false) }
        emit(phase: 4, flush: true)
        stop()
    }

    /// Ends a running gesture without the leftover distance, so apps still see "ended".
    func cancel() {
        guard isActive else { return }
        remaining = .zero
        carry = .zero
        if began { emit(phase: 4, flush: true) }
        stop()
    }

    private func stop() {
        timer?.cancel()
        timer = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        remaining = .zero
        carry = .zero
        isActive = false
        began = false
    }

    // MARK: Output

    /// Moves whole units of `unit` pixels out of the carry.
    private func take(_ value: inout CGFloat, unit: Double, flush: Bool) -> Int32 {
        let units = value / unit
        let whole = flush ? units.rounded() : units.rounded(.towardZero)
        value -= whole * unit
        return Int32(clamping: Int(whole))
    }

    private func emit(phase: Int64, flush: Bool) {
        let event: CGEvent?
        switch mode {
        case .zoom:
            let magnification = carry.dy / Self.pixelsPerZoomUnit
            carry = .zero
            event = GestureEvents.magnify(magnification, phase: phase)
        case .scroll where settings.trackpadSimulation:
            let y = take(&carry.dy, unit: 1, flush: flush)
            let x = take(&carry.dx, unit: 1, flush: flush)
            if phase == 2 && x == 0 && y == 0 { return }
            pixelsPosted.dx += CGFloat(x)
            pixelsPosted.dy += CGFloat(y)
            event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0)
            event?.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            event?.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
            event?.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: Double(y))
            event?.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: Double(x))
            event?.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: Double(y))
            event?.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: Double(x))
            event?.setIntegerValueField(.scrollWheelEventScrollCount, value: 1)
        case .scroll:
            let y = take(&carry.dy, unit: Self.linePixels, flush: flush)
            let x = take(&carry.dx, unit: Self.linePixels, flush: flush)
            if x == 0 && y == 0 { return }
            pixelsPosted.dx += CGFloat(x) * Self.linePixels
            pixelsPosted.dy += CGFloat(y) * Self.linePixels
            event = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0)
        }
        guard let event else { return }
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: Self.magic)
        framesPosted += 1
        output?(event)
    }
}
