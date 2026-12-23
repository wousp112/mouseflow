import CoreGraphics
import Foundation
import QuartzCore

/// Side effects the processor can trigger; replaced by a recorder in tests.
protocol EffectPerforming: AnyObject {
    func perform(_ action: ButtonAction)
    func click(button: Int)
    func setPointerLocked(_ locked: Bool)
    func post(_ event: CGEvent)
}

/// Decides what happens to each event the tap sees. Knows nothing about the tap itself.
/// Main thread only.
final class EventProcessor {
    enum Verdict: Equatable { case pass, swallow }

    struct Stats {
        var wheelEvents = 0
        var lastWheel = CGVector.zero
        var lastWheelAt: Date?
        var lastButton: Int?
        var lastButtonAt: Date?
    }

    private static let swipeThreshold = 45.0
    /// One wheel turn is many events; discrete actions fire at most this often.
    private static let discreteScrollInterval: TimeInterval = 0.4

    let engine: ScrollEngine
    private weak var effects: EffectPerforming?
    private let clock: () -> TimeInterval

    private(set) var config = MouseFlowConfig()
    private(set) var profile = EffectiveProfile(scroll: ScrollSettings())
    private(set) var stats = Stats()

    private struct Press {
        var machine: ButtonMachine
        let mapping: ButtonMapping
        var swipe = CGVector.zero
        var swipeFired = false
    }

    private var presses: [Int: Press] = [:]
    private var pointerLocked = false
    private var lastDiscreteScroll: TimeInterval = -1
    private var deadlineTimer: DispatchSourceTimer?

    /// Fires when `needsMotion` may have changed.
    var onMotionNeedChanged: ((Bool) -> Void)?

    init(engine: ScrollEngine, effects: EffectPerforming, clock: @escaping () -> TimeInterval = CACurrentMediaTime) {
        self.engine = engine
        self.effects = effects
        self.clock = clock
        engine.output = { [weak effects] in effects?.post($0) }
    }

    /// Mouse-movement events are only needed for our own pointer curve or a mapped drag.
    /// Otherwise they are not tapped at all.
    var needsMotion: Bool {
        accelerates || presses.values.contains { $0.machine.isDown && $0.machine.hasDrag }
    }

    private var accelerates: Bool { !config.pointer.useSystemAcceleration && !profile.bypass }

    func update(config: MouseFlowConfig, frontmost bundleID: String?) {
        self.config = config
        profile = config.effective(for: bundleID)
        if profile.bypass || config.scroll.scrollKillSwitch { engine.cancel() }
        onMotionNeedChanged?(needsMotion)
    }

    /// Drops all in-flight state, e.g. when the tap goes away.
    func reset() {
        presses.removeAll()
        unlockPointer()
        engine.cancel()
        deadlineTimer?.cancel()
        deadlineTimer = nil
        onMotionNeedChanged?(needsMotion)
    }

    // MARK: Entry point

    func handle(type: CGEventType, event: CGEvent) -> Verdict {
        if event.getIntegerValueField(.eventSourceUserData) == ScrollEngine.magic { return .pass }
        switch type {
        case .scrollWheel: return handleScroll(event)
        case .otherMouseDown: return handleDown(event)
        case .otherMouseUp: return handleUp(event)
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged: return handleMotion(event)
        default: return .pass
        }
    }

    // MARK: Scroll

