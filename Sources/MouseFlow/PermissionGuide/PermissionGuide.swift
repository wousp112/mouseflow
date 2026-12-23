import AppKit
import SwiftUI

/// Opens the Accessibility pane and docks a floating guide to the System Settings window.
/// Its timer runs only while the guide is open.
final class PermissionGuide {
    static let shared = PermissionGuide()

    final class Model: ObservableObject {
        @Published var side = GuideGeometry.Side.right
        @Published var isDone = false
        @Published var isPreview = false
    }

    private enum Timing {
        static let waitForWindow: TimeInterval = 10
        /// Settings minimised or on another Space for this long counts as abandoned.
        static let hiddenLimit: TimeInterval = 30
        static let permissionPoll: TimeInterval = 0.5
        static let successDisplay: TimeInterval = 1.5
    }

    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    private let model = Model()
    private var panel: NSPanel?
    private var timer: Timer?
    private var target: SettingsWindowLocator.Window?
    /// Exact position; the panel's own frame is rounded to whole pixels.
    private var position = CGPoint.zero
    private var lastSeen: TimeInterval = 0
    private var lastTick: TimeInterval = 0
    private var lastSearch: TimeInterval = 0
    private var lastPermissionPoll: TimeInterval = 0
    private var isClosing = false

    /// `preview` runs the same guide without waiting for, or touching, the real permission.
    func show(preview: Bool = false) {
        tearDown()
        model.isDone = false
        model.isPreview = preview
        NSWorkspace.shared.open(Self.settingsURL)
        panel = makePanel()
        lastSeen = CACurrentMediaTime()
        lastTick = lastSeen
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: Loop

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = now - lastTick
        lastTick = now
        track(now: now, dt: dt)

        guard !isClosing, !model.isDone, !model.isPreview, now - lastPermissionPoll >= Timing.permissionPoll else { return }
        lastPermissionPoll = now
        AppState.shared.refreshPermission()
        if AppState.shared.isTrusted { complete() }
    }

    private func track(now: TimeInterval, dt: TimeInterval) {
        guard let panel, !isClosing else { return }
        let hadTarget = target != nil
        if let known = target { target = SettingsWindowLocator.refresh(known.id) }
        if target?.isOnScreen != true && now - lastSearch >= 0.25 {
            lastSearch = now
            target = SettingsWindowLocator.locate() ?? target
        }
        guard let target, target.isOnScreen else {
            if panel.isVisible { panel.orderOut(nil) }
            // Window gone after we had found it: the user closed System Settings.
            let settingsQuit = NSRunningApplication.runningApplications(withBundleIdentifier: SettingsWindowLocator.bundleID).isEmpty
            let limit = target != nil ? Timing.hiddenLimit : (hadTarget || settingsQuit && now - lastSeen > 2 ? 0 : Timing.waitForWindow)
            if now - lastSeen > limit { tearDown() }
            return
        }
        lastSeen = now

        let window = GuideGeometry.appKitRect(fromWindowServer: target.bounds,
                                              primaryScreenHeight: NSScreen.screens.first?.frame.height ?? 0)
        guard let visible = GuideGeometry.visibleFrame(
            for: window, screens: NSScreen.screens.map { ($0.frame, $0.visibleFrame) }) else { return }
        let place = GuideGeometry.place(panel: panel.frame.size, beside: window, in: visible)
        if model.side != place.side { model.side = place.side }

        if panel.isVisible {
            let next = GuideGeometry.follow(from: position, to: place.origin, dt: dt)
            if next != position { panel.setFrameOrigin(next) }
            position = next
        } else {
            position = place.origin
            panel.setFrameOrigin(position)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            fade(panel, to: 1)
        }
    }

    // MARK: Ending

    /// Shows the success state, then fades out.
    func complete() {
        guard !model.isDone else { return }
        withAnimation(.spring(duration: 0.4, bounce: 0.3)) { model.isDone = true }
        let current = panel
        DispatchQueue.main.asyncAfter(deadline: .now() + Timing.successDisplay) { [weak self] in
            guard let self, self.panel === current else { return }
            self.close()
        }
    }

    func close() {
        guard let panel, !isClosing else { return }
        isClosing = true
        fade(panel, to: 0) { [weak self] in
            guard let self, self.panel === panel else { return }
            self.tearDown()
        }
    }

    private func tearDown() {
        timer?.invalidate()
        timer = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        target = nil
        isClosing = false
        lastSearch = 0
        lastPermissionPoll = 0
    }

    private func fade(_ panel: NSPanel, to alpha: CGFloat, then done: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            panel.animator().alphaValue = alpha
        }, completionHandler: done)
    }

    // MARK: Panel

    private func makePanel() -> NSPanel {
        let size = PermissionGuideView.size
        let p = NSPanel(contentRect: CGRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.title = "权限引导"
        p.level = .floating
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = true
        p.isReleasedWhenClosed = false
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.collectionBehavior = [.fullScreenAuxiliary, .ignoresCycle]

        let glass = NSVisualEffectView(frame: CGRect(origin: .zero, size: size))
        glass.material = .popover
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.maskImage = Self.roundedMask(radius: 20)
        let host = NSHostingView(rootView: PermissionGuideView(
            model: model, onClose: { [weak self] in self?.close() }, onFinishPreview: { [weak self] in self?.complete() }))
        host.frame = glass.bounds
        host.autoresizingMask = [.width, .height]
        glass.addSubview(host)
        p.contentView = glass
        return p
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: radius * 2 + 1, height: radius * 2 + 1), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}