    private func handleScroll(_ event: CGEvent) -> Verdict {
        guard !profile.bypass, !config.scroll.scrollKillSwitch else { return .pass }
        // Trackpads and Magic Mouse already scroll by pixel with phases.
        guard event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 else { return .pass }
        let dy = Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis1))
        let dx = Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis2))
        guard dx != 0 || dy != 0 else { return .pass }

        stats.wheelEvents += 1
        stats.lastWheel = CGVector(dx: dx, dy: dy)
        stats.lastWheelAt = Date()

        let s = profile.scroll
        let flags = event.flags
        var mods = ScrollEngine.Modifiers(
            zoom: s.zoomModifier && flags.contains(.maskCommand),
            horizontal: s.horizontalModifier && flags.contains(.maskShift),
            swift: s.swiftModifier && flags.contains(.maskControl),
            precise: s.preciseModifier && flags.contains(.maskAlternate))

        if let button = presses.first(where: { $0.value.machine.isDown && $0.value.mapping.scrollModifier != .none })?.key,
           let mapping = presses[button]?.mapping {
            run(button) { $0.scrolled() }
            switch mapping.scrollModifier {
            case .zoom: mods.zoom = true
            case .horizontal: mods.horizontal = true
            case .swift: mods.swift = true
            case .precise: mods.precise = true
            case .fourFingerPinch:
                discreteScroll(dy > 0 ? .launchpad : .showDesktop)
                return .swallow
            case .spaces:
                discreteScroll(dy > 0 ? .leftSpace : .rightSpace)
                return .swallow
            case .none: break
            }
        }

        engine.settings = s
        engine.handle(dx: dx, dy: dy, flags: flags, mods: mods)
        return .swallow
    }

    private func discreteScroll(_ effect: EffectType) {
        let now = clock()
        guard now - lastDiscreteScroll >= Self.discreteScrollInterval else { return }
        lastDiscreteScroll = now
        effects?.perform(ButtonAction(effect))
    }

    // MARK: Buttons

    private func buttonNumber(_ event: CGEvent) -> Int {
        Int(event.getIntegerValueField(.mouseEventButtonNumber)) + 1
    }

    private func handleDown(_ event: CGEvent) -> Verdict {
        let button = buttonNumber(event)
        stats.lastButton = button
        stats.lastButtonAt = Date()
        for other in presses.keys where other != button { run(other) { $0.flush() } }

        guard !profile.bypass, !config.general.buttonKillSwitch,
              let mapping = config.remaps.first(where: { $0.button == button }), mapping.isActive
        else {
            run(button) { $0.flush() }
            return .pass
        }
        if presses[button]?.mapping != mapping {
            run(button) { $0.flush() }
            presses[button] = Press(machine: ButtonMachine(mapping: mapping), mapping: mapping)
        }
        presses[button]?.swipe = .zero
        presses[button]?.swipeFired = false
        let now = clock()
        run(button) { $0.down(at: now) }
        return .swallow
    }

    /// A swallowed down always gets its up swallowed too, even if the rules changed in between.
    private func handleUp(_ event: CGEvent) -> Verdict {
        let button = buttonNumber(event)
        guard presses[button]?.machine.isDown == true else { return .pass }
        let now = clock()
        run(button) { $0.up(at: now) }
        return .swallow
    }

    private func run(_ button: Int, _ step: (inout ButtonMachine) -> [ButtonMachine.Output]) {
        guard var press = presses[button] else { return }
        let outputs = step(&press.machine)
        presses[button] = press.machine.isIdle ? nil : press
        for output in outputs {
            switch output {
            case .click: deliver(press.mapping.clickEffect, button: button)
            case .doubleClick: deliver(press.mapping.doubleClickEffect, button: button)
            case .hold: deliver(press.mapping.holdEffect, button: button)
            case .dragBegan:
                if config.general.lockPointerDuringDrag && !pointerLocked {
                    pointerLocked = true
                    effects?.setPointerLocked(true)
                }
            case .dragMoved(let dx, let dy): drag(button, press.mapping.dragEffect, dx: dx, dy: dy)
            case .dragEnded: unlockPointer()
            }
        }
        scheduleDeadline()
        onMotionNeedChanged?(needsMotion)
    }

    private func deliver(_ action: ButtonAction, button: Int) {
        // "Default" replays the click we had to swallow while recognising the gesture.
        if action.isNone { effects?.click(button: button) } else { effects?.perform(action) }
    }

    private func unlockPointer() {
        guard pointerLocked else { return }
        pointerLocked = false
        effects?.setPointerLocked(false)
    }

    private func scheduleDeadline() {
        deadlineTimer?.cancel()
        deadlineTimer = nil
        guard let next = presses.values.compactMap(\.machine.deadline).min() else { return }
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + max(0, next - clock()), leeway: .milliseconds(2))
        t.setEventHandler { [weak self] in self?.advanceDeadlines() }
        t.resume()
        deadlineTimer = t
    }

    func advanceDeadlines() {
        let now = clock()
        for button in Array(presses.keys) { run(button) { $0.advance(to: now) } }
    }

    // MARK: Motion

    private func handleMotion(_ event: CGEvent) -> Verdict {
        let dragging = presses.filter { $0.value.machine.isDown && $0.value.machine.hasDrag }.keys
        if !dragging.isEmpty {
            let dx = event.getDoubleValueField(.mouseEventDeltaX)
            let dy = event.getDoubleValueField(.mouseEventDeltaY)
            for button in dragging { run(button) { $0.move(dx: dx, dy: dy) } }
            return .swallow
        }
        guard accelerates else { return .pass }
        return postAccelerated(event) ? .swallow : .pass
    }

    private func drag(_ button: Int, _ effect: DragEffect, dx: Double, dy: Double) {
        switch effect {
        case .none: break
        case .twoFingerSwipe:
            engine.settings = profile.scroll
            let gain = profile.scroll.speed == .low ? 1.05 : (profile.scroll.speed == .high ? 2.25 : 1.5)
            engine.injectPixels(dx: -dx * gain, dy: -dy * gain)
        case .threeFingerSwipe:
            guard var press = presses[button], !press.swipeFired else { return }
            press.swipe.dx += dx
            press.swipe.dy += dy
            let (x, y) = (press.swipe.dx, press.swipe.dy)
            if max(abs(x), abs(y)) > Self.swipeThreshold {
                press.swipeFired = true
                let type: EffectType = abs(x) > abs(y)
                    ? (x > 0 ? .rightSpace : .leftSpace)
                    : (y < 0 ? .missionControl : .appExpose)
                effects?.perform(ButtonAction(type))
            }
            presses[button] = press
        }
    }

    /// Replaces the event with a scaled copy posted downstream of the tap.
    private func postAccelerated(_ event: CGEvent) -> Bool {
        let dx = event.getDoubleValueField(.mouseEventDeltaX)
        let dy = event.getDoubleValueField(.mouseEventDeltaY)
        let speed = (dx * dx + dy * dy).squareRoot()
        let factor = config.pointer.sensitivity * (1 + config.pointer.acceleration * min(speed, 80) / 48)
        guard speed > 0.01, abs(factor - 1) > 0.02, let copy = event.copy() else { return false }
        copy.location = CGPoint(x: event.location.x + dx * (factor - 1), y: event.location.y + dy * (factor - 1))
        copy.setDoubleValueField(.mouseEventDeltaX, value: dx * factor)
        copy.setDoubleValueField(.mouseEventDeltaY, value: dy * factor)
        copy.setIntegerValueField(.eventSourceUserData, value: ScrollEngine.magic)
        effects?.post(copy)
        return true
    }
}
